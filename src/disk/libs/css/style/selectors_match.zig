// SPDX-License-Identifier: MIT
//! Selectors matched against the element the cascade is at
//! (`selectors.zig` has the types): right to left, the subject's compound
//! first, then each compound on its left among the ancestors and earlier
//! siblings the cascade keeps in an `element.Tree`.
//!
//! **Backtracking** gives up as browsers do: a compound that fails after
//! a child combinator sends the search back to the nearest descendant
//! combinator, and one that runs out of ancestors ends it, as no element
//! further up could do better.
//!
//! **Look ahead.** `:has()` and `:nth-last-child(... of S)` ask about
//! what comes after the element - its descendants, its later siblings -
//! which the cascade has not walked when it styles it. A first walk
//! works them out: on entering each element it marks the elements whose
//! `:has()` the new one makes true (`Registry.enter`), and once an
//! element's children are all known it marks those that are
//! `:nth-last-child(... of S)` (`Registry.close`). The second walk reads
//! the marks. A `:has()` whose argument asks `:nth-last-child(... of S)`
//! of an element not yet closed reads it as false.
//!
//! **The Bloom filter** holds the hashes of the names, ids and classes
//! of the element's ancestors, counted so that leaving an element takes
//! them off again; a selector whose ancestors must have one it does not
//! hold cannot match, and is not tried.
//!
//! **Shadow trees** (row 19, as Blink matches them). A shadow tree's
//! rules see its host at the top of the tree (`Tree.featureless_host`):
//! featureless - no name, id, class, attribute, state nor siblings -, so
//! only `:host`, `:host()`, `:host-context()`, `:scope`, `:has()` and
//! `:is()` and `:where()` of those match it; `:not()` never does.
//! `:host()`'s compound is asked of the host in its own tree,
//! `:host-context()`'s of it and each element above it in the flat tree
//! (`Tree.host`). `::slotted()` and `::part()` reach another element
//! than the one their compound is matched at - an element assigned to
//! the slot, a part of the host's shadow tree -, which the cascade gives
//! in `MatchContext.slotted` and `.part`; what is written after them is
//! asked of that element in its own tree. A question's marks are set in
//! the tree it is asked of alone (`Registry.add`): the document's
//! `:has()` does not see into a shadow tree, and a shadow tree's marks
//! its host only for its own `:host:has()`.

const std = @import("std");
const memory_zig = @import("memory.zig");
const Memory = memory_zig.Memory;
const List = memory_zig.List;
const element_zig = @import("element.zig");
const Element = element_zig.Element;
const Tree = element_zig.Tree;
const Place = element_zig.Place;
const selectors = @import("selectors.zig");
const SelectorList = selectors.SelectorList;
const Simple = selectors.Simple;
const Compound = selectors.Compound;
const Complex = selectors.Complex;
const Span = selectors.Span;
const Combinator = selectors.Combinator;
const Namespace = selectors.Namespace;
const PseudoElement = selectors.PseudoElement;
const PseudoClassSelector = selectors.PseudoClassSelector;
const PseudoElementSelector = selectors.PseudoElementSelector;

/// A pseudo-element being styled.
pub const Pseudo = struct {
    element: PseudoElement,
    /// `::highlight()`'s name, or a view transition's name.
    name: []const u8 = "",
    /// A scroll button's container's writing mode (`css.WritingMode`)
    /// and 1 for right to left (1.47), which a physical name maps by.
    axes: [2]u8 = .{ 0, 0 },
};

/// An element in a tree of its own: where `::slotted()` and `::part()`
/// reach (row 19).
pub const Target = struct {
    tree: *const Tree,
    place: Place,
};

/// A part `::part()` is asked of (row 19).
pub const Part = struct {
    target: Target,
    /// The names it is a part by, as the tree of the host the subject
    /// compound is matched at sees them: its own `part`, or those the
    /// hosts between gave it with `exportparts`.
    names: []const []const u8,
};

pub const MatchContext = struct {
    /// `:scope`: the open element at this depth - `@scope`'s root,
    /// `querySelector()`'s element; null for the root, where `:scope` is
    /// `:root`. Relative selectors (`ParseContext.relative = .scope`)
    /// are relative to it.
    scope: ?u32 = null,
    /// The pseudo-element being styled; null for the element itself.
    pseudo: ?Pseudo = null,
    /// What numbered the look-ahead questions; null when none were
    /// asked: `:has()` and `:nth-last-child(... of S)` match nothing.
    registry: ?*const Registry = null,
    /// The element being styled where it is assigned to the slot the
    /// subject compound is matched at (row 19): what `::slotted()`'s
    /// compound is asked of, and the subject must name `::slotted()`.
    /// Null for none: `::slotted()` matches nothing.
    slotted: ?Target = null,
    /// The element being styled where it is a part of the shadow tree of
    /// the host the subject compound is matched at (row 19): what
    /// `::part()` and what follows it are asked of, and the subject must
    /// name `::part()`. Null for none: `::part()` matches nothing.
    part: ?Part = null,
    /// A node of a WebVTT cue of the element being styled (row 21): what
    /// `::cue()`'s compound is asked of; a `::cue` with no compound
    /// matches only without one, styling the cue's root. Null for none:
    /// `::cue()` matches nothing.
    cue: ?Target = null,
    /// The visited pass (1.48): a link with `ElementState.visited`, the
    /// element itself or one it is in, matches `:visited` and not
    /// `:link`, as Blink's visited link match has it - but not past
    /// another link nor past a sibling combinator on the selector's
    /// right, `:is()` and `:not()` taking the state their compound has
    /// (`Matcher.from`). Otherwise `:visited` matches nothing and
    /// `:link` every link.
    visited: bool = false,
};

/// Whether one of the list's selectors matches the element at `place`
/// (the last open element, as the cascade styles it, or any other the
/// tree holds).
pub fn matches(list: *const SelectorList, tree: *const Tree, place: Place, context: MatchContext) bool {
    const m = Matcher.of(list, tree, context);
    for (list.items()) |*complex| {
        if (m.complex(complex, place)) return true;
    }
    return false;
}

/// Whether the list's selector `index` matches.
pub fn matchesSelector(list: *const SelectorList, index: usize, tree: *const Tree, place: Place, context: MatchContext) bool {
    return Matcher.of(list, tree, context).complex(&list.items()[index], place);
}

/// Whether the element at `place` is in the scope `@scope` gives from
/// the root at depth `root` (an open element): the root or below it, and
/// neither at nor below an element from the root down that matches
/// `limit`, `@scope`'s end, in which `:scope` is the root.
pub fn inScope(limit: ?*const SelectorList, tree: *const Tree, place: Place, root: u32, context: MatchContext) bool {
    if (place.depth < root or (place.depth == root and place.sibling != null)) return false;
    const end = limit orelse return true;
    var scoped = context;
    scoped.scope = root;
    scoped.pseudo = null;
    var depth = root;
    while (depth < place.depth) : (depth += 1) {
        if (matches(end, tree, .{ .depth = depth }, scoped)) return false;
    }
    return !matches(end, tree, place, scoped);
}

/// How a try went: matched; failed for this element, but another for
/// the compound on the right may do; failed for it and its earlier
/// siblings, so that only one higher up may; failed for good.
const Result = enum { matched, failed_here, failed_siblings, failed };

const Matcher = struct {
    list: *const SelectorList,
    tree: *const Tree,
    context: MatchContext,
    /// The list's first look-ahead bit; null when it has none numbered.
    base: ?u32,

    fn of(list: *const SelectorList, tree: *const Tree, context: MatchContext) Matcher {
        return .{
            .list = list,
            .tree = tree,
            .context = context,
            .base = if (context.registry) |registry| (if (list.questions > 0) registry.baseOf(list) else null) else null,
        };
    }

    fn complex(m: *const Matcher, c: *const Complex, place: Place) bool {
        if (c.invalid or c.compounds.count == 0) return false;
        const anchor: ?Place = if (c.leading == .none) null else .{ .depth = m.context.scope orelse 0 };
        return m.from(c, c.compounds.count - 1, place, anchor) == .matched;
    }

    /// Compound `i` and those on its left, from `place` on; a relative
    /// selector's leftmost standing to `anchor` as it says.
    ///
    /// A loop, not a recursion: however many compounds a selector has,
    /// matching it takes the same stack. Each compound past the first
    /// tries the elements its combinator reaches for the one on its left;
    /// what fails there goes back, as `Result` says, to the nearest try
    /// that takes it - one over earlier siblings takes a failure for that
    /// element, one over ancestors a failure for its siblings too - and
    /// once a try over ancestors has begun, nothing goes back past it: the
    /// selector matches from there or not at all. So two tries are all
    /// that is ever gone back to, the nearest and the nearest over
    /// ancestors, and those further right are let go as they begin.
    fn from(m: *const Matcher, c: *const Complex, first: u32, first_place: Place, anchor: ?Place) Result {
        const compounds = m.list.compoundsOf(c);
        var near: ?Try = null;
        var far: ?Try = null;
        var i = first;
        var place = first_place;
        // The visited pass (1.48) given up from compound `i` on to the
        // left, as Blink's `is_inside_visited_link` is cleared: past a
        // link, or past a combinator other than a descendant's or a
        // child's. There `:visited` matches nothing and `:link` every
        // link, as in the unvisited pass - `unvisited`'s context.
        var off = false;
        var unvisited = m.*;
        unvisited.context.visited = false;
        next: while (true) {
            // What compound `i` at `place` comes to, before the tries on
            // its right have their say.
            var result: Result = .failed_here;
            const by: *const Matcher = if (off) &unvisited else m;
            if (by.compound(&compounds[i], place, i + 1 == compounds.len)) {
                if (i == 0) {
                    const to = anchor orelse return .matched;
                    if (related(m.tree, place, to, c.leading)) return .matched;
                } else {
                    const combinator = compounds[i].combinator;
                    if (step(m.tree, place, combinator)) |candidate| {
                        const left_off = off or (m.context.visited and (place.element(m.tree).state.link or switch (combinator) {
                            .descendant, .child, .none => false,
                            .next_sibling, .later_sibling => true,
                        }));
                        switch (combinator) {
                            .descendant, .none => {
                                far = .{ .compound = i, .candidate = candidate, .off = left_off };
                                near = far;
                            },
                            .later_sibling => near = .{ .compound = i, .candidate = candidate, .off = left_off },
                            .child, .next_sibling => {},
                        }
                        i -= 1;
                        place = candidate;
                        off = left_off;
                        continue;
                    }
                    result = switch (combinator) {
                        .next_sibling, .later_sibling => .failed_siblings,
                        else => return .failed,
                    };
                }
            }
            // Up the compounds on the right, to the try that takes it.
            var j = i + 1;
            while (j <= first) : (j += 1) {
                const combinator = compounds[j].combinator;
                switch (combinator) {
                    .next_sibling => {},
                    .child => result = .failed_siblings,
                    .later_sibling => if (result == .failed_here) {
                        const at = &near.?;
                        if (step(m.tree, at.candidate, combinator)) |candidate| {
                            at.candidate = candidate;
                            i = j - 1;
                            place = candidate;
                            off = at.off;
                            continue :next;
                        }
                        result = .failed_siblings;
                    },
                    .descendant, .none => {
                        const at = &far.?;
                        const candidate = step(m.tree, at.candidate, combinator) orelse return .failed;
                        at.candidate = candidate;
                        near = far;
                        i = j - 1;
                        place = candidate;
                        off = at.off;
                        continue :next;
                    },
                }
            }
            return result;
        }
    }

    /// A try over the elements compound `compound`'s combinator reaches,
    /// for the compound on its left: the one it is at, and whether the
    /// visited pass is given up there (`off` in `from`).
    const Try = struct { compound: u32, candidate: Place, off: bool = false };

    /// Every way the selector matches with `place` as compound `i`'s
    /// element: the leftmost compound's element of each handed to
    /// `anchors`. An element is tried as a compound once (`Tried`).
    fn each(m: *const Matcher, c: *const Complex, i: u32, place: Place, anchors: *const Anchors, tried: Tried) void {
        const compounds = m.list.compoundsOf(c);
        if (!m.compound(&compounds[i], place, i + 1 == compounds.len)) return;
        if (i == 0) return anchors.mark(place);
        const combinator = compounds[i].combinator;
        switch (combinator) {
            .descendant => {
                const above = &tried.above[i];
                if (place.depth <= above.*) return;
                const done = above.*;
                above.* = place.depth;
                var candidate = place.parent();
                while (candidate) |next| : (candidate = next.parent()) {
                    if (next.depth < done) break;
                    m.each(c, i - 1, next, anchors, tried);
                }
            },
            .later_sibling => {
                const before = &tried.before[i * tried.columns + place.depth];
                const at: u32 = place.sibling orelse @intCast(m.tree.before[place.depth].len);
                if (at <= before.*) return;
                const done = before.*;
                before.* = at;
                var candidate = place.previous(m.tree);
                while (candidate) |next| : (candidate = next.previous(m.tree)) {
                    if (next.sibling.? < done) break;
                    m.each(c, i - 1, next, anchors, tried);
                }
            },
            .child, .next_sibling => if (step(m.tree, place, combinator)) |next| m.each(c, i - 1, next, anchors, tried),
            .none => {},
        }
    }

    fn compound(m: *const Matcher, c: *const Compound, place: Place, subject: bool) bool {
        const e = place.element(m.tree);
        const featureless = m.isFeatureless(place);
        // The element `::slotted()` or `::part()` reaches, once read:
        // what the simple selectors after it are asked of.
        var reached: ?Target = null;
        var pseudo_seen = false;
        // A featureless host is matched only by a compound that names it:
        // `*` - `::part(x)` alone too - does not.
        var named = false;
        for (m.list.simplesOf(c)) |*one| {
            if (one.* == .pseudo_element) {
                const pe = &one.pseudo_element;
                if (!subject or pseudo_seen) return false;
                switch (pe.element) {
                    .slotted => {
                        const to = m.context.slotted orelse return false;
                        if (reached != null or !m.inTree(to).anyOf(pe.list, to.place)) return false;
                        reached = to;
                    },
                    .part => {
                        const part = m.context.part orelse return false;
                        if (reached != null or (featureless and !named) or !partNamed(m.list, pe, part.names)) return false;
                        reached = part.target;
                    },
                    else => {
                        const want = m.context.pseudo orelse return false;
                        if (!m.pseudoElement(pe, want)) return false;
                        pseudo_seen = true;
                    },
                }
            } else {
                // What follows a pseudo-element asks about its states,
                // which are not known here; but a scroll marker's and a
                // scroll button's (1.47), which the caller gives as the
                // element's while it asks for them (`pseudo_state`).
                if (pseudo_seen) {
                    const want = m.context.pseudo orelse return false;
                    if (one.* != .pseudo_class) return false;
                    const state = e.pseudo_state;
                    if (want.element.isScrollbar()) {
                        if (!m.barHolds(&one.pseudo_class, state)) return false;
                        continue;
                    }
                    const holds = switch (one.pseudo_class.class) {
                        .target_current => state.target_current,
                        // The marker or button under the pointer, and
                        // pressed, as Chrome 159 matches them.
                        .hover => state.hover and want.element.scrollFocusable(),
                        .active => state.active and want.element.scrollFocusable(),
                        // A marker or button with the focus (the caller
                        // gives its own, the element's taken away).
                        .focus => state.focus and want.element.scrollFocusable(),
                        .focus_visible => state.focus_visible and want.element.scrollFocusable(),
                        .disabled => state.disabled and want.element.isScrollButton(),
                        .enabled => !state.disabled and want.element.isScrollButton(),
                        else => false,
                    };
                    if (!holds) return false;
                    continue;
                }
                if (reached) |to| {
                    const inner = m.inTree(to);
                    if (!inner.simple(one, to.place.element(to.tree), to.place)) return false;
                } else {
                    if (featureless and !featurelessMay(one)) return false;
                    if (!m.simple(one, e, place)) return false;
                    if (one.* != .pseudo_class or one.pseudo_class.class != .has) named = true;
                }
            }
        }
        if (featureless and !named) return false;
        if (!subject) return true;
        if ((m.context.slotted != null or m.context.part != null) != (reached != null)) return false;
        return pseudo_seen == (m.context.pseudo != null);
    }

    /// A pseudo-class after a scroll bar's part (1.49), of the part's
    /// states the caller gives as the element's (`pseudo_state`): the
    /// `bar_*` ones, `:hover`, `:active`, `:enabled` and `:disabled`, and
    /// `:is()`, `:where()` and `:not()` of those. `:window-inactive`
    /// never: the page's window is taken to have the focus.
    fn barHolds(m: *const Matcher, pc: *const PseudoClassSelector, state: element_zig.State) bool {
        return switch (pc.class) {
            .horizontal => state.bar_horizontal,
            .vertical => state.bar_vertical,
            .decrement => state.bar_decrement,
            .increment => state.bar_increment,
            .start => state.bar_start,
            .end => state.bar_end,
            .double_button => state.bar_double_button,
            .single_button => state.bar_single_button,
            .no_button => state.bar_no_button,
            .corner_present => state.bar_corner_present,
            .hover => state.hover,
            .active => state.active,
            .enabled => state.enabled,
            .disabled => state.disabled,
            .is, .where, .not => {
                const any = for (m.list.listOf(pc.list)) |*inner| {
                    const compounds = m.list.compoundsOf(inner);
                    if (compounds.len != 1) continue;
                    const all = for (m.list.simplesOf(&compounds[0])) |*one| {
                        if (one.* != .pseudo_class or !m.barHolds(&one.pseudo_class, state)) break false;
                    } else true;
                    if (all) break true;
                } else false;
                return if (pc.class == .not) !any else any;
            },
            else => false,
        };
    }

    /// Whether `place` is the shadow host its tree's rules see (row 19):
    /// the featureless top of the tree.
    fn isFeatureless(m: *const Matcher, place: Place) bool {
        return m.tree.featureless_host and place.depth == 0 and place.sibling == null;
    }

    /// A matcher of the same list for an element of another tree: what
    /// `::slotted()`, `::part()` and `:host()` ask about, the element
    /// itself.
    fn inTree(m: *const Matcher, to: Target) Matcher {
        var inner = m.*;
        inner.tree = to.tree;
        inner.context.scope = null;
        inner.context.pseudo = null;
        inner.context.slotted = null;
        inner.context.part = null;
        inner.context.cue = null;
        return inner;
    }

    /// `:host()`: its compound against the host in its own tree, where
    /// that is known, else against the host alone.
    fn hostMatches(m: *const Matcher, span: Span) bool {
        if (m.tree.host) |host| if (host.tree) |own| {
            const at_host = Place{ .depth = @intCast(own.open.len - 1) };
            return m.inTree(.{ .tree = own, .place = at_host }).anyOf(span, at_host);
        };
        const before = [_][]const *const Element{&.{}};
        const alone = Tree{ .open = m.tree.open[0..1], .before = &before, .quirks = m.tree.quirks, .document_lang = m.tree.document_lang };
        return m.inTree(.{ .tree = &alone, .place = .{ .depth = 0 } }).anyOf(span, .{ .depth = 0 });
    }

    /// `:host-context()`: its compound against the host or one of the
    /// elements above it in the flat tree, each seen with its ancestors
    /// there.
    fn hostContext(m: *const Matcher, span: Span) bool {
        const host = m.tree.host orelse return m.hostMatches(span);
        var k = host.flat.len;
        while (k > 0) {
            k -= 1;
            const t = Tree{ .open = host.flat[0 .. k + 1], .before = host.none_before[0 .. k + 1], .quirks = m.tree.quirks, .document_lang = m.tree.document_lang };
            const here = Place{ .depth = @intCast(k) };
            if (m.inTree(.{ .tree = &t, .place = here }).anyOf(span, here)) return true;
        }
        return false;
    }

    fn simple(m: *const Matcher, s: *const Simple, e: *const Element, place: Place) bool {
        return switch (s.*) {
            .type => |t| inNamespace(m.list, t.namespace, e.namespace) and
                (if (e.html) std.ascii.eqlIgnoreCase(m.list.string(t.name), e.name) else std.mem.eql(u8, m.list.string(t.name), e.name)),
            .universal => |namespace| inNamespace(m.list, namespace, e.namespace),
            .id => |piece| e.id.len > 0 and
                (if (m.tree.quirks) std.ascii.eqlIgnoreCase(e.id, m.list.string(piece)) else std.mem.eql(u8, e.id, m.list.string(piece))),
            .class => |piece| e.hasClass(m.list.string(piece), m.tree.quirks),
            .attribute => |*a| m.attribute(a, e),
            .pseudo_class => |*pc| m.pseudoClass(pc, e, place),
            .pseudo_element => false,
            .nesting => m.nesting(place),
        };
    }

    noinline fn attribute(m: *const Matcher, a: *const selectors.Attribute, e: *const Element) bool {
        const name = m.list.string(a.name);
        for (e.attributes) |*attr| {
            switch (a.namespace.kind) {
                .any => {},
                .none => if (attr.namespace.len != 0) continue,
                .url => if (!std.mem.eql(u8, attr.namespace, m.list.string(a.namespace.url))) continue,
            }
            const same = if (e.html) std.ascii.eqlIgnoreCase(attr.name, name) else std.mem.eql(u8, attr.name, name);
            if (!same) continue;
            const insensitive = switch (a.case) {
                .insensitive => true,
                .sensitive => false,
                .default => e.html and attr.namespace.len == 0 and case_insensitive_attributes.has(attr.name),
            };
            if (valueMatches(a.operator, attr.value, m.list.string(a.value), insensitive)) return true;
        }
        return false;
    }

    fn pseudoClass(m: *const Matcher, pc: *const PseudoClassSelector, e: *const Element, place: Place) bool {
        const state = e.state;
        return switch (pc.class) {
            .is, .where, .webkit_any => m.anyOf(pc.list, place),
            .not => !m.anyOf(pc.list, place),
            .has => m.marked(pc.question, e),
            .root => e.root,
            .empty => e.empty,
            .first_child => e.index == 1,
            .last_child => e.index == e.count,
            .only_child => e.index == 1 and e.count == 1,
            .first_of_type => e.type_index == 1,
            .last_of_type => e.type_index == e.type_count,
            .only_of_type => e.type_index == 1 and e.type_count == 1,
            .nth_child => if (pc.list.count > 0) m.nthChildOf(pc, place) else nth(pc.a, pc.b, e.index),
            .nth_last_child => if (pc.list.count > 0)
                m.marked(pc.question, e)
            else
                nth(pc.a, pc.b, @as(i64, e.count) - e.index + 1),
            .nth_of_type => nth(pc.a, pc.b, e.type_index),
            .nth_last_of_type => nth(pc.a, pc.b, @as(i64, e.type_count) - e.type_index + 1),
            .scope => m.isScope(place),
            .lang => m.lang(pc, place),
            .dir => dir: {
                var names = m.list.names(pc.names);
                const which = (names.next() orelse break :dir false).text;
                if (std.mem.eql(u8, which, "ltr")) break :dir e.direction == .ltr;
                if (std.mem.eql(u8, which, "rtl")) break :dir e.direction == .rtl;
                break :dir false;
            },
            .link => state.link and !(m.context.visited and state.visited),
            .any_link, .webkit_any_link => state.link,
            .visited => m.context.visited and state.link and state.visited,
            .target => state.target,
            .target_within => state.target_within,
            .hover => state.hover,
            .active => state.active,
            .focus => state.focus,
            .focus_visible => state.focus_visible,
            .focus_within => state.focus_within,
            .enabled => state.enabled,
            .disabled => state.disabled,
            .read_only => !state.read_write,
            .read_write => state.read_write,
            .placeholder_shown => state.placeholder_shown,
            .autofill, .webkit_autofill => state.autofill,
            .default => state.default,
            .checked => state.checked,
            .indeterminate => state.indeterminate,
            .valid => state.valid,
            .invalid => state.invalid,
            .in_range => state.in_range,
            .out_of_range => state.out_of_range,
            .required => state.required,
            .optional => state.optional,
            .user_valid => state.user_valid,
            .user_invalid => state.user_invalid,
            .defined => state.defined,
            .modal => state.modal,
            .popover_open => state.popover_open,
            .open => state.open,
            .fullscreen, .webkit_full_screen => state.fullscreen,
            .picture_in_picture => state.picture_in_picture,
            .playing => state.playing,
            .paused => state.paused,
            .seeking => state.seeking,
            .buffering => state.buffering,
            .stalled => state.stalled,
            .muted => state.muted,
            .volume_locked => state.volume_locked,
            .past => state.past,
            .future => state.future,
            .host => m.isFeatureless(place) and (pc.list.count == 0 or m.hostMatches(pc.list)),
            .host_context => m.isFeatureless(place) and m.hostContext(pc.list),
            .state => state: {
                var names = m.list.names(pc.names);
                const wanted = (names.next() orelse break :state false).text;
                for (e.custom_states) |one| {
                    if (std.mem.eql(u8, one, wanted)) break :state true;
                }
                break :state false;
            },
            .active_view_transition, .active_view_transition_type => false,
            // Nothing is dragged, in a page of media alone or above what
            // fills the screen; no scrollbar is styled (1.44).
            .webkit_full_screen_ancestor, .webkit_full_page_media, .webkit_drag => false,
            .horizontal, .vertical, .decrement, .increment, .start, .end, .double_button, .single_button, .no_button, .corner_present, .window_inactive => false,
            .internal_base_select => e.base_select,
            // Of a link of a `scroll-target-group: auto` (1.47); a
            // marker's after its pseudo-element (`compound`).
            .target_current => state.target_current,
            .target_before, .target_after => false,
        };
    }

    noinline fn pseudoElement(m: *const Matcher, pe: *const PseudoElementSelector, want: Pseudo) bool {
        // A scroll button by `*` or a physical side (1.47).
        switch (pe.button) {
            .logical => {},
            .any => return want.element.isScrollButton(),
            else => |side| return want.element.isScrollButton() and side.logicalOf(want.axes[0], want.axes[1] != 0) == want.element,
        }
        if (pe.element != want.element) return false;
        var names = m.list.names(pe.names);
        switch (pe.element) {
            // Matched in `compound`, against the element they reach.
            .part, .slotted => return false,
            .highlight => return std.mem.eql(u8, (names.next() orelse return false).text, want.name),
            .view_transition_group, .view_transition_image_pair, .view_transition_old, .view_transition_new => {
                const first = names.next() orelse return false;
                // A view transition's classes are not known here.
                if (names.next() != null) return false;
                return first.kind == '*' or (first.kind == 'i' and std.mem.eql(u8, first.text, want.name));
            },
            // `::cue()`'s compound asks about a node of a cue (row 21),
            // `::cue` alone about the cue's root.
            .cue => {
                const node = m.context.cue orelse return !pe.function;
                return pe.function and m.inTree(node).anyOf(pe.list, node.place);
            },
            else => return true,
        }
    }

    /// One of a list's selectors matches, for the element itself.
    fn anyOf(m: *const Matcher, span: Span, place: Place) bool {
        var inner = m.*;
        inner.context.pseudo = null;
        inner.context.slotted = null;
        inner.context.part = null;
        inner.context.cue = null;
        for (m.list.listOf(span)) |*c| {
            if (inner.complex(c, place)) return true;
        }
        return false;
    }

    fn nesting(m: *const Matcher, place: Place) bool {
        const parent = m.list.parent orelse return m.isScope(place);
        var context = m.context;
        context.pseudo = null;
        context.slotted = null;
        context.part = null;
        context.cue = null;
        const outer = Matcher.of(parent, m.tree, context);
        for (parent.items()) |*c| {
            if (outer.complex(c, place)) return true;
        }
        return false;
    }

    fn isScope(m: *const Matcher, place: Place) bool {
        if (m.context.scope) |depth| return place.sibling == null and place.depth == depth;
        return place.element(m.tree).root;
    }

    fn marked(m: *const Matcher, question: u32, e: *const Element) bool {
        const base = m.base orelse return false;
        return e.mark(base + question);
    }

    /// `:nth-child(An+B of S)`: among the siblings that match S.
    fn nthChildOf(m: *const Matcher, pc: *const PseudoClassSelector, place: Place) bool {
        if (!m.anyOf(pc.list, place)) return false;
        var n: i64 = 1;
        var at = place.previous(m.tree);
        while (at) |p| : (at = p.previous(m.tree)) {
            if (m.anyOf(pc.list, p)) n += 1;
        }
        return nth(pc.a, pc.b, n);
    }

    /// The element's language - its own, the nearest ancestor's, the
    /// document's - against `:lang()`'s ranges.
    noinline fn lang(m: *const Matcher, pc: *const PseudoClassSelector, place: Place) bool {
        var language: ?[]const u8 = null;
        var at: ?Place = place;
        while (at) |p| : (at = p.parent()) {
            const e = p.element(m.tree);
            if (e.lang orelse e.inherited_lang) |own| {
                language = own;
                break;
            }
        }
        if (language == null and m.tree.document_lang.len == 0) return false;
        const tag = language orelse m.tree.document_lang;
        var ranges = m.list.names(pc.names);
        while (ranges.next()) |range| {
            if (langMatches(range.text, tag)) return true;
        }
        return false;
    }
};

fn step(tree: *const Tree, place: Place, combinator: Combinator) ?Place {
    return switch (combinator) {
        .descendant, .child => place.parent(),
        .next_sibling, .later_sibling => place.previous(tree),
        .none => null,
    };
}

fn samePlace(a: Place, b: Place) bool {
    if (a.depth != b.depth) return false;
    if (a.sibling) |i| return if (b.sibling) |j| i == j else false;
    return b.sibling == null;
}

/// Whether `place` stands to `anchor` as a relative selector's leading
/// combinator says.
fn related(tree: *const Tree, place: Place, anchor: Place, leading: Combinator) bool {
    switch (leading) {
        .descendant => {
            var at = place.parent();
            while (at) |p| : (at = p.parent()) {
                if (samePlace(p, anchor)) return true;
            }
            return false;
        },
        .child => return if (place.parent()) |p| samePlace(p, anchor) else false,
        .next_sibling => return if (place.previous(tree)) |p| samePlace(p, anchor) else false,
        .later_sibling => {
            var at = place.previous(tree);
            while (at) |p| : (at = p.previous(tree)) {
                if (samePlace(p, anchor)) return true;
            }
            return false;
        },
        .none => return true,
    }
}

fn inNamespace(list: *const SelectorList, namespace: Namespace, element_namespace: []const u8) bool {
    return switch (namespace.kind) {
        .any => true,
        .none => element_namespace.len == 0,
        .url => std.mem.eql(u8, list.string(namespace.url), element_namespace),
    };
}

/// Whether `n` is A×k + B for some k ≥ 0.
fn nth(a: i32, b: i32, n: i64) bool {
    const diff = n - b;
    if (a == 0) return diff == 0;
    const step_: i64 = a;
    return @rem(diff, step_) == 0 and @divTrunc(diff, step_) >= 0;
}

fn isSpace(c: u8) bool {
    return c == ' ' or c == '\t' or c == '\n' or c == '\r' or c == 0x0C;
}

/// Whether every name `::part()` gives is one of `names`.
fn partNamed(list: *const SelectorList, pe: *const PseudoElementSelector, names: []const []const u8) bool {
    var wanted = list.names(pe.names);
    while (wanted.next()) |one| {
        for (names) |name| {
            if (std.mem.eql(u8, name, one.text)) break;
        } else return false;
    }
    return true;
}

/// What may be asked of a shadow host its tree's rules see, featureless
/// (Selectors 4 §3.6.1, as Blink matches it): `:host` and its kin,
/// `:scope` (`@scope`'s root at the top of a shadow tree), `:has()` of
/// its shadow tree, `:is()` and `:where()` of those, and `&` of them.
/// Not `:not()`: `:host:not(div)` matches nothing.
fn featurelessMay(s: *const Simple) bool {
    return switch (s.*) {
        .pseudo_class => |pc| switch (pc.class) {
            .host, .host_context, .scope, .has, .is, .where, .webkit_any => true,
            else => false,
        },
        .nesting => true,
        else => false,
    };
}

fn valueMatches(operator: selectors.Operator, value: []const u8, wanted: []const u8, insensitive: bool) bool {
    const eql = if (insensitive) &std.ascii.eqlIgnoreCase else &eqlExact;
    switch (operator) {
        .exists => return true,
        .equals => return eql(value, wanted),
        .includes => {
            if (wanted.len == 0) return false;
            for (wanted) |c| {
                if (isSpace(c)) return false;
            }
            var it = std.mem.tokenizeAny(u8, value, " \t\n\r\x0C");
            while (it.next()) |one| {
                if (eql(one, wanted)) return true;
            }
            return false;
        },
        .dash => return eql(value, wanted) or
            (value.len > wanted.len and value[wanted.len] == '-' and eql(value[0..wanted.len], wanted)),
        .prefix => return wanted.len > 0 and value.len >= wanted.len and eql(value[0..wanted.len], wanted),
        .suffix => return wanted.len > 0 and value.len >= wanted.len and eql(value[value.len - wanted.len ..], wanted),
        .substring => {
            if (wanted.len == 0) return false;
            return if (insensitive) std.ascii.indexOfIgnoreCase(value, wanted) != null else std.mem.indexOf(u8, value, wanted) != null;
        },
    }
}

fn eqlExact(a: []const u8, b: []const u8) bool {
    return std.mem.eql(u8, a, b);
}

/// HTML's attributes whose values selectors match in any case on an
/// HTML element ("case-sensitivity of selectors").
const case_insensitive_attributes = std.StaticStringMapWithEql(void, std.static_string_map.eqlAsciiIgnoreCase).initComptime(.{
    .{"accept"},    .{"accept-charset"}, .{"align"},     .{"alink"},    .{"axis"},
    .{"bgcolor"},   .{"charset"},        .{"checked"},   .{"clear"},    .{"codetype"},
    .{"color"},     .{"compact"},        .{"declare"},   .{"defer"},    .{"dir"},
    .{"direction"}, .{"disabled"},       .{"enctype"},   .{"face"},     .{"frame"},
    .{"hreflang"},  .{"http-equiv"},     .{"lang"},      .{"language"}, .{"link"},
    .{"media"},     .{"method"},         .{"multiple"},  .{"nohref"},   .{"noresize"},
    .{"noshade"},   .{"nowrap"},         .{"readonly"},  .{"rel"},      .{"rev"},
    .{"rules"},     .{"scope"},          .{"scrolling"}, .{"selected"}, .{"shape"},
    .{"target"},    .{"text"},           .{"type"},      .{"valign"},   .{"valuetype"},
    .{"vlink"},
});

/// RFC 4647's extended filtering, as `:lang()` matches: subtags in any
/// case, `*` for any, a range's subtag found further on in the tag
/// unless a singleton stands in between.
fn langMatches(range: []const u8, tag: []const u8) bool {
    if (range.len == 0) return tag.len == 0;
    if (tag.len == 0) return false;
    var ranges = std.mem.splitScalar(u8, range, '-');
    var tags = std.mem.splitScalar(u8, tag, '-');
    const first_range = ranges.first();
    const first_tag = tags.first();
    if (!std.mem.eql(u8, first_range, "*") and !std.ascii.eqlIgnoreCase(first_range, first_tag)) return false;
    while (ranges.next()) |subtag| {
        if (std.mem.eql(u8, subtag, "*")) continue;
        while (true) {
            const one = tags.next() orelse return false;
            if (std.ascii.eqlIgnoreCase(one, subtag)) break;
            if (one.len == 1) return false;
        }
    }
    return true;
}

// --- look ahead --------------------------------------------------------------------

/// The look-ahead questions of a cascade's lists, numbered one after
/// another: each `:has()`, each `:nth-last-child(... of S)`. Each element
/// keeps `words()` words of marks (`Element.marks`), a bit for each
/// question, zeroed before the first walk.
pub const Registry = struct {
    entries: List(Entry) = .{},
    /// The entries in the order of their lists' blocks, for `baseOf`.
    sorted: List(u32) = .{},
    has: List(Question) = .{},
    nth: List(Question) = .{},
    bits: u32 = 0,
    /// What the first walk tried for the selector in a `:has()` it is
    /// at (`Tried`).
    tried: List(u32) = .{},
    /// Each selector in a `:has()`, in the order of the questions, with
    /// what its subject compound asks of an element alone (`Attempt`):
    /// made as the first walk first needs them, again once more lists
    /// are in.
    attempts: List(Attempt) = .{},
    /// How many of `has` the attempts are of.
    attempted: usize = 0,
    /// Whether an attempt is passed over at an element without what its
    /// subject asks; off, each is tried (`Cascade.shortcuts`).
    filter: bool = true,

    const Entry = struct {
        /// A copy of the list (its block stays the caller's).
        list: SelectorList,
        base: u32,
    };

    const Question = struct {
        entry: u32,
        /// The `:has()` or `:nth-last-child()` among the list's simple
        /// selectors.
        simple: u32,
        bit: u32,
        /// `:has()`'s arguments are all descendant ones: an element
        /// marked has its ancestors marked.
        descendants: bool = false,
        /// The tree whose elements it is asked of (row 19): its list's,
        /// the shadow tree whose sheet it is in, 0 for the document's;
        /// null for every tree - a list of the user agent's or the
        /// user's sheets, or one on its own, and a question in what
        /// `:host()`, `:host-context()` and `::slotted()` ask of an
        /// element of another tree.
        tree: ?u32 = null,
    };

    /// A selector in a `:has()`: the question, the selector's index in
    /// the `:has()`'s list, and what an element its subject compound is
    /// matched at must have - the names, ids, classes and attributes'
    /// names it names (`Names`), the states it tests -, so that one
    /// without them is passed over before it is tried.
    const Attempt = struct {
        question: u32,
        complex: u32,
        names: Names,
        states: u64,
    };

    pub fn deinit(registry: *Registry, memory: Memory) void {
        registry.entries.deinit(memory);
        registry.sorted.deinit(memory);
        registry.has.deinit(memory);
        registry.nth.deinit(memory);
        registry.tried.deinit(memory);
        registry.attempts.deinit(memory);
        registry.* = .{};
    }

    /// Numbers a list's questions after those numbered already; a list
    /// that asks none, or is in already, is passed over. An outer rule's
    /// list goes in before those nested in it. `tree` is the tree whose
    /// elements its selectors are matched against (row 19): the shadow
    /// tree whose sheet it is in, 0 for the document's; null for any.
    pub fn add(registry: *Registry, memory: Memory, list: *const SelectorList, tree: ?u32) error{OutOfMemory}!void {
        if (list.questions == 0) return;
        const at = registry.find(list);
        if (at.found) return;
        const entry: u32 = @intCast(registry.entries.len);
        var copy = list.*;
        copy.block = &.{};
        // The questions asked of an element of another tree.
        const elsewhere = memory.alloc(bool, list.simples.len) orelse return error.OutOfMemory;
        defer memory.free(bool, elsewhere);
        @memset(elsewhere, false);
        askedElsewhere(list, list.top, false, elsewhere, 0);
        if (!registry.entries.append(memory, .{ .list = copy, .base = registry.bits })) return error.OutOfMemory;
        if (!registry.sorted.append(memory, entry)) return error.OutOfMemory;
        const sorted = registry.sorted.items();
        std.mem.copyBackwards(u32, sorted[at.index + 1 ..], sorted[at.index .. sorted.len - 1]);
        sorted[at.index] = entry;
        for (list.simples, 0..) |simple, i| {
            if (simple != .pseudo_class) continue;
            const pc = simple.pseudo_class;
            var question = Question{ .entry = entry, .simple = @intCast(i), .bit = registry.bits + pc.question, .tree = if (elsewhere[i]) null else tree };
            switch (pc.class) {
                .has => {
                    question.descendants = true;
                    for (list.listOf(pc.list)) |c| {
                        if (!c.invalid and c.leading != .descendant) question.descendants = false;
                    }
                    if (!registry.has.append(memory, question)) return error.OutOfMemory;
                },
                .nth_last_child => if (pc.list.count > 0) {
                    if (!registry.nth.append(memory, question)) return error.OutOfMemory;
                },
                else => {},
            }
        }
        registry.bits += list.questions;
    }

    /// The simple selectors in what `:host()`, `:host-context()` and
    /// `::slotted()` hold set in `out`: asked of an element of another
    /// tree than the list's.
    fn askedElsewhere(list: *const SelectorList, span: Span, inside: bool, out: []bool, depth: u32) void {
        if (depth > selectors_parse_depth) return;
        for (list.listOf(span)) |*c| {
            if (c.invalid) continue;
            for (list.compoundsOf(c)) |*k| {
                for (list.simplesOf(k), 0..) |simple, j| switch (simple) {
                    .pseudo_class => |pc| {
                        if (inside) out[k.simples.first + j] = true;
                        if (pc.list.count > 0) askedElsewhere(list, pc.list, inside or pc.class == .host or pc.class == .host_context, out, depth + 1);
                    },
                    .pseudo_element => |pe| if (pe.list.count > 0) askedElsewhere(list, pe.list, true, out, depth + 1),
                    else => {},
                };
            }
        }
    }

    /// Whether a question is asked of the elements of a tree.
    fn askedIn(question: Question, tree: u32) bool {
        const own = question.tree orelse return true;
        return own == tree;
    }

    /// How many words of marks each element needs (`CascadeMarkWords`).
    pub fn words(registry: *const Registry) u32 {
        return (registry.bits + 31) / 32;
    }

    /// Where a list's questions start; null when it has none here.
    pub fn baseOf(registry: *const Registry, list: *const SelectorList) ?u32 {
        const at = registry.find(list);
        if (!at.found) return null;
        return registry.entries.items()[registry.sorted.items()[at.index]].base;
    }

    /// Where a list stands among the sorted entries, or would: a list
    /// is known by its block, which a copy of it shares.
    fn find(registry: *const Registry, list: *const SelectorList) struct { found: bool, index: usize } {
        const address = @intFromPtr(list.simples.ptr);
        const entries = registry.entries.items();
        const sorted = registry.sorted.items();
        var low: usize = 0;
        var high = sorted.len;
        while (low < high) {
            const middle = (low + high) / 2;
            const here = @intFromPtr(entries[sorted[middle]].list.simples.ptr);
            if (here == address) return .{ .found = true, .index = middle };
            if (here < address) low = middle + 1 else high = middle;
        }
        return .{ .found = false, .index = low };
    }

    /// The first walk, on entering an element (the last of `tree.open`)
    /// of the tree `in` (row 19: a shadow tree's number, 0 for the
    /// document's): marks the elements whose `:has()` it makes true;
    /// OutOfMemory without the memory for what it tries (`Tried`). A
    /// shadow host at the top of `tree` is marked only by the questions
    /// of its shadow tree's own lists - `:host:has()`.
    pub fn enter(registry: *Registry, memory: Memory, tree: *const Tree, in: u32) error{OutOfMemory}!void {
        if (tree.open.len == 0) return;
        if (registry.attempted != registry.has.len) try registry.attempt(memory);
        const subject = Place{ .depth = @intCast(tree.open.len - 1) };
        const e = subject.element(tree);
        const names = Names.ofElement(e);
        const states: u64 = @bitCast(e.state);
        // The matcher of the question tried last.
        var asked: ?u32 = null;
        var m: Matcher = undefined;
        for (registry.attempts.items()) |a| {
            if (registry.filter and (a.states & ~states != 0 or !names.holds(a.names))) continue;
            const question = registry.has.items()[a.question];
            if (!askedIn(question, in)) continue;
            const list = &registry.entries.items()[question.entry].list;
            if (asked != a.question) {
                m = Matcher.of(list, tree, .{ .registry = registry });
                asked = a.question;
            }
            const pc = &list.simples[question.simple].pseudo_class;
            const c = &list.listOf(pc.list)[a.complex];
            const anchors = Anchors{ .tree = tree, .leading = c.leading, .bit = question.bit, .descendants = question.descendants, .host = question.tree != null };
            m.each(c, c.compounds.count - 1, subject, &anchors, try registry.triedFor(memory, list, c, tree));
        }
    }

    /// The attempts of every question (`Attempt`).
    fn attempt(registry: *Registry, memory: Memory) error{OutOfMemory}!void {
        registry.attempts.clear();
        for (registry.has.items(), 0..) |question, q| {
            const list = &registry.entries.items()[question.entry].list;
            const pc = &list.simples[question.simple].pseudo_class;
            for (list.listOf(pc.list), 0..) |*c, i| {
                if (c.invalid) continue;
                const compounds = list.compoundsOf(c);
                var a = Attempt{ .question = @intCast(q), .complex = @intCast(i), .names = .{}, .states = 0 };
                for (list.simplesOf(&compounds[compounds.len - 1])) |simple| switch (simple) {
                    .type => |t| a.names.put(list.string(t.name)),
                    .id => |piece| a.names.put(list.string(piece)),
                    .class => |piece| a.names.put(list.string(piece)),
                    .attribute => |at| a.names.put(list.string(at.name)),
                    .pseudo_class => |one| if (stateOf(one.class)) |bit| {
                        a.states |= @as(u64, 1) << bit;
                    },
                    // What follows is asked of another element.
                    .pseudo_element => break,
                    else => {},
                };
                if (!registry.attempts.append(memory, a)) return error.OutOfMemory;
            }
        }
        registry.attempted = registry.has.len;
    }

    /// A `Tried` for a selector, with nothing tried yet: a row of depths
    /// only when it has a later-sibling combinator.
    fn triedFor(registry: *Registry, memory: Memory, list: *const SelectorList, c: *const Complex, tree: *const Tree) error{OutOfMemory}!Tried {
        const compounds = list.compoundsOf(c);
        var columns: usize = 0;
        for (compounds) |*one| {
            if (one.combinator == .later_sibling) columns = tree.open.len;
        }
        const size = compounds.len * (1 + columns);
        registry.tried.clear();
        if (!registry.tried.reserve(memory, size)) return error.OutOfMemory;
        registry.tried.len = size;
        const all = registry.tried.items();
        @memset(all, 0);
        return .{ .above = all[0..compounds.len], .before = all[compounds.len..], .columns = @intCast(columns) };
    }

    /// The first walk, once an element's children are all walked:
    /// `tree.before` holds one level more than `tree.open`, its children
    /// (the root's level when `tree.open` is empty), of the tree `in`.
    /// Marks those that are an `:nth-last-child(... of S)`.
    pub fn close(registry: *const Registry, tree: *const Tree, in: u32) void {
        const depth: u32 = @intCast(tree.open.len);
        if (tree.before.len <= depth) return;
        const children = tree.before[depth];
        for (registry.nth.items()) |question| {
            if (!askedIn(question, in)) continue;
            const list = &registry.entries.items()[question.entry].list;
            const m = Matcher.of(list, tree, .{ .registry = registry });
            const pc = &list.simples[question.simple].pseudo_class;
            var n: i64 = 0;
            var i = children.len;
            while (i > 0) {
                i -= 1;
                if (!m.anyOf(pc.list, .{ .depth = depth, .sibling = @intCast(i) })) continue;
                n += 1;
                if (nth(pc.a, pc.b, n)) children[i].setMark(question.bit);
            }
        }
    }
};

/// Names an element has or a compound asks for - its name, id, classes
/// and attributes' names -, each a bit of 256 chosen by its hash in any
/// case: a compound whose bits an element lacks one of cannot match it.
pub const Names = struct {
    words: [4]u64 = .{ 0, 0, 0, 0 },

    pub fn put(names: *Names, name: []const u8) void {
        const h = selectors.hashName(name);
        const bit: u8 = @truncate(h ^ (h >> 8) ^ (h >> 16) ^ (h >> 24));
        names.words[bit >> 6] |= @as(u64, 1) << @intCast(bit & 63);
    }

    pub fn ofElement(e: *const Element) Names {
        var names = Names{};
        names.put(e.name);
        if (e.id.len > 0) names.put(e.id);
        for (e.classes) |class| names.put(class);
        for (e.attributes) |*a| names.put(a.name);
        return names;
    }

    /// Whether every bit of `wanted` is one of these.
    pub fn holds(names: Names, wanted: Names) bool {
        var lacking: u64 = 0;
        for (names.words, wanted.words) |have, want| lacking |= want & ~have;
        return lacking == 0;
    }
};

/// The bit of `element.State` a pseudo-class matches where it is set,
/// and only there (`Matcher.pseudoClass`); null for one that tests no
/// state so.
pub fn stateOf(class: selectors.PseudoClass) ?u6 {
    const name: []const u8 = switch (class) {
        .link, .any_link, .webkit_any_link => "link",
        .webkit_full_screen => "fullscreen",
        .autofill, .webkit_autofill => "autofill",
        .hover, .active, .focus, .focus_visible, .focus_within, .target, .target_within, .enabled, .disabled, .read_write, .placeholder_shown, .default, .checked, .indeterminate, .valid, .invalid, .in_range, .out_of_range, .required, .optional, .user_valid, .user_invalid, .defined, .modal, .popover_open, .open, .fullscreen, .picture_in_picture, .playing, .paused, .seeking, .buffering, .stalled, .muted, .volume_locked, .past, .future, .target_current => @tagName(class),
        else => return null,
    };
    inline for (@typeInfo(element_zig.State).@"struct".fields) |field| {
        if (std.mem.eql(u8, field.name, name)) return @intCast(@bitOffsetOf(element_zig.State, field.name));
    }
    return null;
}

/// What `Matcher.each` has tried, for one selector in a `:has()`: the
/// elements it tried as the compound on a compound's left, through that
/// compound's descendant or later-sibling combinator. Those the parent
/// and further up of a place reach are the open elements above its
/// depth, so `above[i]` is a depth above which compound `i` had all of
/// them tried; those the siblings before a place reach are those at its
/// depth before its own, so `before[i * columns + depth]` is a position
/// at that depth - a sibling's number, the open element's after them
/// all - before which compound `i` had every sibling tried. A
/// place whose elements are all tried already is not tried again: the
/// time grows with the compounds times the elements, not with every way
/// through them. Each way was walked before - `:has()` of twelve
/// compounds over 48 elements in each other took 322 seconds.
const Tried = struct {
    above: []u32,
    before: []u32,
    columns: u32,
};

/// Where a `:has()` argument that matched leaves its mark: on what its
/// leftmost compound's element stands to as the leading combinator says.
const Anchors = struct {
    tree: *const Tree,
    leading: Combinator,
    bit: u32,
    descendants: bool,
    /// A shadow host at the top of the tree may be marked: the question
    /// is of its shadow tree's own lists (row 19).
    host: bool = false,

    fn mark(anchors: *const Anchors, leftmost: Place) void {
        const tree = anchors.tree;
        switch (anchors.leading) {
            .descendant, .none => {
                var at = leftmost.parent();
                while (at) |p| : (at = p.parent()) {
                    if (!anchors.may(p)) return;
                    const e = p.element(tree);
                    if (anchors.descendants and e.mark(anchors.bit)) return;
                    e.setMark(anchors.bit);
                }
            },
            .child => if (leftmost.parent()) |p| {
                if (anchors.may(p)) p.element(tree).setMark(anchors.bit);
            },
            .next_sibling => if (leftmost.previous(tree)) |p| p.element(tree).setMark(anchors.bit),
            .later_sibling => {
                var at = leftmost.previous(tree);
                while (at) |p| : (at = p.previous(tree)) p.element(tree).setMark(anchors.bit);
            },
        }
    }

    /// Whether an element may be marked: not a featureless host but for
    /// its own tree's questions.
    fn may(anchors: *const Anchors, p: Place) bool {
        return anchors.host or !(anchors.tree.featureless_host and p.depth == 0 and p.sibling == null);
    }
};

const selectors_parse_depth = @import("selectors_parse.zig").max_depth + 1;

// --- the Bloom filter --------------------------------------------------------------

/// A counting Bloom filter of the open elements' names, ids and classes:
/// the cascade pushes an element before it walks its children and pops
/// it after, so that it holds the ancestors of the element being styled.
pub const Bloom = struct {
    counts: [size]u8 = @splat(0),

    const size = 4096;

    pub fn push(bloom: *Bloom, e: *const Element) void {
        bloom.each(e, true);
    }

    pub fn pop(bloom: *Bloom, e: *const Element) void {
        bloom.each(e, false);
    }

    pub fn clear(bloom: *Bloom) void {
        bloom.counts = @splat(0);
    }

    /// Whether the selector's subject may have the ancestors it asks
    /// for; false when it cannot.
    pub fn mayMatch(bloom: *const Bloom, complex: *const Complex) bool {
        return bloom.mayMatchHashes(complex.ancestors);
    }

    /// The same from a selector's ancestor hashes kept apart from it (a
    /// rule index's copy of `Complex.ancestors`).
    pub fn mayMatchHashes(bloom: *const Bloom, hashes: [4]u32) bool {
        for (hashes) |h| {
            if (h == 0) break;
            if (bloom.counts[h % size] == 0 or bloom.counts[(h >> 12) % size] == 0) return false;
        }
        return true;
    }

    fn each(bloom: *Bloom, e: *const Element, in: bool) void {
        bloom.count(selectors.hashName(e.name), in);
        if (e.id.len > 0) bloom.count(selectors.hashName(e.id), in);
        for (e.classes) |class| bloom.count(selectors.hashName(class), in);
    }

    fn count(bloom: *Bloom, h: u32, in: bool) void {
        for ([_]u32{ h % size, (h >> 12) % size }) |i| {
            const c = &bloom.counts[i];
            // Once full, a counter stays: what it counted is not known.
            if (c.* == 255) continue;
            if (in) {
                c.* += 1;
            } else if (c.* > 0) c.* -= 1;
        }
    }
};

// --- tests -------------------------------------------------------------------------

const testing = std.testing;
const test_memory = memory_zig.test_memory;
const syntax = @import("syntax.zig");

/// A document for the tests: its elements in document order, each with
/// its depth.
const Doc = struct {
    const max = 32;
    elements: [max]Element = undefined,
    depths: [max]u32 = undefined,
    marks: [max][2]u32 = undefined,
    len: usize = 0,
    quirks: bool = false,
    document_lang: []const u8 = "",

    fn add(doc: *Doc, depth: u32, e: Element) void {
        doc.elements[doc.len] = e;
        doc.depths[doc.len] = depth;
        doc.len += 1;
    }

    fn parentOf(doc: *const Doc, k: usize) ?usize {
        var j = k;
        while (j > 0) {
            j -= 1;
            if (doc.depths[j] < doc.depths[k]) return j;
        }
        return null;
    }

    fn siblings(doc: *const Doc, j: usize, k: usize) bool {
        if (doc.depths[j] != doc.depths[k]) return false;
        const a = doc.parentOf(j);
        const b = doc.parentOf(k);
        if (a) |x| return if (b) |y| x == y else false;
        return b == null;
    }

    /// Each element's place among its siblings, whether it is the root
    /// or empty, and its marks.
    fn finish(doc: *Doc) void {
        for (0..doc.len) |k| {
            const e = &doc.elements[k];
            e.root = k == 0;
            e.empty = k + 1 >= doc.len or doc.depths[k + 1] <= doc.depths[k];
            e.marks = &doc.marks[k];
            e.index = 0;
            e.count = 0;
            e.type_index = 0;
            e.type_count = 0;
            for (0..doc.len) |j| {
                if (!doc.siblings(j, k)) continue;
                e.count += 1;
                if (j <= k) e.index += 1;
                if (std.mem.eql(u8, doc.elements[j].name, e.name)) {
                    e.type_count += 1;
                    if (j <= k) e.type_index += 1;
                }
            }
        }
        doc.clearMarks();
    }

    fn clearMarks(doc: *Doc) void {
        for (&doc.marks) |*m| m.* = .{ 0, 0 };
    }
};

/// The tree as the cascade keeps it during a walk of a `Doc`.
const Walk = struct {
    open: [16]*const Element = undefined,
    levels: [17][Doc.max]*const Element = undefined,
    before: [17][]const *const Element = undefined,
    tree: Tree = .{ .open = &.{}, .before = &.{} },

    /// On entering element `k`.
    fn enter(walk: *Walk, doc: *const Doc, k: usize) Place {
        const depth = doc.depths[k];
        var at = k;
        var d = depth;
        while (true) {
            walk.open[d] = &doc.elements[at];
            walk.before[d] = walk.previous(doc, at, d);
            if (d == 0) break;
            at = doc.parentOf(at).?;
            d -= 1;
        }
        walk.tree = .{
            .open = walk.open[0 .. depth + 1],
            .before = walk.before[0 .. depth + 1],
            .quirks = doc.quirks,
            .document_lang = doc.document_lang,
        };
        return .{ .depth = depth };
    }

    fn previous(walk: *Walk, doc: *const Doc, k: usize, level: usize) []const *const Element {
        var n: usize = 0;
        for (0..k) |j| {
            if (!doc.siblings(j, k)) continue;
            walk.levels[level][n] = &doc.elements[j];
            n += 1;
        }
        return walk.levels[level][0..n];
    }

    /// Once element `k`'s children are all walked (null: the root's
    /// level): `before` one level deeper than `open`.
    fn close(walk: *Walk, doc: *const Doc, k: ?usize) void {
        var depth: usize = 0;
        if (k) |e| {
            _ = walk.enter(doc, e);
            depth = doc.depths[e] + 1;
        }
        var n: usize = 0;
        for (0..doc.len) |j| {
            const child = if (k) |e| (if (doc.parentOf(j)) |p| p == e else false) else doc.depths[j] == 0;
            if (!child) continue;
            walk.levels[depth][n] = &doc.elements[j];
            n += 1;
        }
        walk.before[depth] = walk.levels[depth][0..n];
        walk.tree = .{
            .open = walk.open[0..depth],
            .before = walk.before[0 .. depth + 1],
            .quirks = doc.quirks,
            .document_lang = doc.document_lang,
        };
    }

    /// The first walk: each element entered, each closed once its
    /// children are; with `every_way`, `:has()` answered by `everyWay`.
    fn first(walk: *Walk, doc: *const Doc, registry: *Registry, every_way: bool) !void {
        var stack: [16]usize = undefined;
        var depth: usize = 0;
        for (0..doc.len) |k| {
            while (depth > doc.depths[k]) {
                depth -= 1;
                walk.close(doc, stack[depth]);
                registry.close(&walk.tree, 0);
            }
            _ = walk.enter(doc, k);
            if (every_way) enterEveryWay(registry, &walk.tree) else try registry.enter(test_memory, &walk.tree, 0);
            stack[depth] = k;
            depth += 1;
        }
        while (depth > 0) {
            depth -= 1;
            walk.close(doc, stack[depth]);
            registry.close(&walk.tree, 0);
        }
        walk.close(doc, null);
        registry.close(&walk.tree, 0);
    }
};

/// html(0) [lang=en]
///   head(1)
///   body(2)
///     div#main.a(3)
///       p.x(4)  p.y(5) [lang=fr-CA]  span(6)
///     div.b.B2(7) [dir rtl, type=Text, data-x="one two"]
///       ul(8)
///         li(9)  li.last(10) [hover]
///       input(11) [checked, type=CHECKBOX, lang=en-US]
///       svg(12)
///         foreignObject(13)
fn testDoc(doc: *Doc) void {
    doc.* = .{};
    doc.add(0, .{ .name = "html", .lang = "en" });
    doc.add(1, .{ .name = "head" });
    doc.add(1, .{ .name = "body" });
    doc.add(2, .{ .name = "div", .id = "main", .classes = &.{"a"} });
    doc.add(3, .{ .name = "p", .classes = &.{"x"} });
    doc.add(3, .{ .name = "p", .classes = &.{"y"}, .lang = "fr-CA" });
    doc.add(3, .{ .name = "span" });
    doc.add(2, .{
        .name = "div",
        .classes = &.{ "b", "B2" },
        .direction = .rtl,
        .attributes = &.{ .{ .name = "type", .value = "Text" }, .{ .name = "data-x", .value = "one two" } },
    });
    doc.add(3, .{ .name = "ul" });
    doc.add(4, .{ .name = "li" });
    doc.add(4, .{ .name = "li", .classes = &.{"last"}, .state = .{ .hover = true } });
    doc.add(3, .{
        .name = "input",
        .state = .{ .checked = true, .enabled = true },
        .attributes = &.{ .{ .name = "type", .value = "CHECKBOX" }, .{ .name = "lang", .value = "en-US" } },
    });
    doc.add(3, .{ .name = "svg", .namespace = element_zig.svg_namespace, .html = false });
    doc.add(4, .{ .name = "foreignObject", .namespace = element_zig.svg_namespace, .html = false });
    doc.finish();
}

const Options = struct {
    parse: selectors.ParseContext = .{},
    match: MatchContext = .{},
};

/// The elements a list matches, both walks done.
fn expectMatches(doc: *Doc, text: []const u8, options: Options, expected: []const usize) !void {
    var values = try syntax.read(test_memory, text, .{});
    defer values.deinit(test_memory);
    var list = (try selectors.parse(test_memory, &values, values.all(), options.parse)) orelse {
        std.debug.print("\"{s}\": not read\n", .{text});
        return error.TestUnexpectedResult;
    };
    defer list.deinit(test_memory);
    try expectListMatches(doc, &list, text, options.match, expected);
}

fn expectListMatches(doc: *Doc, list: *const SelectorList, text: []const u8, match: MatchContext, expected: []const usize) !void {
    var registry = Registry{};
    defer registry.deinit(test_memory);
    if (list.parent) |parent| try registry.add(test_memory, parent, null);
    try registry.add(test_memory, list, null);
    doc.clearMarks();
    var walk = Walk{};
    try walk.first(doc, &registry, false);
    var context = match;
    context.registry = &registry;
    var got: [Doc.max]usize = undefined;
    var n: usize = 0;
    for (0..doc.len) |k| {
        const place = walk.enter(doc, k);
        if (selectors.matches(list, &walk.tree, place, context)) {
            got[n] = k;
            n += 1;
        }
    }
    if (!std.mem.eql(usize, got[0..n], expected)) {
        std.debug.print("\"{s}\" matched {any}, expected {any}\n", .{ text, got[0..n], expected });
        return error.TestExpectedEqual;
    }
}

/// The recursion `Matcher.from` stands for, to check the loop against.
fn recursiveFrom(m: *const Matcher, c: *const Complex, i: u32, place: Place, anchor: ?Place) Result {
    const compounds = m.list.compoundsOf(c);
    if (!m.compound(&compounds[i], place, i + 1 == compounds.len)) return .failed_here;
    if (i == 0) {
        const to = anchor orelse return .matched;
        return if (related(m.tree, place, to, c.leading)) .matched else .failed_here;
    }
    const combinator = compounds[i].combinator;
    var candidate = step(m.tree, place, combinator);
    while (candidate) |next| : (candidate = step(m.tree, next, combinator)) {
        const result = recursiveFrom(m, c, i - 1, next, anchor);
        switch (result) {
            .matched, .failed => return result,
            else => {},
        }
        switch (combinator) {
            .next_sibling => return result,
            .child => return .failed_siblings,
            .later_sibling => if (result == .failed_siblings) return result,
            .descendant, .none => {},
        }
    }
    return switch (combinator) {
        .next_sibling, .later_sibling => .failed_siblings,
        else => .failed,
    };
}

test "selectors: the loop over compounds answers as the recursion it stands for" {
    var prng = std.Random.DefaultPrng.init(0x5e1ec7);
    const random = prng.random();
    const compounds = [_][]const u8{ "a", "b", "*", ".x", "a.x", "b:first-child", ":last-child" };
    const combinators = [_][]const u8{ " ", " > ", " + ", " ~ " };
    const leadings = [_][]const u8{ "", "> ", "+ ", "~ " };
    var text_buffer: [256]u8 = undefined;
    var doc: Doc = undefined;
    var compared: usize = 0;
    var matched: usize = 0;
    for (0..300) |_| {
        // A tree of a's and b's, some of class x.
        doc = .{};
        const n = random.intRangeAtMost(usize, 1, Doc.max);
        var depth: u32 = 0;
        for (0..n) |k| {
            if (k > 0) depth = random.intRangeAtMost(u32, 1, @min(depth + 1, 15));
            const classes: []const []const u8 = if (random.boolean()) &.{"x"} else &.{};
            doc.add(depth, .{ .name = if (random.boolean()) "a" else "b", .classes = classes });
        }
        doc.finish();
        for (0..20) |_| {
            // A selector of up to eight compounds, relative to the root
            // or not.
            const relative = random.boolean();
            var w = std.Io.Writer.fixed(&text_buffer);
            if (relative) try w.writeAll(leadings[random.uintLessThan(usize, leadings.len)]);
            for (0..random.intRangeAtMost(usize, 1, 8)) |j| {
                if (j > 0) try w.writeAll(combinators[random.uintLessThan(usize, combinators.len)]);
                try w.writeAll(compounds[random.uintLessThan(usize, compounds.len)]);
            }
            const text = w.buffered();
            var values = try syntax.read(test_memory, text, .{});
            defer values.deinit(test_memory);
            var list = (try selectors.parse(test_memory, &values, values.all(), .{ .relative = if (relative) .scope else .none })) orelse {
                std.debug.print("\"{s}\": not read\n", .{text});
                return error.TestUnexpectedResult;
            };
            defer list.deinit(test_memory);
            var walk = Walk{};
            for (0..doc.len) |k| {
                const place = walk.enter(&doc, k);
                const m = Matcher.of(&list, &walk.tree, .{});
                for (list.items()) |*c| {
                    const anchor: ?Place = if (c.leading == .none) null else .{ .depth = 0 };
                    const last = c.compounds.count - 1;
                    const expected = recursiveFrom(&m, c, last, place, anchor);
                    const got = m.from(c, last, place, anchor);
                    if (got != expected) {
                        std.debug.print("\"{s}\" at element {d} of {d}: {s}, the recursion {s}\n", .{ text, k, doc.len, @tagName(got), @tagName(expected) });
                        return error.TestExpectedEqual;
                    }
                    compared += 1;
                    if (got == .matched) matched += 1;
                }
            }
        }
    }
    // Enough of them matched for the comparison to mean something.
    try testing.expect(matched * 20 > compared);
}

/// `Matcher.each` as it was before `Tried`, every way through walked:
/// what the test below compares it with.
fn everyWay(m: *const Matcher, c: *const Complex, i: u32, place: Place, anchors: *const Anchors) void {
    const compounds = m.list.compoundsOf(c);
    if (!m.compound(&compounds[i], place, i + 1 == compounds.len)) return;
    if (i == 0) return anchors.mark(place);
    const combinator = compounds[i].combinator;
    const many = combinator == .descendant or combinator == .later_sibling;
    var candidate = step(m.tree, place, combinator);
    while (candidate) |next| : (candidate = if (many) step(m.tree, next, combinator) else null) {
        everyWay(m, c, i - 1, next, anchors);
    }
}

/// `Registry.enter` with `everyWay`.
fn enterEveryWay(registry: *const Registry, tree: *const Tree) void {
    if (tree.open.len == 0) return;
    const subject = Place{ .depth = @intCast(tree.open.len - 1) };
    for (registry.has.items()) |question| {
        const list = &registry.entries.items()[question.entry].list;
        const m = Matcher.of(list, tree, .{ .registry = registry });
        const pc = &list.simples[question.simple].pseudo_class;
        for (list.listOf(pc.list)) |*c| {
            if (c.invalid) continue;
            const anchors = Anchors{ .tree = tree, .leading = c.leading, .bit = question.bit, .descendants = question.descendants };
            everyWay(&m, c, c.compounds.count - 1, subject, &anchors);
        }
    }
}

test "selectors: :has() tries each element once, and marks what every way through would" {
    var prng = std.Random.DefaultPrng.init(0x4a5_7e1);
    const random = prng.random();
    const compounds = [_][]const u8{ "a", "b", "*", ".x", "a.x", "b:first-child", ":last-child" };
    const combinators = [_][]const u8{ " ", " > ", " + ", " ~ " };
    const leadings = [_][]const u8{ "", "> ", "+ ", "~ " };
    var text_buffer: [512]u8 = undefined;
    var doc: Doc = undefined;
    var compared: usize = 0;
    var marked: usize = 0;
    for (0..300) |_| {
        // A tree of a's and b's, some of class x.
        doc = .{};
        const n = random.intRangeAtMost(usize, 1, Doc.max);
        var depth: u32 = 0;
        for (0..n) |k| {
            if (k > 0) depth = random.intRangeAtMost(u32, 1, @min(depth + 1, 15));
            const classes: []const []const u8 = if (random.boolean()) &.{"x"} else &.{};
            doc.add(depth, .{ .name = if (random.boolean()) "a" else "b", .classes = classes });
        }
        doc.finish();
        for (0..20) |_| {
            // A :has() of one to three selectors of up to eight
            // compounds each.
            var w = std.Io.Writer.fixed(&text_buffer);
            try w.writeAll(":has(");
            for (0..random.intRangeAtMost(usize, 1, 3)) |r| {
                if (r > 0) try w.writeAll(", ");
                try w.writeAll(leadings[random.uintLessThan(usize, leadings.len)]);
                for (0..random.intRangeAtMost(usize, 1, 8)) |j| {
                    if (j > 0) try w.writeAll(combinators[random.uintLessThan(usize, combinators.len)]);
                    try w.writeAll(compounds[random.uintLessThan(usize, compounds.len)]);
                }
            }
            try w.writeAll(")");
            const text = w.buffered();
            var values = try syntax.read(test_memory, text, .{});
            defer values.deinit(test_memory);
            var list = (try selectors.parse(test_memory, &values, values.all(), .{})) orelse {
                std.debug.print("\"{s}\": not read\n", .{text});
                return error.TestUnexpectedResult;
            };
            defer list.deinit(test_memory);
            var registry = Registry{};
            defer registry.deinit(test_memory);
            try registry.add(test_memory, &list, null);
            var walk = Walk{};
            doc.clearMarks();
            try walk.first(&doc, &registry, true);
            const expected = doc.marks;
            doc.clearMarks();
            try walk.first(&doc, &registry, false);
            for (0..doc.len) |k| {
                if (!std.mem.eql(u32, &doc.marks[k], &expected[k])) {
                    std.debug.print("\"{s}\" at element {d} of {d}: marks {x}, every way {x}\n", .{ text, k, doc.len, doc.marks[k][0], expected[k][0] });
                    return error.TestExpectedEqual;
                }
                compared += 1;
                if (expected[k][0] != 0) marked += 1;
            }
        }
    }
    // Enough of them marked for the comparison to mean something.
    try testing.expect(marked * 20 > compared);
}

// A selector of more compounds than a recursion over them would have
// stack for - one deeper for each element it steps to - matched with the
// same stack as one of a few: ten thousand siblings, and five thousand
// compounds that each step to the one before.
test "selectors: five thousand compounds over ten thousand siblings on a stack of 64 KiB" {
    const siblings = 10_000;
    const compounds = 5_000;
    const elements = try testing.allocator.alloc(Element, siblings + 1);
    defer testing.allocator.free(elements);
    elements[0] = .{ .name = "r", .root = true };
    for (elements[1..]) |*e| e.* = .{ .name = "a" };
    const before = try testing.allocator.alloc(*const Element, siblings - 1);
    defer testing.allocator.free(before);
    for (before, 0..) |*b, i| b.* = &elements[1 + i];
    const open = [_]*const Element{ &elements[0], &elements[siblings] };
    const levels = [_][]const *const Element{ &.{}, before };
    const tree = Tree{ .open = &open, .before = &levels };
    const text = try testing.allocator.alloc(u8, compounds * 4);
    defer testing.allocator.free(text);
    for ([_][]const u8{ " ~ ", " + " }) |combinator| {
        var len: usize = 1;
        text[0] = 'a';
        for (1..compounds) |_| {
            @memcpy(text[len..][0..combinator.len], combinator);
            len += combinator.len;
            text[len] = 'a';
            len += 1;
        }
        var values = try syntax.read(test_memory, text[0..len], .{});
        defer values.deinit(test_memory);
        var list = (try selectors.parse(test_memory, &values, values.all(), .{})).?;
        defer list.deinit(test_memory);
        const Run = struct {
            fn run(l: *const SelectorList, t: *const Tree, answer: *bool) void {
                answer.* = matches(l, t, .{ .depth = 1 }, .{});
            }
        };
        var answer = false;
        const thread = try std.Thread.spawn(.{ .stack_size = 64 * 1024 }, Run.run, .{ &list, &tree, &answer });
        thread.join();
        try testing.expect(answer);
    }
}

test "selectors: combinators" {
    var doc: Doc = undefined;
    testDoc(&doc);
    try expectMatches(&doc, "div p", .{}, &.{ 4, 5 });
    try expectMatches(&doc, "body > div", .{}, &.{ 3, 7 });
    try expectMatches(&doc, "p + p", .{}, &.{5});
    try expectMatches(&doc, "p ~ span", .{}, &.{6});
    try expectMatches(&doc, "p ~ *", .{}, &.{ 5, 6 });
    try expectMatches(&doc, "#main > :nth-child(2)", .{}, &.{5});
    try expectMatches(&doc, ".a > p.y", .{}, &.{5});
    try expectMatches(&doc, "html .b li", .{}, &.{ 9, 10 });
    try expectMatches(&doc, "head + body div", .{}, &.{ 3, 7 });
    try expectMatches(&doc, "head ~ * li", .{}, &.{ 9, 10 });
    try expectMatches(&doc, "div div", .{}, &.{});
    try expectMatches(&doc, "html > body > div > ul > li + li", .{}, &.{10});
    try expectMatches(&doc, "div > * + ul > li", .{}, &.{});
    try expectMatches(&doc, ".a ~ div > ul li", .{}, &.{ 9, 10 });
    try expectMatches(&doc, ":not(.a) > p", .{}, &.{});
    try expectMatches(&doc, ":is(.a, .b) > *", .{}, &.{ 4, 5, 6, 8, 11, 12 });
    try expectMatches(&doc, ":where(.a) p, li.last", .{}, &.{ 4, 5, 10 });
    try expectMatches(&doc, ":is(:unknown, p.y)", .{}, &.{5});
}

test "selectors: pseudo-classes and attributes" {
    var doc: Doc = undefined;
    testDoc(&doc);
    try expectMatches(&doc, ":root", .{}, &.{0});
    try expectMatches(&doc, "li:first-child", .{}, &.{9});
    try expectMatches(&doc, "li:last-child", .{}, &.{10});
    try expectMatches(&doc, ":only-child", .{}, &.{ 0, 13 });
    try expectMatches(&doc, ":empty", .{}, &.{ 1, 4, 5, 6, 9, 10, 11, 13 });
    try expectMatches(&doc, ":first-of-type", .{}, &.{ 0, 1, 2, 3, 4, 6, 8, 9, 11, 12, 13 });
    try expectMatches(&doc, "p:nth-of-type(2), div:nth-last-of-type(1)", .{}, &.{ 5, 7 });
    try expectMatches(&doc, ":nth-last-child(1)", .{}, &.{ 0, 2, 6, 7, 10, 12, 13 });
    try expectMatches(&doc, ":nth-child(odd of p)", .{}, &.{4});
    try expectMatches(&doc, ":nth-child(2 of p, span)", .{}, &.{5});
    try expectMatches(&doc, ":nth-child(-n+1)", .{}, &.{ 0, 1, 3, 4, 8, 9, 13 });
    try expectMatches(&doc, ":lang(fr)", .{}, &.{5});
    try expectMatches(&doc, ":lang(fr-CA), :lang(\"*-ca\")", .{}, &.{5});
    try expectMatches(&doc, ":lang(fr-FR)", .{}, &.{});
    try expectMatches(&doc, ":lang(en)", .{}, &.{ 0, 1, 2, 3, 4, 6, 7, 8, 9, 10, 11, 12, 13 });
    try expectMatches(&doc, ":dir(rtl)", .{}, &.{7});
    try expectMatches(&doc, "[type=text]", .{}, &.{7});
    try expectMatches(&doc, "[TYPE=checkbox]", .{}, &.{11});
    try expectMatches(&doc, "[type=text s]", .{}, &.{});
    try expectMatches(&doc, "[data-x~=two], [data-x~=\"\"]", .{}, &.{7});
    try expectMatches(&doc, "[data-x^=one][data-x$=wo][data-x*=\"e t\"]", .{}, &.{7});
    try expectMatches(&doc, "[data-x^=\"\"]", .{}, &.{});
    try expectMatches(&doc, "[lang|=en]", .{}, &.{11});
    try expectMatches(&doc, "[data-x=\"ONE TWO\" i]", .{}, &.{7});
    try expectMatches(&doc, "[data-x=\"ONE TWO\"]", .{}, &.{});
    try expectMatches(&doc, "li:hover, :checked, :enabled", .{}, &.{ 10, 11 });
    try expectMatches(&doc, ":read-write, :visited, :active-view-transition", .{}, &.{});
    try expectMatches(&doc, "foreignObject", .{}, &.{13});
    try expectMatches(&doc, "foreignobject", .{}, &.{});
    try expectMatches(&doc, "DIV", .{}, &.{ 3, 7 });
    try expectMatches(&doc, ".B2", .{}, &.{7});
    try expectMatches(&doc, ".b2, #MAIN", .{}, &.{});
    doc.quirks = true;
    try expectMatches(&doc, ".b2, #MAIN", .{}, &.{ 3, 7 });
    doc.quirks = false;

    const prefixes = [_]selectors.Namespaces.Prefix{.{ .prefix = "s", .url = element_zig.svg_namespace }};
    const html_default = selectors.ParseContext{ .namespaces = .{ .default = element_zig.html_namespace, .prefixes = &prefixes } };
    try expectMatches(&doc, "svg, s|svg, *|foreignObject, |svg", .{ .parse = html_default }, &.{ 12, 13 });
    try expectMatches(&doc, "svg", .{ .parse = .{ .namespaces = .{ .default = element_zig.html_namespace } } }, &.{});
}

test "selectors: :scope, @scope and &" {
    var doc: Doc = undefined;
    testDoc(&doc);
    try expectMatches(&doc, ":scope", .{}, &.{0});
    try expectMatches(&doc, ":scope > p", .{ .match = .{ .scope = 2 } }, &.{ 4, 5 });
    try expectMatches(&doc, "> p, > ul", .{ .parse = .{ .relative = .scope }, .match = .{ .scope = 2 } }, &.{ 4, 5, 8 });
    try expectMatches(&doc, "li", .{ .parse = .{ .relative = .scope }, .match = .{ .scope = 3 } }, &.{ 9, 10 });
    try expectMatches(&doc, "& > p", .{ .match = .{ .scope = 2 } }, &.{ 4, 5 });

    var values = try syntax.read(test_memory, ".a, .b", .{});
    defer values.deinit(test_memory);
    var parent = (try selectors.parse(test_memory, &values, values.all(), .{})).?;
    defer parent.deinit(test_memory);
    try expectMatches(&doc, "> p, ul", .{ .parse = .{ .parent = &parent, .relative = .nesting } }, &.{ 4, 5, 8 });
    try expectMatches(&doc, "&.b, & + &", .{ .parse = .{ .parent = &parent, .relative = .nesting } }, &.{7});
}

test "selectors: @scope's limit" {
    var doc: Doc = undefined;
    testDoc(&doc);
    var values = try syntax.read(test_memory, "ul, :scope > svg > *", .{});
    defer values.deinit(test_memory);
    var limit = (try selectors.parse(test_memory, &values, values.all(), .{ .relative = .scope, .pseudo_elements = false })).?;
    defer limit.deinit(test_memory);
    var root_values = try syntax.read(test_memory, ":scope", .{});
    defer root_values.deinit(test_memory);
    var at_root = (try selectors.parse(test_memory, &root_values, root_values.all(), .{ .relative = .scope })).?;
    defer at_root.deinit(test_memory);
    var walk = Walk{};
    // The root is div.b (7), at depth 2.
    const in = [_]struct { usize, bool }{ .{ 7, true }, .{ 8, false }, .{ 9, false }, .{ 11, true }, .{ 12, true }, .{ 13, false } };
    for (in) |case| {
        const place = walk.enter(&doc, case[0]);
        try testing.expectEqual(case[1], inScope(&limit, &walk.tree, place, 2, .{}));
        try testing.expect(inScope(null, &walk.tree, place, 2, .{}));
        try testing.expect(!inScope(&at_root, &walk.tree, place, 2, .{}));
    }
    try testing.expect(!inScope(null, &walk.tree, walk.enter(&doc, 2), 2, .{}));
}

test "selectors: pseudo-elements" {
    var doc: Doc = undefined;
    testDoc(&doc);
    try expectMatches(&doc, "p::before", .{}, &.{});
    try expectMatches(&doc, "p::before, p.x:before", .{ .match = .{ .pseudo = .{ .element = .before } } }, &.{ 4, 5 });
    try expectMatches(&doc, "p", .{ .match = .{ .pseudo = .{ .element = .before } } }, &.{});
    try expectMatches(&doc, "p::after", .{ .match = .{ .pseudo = .{ .element = .before } } }, &.{});
    try expectMatches(&doc, "p::before:hover", .{ .match = .{ .pseudo = .{ .element = .before } } }, &.{});
    // `::part()` and `::slotted()` ask the cascade for the element they
    // reach: without, nothing.
    try expectMatches(&doc, "#main::part(x)", .{}, &.{});
    try expectMatches(&doc, "*::slotted(*)", .{}, &.{});
    try expectMatches(&doc, ":root::highlight(h)", .{ .match = .{ .pseudo = .{ .element = .highlight, .name = "h" } } }, &.{0});
    try expectMatches(&doc, ":root::view-transition-old(*), :root::view-transition-old(t.c)", .{ .match = .{ .pseudo = .{ .element = .view_transition_old, .name = "t" } } }, &.{0});
}

/// Whether a selector read from `text` matches `place` in `tree`.
fn matchesText(text: []const u8, tree: *const Tree, place: Place, context: MatchContext) !bool {
    var values = try syntax.read(test_memory, text, .{});
    defer values.deinit(test_memory);
    var list = (try selectors.parse(test_memory, &values, values.all(), .{})) orelse {
        std.debug.print("\"{s}\": not read\n", .{text});
        return error.TestUnexpectedResult;
    };
    defer list.deinit(test_memory);
    return selectors.matches(&list, tree, place, context);
}

test "selectors: shadow trees (row 19) - the host featureless, :host(), :host-context(), ::slotted(), ::part()" {
    const big = [_][]const u8{"big"};
    const dark = [_][]const u8{"dark"};
    const a = [_][]const u8{"a"};
    // <div.dark> <x-host.big> [ <slot> <b> ] <p.a></x-host> </div>: the
    // p assigned to the slot.
    const outer = Element{ .name = "div", .classes = &dark, .root = true };
    const host = Element{ .name = "x-host", .classes = &big };
    const slot = Element{ .name = "slot" };
    const b = Element{ .name = "b", .index = 2, .count = 2 };
    const p = Element{ .name = "p", .classes = &a };
    const none = [_]*const Element{};
    // The host in its own tree, and the elements above it.
    const host_open = [_]*const Element{ &outer, &host };
    const host_before = [_][]const *const Element{ &none, &none };
    const host_tree = Tree{ .open = &host_open, .before = &host_before };
    const flat = [_]*const Element{ &outer, &host };
    const flat_before = [_][]const *const Element{ &none, &none };
    const about = element_zig.Host{ .tree = &host_tree, .flat = &flat, .none_before = &flat_before };
    // The shadow tree, its host at the top.
    const slot_first = [_]*const Element{&slot};
    const shadow_open = [_]*const Element{ &host, &b };
    const shadow_before = [_][]const *const Element{ &none, &slot_first };
    const shadow = Tree{ .open = &shadow_open, .before = &shadow_before, .featureless_host = true, .host = &about };
    const at_host = Place{ .depth = 0 };
    const at_b = Place{ .depth = 1 };
    // The host, featureless.
    try testing.expect(try matchesText(":host", &shadow, at_host, .{}));
    try testing.expect(try matchesText(":host(.big)", &shadow, at_host, .{}));
    try testing.expect(try matchesText(":host(x-host)", &shadow, at_host, .{}));
    try testing.expect(!try matchesText(":host(.dark)", &shadow, at_host, .{}));
    try testing.expect(try matchesText(":host-context(.dark)", &shadow, at_host, .{}));
    try testing.expect(try matchesText(":host-context(.big)", &shadow, at_host, .{}));
    try testing.expect(!try matchesText(":host-context(.a)", &shadow, at_host, .{}));
    try testing.expect(try matchesText(":is(:host)", &shadow, at_host, .{}));
    try testing.expect(try matchesText(":where(:host(.big), .x)", &shadow, at_host, .{}));
    for ([_][]const u8{ "*", "x-host", ".big", ":host.big", ":host[class]", ":host:is(.big)", ":not(:host)", ":host:not(.x)", "div :host", ":host :host" }) |text| {
        testing.expect(!try matchesText(text, &shadow, at_host, .{})) catch |err| {
            std.debug.print("\"{s}\" matched the host\n", .{text});
            return err;
        };
    }
    // The tree below it.
    try testing.expect(try matchesText(":host > b", &shadow, at_b, .{}));
    try testing.expect(try matchesText(":host(.big) b", &shadow, at_b, .{}));
    try testing.expect(try matchesText(":host-context(div.dark) b", &shadow, at_b, .{}));
    try testing.expect(try matchesText("slot + b", &shadow, at_b, .{}));
    try testing.expect(!try matchesText("x-host b", &shadow, at_b, .{}));
    try testing.expect(!try matchesText(".dark b", &shadow, at_b, .{}));
    try testing.expect(!try matchesText(":host", &shadow, at_b, .{}));
    // `:host` in a tree with no host above it matches nothing.
    try testing.expect(!try matchesText(":host", &host_tree, .{ .depth = 1 }, .{}));

    // The p as the slot's: in its own tree, the host's child.
    const p_open = [_]*const Element{ &outer, &host, &p };
    const p_before = [_][]const *const Element{ &none, &none, &none };
    const p_tree = Tree{ .open = &p_open, .before = &p_before };
    const to_p = Target{ .tree = &p_tree, .place = .{ .depth = 2 } };
    const slot_open = [_]*const Element{ &host, &slot };
    const slot_before = [_][]const *const Element{ &none, &none };
    const slot_tree = Tree{ .open = &slot_open, .before = &slot_before, .featureless_host = true, .host = &about };
    const at_slot = Place{ .depth = 1 };
    const slotted = MatchContext{ .slotted = to_p };
    try testing.expect(try matchesText("::slotted(p)", &slot_tree, at_slot, slotted));
    try testing.expect(try matchesText("::slotted(.a)", &slot_tree, at_slot, slotted));
    try testing.expect(try matchesText("slot::slotted(:first-child)", &slot_tree, at_slot, slotted));
    try testing.expect(try matchesText(":host(.big) ::slotted(*)", &slot_tree, at_slot, slotted));
    try testing.expect(try matchesText(":host > slot::slotted(p)", &slot_tree, at_slot, slotted));
    try testing.expect(try matchesText("::slotted(:not(span))", &slot_tree, at_slot, slotted));
    try testing.expect(!try matchesText("::slotted(span)", &slot_tree, at_slot, slotted));
    try testing.expect(!try matchesText("b::slotted(p)", &slot_tree, at_slot, slotted));
    try testing.expect(!try matchesText("slot", &slot_tree, at_slot, slotted));
    try testing.expect(!try matchesText("::slotted(p)", &slot_tree, at_slot, .{}));
    // As the slot's `::before`: the element styled must be named so.
    var before = slotted;
    before.pseudo = .{ .element = .before };
    try testing.expect(try matchesText("::slotted(p)::before", &slot_tree, at_slot, before));
    try testing.expect(!try matchesText("::slotted(p)", &slot_tree, at_slot, before));

    // The b as a part of the host's tree, named `label` and `x`; seen
    // from the host's tree, and from its own with `:host::part()`.
    const names = [_][]const u8{ "label", "x" };
    const part = MatchContext{ .part = .{ .target = .{ .tree = &shadow, .place = at_b }, .names = &names } };
    const at_host_outside = Place{ .depth = 1 };
    try testing.expect(try matchesText("::part(label)", &host_tree, at_host_outside, part));
    try testing.expect(try matchesText("x-host.big::part(x label)", &host_tree, at_host_outside, part));
    try testing.expect(try matchesText(".dark > x-host::part(label)", &host_tree, at_host_outside, part));
    try testing.expect(try matchesText("::part(label):not(:hover)", &host_tree, at_host_outside, part));
    try testing.expect(!try matchesText("::part(label):hover", &host_tree, at_host_outside, part));
    try testing.expect(!try matchesText("::part(label y)", &host_tree, at_host_outside, part));
    try testing.expect(!try matchesText("div::part(label)", &host_tree, at_host_outside, part));
    try testing.expect(!try matchesText("x-host", &host_tree, at_host_outside, part));
    try testing.expect(try matchesText(":host::part(label)", &shadow, at_host, part));
    try testing.expect(try matchesText(":host(.big)::part(x)", &shadow, at_host, part));
    try testing.expect(!try matchesText("::part(label)", &shadow, at_host, part));
    try testing.expect(!try matchesText("::part(label)", &host_tree, at_host_outside, .{}));
}

test "selectors: :has() over two walks" {
    var doc: Doc = undefined;
    testDoc(&doc);
    try expectMatches(&doc, "div:has(p)", .{}, &.{3});
    try expectMatches(&doc, "div:has(> ul li)", .{}, &.{7});
    try expectMatches(&doc, ":has(> li.last)", .{}, &.{8});
    try expectMatches(&doc, "p:has(+ p)", .{}, &.{4});
    try expectMatches(&doc, "p:has(~ span)", .{}, &.{ 4, 5 });
    try expectMatches(&doc, ":has(+ div)", .{}, &.{3});
    try expectMatches(&doc, "body:has(.last)", .{}, &.{2});
    try expectMatches(&doc, ":has(.y)", .{}, &.{ 0, 2, 3 });
    try expectMatches(&doc, "li:has(.zzz)", .{}, &.{});
    try expectMatches(&doc, "div:not(:has(span))", .{}, &.{7});
    try expectMatches(&doc, ":is(:has(> .y), .b)", .{}, &.{ 3, 7 });
    try expectMatches(&doc, ":has(> p, > li)", .{}, &.{ 3, 8 });
    try expectMatches(&doc, "body :has(li)", .{}, &.{ 7, 8 });
    try expectMatches(&doc, ":has(.a ~ div li)", .{}, &.{ 0, 2 });
    try expectMatches(&doc, ":has(:nth-child(2 of li))", .{}, &.{ 0, 2, 7, 8 });
    // Without the first walk's marks, `:has()` matches nothing.
    var values = try syntax.read(test_memory, "div:has(p)", .{});
    defer values.deinit(test_memory);
    var list = (try selectors.parse(test_memory, &values, values.all(), .{})).?;
    defer list.deinit(test_memory);
    var walk = Walk{};
    try testing.expect(!selectors.matches(&list, &walk.tree, walk.enter(&doc, 3), .{}));
}

test "selectors: :nth-last-child(... of S) over two walks" {
    var doc: Doc = undefined;
    testDoc(&doc);
    try expectMatches(&doc, "p:nth-last-child(1 of p)", .{}, &.{5});
    try expectMatches(&doc, ":nth-last-child(2 of li)", .{}, &.{9});
    try expectMatches(&doc, ":nth-last-child(1 of .x, span)", .{}, &.{6});
    try expectMatches(&doc, ":nth-last-child(odd of div)", .{}, &.{7});
    try expectMatches(&doc, ":nth-last-child(1 of :nth-last-child(n+2))", .{}, &.{ 1, 3, 5, 9, 11 });
    try expectMatches(&doc, ":nth-last-child(1 of :has(li))", .{}, &.{ 0, 2, 7, 8 });
    try expectMatches(&doc, ":nth-last-child(1 of :nth-last-child(2 of p, span))", .{}, &.{5});
}

test "selectors: questions of several lists" {
    var doc: Doc = undefined;
    testDoc(&doc);
    var one_values = try syntax.read(test_memory, ":has(.x), :nth-last-child(1 of li)", .{});
    defer one_values.deinit(test_memory);
    var one = (try selectors.parse(test_memory, &one_values, one_values.all(), .{})).?;
    defer one.deinit(test_memory);
    var two_values = try syntax.read(test_memory, ":has(> li)", .{});
    defer two_values.deinit(test_memory);
    var two = (try selectors.parse(test_memory, &two_values, two_values.all(), .{})).?;
    defer two.deinit(test_memory);

    var registry = Registry{};
    defer registry.deinit(test_memory);
    try registry.add(test_memory, &one, null);
    try registry.add(test_memory, &two, null);
    try registry.add(test_memory, &one, null);
    try testing.expectEqual(3, registry.bits);
    try testing.expectEqual(1, registry.words());
    try testing.expectEqual(0, registry.baseOf(&one).?);
    try testing.expectEqual(2, registry.baseOf(&two).?);

    var walk = Walk{};
    try walk.first(&doc, &registry, false);
    const context = MatchContext{ .registry = &registry };
    var got: [Doc.max]bool = @splat(false);
    for (0..doc.len) |k| {
        const place = walk.enter(&doc, k);
        got[k] = selectors.matches(&two, &walk.tree, place, context);
        try testing.expectEqual(k == 0 or k == 2 or k == 3 or k == 10, selectors.matches(&one, &walk.tree, place, context));
    }
    try testing.expect(got[8] and !got[7] and !got[3]);
}

test "selectors: the Bloom filter" {
    var doc: Doc = undefined;
    testDoc(&doc);
    var bloom = Bloom{};
    for ([_]usize{ 0, 2, 7, 8 }) |k| bloom.push(&doc.elements[k]);
    var values = try syntax.read(test_memory, ".b li, .a li, #main li, html li, ul > li, p ~ li, DIV.B li, .B2 > ul > li, nav li", .{});
    defer values.deinit(test_memory);
    var list = (try selectors.parse(test_memory, &values, values.all(), .{})).?;
    defer list.deinit(test_memory);
    const expected = [_]bool{ true, false, false, true, true, true, true, true, false };
    for (list.items(), expected) |*complex, may| {
        try testing.expectEqual(may, bloom.mayMatch(complex));
        try testing.expectEqual(may, bloom.mayMatchHashes(complex.ancestors));
    }
    bloom.pop(&doc.elements[8]);
    bloom.pop(&doc.elements[7]);
    try testing.expect(!bloom.mayMatch(&list.items()[0]));
    try testing.expect(bloom.mayMatch(&list.items()[3]));
    bloom.clear();
    try testing.expect(!bloom.mayMatch(&list.items()[3]));
}

test "selectors: An+B and language ranges" {
    try testing.expect(nth(2, 1, 1) and nth(2, 1, 3) and !nth(2, 1, 2));
    try testing.expect(nth(-1, 3, 1) and nth(-1, 3, 3) and !nth(-1, 3, 4));
    try testing.expect(nth(0, 5, 5) and !nth(0, 5, 4));
    try testing.expect(!nth(3, 5, 2) and nth(3, 5, 8));
    try testing.expect(langMatches("de-DE", "de-Latn-DE"));
    try testing.expect(langMatches("de-*-DE", "de-Latn-DE"));
    try testing.expect(!langMatches("de-DE", "de-x-DE"));
    try testing.expect(langMatches("*-CH", "fr-CH"));
    try testing.expect(!langMatches("en-US", "en"));
    try testing.expect(langMatches("EN", "en-gb"));
}
