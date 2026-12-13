// SPDX-License-Identifier: MIT
//! A video's text track shown over its picture (row 21, since 1.58): the
//! cues of its `<track>` of captions or subtitles that are active at its
//! time, laid out and drawn as Chrome 158 shows them.
//!
//! **The track.** A `<track>` of kind `subtitles` (the default) or
//! `captions` is read from its `src` through the page's fetch hook as a
//! WebVTT file (`webvtt.zig`), once, the first time it is shown. Which
//! one shows is the player's (`media.Player.captions`): the controls'
//! menu chooses it; the first time a video is drawn, its first such
//! track marked `default` shows, where none was chosen. A program may
//! show more beside it (`show`). An `<audio>` shows none.
//!
//! **The boxes.** A cue active at the video's time - its start at or
//! before it, its end after it - is a box of its own over the video's
//! content box, which cuts them off: the cue's display box, a block of
//! lines, `size`% of the content box wide; in it the cue's root, an
//! inline box; in that a box for each of the cue's `<c>`, `<i>`, `<b>`,
//! `<u>`, `<v>`, `<lang>`, `<ruby>` and `<rt>`, and its text. Those are
//! styled as Chrome's text track container and display box are, and by
//! the page's `::cue` and `::cue()` rules (css.library 1.31's
//! `StyleCue`):
//!
//! - **the container**: the video's content box, its text white,
//!   `sans-serif`, 5% of the smaller of its width and height, centred,
//!   `word-break: break-word`, its spacing, transform and indent none -
//!   the rest inherited from the video;
//! - **a display box**: `white-space: pre-wrap` (`pre` on one line for
//!   a cue not snapped to lines), `line-height: 0`, `unicode-bidi:
//!   plaintext`, the cue's alignment, cut off at its edges, its
//!   direction that of the cue's first strong character (as Blink's
//!   `DetermineTextDirection` finds it, the text of `<rt>` passed over);
//! - **the root**: `::cue` over the display box - the page's sheet
//!   gives it its background, `rgba(0,0,0,0.8)`, and its line height,
//!   `normal` -, the nodes `::cue()` over the box they are in, each its
//!   tag's name in no namespace, the cue's identifier as its `id`, its
//!   classes, a voice's name as its `voice` attribute and a language as
//!   its `lang`, and `:past` or `:future` as the last timestamp before
//!   it is at or before the video's time or after it. The page's sheet
//!   greys the future (`::cue(:future)`).
//!
//! The rules of the file's `STYLE` blocks are its track's own: matched
//! in a cascade of the track's alone (`Loaded.cascade`), against an
//! element of no name for the root's `::cue` - outside the tree, not the
//! root, as Chrome 158 matches what is before `::cue` there (since
//! 1.61) -, over the style the page's
//! rules give each box - what they set wins over the page's whatever its
//! specificity, as Chrome has a `style` attribute's win, and the rest is
//! the page's: one box, one opacity and one background (since 1.61; a
//! box of their own inside the page's before). What they set of the
//! properties not inherited is told by a sheet under them that sets each
//! to a value none writes (`unset_sheet`, `overTrack`). **Not done**:
//! Chrome has the page's `!important` win over what the track sets
//! without it - the track's wins here, which of the page's are important
//! not being told.
//!
//! The page's cascade styles a cue where the video is: its walk begun
//! again (`RestartCascade`), the elements down to the video entered as
//! the page's last walk entered them - with the siblings before each -,
//! the cues' styles asked, then all left.
//!
//! **Where they go** (Blink's `VTTCue::CalculateDisplayParameters` and
//! `VttCueLayoutAlgorithm`, with layout by position alignment): along
//! the lines at `position`% - by default 0 for a cue aligned to its
//! start or the left, 100 for its end or the right, 50 centred -, as
//! wide as `size`% allows on the side its position alignment gives.
//! Across them, a cue snapped to lines goes to its `line` - by default
//! the last, counted from the bottom - in steps of its first line's
//! height, lifted above the controls where they are shown, and moved a
//! step at a time, the other way once, while it is outside the content
//! box or over a cue placed before it or the controls; a cue not
//! snapped goes to `line`% (100 by default) by its line alignment, and
//! where it does not fit to the nearest place that does. Cues are
//! placed track by track, in the order of the video's tracks, and in a
//! track by start, the longest first, then as written; a snapped cue
//! with no line of its own starts a line higher for each track shown
//! before its own.
//!
//! A vertical cue (`vertical:rl`, `vertical:lr`) is laid out in its
//! writing mode as a page's vertical box is (`frame.zig`), `size`% of
//! the content box high, as wide as its lines, its lines snapped across
//! the box from the right (`lr`) or the left (`rl`); the controls do not
//! lift it. A `<ruby>` is a ruby, its `<rt>`s its annotations.
//!
//! **Not shown**: regions. Chrome 158 shows none either - its
//! `VTTRegion` is behind its experimental web platform features: a
//! `REGION` block is passed over, a cue's `region` is null and it is
//! shown as one in none (measured 2026-12-11 on webvtt/rendering's
//! region tests, none of which Chrome passes) -, and so is a cue here,
//! though `webvtt.zig` reads the regions.
//!
//! **Memory.** What a layout of a video's cues makes - boxes, their
//! lines, styles of their own - is in one of two pools, used in turn:
//! the display list painted before still names the boxes of the other.
//! The styles given to the cascade as parents - the container's and
//! its display boxes' - are kept till the cascade is reset, as the
//! cascade keeps what it made of them by their addresses
//! (`Overlays.restyled`).

const std = @import("std");
const mem = std.mem;
const css = @import("sdk").css;
const sdk_html = @import("sdk").html;
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const Pool = memory_mod.Pool;
const tree = @import("../tree.zig");
const walk = @import("../walk.zig");
const flat = @import("../flat.zig");
const states = @import("../states.zig");
const webvtt = @import("../webvtt.zig");
const box_mod = @import("box.zig");
const build_mod = @import("build.zig");
const flow = @import("flow.zig");
const frame_mod = @import("frame.zig");
const ruby_mod = @import("ruby.zig");
const float_mod = @import("float.zig");
const media_mod = @import("media.zig");
const controls = @import("controls.zig");
const restyle = @import("restyle.zig");
const seam = @import("seam.zig");
const page_mod = @import("page.zig");

const Box = box_mod.Box;
const Node = tree.Node;
const Page = page_mod.Page;
const Error = memory_mod.PageError;
const unit = seam.unit;

/// A cue laid out: its display box, and where its border box is from
/// the top left of the video's content box, in 64ths.
pub const Shown = struct {
    box: *Box,
    x: i32,
    y: i32,
};

/// The page's videos' cues (`Page.cues`), one overlay for each video
/// drawn with a track shown.
pub const Overlays = struct {
    list: List(*Overlay) = .{},

    fn pageOf(o: *Overlays) *Page {
        return @alignCast(@fieldParentPtr("cues", o));
    }

    /// The overlay of a video; null for none made.
    pub fn of(o: *const Overlays, video: *const Node) ?*Overlay {
        for (o.list.items()) |ov| {
            if (ov.node == video) return ov;
        }
        return null;
    }

    /// The cues of `video` laid out last; none where none were.
    pub fn shownOf(o: *const Overlays, video: *const Node) []const Shown {
        const ov = o.of(video) orelse return &.{};
        if (!ov.laid) return &.{};
        return ov.gens[ov.current].shown.items();
    }

    /// Everything given back: the tracks read, their cascades and
    /// sheets, what was laid out. As the page is destroyed.
    pub fn deinit(o: *Overlays) void {
        const page = o.pageOf();
        for (o.list.items()) |ov| ov.destroy(page);
        o.list.deinit(page.memory);
    }

    /// The page about to be styled again (`Page.style`): what each
    /// overlay laid out given back - its boxes are in the old styles,
    /// their lines in the old fonts' faces -; and where the cascade is
    /// reset, not begun again with its styles kept (`kept`), the styles
    /// made for it and the tracks' own cascades too, as their addresses
    /// may be another style's from now on.
    pub fn restyled(o: *Overlays, kept: bool) void {
        const page = o.pageOf();
        for (o.list.items()) |ov| {
            ov.dropLaid(page.memory);
            if (!kept) {
                ov.dropMade(page);
                for (ov.tracks.items()) |*t| t.dropCascade(page);
            }
        }
    }

    /// The cues of `video` shown at `player`'s time over its content
    /// box, `w` by `h` (in 64ths), laid out: as they were, where
    /// nothing they depend on changed since. `video_style` the video's
    /// box's. The player's next cue change is set (`Player.cue_due`).
    /// None where its track is not had, or nothing styles a cue.
    pub fn laidOut(o: *Overlays, video: *const Node, player: *media_mod.Player, video_style: *const css.Style, w: i32, h: i32) memory_mod.Error![]const Shown {
        player.cue_due = std.math.inf(f64);
        if (player.audio or w <= 0 or h <= 0) return &.{};
        const page = o.pageOf();
        const m = page.memory;
        var shown: List(Showing) = .{};
        defer shown.deinit(m);
        const ov = try o.shownTracks(page, player, &shown);
        if (shown.len == 0) return ov.none();
        // None before it is first played or moved (its poster flag set):
        // Chrome's text tracks find their active cues only as its time
        // marches on, which a film loaded and standing at its start has
        // not (measured: no cue at 0 shown, whatever shows the track,
        // till `play()` or a seek, even to 0, or `#t=`).
        if (player.poster) return ov.none();
        const time = player.time;
        var due = std.math.inf(f64);
        for (shown.items()) |t| due = @min(due, try nextChange(m, t.loaded, time));
        player.cue_due = due;
        // The cues active now, in the order they are placed in.
        var active: List(Active) = .{};
        defer active.deinit(m);
        for (shown.items(), 0..) |t, k| {
            for (t.loaded.track.?.cues, 0..) |c, i| {
                if (c.start <= time and c.end > time) try active.append(m, .{ .track = @intCast(k), .cue = @intCast(i) });
            }
        }
        std.sort.insertion(Active, active.items(), @as([]const Showing, shown.items()), Active.before);
        // What the layout depends on: as it was, the cues laid out last.
        const lifted = media_mod.hasControls(video) and player.controlsShown();
        const head = [_]u64{ @intFromPtr(video_style), @as(u32, @bitCast(w)), @as(u32, @bitCast(h)), @intFromBool(lifted) };
        var hash = std.hash.Wyhash.init(0);
        hash.update(mem.sliceAsBytes(&head));
        for (shown.items()) |t| {
            const which = [_]u64{ @intFromPtr(t.loaded), t.rank };
            hash.update(mem.sliceAsBytes(&which));
        }
        for (active.items()) |a| {
            hash.update(mem.asBytes(&a));
            const loaded = shown.items()[a.track].loaded;
            const text = try loaded.textOf(m, a.cue);
            var marks = PastMarks{ .start = loaded.track.?.cues[a.cue].start, .time = time };
            for (text.nodes) |n| {
                const past = marks.next(n);
                hash.update(mem.asBytes(&past));
            }
        }
        const key = hash.final();
        if (ov.laid and ov.key == key) return ov.gens[ov.current].shown.items();
        if (active.len == 0) {
            ov.key = key;
            ov.laid = true;
            ov.current ^= 1;
            ov.gens[ov.current].clear(m);
            return &.{};
        }
        build(ov, page, shown.items(), active.items(), video_style, w, h, lifted, time) catch |e| switch (e) {
            error.OutOfMemory => return error.OutOfMemory,
            // The page's layouts asked to stop: none shown this time.
            error.Aborted => return ov.none(),
        };
        ov.key = key;
        ov.laid = true;
        return ov.gens[ov.current].shown.items();
    }

    /// The tracks a player shows, read, in the order of its tracks: the
    /// one it chose (`Player.captions`), and those a program showed
    /// beside it (`show`); into `into`, those had. Its overlay, made
    /// where it is new. `<track default>`: the first such of its
    /// captions and subtitles shows where none was chosen before it was
    /// first drawn.
    fn shownTracks(o: *Overlays, page: *Page, player: *media_mod.Player, into: *List(Showing)) memory_mod.Error!*Overlay {
        const ov = try o.overlayOf(page, player.node);
        if (!ov.defaulted) {
            ov.defaulted = true;
            if (player.captions == null) player.captions = defaultTrack(player);
        }
        const chosen = player.captions orelse return ov;
        // The menu chose another since a program showed more: those
        // are shown no longer.
        if (ov.also_with != chosen) ov.also.clear();
        var rank: u32 = 0;
        var n: u32 = 0;
        while (media_mod.captionTrack(player, n)) |node| : (n += 1) {
            const on = n == chosen or for (ov.also.items()) |k| {
                if (k == n) break true;
            } else false;
            if (!on) continue;
            const loaded = try ov.load(page, node);
            if (loaded.track != null) try into.append(page.memory, .{ .loaded = loaded, .rank = rank });
            rank += 1;
        }
        return ov;
    }

    fn overlayOf(o: *Overlays, page: *Page, video: *const Node) memory_mod.Error!*Overlay {
        if (o.of(video)) |ov| return ov;
        const ov = page.memory.create(Overlay) orelse return error.OutOfMemory;
        ov.* = .{ .node = video, .gens = .{ .{ .pool = Pool.init(page.memory) }, .{ .pool = Pool.init(page.memory) } } };
        o.list.append(page.memory, ov) catch |e| {
            page.memory.destroy(Overlay, ov);
            return e;
        };
        return ov;
    }
};

/// `track` - a `<track>` of captions or subtitles - shown by the media
/// element it is in, as a program shows it (its `mode` set to
/// `showing`): the player's choice where it had none
/// (`Player.captions`), else beside it, till another is chosen. False
/// where it is no such track. Its cues are laid out as the video is
/// painted next.
pub fn show(page: *Page, track: *const Node) memory_mod.Error!bool {
    const media = track.parent orelse return false;
    const p = page.media.of(media) orelse return false;
    var n: u32 = 0;
    while (media_mod.captionTrack(p, n)) |t| : (n += 1) {
        if (t != track) continue;
        const chosen = p.captions orelse {
            p.captions = n;
            return true;
        };
        if (chosen == n) return true;
        const ov = try page.cues.overlayOf(page, media);
        if (ov.also_with != chosen) {
            ov.also.clear();
            ov.also_with = chosen;
        }
        for (ov.also.items()) |k| {
            if (k == n) return true;
        }
        try ov.also.append(page.memory, n);
        ov.laid = false;
        return true;
    }
    return false;
}

/// When the tracks `media` shows have a cue active first as it plays
/// from its start: the earliest start of a cue that ends after it, in
/// seconds; null for none, or no track shown or had.
pub fn firstActive(page: *Page, media: *const Node) memory_mod.Error!?f64 {
    const p = page.media.of(media) orelse return null;
    var shown: List(Showing) = .{};
    defer shown.deinit(page.memory);
    _ = try page.cues.shownTracks(page, p, &shown);
    var first: ?f64 = null;
    for (shown.items()) |t| {
        for (t.loaded.track.?.cues) |c| {
            if (c.end > c.start) first = if (first) |f| @min(f, c.start) else c.start;
        }
    }
    return first;
}

/// A track shown, and how many shown are before it among the player's.
const Showing = struct { loaded: *Loaded, rank: u32 };

/// An active cue: its track's place among those shown, its own in it.
const Active = struct {
    track: u32,
    cue: u32,

    /// Cue `a` placed before cue `b`: the track shown first, then as
    /// `cueBefore` orders a track's.
    fn before(shown: []const Showing, a: Active, b: Active) bool {
        if (a.track != b.track) return a.track < b.track;
        return cueBefore(&shown[a.track].loaded.track.?, a.cue, b.cue);
    }
};

/// The track of captions or subtitles marked `default` that a video
/// shows first: the first, by its place among them.
fn defaultTrack(player: *const media_mod.Player) ?u32 {
    var n: u32 = 0;
    while (media_mod.captionTrack(player, n)) |t| : (n += 1) {
        if (tree.attribute(t, "default") != null) return n;
    }
    return null;
}

/// Cue `a` placed before cue `b` (HTML's text track cue order): the
/// earlier start, then the later end, then the order of the file.
fn cueBefore(track: *const webvtt.Track, a: u32, b: u32) bool {
    const ca = &track.cues[a];
    const cb = &track.cues[b];
    if (ca.start != cb.start) return ca.start < cb.start;
    if (ca.end != cb.end) return ca.end > cb.end;
    return a < b;
}

/// When what a track shows next changes after `time`: a cue's start or
/// end, a timestamp in an active cue; infinity for never.
fn nextChange(m: Memory, loaded: *Loaded, time: f64) memory_mod.Error!f64 {
    const track = &loaded.track.?;
    var next = std.math.inf(f64);
    for (track.cues, 0..) |c, i| {
        if (c.start > time) {
            next = @min(next, c.start);
        } else if (c.end > time) {
            next = @min(next, c.end);
            const text = try loaded.textOf(m, @intCast(i));
            for (text.nodes) |n| {
                if (n.kind == .timestamp and n.time > time) next = @min(next, n.time);
            }
        }
    }
    return next;
}

/// Whether each node of a cue's tree, in order, is in the past: the
/// cue's start, and every timestamp before the node, at or before the
/// video's time (Blink's `VTTCue::UpdatePastAndFutureNodes`).
const PastMarks = struct {
    start: f64,
    time: f64,
    past: ?bool = null,

    fn next(pm: *PastMarks, n: webvtt.Node) bool {
        if (pm.past == null) pm.past = pm.start <= pm.time;
        if (n.kind == .timestamp and n.time > pm.time) pm.past = false;
        return pm.past.?;
    }
};

/// A `<track>`'s file, read once: its cues and their trees, its
/// `STYLE` blocks' sheets, and the cascade of those.
const Loaded = struct {
    node: *const Node,
    /// The `src` it was read from: read again where it changes.
    src: []u8 = &.{},
    /// Null where it was not had, or is not a WebVTT file.
    track: ?webvtt.Track = null,
    /// Each cue's text made a tree, the first time it is shown.
    texts: []?webvtt.CueText = &.{},
    sheets: List(*css.Sheet) = .{},
    cascade: ?*css.Cascade = null,

    fn deinit(l: *Loaded, page: *Page) void {
        const m = page.memory;
        const s = page.options.styler;
        l.dropCascade(page);
        for (l.sheets.items()) |sheet| s.vtable.disposeSheet(s.context, sheet);
        l.sheets.deinit(m);
        for (l.texts) |*t| if (t.*) |*text| text.deinit(m);
        m.free(?webvtt.CueText, l.texts);
        if (l.track) |*t| t.deinit(m);
        m.free(u8, l.src);
        l.* = .{ .node = l.node };
    }

    fn dropCascade(l: *Loaded, page: *Page) void {
        const s = page.options.styler;
        if (l.cascade) |c| s.vtable.disposeCascade(s.context, c);
        l.cascade = null;
    }

    /// Cue `i`'s tree, made the first time.
    fn textOf(l: *Loaded, m: Memory, i: u32) memory_mod.Error!*const webvtt.CueText {
        if (l.texts[i] == null) l.texts[i] = try webvtt.parseCueText(m, l.track.?.cues[i].text);
        return &l.texts[i].?;
    }

    /// Its file fetched and read; none had where it cannot be.
    fn read(l: *Loaded, page: *Page, src: []const u8) memory_mod.Error!void {
        const m = page.memory;
        l.src = m.alloc(u8, src.len) orelse return error.OutOfMemory;
        @memcpy(l.src, src);
        if (src.len == 0) return;
        const f = page.options.fetch orelse return;
        const bytes = f.fetch(f.context, src, page.base) orelse return;
        defer f.release(f.context, bytes);
        var track = (try webvtt.parseFile(m, bytes)) orelse return;
        const texts = m.alloc(?webvtt.CueText, track.cues.len) orelse {
            track.deinit(m);
            return error.OutOfMemory;
        };
        @memset(texts, null);
        l.texts = texts;
        l.track = track;
        // The file's `STYLE` blocks, each a sheet of its own.
        const s = page.options.styler;
        for (track.styles) |text| {
            const sheet = s.vtable.parseSheet(s.context, text, .author, null, null, 0) orelse continue;
            l.sheets.append(m, sheet) catch |e| {
                s.vtable.disposeSheet(s.context, sheet);
                return e;
            };
        }
        // Under them, the values that tell what they set.
        if (l.sheets.len == 0) return;
        const unset = s.vtable.parseSheet(s.context, unset_sheet, .user_agent, null, null, 0) orelse {
            for (l.sheets.items()) |sheet| s.vtable.disposeSheet(s.context, sheet);
            l.sheets.clear();
            return;
        };
        l.sheets.append(m, unset) catch |e| {
            s.vtable.disposeSheet(s.context, unset);
            return e;
        };
    }

    /// The cascade of the file's own sheets, made where it has any.
    fn cascadeOf(l: *Loaded, page: *Page) ?*css.Cascade {
        if (l.sheets.len == 0) return null;
        if (l.cascade) |c| return c;
        const s = page.options.styler;
        var settings = page.options.settings;
        if (page.viewport) |v| {
            settings.width = @floatFromInt(v[0]);
            settings.height = @floatFromInt(v[1]);
        }
        settings.quirks = page.document.quirks == sdk_html.HTMLQ_QUIRKS;
        settings.workers = 1;
        const c = s.vtable.createCascade(s.context, &settings) orelse return null;
        for (l.sheets.items()) |sheet| {
            if (!s.vtable.addSheet(s.context, c, sheet)) {
                s.vtable.disposeCascade(s.context, c);
                return null;
            }
        }
        l.cascade = c;
        return c;
    }
};

/// The styles made for the cascade to style a video's cues over: its
/// text track container's, and for each writing direction of a cue
/// (`webvtt.Vertical`) its display boxes' as the cascade sees them, for
/// the video's style and a size of the text.
const Made = struct {
    video_style: *const css.Style,
    size: f32,
    container: *css.Style,
    modes: [3]Mode,

    /// A display box's text - its writing mode -, its style as the
    /// cascade sees it (`base`), and the root's where the cascade styles
    /// no `::cue`.
    const Mode = struct { text: *css.Text, base: *css.Style, root: *css.Style };

    fn deinit(md: *const Made, m: Memory) void {
        const font = md.container.font;
        m.free(css.Family, @constCast(font.families[0..font.family_count]));
        m.destroy(css.Font, @constCast(font));
        m.destroy(css.Text, @constCast(md.container.text));
        m.destroy(css.Style, md.container);
        const first = md.modes[0];
        m.destroy(css.Font, @constCast(first.base.font));
        m.destroy(css.Box, @constCast(first.base.box));
        m.destroy(css.Font, @constCast(first.root.font));
        m.destroy(css.Background, @constCast(first.root.background));
        for (md.modes) |mode| {
            m.destroy(css.Text, mode.text);
            m.destroy(css.Style, mode.base);
            m.destroy(css.Style, mode.root);
        }
    }
};

/// What one of the two pools of an overlay holds: a layout of its cues.
const Generation = struct {
    pool: Pool,
    shown: List(Shown) = .{},
    /// The styles of its vertical cues seen in their frames
    /// (`frame.zig`): its own, as those styles are its pool's.
    frames: frame_mod.Styles = .{},

    fn clear(g: *Generation, m: Memory) void {
        g.frames.deinit(m);
        g.pool.deinit();
        g.shown.clear();
    }
};

/// A video's cues: its tracks read, and its cues laid out last.
pub const Overlay = struct {
    node: *const Node,
    tracks: List(Loaded) = .{},
    /// Its `<track default>` was looked for.
    defaulted: bool = false,
    /// The layouts, `gens[current]` the last; what it depended on
    /// (`laidOut`), where `laid`.
    gens: [2]Generation,
    current: u1 = 0,
    laid: bool = false,
    key: u64 = 0,
    made: List(Made) = .{},
    /// The tracks a program showed beside the player's choice (`show`),
    /// by their places among its captions and subtitles, while it is
    /// the one it was then (`also_with`).
    also: List(u32) = .{},
    also_with: u32 = 0,

    fn destroy(ov: *Overlay, page: *Page) void {
        const m = page.memory;
        for (ov.tracks.items()) |*t| t.deinit(page);
        ov.tracks.deinit(m);
        ov.also.deinit(m);
        for (&ov.gens) |*g| {
            g.frames.deinit(m);
            g.pool.deinit();
            g.shown.deinit(m);
        }
        ov.dropMade(page);
        ov.made.deinit(m);
        m.destroy(Overlay, ov);
    }

    fn dropLaid(ov: *Overlay, m: Memory) void {
        for (&ov.gens) |*g| g.clear(m);
        ov.laid = false;
    }

    fn dropMade(ov: *Overlay, page: *Page) void {
        for (ov.made.items()) |*md| md.deinit(page.memory);
        ov.made.clear();
    }

    /// Nothing shown: the layout of none.
    fn none(ov: *Overlay) []const Shown {
        ov.laid = false;
        return &.{};
    }

    /// The `<track>`'s file, read the first time it is shown and again
    /// where its `src` changed.
    fn load(ov: *Overlay, page: *Page, node: *const Node) memory_mod.Error!*Loaded {
        const m = page.memory;
        const src = tree.attributeValue(node, "src") orelse "";
        for (ov.tracks.items()) |*t| {
            if (t.node != node) continue;
            if (mem.eql(u8, t.src, src)) return t;
            // Read again: what was laid out of the old one given back.
            ov.dropLaid(page.memory);
            t.deinit(page);
            try t.read(page, src);
            return t;
        }
        try ov.tracks.append(m, .{ .node = node });
        const t = &ov.tracks.items()[ov.tracks.len - 1];
        try t.read(page, src);
        return t;
    }
};


/// What a cue is laid out from, as Blink's `VTTCue` works it out.
const Params = struct {
    /// Left or right of the box, in percent of the content box's width.
    x: f64,
    /// Its width, in percent.
    size: f64,
    align_text: css.TextAlign,
    rtl: bool,
    /// The line it snaps to, or NaN where it does not snap.
    snap_line: f64,
    /// Where it goes across the lines where it does not snap, in percent.
    line: f64,
    line_align: webvtt.LineAlign,
};

fn paramsOf(cue: *const webvtt.Cue, text: *const webvtt.CueText, rank: u32) Params {
    const rtl = directionOf(text) == .rtl;
    const pos: f64 = cue.position orelse switch (cue.text_align) {
        .start, .left => 0,
        .end, .right => 100,
        .center => 50,
    };
    const PA = enum { line_left, center, line_right };
    const pa: PA = switch (cue.position_align) {
        .line_left => .line_left,
        .line_right => .line_right,
        .center => .center,
        .auto => switch (cue.text_align) {
            .left => .line_left,
            .right => .line_right,
            .start => if (rtl) .line_right else .line_left,
            .end => if (rtl) .line_left else .line_right,
            .center => .center,
        },
    };
    const most: f64 = switch (pa) {
        .line_left => 100 - pos,
        .line_right => pos,
        .center => 2 * @min(pos, 100 - pos),
    };
    const size = @min(cue.size, most);
    const offset: f64 = switch (pa) {
        .line_left => 0,
        .line_right => size,
        .center => size / 2,
    };
    // The computed line: a number as written; without snapping, 100
    // for none and for one out of 0 to 100; snapped, for none a line
    // from the bottom for each track shown before its own, and one.
    var snap = std.math.nan(f64);
    var line: f64 = 100;
    if (cue.snap_to_lines) {
        snap = cue.line orelse -@as(f64, @floatFromInt(rank + 1));
    } else if (cue.line) |l| {
        line = if (l < 0 or l > 100) 100 else l;
    }
    return .{
        .x = pos - offset,
        .size = size,
        .align_text = switch (cue.text_align) {
            .start => .start,
            .center => .center,
            .end => .end,
            .left => .left,
            .right => .right,
        },
        .rtl = rtl,
        .snap_line = snap,
        .line = line,
        .line_align = cue.line_align,
    };
}

/// The direction of a cue's text: that of its first strong character,
/// what is in `<rt>`s passed over; left to right for none.
fn directionOf(text: *const webvtt.CueText) states.Direction {
    for (text.nodes, 0..) |n, i| {
        if (n.kind != .text) continue;
        if (inRubyText(text, @intCast(i))) continue;
        const d = states.firstStrong(n.text);
        if (d != .none) return d;
    }
    return .ltr;
}

fn inRubyText(text: *const webvtt.CueText, i: u32) bool {
    var at = text.nodes[i].parent;
    while (at != webvtt.none) : (at = text.nodes[at].parent) {
        if (text.nodes[at].kind == .ruby_text) return true;
    }
    return false;
}

/// A cue made ready to be laid out: its tree and the style of each node
/// - the page's rules' and its track's own as one (`overTrack`) -, null
/// for none.
const Prepared = struct {
    loaded: *Loaded,
    cue: *const webvtt.Cue,
    text: *const webvtt.CueText,
    params: Params,
    styles: []?*const css.Style,
};

/// What the walk to a video entered, the last innermost.
const Entered = enum(u8) { element, shadow };

const name_of = std.enums.EnumArray(webvtt.NodeKind, [:0]const u8).init(.{
    .root = "",
    .class = "c",
    .italic = "i",
    .bold = "b",
    .underline = "u",
    .ruby = "ruby",
    .ruby_text = "rt",
    .voice = "v",
    .language = "lang",
    .timestamp = "",
    .text = "",
});

fn isElement(kind: webvtt.NodeKind) bool {
    return switch (kind) {
        .root, .timestamp, .text => false,
        else => true,
    };
}


/// The style of node `i` of a prepared cue, or - a node not styled -
/// that of the node it is in.
fn styleOfNode(p: *const Prepared, i: u32) *const css.Style {
    var at = i;
    while (true) {
        if (p.styles[at]) |st| return st;
        at = p.text.nodes[at].parent;
    }
}

/// The cues `active` of the tracks `shown` (in the order they are
/// placed) styled, laid out and placed in the overlay's other pool,
/// which becomes its last layout.
fn build(ov: *Overlay, page: *Page, shown: []const Showing, active: []const Active, video_style: *const css.Style, w: i32, h: i32, lifted: bool, time: f64) Error!void {
    const m = page.memory;
    ov.current ^= 1;
    ov.laid = false;
    const g = &ov.gens[ov.current];
    g.clear(m);
    errdefer g.clear(m);
    // The text 5% of the smaller of the content box's sides.
    const size = @as(f32, @floatFromInt(@min(w, h))) / @as(f32, @floatFromInt(unit)) * 0.05;
    const made = try madeFor(ov, page, video_style, size);
    const prepared = g.pool.alloc(Prepared, active.len) orelse return error.OutOfMemory;
    var count: usize = 0;
    for (active) |a| {
        const t = shown[a.track];
        const cue = &t.loaded.track.?.cues[a.cue];
        const text = try t.loaded.textOf(m, a.cue);
        const styles = g.pool.alloc(?*const css.Style, text.nodes.len) orelse return error.OutOfMemory;
        @memset(styles, null);
        prepared[count] = .{ .loaded = t.loaded, .cue = cue, .text = text, .params = paramsOf(cue, text, t.rank), .styles = styles };
        count += 1;
    }
    const cues = prepared[0..count];
    try styleCues(page, ov.node, g, made, cues, time);
    // Laid out and placed in turn, each kept from those before it.
    const ctl_h: i32 = if (lifted) controlsHeight(h) else 0;
    for (cues) |*p| {
        const vertical = p.cue.vertical;
        if (p.styles[0] == null) p.styles[0] = made.modes[@intFromEnum(vertical)].root;
        const display = try boxesOf(m, g, made, p);
        var at: [2]i32 = undefined;
        const free = std.math.isNan(p.params.snap_line);
        if (vertical == .horizontal) {
            try layOutCue(page, g, display, percentOf(w, p.params.size));
            at = .{ percentOf(w, p.params.x), 0 };
            if (free) at[1] = percentOf(h, p.params.line) - aligned(display.height, p.params.line_align);
        } else {
            // Down the lines from `position`%, `size`% of the height
            // high; across them at `line`% where it is not snapped.
            try layOutVertical(page, g, display, w, h, percentOf(h, p.params.size));
            at = .{ 0, percentOf(h, p.params.x) };
            if (free) at[0] = percentOf(w, p.params.line) - aligned(display.width, p.params.line_align);
        }
        if (free) {
            at = placeFree(g.shown.items(), display, at, w, h, ctl_h);
        } else {
            const axis: u1 = if (vertical == .horizontal) 1 else 0;
            at[axis] = placeSnapped(g.shown.items(), display, at, w, h, ctl_h, p.params.snap_line, vertical);
        }
        display.x = at[0];
        display.y = at[1];
        try g.shown.append(m, .{ .box = display, .x = at[0], .y = at[1] });
    }
    ov.laid = true;
}

/// A percentage of a length in 64ths, as Blink's `LayoutUnit` takes it:
/// cut down to a 64th.
fn percentOf(length: i32, percent: f64) i32 {
    const v = @as(f64, @floatFromInt(length)) * percent / 100;
    return @intFromFloat(std.math.clamp(@trunc(v), -1e9, 1e9));
}

/// How high a video's controls are over its cues where they are shown:
/// its button panel and its timeline, where each fits (`controls.zig`),
/// in 64ths; Blink lifts cues by them (`ComputeControlsRect`).
fn controlsHeight(h: i32) i32 {
    const hp = @as(f32, @floatFromInt(h)) / @as(f32, @floatFromInt(unit));
    const panel = hp >= controls.panel_height;
    const rest = hp - (if (panel) controls.panel_height else 0);
    var px: f32 = 0;
    if (panel) px += controls.panel_height;
    if (rest >= controls.timeline_height) px += controls.timeline_height;
    return @intFromFloat(px * @as(f32, @floatFromInt(unit)));
}

/// A rectangle in 64ths, from the top left of the content box.
const Rect = struct {
    x: i64,
    y: i64,
    w: i64,
    h: i64,

    fn intersects(a: Rect, b: Rect) bool {
        if (a.w <= 0 or a.h <= 0 or b.w <= 0 or b.h <= 0) return false;
        return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h;
    }

    fn within(a: Rect, w: i64, h: i64) bool {
        return a.x >= 0 and a.y >= 0 and a.x + a.w <= w and a.y + a.h <= h;
    }
};

fn rectOf(s: Shown) Rect {
    return .{ .x = s.x, .y = s.y, .w = s.box.width, .h = s.box.height };
}

/// Whether `r` is over a cue placed before or the controls.
fn overlaps(r: Rect, placed: []const Shown, ctl: ?Rect) bool {
    for (placed) |s| {
        if (r.intersects(rectOf(s))) return true;
    }
    if (ctl) |c| return r.intersects(c);
    return false;
}

/// How far a box `extent` long is moved back for a line alignment.
fn aligned(extent: i32, a: webvtt.LineAlign) i32 {
    return switch (a) {
        .start => 0,
        .center => @divTrunc(extent, 2),
        .end => extent,
    };
}

/// Where a cue snapped to lines goes across its lines, from the top -
/// for a vertical cue the left - of the content box, `w` by `h`, in
/// 64ths (Blink's `AdjustPositionWithSnapToLines`), `at` where it is
/// along them: line `line` - counted from the bottom, or the right,
/// where it is below 0, a horizontal cue's above the controls `ctl_h`
/// high; a `vertical:rl` cue's counted from the left, its last line
/// there - in steps of its first line's height, or width; while it is
/// outside the box or over a cue placed before or the controls, a step
/// further, the other way from where it was put once it would leave
/// the box, and past the box where it leaves it that way too.
fn placeSnapped(placed: []const Shown, display: *const Box, at_: [2]i32, w: i32, h: i32, ctl_h: i32, line: f64, vertical: webvtt.Vertical) i32 {
    const lines = display.lines orelse return 0;
    if (lines.lines.len == 0) return 0;
    const across = vertical == .horizontal;
    // Its first line box's height as Blink measures it: without what its
    // ruby annotations add (`Line.annotation_room`), so a cue of one line
    // with ruby goes up a step more than its own height.
    const first = lines.lines[0];
    var step: i64 = (if (across) first.height else first.width) - first.annotation_room;
    if (step <= 0) return 0;
    const full: i64 = if (across) h else w;
    const bh: i64 = if (across) display.height else display.width;
    var n: i64 = @intFromFloat(std.math.clamp(@floor(line + 0.5), -1e7, 1e7));
    if (vertical == .rl) n = -(n + 1);
    var position: i64 = step * n;
    if (vertical == .rl) position += step - bh;
    if (n < 0) {
        position += full;
        step = -step;
        if (across) position -= ctl_h;
    }
    const ctl: ?Rect = if (ctl_h > 0) .{ .x = 0, .y = @as(i64, h) - ctl_h, .w = w, .h = ctl_h } else null;
    var at = position;
    const specified = at;
    var switched = false;
    while (true) {
        const r = if (across)
            Rect{ .x = at_[0], .y = at, .w = display.width, .h = bh }
        else
            Rect{ .x = at, .y = at_[1], .w = bh, .h = display.height };
        if (r.within(w, h) and !overlaps(r, placed, ctl)) break;
        const leaves = (step < 0 and at < 0) or (step > 0 and at + bh > full);
        if (!leaves) {
            // Far outside, towards the box: the steps to it taken at once.
            if (step < 0 and at + bh > full) {
                const k = @divFloor(at + bh - full, -step);
                if (k > 1) {
                    at += (k - 1) * step;
                    continue;
                }
            } else if (step > 0 and at < 0) {
                const k = @divFloor(-at, step);
                if (k > 1) {
                    at += (k - 1) * step;
                    continue;
                }
            }
            at += step;
            continue;
        }
        if (switched) {
            at = full + unit;
            break;
        }
        at = specified;
        step = -step;
        switched = true;
    }
    return @intCast(std.math.clamp(at, -(1 << 30), 1 << 30));
}

/// Where a cue not snapped to lines goes in the content box, `w` by `h`
/// (Blink's `AdjustPositionWithoutSnapToLines`): at `at`, its left and
/// top - `line`% across its lines by its line alignment -; where that
/// is outside the box or over a cue placed before or the controls, the
/// nearest place that is not, its left edge and its top each kept or put
/// against the box's edge or beside one of those - the higher, then the
/// more to the left, of two as near. Where it is, left and top.
fn placeFree(placed: []const Shown, display: *const Box, at: [2]i32, w: i32, h: i32, ctl_h: i32) [2]i32 {
    const bw: i64 = display.width;
    const bh: i64 = display.height;
    const left: i64 = at[0];
    const top: i64 = at[1];
    const ctl: ?Rect = if (ctl_h > 0) .{ .x = 0, .y = @as(i64, h) - ctl_h, .w = w, .h = ctl_h } else null;
    const first = Rect{ .x = left, .y = top, .w = bw, .h = bh };
    if (first.within(w, h) and !overlaps(first, placed, ctl)) return at;
    // The places tried: its own held in the box, and beside each
    // obstacle, along each axis.
    var best: ?Rect = null;
    var best_d: i64 = 0;
    const obstacles = placed.len + @intFromBool(ctl != null);
    var xi: usize = 0;
    while (xi <= 2 * obstacles) : (xi += 1) {
        const x = candidate(placed, ctl, xi, left, bw, w, true);
        var yi: usize = 0;
        while (yi <= 2 * obstacles) : (yi += 1) {
            const y = candidate(placed, ctl, yi, top, bh, h, false);
            const r = Rect{ .x = x, .y = y, .w = bw, .h = bh };
            if (!r.within(w, h) or overlaps(r, placed, ctl)) continue;
            const dx = x - left;
            const dy = y - top;
            const d = dx * dx + dy * dy;
            if (best == null or d < best_d or (d == best_d and (y < best.?.y or (y == best.?.y and x < best.?.x)))) {
                best = r;
                best_d = d;
            }
        }
    }
    const b = best orelse return at;
    return .{ @intCast(b.x), @intCast(b.y) };
}

/// The `i`th place tried along one axis: 0 the cue's own held in the
/// box; then for each obstacle in turn, the cue before it and after it.
fn candidate(placed: []const Shown, ctl: ?Rect, i: usize, own: i64, extent: i64, room: i64, along_x: bool) i64 {
    if (i == 0) return std.math.clamp(own, 0, @max(0, room - extent));
    const k = (i - 1) / 2;
    const ob: Rect = if (k < placed.len) rectOf(placed[k]) else ctl.?;
    const start = if (along_x) ob.x else ob.y;
    const length = if (along_x) ob.w else ob.h;
    return if ((i - 1) % 2 == 0) start - extent else start + length;
}

/// The cues' styles, by the page's cascade where the video is and by
/// their track's own: each prepared cue's root's and nodes'.
fn styleCues(page: *Page, video: *const Node, g: *Generation, made: *const Made, cues: []Prepared, time: f64) Error!void {
    const s = page.options.styler;
    const cascade = page.cascade orelse return;
    const restart = s.vtable.restart orelse return;
    restart(s.context, cascade);
    var b = restyle.builderFor(page, cascade);
    defer b.deinit();
    var entered: List(Entered) = .{};
    defer entered.deinit(page.memory);
    defer leaveAll(page, cascade, &entered);
    var video_element: css.Element = undefined;
    if (!try walkTo(page, &b, video, &entered, &video_element)) return;
    // Each track's own sheets, matched against an element of no name,
    // outside the tree - not the root: `:root::cue(b)` and
    // `video::cue(b)` match nothing there, `*`, `:not(video)`, `:empty`
    // and `:first-child` before `::cue` match it, as Chrome 158 matches
    // them (since 1.61).
    var nameless = css.Element{ .name = "", .namespace = "", .flags = .{ .not_html = true, .empty = true } };
    var own: ?*css.Cascade = null;
    var own_of: ?*Loaded = null;
    defer if (own) |c| s.vtable.leave(s.context, c);
    for (cues) |*p| {
        if (own_of != p.loaded) {
            if (own) |c| s.vtable.leave(s.context, c);
            own = null;
            own_of = p.loaded;
            if (p.loaded.cascadeOf(page)) |c| {
                if (s.vtable.restart) |r| r(s.context, c);
                if (s.vtable.style(s.context, c, &nameless) != null) own = c;
            }
        }
        const mode = made.modes[@intFromEnum(p.cue.vertical)];
        var root = s.vtable.styleOver(s.context, cascade, .cue, 0, mode.base) orelse mode.root;
        if (own) |c| {
            if (s.vtable.styleOver(s.context, c, .cue, 0, root)) |track| root = try overTrack(&g.pool, root, track);
        }
        p.styles[0] = root;
        const styleCue = s.vtable.styleCue orelse continue;
        const places = try placesOf(&g.pool, p.text);
        const id: ?[*:0]const u8 = if (p.cue.id.len > 0) try dupeZ(&g.pool, p.cue.id) else null;
        var marks = PastMarks{ .start = p.cue.start, .time = time };
        for (p.text.nodes, 0..) |n, i| {
            const past = marks.next(n);
            if (i == 0 or !isElement(n.kind)) continue;
            const parent = styleOfNode(p, n.parent);
            var e = try elementOf(&g.pool, &n, id, past, places[i]);
            var st = styleCue(s.context, cascade, &e, parent);
            if (own) |c| {
                if (st) |page_style| {
                    if (styleCue(s.context, c, &e, page_style)) |track| st = try overTrack(&g.pool, page_style, track);
                }
            }
            p.styles[i] = st;
        }
    }
}

/// A sheet of a track with sheets of its own, matched under them in its
/// cascade (`Loaded.cascadeOf`): for each of the properties a cue takes
/// that are not inherited, a value no sheet writes, so that the style it
/// leaves tells the ones the track's rules set (`overTrack`).
const unset_sheet =
    \\::cue, ::cue(*) {
    \\  opacity: 0.0123;
    \\  background-color: rgb(1 2 3);
    \\  outline-style: outset; outline-width: 7px; outline-color: rgb(1 2 3); outline-offset: 7px;
    \\  text-decoration-line: blink; text-decoration-style: wavy;
    \\  text-decoration-color: rgb(1 2 3); text-decoration-thickness: 7px;
    \\}
;

/// The colour `unset_sheet` writes.
fn isUnsetColour(c: css.Colour) bool {
    return !c.current and c.argb == 0xFF010203;
}

/// The length `unset_sheet` writes.
fn isUnsetLength(v: f32) bool {
    return @abs(v - 7) < 0.01;
}

/// A cue's root or node styled by the page's rules (`page_style`) and
/// by its track's own (`track`, styled over `page_style`) as one, as
/// Chrome 158 styles it (Blink's `MatchVTTRules`): what the track's rules
/// set wins - over the page's rules whatever their specificity, as a
/// `style` attribute's do -, the rest is the page's. The inherited
/// properties are `track`'s, which inherited the page's; of those not
/// inherited - the opacity, the backgrounds, the outline and the text's
/// decorations -, each that `track` holds as `unset_sheet` writes it is
/// the page's. Made in `pool`.
fn overTrack(pool: *Pool, page_style: *const css.Style, track: *const css.Style) memory_mod.Error!*const css.Style {
    const st = pool.create(css.Style) orelse return error.OutOfMemory;
    st.* = track.*;
    const fx = pool.create(css.Effects) orelse return error.OutOfMemory;
    fx.* = track.effects.*;
    // The backgrounds: the page's unless the track's set the colour or
    // a picture (a picture alone over the page's colour).
    const tb = track.background;
    if (isUnsetColour(tb.color)) {
        if (tb.image_count == 0) {
            st.background = page_style.background;
            const pf = page_style.effects;
            fx.background_image_count = pf.background_image_count;
            fx.background_images = pf.background_images;
            fx.background_blend_mode_count = pf.background_blend_mode_count;
            fx.background_blend_modes = pf.background_blend_modes;
            fx.background_clip_count = pf.background_clip_count;
            fx.background_clips = pf.background_clips;
        } else {
            const b = pool.create(css.Background) orelse return error.OutOfMemory;
            b.* = tb.*;
            b.color = page_style.background.color;
            st.background = b;
        }
    }
    // The opacity and the decorations, on the page's box group.
    const tx = track.box;
    const bx = pool.create(css.Box) orelse return error.OutOfMemory;
    bx.* = page_style.box.*;
    if (@abs(tx.opacity - 0.0123) >= 0.00001) bx.opacity = tx.opacity;
    const blink_only = css.DecorationLine{ .blink = true };
    if (@as(u8, @bitCast(tx.text_decoration_line)) != @as(u8, @bitCast(blink_only))) bx.text_decoration_line = tx.text_decoration_line;
    if (tx.text_decoration_style != .wavy) bx.text_decoration_style = tx.text_decoration_style;
    if (!isUnsetColour(tx.text_decoration_color)) bx.text_decoration_color = tx.text_decoration_color;
    const thickness = tx.text_decoration_thickness;
    if (!(thickness.kind == .length and thickness.value.expression == null and isUnsetLength(thickness.value.px))) bx.text_decoration_thickness = thickness;
    st.box = bx;
    // The outline.
    const tf = track.effects;
    const pf = page_style.effects;
    if (tf.outline_style == .outset) fx.outline_style = pf.outline_style;
    if (isUnsetLength(tf.outline_width)) fx.outline_width = pf.outline_width;
    if (isUnsetColour(tf.outline_color)) {
        fx.outline_color = pf.outline_color;
        fx.outline_color_auto = pf.outline_color_auto;
    }
    if (isUnsetLength(tf.outline_offset)) {
        fx.outline_offset = pf.outline_offset;
        fx.outline_offset_inset = pf.outline_offset_inset;
    }
    st.effects = fx;
    return st;
}

/// The page's cascade walked down to `video` as its last walk walked
/// it: the elements it is in, and the siblings before each and before
/// it, entered and styled again in their places - those before left at
/// once -, the video left entered last, its element `video_element`.
/// What was entered and is left open is put in `entered`. False where
/// the walk did not reach it: it was not styled.
fn walkTo(page: *Page, b: *build_mod.Builder, video: *const Node, entered: *List(Entered), video_element: *css.Element) Error!bool {
    const s = page.options.styler;
    const cascade = page.cascade.?;
    const m = page.memory;
    var path: List(*const Node) = .{};
    defer path.deinit(m);
    var up: ?*const Node = video;
    while (up) |n| : (up = flat.parentOf(n)) {
        if (n.kind != tree.ELEMENT) break;
        try path.append(m, n);
    }
    var styles: List(*const css.Style) = .{};
    defer styles.deinit(m);
    var w = try walk.Walk.initFlat(m, page.document.node);
    defer w.deinit();
    while (try w.next()) |event| switch (event) {
        .text => {},
        .leave => {
            s.vtable.leave(s.context, cascade);
            _ = entered.pop();
            _ = styles.pop();
        },
        .enter_shadow => {
            if (!s.vtable.enterShadowTree(s.context, cascade)) return error.OutOfMemory;
            try entered.append(m, .shadow);
        },
        .leave_shadow => {
            s.vtable.leaveShadowTree(s.context, cascade);
            _ = entered.pop();
        },
        .enter => |e| {
            const on_path = for (path.items()) |n| {
                if (n == e.node) break true;
            } else false;
            const rec = page.records.get(e.node) orelse {
                // Not styled by the page's walk: nothing in it is shown.
                w.skipChildren();
                if (on_path) return false;
                continue;
            };
            const marks: ?[*]u32 = if (page.mark_words > 0) page.has_marks[rec.order * page.mark_words ..].ptr else null;
            var element: css.Element = undefined;
            const into: *css.Element = if (e.node == video) video_element else &element;
            const st = try b.styledKept(e.node, e.place, marks, rec.order, null, false, into, styles.last());
            defer b.drop(st);
            if (!on_path) {
                s.vtable.leave(s.context, cascade);
                w.skipChildren();
                continue;
            }
            try entered.append(m, .element);
            try styles.append(m, st.style);
            if (e.node == video) return true;
        },
    };
    return false;
}

/// What the walk to a video left open left, innermost first.
fn leaveAll(page: *Page, cascade: *css.Cascade, entered: *List(Entered)) void {
    const s = page.options.styler;
    while (entered.pop()) |what| switch (what) {
        .element => s.vtable.leave(s.context, cascade),
        .shadow => s.vtable.leaveShadowTree(s.context, cascade),
    };
}

fn dupeZ(pool: *Pool, text: []const u8) memory_mod.Error![*:0]const u8 {
    const room = pool.alloc(u8, text.len + 1) orelse return error.OutOfMemory;
    @memcpy(room[0..text.len], text);
    room[text.len] = 0;
    return room[0..text.len :0].ptr;
}

/// A node's place among its parent's elements, and among those of its
/// name; from 1.
const Place = struct { index: u32 = 1, count: u32 = 1, type_index: u32 = 1, type_count: u32 = 1 };

fn placesOf(pool: *Pool, text: *const webvtt.CueText) memory_mod.Error![]Place {
    const nodes = text.nodes;
    const places = pool.alloc(Place, nodes.len) orelse return error.OutOfMemory;
    @memset(places, .{});
    for (nodes) |n| {
        var count: u32 = 0;
        var kinds = std.EnumArray(webvtt.NodeKind, u32).initFill(0);
        var c = n.first;
        while (c != webvtt.none) : (c = nodes[c].next) {
            const kind = nodes[c].kind;
            if (!isElement(kind)) continue;
            count += 1;
            kinds.getPtr(kind).* += 1;
            places[c].index = count;
            places[c].type_index = kinds.get(kind);
        }
        c = n.first;
        while (c != webvtt.none) : (c = nodes[c].next) {
            const kind = nodes[c].kind;
            if (!isElement(kind)) continue;
            places[c].count = count;
            places[c].type_count = kinds.get(kind);
        }
    }
    return places;
}

/// A cue's node as the selectors see it (css.library's `StyleCue`).
fn elementOf(pool: *Pool, n: *const webvtt.Node, id: ?[*:0]const u8, past: bool, place: Place) memory_mod.Error!css.Element {
    var e = css.Element{
        .name = name_of.get(n.kind).ptr,
        .namespace = "",
        .id = id,
        .index = place.index,
        .count = place.count,
        .type_index = place.type_index,
        .type_count = place.type_count,
        .flags = .{ .not_html = true },
    };
    e.state.past = past;
    e.state.future = !past;
    if (n.classes.len > 0) {
        const classes = pool.alloc([*:0]const u8, n.classes.len) orelse return error.OutOfMemory;
        for (n.classes, classes) |c, *z| z.* = try dupeZ(pool, c);
        e.classes = classes.ptr;
        e.class_count = @intCast(classes.len);
    }
    // A voice's name as its `voice` attribute, a language span's
    // language as its `lang` (Blink's `VTTTreeBuilder` sets them so):
    // `::cue(v[voice="Esme"])`, `::cue([lang="en"])`.
    if (n.kind == .voice or n.kind == .language) {
        const a = pool.create(css.Attribute) orelse return error.OutOfMemory;
        a.* = .{ .name = if (n.kind == .voice) "voice" else "lang", .value = try dupeZ(pool, n.annotation) };
        e.attributes = a[0..1].ptr;
        e.attribute_count = 1;
    }
    if (n.lang.len > 0) e.lang = try dupeZ(pool, n.lang);
    return e;
}

fn newBox(pool: *Pool, kind: box_mod.Kind, style: *const css.Style) memory_mod.Error!*Box {
    const box = pool.create(Box) orelse return error.OutOfMemory;
    box.* = .{ .kind = kind, .style = style };
    box.flags.hidden = style.text.visibility != .visible;
    if (kind == .@"inline") build_mod.layerFlags(box, style, false, true);
    if (kind == .text) box.flags.anonymous = true;
    return box;
}

/// A cue's boxes: its display box, its root in it, in that its nodes'
/// boxes and its text - a node styled by its track's own rules a box
/// in the one the page's style; one not styled none, what it holds in
/// the box it is in. A `<ruby>` a ruby container, its `<rt>`s its
/// annotations, as HTML's are (`ruby.zig`); a vertical cue's display box
/// in a box of the container's style, that it has a frame of its own
/// (`frame.zig`).
fn boxesOf(m: Memory, g: *Generation, made: *const Made, p: *const Prepared) memory_mod.Error!*Box {
    const pool = &g.pool;
    const mode = made.modes[@intFromEnum(p.cue.vertical)];
    const text = pool.create(css.Text) orelse return error.OutOfMemory;
    text.* = mode.text.*;
    text.text_align = p.params.align_text;
    text.direction = if (p.params.rtl) .rtl else .ltr;
    if (std.math.isNan(p.params.snap_line)) {
        text.white_space_collapse = .preserve;
        text.text_wrap_mode = .nowrap;
    }
    const style = pool.create(css.Style) orelse return error.OutOfMemory;
    style.* = mode.base.*;
    style.text = text;
    const display = try newBox(pool, .block, style);
    display.flags.flow_root = true;
    display.flags.lines = true;
    display.flags.clips = true;
    if (p.cue.vertical != .horizontal) {
        const holder = try newBox(pool, .block, made.container);
        holder.flags.anonymous = true;
        holder.append(display);
    }
    const nodes = p.text.nodes;
    const boxes = pool.alloc(?*Box, nodes.len) orelse return error.OutOfMemory;
    @memset(boxes, null);
    for (nodes, 0..) |n, i| {
        var into: *Box = display;
        if (i > 0) {
            var at = n.parent;
            while (boxes[at] == null) at = nodes[at].parent;
            into = boxes[at].?;
        }
        switch (n.kind) {
            .timestamp => {},
            .text => if (n.text.len > 0) {
                const run = try newBox(pool, .text, styleOfNode(p, n.parent));
                run.text = n.text;
                into.append(run);
            },
            else => {
                const st = p.styles[i] orelse continue;
                const annotation = n.kind == .ruby_text;
                const holder = try newBox(pool, .@"inline", if (annotation) try displayed(pool, st, .{ .internal = .ruby_text }) else st);
                into.append(holder);
                if (n.kind == .ruby) holder.style = try displayed(pool, holder.style, .{ .inside = .ruby });
                boxes[i] = holder;
            },
        }
    }
    // Each ruby's pairs formed, the innermost first (as the builder
    // leaves them).
    var i = nodes.len;
    while (i > 0) {
        i -= 1;
        if (nodes[i].kind != .ruby) continue;
        const r = boxes[i] orelse continue;
        if (ruby_mod.isContainer(r)) try ruby_mod.form(m, pool, r);
    }
    return display;
}

/// A copy of a style displayed as `display` says, isolated from the
/// text about it as HTML's sheet isolates a ruby and its annotations.
fn displayed(pool: *Pool, st: *const css.Style, display: css.Display) memory_mod.Error!*const css.Style {
    const b = pool.create(css.Box) orelse return error.OutOfMemory;
    b.* = st.box.*;
    b.display = display;
    b.unicode_bidi = .isolate;
    const copy = pool.create(css.Style) orelse return error.OutOfMemory;
    copy.* = st.*;
    copy.box = b;
    return copy;
}

/// A cue's display box laid out `width` wide, what it makes in the
/// generation's pool.
fn layOutCue(page: *Page, g: *Generation, display: *Box, width: i32) Error!void {
    const l = &page.layout;
    const pool_was = l.pool;
    const bfc_was = l.bfc;
    var floats = float_mod.Context{};
    defer floats.deinit(l.memory);
    l.pool = &g.pool;
    l.bfc = &floats;
    defer {
        l.pool = pool_was;
        l.bfc = bfc_was;
    }
    _ = try flow.layoutBlock(l, display, .{ .width = width });
}

/// A vertical cue's display box laid out in a content box `w` by `h`,
/// `height` high, as wide as its lines: in its own frame, as a page's
/// box of a vertical writing mode is (`frame.zig`), its styles seen
/// there in the generation's own (`Generation.frames`), what it makes
/// in the generation's pool, all put back onto the physical frame.
fn layOutVertical(page: *Page, g: *Generation, display: *Box, w: i32, h: i32, height: i32) Error!void {
    const l = &page.layout;
    const pool_was = l.pool;
    const bfc_was = l.bfc;
    const principal_was = l.principal;
    const vertical_was = l.vertical;
    const crossing_was = l.crossing;
    var floats = float_mod.Context{};
    defer floats.deinit(l.memory);
    l.pool = &g.pool;
    l.bfc = &floats;
    l.principal = .horizontal;
    l.vertical = true;
    l.crossing = .{};
    std.mem.swap(frame_mod.Styles, &l.frames, &g.frames);
    defer {
        std.mem.swap(frame_mod.Styles, &l.frames, &g.frames);
        l.pool = pool_was;
        l.bfc = bfc_was;
        l.principal = principal_was;
        l.vertical = vertical_was;
        l.crossing = crossing_was;
    }
    try frame_mod.enter(l, display, .horizontal);
    errdefer frame_mod.restore(l, display);
    _ = try flow.layoutBlock(l, display, .{ .width = w, .height = h, .forced_height = height });
    try frame_mod.settleRoot(l, display, .horizontal, w, h);
}

/// The styles a video's cues are styled over for its style and a size
/// of the text, made the first time: its text track container's -
/// inheriting the video's, its own as Chrome's sheet and its size
/// make them -, its display boxes' as the cascade sees them, and the
/// root's where the cascade styles no `::cue`.
fn madeFor(ov: *Overlay, page: *Page, video_style: *const css.Style, size: f32) memory_mod.Error!*const Made {
    for (ov.made.items()) |*md| {
        if (md.video_style == video_style and md.size == size) return md;
    }
    const m = page.memory;
    try ov.made.reserve(m, 1);
    const families = m.alloc(css.Family, 1) orelse return error.OutOfMemory;
    errdefer m.free(css.Family, families);
    const font = m.create(css.Font) orelse return error.OutOfMemory;
    errdefer m.destroy(css.Font, font);
    const text = m.create(css.Text) orelse return error.OutOfMemory;
    errdefer m.destroy(css.Text, text);
    const container = m.create(css.Style) orelse return error.OutOfMemory;
    errdefer m.destroy(css.Style, container);
    const base_font = m.create(css.Font) orelse return error.OutOfMemory;
    errdefer m.destroy(css.Font, base_font);
    const base_box = m.create(css.Box) orelse return error.OutOfMemory;
    errdefer m.destroy(css.Box, base_box);
    const root_font = m.create(css.Font) orelse return error.OutOfMemory;
    errdefer m.destroy(css.Font, root_font);
    const root_background = m.create(css.Background) orelse return error.OutOfMemory;
    errdefer m.destroy(css.Background, root_background);
    var modes: [3]Made.Mode = undefined;
    var made_modes: usize = 0;
    errdefer for (modes[0..made_modes]) |mode| {
        m.destroy(css.Text, mode.text);
        m.destroy(css.Style, mode.base);
        m.destroy(css.Style, mode.root);
    };
    for (&modes) |*mode| {
        const t = m.create(css.Text) orelse return error.OutOfMemory;
        const b = m.create(css.Style) orelse {
            m.destroy(css.Text, t);
            return error.OutOfMemory;
        };
        const r = m.create(css.Style) orelse {
            m.destroy(css.Style, b);
            m.destroy(css.Text, t);
            return error.OutOfMemory;
        };
        mode.* = .{ .text = t, .base = b, .root = r };
        made_modes += 1;
    }
    families[0] = .{ .name = "sans-serif", .generic = .sans_serif };
    const vf = video_style.font;
    // `font: <size> sans-serif`: the rest of the font initial, but what
    // the shorthand does not set.
    font.* = .{
        .families = families.ptr,
        .family_count = 1,
        .size = size,
        .size_keyword = 0,
        .size_absolute = true,
        .optical_sizing = vf.optical_sizing,
        .variation_count = vf.variation_count,
        .variations = vf.variations,
        .feature_count = vf.feature_count,
        .features = vf.features,
        .language_override = vf.language_override,
        .palette = vf.palette,
    };
    text.* = video_style.text.*;
    text.color = .{ .argb = 0xFFFFFFFF, .c = .{ 1, 1, 1 } };
    text.text_align = .center;
    text.letter_spacing = .{};
    text.word_spacing = .{};
    text.text_transform = .{};
    text.text_indent = .{};
    text.word_break = .break_word;
    container.* = .{
        .font = font,
        .text = text,
        .list = video_style.list,
        .painting = video_style.painting,
        .custom = video_style.custom,
        .box = &build_mod.plain_box,
        .edges = &build_mod.plain_edges,
        .position = &build_mod.plain_position,
        .background = &build_mod.plain_background,
        .shape = &build_mod.plain_shape,
        .generated = &build_mod.plain_generated,
        .layout = &build_mod.plain_layout,
        .ui = video_style.ui,
    };
    // A display box: its lines no higher than its content makes them,
    // its white space kept, cut off at its edges, in the cue's writing
    // mode.
    base_font.* = font.*;
    base_font.line_height = .{ .kind = .number, .value = 0 };
    base_box.* = .{ .overflow_x = .hidden, .overflow_y = .hidden, .unicode_bidi = .plaintext, .box_sizing = .border_box };
    // The root as Chrome's sheet styles `::cue`, where nothing else does.
    root_font.* = font.*;
    root_background.* = .{ .color = .{ .argb = 0xCC000000, .alpha = 0.8 } };
    const writing = [3]css.WritingMode{ .horizontal_tb, .vertical_rl, .vertical_lr };
    for (&modes, writing) |mode, wm| {
        mode.text.* = text.*;
        mode.text.white_space_collapse = .preserve;
        mode.text.text_wrap_mode = .wrap;
        mode.text.writing_mode = wm;
        mode.base.* = container.*;
        mode.base.font = base_font;
        mode.base.text = mode.text;
        mode.base.box = base_box;
        mode.root.* = mode.base.*;
        mode.root.font = root_font;
        mode.root.box = &build_mod.plain_box;
        mode.root.background = root_background;
    }
    try ov.made.append(m, .{ .video_style = video_style, .size = size, .container = container, .modes = modes });
    return &ov.made.items()[ov.made.len - 1];
}
