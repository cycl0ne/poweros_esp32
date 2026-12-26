// SPDX-License-Identifier: MIT
//! What a press and a key do on a page by default, as a browser does it
//! with no script (html.library 1.6, E46): the focus moved to what was
//! pressed, or along the page's order by Tab; a checkbox ticked, a radio
//! button chosen, a range set, a `<details>` opened and closed by its
//! `<summary>`, a `<label>`'s field done as if pressed itself, a form
//! reset or sent - checked first, its fields that are not valid shown
//! so -, an option of a list chosen, a link followed, a file field
//! asking for files; text typed into a field, the caret moved and text
//! marked with the arrows, Home and End, Enter sending the form a field
//! is in (§4.10.21.2's implicit submission). In a field set down a
//! column the arrows are turned with it, and a press finds its place
//! along it (since 1.32).
//!
//! The pointer marks text in the field with the focus (`MarkField`,
//! since 1.36) as Blink's does: a drag or a press with Shift from where
//! the mark is anchored to the point, a second press a word - Unicode's
//! (UAX #29), with Blink's stops at a colon and at a full stop between
//! letters -, a third its line of text or its paragraph; a drag after
//! either grows the mark by whole words or paragraphs.
//!
//! What is marked in a field is the program's to copy (`FieldMarkText`)
//! and text the program's to put in (`InsertFieldText`, since 1.37) - a
//! paste -, taken as Blink's fields take what is typed and pasted: a
//! line of text's line breaks each a space, but those at its end; a
//! number field's characters those of a number, where one may stand;
//! `maxlength` counted in UTF-16 code units.
//!
//! Dialogs and popovers (HTML's §4.11.4, §6.12) are shown and hidden by
//! the buttons that name them - `commandfor` with `command`
//! (`show-modal`, `close`, `request-close`, `toggle-popover`,
//! `show-popover`, `hide-popover`), `popovertarget` with
//! `popovertargetaction` -, a form of `method=dialog`, Escape (the one
//! shown last that a close request closes) and a press outside them
//! (light dismiss: `auto` popovers, a dialog `closedby=any`). A modal
//! dialog leaves the page under it inert - no press, no Tab -, gets the
//! focus as shown and gives it back as it goes.
//!
//! The focus is shown (`:focus-visible`, since 1.42) as Blink shows it:
//! in a field typed into - a line of text, a textarea - however it came
//! there; elsewhere where a key was given since the last press - Tab, or
//! any key after a press -, not after a press alone. The program's
//! focus (`SetNodeState`) is shown by the same rule.
//!
//! The page is styled and laid out again where anything changed.
//!
//! A select of one line opens its list by a press, Space or Alt and an
//! arrow; a press on an option there chooses it and closes the list,
//! Enter, Space, Escape and a press elsewhere close it.
//!
//! Not yet: a field's text scrolled to keep its caret in sight, a caret
//! on an empty line of a text field of lines, a hint popover kept apart
//! from auto ones.

const std = @import("std");
const mem = std.mem;
const ascii = std.ascii;
const numeral = @import("numeral");
const sdk_html = @import("sdk").html;
const tree = @import("../tree.zig");
const flat = @import("../flat.zig");
const walk = @import("../walk.zig");
const dom = @import("../dom.zig");
const states = @import("../states.zig");
const memory_mod = @import("../memory.zig");
const page_mod = @import("page.zig");
const forms_mod = @import("forms.zig");
const fields = @import("fields.zig");
const submit = @import("submit.zig");
const line = @import("line.zig");
const seam = @import("seam.zig");
const top_mod = @import("top.zig");
const box_mod = @import("box.zig");
const frame_mod = @import("frame.zig");
const scrolling = @import("scrolling.zig");
const scroll_boxes = @import("scroll_boxes.zig");
const paint = @import("paint.zig");
const media_mod = @import("media.zig");
const unicode = @import("sdk").unicode;
const UnicodeBase = @import("sdk").interface.unicode.UnicodeBase;
const utf8 = @import("sdk").utility.utf8;

const Page = page_mod.Page;
const Node = tree.Node;
const List = memory_mod.List;
const isHtml = tree.isHtml;

pub const Error = memory_mod.PageError;

const NONE = sdk_html.HTMLACT_NONE;
const CHANGED = sdk_html.HTMLACT_CHANGED;

// --- a press --------------------------------------------------------------------------

/// What a press on an element does: the element it is done to.
const Target = struct {
    kind: enum { none, disabled, control, link, summary, option, media },
    node: ?*const Node = null,
    /// Reached through a `<label>`.
    labelled: bool = false,
};

/// A press at (`x`, `y`) on `target` - in 64ths, the innermost element
/// there, or none -: what it does by default. `HTMLACT_*`.
pub fn activate(page: *Page, target: ?*const Node, x: i32, y: i32) Error!u32 {
    page.pending.clear();
    // A press: the focus it leaves shown only in a field typed into.
    page.keyboard_used = false;
    // A media element's menu open: a press on it is the element's,
    // wherever the menu is drawn - a sound's reaches out of its box -
    // (since 1.66).
    if (media_mod.menuAt(page, x, y)) |node| return finish(page, media_mod.press(page, node, x, y), NONE);
    var start = target;
    if (start) |s| if (s.kind != tree.ELEMENT) {
        start = flat.parentOf(s);
    };
    // A select's list open: a press on one of its options chooses it,
    // one on the select closes the list, one on the list's frame does
    // nothing; any other closes it, and does what it does.
    var changed = false;
    if (page.forms.picker) |select| {
        if (start) |s| {
            if (pickedOption(select, s)) |picked| {
                const option = picked orelse return NONE;
                try page.forms.choose(option, true);
                page.forms.picker = null;
                return finish(page, true, NONE);
            }
            if (s == select or selectButtonOf(s) == select) {
                if (!within(page, select, x, y)) return NONE;
                page.forms.picker = null;
                return finish(page, true, NONE);
            }
        }
        page.forms.picker = null;
        changed = true;
    }
    // A press on the backdrop of an element of the top layer - outside
    // its box - is on nothing of it.
    if (start) |s| if (page.top.has(s) and !within(page, s, x, y)) {
        start = null;
    };
    if (try lightDismiss(page, start)) changed = true;
    // Under a modal dialog the page is inert: a press there does nothing
    // more.
    if (start) |s| if (inert(page, s)) {
        start = null;
    };
    if (start == null and page.top.topModal() != null) return finish(page, changed, NONE);
    // A press on a scroll marker or button: its scroller scrolled, as
    // Chrome 159 does it (since 1.77); a button given the focus, a
    // marker leaving it nowhere - Tab goes on from its target.
    if (start != null) if (page.scrollBoxAt(x, y)) |sb| {
        if (try scroll_boxes.press(page, sb)) changed = true;
        if (scroll_boxes.focusOf(sb)) |f| {
            if (try setFocus(page, null, false)) changed = true;
            if (f.pseudo == .scroll_marker or f.pseudo == .column_scroll_marker) {
                page.tab_from = f.node;
            } else {
                page.scroll_focus = f;
                changed = true;
            }
        }
        return finish(page, changed, NONE);
    };
    const t = if (start) |s| targetOf(s) else Target{ .kind = .none };
    if (t.kind == .disabled) return finish(page, changed, NONE);
    // The focus: the field a label is for, else the nearest that takes
    // it, else none.
    const focus_to: ?*const Node = if (t.labelled) t.node else if (start) |s| try focusableAncestor(page, s) else null;
    if (try setFocus(page, focus_to, false)) changed = true;
    // A press elsewhere closes the menus of the media elements' controls
    // (since 1.66); on an element, its own does what its press says.
    if (media_mod.dismissMenus(page, if (t.kind == .media) t.node else null)) changed = true;
    var answer: u32 = NONE;
    switch (t.kind) {
        .none, .disabled => {},
        .link => {
            try sender(page).link(t.node.?, &page.pending);
            answer = sdk_html.HTMLACT_LINK;
        },
        .summary => {
            toggleDetails(page, t.node.?.parent.?);
            changed = true;
        },
        .option => {
            const option = t.node.?;
            const select = selectOf(option) orelse return finish(page, changed, NONE);
            const multiple = tree.attribute(select, "multiple") != null;
            if (!states.of(option).disabled) {
                try page.forms.choose(option, if (multiple) !forms_mod.selected(&page.forms, option) else true);
                changed = true;
            }
        },
        .control => {
            const node = t.node.?;
            const r = try press(page, node, x, y, t.labelled);
            changed = changed or r.changed;
            answer = r.answer;
        },
        .media => if (media_mod.press(page, t.node.?, x, y)) {
            changed = true;
        },
    }
    return finish(page, changed, answer);
}

const Pressed = struct { changed: bool = false, answer: u32 = NONE };

/// A place Tab goes to: an element, or a scroll marker or button
/// (`scroll`, since 1.77) in its scroller's place.
const Stop = struct { node: *const Node, scroll: ?scroll_boxes.Focus = null };

/// A field or a button pressed (or its label).
fn press(page: *Page, node: *const Node, x: i32, y: i32, labelled: bool) Error!Pressed {
    if (isHtml(node, .button)) return pressButton(page, node, buttonType(node), 0, 0);
    if (isHtml(node, .select)) {
        // A select of one line: its list opened.
        if (fields.isList(node) or labelled) return .{};
        page.forms.picker = node;
        return .{ .changed = true };
    }
    if (isHtml(node, .textarea)) {
        if (!labelled) placeCaret(page, node, x, y);
        return .{ .changed = true };
    }
    if (!isHtml(node, .input)) return .{};
    const t = states.inputType(node);
    if (mem.eql(u8, t, "checkbox")) {
        try page.forms.setChecked(node, !forms_mod.checked(&page.forms, node), true);
        return .{ .changed = true };
    }
    if (mem.eql(u8, t, "radio")) {
        if (forms_mod.checked(&page.forms, node)) return .{};
        try page.forms.setChecked(node, true, true);
        return .{ .changed = true };
    }
    if (mem.eql(u8, t, "range")) {
        if (labelled) return .{};
        // The press where it is in the box's layout: through the
        // transforms it is drawn with (since 1.61).
        const at = laidAt(page, node, x, y) orelse return .{};
        const r = at.box;
        // From its inline-start side, where its thumb starts: its left,
        // its right right to left (since 1.35); down a column (since
        // 1.32) its top, or its bottom where its inline-start side is
        // there.
        const column = columnOf(page, node);
        const along: [2]i32 = if (column != null) .{ at.y - r.y, r.height } else .{ at.x - r.x, r.width };
        if (along[1] <= 0) return .{};
        var share = std.math.clamp(@as(f64, @floatFromInt(along[0])) / @as(f64, @floatFromInt(along[1])), 0, 1);
        const back = if (column) |c| c.start_down else rtlOf(page, node);
        if (back) share = 1 - share;
        const lo = fields.number(tree.attributeValue(node, "min") orelse "0") orelse 0;
        var hi = fields.number(tree.attributeValue(node, "max") orelse "100") orelse 100;
        if (hi < lo) hi = lo;
        var room: [numeral.shortest_room]u8 = undefined;
        const text = numeral.shortest(lo + share * (hi - lo), &room);
        try page.forms.setValue(node, text, true);
        return .{ .changed = true };
    }
    if (mem.eql(u8, t, "file")) {
        page.pending.clear();
        page.pending.action = sdk_html.HTMLACT_FILE;
        page.pending.node = node;
        return .{ .answer = sdk_html.HTMLACT_FILE };
    }
    if (mem.eql(u8, t, "submit") or mem.eql(u8, t, "reset") or mem.eql(u8, t, "button")) return pressButton(page, node, t, 0, 0);
    if (mem.eql(u8, t, "image")) {
        // Where in it, through the transforms it is drawn with (since
        // 1.61).
        const at = laidAt(page, node, x, y);
        const ix = if (at) |a| @divTrunc(a.x - a.box.x, seam.unit) else 0;
        const iy = if (at) |a| @divTrunc(a.y - a.box.y, seam.unit) else 0;
        return pressButton(page, node, "submit", ix, iy);
    }
    if (isTextField(node)) {
        if (!labelled) placeCaret(page, node, x, y);
        return .{ .changed = true };
    }
    return .{};
}

/// A button pressed: a submit button sends its form, a reset button
/// resets it; any other - and one with no form - does what its
/// `commandfor` or `popovertarget` says.
fn pressButton(page: *Page, node: *const Node, kind: []const u8, x: i32, y: i32) Error!Pressed {
    if (forms_mod.formOwner(node)) |form| {
        if (std.ascii.eqlIgnoreCase(kind, "reset")) {
            page.forms.reset(form);
            return .{ .changed = true };
        }
        if (std.ascii.eqlIgnoreCase(kind, "submit")) return sendForm(page, form, node, x, y);
    }
    return .{ .changed = try invoke(page, node) };
}

/// A form sent by `submitter`: its fields checked first where neither
/// it nor the button says `novalidate` - one not valid stops it, all of
/// them then shown as the user's to judge, the focus on the first.
fn sendForm(page: *Page, form: *const Node, submitter: ?*const Node, x: i32, y: i32) Error!Pressed {
    const skip = tree.attribute(form, "novalidate") != null or (submitter != null and tree.attribute(submitter.?, "formnovalidate") != null);
    if (!skip) {
        if (try firstInvalid(page, form)) |bad| {
            try touchAll(page, form);
            _ = try setFocus(page, bad, true);
            return .{ .changed = true };
        }
    }
    const sent = try sender(page).send(form, submitter, x, y, &page.pending);
    if (!sent) {
        // `method=dialog`: the dialog it is in closed.
        var at = form.parent;
        while (at) |a| : (at = a.parent) {
            if (isHtml(a, .dialog)) return .{ .changed = try closeDialog(page, a) };
        }
        return .{};
    }
    return .{ .answer = sdk_html.HTMLACT_SUBMIT };
}

fn sender(page: *Page) submit.Sender {
    return .{
        .memory = page.memory,
        .forms = &page.forms,
        .resolve = if (page.options.fetch) |f| .{ .context = f.context, .resolve = f.resolve } else null,
        .files = page.options.files,
        .base = page.base,
    };
}

fn firstInvalid(page: *Page, form: *const Node) Error!?*const Node {
    var scratch: List(u8) = .{};
    defer scratch.deinit(page.memory);
    const root = tree.rootOf(form);
    var at = root.first;
    while (at) |n| : (at = tree.nextInTree(n, root)) {
        if (n.kind != tree.ELEMENT or forms_mod.formOwner(n) != form or !forms_mod.candidate(n)) continue;
        if (!(try forms_mod.validity(&page.forms, n, &scratch, page.memory)).valid()) return n;
    }
    return null;
}

/// Every field of a form made the user's (`:user-invalid`), as a form
/// that could not be sent makes them.
fn touchAll(page: *Page, form: *const Node) Error!void {
    const root = tree.rootOf(form);
    var at = root.first;
    while (at) |n| : (at = tree.nextInTree(n, root)) {
        if (n.kind != tree.ELEMENT or forms_mod.formOwner(n) != form) continue;
        try page.forms.touch(n);
    }
}

/// A `<details>` opened or closed.
fn toggleDetails(page: *Page, details: *const Node) void {
    const editable: *Node = @constCast(details);
    if (tree.attribute(details, "open") != null) {
        dom.removeAttribute(editable, "open");
    } else {
        openDetails(page, details);
    }
}

/// A `<details>` opened, and where it has a `name` the others of its
/// tree with that name closed: HTML's exclusive accordions (since 1.75).
pub fn openDetails(page: *Page, details: *const Node) void {
    _ = dom.setAttribute(tree.Doc.of(page.document), @constCast(details), "open", "");
    const name = tree.attributeValue(details, "name") orelse return;
    if (name.len == 0) return;
    const top = tree.rootOf(details);
    var at = top.first;
    while (at) |n| : (at = tree.nextInTree(n, top)) {
        if (n == details or !isHtml(n, .details) or tree.attribute(n, "open") == null) continue;
        const other = tree.attributeValue(n, "name") orelse continue;
        if (mem.eql(u8, other, name)) dom.removeAttribute(n, "open");
    }
}

/// HTML's ancestor revealing algorithm, as Chrome 159 runs it on going
/// to a place (since 1.75): each closed `<details>` `node` is in the
/// content of - not its summary - opened (`openDetails`), and `node` and
/// each element it is in with `hidden=until-found` shown, their
/// `hidden` taken away. Whether any changed.
pub fn revealAncestors(page: *Page, node: *const Node) bool {
    var changed = false;
    var child: ?*const Node = null;
    var at: ?*const Node = node;
    while (at) |a| : (at = a.parent) {
        defer child = a;
        if (a.kind != tree.ELEMENT) continue;
        if (tree.attributeValue(a, "hidden")) |v| if (ascii.eqlIgnoreCase(mem.trim(u8, v, " \t\n\r\x0C"), "until-found")) {
            dom.removeAttribute(@constCast(a), "hidden");
            changed = true;
        };
        if (child != null and isHtml(a, .details) and tree.attribute(a, "open") == null) {
            const c = child.?;
            if (!(isHtml(c, .summary) and firstSummary(a) == c)) {
                openDetails(page, a);
                changed = true;
            }
        }
    }
    return changed;
}

/// A `<details>`' first child that is a `<summary>`: its summary.
fn firstSummary(details: *const Node) ?*const Node {
    var c = details.first;
    while (c) |n| : (c = n.next) {
        if (isHtml(n, .summary)) return n;
    }
    return null;
}

/// The page laid out again where anything changed; `answer`, or
/// `HTMLACT_CHANGED` for a change alone.
fn finish(page: *Page, changed: bool, answer: u32) Error!u32 {
    page.pending.changed = changed;
    if (changed) {
        if (page.viewport) |v| try page.layOut(v[0], v[1]);
    }
    if (answer != NONE) return answer;
    return if (changed) CHANGED else NONE;
}

/// What a press on `start` is done to: the nearest element above it
/// that does something pressed - a field, a button, a link, a details'
/// summary, an option of a list -, a label's field; none.
fn targetOf(start: *const Node) Target {
    var at: ?*const Node = start;
    while (at) |a| : (at = flat.parentOf(a)) {
        if (a.kind != tree.ELEMENT) continue;
        if (a.space == tree.NS_SVG) {
            if (states.svgLinkAddress(a) != null) return .{ .kind = .link, .node = a };
            continue;
        }
        if (a.space != tree.NS_HTML) continue;
        switch (tree.tagIn(a)) {
            .input => {
                if (mem.eql(u8, states.inputType(a), "hidden")) continue;
                return control(a, false);
            },
            // A select's first child `<button>`: its button's content
            // where its appearance is `base-select` (since 1.77) - a
            // press on it is the select's.
            .button => if (selectButtonOf(a) == null) return control(a, false),
            .select, .textarea => return control(a, false),
            .option => if (selectOf(a)) |s| if (fields.isList(s)) {
                return if (states.of(s).disabled) .{ .kind = .disabled } else .{ .kind = .option, .node = a };
            },
            .a, .area => if (tree.attribute(a, "href") != null) return .{ .kind = .link, .node = a },
            .summary => if (isDetailsSummary(a)) return .{ .kind = .summary, .node = a },
            .label => if (labelledControl(a)) |c| return control(c, true),
            // A film's or a sound's controls (since 1.58).
            .video, .audio => if (media_mod.hasControls(a)) return .{ .kind = .media, .node = a },
            else => {},
        }
    }
    return .{ .kind = .none };
}

fn control(node: *const Node, labelled: bool) Target {
    if (states.of(node).disabled) return .{ .kind = .disabled };
    return .{ .kind = .control, .node = node, .labelled = labelled };
}

/// A label's field: the one its `for` names, else the first field in it.
fn labelledControl(label: *const Node) ?*const Node {
    if (tree.attributeValue(label, "for")) |id| {
        const found = tree.findId(tree.rootOf(label), id) orelse return null;
        return if (labelable(found)) found else null;
    }
    var at = label.first;
    while (at) |n| : (at = tree.nextInTree(n, label)) {
        if (labelable(n)) return n;
    }
    return null;
}

fn labelable(node: *const Node) bool {
    if (node.kind != tree.ELEMENT or node.space != tree.NS_HTML) return false;
    return switch (tree.tagIn(node)) {
        .button, .meter, .output, .progress, .select, .textarea => true,
        .input => !mem.eql(u8, states.inputType(node), "hidden"),
        else => false,
    };
}

/// A details' summary: its first child `<summary>`.
fn isDetailsSummary(summary: *const Node) bool {
    const details = summary.parent orelse return false;
    if (!isHtml(details, .details)) return false;
    var child = details.first;
    while (child) |c| : (child = c.next) {
        if (isHtml(c, .summary)) return c == summary;
    }
    return false;
}

fn selectOf(option: *const Node) ?*const Node {
    return fields.optionSelect(option);
}

/// A `<button>`'s type: `submit`, `reset` or `button`; with none, or
/// none it knows, `button` where it names a `commandfor` or a `command`,
/// else `submit` (its Auto state).
fn buttonType(node: *const Node) []const u8 {
    if (tree.attributeValue(node, "type")) |t| {
        if (std.ascii.eqlIgnoreCase(t, "submit")) return "submit";
        if (std.ascii.eqlIgnoreCase(t, "reset")) return "reset";
        if (std.ascii.eqlIgnoreCase(t, "button")) return "button";
    }
    if (tree.attribute(node, "commandfor") != null or tree.attribute(node, "command") != null) return "button";
    return "submit";
}

// --- the focus --------------------------------------------------------------------------

/// Whether an element takes the focus (HTML's focusable areas): a link,
/// a field or a button not disabled, a details' summary, one with a
/// `tabindex`, an element whose text may be edited.
fn focusable(node: *const Node) bool {
    if (node.kind != tree.ELEMENT) return false;
    if (node.space == tree.NS_SVG) return states.svgLinkAddress(node) != null;
    if (node.space != tree.NS_HTML) return false;
    const tag = tree.tagIn(node);
    const is_control = tag == .input or tag == .button or tag == .select or tag == .textarea;
    if (is_control and states.of(node).disabled) return false;
    if (tabIndex(node) != null) return true;
    return switch (tag) {
        .a, .area => tree.attribute(node, "href") != null,
        .input => !mem.eql(u8, states.inputType(node), "hidden"),
        .button, .select, .textarea, .iframe => true,
        .summary => isDetailsSummary(node),
        .audio, .video => tree.attribute(node, "controls") != null,
        else => states.of(node).read_write,
    };
}

/// Its `tabindex`, where that is an integer.
fn tabIndex(node: *const Node) ?i32 {
    const text = mem.trim(u8, tree.attributeValue(node, "tabindex") orelse return null, " \t\n\r\x0C");
    return std.fmt.parseInt(i32, text, 10) catch null;
}

/// What a press at `start` gives the focus to: the nearest element up
/// the flat tree that takes it; a host whose shadow root delegates the
/// focus (`shadowrootdelegatesfocus`) keeps it where it is in its tree
/// already, else gives it to its focus delegate, as the HTML standard
/// and Blink have it.
fn focusableAncestor(page: *Page, start: *const Node) Error!?*const Node {
    var at: ?*const Node = start;
    while (at) |a| : (at = flat.parentOf(a)) {
        if (delegatesFocus(a)) {
            if (page.user.focus) |f| if (f != a and flat.inShadowOf(a, f)) return f;
            if (try focusDelegate(page, a)) |inner| return inner;
        }
        if (focusable(a)) return a;
    }
    return null;
}

/// The element a host whose shadow root delegates the focus gives it to
/// (HTML's focus delegate): the first in its shadow tree that says
/// `autofocus`, else the first that takes the focus - a `tabindex`
/// below 0 too, as a press gives it, a host in the tree that delegates
/// the focus its own delegate -, shown; none.
fn focusDelegate(page: *Page, host: *const Node) Error!?*const Node {
    const m = page.memory;
    // The hosts being searched, the innermost last: in each its shadow
    // tree gone through once for `autofocus`, then once whole. A host
    // that gave none is not searched again.
    const Search = struct { root: *const Node, at: ?*const Node, autofocus: bool };
    var stack: List(Search) = .{};
    defer stack.deinit(m);
    var none: memory_mod.PointerMap(u8) = .{};
    defer none.deinit(m);
    try stack.append(m, .{ .root = host.shadow.?, .at = host.shadow.?.first, .autofocus = true });
    while (stack.len > 0) {
        const top = &stack.items()[stack.len - 1];
        const n = top.at orelse {
            if (top.autofocus) {
                top.autofocus = false;
                top.at = top.root.first;
                continue;
            }
            try none.put(m, top.root.host.?, 0);
            _ = stack.pop();
            continue;
        };
        top.at = tree.nextInTree(n, top.root);
        if (n.kind != tree.ELEMENT) continue;
        if (top.autofocus and tree.attribute(n, "autofocus") == null) continue;
        if (delegatesFocus(n)) {
            if (none.get(n) == null) try stack.append(m, .{ .root = n.shadow.?, .at = n.shadow.?.first, .autofocus = true });
        } else if (focusable(n) and page.nodeBox(n) != null) return n;
    }
    return null;
}

/// A shadow host whose shadow root delegates the focus.
fn delegatesFocus(node: *const Node) bool {
    const shadow = node.shadow orelse return false;
    return shadow.flags & sdk_html.HTMLNF_DELEGATES_FOCUS != 0;
}

/// The focus given to `node`, or taken away; the caret put in a text
/// field it comes to - at its end, its text marked where it came by the
/// keyboard. Whether that changed anything.
fn setFocus(page: *Page, node: ?*const Node, by_keyboard: bool) Error!bool {
    // A scroll marker's or button's focus given up (since 1.77).
    const had_scroll = page.scroll_focus != null;
    page.scroll_focus = null;
    page.tab_from = null;
    page.tab_ghost = null;
    if (page.user.focus == node) return showFocus(page) or had_scroll;
    // A textarea's caret and mark kept as it loses the focus.
    if (page.forms.caret_field) |was| if (isHtml(was, .textarea)) {
        try page.forms.keep(was, page.forms.caret, page.forms.anchor);
    };
    page.user.focus = node;
    _ = showFocus(page);
    // A select's list closes as it loses the focus.
    if (page.forms.picker) |p| if (node != p) {
        page.forms.picker = null;
    };
    if (node) |n| if (isTextField(n) or isHtml(n, .textarea)) {
        var value: List(u8) = .{};
        defer value.deinit(page.memory);
        try forms_mod.shownValue(&page.forms, n, &value, page.memory);
        page.forms.caret_field = n;
        page.forms.caret = @intCast(value.len);
        page.forms.anchor = if (by_keyboard and !isHtml(n, .textarea)) 0 else page.forms.caret;
        // A textarea Tab comes to: its caret and mark where it left them,
        // at its start the first time, as Blink brings them back.
        if (by_keyboard and isHtml(n, .textarea)) {
            const k = page.forms.kept(n, value.len) orelse [2]u32{ 0, 0 };
            page.forms.caret = k[0];
            page.forms.anchor = k[1];
        }
        page.forms.mark_unit = .character;
        return true;
    };
    page.forms.caret_field = null;
    return true;
}

/// Whether the focus is shown (`:focus-visible`, Selectors 4's §9.4) as
/// Blink decides it: always in a field typed into, else where a key was
/// given since the last press. Whether that changed.
pub fn showFocus(page: *Page) bool {
    // Not on a frame's element, which holds the focus for its page's
    // element - the ring that one's -, or for the frame itself, with no
    // ring, as Chrome focuses a frame (since 1.75).
    const shown = if (page.user.focus) |f| (page.keyboard_used or isTextField(f) or isHtml(f, .textarea)) and !framesPage(page, f) else false;
    if (page.user.focus_visible == shown) return false;
    page.user.focus_visible = shown;
    return true;
}

/// The elements Tab goes through, in order (§6.6.3's sequential
/// navigation), as Blink goes through them: in each focus navigation
/// scope - the document, each shadow tree, each slot in one - those
/// with a `tabindex` above 0 by it, then the others that take the focus
/// in the order of the flat tree, a scope in its owner's place - after
/// the owner, where it takes the focus itself; a host whose shadow root
/// delegates the focus never does. None with a `tabindex` below 0 - nor
/// what a scope it owns holds -, none without a box.
fn tabOrder(page: *Page, out: *List(Stop)) Error!void {
    const m = page.memory;
    const none = std.math.maxInt(u32);
    // Each element of a scope that is gone to, or owns a scope: its
    // scope, its rank, its place in the walk, and the scope it owns; a
    // scroll marker or button (since 1.77) in its scroller's place,
    // before it.
    const Entry = struct { scope: u32, rank: i32, order: u32, node: *const Node, focused: bool, owns: u32, scroll: ?scroll_boxes.Focus = null };
    var scroll_stops: List(scroll_boxes.Focus) = .{};
    defer scroll_stops.deinit(m);
    var entries: List(Entry) = .{};
    defer entries.deinit(m);
    // The scopes the walk is in, the innermost last, with the element
    // that owns each (none for the document's).
    const Open = struct { scope: u32, owner: ?*const Node };
    var open: List(Open) = .{};
    defer open.deinit(m);
    try open.append(m, .{ .scope = 0, .owner = null });
    var scopes: u32 = 1;
    const modal = page.top.topModal();
    var w = try walk.Walk.initFlat(m, page.document.node);
    defer w.deinit();
    while (try w.next()) |event| switch (event) {
        .text, .enter_shadow, .leave_shadow => {},
        .leave => |n| {
            if (open.items()[open.len - 1].owner == n) _ = open.pop();
        },
        .enter => |e| {
            const n = e.node;
            if (page.scroll_subjects.len > 0) {
                scroll_stops.clear();
                try scroll_boxes.stopsOf(page, n, &scroll_stops);
                const shut = if (modal) |md| !page.top.holds(md, n) else false;
                if (!shut) for (scroll_stops.items()) |f| {
                    try entries.append(m, .{ .scope = open.items()[open.len - 1].scope, .rank = std.math.maxInt(i32), .order = @intCast(entries.len), .node = n, .focused = true, .owns = none, .scroll = f });
                };
            }
            const index = tabIndex(n);
            const owner = delegatesFocus(n) or n.shadow != null or (tree.isHtml(n, .slot) and flat.treeHost(n) != null);
            if (index != null and index.? < 0) {
                // Neither it nor what a scope of its holds.
                if (owner) w.skipChildren();
                continue;
            }
            var takes = focusable(n) and !delegatesFocus(n);
            if (takes) {
                if (modal) |md| if (!page.top.holds(md, n)) {
                    takes = false;
                };
            }
            if (takes and page.nodeBox(n) == null) takes = false;
            if (!takes and !owner) continue;
            const rank: i32 = if (index != null and index.? > 0) index.? else std.math.maxInt(i32);
            const owns: u32 = if (owner) scopes else none;
            try entries.append(m, .{ .scope = open.items()[open.len - 1].scope, .rank = rank, .order = @intCast(entries.len), .node = n, .focused = takes, .owns = owns });
            if (owner) {
                try open.append(m, .{ .scope = scopes, .owner = n });
                scopes += 1;
            }
        },
    };
    // Each scope's entries together, by rank, in the order of the walk
    // in a rank. Not on the stack (`memory.sortStable`).
    try memory_mod.sortStable(Entry, m, entries.items(), {}, struct {
        fn less(_: void, a: Entry, b: Entry) bool {
            if (a.scope != b.scope) return a.scope < b.scope;
            if (a.rank != b.rank) return a.rank < b.rank;
            return a.order < b.order;
        }
    }.less);
    var starts: List(u32) = .{};
    defer starts.deinit(m);
    try starts.reserve(m, scopes);
    for (0..scopes) |_| try starts.append(m, none);
    for (entries.items(), 0..) |entry, i| {
        if (starts.items()[entry.scope] == none) starts.items()[entry.scope] = @intCast(i);
    }
    // Flattened from the document's scope down, each scope at its
    // owner's place: a stack of the scopes being gone through, each
    // where it is.
    const Cursor = struct { at: u32, scope: u32 };
    var stack: List(Cursor) = .{};
    defer stack.deinit(m);
    if (starts.items()[0] != none) try stack.append(m, .{ .at = starts.items()[0], .scope = 0 });
    const all = entries.items();
    while (stack.len > 0) {
        const top = &stack.items()[stack.len - 1];
        if (top.at >= all.len or all[top.at].scope != top.scope) {
            _ = stack.pop();
            continue;
        }
        const entry = all[top.at];
        top.at += 1;
        if (entry.focused) try out.append(m, .{ .node = entry.node, .scroll = entry.scroll });
        if (entry.owns != none) {
            const first = starts.items()[entry.owns];
            if (first != none) try stack.append(m, .{ .at = first, .scope = entry.owns });
        }
    }
}

/// Whether `node` is the element of a frame of the page's - an
/// `<iframe>`, a `<frame>`, an `<object>` showing a page -, or an
/// `<iframe>` whose page is not there.
fn framesPage(page: *const Page, node: *const Node) bool {
    return page.nested.of(node) != null or isHtml(node, .iframe);
}

fn moveFocus(page: *Page, back: bool) Error!bool {
    return try tabStep(page, back, page.holder == null) != .none;
}

/// What Tab did in a page: moved the focus, ran off the end of a
/// frame's page - its focus taken away, for the page that holds the
/// frame to go on from it -, or nothing.
const Tabbed = enum { moved, off, none };

/// Tab, or Shift-Tab, in `page` (since 1.75 into frames, as Blink's
/// `FocusController` goes): where the focus is in a frame's page, on in
/// that page first, and from the frame here where it runs off its end;
/// on a frame's element, down into its page - to its first element, its
/// last going back -, or with none there the frame itself focused,
/// with no ring. From the end of the top page round to its start
/// (`wrap`); from a frame's, off it.
fn tabStep(page: *Page, back: bool, wrap: bool) Error!Tabbed {
    if (page.user.focus) |held| if (page.nested.of(held)) |f| if (f.page) |inner| if (inner.laid and inner.user.focus != null) {
        const went = try tabStep(inner, back, false);
        try frameFocused(page, inner);
        if (went == .moved) return .moved;
    };
    var order: List(Stop) = .{};
    defer order.deinit(page.memory);
    try tabOrder(page, &order);
    const list = order.items();
    var index: ?usize = null;
    if (page.scroll_focus) |sf| {
        for (list, 0..) |st, i| {
            if (st.scroll) |f| if (f.node == sf.node and f.pseudo == sf.pseudo and f.nth == sf.nth) {
                index = i;
            };
        }
    } else if (page.user.focus) |f| for (list, 0..) |st, i| {
        if (st.node == f and st.scroll == null) index = i;
    };
    const last = list.len -| 1;
    // None with the focus, a marker pressed: on from its target, as
    // Blink's sequential focus navigation starting point is (since
    // 1.77).
    var from_target: ?usize = null;
    // A button that lost the focus, disabled: on from its place among
    // its scroller's stops, before the scroller's own and what it holds.
    if (index == null and list.len > 0) if (page.tab_ghost) |g| {
        const rank = scroll_boxes.stopRank(g);
        for (list, 0..) |st, i| {
            const before = if (st.node == g.node)
                (if (st.scroll) |f| scroll_boxes.stopRank(f) < rank else false)
            else
                flat.precedes(st.node, g.node);
            if (back) {
                if (before) from_target = i;
            } else if (!before) {
                from_target = i;
                break;
            }
        }
        if (from_target == null) {
            if (!wrap) return tabOff(page);
            from_target = if (back) last else 0;
        }
    };
    if (from_target == null and index == null and list.len > 0) if (page.tab_from) |t| {
        for (list, 0..) |st, i| {
            if (back) {
                if (flat.precedes(st.node, t)) from_target = i;
            } else if (st.node != t and flat.precedes(t, st.node)) {
                from_target = i;
                break;
            }
        }
        if (from_target == null) {
            if (!wrap) return tabOff(page);
            from_target = if (back) last else 0;
        }
    };
    const next: usize = if (list.len == 0)
        return if (wrap) .none else tabOff(page)
    else if (from_target) |i|
        i
    else if (index) |i|
        (if (back) (if (i > 0) i - 1 else if (wrap) last else return tabOff(page)) else (if (i < last) i + 1 else if (wrap) 0 else return tabOff(page)))
    else if (back) last else 0;
    // A scroll marker or button: the focus its, none of the elements'.
    if (list[next].scroll) |f| {
        _ = try setFocus(page, null, true);
        page.scroll_focus = f;
        return .moved;
    }
    const target = list[next].node;
    if (page.nested.of(target)) |f| if (f.page) |inner| if (inner.laid) {
        _ = try setFocus(inner, null, true);
        inner.keyboard_used = true;
        _ = try tabStep(inner, back, false);
        try frameFocused(page, inner);
    };
    _ = try setFocus(page, target, true);
    return .moved;
}

/// The focus taken away from a frame's page Tab ran off the end of.
fn tabOff(page: *Page) Error!Tabbed {
    _ = try setFocus(page, null, true);
    return .off;
}

/// Whether the element with the focus - in the frames' pages too - is
/// a film or a sound whose menu is open, which takes Tab (since 1.75).
pub fn menuTakesKeys(page: *Page) bool {
    var p = page;
    var depth: u32 = 0;
    while (depth < 16) : (depth += 1) {
        const f = p.user.focus orelse return false;
        if (media_mod.isMedia(f)) return media_mod.menuOpen(p, f);
        const frame = p.nested.of(f) orelse return false;
        p = frame.page orelse return false;
    }
    return false;
}

/// A frame's page whose focus Tab moved: shown so - styled and laid out
/// again -, and the page that holds it painted again with it.
fn frameFocused(page: *Page, inner: *Page) Error!void {
    _ = showFocus(inner);
    if (inner.viewport) |v| try inner.layOut(v[0], v[1]);
    try page.frameChanged();
}

// --- a key ------------------------------------------------------------------------------

/// A key given to the element with the focus. `HTMLACT_*`. Any key
/// shows the focus, where a press alone did not (since 1.42).
pub fn key(page: *Page, k: u32) Error!u32 {
    page.keyboard_used = true;
    const shown = showFocus(page);
    const answer = try keyOn(page, k);
    if (shown and !page.pending.changed) return finish(page, true, answer);
    return answer;
}

fn keyOn(page: *Page, k: u32) Error!u32 {
    page.pending.clear();
    const code = k & sdk_html.HTMLKEY_MASK;
    const shift = k & sdk_html.HTMLKEYF_SHIFT != 0;
    const control_held = k & sdk_html.HTMLKEYF_CONTROL != 0;
    // A film's or a sound's open menu takes its keys first, Tab and Escape
    // too, as Chrome's popup menu does (since 1.66). The focus is then in
    // the menu - Chrome's is on a row of it, which shows it -, not on the
    // element: it has no ring while the menu stays open.
    if (page.user.focus) |f| if (media_mod.isMedia(f) and !control_held and media_mod.menuKey(page, f, code, shift)) {
        if (media_mod.menuOpen(page, f)) page.user.focus_visible = false;
        return finish(page, true, NONE);
    };
    if (code == sdk_html.HTMLKEY_TAB) return finish(page, try moveFocus(page, shift), NONE);
    if (code == sdk_html.HTMLKEY_ESCAPE) {
        if (page.forms.picker != null) {
            page.forms.picker = null;
            return finish(page, true, NONE);
        }
        const closed = try closeRequest(page);
        return if (closed) finish(page, true, NONE) else NONE;
    }
    // A scroll marker or button pressed by Space or Enter (since 1.77):
    // a marker gives up the focus, Tab going on from its target.
    if (page.scroll_focus) |f| {
        if (!(code == ' ' or code == sdk_html.HTMLKEY_ENTER) or control_held) return NONE;
        _ = try scroll_boxes.pressFocus(page, f);
        if (f.pseudo == .scroll_marker or f.pseudo == .column_scroll_marker) {
            _ = try setFocus(page, null, true);
            page.tab_from = f.node;
        }
        return finish(page, true, NONE);
    }
    const focus = page.user.focus orelse return NONE;
    if (states.of(focus).disabled and isControl(focus)) return NONE;
    // A film's or a sound's controls take their keys (since 1.58).
    if (media_mod.isMedia(focus) and !control_held) {
        if (media_mod.key(page, focus, code)) return finish(page, true, NONE);
        return NONE;
    }
    if (isTextField(focus) or isHtml(focus, .textarea)) {
        if (code == sdk_html.HTMLKEY_ENTER and !isHtml(focus, .textarea)) {
            const form = forms_mod.formOwner(focus) orelse return NONE;
            const r = try implicitSubmission(page, form);
            return finish(page, r.changed, r.answer);
        }
        return finish(page, try edit(page, focus, turnedKey(page, focus, code), shift, control_held), NONE);
    }
    const space = code == ' ' and !control_held;
    const enter = code == sdk_html.HTMLKEY_ENTER;
    if (isHtml(focus, .a) or isHtml(focus, .area) or (focus.space == tree.NS_SVG and mem.eql(u8, tree.nameOf(focus), "a"))) {
        if (!enter) return NONE;
        try sender(page).link(focus, &page.pending);
        return sdk_html.HTMLACT_LINK;
    }
    if (isHtml(focus, .summary)) {
        if (!space and !enter) return NONE;
        toggleDetails(page, focus.parent.?);
        return finish(page, true, NONE);
    }
    if (isHtml(focus, .button)) {
        if (!space and !enter) return NONE;
        const r = try pressButton(page, focus, buttonType(focus), 0, 0);
        return finish(page, r.changed, r.answer);
    }
    if (isHtml(focus, .select)) {
        if (!fields.isList(focus)) {
            const open = page.forms.picker == focus;
            const alt = k & sdk_html.HTMLKEYF_ALT != 0;
            const arrow = code == sdk_html.HTMLKEY_UP or code == sdk_html.HTMLKEY_DOWN;
            // Its list opened by Space, or Alt and an arrow; closed by
            // Space or Enter, the option chosen kept.
            if (!open and (space or (alt and arrow))) {
                page.forms.picker = focus;
                return finish(page, true, NONE);
            }
            if (open and (space or enter)) {
                page.forms.picker = null;
                return finish(page, true, NONE);
            }
        }
        // A list's options go along its blocks: to the left in
        // `vertical-rl` (since 1.32).
        const along = if (fields.isList(focus)) turnedKey(page, focus, code) else code;
        return finish(page, try chooseNext(page, focus, along), NONE);
    }
    if (!isHtml(focus, .input)) return NONE;
    const t = states.inputType(focus);
    if (mem.eql(u8, t, "radio")) {
        if (space) {
            const r = try press(page, focus, 0, 0, false);
            return finish(page, r.changed, NONE);
        }
        const step: ?bool = switch (code) {
            sdk_html.HTMLKEY_DOWN, sdk_html.HTMLKEY_RIGHT => true,
            sdk_html.HTMLKEY_UP, sdk_html.HTMLKEY_LEFT => false,
            else => null,
        };
        const forward = step orelse return NONE;
        const next = nextRadio(page, focus, forward) orelse return NONE;
        _ = try setFocus(page, next, true);
        try page.forms.setChecked(next, true, true);
        return finish(page, true, NONE);
    }
    if (mem.eql(u8, t, "range")) {
        const step: ?bool = if (columnOf(page, focus)) |c| c.rangeStep(code) else rangeStepAcross(rtlOf(page, focus), code);
        const up = step orelse return NONE;
        return finish(page, try stepRange(page, focus, up), NONE);
    }
    if (space or (enter and !mem.eql(u8, t, "checkbox"))) {
        const r = try press(page, focus, 0, 0, false);
        return finish(page, r.changed, r.answer);
    }
    return NONE;
}

/// Enter in a field (§4.10.21.2): the form's first submit button
/// pressed - nothing where it is disabled -, else the form sent where
/// it has but one field that Enter sends.
fn implicitSubmission(page: *Page, form: *const Node) Error!Pressed {
    const root = tree.rootOf(form);
    var blocking: usize = 0;
    var at = root.first;
    while (at) |n| : (at = tree.nextInTree(n, root)) {
        if (n.kind != tree.ELEMENT or forms_mod.formOwner(n) != form) continue;
        if (isSubmitButton(n)) {
            if (states.of(n).disabled) return .{};
            if (isHtml(n, .input) and mem.eql(u8, states.inputType(n), "image")) return pressButton(page, n, "submit", 0, 0);
            return pressButton(page, n, "submit", 0, 0);
        }
        if (isTextField(n)) blocking += 1;
    }
    if (blocking > 1) return .{};
    return sendForm(page, form, null, 0, 0);
}

fn isSubmitButton(node: *const Node) bool {
    if (isHtml(node, .button)) return mem.eql(u8, buttonType(node), "submit");
    if (isHtml(node, .input)) {
        const t = states.inputType(node);
        return mem.eql(u8, t, "submit") or mem.eql(u8, t, "image");
    }
    return false;
}

fn isControl(node: *const Node) bool {
    return isHtml(node, .input) or isHtml(node, .button) or isHtml(node, .select) or isHtml(node, .textarea);
}

/// An `<input>` of a line of text: what is typed into it.
fn isTextField(node: *const Node) bool {
    if (!isHtml(node, .input)) return false;
    const t = states.inputType(node);
    inline for (.{ "text", "search", "url", "tel", "email", "password", "number" }) |one| {
        if (mem.eql(u8, t, one)) return true;
    }
    return false;
}

/// A select's next option chosen, or the one before, by the arrows: the
/// next not disabled.
fn chooseNext(page: *Page, select: *const Node, code: u32) Error!bool {
    const forward = switch (code) {
        sdk_html.HTMLKEY_DOWN, sdk_html.HTMLKEY_RIGHT => true,
        sdk_html.HTMLKEY_UP, sdk_html.HTMLKEY_LEFT => false,
        else => return false,
    };
    const now = forms_mod.chosenOption(&page.forms, select);
    var options: List(*const Node) = .{};
    defer options.deinit(page.memory);
    var at = fields.firstOption(select);
    while (at) |o| : (at = fields.nextOptionOf(select, o)) {
        if (!states.of(o).disabled) try options.append(page.memory, o);
    }
    const list = options.items();
    if (list.len == 0) return false;
    var index: ?usize = null;
    for (list, 0..) |o, i| {
        if (o == now) index = i;
    }
    const next = if (index) |i| (if (forward) @min(i + 1, list.len - 1) else i -| 1) else 0;
    if (list[next] == now) return false;
    try page.forms.choose(list[next], true);
    return true;
}

/// The next radio button of a group, or the one before, round its end.
fn nextRadio(page: *Page, radio: *const Node, forward: bool) ?*const Node {
    const name = tree.attributeValue(radio, "name") orelse return null;
    if (name.len == 0) return null;
    const form = forms_mod.formOwner(radio);
    var group: [64]*const Node = undefined;
    var n: usize = 0;
    var self: usize = 0;
    const root = page.document.node;
    var at = root.first;
    while (at) |node| : (at = tree.nextInTree(node, root)) {
        if (!isHtml(node, .input) or !mem.eql(u8, states.inputType(node), "radio")) continue;
        const other = tree.attributeValue(node, "name") orelse continue;
        if (!mem.eql(u8, other, name) or forms_mod.formOwner(node) != form or states.of(node).disabled) continue;
        if (node == radio) self = n;
        if (n < group.len) {
            group[n] = node;
            n += 1;
        }
    }
    if (n < 2) return null;
    return group[if (forward) (self + 1) % n else (self + n - 1) % n];
}

/// A range moved a step up or down.
fn stepRange(page: *Page, range: *const Node, up: bool) Error!bool {
    var value: List(u8) = .{};
    defer value.deinit(page.memory);
    try forms_mod.value(&page.forms, range, &value, page.memory);
    const now = fields.number(value.items()) orelse return false;
    const step_text = tree.attributeValue(range, "step") orelse "1";
    const step = if (std.ascii.eqlIgnoreCase(mem.trim(u8, step_text, " "), "any")) 1 else fields.number(step_text) orelse 1;
    var room: [numeral.shortest_room]u8 = undefined;
    const text = numeral.shortest(if (up) now + step else now - step, &room);
    try page.forms.setValue(range, text, true);
    var after: List(u8) = .{};
    defer after.deinit(page.memory);
    try forms_mod.value(&page.forms, range, &after, page.memory);
    return !mem.eql(u8, after.items(), value.items());
}

// --- fields down a column ------------------------------------------------------------------

/// How a field in a vertical writing mode lies (since 1.32): its frame,
/// and where its inline-start side is - its bottom read up, or from
/// right to left.
const Column = struct {
    frame: box_mod.Frame,
    start_down: bool,

    /// A range's step by an arrow, as Blink maps them: up toward its
    /// inline-end side and its line-over side - the right, the left in
    /// `sideways-lr` -, down toward the others.
    fn rangeStep(c: Column, code: u32) ?bool {
        const end = if (c.start_down) sdk_html.HTMLKEY_UP else sdk_html.HTMLKEY_DOWN;
        const start = if (c.start_down) sdk_html.HTMLKEY_DOWN else sdk_html.HTMLKEY_UP;
        const over = if (c.frame == .lr_up) sdk_html.HTMLKEY_LEFT else sdk_html.HTMLKEY_RIGHT;
        const under = if (c.frame == .lr_up) sdk_html.HTMLKEY_RIGHT else sdk_html.HTMLKEY_LEFT;
        if (code == end or code == over) return true;
        if (code == start or code == under) return false;
        return null;
    }
};

/// A range's step by an arrow across, as Blink maps them: up by Up and
/// by the arrow toward its inline-end side - Left right to left (since
/// 1.35) -, down by Down and the other.
fn rangeStepAcross(rtl: bool, code: u32) ?bool {
    const end = if (rtl) sdk_html.HTMLKEY_LEFT else sdk_html.HTMLKEY_RIGHT;
    const start = if (rtl) sdk_html.HTMLKEY_RIGHT else sdk_html.HTMLKEY_LEFT;
    if (code == end or code == sdk_html.HTMLKEY_UP) return true;
    if (code == start or code == sdk_html.HTMLKEY_DOWN) return false;
    return null;
}

/// Whether a field is read right to left.
fn rtlOf(page: *Page, node: *const Node) bool {
    const st = scrolling.styleOf(page, node) orelse return false;
    return st.text.direction == .rtl;
}

/// A field's writing mode where it is vertical; null across.
fn columnOf(page: *Page, node: *const Node) ?Column {
    const st = scrolling.styleOf(page, node) orelse return null;
    const f = box_mod.Frame.of(st.text.writing_mode);
    if (!f.vertical()) return null;
    return .{ .frame = f, .start_down = (f == .lr_up) != (st.text.direction == .rtl) };
}

/// An arrow key as a field set down a column takes it (since 1.32): the
/// arrow toward its line-right side as Right - the next character -,
/// toward its block-end side as Down - the next line, the next option;
/// the left in `vertical-rl` -, as Blink and Gecko move along vertical
/// text. Any other key as it is.
fn turnedKey(page: *Page, node: *const Node, code: u32) u32 {
    const c = columnOf(page, node) orelse return code;
    const keys = [4]u32{ sdk_html.HTMLKEY_UP, sdk_html.HTMLKEY_RIGHT, sdk_html.HTMLKEY_DOWN, sdk_html.HTMLKEY_LEFT };
    // The key toward each physical side - top, right, bottom, left.
    const toward = frame_mod.physical(u32, keys, c.frame);
    for (keys, 0..) |k, side| {
        if (code == k) return toward[side];
    }
    return code;
}

// --- typing -----------------------------------------------------------------------------

/// A key in a text field: a character typed in place of what is marked,
/// one taken out, the caret moved - marking with Shift -, all of it
/// marked with Control-A. Whether that changed anything.
fn edit(page: *Page, field: *const Node, code: u32, shift: bool, control_held: bool) Error!bool {
    const f = &page.forms;
    // A key leaves what the pointer marked by (since 1.36).
    f.mark_unit = .character;
    var value: List(u8) = .{};
    defer value.deinit(page.memory);
    try forms_mod.shownValue(f, field, &value, page.memory);
    const text = value.items();
    if (f.caret_field != field) {
        f.caret_field = field;
        f.caret = @intCast(text.len);
        f.anchor = f.caret;
    }
    var caret: usize = @min(f.caret, text.len);
    var anchor: usize = @min(f.anchor, text.len);
    const lo = @min(caret, anchor);
    const hi = @max(caret, anchor);
    const editable = !states.of(field).disabled and tree.attribute(field, "readonly") == null;
    const lines = isHtml(field, .textarea);
    var insert: ?[]const u8 = null;
    var char_room: [4]u8 = undefined;
    switch (code) {
        sdk_html.HTMLKEY_LEFT, sdk_html.HTMLKEY_RIGHT => {
            const right = code == sdk_html.HTMLKEY_RIGHT;
            if (!shift and lo != hi) {
                caret = if (right) hi else lo;
            } else caret = if (right) nextChar(text, caret) else prevChar(text, caret);
            if (!shift) anchor = caret;
        },
        sdk_html.HTMLKEY_HOME, sdk_html.HTMLKEY_END => {
            const end = code == sdk_html.HTMLKEY_END;
            caret = if (!lines) (if (end) text.len else 0) else if (end) (mem.indexOfScalarPos(u8, text, caret, '\n') orelse text.len) else if (mem.lastIndexOfScalar(u8, text[0..caret], '\n')) |nl| nl + 1 else 0;
            if (!shift) anchor = caret;
        },
        sdk_html.HTMLKEY_UP, sdk_html.HTMLKEY_DOWN => {
            if (!lines) return false;
            caret = lineMove(text, caret, code == sdk_html.HTMLKEY_DOWN);
            if (!shift) anchor = caret;
        },
        sdk_html.HTMLKEY_BACKSPACE, sdk_html.HTMLKEY_DELETE => {
            if (!editable) return false;
            if (lo == hi) {
                const cut = if (code == sdk_html.HTMLKEY_BACKSPACE) prevChar(text, caret) else nextChar(text, caret);
                if (cut == caret) return false;
                anchor = cut;
            }
            insert = "";
        },
        sdk_html.HTMLKEY_ENTER => {
            if (!editable or !lines) return false;
            insert = "\n";
        },
        else => {
            if (code >= 0x110000) return false;
            if (control_held) {
                if (code == 'a' or code == 'A') {
                    anchor = 0;
                    caret = text.len;
                } else return false;
            } else {
                if (code < 0x20 or code == 0x7F or !editable) return false;
                const n = std.unicode.utf8Encode(@intCast(code), &char_room) catch return false;
                insert = char_room[0..n];
            }
        },
    }
    var put = false;
    if (insert) |added| {
        const a = @min(caret, anchor);
        const b = @max(caret, anchor);
        // What the field takes of it (since 1.37).
        var kept: List(u8) = .{};
        defer kept.deinit(page.memory);
        try fitted(page, field, added, text, a, b, &kept);
        if (kept.len > 0 or a != b) {
            try putText(page, field, text, a, b, kept.items());
            caret = a + kept.len;
            anchor = caret;
            put = true;
        }
    }
    const changed = put or caret != f.caret or anchor != f.anchor;
    f.caret = @intCast(caret);
    f.anchor = @intCast(anchor);
    return changed;
}

/// `kept` put into a field's value `text` in place of the bytes from `a`
/// to `b`, as the user typed it.
fn putText(page: *Page, field: *const Node, text: []const u8, a: usize, b: usize, kept: []const u8) Error!void {
    var next: List(u8) = .{};
    defer next.deinit(page.memory);
    try next.appendSlice(page.memory, text[0..a]);
    try next.appendSlice(page.memory, kept);
    try next.appendSlice(page.memory, text[b..]);
    try page.forms.setRaw(field, next.items(), true);
}

fn nextChar(text: []const u8, at: usize) usize {
    if (at >= text.len) return text.len;
    var i = at + 1;
    while (i < text.len and text[i] & 0xC0 == 0x80) i += 1;
    return i;
}

fn prevChar(text: []const u8, at: usize) usize {
    if (at == 0) return 0;
    var i = at - 1;
    while (i > 0 and text[i] & 0xC0 == 0x80) i -= 1;
    return i;
}

/// The caret a line down or up in a text field of lines, as many
/// characters into it as it was into its own, or the line's end.
fn lineMove(text: []const u8, caret: usize, down: bool) usize {
    const start = if (mem.lastIndexOfScalar(u8, text[0..caret], '\n')) |nl| nl + 1 else 0;
    const column = std.unicode.utf8CountCodepoints(text[start..caret]) catch caret - start;
    var target: usize = undefined;
    if (down) {
        const end = mem.indexOfScalarPos(u8, text, caret, '\n') orelse return text.len;
        target = end + 1;
    } else {
        if (start == 0) return 0;
        target = if (mem.lastIndexOfScalar(u8, text[0 .. start - 1], '\n')) |nl| nl + 1 else 0;
    }
    var i = target;
    var n: usize = 0;
    while (n < column and i < text.len and text[i] != '\n') : (n += 1) i = nextChar(text, i);
    return i;
}

// --- the caret --------------------------------------------------------------------------

/// Where the caret goes in a field pressed at (`x`, `y`): at the place
/// of its text nearest the point.
fn placeCaret(page: *Page, field: *const Node, x: i32, y: i32) void {
    const shown_at = offsetAt(page, field, x, y) orelse return;
    var value: List(u8) = .{};
    defer value.deinit(page.memory);
    forms_mod.shownValue(&page.forms, field, &value, page.memory) catch return;
    const at = valueOffset(value.items(), isPassword(field), shown_at);
    page.forms.caret_field = field;
    page.forms.caret = @intCast(at);
    page.forms.anchor = page.forms.caret;
    page.forms.mark_unit = .character;
}

// --- a box resized by its resizer (since 1.44) ------------------------------------------

/// A box's resizer pressed or dragged, as Blink resizes (its
/// `PaintLayerScrollableArea::Resize`), the point (`x`, `y`) in 64ths:
/// - `HTMLRS_START`: the box whose resizer is at the point held, where
///   the press was and its border box's size then kept; whether one is
///   there. The focus stays where it is.
/// - `HTMLRS_DRAG`: the box held made as large as the pointer is from
///   where it was pressed - across mirrored where its resizer is on the
///   left -, in whole pixels, no smaller than its resizer's corner, only
///   which way it resizes (`usedResize`): `width` and `height` in pixels
///   written into its `style` attribute, less its borders and padding
///   for a `content-box` one; each only where it changes. Whether it
///   did, the page laid out again.
pub fn resizeNode(page: *Page, x: i32, y: i32, how: u32) Error!bool {
    const unit = seam.unit;
    if (how == sdk_html.HTMLRS_START) {
        page.resizing = null;
        const hit = page.hit(x, y) orelse return false;
        if (hit.part != sdk_html.HTMLHP_RESIZER) return false;
        const node = hit.scroller orelse return false;
        const box = page_mod.scrollerOf(page.root orelse return false, node) orelse return false;
        page.resizing = .{ .node = node, .x = x, .y = y, .width = box.width, .height = box.height, .left = box.scroll.?.bar_left };
        return true;
    }
    if (how != sdk_html.HTMLRS_DRAG) return false;
    const held = page.resizing orelse return false;
    if (!page.laid) return false;
    const box = page_mod.scrollerOf(page.root orelse return false, held.node) orelse return false;
    const places = paint.barPlaces(box);
    if (!places.resizer) return false;
    const corner = places.corner.?;
    const way = paint.usedResize(box) orelse return false;
    // The size the pointer asks for, in whole pixels as Blink cuts it.
    const dx = if (held.left) held.x - x else x - held.x;
    const width = @max(@divTrunc(held.width + dx, unit), @divTrunc(corner.width + unit - 1, unit));
    const height = @max(@divTrunc(held.height + (y - held.y), unit), @divTrunc(corner.height + unit - 1, unit));
    const content = box.style.box.box_sizing == .content_box;
    const bp_x = if (content) box.border[box_mod.left] + box.border[box_mod.right] + box.padding[box_mod.left] + box.padding[box_mod.right] else 0;
    const bp_y = if (content) box.border[box_mod.top] + box.border[box_mod.bottom] + box.padding[box_mod.top] + box.padding[box_mod.bottom] else 0;
    var style: List(u8) = .{};
    defer style.deinit(page.memory);
    try style.appendSlice(page.memory, tree.attributeValue(held.node, "style") orelse "");
    var changed = false;
    if (way != .vertical and width * unit != box.width) {
        try setDeclaration(page, &style, "width", @max(0, @divFloor(width * unit - bp_x + unit / 2, unit)));
        changed = true;
    }
    if (way != .horizontal and height * unit != box.height) {
        try setDeclaration(page, &style, "height", @max(0, @divFloor(height * unit - bp_y + unit / 2, unit)));
        changed = true;
    }
    if (!changed) return false;
    if (!dom.setAttribute(tree.Doc.of(page.document), @constCast(held.node), "style", style.items())) return error.OutOfMemory;
    _ = try finish(page, true, NONE);
    return true;
}

/// `name: <pixels>px` set in the declarations of a `style` attribute,
/// as the CSSOM's `setProperty` sets it: in place of the one there,
/// else after the others; written as Blink writes its `cssText` -
/// each `name: value;`, a space between.
fn setDeclaration(page: *Page, style: *List(u8), name: []const u8, pixels: i32) Error!void {
    var out: List(u8) = .{};
    defer out.deinit(page.memory);
    var value_buf: [24]u8 = undefined;
    const value = std.fmt.bufPrint(&value_buf, "{d}px", .{pixels}) catch unreachable;
    var set = false;
    const text = style.items();
    var start: usize = 0;
    var i: usize = 0;
    var depth: u32 = 0;
    var quote: u8 = 0;
    while (i <= text.len) : (i += 1) {
        const end = i == text.len;
        if (!end) {
            const c = text[i];
            if (quote != 0) {
                if (c == '\\') i += 1 else if (c == quote) quote = 0;
                continue;
            }
            switch (c) {
                '"', '\'' => quote = c,
                '(' => depth += 1,
                ')' => depth -|= 1,
                else => {},
            }
            if (c != ';' or depth > 0) continue;
        }
        const one = mem.trim(u8, text[start..@min(i, text.len)], " \t\r\n\x0c");
        start = i + 1;
        if (one.len == 0) continue;
        const colon = mem.indexOfScalar(u8, one, ':');
        const own_name = if (colon) |c| mem.trim(u8, one[0..c], " \t\r\n\x0c") else one;
        if (out.len > 0) try out.append(page.memory, ' ');
        if (std.ascii.eqlIgnoreCase(own_name, name)) {
            if (set) {
                // A second of the name: the first holds it.
                if (out.len > 0) out.len -= 1;
                continue;
            }
            set = true;
            try out.appendSlice(page.memory, name);
            try out.appendSlice(page.memory, ": ");
            try out.appendSlice(page.memory, value);
        } else {
            try out.appendSlice(page.memory, one);
        }
        try out.append(page.memory, ';');
    }
    if (!set) {
        if (out.len > 0) try out.append(page.memory, ' ');
        try out.appendSlice(page.memory, name);
        try out.appendSlice(page.memory, ": ");
        try out.appendSlice(page.memory, value);
        try out.append(page.memory, ';');
    }
    style.clear();
    try style.appendSlice(page.memory, out.items());
}

// --- text marked by the pointer (since 1.36) --------------------------------------------

/// The text marked in the field with the focus by the pointer at (`x`,
/// `y`), in 64ths (`MarkField`): `how` `HTMLMF_EXTEND` - a drag, a press
/// with Shift - takes the caret to the place nearest the point, the
/// other end kept, by whole words or paragraphs after a second or a
/// third press; `HTMLMF_WORD` marks the word there, `HTMLMF_LINE` all
/// of a line of text, a textarea's paragraph. Whether the caret or the
/// mark moved; the page laid out again where they did.
pub fn markField(page: *Page, x: i32, y: i32, how: u32) Error!bool {
    page.pending.clear();
    const f = &page.forms;
    const field = f.caret_field orelse return false;
    if (page.user.focus != field) return false;
    if (how != sdk_html.HTMLMF_EXTEND and how != sdk_html.HTMLMF_WORD and how != sdk_html.HTMLMF_LINE) return false;
    const shown_at = offsetAt(page, field, x, y) orelse return false;
    var value: List(u8) = .{};
    defer value.deinit(page.memory);
    try forms_mod.shownValue(f, field, &value, page.memory);
    const text = value.items();
    const at = valueOffset(text, isPassword(field), shown_at);
    var caret: usize = @min(f.caret, text.len);
    var anchor: usize = @min(f.anchor, text.len);
    // The word or the paragraph first marked, where the value still
    // holds it.
    if (f.mark_unit != .character and f.mark_to > text.len) f.mark_unit = .character;
    switch (how) {
        sdk_html.HTMLMF_WORD, sdk_html.HTMLMF_LINE => {
            const unit: forms_mod.MarkUnit = if (how == sdk_html.HTMLMF_WORD) .word else .line;
            const r = unitAround(page.options.unicode_base, field, text, at, unit);
            f.mark_unit = unit;
            f.mark_from = @intCast(r[0]);
            f.mark_to = @intCast(r[1]);
            anchor = r[0];
            caret = r[1];
        },
        else => switch (f.mark_unit) {
            .character => caret = at,
            .word, .line => {
                // Grown from the one first marked by whole ones, its far
                // end the anchor.
                const r = unitAround(page.options.unicode_base, field, text, at, f.mark_unit);
                if (r[0] >= f.mark_from) {
                    anchor = f.mark_from;
                    caret = @max(r[1], f.mark_to);
                } else {
                    anchor = f.mark_to;
                    caret = @min(r[0], f.mark_from);
                }
            },
        },
    }
    const changed = caret != f.caret or anchor != f.anchor;
    f.caret = @intCast(caret);
    f.anchor = @intCast(anchor);
    _ = try finish(page, changed, NONE);
    return changed;
}

/// The word or the paragraph of a field's value at `at`, as bytes from
/// and to: all of a password's value, all of a line of text's.
fn unitAround(ub: *UnicodeBase, field: *const Node, text: []const u8, at: usize, unit: forms_mod.MarkUnit) [2]usize {
    if (isPassword(field)) return .{ 0, text.len };
    return switch (unit) {
        .character => .{ at, at },
        .word => wordAround(ub, text, at),
        .line => if (isHtml(field, .textarea)) paragraphAround(text, at) else .{ 0, text.len },
    };
}

/// The word at `at` as a double press marks it: the piece of the text
/// holding the character after `at` - before it at the end -, between
/// Unicode's word bounds (UAX #29, unicode.library's `NextWordBreak`): a
/// word, a run of spaces, a mark of punctuation, a line break. A colon ends a word and is one of its
/// own, a full stop too but between digits, as Blink's rules have
/// them: "example.com" is three, "3.14" one.
fn wordAround(ub: *UnicodeBase, text: []const u8, at: usize) [2]usize {
    if (text.len == 0) return .{ 0, 0 };
    const char_at = if (at >= text.len) prevChar(text, text.len) else at;
    var bounds: unicode.WordBreaker = .{ .text = text };
    var b: usize = undefined;
    var start: usize = 0;
    while (ub.NextWordBreak(&bounds, &b)) {
        if (b > char_at) return withinWord(ub, text, start, b, char_at);
        start = b;
    }
    return .{ start, text.len };
}

/// The part of the word from `start` to `end` that holds `at`, cut at
/// its colons and its full stops that stand not between two digits.
fn withinWord(ub: *UnicodeBase, text: []const u8, start: usize, end: usize, at: usize) [2]usize {
    var from = start;
    var i = start;
    while (i < end) {
        const read = utf8.read(text[i..end]);
        const next = i + read.length;
        const stop = switch (read.char) {
            ':', 0xFE55, 0xFF1A => true,
            '.' => !(i > start and next < end and isDigit(ub, text, prevChar(text, i)) and isDigit(ub, text, next)),
            else => false,
        };
        if (stop) {
            if (at < i) return .{ from, i };
            if (at < next) return .{ i, next };
            from = next;
        }
        i = next;
    }
    return .{ from, end };
}

/// A digit, as Unicode's words have them: a decimal digit of any script
/// (unicode.library's `CharClass`).
fn isDigit(ub: *UnicodeBase, text: []const u8, at: usize) bool {
    return ub.CharClass(utf8.read(text[at..]).char) == .digit;
}

/// A textarea's paragraph at `at`: from the line break before it to the
/// one after it, that one with it.
fn paragraphAround(text: []const u8, at: usize) [2]usize {
    const from = if (mem.lastIndexOfScalar(u8, text[0..at], '\n')) |nl| nl + 1 else 0;
    const to = if (mem.indexOfScalarPos(u8, text, at, '\n')) |nl| nl + 1 else text.len;
    return .{ from, to };
}

fn isPassword(node: *const Node) bool {
    return isHtml(node, .input) and mem.eql(u8, states.inputType(node), "password");
}

/// A place in a field's value as a place in what it shows: a password's
/// characters each a bullet of three bytes.
pub fn shownOffset(value: []const u8, password: bool, at: usize) usize {
    if (!password) return at;
    return 3 * (std.unicode.utf8CountCodepoints(value[0..@min(at, value.len)]) catch at);
}

fn valueOffset(value: []const u8, password: bool, shown: usize) usize {
    if (!password) return @min(shown, value.len);
    var i: usize = 0;
    var n: usize = 0;
    while (n < shown / 3 and i < value.len) : (n += 1) i = nextChar(value, i);
    return i;
}

/// The place in what a field shows nearest (`drawn_x`, `drawn_y`): in
/// the run of its text on the line the point is at, or the nearest
/// line - the point taken into the field's layout through the
/// transforms it is drawn with (`laidAt`, since 1.61).
fn offsetAt(page: *Page, field: *const Node, drawn_x: i32, drawn_y: i32) ?usize {
    const point = laidAt(page, field, drawn_x, drawn_y) orelse return null;
    const x = point.x;
    const y = point.y;
    const fonts = page.layout.fonts;
    var best: ?usize = null;
    var best_distance: i32 = std.math.maxInt(i32);
    for (page.display.items()) |item| {
        if (item.kind != .text) continue;
        const ls = item.lines orelse continue;
        const f = ls.fragments[item.fragment];
        const it = &ls.items[f.item];
        if (it.box.node != field or it.box.pseudo != .value) continue;
        // Across its line and along it - down a column (since 1.32),
        // read up it from its bottom where it is so drawn.
        const column: ?seam.Orientation = if (item.column != 0) @enumFromInt(item.column) else null;
        const across: [3]i32 = if (column != null) .{ x, item.x, item.width } else .{ y, item.y, item.height };
        const distance: i32 = if (across[0] < across[1]) across[1] - across[0] else if (across[0] >= across[1] + across[2]) across[0] - across[1] - across[2] + 1 else 0;
        if (distance > best_distance) continue;
        const font = item.font orelse continue;
        const back = if (column) |o| (o == .sideways_left) != item.rtl else item.rtl;
        const along: [3]i32 = if (column != null) .{ y, item.y, item.height } else .{ x, item.x, item.width };
        const want = if (back) along[1] + along[2] - along[0] else along[0] - along[1];
        var w = line.Walk.of(ls.anchors, it);
        var nearest: ?usize = null;
        var nearest_gap: i32 = std.math.maxInt(i32);
        var first = true;
        while (w.next()) |step| {
            if (step.end <= step.start or step.start < f.start) continue;
            if (step.end > f.end) break;
            if (first) {
                const gap: i32 = @intCast(@abs(want));
                nearest = step.from;
                nearest_gap = gap;
                first = false;
            }
            // A place inside a character of more than one byte - a
            // password's bullet, an accented letter - is none (since
            // 1.36).
            if (step.end < ls.text.len and ls.text[step.end] & 0xC0 == 0x80) continue;
            const reach = fonts.lengthIn(font, ls.text[f.start..step.end], item.spacing, column, item.rtl);
            const gap: i32 = @intCast(@abs(want - reach));
            if (gap < nearest_gap) {
                nearest = step.to;
                nearest_gap = gap;
            }
        }
        if (nearest) |n| {
            best = n;
            best_distance = distance;
        }
    }
    // The zero-width space an empty field shows is none.
    var value: List(u8) = .{};
    defer value.deinit(page.memory);
    forms_mod.shownValue(&page.forms, field, &value, page.memory) catch return best;
    if (value.len == 0) return 0;
    return best;
}

// --- text copied out of a field and put in (since 1.37) ---------------------------------

/// What is marked in the text field with the focus, into `out`
/// (`FieldMarkText`): the bytes of its text between the caret and the
/// other end of its mark. False where nothing is marked, no text field
/// has the focus, or it is a password field, whose text is not copied.
pub fn fieldMarkText(page: *Page, out: *List(u8)) Error!bool {
    out.clear();
    const field = page.user.focus orelse return false;
    if (page.forms.caret_field != field or isPassword(field)) return false;
    if (!isTextField(field) and !isHtml(field, .textarea)) return false;
    var value: List(u8) = .{};
    defer value.deinit(page.memory);
    try forms_mod.shownValue(&page.forms, field, &value, page.memory);
    const text = value.items();
    const lo = @min(page.forms.caret, page.forms.anchor, text.len);
    const hi = @min(@max(page.forms.caret, page.forms.anchor), text.len);
    if (lo == hi) return false;
    try out.appendSlice(page.memory, text[lo..hi]);
    return true;
}

/// Text put into the text field with the focus as typing it puts it
/// (`InsertFieldText`): in place of what is marked, the caret after it,
/// as much of it as the field takes (`fitted`) - what is marked taken
/// out where it takes none -; nothing in a field `readonly`. The page
/// laid out again where the value changed.
pub fn insertFieldText(page: *Page, added: []const u8) Error!u32 {
    page.pending.clear();
    const field = page.user.focus orelse return NONE;
    if (!isTextField(field) and !isHtml(field, .textarea)) return NONE;
    if (states.of(field).disabled or tree.attribute(field, "readonly") != null) return NONE;
    const f = &page.forms;
    f.mark_unit = .character;
    var value: List(u8) = .{};
    defer value.deinit(page.memory);
    try forms_mod.shownValue(f, field, &value, page.memory);
    const text = value.items();
    if (f.caret_field != field) {
        f.caret_field = field;
        f.caret = @intCast(text.len);
        f.anchor = f.caret;
    }
    const a = @min(f.caret, f.anchor, text.len);
    const b = @min(@max(f.caret, f.anchor), text.len);
    var kept: List(u8) = .{};
    defer kept.deinit(page.memory);
    try fitted(page, field, added, text, a, b, &kept);
    if (kept.len == 0 and a == b) return NONE;
    try putText(page, field, text, a, b, kept.items());
    f.caret = @intCast(a + kept.len);
    f.anchor = f.caret;
    return finish(page, true, NONE);
}

/// What a field takes of text put into its value `text` in place of the
/// bytes from `a` to `b`, into `out`, as Blink's fields filter what is
/// typed and pasted into them (their `FilterBeforeTextInserted`): bytes
/// that are no UTF-8 each a U+FFFD; in a textarea CR LF and CR an LF; in
/// a line of text the line breaks at its end left out and the others -
/// CR LF one - each a space; no more UTF-16 code units than `maxlength`
/// leaves room for, cut there. A number field takes only the characters
/// of a number, where one may stand (`numberTakes`) - its full-width
/// digits, minus and full stop as the ASCII ones -, and no `maxlength`.
fn fitted(page: *Page, field: *const Node, added: []const u8, text: []const u8, a: usize, b: usize, out: *List(u8)) Error!void {
    out.clear();
    const m = page.memory;
    const number = isHtml(field, .input) and mem.eql(u8, states.inputType(field), "number");
    const lines = isHtml(field, .textarea);
    var end = added.len;
    if (!lines) {
        while (end > 0 and (added[end - 1] == '\n' or added[end - 1] == '\r')) end -= 1;
    }
    var room: usize = std.math.maxInt(usize);
    if (!number) if (tree.attributeValue(field, "maxlength")) |ml| if (fields.nonNegative(ml)) |most| {
        const others = fields.codeUnits(text[0..a]) + fields.codeUnits(text[b..]);
        room = if (most > others) most - others else 0;
    };
    // A number's text before the caret as it grows.
    var left: List(u8) = .{};
    defer left.deinit(m);
    if (number) try left.appendSlice(m, text[0..a]);
    var i: usize = 0;
    while (i < end) {
        var char = utf8.next(added[0..end], &i);
        if (char == '\r') {
            if (i < end and added[i] == '\n') i += 1;
            char = '\n';
        }
        if (char == '\n' and !lines) char = ' ';
        if (number) {
            const c = numberChar(char) orelse continue;
            if (!numberTakes(left.items(), text[b..], c)) continue;
            try left.append(m, c);
            char = c;
        }
        const units: usize = if (char > 0xFFFF) 2 else 1;
        if (units > room) break;
        room -= units;
        var bytes: [4]u8 = undefined;
        try out.appendSlice(m, bytes[0..utf8.encode(char, &bytes)]);
    }
}

/// A character a number field takes, as the ASCII one: Blink's full-
/// width digits, minus - and the long vowel mark a Japanese input method
/// gives for it - and full stop read as theirs.
fn numberChar(char: u32) ?u8 {
    return switch (char) {
        '0'...'9', '.', 'e', 'E', '+', '-' => @intCast(char),
        0xFF10...0xFF19 => @intCast('0' + (char - 0xFF10)),
        0xFF0D, 0x30FC => '-',
        0xFF0E => '.',
        else => null,
    };
}

/// Whether a number field takes `c` with `left` before the caret and
/// `right` after what is marked, as Blink's does: a full stop where
/// there is none, no `e` before it and no sign after it but one after
/// an `e`; an `e` where there is none and no full stop after it; a sign
/// where there are not two, at the start or just after an `e` where
/// there is one - a `+` not at the start then -, and not just before
/// another; a digit not just before a sign at the start or after an `e`.
fn numberTakes(left: []const u8, right: []const u8, c: u8) bool {
    const sign = struct {
        fn is(x: u8) bool {
            return x == '+' or x == '-';
        }
    }.is;
    const e_left = mem.indexOfAny(u8, left, "eE") != null;
    const e_right = mem.indexOfAny(u8, right, "eE") != null;
    const after_e = left.len > 0 and (left[left.len - 1] == 'e' or left[left.len - 1] == 'E');
    const sign_next = right.len > 0 and sign(right[0]);
    switch (c) {
        '.' => {
            const first_sign = mem.indexOfAny(u8, right, "+-");
            const sign_not_after_e = if (first_sign) |s| s == 0 or (right[s - 1] != 'e' and right[s - 1] != 'E') else false;
            return mem.indexOfScalar(u8, left, '.') == null and mem.indexOfScalar(u8, right, '.') == null and !e_left and !sign_not_after_e;
        },
        'e', 'E' => return !e_left and !e_right and mem.indexOfScalar(u8, right, '.') == null,
        '+', '-' => {
            const signs = mem.count(u8, left, "+") + mem.count(u8, left, "-") + mem.count(u8, right, "+") + mem.count(u8, right, "-");
            if (signs >= 2) return false;
            if ((e_left or e_right) and !(left.len == 0 or after_e)) return false;
            if (sign_next) return false;
            return !(c == '+' and (e_left or e_right) and left.len == 0);
        },
        else => return !(sign_next and (left.len == 0 or after_e)),
    }
}

// --- a field's value, as the program has it -----------------------------------------------

/// A field's value into `out` (`FieldValue`): an `<input>`'s,
/// a `<textarea>`'s, a select's chosen options' values a line each, a
/// checkbox's or a radio button's where it is checked, a file field's
/// names a line each; false for an element that is none of them.
pub fn fieldValue(page: *Page, node: *const Node, out: *List(u8)) Error!bool {
    out.clear();
    if (!isHtml(node, .input) and !isHtml(node, .textarea) and !isHtml(node, .select)) return false;
    if (isHtml(node, .select)) {
        var at = fields.firstOption(node);
        var scratch: List(u8) = .{};
        defer scratch.deinit(page.memory);
        while (at) |o| : (at = fields.nextOptionOf(node, o)) {
            if (!forms_mod.selected(&page.forms, o)) continue;
            if (out.len > 0) try out.append(page.memory, '\n');
            scratch.clear();
            try forms_mod.optionValue(o, &scratch, page.memory);
            try out.appendSlice(page.memory, scratch.items());
        }
        return true;
    }
    const t = if (isHtml(node, .input)) states.inputType(node) else "";
    if (mem.eql(u8, t, "checkbox") or mem.eql(u8, t, "radio")) {
        if (forms_mod.checked(&page.forms, node)) try forms_mod.value(&page.forms, node, out, page.memory);
        return true;
    }
    if (mem.eql(u8, t, "file")) {
        try out.appendSlice(page.memory, forms_mod.changed(&page.forms, node) orelse "");
        return true;
    }
    try forms_mod.value(&page.forms, node, out, page.memory);
    return true;
}

/// A field's value set by the program (`SetFieldValue`): an `<input>`'s
/// or a `<textarea>`'s value, sanitised as its type says; a checkbox or
/// a radio button checked by its value - `on` without one -, unchecked
/// by any other; a select's options chosen by their values, a line
/// each; a file field's names, a line each. The page laid out again
/// where that changed anything.
pub fn setFieldValue(page: *Page, node: *const Node, value: []const u8) Error!bool {
    if (!isHtml(node, .input) and !isHtml(node, .textarea) and !isHtml(node, .select)) return false;
    if (isHtml(node, .select)) {
        var scratch: List(u8) = .{};
        defer scratch.deinit(page.memory);
        const multiple = tree.attribute(node, "multiple") != null;
        var at = fields.firstOption(node);
        var any = false;
        while (at) |o| : (at = fields.nextOptionOf(node, o)) {
            scratch.clear();
            try forms_mod.optionValue(o, &scratch, page.memory);
            var wanted = false;
            var it = mem.splitScalar(u8, value, '\n');
            while (it.next()) |one| {
                if (mem.eql(u8, one, scratch.items())) wanted = true;
            }
            if (wanted and !multiple and any) wanted = false;
            if (wanted) any = true;
            try page.forms.options.put(page.memory, o, wanted);
        }
        _ = try finish(page, true, NONE);
        return true;
    }
    const t = if (isHtml(node, .input)) states.inputType(node) else "";
    if (mem.eql(u8, t, "checkbox") or mem.eql(u8, t, "radio")) {
        var own: List(u8) = .{};
        defer own.deinit(page.memory);
        try forms_mod.value(null, node, &own, page.memory);
        try page.forms.setChecked(node, mem.eql(u8, value, own.items()), false);
    } else if (mem.eql(u8, t, "file")) {
        try page.forms.setRaw(node, value, false);
    } else {
        try page.forms.setValue(node, value, false);
    }
    _ = try finish(page, true, NONE);
    return true;
}

/// The select whose first child element `node` is in, where that is a
/// `<button>`: the button a select of `appearance: base-select` shows
/// (since 1.77).
fn selectButtonOf(node: *const Node) ?*const Node {
    var at: ?*const Node = node;
    while (at) |a| : (at = a.parent) {
        if (!isHtml(a, .button)) continue;
        const select = a.parent orelse return null;
        if (!isHtml(select, .select)) return null;
        var first = select.first;
        while (first) |f| : (first = f.next) if (f.kind == tree.ELEMENT) break;
        return if (first == a) select else null;
    }
    return null;
}

/// What a press at `node` in the open list of `select` is on: an
/// option of it - null for one disabled, or a group's label -; none
/// where it is on no option of it.
fn pickedOption(select: *const Node, node: *const Node) ??*const Node {
    var at: ?*const Node = node;
    while (at) |a| : (at = a.parent) {
        if (a == select) return null;
        if (isHtml(a, .option)) {
            if (selectOf(a) != select) return null;
            if (states.of(a).disabled) return @as(?*const Node, null);
            return a;
        }
        if (isHtml(a, .optgroup) and a.parent == select) return @as(?*const Node, null);
    }
    return null;
}

// --- dialogs and popovers -------------------------------------------------------------

/// Whether (`x`, `y`) is in the border box of `node` as it is drawn
/// (`laidAt`).
fn within(page: *Page, node: *const Node, x: i32, y: i32) bool {
    const at = laidAt(page, node, x, y) orelse return false;
    const r = at.box;
    return at.x >= r.x and at.x < r.x + r.width and at.y >= r.y and at.y < r.y + r.height;
}

/// A point of the page as it is drawn, taken into the layout of a box,
/// and that box as laid out.
const LaidAt = struct { box: page_mod.Rect, x: i32, y: i32 };

/// Where the point (`x`, `y`) of the page as it is drawn - in 64ths, as
/// a press is - is in the layout of `node`'s border box: back through
/// the transforms of the boxes it is in and its own, a drawn
/// `<foreignObject>`'s place in its `<svg>` among them, as Chrome 158
/// takes a press into a box; with that box as laid out (`Page.nodeBox`).
/// Null where it makes none, or its transform shows it edge on (since
/// 1.61).
fn laidAt(page: *Page, node: *const Node, x: i32, y: i32) ?LaidAt {
    const placed = page.nodePlaced(node, false) orelse return null;
    const turn = placed.turn orelse return .{ .box = placed.box, .x = x, .y = y };
    const back = turn.invert() orelse return null;
    const at = back.apply(.{ .x = @as(f32, @floatFromInt(x)) / seam.unit, .y = @as(f32, @floatFromInt(y)) / seam.unit }) orelse return null;
    return .{ .box = placed.box, .x = seam.clampUnits(@round(@as(f64, at.x) * seam.unit)), .y = seam.clampUnits(@round(@as(f64, at.y) * seam.unit)) };
}

/// Whether a modal dialog leaves `node` inert: it is outside the one
/// shown last and all of the top layer above that.
fn inert(page: *Page, node: *const Node) bool {
    const m = page.top.topModal() orelse return false;
    return !page.top.holds(m, node);
}

/// What a `popover` attribute makes an element: an `auto` popover - a
/// `hint` one too -, a `manual` one - for a value it does not know as
/// well -; none without one.
fn popoverKind(node: *const Node) ?top_mod.Kind {
    if (node.kind != tree.ELEMENT or node.space != tree.NS_HTML) return null;
    const v = tree.attributeValue(node, "popover") orelse return null;
    if (v.len == 0 or std.ascii.eqlIgnoreCase(v, "auto") or std.ascii.eqlIgnoreCase(v, "hint")) return .popover_auto;
    return .popover_manual;
}

/// What a button with `commandfor` or `popovertarget` does to the
/// element it names (HTML's command steps and popover target attribute
/// activation behavior). Whether that changed anything.
fn invoke(page: *Page, button: *const Node) Error!bool {
    const root = tree.rootOf(button);
    if (tree.attributeValue(button, "commandfor")) |id| {
        const target = tree.findId(root, id) orelse return false;
        const command = tree.attributeValue(button, "command") orelse return false;
        const eql = std.ascii.eqlIgnoreCase;
        if (popoverKind(target) != null) {
            if (eql(command, "toggle-popover")) return togglePopover(page, target, button, null);
            if (eql(command, "show-popover")) return togglePopover(page, target, button, true);
            if (eql(command, "hide-popover")) return togglePopover(page, target, button, false);
        }
        if (isHtml(target, .dialog)) {
            if (eql(command, "show-modal")) return showModal(page, target, button);
            if (eql(command, "close") or eql(command, "request-close")) return closeDialog(page, target);
        }
        return false;
    }
    const id = tree.attributeValue(button, "popovertarget") orelse return false;
    const target = tree.findId(root, id) orelse return false;
    if (popoverKind(target) == null) return false;
    const action = tree.attributeValue(button, "popovertargetaction") orelse "toggle";
    const show: ?bool = if (std.ascii.eqlIgnoreCase(action, "show")) true else if (std.ascii.eqlIgnoreCase(action, "hide")) false else null;
    return togglePopover(page, target, button, show);
}

/// A popover shown (`show` true), hidden (false) or the other of the
/// two (null).
fn togglePopover(page: *Page, popover: *const Node, invoker: ?*const Node, show: ?bool) Error!bool {
    const showing = page.top.isPopoverOpen(popover);
    const want = show orelse !showing;
    if (want == showing) return false;
    if (want) return showPopover(page, popover, invoker);
    return hidePopover(page, popover);
}

/// The last `auto` popover of the top layer that holds `node` or the
/// button `invoker` - what a popover shown for them stays open in -;
/// none.
fn popoverAncestor(page: *Page, node: *const Node, invoker: ?*const Node) ?usize {
    const all = page.top.items();
    var i = all.len;
    while (i > 0) {
        i -= 1;
        const e = all[i];
        if (e.kind != .popover_auto or e.node == node) continue;
        if (flat.isInclusiveAncestor(e.node, node)) return i;
        if (invoker) |b| if (flat.isInclusiveAncestor(e.node, b)) return i;
    }
    return null;
}

/// The `auto` popovers shown after the one at `until` hidden, the last
/// first; all of them for none.
fn hideAutoPopoversAbove(page: *Page, until: ?usize) Error!bool {
    var changed = false;
    while (true) {
        const all = page.top.items();
        var i = all.len;
        const lowest: usize = if (until) |u| u + 1 else 0;
        var found: ?*const Node = null;
        while (i > lowest) {
            i -= 1;
            if (all[i].kind == .popover_auto) {
                found = all[i].node;
                break;
            }
        }
        const node = found orelse return changed;
        if (try hideOne(page, node)) changed = true;
    }
}

fn showPopover(page: *Page, popover: *const Node, invoker: ?*const Node) Error!bool {
    const kind = popoverKind(popover) orelse return false;
    // A dialog shown modal or open is no popover to show.
    if (isHtml(popover, .dialog) and tree.attribute(popover, "open") != null) return false;
    if (kind == .popover_auto) _ = try hideAutoPopoversAbove(page, popoverAncestor(page, popover, invoker));
    try page.top.add(page.memory, .{ .node = popover, .kind = kind, .invoker = invoker, .focus_before = page.user.focus });
    // The focus to what in it says `autofocus`.
    if (autofocusIn(popover)) |f| _ = try setFocus(page, f, true);
    return true;
}

/// A popover hidden, and the `auto` ones shown after it: the focus back
/// where it was before where it was in it.
fn hidePopover(page: *Page, popover: *const Node) Error!bool {
    const i = page.top.indexOf(popover) orelse return false;
    if (page.top.items()[i].kind == .popover_auto) _ = try hideAutoPopoversAbove(page, i);
    return hideOne(page, popover);
}

fn hideOne(page: *Page, node: *const Node) Error!bool {
    const e = page.top.remove(node) orelse return false;
    if (page.user.focus) |f| if (flat.isInclusiveAncestor(node, f)) {
        _ = try setFocus(page, e.focus_before, true);
    };
    return true;
}

/// A dialog shown modal (`show-modal`): `open`, in the top layer, the
/// popovers it is not in hidden, the focus in it - to what says
/// `autofocus`, else the first that takes it, else the dialog.
fn showModal(page: *Page, dialog: *const Node, invoker: ?*const Node) Error!bool {
    if (tree.attribute(dialog, "open") != null) return false;
    if (page.top.isPopoverOpen(dialog)) return false;
    _ = dom.setAttribute(tree.Doc.of(page.document), @constCast(dialog), "open", "");
    _ = try hideAutoPopoversAbove(page, popoverAncestor(page, dialog, null));
    try page.top.add(page.memory, .{ .node = dialog, .kind = .modal, .invoker = invoker, .focus_before = page.user.focus });
    const to = autofocusIn(dialog) orelse firstFocusableIn(dialog) orelse dialog;
    _ = try setFocus(page, to, true);
    return true;
}

/// A dialog closed: no longer `open`, out of the top layer, the focus
/// back where it was before it was shown modal.
fn closeDialog(page: *Page, dialog: *const Node) Error!bool {
    if (tree.attribute(dialog, "open") == null) return false;
    dom.removeAttribute(@constCast(dialog), "open");
    if (page.top.remove(dialog)) |e| {
        if (e.kind == .modal or (page.user.focus != null and flat.isInclusiveAncestor(dialog, page.user.focus.?))) {
            _ = try setFocus(page, e.focus_before, true);
        }
    } else if (page.user.focus) |f| if (flat.isInclusiveAncestor(dialog, f)) {
        _ = try setFocus(page, null, true);
    };
    return true;
}

/// A dialog's `closedby`: `any` (a press outside closes it too),
/// `closerequest` (Escape does), `none`; for none it knows, a modal's is
/// `closerequest`, any other's `none`.
const ClosedBy = enum { any, close_request, none };

fn closedBy(dialog: *const Node, modal: bool) ClosedBy {
    if (tree.attributeValue(dialog, "closedby")) |v| {
        if (std.ascii.eqlIgnoreCase(v, "any")) return .any;
        if (std.ascii.eqlIgnoreCase(v, "closerequest")) return .close_request;
        if (std.ascii.eqlIgnoreCase(v, "none")) return .none;
    }
    return if (modal) .close_request else .none;
}

/// Escape (a close request): the last of the top layer that one closes -
/// an `auto` popover, a modal dialog but one `closedby=none` - closed.
fn closeRequest(page: *Page) Error!bool {
    const all = page.top.items();
    var i = all.len;
    while (i > 0) {
        i -= 1;
        const e = all[i];
        switch (e.kind) {
            .popover_manual => continue,
            .popover_auto => return hidePopover(page, e.node),
            .modal => {
                if (closedBy(e.node, true) == .none) return false;
                return closeDialog(page, e.node);
            },
        }
    }
    return false;
}

/// A press at `start` (none: on nothing) light dismisses what of the
/// top layer it is outside: the `auto` popovers shown after the last it
/// is in - or in the button that showed it, or one that names it -, a
/// modal dialog `closedby=any` shown last.
fn lightDismiss(page: *Page, start: ?*const Node) Error!bool {
    var changed = false;
    const all = page.top.items();
    if (all.len > 0) {
        const e = all[all.len - 1];
        if (e.kind == .modal and closedBy(e.node, true) == .any) {
            const inside = if (start) |s| flat.isInclusiveAncestor(e.node, s) else false;
            if (!inside) changed = try closeDialog(page, e.node);
        }
    }
    var until: ?usize = null;
    if (start) |s| {
        const now = page.top.items();
        var i = now.len;
        while (i > 0) {
            i -= 1;
            const e = now[i];
            if (e.kind != .popover_auto) continue;
            const named = if (invokerOf(s)) |b| namedPopover(b) == e.node else false;
            const in_it = named or flat.isInclusiveAncestor(e.node, s) or (e.invoker != null and flat.isInclusiveAncestor(e.invoker.?, s));
            if (in_it) {
                until = i;
                break;
            }
        }
    }
    if (try hideAutoPopoversAbove(page, until)) changed = true;
    return changed;
}

/// The button a press at `node` is on; none.
fn invokerOf(node: *const Node) ?*const Node {
    var at: ?*const Node = node;
    while (at) |a| : (at = flat.parentOf(a)) {
        if (isHtml(a, .button) or isHtml(a, .input)) return a;
    }
    return null;
}

/// The popover a button names by `popovertarget` or `commandfor`; none.
fn namedPopover(button: *const Node) ?*const Node {
    const id = tree.attributeValue(button, "commandfor") orelse tree.attributeValue(button, "popovertarget") orelse return null;
    const target = tree.findId(tree.rootOf(button), id) orelse return null;
    return if (popoverKind(target) != null) target else null;
}

/// The first element in `root` - itself among them - that says
/// `autofocus` and takes the focus.
fn autofocusIn(root: *const Node) ?*const Node {
    if (tree.attribute(root, "autofocus") != null and focusable(root)) return root;
    var at = root.first;
    while (at) |n| : (at = tree.nextInTree(n, root)) {
        if (n.kind == tree.ELEMENT and tree.attribute(n, "autofocus") != null and focusable(n)) return n;
    }
    return null;
}

fn firstFocusableIn(root: *const Node) ?*const Node {
    var at = root.first;
    while (at) |n| : (at = tree.nextInTree(n, root)) {
        if (focusable(n) and (tabIndex(n) orelse 0) >= 0) return n;
    }
    return null;
}
