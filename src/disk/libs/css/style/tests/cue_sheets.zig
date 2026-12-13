// SPDX-License-Identifier: MIT
//! Host tests of a WebVTT track's own sheets attached to the cues of a
//! media element (1.33, `Cascade.attachCueSheets`): cascaded with the
//! page's `::cue` and `::cue()` rules where a style attribute's
//! declarations stand, as Chrome 159 cascades them - each case below
//! measured there, a cue's root and nodes' computed styles read through
//! the DevTools protocol on the video's shadow tree -; and how long
//! they stay attached.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const test_memory = memory_module.test_memory;
const sheet_module = @import("../sheet.zig");
const Sheet = sheet_module.Sheet;
const cascade_module = @import("../cascade.zig");
const Cascade = cascade_module.Cascade;
const threads_module = @import("../threads.zig");

const testing = std.testing;

const green: u32 = 0xFF008000;
const red: u32 = 0xFFFF0000;
const blue: u32 = 0xFF0000FF;
const orange: u32 = 0xFFFFA500;
const purple: u32 = 0xFF800080;
const white: u32 = 0xFFFFFFFF;
const gray: u32 = 0xFF808080;
/// The user agent's background of a cue's root, `rgba(0, 0, 0, 0.8)`.
const shade: u32 = 0xCC000000;

/// The user agent's sheet as html.library's has it for cues, and the
/// white the box the cues are laid out in gives them.
const user_agent =
    \\video { color: rgb(255 255 255) }
    \\::cue { background-color: rgba(0, 0, 0, 0.8) }
    \\::cue(|*:future) { color: gray }
;

const Node = enum { root, b, i };
const What = enum { color, background, padding, opacity };

/// A case measured in Chrome 159: the page's sheet, the track's `STYLE`
/// blocks, and what the cue "said <b.x.y>bold</b> <00:02.000><i>later</i>"
/// at 1 second has of it - `padding` in pixels, `opacity` in hundredths.
const Case = struct {
    page: []const u8,
    track: []const []const u8,
    node: Node = .b,
    what: What = .color,
    want: u32,
};

const cases = [_]Case{
    // c1: the track's over the page's whatever its specificity.
    .{ .page = "video#v::cue(b.x) { color: rgb(255,0,0) }", .track = &.{"::cue(b) { color: rgb(0,128,0) }"}, .want = green },
    // c2: under the page's !important.
    .{ .page = "::cue(b) { color: rgb(0,0,255) !important }", .track = &.{"::cue(b) { color: rgb(0,128,0) }"}, .want = blue },
    // c3, c4: its own !important over the page's, unlayered or layered.
    .{ .page = "::cue(b) { color: rgb(0,0,255) !important }", .track = &.{"::cue(b) { color: rgb(255,165,0) !important }"}, .want = orange },
    .{ .page = "@layer l { ::cue(b) { color: rgb(0,0,255) !important } }", .track = &.{"::cue(b) { color: rgb(255,165,0) !important }"}, .want = orange },
    // c5: its @layer passed over - the later rule wins.
    .{ .page = "", .track = &.{"::cue(b) { color: rgb(255,0,0) } @layer a { ::cue(b) { color: rgb(0,128,0) } }"}, .want = green },
    // c6: `::cue()`'s compound adds no specificity among the track's.
    .{ .page = "", .track = &.{"::cue(b.x) { color: rgb(255,0,0) } ::cue(b) { color: rgb(0,128,0) }"}, .want = green },
    // c7: the root too.
    .{ .page = "video::cue { color: rgb(255,0,0) }", .track = &.{"::cue { color: rgb(0,128,0) }"}, .node = .root, .want = green },
    // c8: `revert` goes back to the user agent's, past the page's.
    .{ .page = "::cue(b) { color: rgb(255,0,0) }", .track = &.{"::cue(b) { color: revert }"}, .want = white },
    // c9: `revert-layer` goes back to the page's, past every rule of the
    // track's.
    .{ .page = "::cue(b) { color: rgb(255,0,0) }", .track = &.{"::cue(b) { color: rgb(0,0,255) } ::cue(b) { color: revert-layer }"}, .want = red },
    // c10, c11: the root over the page's of an id and a class; its
    // !important over the page's layered one.
    .{ .page = "video#v.film::cue { color: rgb(255,0,0) }", .track = &.{"::cue { color: rgb(0,128,0) }"}, .node = .root, .want = green },
    .{ .page = "@layer x { ::cue { color: rgb(255,0,0) !important } }", .track = &.{"::cue { color: rgb(0,128,0) !important }"}, .node = .root, .want = green },
    // c12: the root's background reverted: the user agent's.
    .{ .page = "::cue { background-color: rgb(255,0,0) }", .track = &.{"::cue { background-color: revert }"}, .node = .root, .what = .background, .want = shade },
    // c13: over the user agent's background.
    .{ .page = "", .track = &.{"::cue { background-color: rgb(0,128,0) }"}, .node = .root, .what = .background, .want = green },
    // c14: a node inherits the root's colour from the track.
    .{ .page = "video::cue(i) { color: rgb(255,0,0) }", .track = &.{"::cue { color: rgb(0,128,0) }"}, .want = green },
    // c15: the later STYLE block wins.
    .{ .page = "", .track = &.{ "::cue(b) { color: rgb(255,0,0) }", "::cue(b) { color: rgb(0,128,0) }" }, .want = green },
    // c16: `video::cue` matches nothing in a track's sheet.
    .{ .page = "", .track = &.{"::cue(b) { color: rgb(0,128,0) } video::cue(b) { color: rgb(128,0,128) }"}, .want = green },
    // c17: `@supports` asked.
    .{ .page = "", .track = &.{"@supports (color: red) { ::cue(b) { color: rgb(0,128,0) } } @supports (foo: bar) { ::cue(b) { color: rgb(255,0,0) } }"}, .want = green },
    // c18: what a cue does not take, passed over.
    .{ .page = "", .track = &.{"::cue(b) { padding-left: 10px; color: rgb(0,128,0) }"}, .what = .padding, .want = 0 },
    // c19, c20: `@scope` in a track's sheet holds nowhere.
    .{ .page = "", .track = &.{"::cue(b) { color: rgb(0,128,0) } @scope (video) { ::cue(b) { color: rgb(255,0,0) } }"}, .want = green },
    .{ .page = "", .track = &.{"::cue(b) { color: rgb(0,128,0) } @scope { ::cue(b) { color: rgb(255,0,0) } }"}, .want = green },
    // c21: the page's layered !important over its unlayered one; the
    // track's normal under both.
    .{ .page = "::cue(b) { color: rgb(0,0,255) !important } @layer l { ::cue(b) { color: rgb(0,128,0) !important } }", .track = &.{"::cue(b) { color: rgb(255,0,0) }"}, .want = green },
    // c22: over the page's layered and its most specific.
    .{ .page = "@layer l { ::cue(b) { color: rgb(255,0,0) } } video#v::cue(b.x.y) { color: rgb(255,0,0) }", .track = &.{"::cue(b) { color: rgb(0,128,0) }"}, .want = green },
    // c23, c24: the page's `::cue()` compound adds no specificity either.
    .{ .page = "::cue(b.x) { color: rgb(255,0,0) } ::cue(b) { color: rgb(0,128,0) }", .track = &.{}, .want = green },
    .{ .page = "video::cue(b) { color: rgb(0,128,0) } ::cue(b.x.y) { color: rgb(255,0,0) }", .track = &.{}, .want = green },
    // c25: the video's custom properties.
    .{ .page = "video { --c: rgb(0,128,0) }", .track = &.{"::cue(b) { color: var(--c) }"}, .want = green },
    // c26: `@media` asked.
    .{ .page = "", .track = &.{"@media (min-width: 1px) { ::cue(b) { color: rgb(0,128,0) } } @media (max-width: 1px) { ::cue(b) { color: rgb(255,0,0) } }"}, .want = green },
    // c27: `:past` and `:future`, over the user agent's grey.
    .{ .page = "", .track = &.{"::cue(:past) { color: rgb(0,128,0) } ::cue(:future) { color: rgb(0,0,255) }"}, .node = .i, .want = blue },
    .{ .page = "", .track = &.{"::cue(:past) { color: rgb(0,128,0) } ::cue(:future) { color: rgb(0,0,255) }"}, .want = green },
    // c28 to c32: what is before `::cue` matched against an element of
    // no name outside the tree: not `:root`; `*`, `:not(video)`,
    // `:empty`, `:first-child`.
    .{ .page = "", .track = &.{"::cue(b) { color: rgb(0,128,0) } :root::cue(b) { color: rgb(128,0,128) }"}, .want = green },
    .{ .page = "", .track = &.{"::cue(b) { color: rgb(0,128,0) } *::cue(b) { color: rgb(128,0,128) }"}, .want = purple },
    .{ .page = "", .track = &.{"::cue(b) { color: rgb(0,128,0) } :not(video)::cue(b) { color: rgb(128,0,128) }"}, .want = purple },
    .{ .page = "", .track = &.{"::cue(b) { color: rgb(0,128,0) } :empty::cue(b) { color: rgb(128,0,128) }"}, .want = purple },
    .{ .page = "", .track = &.{"::cue(b) { color: rgb(0,128,0) } :first-child::cue(b) { color: rgb(128,0,128) }"}, .want = purple },
    // c33: layers named first passed over too.
    .{ .page = "", .track = &.{"@layer a, b; @layer b { ::cue(b) { color: rgb(255,0,0) } } @layer a { ::cue(b) { color: rgb(0,128,0) } }"}, .want = green },
    // c34, c35: what is before `::cue` counts among the track's.
    .{ .page = "", .track = &.{":not(video)::cue(b) { color: rgb(0,128,0) } ::cue(b) { color: rgb(255,0,0) }"}, .want = green },
    .{ .page = "", .track = &.{":first-child::cue(b) { color: rgb(0,128,0) } *::cue(b) { color: rgb(255,0,0) }"}, .want = green },
    // c36: `:has()` matches nothing there; the element is defined.
    .{ .page = "", .track = &.{"::cue(b) { color: rgb(0,128,0) } :has(*)::cue(b) { color: rgb(128,0,128) } :not(:defined)::cue(b) { color: rgb(255,0,0) }"}, .want = green },
    // c37: `@container` with no container holds not.
    .{ .page = "", .track = &.{"::cue(b) { color: rgb(0,128,0) } @container (min-width: 1px) { ::cue(b) { color: rgb(255,0,0) } }"}, .want = green },
    // c38: the page's !important over the track's on the root, the
    // rest of each where the other sets none.
    .{ .page = "::cue { color: rgb(255,0,0) !important; background-color: rgb(0,0,255) }", .track = &.{"::cue { color: rgb(0,128,0); opacity: 0.5 }"}, .node = .root, .want = red },
    .{ .page = "::cue { color: rgb(255,0,0) !important; background-color: rgb(0,0,255) }", .track = &.{"::cue { color: rgb(0,128,0); opacity: 0.5 }"}, .node = .root, .what = .background, .want = blue },
    .{ .page = "::cue { color: rgb(255,0,0) !important; background-color: rgb(0,0,255) }", .track = &.{"::cue { color: rgb(0,128,0); opacity: 0.5 }"}, .node = .root, .what = .opacity, .want = 50 },
};

/// A cascade of the user agent's sheet and a page's, and a `<body>` with
/// a `<video id=v class=film>` in it entered.
const Page = struct {
    cascade: *Cascade,
    sheets: [2]*Sheet,
    video: *const css.Style,

    fn init(page_text: []const u8) !Page {
        const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
        errdefer cascade.deinit();
        const ua = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
        errdefer sheet_module.dispose(ua);
        const sheet = try sheet_module.parse(test_memory, page_text, .{});
        errdefer sheet_module.dispose(sheet);
        try cascade.addSheet(ua);
        try cascade.addSheet(sheet);
        const body = css.Element{ .name = "body", .flags = .{ .root = true } };
        _ = (try cascade.enter(&body)).?;
        const classes = [_][*:0]const u8{"film"};
        const video = css.Element{ .name = "video", .id = "v", .classes = &classes, .class_count = 1 };
        const video_style = (try cascade.enter(&video)).?;
        return .{ .cascade = cascade, .sheets = .{ ua, sheet }, .video = video_style };
    }

    fn deinit(page: *Page) void {
        page.cascade.leave();
        page.cascade.leave();
        page.cascade.deinit();
        for (page.sheets) |s| sheet_module.dispose(s);
    }

    fn root(page: *Page) !*const css.Style {
        return (try page.cascade.styleOver(.cue, 0, page.video)).?;
    }

    /// A node of the cue as html.library hands it.
    fn node(page: *Page, which: Node, parent: *const css.Style) !*const css.Style {
        const classes = [_][*:0]const u8{ "x", "y" };
        const e: css.Element = switch (which) {
            .root => unreachable,
            .b => .{ .name = "b", .namespace = "", .classes = &classes, .class_count = 2, .index = 1, .count = 2, .type_index = 1, .type_count = 1, .state = .{ .past = true }, .flags = .{ .not_html = true } },
            .i => .{ .name = "i", .namespace = "", .index = 2, .count = 2, .type_index = 1, .type_count = 1, .state = .{ .future = true }, .flags = .{ .not_html = true } },
        };
        return (try page.cascade.styleCue(&e, parent)).?;
    }
};

/// A track's sheets read; given back with `dispose`.
const Track = struct {
    sheets: [4]*const Sheet = undefined,
    count: usize = 0,

    fn init(texts: []const []const u8) !Track {
        var t = Track{};
        errdefer t.deinit();
        for (texts) |text| {
            t.sheets[t.count] = try sheet_module.parse(test_memory, text, .{});
            t.count += 1;
        }
        return t;
    }

    fn deinit(t: *Track) void {
        for (t.sheets[0..t.count]) |s| sheet_module.dispose(@constCast(s));
        t.count = 0;
    }

    fn list(t: *const Track) []const *const Sheet {
        return t.sheets[0..t.count];
    }
};

fn valueOf(style: *const css.Style, what: What) u32 {
    return switch (what) {
        .color => style.text.color.argb,
        .background => style.background.color.argb,
        .padding => @intFromFloat(style.edges.padding[3].px),
        .opacity => @intFromFloat(@round(style.box.opacity * 100)),
    };
}

test "a track's sheets cascaded with the page's ::cue rules as Chrome 159 cascades them: the cases measured there" {
    for (cases, 0..) |case, k| {
        var page = try Page.init(case.page);
        defer page.deinit();
        var track = try Track.init(case.track);
        defer track.deinit();
        try testing.expect(try page.cascade.attachCueSheets(track.list()));
        const root = try page.root();
        const style = if (case.node == .root) root else try page.node(case.node, root);
        testing.expectEqual(case.want, valueOf(style, case.what)) catch |err| {
            std.debug.print("case {d}: page \"{s}\"\n", .{ k, case.page });
            return err;
        };
    }
}

test "a track's sheets styled by StylePseudo too, and passed over by the page's other elements" {
    var page = try Page.init("");
    defer page.deinit();
    var track = try Track.init(&.{"::cue { color: rgb(0,128,0) } ::cue(b) { color: rgb(0,0,255) }"});
    defer track.deinit();
    try testing.expect(try page.cascade.attachCueSheets(track.list()));
    try testing.expectEqual(green, (try page.cascade.stylePseudo(.cue)).?.text.color.argb);
    // Not the video's own style.
    try testing.expectEqual(white, page.video.text.color.argb);
    // Inside the video, an element of its own: its cues not the video's.
    const inner = css.Element{ .name = "track" };
    _ = (try page.cascade.enter(&inner)).?;
    try testing.expectEqual(white, (try page.cascade.stylePseudo(.cue)).?.text.color.argb);
    page.cascade.leave();
    // The video's again once it is left.
    const root = try page.root();
    try testing.expectEqual(green, root.text.color.argb);
    try testing.expectEqual(blue, (try page.node(.b, root)).text.color.argb);
}

test "a track's sheets attached until their element is left or others are attached; none with none" {
    var page = try Page.init("::cue(b) { color: rgb(255,0,0) }");
    defer page.deinit();
    var one = try Track.init(&.{"::cue { color: rgb(0,128,0) } ::cue(b) { color: rgb(0,128,0) }"});
    defer one.deinit();
    var two = try Track.init(&.{"::cue { color: rgb(0,0,255) } ::cue(b) { color: rgb(0,0,255) }"});
    defer two.deinit();
    // The same rules' places in another track: a style of one is not the
    // other's.
    try testing.expect(try page.cascade.attachCueSheets(one.list()));
    var root = try page.root();
    try testing.expectEqual(green, root.text.color.argb);
    try testing.expectEqual(green, (try page.node(.b, root)).text.color.argb);
    try testing.expect(try page.cascade.attachCueSheets(two.list()));
    root = try page.root();
    try testing.expectEqual(blue, root.text.color.argb);
    try testing.expectEqual(blue, (try page.node(.b, root)).text.color.argb);
    try testing.expect(try page.cascade.attachCueSheets(&.{}));
    root = try page.root();
    try testing.expectEqual(white, root.text.color.argb);
    try testing.expectEqual(red, (try page.node(.b, root)).text.color.argb);
    try testing.expect(try page.cascade.attachCueSheets(one.list()));
    root = try page.root();
    try testing.expectEqual(green, root.text.color.argb);
    // The video left: they go with it.
    page.cascade.leave();
    const classes = [_][*:0]const u8{"film"};
    const video = css.Element{ .name = "video", .id = "v", .classes = &classes, .class_count = 1, .index = 2, .count = 2 };
    page.video = (try page.cascade.enter(&video)).?;
    root = try page.root();
    try testing.expectEqual(white, root.text.color.argb);
    try testing.expectEqual(red, (try page.node(.b, root)).text.color.argb);
}

test "a track's sheets not attached with no element entered, nor in a walk that looks ahead" {
    const cascade = try Cascade.init(test_memory, .{});
    defer cascade.deinit();
    var track = try Track.init(&.{"::cue { color: green }"});
    defer track.deinit();
    try testing.expect(!try cascade.attachCueSheets(track.list()));
    try testing.expect(cascade.mark(&css.Element{ .name = "video", .flags = .{ .root = true } }));
    try testing.expect(!try cascade.attachCueSheets(track.list()));
    cascade.leave();
    cascade.restart();
}

test "a cue's root styled ahead answered over the element's own style; with a track's sheets attached, styled with them" {
    var threads = threads_module.Threads{ .memory = test_memory, .cores = 2, .keep = false };
    defer threads.deinit();
    const c = try Cascade.initWith(test_memory, test_memory, .{ .workers = 2 });
    defer c.deinit();
    c.helpers = threads.helpers();
    const sheet = try sheet_module.parse(test_memory, "video::cue { color: rgb(255,0,0) }", .{});
    defer sheet_module.dispose(sheet);
    try c.addSheet(sheet);
    var track = try Track.init(&.{"::cue { color: rgb(0,128,0) }"});
    defer track.deinit();
    const body = css.Element{ .name = "body", .order = 0, .flags = .{ .root = true, .ordered = true } };
    const video = css.Element{ .name = "video", .order = 1, .flags = .{ .ordered = true } };
    try testing.expect(c.gather(&body));
    try testing.expect(c.gather(&video));
    c.leave();
    c.leave();
    try testing.expectEqual(@as(u32, 2), c.styleAhead(@as(u32, 1) << css.CSSPE_CUE, 2));
    _ = (try c.enter(&body)).?;
    const video_style = (try c.enter(&video)).?;
    // Answered as it was styled ahead: a style, not none.
    try testing.expectEqual(red, (try c.styleOver(.cue, 0, video_style)).?.text.color.argb);
    try testing.expectEqual(red, (try c.stylePseudo(.cue)).?.text.color.argb);
    try testing.expect(try c.attachCueSheets(track.list()));
    try testing.expectEqual(green, (try c.styleOver(.cue, 0, video_style)).?.text.color.argb);
    try testing.expectEqual(green, (try c.stylePseudo(.cue)).?.text.color.argb);
    c.leave();
    c.leave();
    c.restart();
}
