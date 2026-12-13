// SPDX-License-Identifier: MIT
//! A form sent (HTML's §4.10.21.3 and §4.10.21.4, html.library 1.6,
//! E46): its entry list - each field's name and value in the order of
//! the tree, a file field's files, the button that sent it -, its
//! method, its address read against the page's, and its body, encoded as
//! `application/x-www-form-urlencoded`, `multipart/form-data` or
//! `text/plain`, always in UTF-8; a GET's entries the address's query.
//! And what else a press or a key leaves for the program: a link to
//! follow, a file field that wants files (`Pending`).

const std = @import("std");
const mem = std.mem;
const sdk_html = @import("sdk").html;
const tree = @import("../tree.zig");
const states = @import("../states.zig");
const memory_mod = @import("../memory.zig");
const forms_mod = @import("forms.zig");
const fields = @import("fields.zig");

const Memory = memory_mod.Memory;
const List = memory_mod.List;
const Node = tree.Node;
const isHtml = tree.isHtml;
const Forms = forms_mod.Forms;

pub const Error = memory_mod.Error;

/// What the last press or key left for the program (`FormSubmission`):
/// `action` is `HTMLACT_SUBMIT`, `_FILE` or `_LINK`, or `_NONE` for
/// nothing.
pub const Pending = struct {
    action: u32 = sdk_html.HTMLACT_NONE,
    node: ?*const Node = null,
    post: bool = false,
    /// Whether the press or key changed the page too - the focus moved,
    /// a field shown as not valid -: laid out again.
    changed: bool = false,
    /// Each with a NUL after it.
    address: List(u8) = .{},
    content_type: List(u8) = .{},
    body: List(u8) = .{},

    pub fn clear(p: *Pending) void {
        p.action = sdk_html.HTMLACT_NONE;
        p.node = null;
        p.post = false;
        p.changed = false;
        p.address.clear();
        p.content_type.clear();
        p.body.clear();
    }

    pub fn deinit(p: *Pending, memory: Memory) void {
        p.address.deinit(memory);
        p.content_type.deinit(memory);
        p.body.deinit(memory);
    }
};

/// What reads an address against the page's own and its `<base>`, into
/// `into` with a NUL after it; null where it cannot be read.
pub const Resolve = struct {
    context: *anyopaque,
    resolve: *const fn (context: *anyopaque, address: []const u8, base: ?[]const u8, into: []u8) ?[:0]const u8,
};

/// What reads a file a file field holds, by its name, for a form sent as
/// `multipart/form-data`; null where it cannot be read. `release` gives
/// the bytes back.
pub const Files = struct {
    context: *anyopaque,
    read: *const fn (context: *anyopaque, name: [:0]const u8) ?[]const u8,
    release: *const fn (context: *anyopaque, bytes: []const u8) void,
};

const Entry = struct {
    name: []const u8,
    value: []const u8,
    /// A file's: its name as the program gave it; the value is empty.
    file: ?[]const u8 = null,
};

pub const Sender = struct {
    memory: Memory,
    forms: ?*const Forms,
    resolve: ?Resolve,
    files: ?Files,
    /// The page's `<base href>`.
    base: ?[]const u8,

    /// A link followed: its address, read against the page's, with the
    /// place on the page it names - `/#faq` on `http://host/` comes to
    /// `http://host/#faq` -, which reading it leaves off (since 1.13).
    /// One that names only a place, `#faq`, is kept as it is written.
    pub fn link(s: Sender, anchor: *const Node, out: *Pending) Error!void {
        out.clear();
        out.action = sdk_html.HTMLACT_LINK;
        out.node = anchor;
        // An SVG link's XLink address too (since 1.62).
        const written = tree.attributeValue(anchor, "href") orelse states.svgLinkAddress(anchor) orelse "";
        const href = mem.trim(u8, written, " \t\n\r\x0C");
        if (!try s.address(href, &out.address)) return;
        const hash = mem.indexOfScalar(u8, href, '#') orelse return;
        // The address read has no place of its own: the NUL after it
        // gives way to the link's.
        _ = out.address.pop();
        try out.address.appendSlice(s.memory, href[hash..]);
        try out.address.append(s.memory, 0);
    }

    /// `text` read against the page's address and `<base>` into `out`,
    /// with a NUL; as it is where nothing reads it. Whether it was read.
    fn address(s: Sender, text: []const u8, out: *List(u8)) Error!bool {
        out.clear();
        var room: [2048]u8 = undefined;
        const read = if (s.resolve) |r| r.resolve(r.context, text, s.base, &room) else null;
        try out.appendSlice(s.memory, if (read) |a| a else text);
        try out.append(s.memory, 0);
        return read != null;
    }

    /// The form `form` sent by `submitter` (null for one sent by Enter
    /// with no button), pressed at (`x`, `y`) pixels into it where it is
    /// a picture. Its method `dialog` sends nothing: false then.
    pub fn send(s: Sender, form: *const Node, submitter: ?*const Node, x: i32, y: i32, out: *Pending) Error!bool {
        out.clear();
        const method = attributeOf(submitter, form, "formmethod", "method") orelse "get";
        if (std.ascii.eqlIgnoreCase(method, "dialog")) return false;
        const post = std.ascii.eqlIgnoreCase(method, "post");
        const enctype = attributeOf(submitter, form, "formenctype", "enctype") orelse "";
        const Kind = enum { urlencoded, multipart, plain };
        const kind: Kind = if (!post) .urlencoded else if (std.ascii.eqlIgnoreCase(enctype, "multipart/form-data")) .multipart else if (std.ascii.eqlIgnoreCase(enctype, "text/plain")) .plain else .urlencoded;

        var entries: List(Entry) = .{};
        defer entries.deinit(s.memory);
        var bytes: List(u8) = .{};
        defer bytes.deinit(s.memory);
        var offsets: List([2]usize) = .{};
        defer offsets.deinit(s.memory);
        try s.entryList(form, submitter, x, y, &bytes, &offsets);
        // The entries' slices, now that the bytes no longer move: name,
        // value and file name in turn.
        var i: usize = 0;
        const all = bytes.items();
        const spans = offsets.items();
        while (i + 2 < spans.len) : (i += 3) {
            const file_span = spans[i + 2];
            try entries.append(s.memory, .{
                .name = all[spans[i][0]..spans[i][1]],
                .value = all[spans[i + 1][0]..spans[i + 1][1]],
                .file = if (file_span[0] == std.math.maxInt(usize)) null else all[file_span[0]..file_span[1]],
            });
        }

        out.action = sdk_html.HTMLACT_SUBMIT;
        out.node = submitter orelse form;
        out.post = post;
        const action = mem.trim(u8, attributeOf(submitter, form, "formaction", "action") orelse "", " \t\n\r\x0C");
        _ = try s.address(action, &out.address);
        switch (kind) {
            .urlencoded => {
                var query: List(u8) = .{};
                defer query.deinit(s.memory);
                try urlencoded(s.memory, entries.items(), &query);
                if (post) {
                    try out.body.appendSlice(s.memory, query.items());
                    try out.content_type.appendSlice(s.memory, "application/x-www-form-urlencoded\x00");
                } else {
                    // The address's query replaced by the entries, its
                    // fragment kept.
                    var a: List(u8) = .{};
                    defer a.deinit(s.memory);
                    const old = out.address.items()[0 .. out.address.len - 1];
                    const hash = mem.indexOfScalar(u8, old, '#') orelse old.len;
                    const ask = mem.indexOfScalar(u8, old[0..hash], '?') orelse hash;
                    try a.appendSlice(s.memory, old[0..ask]);
                    try a.append(s.memory, '?');
                    try a.appendSlice(s.memory, query.items());
                    try a.appendSlice(s.memory, old[hash..]);
                    try a.append(s.memory, 0);
                    out.address.clear();
                    try out.address.appendSlice(s.memory, a.items());
                }
            },
            .multipart => try s.multipart(entries.items(), out),
            .plain => {
                for (entries.items()) |e| {
                    try out.body.appendSlice(s.memory, e.name);
                    try out.body.append(s.memory, '=');
                    try out.body.appendSlice(s.memory, if (e.file) |f| baseName(f) else e.value);
                    try out.body.appendSlice(s.memory, "\r\n");
                }
                try out.content_type.appendSlice(s.memory, "text/plain;charset=UTF-8\x00");
            },
        }
        return true;
    }

    /// The form's entries (§4.10.21.4's constructing the entry list):
    /// three spans of `bytes` each - name, value, file name (maxInt for
    /// none) -, line ends made CR LF.
    fn entryList(s: Sender, form: *const Node, submitter: ?*const Node, x: i32, y: i32, bytes: *List(u8), spans: *List([2]usize)) Error!void {
        const m = s.memory;
        var scratch: List(u8) = .{};
        defer scratch.deinit(m);
        const root = tree.rootOf(form);
        var at = root.first;
        while (at) |n| : (at = tree.nextInTree(n, root)) {
            if (n.kind != tree.ELEMENT or n.space != tree.NS_HTML) continue;
            if (forms_mod.formOwner(n) != form) continue;
            if (inDatalist(n) or states.of(n).disabled) continue;
            const tag = tree.tagIn(n);
            if (tag != .input and tag != .button and tag != .select and tag != .textarea) continue;
            const t: []const u8 = if (tag == .input) states.inputType(n) else "";
            const is_button = tag == .button or oneOf(t, &.{ "submit", "image", "reset", "button" });
            if (is_button and n != submitter) continue;
            if (oneOf(t, &.{ "checkbox", "radio" }) and !forms_mod.checked(s.forms, n)) continue;
            const name = tree.attributeValue(n, "name") orelse "";
            if (mem.eql(u8, t, "image")) {
                var room: [32]u8 = undefined;
                for ([_][]const u8{ ".x", ".y" }, [_]i32{ x, y }) |suffix, v| {
                    const start = bytes.len;
                    if (name.len > 0) try bytes.appendSlice(m, name);
                    try bytes.appendSlice(m, if (name.len > 0) suffix else suffix[1..]);
                    try spans.append(m, .{ start, bytes.len });
                    const vs = bytes.len;
                    try bytes.appendSlice(m, std.fmt.bufPrint(&room, "{d}", .{v}) catch "0");
                    try spans.append(m, .{ vs, bytes.len });
                    try spans.append(m, .{ std.math.maxInt(usize), 0 });
                }
                continue;
            }
            if (name.len == 0) continue;
            if (tag == .select) {
                var o = fields.firstOption(n);
                while (o) |option| : (o = fields.nextOptionOf(n, option)) {
                    if (!forms_mod.selected(s.forms, option) or states.of(option).disabled) continue;
                    scratch.clear();
                    try forms_mod.optionValue(option, &scratch, m);
                    try add(m, bytes, spans, name, scratch.items(), null);
                }
                continue;
            }
            if (mem.eql(u8, t, "file")) {
                const names = forms_mod.changed(s.forms, n) orelse "";
                var it = mem.tokenizeScalar(u8, names, '\n');
                var any = false;
                while (it.next()) |file| {
                    any = true;
                    try add(m, bytes, spans, name, "", file);
                }
                if (!any) try add(m, bytes, spans, name, "", "");
                continue;
            }
            if (mem.eql(u8, t, "hidden") and std.ascii.eqlIgnoreCase(name, "_charset_")) {
                try add(m, bytes, spans, name, "UTF-8", null);
                continue;
            }
            try forms_mod.value(s.forms, n, &scratch, m);
            try add(m, bytes, spans, name, scratch.items(), null);
            // `dirname`: the direction of its text too.
            if (tree.attributeValue(n, "dirname")) |dirname| {
                if (dirname.len > 0 and (tag == .textarea or oneOf(t, &.{ "text", "search", "url", "tel", "email", "password", "hidden", "submit", "reset" }))) {
                    try add(m, bytes, spans, dirname, if (states.isRightToLeft(n)) "rtl" else "ltr", null);
                }
            }
        }
    }

    /// The entries as `multipart/form-data` (RFC 7578), each file's bytes
    /// read through `files`.
    fn multipart(s: Sender, entries: []const Entry, out: *Pending) Error!void {
        const m = s.memory;
        var boundary_room: [48]u8 = undefined;
        // A boundary no body holds by chance: from the entries' bytes.
        var hash: u64 = 0xcbf29ce484222325;
        for (entries) |e| {
            for (e.name) |c| hash = (hash ^ c) *% 0x100000001b3;
            for (e.value) |c| hash = (hash ^ c) *% 0x100000001b3;
        }
        const boundary = std.fmt.bufPrint(&boundary_room, "----PowerOSFormBoundary{x:0>16}", .{hash}) catch unreachable;
        for (entries) |e| {
            try out.body.appendSlice(m, "--");
            try out.body.appendSlice(m, boundary);
            try out.body.appendSlice(m, "\r\nContent-Disposition: form-data; name=\"");
            try escaped(m, &out.body, e.name);
            try out.body.append(m, '"');
            if (e.file) |file| {
                try out.body.appendSlice(m, "; filename=\"");
                try escaped(m, &out.body, baseName(file));
                try out.body.appendSlice(m, "\"\r\nContent-Type: application/octet-stream\r\n\r\n");
                if (file.len > 0) try s.fileBytes(file, &out.body);
            } else {
                try out.body.appendSlice(m, "\r\n\r\n");
                try out.body.appendSlice(m, e.value);
            }
            try out.body.appendSlice(m, "\r\n");
        }
        try out.body.appendSlice(m, "--");
        try out.body.appendSlice(m, boundary);
        try out.body.appendSlice(m, "--\r\n");
        try out.content_type.appendSlice(m, "multipart/form-data; boundary=");
        try out.content_type.appendSlice(m, boundary);
        try out.content_type.append(m, 0);
    }

    fn fileBytes(s: Sender, name: []const u8, out: *List(u8)) Error!void {
        const f = s.files orelse return;
        var room: [1024]u8 = undefined;
        if (name.len >= room.len) return;
        @memcpy(room[0..name.len], name);
        room[name.len] = 0;
        const bytes = f.read(f.context, room[0..name.len :0]) orelse return;
        defer f.release(f.context, bytes);
        try out.appendSlice(s.memory, bytes);
    }
};

/// An entry's name and value put in, their line ends CR LF (§4.10.21.6's
/// converting to a list of name-value pairs).
fn add(m: Memory, bytes: *List(u8), spans: *List([2]usize), name: []const u8, value: []const u8, file: ?[]const u8) Error!void {
    for ([_][]const u8{ name, value }) |part| {
        const start = bytes.len;
        var i: usize = 0;
        while (i < part.len) : (i += 1) {
            const c = part[i];
            if (c == '\r' or c == '\n') {
                try bytes.appendSlice(m, "\r\n");
                if (c == '\r' and i + 1 < part.len and part[i + 1] == '\n') i += 1;
            } else try bytes.append(m, c);
        }
        try spans.append(m, .{ start, bytes.len });
    }
    if (file) |f| {
        const start = bytes.len;
        try bytes.appendSlice(m, f);
        try spans.append(m, .{ start, bytes.len });
    } else try spans.append(m, .{ std.math.maxInt(usize), 0 });
}

/// The entries as `application/x-www-form-urlencoded`: each name and
/// value percent-encoded, a space a `+`, the pairs joined by `&`; a
/// file's its name.
fn urlencoded(m: Memory, entries: []const Entry, out: *List(u8)) Error!void {
    for (entries, 0..) |e, i| {
        if (i > 0) try out.append(m, '&');
        try percent(m, out, e.name);
        try out.append(m, '=');
        try percent(m, out, if (e.file) |f| baseName(f) else e.value);
    }
}

fn percent(m: Memory, out: *List(u8), text: []const u8) Error!void {
    const hex = "0123456789ABCDEF";
    for (text) |c| {
        if (std.ascii.isAlphanumeric(c) or c == '*' or c == '-' or c == '.' or c == '_') {
            try out.append(m, c);
        } else if (c == ' ') {
            try out.append(m, '+');
        } else {
            try out.appendSlice(m, &.{ '%', hex[c >> 4], hex[c & 15] });
        }
    }
}

/// A name in a `Content-Disposition`: its quotes and line ends escaped.
fn escaped(m: Memory, out: *List(u8), text: []const u8) Error!void {
    for (text) |c| switch (c) {
        '"' => try out.appendSlice(m, "%22"),
        '\r' => try out.appendSlice(m, "%0D"),
        '\n' => try out.appendSlice(m, "%0A"),
        else => try out.append(m, c),
    };
}

/// A file's name past its path (`dir/name`, `Volume:name`).
pub fn baseName(name: []const u8) []const u8 {
    const cut = mem.lastIndexOfAny(u8, name, "/:") orelse return name;
    return name[cut + 1 ..];
}

/// The submitter's attribute `own` where it has it, else the form's
/// `form_name`.
fn attributeOf(submitter: ?*const Node, form: *const Node, own: []const u8, form_name: []const u8) ?[]const u8 {
    if (submitter) |b| if (tree.attributeValue(b, own)) |v| return v;
    return tree.attributeValue(form, form_name);
}

fn inDatalist(node: *const Node) bool {
    var at = node.parent;
    while (at) |a| : (at = a.parent) {
        if (isHtml(a, .datalist)) return true;
    }
    return false;
}

fn oneOf(t: []const u8, comptime list: []const []const u8) bool {
    inline for (list) |one| {
        if (mem.eql(u8, t, one)) return true;
    }
    return false;
}
