// SPDX-License-Identifier: MIT
//! The films and sounds a page plays (row 21, since html.library 1.58):
//! each `<video>` and `<audio>` element's player, as Chrome 158 has it.
//!
//! **What it plays.** The first time the page is laid out each media
//! element is given a player (`gather`), and its resource chosen as
//! HTML's §4.8.11.5 chooses it: its `src` where it has one, else the
//! first of its `<source>` children whose `type` names a kind of film or
//! sound the system plays (`playable`) and whose `media` holds; where
//! one cannot be had, the next. It is fetched and made through the
//! media seam (`seam.Media`) as it is chosen, unless `preload="none"`
//! says to wait - and `autoplay` does not -, and then when it is first
//! played. Without a seam nothing is had: a page shows its posters and
//! its controls standing, as Chrome shows a film it has not loaded. The
//! address is fetched without its fragment; a media fragment's time
//! (`#t=3`, `#t=npt:2,4`) moves the film to its start as it is had -
//! one past 0, its poster then not shown - and pauses it at its end the
//! first time it plays there, as Chrome reads and keeps it (since 1.61).
//!
//! **What a video shows** (HTML's §4.8.11.1, as Chrome shows it): its
//! poster where it names one, until it is played or moved (the "show
//! poster flag"), nothing where that cannot be had; else the picture its
//! film is at, from the first, fitted by `object-fit`. Its natural size
//! is the poster's while that shows, the film's once it is had, else
//! none (300 by 150). With controls and nothing to show, and no poster
//! named, the box is grey (#333, Chrome's `use-default-poster`).
//!
//! **Its states** (`:playing`, `:paused`, `:seeking`, `:muted`; CSS
//! Selectors 4's §11): paused until it plays - with nothing to play
//! too -, playing while it does; muted by `muted`, then by its mute
//! button; `:buffering`, `:stalled` and `:volume-locked` never hold, a
//! film being had whole before it plays.
//!
//! **Its controls** (`controls`; `controls.zig`): pressed (`press`) -
//! the play button and the picture play and pause, the timeline moves,
//! the mute button mutes, the more button opens a menu of its captions
//! -, and keyed when it has the focus (`key`): Space and Enter play and
//! pause, the arrows left and right move by a hundredth of its length,
//! Home and End to its start and end, up and down change the volume by
//! 0.05. While it plays they are hidden as Chrome hides them: at once
//! where the pointer is not over it and it has not the focus, else 2.5
//! seconds after the pointer last moved over it (`pointer`); faded out
//! over a second, in over a quarter. Paused, they are shown.
//!
//! **Under the pointer** (`point`, since 1.62; `PointPage`): the part of
//! its controls the pointer is over drawn as Chrome 159 draws it - a
//! button's circle, the timeline's thumb (`controls.zig`) -; its volume
//! slider open while the pointer is over the mute button or the slider,
//! and while the focus is within them after a press there, until a
//! press elsewhere: a press on it sets the volume - the thumb's middle
//! under the point - and unmutes it, a drag goes on setting it. The
//! list of captions has the row the pointer was last over marked, its
//! header as it opens; the menu its one row, which has the focus.
//!
//! **Its time** (`tick`): each frame of the page (`Page.animate`) asks
//! the seam where each film is; a new picture draws the film again, a
//! new second the controls; one that ended is paused at its end unless
//! it `loop`s. The page's next frame is due at the film's next picture,
//! the next second, or the next step of a fade - and, while a film just
//! had or moved stands without the picture it is to show, its next
//! picture's time, so that the picture is drawn as it comes up rather
//! than at the page's next change (since 1.60). Played at a speed its
//! list chose (`playbackRate`, since 1.66) - by the seam, its sound at
//! its own pitch as Chrome keeps it - its time goes on at that speed,
//! and its pictures, its seconds and its cues come at it.
//!
//! **What the program does for it** (since 1.65; `seam.MediaHooks`). The
//! menu's Picture in picture row hands a video's film to the program,
//! which shows it in a window of its own (`HPA_PictureInPicture`) and
//! draws its pictures there (`frameOf`, `DrawMediaFrame`): the element
//! then shows Chrome 159's interstitial - black, its poster blurred grey
//! behind "Playing in picture-in-picture" (`paint.zig`) - under its
//! controls, and the row reads "Exit picture-in-picture". It leaves it
//! by that row - the program told -, by the program - its window closed,
//! the film paused as Chrome pauses one whose window is closed
//! (`askLeave`) -, and as the element goes - out of the tree, or the page
//! given back - the program told. One element at a time is in it. The
//! menu's Download row (`HPA_Download`) gives the program the address of
//! a film or a sound not had from a file and the name Chrome suggests
//! for it (`suggestedName`); the Caption settings row of the list of
//! captions opens the user's settings of captions (`HPA_CaptionSettings`).

const std = @import("std");
const mem = std.mem;
const css = @import("sdk").css;
const sdk_html = @import("sdk").html;
const tree = @import("../tree.zig");
const walk = @import("../walk.zig");
const memory_mod = @import("../memory.zig");
const seam = @import("seam.zig");
const pictures_mod = @import("pictures.zig");
const sources = @import("sources.zig");
const controls = @import("controls.zig");
const paint = @import("paint.zig");
const damage_mod = @import("damage.zig");
const page_mod = @import("page.zig");

const Node = tree.Node;
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const PointerMap = memory_mod.PointerMap;
const Error = memory_mod.PageError;
const Page = page_mod.Page;

/// How long after the pointer last moved over a film playing its
/// controls are hidden (Chrome's `kTimeWithoutMouseMovementBeforeHidingMediaControls`).
pub const hide_after: f64 = 2.5;

/// What the overflow menu shows: nothing, its rows, the list of
/// captions to choose from, the list of playback speeds (since 1.64).
pub const Menu = enum(u8) { closed, main, captions, speed };

/// What a press held began on (`Player.drag`): nothing held, the
/// timeline, the volume slider (since 1.62), anything else.
pub const Drag = enum(u8) { none, timeline, volume, other };

/// A media element's player.
pub const Player = struct {
    node: *const Node,
    audio: bool,
    /// What the seam made of its resource; null for none had.
    handle: ?*anyopaque = null,
    source: controls.Source = .none,
    info: seam.Media.Info = .{},
    /// Its film's picture as a box shows it (`Box.picture`), where it
    /// has one: `handle` the seam's.
    film: pictures_mod.Picture = .{ .handle = undefined, .width = 0, .height = 0 },
    paused: bool = true,
    ended: bool = false,
    seeking: bool = false,
    muted: bool = false,
    volume: f32 = 1,
    /// HTML's show poster flag: set until it is played or moved.
    poster: bool = true,
    /// Where it is, in seconds, and the pictures the seam put up of it.
    time: f64 = 0,
    pictures: u32 = 0,
    /// Moved while it stands, or just had: the page's time until which
    /// its seam is asked for the picture of the new place, or its first,
    /// which comes after the move or the opening - drawn as it comes,
    /// and at that time in any case.
    picture_until: f64 = -std.math.inf(f64),
    /// Its controls: shown or hidden since the page's time `turned`;
    /// hidden at `hide_at`, where it plays.
    shown: bool = true,
    turned: f64 = -std.math.inf(f64),
    hide_at: f64 = std.math.inf(f64),
    hovered: bool = false,
    menu: Menu = .closed,
    /// What the press it is held by began on, while it is held
    /// (`:active` within it): a press then is the pointer dragged.
    drag: Drag = .none,
    /// The text track shown, its place among the element's captions and
    /// subtitles; null for none.
    captions: ?u32 = null,
    /// Its content box as last painted, in 64ths on the page, and the
    /// time texts' widths, in pixels - the time played, the length after
    /// its slash, the length alone -: where a press lands.
    content: [4]i32 = .{ 0, 0, 0, 0 },
    widths: [3]f32 = .{ 0, 0, 0 },
    /// The part of its controls under the pointer, and whether the
    /// pointer is over what keeps its volume slider open (`point`,
    /// since 1.62).
    over: controls.Part = .none,
    over_volume: bool = false,
    /// A press on its mute button or its slider since the last one
    /// elsewhere: the slider kept open while it has the focus, as
    /// Chrome's is while the focus is within it.
    volume_held: bool = false,
    /// The row of its menu marked, which has the focus: the menu's first
    /// as it opens; a list's the one the pointer was last over - the
    /// list of captions' header as it opens, the speeds' the one chosen.
    menu_row: u32 = 0,
    /// How far its menu or list is scrolled, in pixels (since 1.64).
    menu_scroll: f32 = 0,
    /// Where in its content box the press that opened a list was: the
    /// row under the pointer is not marked until it moves from there, as
    /// Chrome marks one as the pointer moves over it.
    menu_press: ?[2]f32 = null,
    /// The row marked has the focus from a key (since 1.66): shown as
    /// Chrome's `:focus-visible` row is, 2 pixels taller in a border of
    /// its text's colour; a list opened, the pointer or a press take it
    /// away.
    menu_keyed: bool = false,
    /// Its playback speed, HTML's `playbackRate`, as its list of speeds
    /// chose it (since 1.64): played at through the seam - its sound at
    /// its own pitch, as Chrome keeps it (`preservesPitch`) - since 1.66,
    /// its time going on at it.
    rate: f64 = 1,
    /// The page's element with the focus.
    focus: ?*const ?*const Node = null,
    /// The texts its controls draw, kept for the display list - two
    /// rooms, one for each of the last two paints, which are compared.
    texts: [2][2][24]u8 = undefined,
    /// The second its time display was last drawn at; the cues' next
    /// change, in seconds.
    drawn_second: i64 = -1,
    cue_due: f64 = std.math.inf(f64),
    /// Where its address's media fragment (`#t=`) ends: it is paused
    /// there the first time it plays to it; infinite for nowhere (since
    /// 1.61).
    fragment_end: f64 = std.math.inf(f64),
    /// The address its resource was named by, as the element writes it:
    /// the one had, else the first named (since 1.65).
    address: []const u8 = "",
    /// Its film shown in the program's window (picture in picture,
    /// since 1.65), the box Chrome's interstitial.
    pip: bool = false,
    /// The program's window closed (`askLeave`), on the program's task:
    /// left at the page's next frame.
    pip_leave: std.atomic.Value(bool) = .init(false),
    /// The poster the interstitial shows blurred behind its message,
    /// as the page was last built; null for none.
    backdrop: ?*const pictures_mod.Picture = null,
    /// The program saves films (`HPA_Download`), and `address` read
    /// against the page's is one a Download row is had for
    /// (`saveableAddress`; since 1.65).
    saves: bool = false,
    saveable: bool = false,

    /// Its controls are shown, or fading in or out: what the cues are
    /// lifted for.
    pub fn controlsShown(p: *const Player) bool {
        return p.shown;
    }

    /// A film had with pictures: what the box shows once its poster
    /// does not.
    pub fn hasFilm(p: *const Player) bool {
        return p.handle != null and !p.audio and p.info.width > 0 and p.info.height > 0;
    }

    /// Its length, in seconds; NaN where not known.
    pub fn duration(p: *const Player) f64 {
        return p.info.duration;
    }

    /// Its states, as CSS Selectors 4's §11 has them.
    pub fn stateInto(p: *const Player, s: *css.ElementState) void {
        s.paused = p.paused;
        s.playing = !p.paused;
        s.seeking = p.seeking;
        s.muted = p.muted;
    }

    /// How opaque its controls are at `now`: the panel's gradient, then
    /// the buttons and the timeline (Chrome's transitions: in over 0.25
    /// and 0.5 seconds, out over 1 and 0.75, each `ease`).
    pub fn opacity(p: *const Player, now: f64) [2]f32 {
        const since = now - p.turned;
        const spans: [2]f64 = if (p.shown) .{ 0.25, 0.5 } else .{ 1, 0.75 };
        var out: [2]f32 = undefined;
        for (spans, &out) |span, *o| {
            const t: f64 = if (since >= span) 1 else if (since <= 0) 0 else ease(since / span);
            o.* = @floatCast(if (p.shown) t else 1 - t);
        }
        return out;
    }

    /// Whether a fade is under way at `now`.
    pub fn fading(p: *const Player, now: f64) bool {
        return now - p.turned < (if (p.shown) @as(f64, 0.5) else 1);
    }

    /// What its controls are laid out from, in a content box `w` by `h`
    /// pixels.
    pub fn look(p: *const Player, w: f32, h: f32) controls.Look {
        var lk: controls.Look = .{
            .audio = p.audio,
            .width = w,
            .height = h,
            .source = p.source,
            .sound = p.info.sound,
            .playing = !p.paused,
            .muted = p.muted,
            .time = p.time,
            .duration = if (p.source == .ready) p.info.duration else std.math.nan(f64),
            .volume = if (p.muted) 0 else p.volume,
            .fullscreen = !listed(p.node, "nofullscreen"),
            .hover = p.over,
            .length_width = p.widths[2],
        };
        lk.open = p.volumeOpen(lk);
        return lk;
    }

    /// Its volume slider open (since 1.62): its film has sound, and the
    /// pointer is over the mute button or the slider, or the focus is
    /// within them since a press there.
    pub fn volumeOpen(p: *const Player, lk: controls.Look) bool {
        if (!controls.muteEnabled(lk)) return false;
        if (p.over_volume) return true;
        const focus = p.focus orelse return false;
        return p.volume_held and focus.* == p.node;
    }

    /// Its controls laid out in a content box `w` by `h` pixels, as they
    /// are now.
    pub fn bar(p: *const Player, w: f32, h: f32) controls.Bar {
        return controls.layout(p.look(w, h), p.widths[0], p.widths[1]);
    }

    /// The room for its time texts at the page's paint `paint_count`.
    pub fn textRoom(p: *Player, paint_count: u32, which: usize) []u8 {
        return &p.texts[paint_count & 1][which];
    }
};

/// CSS's `ease`, cubic-bezier(0.25, 0.1, 0.25, 1), at `x`.
fn ease(x: f64) f64 {
    const x1 = 0.25;
    const y1 = 0.1;
    const x2 = 0.25;
    const y2 = 1.0;
    // The curve's t for x, by bisection: monotonic in x.
    var lo: f64 = 0;
    var hi: f64 = 1;
    var t: f64 = x;
    for (0..30) |_| {
        const cx = bezier(t, x1, x2);
        if (@abs(cx - x) < 1e-6) break;
        if (cx < x) lo = t else hi = t;
        t = (lo + hi) / 2;
    }
    return bezier(t, y1, y2);
}

fn bezier(t: f64, a: f64, b: f64) f64 {
    const u = 1 - t;
    return 3 * u * u * t * a + 3 * u * t * t * b + t * t * t;
}

/// A page's players, by their elements.
pub const Players = struct {
    list: List(*Player) = .{},
    index: PointerMap(u32) = .{},
    /// The page's media elements were given theirs (`gather`).
    gathered: bool = false,
    /// The player in picture in picture, for the program's task to find
    /// without the map, which the layout process may be growing (since
    /// 1.65); null for none.
    pip: std.atomic.Value(?*Player) = .init(null),
    /// The page's paints counted: what room each paint's time texts are
    /// written in (`Player.textRoom`).
    paints: u32 = 0,

    /// The player of `node`; none for an element that is not a media
    /// element - asked of every element as it is styled, so asked of
    /// the map only where the page has any.
    pub fn of(ps: *const Players, node: *const Node) ?*Player {
        if (ps.list.len == 0) return null;
        const at = ps.index.get(node) orelse return null;
        return ps.list.items()[at.*];
    }

    /// Every player given back, what the seam made of each closed.
    pub fn deinit(ps: *Players, m: Memory, media: ?seam.Media) void {
        for (ps.list.items()) |p| {
            if (p.handle) |h| if (media) |s| s.close(h);
            m.destroy(Player, p);
        }
        ps.list.deinit(m);
        ps.index.deinit(m);
        ps.* = .{};
    }
};

/// Whether `node` is a media element.
pub fn isMedia(node: *const Node) bool {
    return tree.isHtml(node, .video) or tree.isHtml(node, .audio);
}

/// Whether a media element shows its controls.
pub fn hasControls(node: *const Node) bool {
    return tree.attribute(node, "controls") != null;
}

/// Whether a MIME type names a film or a sound the system plays: WebM,
/// Matroska, MP4, MP3, AAC, Ogg, FLAC and WAV; parameters after a `;`
/// are not read (a `codecs` list is taken as playable).
pub fn playable(mime: []const u8) bool {
    const bare = mem.trim(u8, if (mem.indexOfScalar(u8, mime, ';')) |at| mime[0..at] else mime, " \t\n\r\x0C");
    const known = [_][]const u8{
        "video/webm",  "audio/webm", "video/mp4",  "audio/mp4",   "video/x-matroska", "audio/x-matroska",
        "audio/mpeg",  "audio/mp3",  "audio/aac",  "audio/x-m4a", "audio/ogg",        "application/ogg",
        "audio/flac",  "audio/wav",  "audio/wave", "audio/x-wav", "video/quicktime",  "audio/opus",
    };
    for (known) |k| if (std.ascii.eqlIgnoreCase(bare, k)) return true;
    return false;
}

/// The addresses a media element names, in the order they are tried:
/// its `src` alone where it has one, else its `<source>` children's.
const Candidates = struct {
    node: *const Node,
    screen: sources.Screen,
    at: ?*const Node = null,
    begun: bool = false,

    fn next(c: *Candidates) ?[]const u8 {
        if (!c.begun) {
            c.begun = true;
            if (tree.attributeValue(c.node, "src")) |src| {
                c.at = null;
                const s = mem.trim(u8, src, " \t\n\r\x0C");
                // An empty `src` names nothing: no source.
                return if (s.len > 0) s else null;
            }
            c.at = c.node.first;
        } else if (c.at) |a| {
            c.at = a.next;
        } else return null;
        while (c.at) |child| : (c.at = child.next) {
            if (!tree.isHtml(child, .source)) continue;
            const src = mem.trim(u8, tree.attributeValue(child, "src") orelse continue, " \t\n\r\x0C");
            if (src.len == 0) continue;
            if (tree.attributeValue(child, "type")) |t| {
                if (mem.trim(u8, t, " \t\n\r\x0C").len > 0 and !playable(t)) continue;
            }
            if (tree.attributeValue(child, "media")) |q| {
                if (mem.trim(u8, q, " \t\n\r\x0C").len > 0 and !c.screen.holds(q)) continue;
            }
            return src;
        }
        return null;
    }
};

fn screenOf(page: *Page) sources.Screen {
    return .{ .width = page.options.settings.width, .styler = page.options.styler, .cascade = page.cascade };
}

/// Each media element of the page given its player, its resource chosen
/// and, where it is to be had now, fetched and made - once, as the page
/// is first laid out.
pub fn gather(page: *Page) Error!void {
    if (page.media.gathered) return;
    page.media.gathered = true;
    const top = page.document.node;
    var at: ?*const Node = top;
    while (at) |n| : (at = walk.nextIncludingShadows(n, top)) {
        if (n.kind != tree.ELEMENT or !isMedia(n)) continue;
        if (page.media.of(n) != null) continue;
        try make(page, n);
    }
}

fn make(page: *Page, node: *const Node) Error!void {
    const m = page.memory;
    const p = m.create(Player) orelse return error.OutOfMemory;
    p.* = .{ .node = node, .audio = tree.isHtml(node, .audio), .muted = tree.attribute(node, "muted") != null, .focus = &page.user.focus };
    page.media.list.append(m, p) catch {
        m.destroy(Player, p);
        return error.OutOfMemory;
    };
    try page.media.index.put(m, node, @intCast(page.media.list.len - 1));
    var c = Candidates{ .node = node, .screen = screenOf(page) };
    const named = c.next();
    p.source = if (named != null) .named else .none;
    p.address = named orelse "";
    if (page.options.media_hooks) |hooks| p.saves = hooks.download != null;
    if (p.saves) p.saveable = saveable(page, p.address);
    if (p.source == .none) return;
    const autoplay = tree.attribute(node, "autoplay") != null;
    const preload = tree.attributeValue(node, "preload") orelse "";
    if (!autoplay and std.ascii.eqlIgnoreCase(mem.trim(u8, preload, " \t\n\r\x0C"), "none")) return;
    load(page, p);
    // Played by itself only where it is muted, as Chrome lets a page
    // play one without the user (its autoplay policy).
    if (autoplay and p.muted and p.handle != null) play(page, p, true);
}

/// Its resource fetched and made through the seam: each address it
/// names in turn, the first that can be had kept; none, and it has no
/// source (a network error).
fn load(page: *Page, p: *Player) void {
    if (p.handle != null) return;
    // Without the seam nothing can be had: as a network error.
    const s = page.options.media orelse {
        p.source = .none;
        return;
    };
    var c = Candidates{ .node = p.node, .screen = screenOf(page) };
    while (c.next()) |address| {
        var info = seam.Media.Info{};
        // Fetched without its fragment, as a URL's is not.
        const resource = address[0 .. mem.indexOfScalar(u8, address, '#') orelse address.len];
        const h = s.open(resource, page.base, &info) orelse continue;
        p.handle = h;
        p.address = address;
        if (p.saves) p.saveable = saveable(page, address);
        p.info = info;
        p.source = .ready;
        p.film = .{
            .handle = h,
            .width = info.width,
            .height = info.height,
            .ratio = if (info.width > 0 and info.height > 0) .{ info.width, info.height } else null,
            .film = true,
        };
        s.volume(h, if (p.muted) 0 else p.volume);
        s.repeat(h, tree.attribute(p.node, "loop") != null);
        // A speed chosen before it was had (since 1.66).
        if (p.rate != 1) s.setRate(h, p.rate);
        const st = s.state(h);
        p.time = st.time;
        p.pictures = st.pictures;
        // Its first picture is put up by the seam after this, on a
        // process of its own: waited for as a move's is (since 1.60).
        if (p.hasFilm() and st.pictures == 0) p.picture_until = page.clockNow() + picture_wait;
        // Its address's media fragment: moved to its start where that
        // is past 0 - its poster no longer shown -, paused at its end
        // the first time it plays to it, each no later than its end
        // (Chrome's `PrepareMediaFragmentURI`; since 1.61).
        if (timeFragment(address)) |t| {
            const duration = info.duration;
            if (t.end) |e| {
                if (e > 0 and e > t.start) p.fragment_end = if (std.math.isFinite(duration)) @min(e, duration) else e;
            }
            if (t.start > 0) seekTo(page, p, t.start);
        }
        return;
    }
    p.source = .none;
}

/// Whether `address`, read against the page's address and its `<base>`,
/// is one a Download row is had for (`saveableAddress`). Not inlined:
/// the address read is on its own stack, not on that of the styling
/// that gathers the players (`Page.style`).
noinline fn saveable(page: *Page, address: []const u8) bool {
    if (saveableAddress(address)) return true;
    const f = page.options.fetch orelse return false;
    var room: [page_mod.most_address]u8 = undefined;
    const read = f.resolve(f.context, address, page.base, &room) orelse return false;
    return saveableAddress(read);
}

/// The times of a media fragment's temporal dimension (Media Fragments
/// URI 1.0's 4.2.1): a start, an end where it names one.
const TimeSpan = struct { start: f64, end: ?f64 };

/// The `t` of an address's fragment, as Chrome's
/// `MediaFragmentURIParser` reads it: its fragment's `name=value`
/// pairs, split at `&`, each decoded; of those named `t`, the last that
/// reads as normal play time - `npt:` before it or not, a start, a
/// comma and an end, or either (a start before its end) -; null for
/// none.
fn timeFragment(address: []const u8) ?TimeSpan {
    const hash = mem.indexOfScalar(u8, address, '#') orelse return null;
    var found: ?TimeSpan = null;
    var pairs = mem.splitScalar(u8, address[hash + 1 ..], '&');
    while (pairs.next()) |pair| {
        const eq = mem.indexOfScalar(u8, pair, '=') orelse continue;
        var name_room: [4]u8 = undefined;
        const name = percentDecoded(pair[0..eq], &name_room) orelse continue;
        if (!mem.eql(u8, name, "t")) continue;
        var value_room: [64]u8 = undefined;
        const value = percentDecoded(pair[eq + 1 ..], &value_room) orelse continue;
        if (nptSpan(value)) |t| found = t;
    }
    return found;
}

/// `text` with its `%` escapes decoded into `room`; null where it does
/// not fit.
fn percentDecoded(text: []const u8, room: []u8) ?[]const u8 {
    var n: usize = 0;
    var i: usize = 0;
    while (i < text.len) : (n += 1) {
        if (n == room.len) return null;
        if (text[i] == '%' and i + 3 <= text.len) {
            if (std.fmt.parseInt(u8, text[i + 1 .. i + 3], 16)) |b| {
                room[n] = b;
                i += 3;
                continue;
            } else |_| {}
        }
        room[n] = text[i];
        i += 1;
    }
    return room[0..n];
}

/// A start, an end, or both, in normal play time (`npt:` before them
/// or not): a start alone, a comma and an end - from 0 -, or both, the
/// start before the end.
fn nptSpan(text: []const u8) ?TimeSpan {
    var at: usize = if (mem.startsWith(u8, text, "npt:")) 4 else 0;
    if (at == text.len) return null;
    var start: f64 = 0;
    if (text[at] != ',') start = nptTime(text, &at) orelse return null;
    if (at == text.len) return .{ .start = start, .end = null };
    if (text[at] != ',') return null;
    at += 1;
    if (at == text.len) return null;
    const end = nptTime(text, &at) orelse return null;
    if (at != text.len or start >= end) return null;
    return .{ .start = start, .end = end };
}

/// A time in normal play time at `at`, which is moved past it: seconds
/// (`5`, `4.5`), minutes and seconds (`01:05.5`) or hours, minutes and
/// seconds (`1:02:05`) - minutes and seconds two digits each and under
/// 60, a time of minutes two digits, one of hours with them -, as
/// Chrome reads them; null for none.
fn nptTime(text: []const u8, at: *usize) ?f64 {
    if (at.* >= text.len or !std.ascii.isDigit(text[at.*])) return null;
    var first_digits: usize = 0;
    const first = digitsAt(text, at, &first_digits);
    if (at.* >= text.len or text[at.*] == ',') return first;
    if (text[at.*] == '.') return first + fractionAt(text, at);
    if (first_digits < 2 or text[at.*] != ':') return null;
    at.* += 1;
    if (at.* >= text.len or !std.ascii.isDigit(text[at.*])) return null;
    var second_digits: usize = 0;
    const second = digitsAt(text, at, &second_digits);
    if (second_digits != 2) return null;
    var hours: f64 = 0;
    var minutes = first;
    var seconds = second;
    if (at.* < text.len and text[at.*] == ':') {
        at.* += 1;
        if (at.* >= text.len or !std.ascii.isDigit(text[at.*])) return null;
        var third_digits: usize = 0;
        const third = digitsAt(text, at, &third_digits);
        if (third_digits != 2) return null;
        hours = first;
        minutes = second;
        seconds = third;
    } else if (first_digits > 2) return null;
    const fraction = if (at.* < text.len and text[at.*] == '.') fractionAt(text, at) else 0;
    if (minutes >= 60 or seconds >= 60) return null;
    return hours * 3600 + minutes * 60 + seconds + fraction;
}

/// The digits at `at`, as a number, `at` moved past them and `count`
/// set to how many.
fn digitsAt(text: []const u8, at: *usize, count: *usize) f64 {
    var v: f64 = 0;
    count.* = 0;
    while (at.* < text.len and std.ascii.isDigit(text[at.*])) : (at.* += 1) {
        v = v * 10 + @as(f64, @floatFromInt(text[at.*] - '0'));
        count.* += 1;
    }
    return v;
}

/// The `.` at `at` and the digits after it, as a fraction, `at` moved
/// past them.
fn fractionAt(text: []const u8, at: *usize) f64 {
    at.* += 1;
    var v: f64 = 0;
    var scale: f64 = 0.1;
    while (at.* < text.len and std.ascii.isDigit(text[at.*])) : (at.* += 1) {
        v += @as(f64, @floatFromInt(text[at.*] - '0')) * scale;
        scale /= 10;
    }
    return v;
}

/// Played (`on`) or paused, through the seam where it has its film; a
/// film at its end played from its start (HTML's `play()`).
fn play(page: *Page, p: *Player, on: bool) void {
    if (on) {
        if (p.handle == null) load(page, p);
        if (p.source == .none) return;
        if (p.ended or (std.math.isFinite(p.info.duration) and p.time >= p.info.duration)) {
            if (page.options.media) |s| if (p.handle) |h| s.seek(h, 0);
            p.time = 0;
        }
        p.ended = false;
        p.poster = false;
        p.paused = false;
        if (page.options.media) |s| if (p.handle) |h| s.play(h, true);
        // Its controls hidden 2.5 seconds on (Chrome's `OnPlaying`).
        p.hide_at = page.time + hide_after;
    } else {
        p.paused = true;
        if (page.options.media) |s| if (p.handle) |h| s.play(h, false);
        show(p, page.time);
        p.hide_at = std.math.inf(f64);
    }
}

fn show(p: *Player, now: f64) void {
    if (p.shown) return;
    p.shown = true;
    p.turned = now;
}

fn hide(p: *Player, now: f64) void {
    if (!p.shown) return;
    p.shown = false;
    p.turned = now;
    p.menu = .closed;
}

/// Moved to `seconds` in: its poster no longer shown (HTML's seek).
fn seekTo(page: *Page, p: *Player, seconds: f64) void {
    var t = @max(0, seconds);
    if (std.math.isFinite(p.info.duration)) t = @min(t, p.info.duration);
    p.poster = false;
    p.ended = false;
    p.time = t;
    if (page.options.media) |s| if (p.handle) |h| {
        s.seek(h, t);
        p.pictures = s.state(h).pictures;
        p.picture_until = page.time + picture_wait;
    };
}

/// How long the picture of a place moved to is waited for, standing, in
/// seconds.
const picture_wait = 1.0;

/// `node` - a media element - moved to `seconds` in (its `currentTime`
/// set): its poster no longer shown, the page laid out again.
pub fn seek(page: *Page, node: *const Node, seconds: f64) Error!void {
    const p = page.media.of(node) orelse return;
    page.time = page.clockNow();
    if (p.handle == null) load(page, p);
    seekTo(page, p, seconds);
    try relaid(page);
}

/// `node` - a media element - paused or played (its `pause()` and
/// `play()`), the page laid out again.
pub fn setPaused(page: *Page, node: *const Node, paused: bool) Error!void {
    const p = page.media.of(node) orelse return;
    page.time = page.clockNow();
    play(page, p, !paused);
    try relaid(page);
}

fn relaid(page: *Page) Error!void {
    page.redrawn = .laid_out;
    if (page.viewport) |v| try page.layOut(v[0], v[1]);
}

/// Whether a video's box shows its poster (`Box.picture`): one is
/// named, and it is not yet played or moved - where the poster cannot
/// be had, nothing is shown. Else its film's picture, where it has one.
pub fn posterShown(p: ?*const Player, node: *const Node) bool {
    const named = if (tree.attributeValue(node, "poster")) |v| mem.trim(u8, v, " \t\n\r\x0C").len > 0 else false;
    return named and (if (p) |player| player.poster else true);
}

/// Whether a video with controls is grey, Chrome's default poster: no
/// poster named, no picture of a film to show.
pub fn defaultPoster(p: *const Player, node: *const Node) bool {
    if (p.audio or !hasControls(node)) return false;
    const named = if (tree.attributeValue(node, "poster")) |v| mem.trim(u8, v, " \t\n\r\x0C").len > 0 else false;
    return !named and !p.hasFilm();
}

// --- presses and keys ------------------------------------------------------------------

/// A press at (`x`, `y`), in 64ths on the page, on a media element with
/// controls: what its part does (`controls.partAt`). Whether anything
/// changed: the page is then laid out again.
///
/// A press while the element is still held by the one before - `:active`
/// in it since then, which a program takes away as the button is let go
/// - is the pointer dragged with the button held: where the press began
/// on the timeline, it is moved to the point across it, wherever the
/// pointer is up or down, as Chrome's timeline follows a drag - and the
/// volume slider's (since 1.62) -; else nothing is done.
///
/// The point is taken where the element's box is drawn now: moved as
/// the boxes it is in are scrolled (since 1.62).
pub fn press(page: *Page, node: *const Node, x: i32, y: i32) bool {
    const p = page.media.of(node) orelse return false;
    if (!hasControls(node)) return false;
    // What it hides at, and waits for, counted from now, not from the
    // page's last frame.
    page.time = page.clockNow();
    const unit: f32 = @floatFromInt(seam.unit);
    const origin = drawnOrigin(page, p);
    const lx = @as(f32, @floatFromInt(x -| origin[0])) / unit;
    const ly = @as(f32, @floatFromInt(y -| origin[1])) / unit;
    const w = @as(f32, @floatFromInt(p.content[2])) / unit;
    const h = @as(f32, @floatFromInt(p.content[3])) / unit;
    show(p, page.time);
    if (!p.paused) p.hide_at = page.time + hide_after;
    const held = if (page.user.active) |a| holds(node, a) else false;
    if (held and p.drag != .none) {
        switch (p.drag) {
            .timeline => {
                if (p.source != .ready or !std.math.isFinite(p.info.duration)) return false;
                seekTo(page, p, controls.shareAt(p.bar(w, h), lx) * p.info.duration);
                return true;
            },
            .volume => {
                setVolume(page, p, controls.volumeAt(p.bar(w, h), lx));
                return true;
            },
            else => return false,
        }
    }
    p.drag = .none;
    defer if (held and p.drag == .none) {
        p.drag = .other;
    };
    // The focus taken from the volume slider by a press anywhere else.
    p.volume_held = false;
    // The menu open: a press on a row does what it says, one elsewhere
    // closes it.
    if (p.menu != .closed) {
        pressMenu(page, p, lx, ly, w, h);
        return true;
    }
    const lk = p.look(w, h);
    const bar = controls.layout(lk, p.widths[0], p.widths[1]);
    const part = controls.partAt(bar, lk, lx, ly);
    // The focus within the volume slider's room: it stays open.
    p.volume_held = part == .mute or part == .volume;
    switch (part) {
        .none, .fullscreen => return true,
        .play, .picture => {
            if (p.source == .none) return true;
            play(page, p, p.paused);
        },
        .mute => {
            if (!controls.muteEnabled(lk)) return true;
            setMuted(page, p, !p.muted);
        },
        .volume => {
            if (held) p.drag = .volume;
            setVolume(page, p, controls.volumeAt(bar, lx));
        },
        .timeline => {
            if (held) p.drag = .timeline;
            if (p.source != .ready or !std.math.isFinite(p.info.duration)) return true;
            seekTo(page, p, controls.shareAt(bar, lx) * p.info.duration);
        },
        .overflow => {
            if (p.source == .none or rowsOf(p, lk, bar, .main).count == 0) return true;
            openMenu(p, .main, 0, lk, bar);
        },
    }
    return true;
}

/// The element pressed let go of (`:active` taken from it, or given
/// another): no press after it is a drag.
pub fn letGo(page: *Page) void {
    for (page.media.list.items()) |p| p.drag = .none;
}

fn setMuted(page: *Page, p: *Player, muted: bool) void {
    p.muted = muted;
    if (page.options.media) |s| if (p.handle) |h| s.volume(h, if (muted) 0 else p.volume);
}

/// The volume set by its slider: unmuted, as Chrome's slider unmutes it
/// (since 1.62).
fn setVolume(page: *Page, p: *Player, volume: f32) void {
    p.volume = std.math.clamp(volume, 0, 1);
    setMuted(page, p, false);
}

/// The rows of a menu (since 1.64): the overflow menu's, as Chrome 159
/// has them (`controls.MenuRow`); the list of captions' header, its Caption
/// settings row, Off and each track; the list of speeds' header and
/// each speed.
pub const Rows = struct {
    menu: Menu,
    main: [7]controls.MenuRow = undefined,
    count: u32 = 0,
    /// The row with the focus from a key, 2 taller by its border
    /// (`Player.menu_keyed`, since 1.66).
    keyed: ?u32 = null,

    /// The top of row `i`, from the menu's first.
    pub fn top(r: *const Rows, i: u32) f32 {
        const after: f32 = if (r.keyed) |k| (if (k < i) keyed_border * 2 else 0) else 0;
        return r.plainTop(i) + after;
    }

    fn plainTop(r: *const Rows, i: u32) f32 {
        const item = controls.list_row_height;
        return switch (r.menu) {
            .closed => 0,
            .main => blk: {
                var y: f32 = 0;
                for (r.main[0..@min(i, r.count)]) |row| y += controls.rowHeight(row);
                break :blk y;
            },
            .captions => if (i == 0) 0 else if (i == 1) item else item + controls.settings_row_height + @as(f32, @floatFromInt(i - 2)) * item,
            .speed => @as(f32, @floatFromInt(i)) * item,
        };
    }

    pub fn height(r: *const Rows, i: u32) f32 {
        const more: f32 = if (r.keyed == i) keyed_border * 2 else 0;
        return r.plainHeight(i) + more;
    }

    fn plainHeight(r: *const Rows, i: u32) f32 {
        return switch (r.menu) {
            .closed => 0,
            .main => controls.rowHeight(r.main[i]),
            .captions => if (i == 1) controls.settings_row_height else controls.list_row_height,
            .speed => controls.list_row_height,
        };
    }

    pub fn whole(r: *const Rows) f32 {
        return r.top(r.count);
    }

    /// The row `y` pixels below the first's top; null for none.
    pub fn at(r: *const Rows, y: f32) ?u32 {
        if (y < 0) return null;
        var i: u32 = 0;
        while (i < r.count) : (i += 1) {
            if (y < r.top(i + 1)) return i;
        }
        return null;
    }
};

/// The rows of menu `menu` of a player whose controls are laid out as
/// `bar` from `lk`.
pub fn rowsOf(p: *const Player, lk: controls.Look, bar: controls.Bar, menu: Menu) Rows {
    var r = Rows{ .menu = menu, .keyed = if (p.menu_keyed and menu == p.menu) p.menu_row else null };
    switch (menu) {
        .closed => {},
        .main => {
            // The buttons the row had no room for first (Chrome's
            // `UpdateOverflowMenuItemCSSClass`), then what is had only
            // here.
            if (bar.play == null) r.main[nextRow(&r)] = .play;
            if (!lk.audio and bar.fullscreen == null and lk.fullscreen) r.main[nextRow(&r)] = .fullscreen;
            if (downloadable(p)) r.main[nextRow(&r)] = .download;
            if (bar.mute == null) r.main[nextRow(&r)] = .mute;
            if (p.source != .none and captionCount(p) > 0) r.main[nextRow(&r)] = .captions;
            if (p.source != .none and !listed(p.node, "noplaybackrate")) r.main[nextRow(&r)] = .speed;
            if (pictureInPicture(p)) r.main[nextRow(&r)] = .picture;
        },
        .captions => r.count = 3 + captionCount(p),
        .speed => r.count = 1 + controls.speeds.len,
    }
    return r;
}

fn nextRow(r: *Rows) u32 {
    r.count += 1;
    return r.count - 1;
}

/// Whether its menu has a Picture in picture row, as Chrome's
/// `ShouldShowPictureInPictureButton` has it: a video's whose film is
/// had with pictures, not `disablepictureinpicture`.
fn pictureInPicture(p: *const Player) bool {
    return !p.audio and p.source == .ready and p.hasFilm() and tree.attribute(p.node, "disablepictureinpicture") == null;
}

/// Whether its menu has a Download row (since 1.65), as Chrome 159's
/// `SupportsSave` has it: a source named - had or to be had -, not a
/// file on the disk, which Chrome offers none for, but one fetched
/// (`http:`, `https:`) or held in its address (`data:`); not where its
/// `controlslist` says `nodownload`, or its length is infinite.
fn downloadable(p: *const Player) bool {
    if (!p.saves or p.source == .none or listed(p.node, "nodownload")) return false;
    if (p.source == .ready and std.math.isInf(p.info.duration)) return false;
    return p.saveable;
}

/// Whether an address read against the page's is one a Download row is
/// had for: `http:`, `https:` or `data:`.
pub fn saveableAddress(address: []const u8) bool {
    const colon = mem.indexOfScalar(u8, address, ':') orelse return false;
    const scheme = address[0..colon];
    return std.ascii.eqlIgnoreCase(scheme, "http") or std.ascii.eqlIgnoreCase(scheme, "https") or std.ascii.eqlIgnoreCase(scheme, "data");
}

/// Whether the element's `controlslist` names `token` (HTML's
/// DOMTokenList, ASCII case-insensitive).
pub fn listed(node: *const Node, token: []const u8) bool {
    const list = tree.attributeValue(node, "controlslist") orelse return false;
    var it = mem.tokenizeAny(u8, list, " \t\n\r\x0C");
    while (it.next()) |t| if (std.ascii.eqlIgnoreCase(t, token)) return true;
    return false;
}

/// The menu open and its rows, in the content box `w` by `h`; null
/// for none, or no more button to place it by.
pub const Open = struct { rows: Rows, menu: controls.Menu };

pub fn openOf(p: *const Player, w: f32, h: f32) ?Open {
    if (p.menu == .closed) return null;
    const lk = p.look(w, h);
    const bar = controls.layout(lk, p.widths[0], p.widths[1]);
    const more = bar.overflow orelse return null;
    const rows = rowsOf(p, lk, bar, p.menu);
    return .{ .rows = rows, .menu = controls.menuAt(more, rows.whole(), p.menu_scroll) };
}

/// The border of a row with the focus from a key (Chrome's
/// `:focus-visible` rule: `border: 1px solid currentColor`).
pub const keyed_border: f32 = 1;

/// The row of the speed list its rate is, Normal where it is none of
/// them.
fn speedRow(p: *const Player) u32 {
    for (controls.speeds, 0..) |s, i| if (s == p.rate) return @intCast(i + 1);
    return 4;
}

/// Menu `menu` opened, row `row` marked: the speed list scrolled to have
/// its chosen speed in its middle, as Chrome's `CenterCheckedItem`
/// scrolls it.
fn openMenu(p: *Player, menu: Menu, row: u32, lk: controls.Look, bar: controls.Bar) void {
    p.menu = menu;
    p.menu_row = row;
    p.menu_scroll = 0;
    p.menu_press = null;
    p.menu_keyed = false;
    if (menu != .speed) return;
    const rows = rowsOf(p, lk, bar, menu);
    const seen = @min(rows.whole(), controls.menu_most);
    p.menu_scroll = std.math.clamp(rows.top(row) + rows.height(row) / 2 - seen / 2, 0, @max(0, rows.whole() - seen));
}

/// How far a press on an arrow of a list's scroll bar scrolls it, as
/// Blink's line step.
const menu_line: f32 = 40;

/// A press at (`lx`, `ly`) in the content box `w` by `h` with the menu
/// open: on a row, what it says - the menu's rows open their lists, play
/// or pause, mute; a list's header goes back to the menu, a caption or a
/// speed is chosen -, the menu closed but where a list opens; on its
/// scroll bar, scrolled; elsewhere, the menu closed.
fn pressMenu(page: *Page, p: *Player, lx: f32, ly: f32, w: f32, h: f32) void {
    p.menu_keyed = false;
    const open = openOf(p, w, h) orelse {
        p.menu = .closed;
        return;
    };
    const m = open.menu;
    if (m.onBar(lx, ly)) {
        // Its arrows a line, its track a page (Blink's 87.5%).
        const arrow: f32 = @floatFromInt(@min(@as(i32, 18), @divTrunc(@as(i32, @intFromFloat(m.height)), 2)));
        const by: f32 = if (ly < m.y + arrow) -menu_line else if (ly >= m.y + m.height - arrow) menu_line else blk: {
            const page_step = @max(m.height * 0.875, 1);
            const thumb = controls.menuThumb(m);
            break :blk if (ly < m.y + thumb[0]) -page_step else if (ly >= m.y + thumb[0] + thumb[1]) page_step else 0;
        };
        p.menu_scroll = std.math.clamp(m.scroll + by, 0, m.most());
        return;
    }
    const row = if (m.holds(lx, ly)) open.rows.at(ly - m.y + m.scroll) else null;
    const r = row orelse {
        p.menu = .closed;
        return;
    };
    chooseRow(page, p, r, w, h);
    if (p.menu != .closed) p.menu_press = .{ lx, ly };
}

/// Row `r` of the open menu chosen - by a press, or by Enter or space -:
/// what it says done.
fn chooseRow(page: *Page, p: *Player, r: u32, w: f32, h: f32) void {
    const open = openOf(p, w, h) orelse return;
    if (r >= open.rows.count) return;
    const lk = p.look(w, h);
    const bar = controls.layout(lk, p.widths[0], p.widths[1]);
    switch (p.menu) {
        .closed => {},
        .main => switch (open.rows.main[r]) {
            .captions => openMenu(p, .captions, 0, lk, bar),
            .speed => openMenu(p, .speed, speedRow(p), lk, bar),
            .play => {
                p.menu = .closed;
                play(page, p, p.paused);
            },
            .mute => {
                p.menu = .closed;
                if (controls.muteEnabled(lk)) setMuted(page, p, !p.muted);
            },
            // Full screen is not had: the menu closed, as Chrome's is by
            // any of its rows.
            .fullscreen => p.menu = .closed,
            // Picture in picture entered or left through the program
            // (since 1.65); without its hook, nothing but the menu
            // closed.
            .picture => {
                p.menu = .closed;
                if (p.pip) leave(page, p, true) else enter(page, p);
            },
            .download => {
                p.menu = .closed;
                download(page, p);
            },
        },
        .captions => {
            if (r == 0) return openMenu(p, .main, 0, lk, bar);
            // Its Caption settings: Chrome opens its own settings of
            // captions in a tab - here the program's, where it gave a
            // hook (since 1.65) -; the menu closed.
            if (r == 1) if (page.options.media_hooks) |hooks| if (hooks.captions) |f| f(hooks.context);
            if (r >= 2) p.captions = if (r == 2) null else r - 3;
            p.menu = .closed;
        },
        .speed => {
            if (r == 0) return openMenu(p, .main, 0, lk, bar);
            setRate(page, p, controls.speeds[r - 1]);
            p.menu = .closed;
        },
    }
}

/// A key given to a media element whose menu is open, as Chrome's popup
/// menu takes it (`MediaControlPopupMenuElement`, since 1.66): up and
/// down - tab and shift-tab as well - mark the row after or before, none
/// past the menu's ends, the list scrolled to show it; Enter and space
/// do what a press on the row marked does; Escape closes the menu. Other
/// keys are the controls' (`key`). Whether it took the key.
pub fn menuKey(page: *Page, node: *const Node, code: u32, shift: bool) bool {
    const p = page.media.of(node) orelse return false;
    if (!hasControls(node) or p.menu == .closed) return false;
    const unit: f32 = @floatFromInt(seam.unit);
    const w = @as(f32, @floatFromInt(p.content[2])) / unit;
    const h = @as(f32, @floatFromInt(p.content[3])) / unit;
    const open = openOf(p, w, h) orelse return false;
    page.time = page.clockNow();
    switch (code) {
        sdk_html.HTMLKEY_UP, sdk_html.HTMLKEY_DOWN, sdk_html.HTMLKEY_TAB => {
            const back = code == sdk_html.HTMLKEY_UP or (code == sdk_html.HTMLKEY_TAB and shift);
            if (back) {
                if (p.menu_row > 0) p.menu_row -= 1;
            } else if (p.menu_row + 1 < open.rows.count) p.menu_row += 1;
            p.menu_keyed = true;
            p.menu_press = null;
            // Scrolled as little as shows it, as focus scrolls an element
            // into view - its border taken in.
            const now = openOf(p, w, h) orelse return true;
            const top = now.rows.top(p.menu_row);
            const bottom = top + now.rows.height(p.menu_row);
            var scroll = p.menu_scroll;
            if (top < scroll) scroll = top else if (bottom > scroll + now.menu.height) scroll = bottom - now.menu.height;
            p.menu_scroll = std.math.clamp(scroll, 0, now.menu.most());
        },
        ' ', sdk_html.HTMLKEY_ENTER => {
            p.menu_press = null;
            chooseRow(page, p, p.menu_row, w, h);
        },
        sdk_html.HTMLKEY_ESCAPE => p.menu = .closed,
        else => return false,
    }
    show(p, page.time);
    return true;
}

/// Played at `rate`, HTML's `playbackRate` set (since 1.66): its film or
/// sound told through the seam, where it has one.
fn setRate(page: *Page, p: *Player, rate: f64) void {
    if (rate == p.rate) return;
    p.rate = rate;
    if (page.options.media) |s| if (p.handle) |h| s.setRate(h, rate);
}

/// How fast its time goes on, against the page's: its rate where the
/// seam plays it at one, else 1 (since 1.66).
fn pace(page: *const Page, p: *const Player) f64 {
    const s = page.options.media orelse return 1;
    if (!s.hasRate() or !(p.rate > 0)) return 1;
    return p.rate;
}

// --- what the program does for it (since 1.65) -----------------------------------------

/// Its film shown in the program's window, where the program has a
/// hook for it and opens one: the element that was in it before left
/// first, as Chrome has one at a time.
fn enter(page: *Page, p: *Player) void {
    const hooks = page.options.media_hooks orelse return;
    const f = hooks.picture orelse return;
    if (!pictureInPicture(p)) return;
    for (page.media.list.items()) |o| if (o != p and o.pip) leave(page, o, true);
    p.pip_leave.store(false, .release);
    // In it before the program is asked: its task may draw the film the
    // moment its window opens, before the hook returns.
    p.pip = true;
    page.media.pip.store(p, .release);
    if (f(hooks.context, p.node, true)) return;
    p.pip = false;
    page.media.pip.store(null, .release);
}

/// Picture in picture left: by its row or as the element goes, the
/// program told to close its window (`tell`); by the program, not.
fn leave(page: *Page, p: *Player, tell: bool) void {
    if (!p.pip) return;
    p.pip = false;
    p.pip_leave.store(false, .release);
    if (page.media.pip.load(.acquire) == p) page.media.pip.store(null, .release);
    if (!tell) return;
    const hooks = page.options.media_hooks orelse return;
    if (hooks.picture) |f| _ = f(hooks.context, p.node, false);
}

/// Every element in picture in picture left, the program told: the page
/// is given back.
pub fn leaveAll(page: *Page) void {
    for (page.media.list.items()) |p| leave(page, p, true);
}

/// What the program draws of an element in picture in picture
/// (`DrawMediaFrame`): its film - the seam's -, the size of its
/// pictures, in 64ths, and the seconds to its next picture.
pub const Frame = struct {
    handle: *anyopaque,
    width: i32,
    height: i32,
    step: f64,
};

/// The natural size of `node`'s film - HTML's `videoWidth` and
/// `videoHeight`, its pictures' size in pixels, rounded -; null where it
/// has no film with pictures had (`MediaFrameSize`, since 1.66). The
/// element in picture in picture is read as `frameOf` reads it, on any
/// task; another is looked for among the page's players, which the
/// caller keeps other tasks off.
pub fn naturalSize(page: *const Page, node: *const Node) ?[2]u32 {
    const p = playerOf(page, node) orelse return null;
    if (!p.hasFilm()) return null;
    const unit = seam.unit;
    const w: u32 = @intCast(@divTrunc(p.info.width + unit / 2, unit));
    const h: u32 = @intCast(@divTrunc(p.info.height + unit / 2, unit));
    if (w == 0 or h == 0) return null;
    return .{ w, h };
}

fn playerOf(page: *const Page, node: *const Node) ?*const Player {
    if (page.media.pip.load(.acquire)) |p| {
        if (p.node == node) return p;
    }
    for (page.media.list.items()) |p| {
        if (p.node == node) return p;
    }
    return null;
}

/// How often a film in picture in picture that stands is looked at
/// again, in seconds: it may be played or moved on the page meanwhile.
pub const pip_still = 0.25;

/// The film of `node` as the program's window shows it; null where it
/// is not in picture in picture, or is to leave it. Asked on the
/// program's task while the page may be laid out on another: it reads
/// what a player keeps, and changes nothing.
pub fn frameOf(page: *const Page, node: *const Node) ?Frame {
    const p = page.media.pip.load(.acquire) orelse return null;
    if (p.node != node) return null;
    if (!p.pip or p.pip_leave.load(.acquire)) return null;
    const h = p.handle orelse return null;
    return .{ .handle = h, .width = p.info.width, .height = p.info.height, .step = if (p.paused) pip_still else pictureStep(p) / pace(page, p) };
}

/// The program's window of `node` closed, on the program's task: picture
/// in picture left at the page's next frame, the film paused there, as
/// Chrome pauses one whose window's close button is pressed. Whether it
/// was in it.
pub fn askLeave(page: *const Page, node: *const Node) bool {
    const p = page.media.pip.load(.acquire) orelse return false;
    if (p.node != node or !p.pip) return false;
    p.pip_leave.store(true, .release);
    return true;
}

/// Whether `node` is still in the page's tree - in its document, or a
/// shadow tree in it.
fn connected(page: *const Page, node: *const Node) bool {
    var at: *const Node = node;
    while (true) {
        if (at.parent) |up| {
            at = up;
            continue;
        }
        if (at == page.document.node) return true;
        // A shadow root: on to its host.
        if (at.kind != tree.FRAGMENT) return false;
        at = at.host orelse return false;
    }
}

/// Its film or sound given to the program to save (`HPA_Download`): its
/// address read against the page's, and the name Chrome 159 suggests
/// for it (`suggestedName`).
fn download(page: *Page, p: *Player) void {
    const hooks = page.options.media_hooks orelse return;
    const f = hooks.download orelse return;
    if (!downloadable(p)) return;
    var room: [page_mod.most_address]u8 = undefined;
    // A `data:` address is passed as it is, however long; another read
    // against the page's.
    var copy: ?[]u8 = null;
    defer if (copy) |c| page.memory.free(u8, c);
    const address: [:0]const u8 = if (std.ascii.startsWithIgnoreCase(p.address, "data:")) blk: {
        const c = page.memory.alloc(u8, p.address.len + 1) orelse return;
        @memcpy(c[0..p.address.len], p.address);
        c[p.address.len] = 0;
        copy = c;
        break :blk c[0..p.address.len :0];
    } else blk: {
        const fetcher = page.options.fetch orelse return;
        break :blk fetcher.resolve(fetcher.context, p.address, page.base, &room) orelse return;
    };
    var name_room: [name_most + 1]u8 = undefined;
    const name = suggestedName(address, name_room[0..name_most]);
    name_room[name.len] = 0;
    f(hooks.context, address, name_room[0..name.len :0]);
}

/// The longest name suggested for a download.
const name_most = 255;

/// The name Chrome 159 suggests for a film or a sound saved from
/// `address` (net's `GenerateFileName` with no `Content-Disposition`):
/// the last part of its path, its `%` escapes read, without its query
/// and its fragment; where that is empty, its host; a `data:` address's
/// `download`, after it the extension of its type. Characters a file's
/// name cannot hold - `/`, `\`, `:` and the like, controls - are `_`, as
/// Chrome makes them. Written into `out`.
pub fn suggestedName(address: []const u8, out: []u8) []const u8 {
    var n: usize = 0;
    if (std.ascii.startsWithIgnoreCase(address, "data:")) {
        const head = address[5 .. mem.indexOfScalar(u8, address, ',') orelse address.len];
        const mime = mem.trim(u8, head[0 .. mem.indexOfAny(u8, head, ";") orelse head.len], " ");
        n = put(out, n, "download");
        if (extensionOf(mime)) |ext| {
            n = put(out, n, ".");
            n = put(out, n, ext);
        }
        return out[0..n];
    }
    var rest = address;
    if (mem.indexOfAny(u8, rest, "?#")) |end| rest = rest[0..end];
    // Past the scheme and the host.
    var host: []const u8 = "";
    if (mem.indexOf(u8, rest, "://")) |at| {
        const after = rest[at + 3 ..];
        const slash = mem.indexOfScalar(u8, after, '/') orelse after.len;
        host = after[0..slash];
        if (mem.lastIndexOfScalar(u8, host, '@')) |user| host = host[user + 1 ..];
        if (mem.lastIndexOfScalar(u8, host, ':')) |port| if (mem.indexOfScalar(u8, host, ']') == null or port > mem.indexOfScalar(u8, host, ']').?) {
            host = host[0..port];
        };
        rest = after[slash..];
    }
    const last = rest[(if (mem.lastIndexOfScalar(u8, rest, '/')) |s| s + 1 else 0)..];
    var room: [name_most]u8 = undefined;
    const decoded = percentDecoded(last, &room) orelse last;
    const given = mem.trim(u8, decoded, " .");
    const name = if (given.len > 0) given else if (host.len > 0) host else "download";
    for (name) |c| {
        if (n == out.len) break;
        const bad = c < 0x20 or c == 0x7F or mem.indexOfScalar(u8, "/\\:*?\"<>|~", c) != null;
        out[n] = if (bad) '_' else c;
        n += 1;
    }
    return out[0..n];
}

fn put(out: []u8, at: usize, text: []const u8) usize {
    const k = @min(text.len, out.len - at);
    @memcpy(out[at..][0..k], text[0..k]);
    return at + k;
}

/// The extension net's table gives a film's or a sound's type first.
fn extensionOf(mime: []const u8) ?[]const u8 {
    const table = [_][2][]const u8{
        .{ "video/webm", "webm" },     .{ "audio/webm", "webm" },  .{ "video/mp4", "mp4" },  .{ "audio/mp4", "m4a" },
        .{ "audio/x-m4a", "m4a" },     .{ "audio/mpeg", "mp3" },   .{ "audio/mp3", "mp3" },  .{ "audio/ogg", "ogg" },
        .{ "video/ogg", "ogv" },       .{ "application/ogg", "ogx" }, .{ "audio/flac", "flac" }, .{ "audio/wav", "wav" },
        .{ "audio/x-wav", "wav" },     .{ "video/quicktime", "mov" }, .{ "audio/aac", "aac" }, .{ "video/x-matroska", "mkv" },
    };
    for (table) |t| if (std.ascii.eqlIgnoreCase(mime, t[0])) return t[1];
    return null;
}

/// The element's text tracks of captions and subtitles (`<track>`
/// children of `kind` `subtitles`, the default, or `captions`).
pub fn captionCount(p: *const Player) u32 {
    var n: u32 = 0;
    var at = p.node.first;
    while (at) |c| : (at = c.next) {
        if (isCaptions(c)) n += 1;
    }
    return n;
}

fn isCaptions(node: *const Node) bool {
    if (!tree.isHtml(node, .track)) return false;
    const kind = mem.trim(u8, tree.attributeValue(node, "kind") orelse "subtitles", " \t\n\r\x0C");
    return kind.len == 0 or std.ascii.eqlIgnoreCase(kind, "subtitles") or std.ascii.eqlIgnoreCase(kind, "captions");
}

/// The `n`th caption track's `<track>`; null for none.
pub fn captionTrack(p: *const Player, n: u32) ?*const Node {
    var k: u32 = 0;
    var at = p.node.first;
    while (at) |c| : (at = c.next) {
        if (!isCaptions(c)) continue;
        if (k == n) return c;
        k += 1;
    }
    return null;
}

/// A key given to a media element with controls that has the focus, as
/// Chrome's controls take it; whether it took it - the page is then laid
/// out again.
pub fn key(page: *Page, node: *const Node, code: u32) bool {
    const p = page.media.of(node) orelse return false;
    if (!hasControls(node)) return false;
    page.time = page.clockNow();
    const d = p.info.duration;
    const known = p.source == .ready and std.math.isFinite(d);
    switch (code) {
        ' ', sdk_html.HTMLKEY_ENTER => {
            if (p.source == .none) return true;
            play(page, p, p.paused);
        },
        sdk_html.HTMLKEY_LEFT, sdk_html.HTMLKEY_RIGHT => {
            if (!known) return true;
            const step = d / 100;
            seekTo(page, p, p.time + (if (code == sdk_html.HTMLKEY_LEFT) -step else step));
        },
        sdk_html.HTMLKEY_HOME => if (known) seekTo(page, p, 0),
        sdk_html.HTMLKEY_END => if (known) seekTo(page, p, d),
        sdk_html.HTMLKEY_UP, sdk_html.HTMLKEY_DOWN => {
            p.volume = std.math.clamp(p.volume + (if (code == sdk_html.HTMLKEY_UP) @as(f32, 0.05) else -0.05), 0, 1);
            setMuted(page, p, p.muted);
        },
        else => return false,
    }
    show(p, page.time);
    if (!p.paused) p.hide_at = page.time + hide_after;
    return true;
}

/// The pointer over the page moved, over `now` - the element it is over,
/// none - from over `was`: a media element's controls shown again as it
/// moves over it while it plays, hidden as it leaves it (Chrome's
/// pointer handling). Whether any player changed.
pub fn pointer(page: *Page, was: ?*const Node, now: ?*const Node) bool {
    var changed = false;
    for (page.media.list.items()) |p| {
        if (!hasControls(p.node)) continue;
        const over = if (now) |n| holds(p.node, n) else false;
        const before = p.hovered;
        p.hovered = over;
        // Left: no part of its controls under the pointer (`point`).
        if (!over and (p.over != .none or p.over_volume)) {
            p.over = .none;
            p.over_volume = false;
            changed = true;
        }
        if (over) {
            if (!p.paused) {
                if (!p.shown) changed = true;
                show(p, page.time);
                p.hide_at = page.time + hide_after;
            }
        } else if (before and !p.paused and hides(page, p, true)) {
            if (p.shown) changed = true;
            hide(p, page.time);
        }
    }
    _ = was;
    return changed;
}

fn holds(media: *const Node, n: *const Node) bool {
    var at: ?*const Node = n;
    while (at) |a| : (at = a.parent) {
        if (a == media) return true;
    }
    return false;
}

/// The media element with controls `node` is or is in; null for none
/// (since 1.62).
pub fn withControls(node: ?*const Node) ?*const Node {
    var at = node;
    while (at) |a| : (at = a.parent) {
        if (a.kind == tree.ELEMENT and isMedia(a)) return if (hasControls(a)) a else null;
    }
    return null;
}

/// Where a player's content box is drawn now, in 64ths on the page: as
/// it was painted, moved as the boxes it is in are scrolled - the shift
/// in force at its first item in the display list (since 1.62).
fn drawnOrigin(page: *const Page, p: *const Player) [2]i32 {
    var shifts = paint.Shifts{ .viewport = page.viewportRect() };
    for (page.display.items()) |*item| {
        if (shifts.take(item)) continue;
        // The ends of groups and clips are of no box.
        switch (item.kind) {
            .unclip, .ungroup => continue,
            else => {},
        }
        const node = item.box.node orelse continue;
        if (node == p.node) return .{ p.content[0] +| shifts.x, p.content[1] +| shifts.y };
    }
    return .{ p.content[0], p.content[1] };
}

/// A rectangle in a content box, in pixels, as an area of the page in
/// 64ths from `origin`: grown to whole 64ths.
const Area = struct { x0: i32, y0: i32, x1: i32, y1: i32 };

fn areaOf(origin: [2]i32, r: controls.Rect, w: f32, h: f32) ?Area {
    // Cut to the content box: what an open slider pushes past its edge
    // is not drawn.
    const x0 = @max(0, r.x);
    const y0 = @max(0, r.y);
    const x1 = @min(w, r.x + r.width);
    const y1 = @min(h, r.y + r.height);
    if (x1 <= x0 or y1 <= y0) return null;
    const u: f32 = @floatFromInt(seam.unit);
    return .{
        .x0 = origin[0] +| @as(i32, @intFromFloat(@floor(x0 * u))),
        .y0 = origin[1] +| @as(i32, @intFromFloat(@floor(y0 * u))),
        .x1 = origin[0] +| @as(i32, @intFromFloat(@ceil(x1 * u))),
        .y1 = origin[1] +| @as(i32, @intFromFloat(@ceil(y1 * u))),
    };
}

/// A rectangle in a content box, in pixels, as an area of the page in
/// 64ths from `origin`, wherever it is.
fn areaIn(origin: [2]i32, r: controls.Rect) ?Area {
    if (r.width <= 0 or r.height <= 0) return null;
    const u: f32 = @floatFromInt(seam.unit);
    return .{
        .x0 = origin[0] +| @as(i32, @intFromFloat(@floor(r.x * u))),
        .y0 = origin[1] +| @as(i32, @intFromFloat(@floor(r.y * u))),
        .x1 = origin[0] +| @as(i32, @intFromFloat(@ceil((r.x + r.width) * u))),
        .y1 = origin[1] +| @as(i32, @intFromFloat(@ceil((r.y + r.height) * u))),
    };
}

/// Where row `row` of the menu open is seen, in the content box: cut to
/// the menu.
pub fn rowRect(open: Open, row: u32) controls.Rect {
    const m = open.menu;
    const top = @max(m.y, m.y + open.rows.top(row) - m.scroll);
    const bottom = @min(m.y + m.height, m.y + open.rows.top(row) + open.rows.height(row) - m.scroll);
    return .{ .x = m.x, .y = top, .width = m.rowsWidth(), .height = @max(0, bottom - top) };
}

fn joinArea(a: ?Area, b: ?Area) ?Area {
    const x = a orelse return b;
    const y = b orelse return a;
    return .{ .x0 = @min(x.x0, y.x0), .y0 = @min(x.y0, y.y0), .x1 = @max(x.x1, y.x1), .y1 = @max(x.y1, y.y1) };
}

fn joinRect(a: ?controls.Rect, b: ?controls.Rect) ?controls.Rect {
    const x = a orelse return b;
    const y = b orelse return a;
    const x0 = @min(x.x, y.x);
    const y0 = @min(x.y, y.y);
    return .{ .x = x0, .y = y0, .width = @max(x.x + x.width, y.x + y.width) - x0, .height = @max(x.y + x.height, y.y + y.height) - y0 };
}

/// Where two layouts of the controls differ: each part placed otherwise,
/// where it was and is; the length's text cut or whole.
fn movedParts(a: controls.Bar, b: controls.Bar) ?controls.Rect {
    var out: ?controls.Rect = null;
    inline for (.{ "play", "current", "duration", "mute", "fullscreen", "overflow", "timeline", "track", "volume_area" }) |name| {
        const ra = @field(a, name);
        const rb = @field(b, name);
        if (!std.meta.eql(ra, rb)) out = joinRect(out, joinRect(ra, rb));
    }
    if (a.duration_cut != b.duration_cut) out = joinRect(out, joinRect(a.duration, b.duration));
    return out;
}

/// What a player's look under the pointer is made of, kept to be
/// compared.
const Pointed = struct {
    over: controls.Part,
    open: bool,
    menu_row: u32,
};

/// The part of its controls a player's pointer is over at (`lx`,
/// `ly`) in its content box `w` by `h`: its volume slider opened or
/// closed by it first, then the part found where the parts are then;
/// over its menu, none of them, but the row of a list of captions.
fn aim(p: *Player, lx: f32, ly: f32, w: f32, h: f32) void {
    if (openOf(p, w, h)) |open| {
        const m = open.menu;
        if (m.holds(lx, ly)) {
            p.over = .none;
            p.over_volume = false;
            // The menu's own rows keep the focus where it is; a list's
            // row under the pointer takes it (since 1.64: the list of
            // speeds', and the Caption settings row).
            // Still: in the pixel pressed - a press is told at a pixel's
            // corner (`ActivateNode`), the pointer at its middle
            // (`PointPage`).
            const still = if (p.menu_press) |at| @abs(at[0] - lx) < 1 and @abs(at[1] - ly) < 1 else false;
            if (!still) p.menu_press = null;
            if (p.menu != .main and !still and !m.onBar(lx, ly)) if (open.rows.at(ly - m.y + m.scroll)) |row| {
                if (row != p.menu_row) p.menu_keyed = false;
                p.menu_row = row;
            };
            return;
        }
    }
    var lk = p.look(w, h);
    var b = controls.layout(lk, p.widths[0], p.widths[1]);
    p.over_volume = if (b.volume_area) |a| a.holds(lx, ly) else false;
    const now = p.look(w, h);
    if (now.open != lk.open) {
        lk = now;
        b = controls.layout(lk, p.widths[0], p.widths[1]);
        p.over_volume = if (b.volume_area) |a| a.holds(lx, ly) else false;
    }
    p.over = controls.partAt(b, lk, lx, ly);
}

/// The pointer at (`x`, `y`), in 64ths on the page, over the media
/// element `over` - the one with controls the page's hit finds there;
/// none for none, or the pointer gone from the page -: the part of each
/// player's controls under it (`Player.over`), its volume slider opened
/// or closed by that, the row of its list of captions under it (since
/// 1.62). Where on the page, in 64ths as drawn now, what is drawn
/// changed: the parts whose look or place changed, where they were and
/// are - a button's circle, a thumb, the row of parts the slider pushes
/// -; null where nothing drawn changed. A player whose controls are
/// hidden keeps what is under the pointer for when they show.
pub fn point(page: *Page, over: ?*const Node, x: i32, y: i32) ?page_mod.Rect {
    var out: ?Area = null;
    const unit: f32 = @floatFromInt(seam.unit);
    for (page.media.list.items()) |p| {
        if (!hasControls(p.node)) continue;
        const w = @as(f32, @floatFromInt(p.content[2])) / unit;
        const h = @as(f32, @floatFromInt(p.content[3])) / unit;
        // The focus left: no press within the slider's room holds it.
        if (p.volume_held) if (p.focus) |f| if (f.* != p.node) {
            p.volume_held = false;
        };
        const was_look = p.look(w, h);
        const was_bar = controls.layout(was_look, p.widths[0], p.widths[1]);
        const was = Pointed{ .over = p.over, .open = was_look.open, .menu_row = p.menu_row };
        const origin = drawnOrigin(page, p);
        // Its menu where it reaches out of the box - a sound's, above its
        // bar - is its own wherever it is drawn (since 1.66).
        if ((over == p.node or onMenu(page, p, x, y)) and w > 0 and h > 0) {
            aim(p, @as(f32, @floatFromInt(x -| origin[0])) / unit, @as(f32, @floatFromInt(y -| origin[1])) / unit, w, h);
        } else {
            p.over = .none;
            p.over_volume = false;
        }
        const now_look = p.look(w, h);
        const now_bar = controls.layout(now_look, p.widths[0], p.widths[1]);
        const now = Pointed{ .over = p.over, .open = now_look.open, .menu_row = p.menu_row };
        if (std.meta.eql(was, now)) continue;
        // Hidden: nothing of it drawn changed.
        if (p.opacity(page.time)[1] <= 0) continue;
        var area = movedParts(was_bar, now_bar);
        if (was.over != now.over or was.open != now.open) {
            area = joinRect(area, controls.hoverArea(was_bar, was_look, was.over));
            area = joinRect(area, controls.hoverArea(now_bar, now_look, now.over));
        }
        if (area) |a| out = joinArea(out, areaOf(origin, a, w, h));
        // A list's rows marked and no longer: drawn where they are, the
        // menu not held to the box.
        if (was.menu_row != now.menu_row and p.menu != .closed and p.menu != .main) if (openOf(p, w, h)) |open| {
            for ([2]u32{ was.menu_row, now.menu_row }) |row| {
                if (row >= open.rows.count) continue;
                out = joinArea(out, areaIn(origin, rowRect(open, row)));
            }
        };
    }
    const a = out orelse return null;
    return .{ .x = a.x0, .y = a.y0, .width = a.x1 - a.x0, .height = a.y1 - a.y0 };
}

/// The element whose open menu is drawn at (`x`, `y`), in 64ths as
/// drawn now (since 1.66): Chrome's menu is its controls' own, over the
/// page, so a press on it is the element's wherever it is - a sound's
/// opens above its bar, out of its box -, as is the pointer over it.
pub fn menuAt(page: *const Page, x: i32, y: i32) ?*const Node {
    for (page.media.list.items()) |p| {
        if (hasControls(p.node) and onMenu(page, p, x, y)) return p.node;
    }
    return null;
}

fn onMenu(page: *const Page, p: *const Player, x: i32, y: i32) bool {
    if (p.menu == .closed) return false;
    const unit: f32 = @floatFromInt(seam.unit);
    const w = @as(f32, @floatFromInt(p.content[2])) / unit;
    const h = @as(f32, @floatFromInt(p.content[3])) / unit;
    if (w <= 0 or h <= 0) return false;
    const open = openOf(p, w, h) orelse return false;
    const origin = drawnOrigin(page, p);
    return open.menu.holds(@as(f32, @floatFromInt(x -| origin[0])) / unit, @as(f32, @floatFromInt(y -| origin[1])) / unit);
}

/// Whether `node`'s menu is open (since 1.66).
pub fn menuOpen(page: *const Page, node: *const Node) bool {
    const p = page.media.of(node) orelse return false;
    return p.menu != .closed;
}

/// The open menus closed but `keep`'s (since 1.66): a press elsewhere on
/// the page closes them, as Chrome's controls close theirs on a click
/// outside. Whether one was.
pub fn dismissMenus(page: *Page, keep: ?*const Node) bool {
    var closed = false;
    for (page.media.list.items()) |p| {
        if (p.menu == .closed or p.node == keep) continue;
        p.menu = .closed;
        closed = true;
    }
    return closed;
}

/// Whether its controls may be hidden now, as Chrome's
/// `ShouldHideMediaControls` judges: never for a sound, a film with no
/// pictures, or one paused; not with its menu open; not where the
/// pointer is over it or it has the focus, but where `ignore` says to
/// pass those by.
fn hides(page: *const Page, p: *const Player, ignore: bool) bool {
    if (p.audio or p.paused or !p.hasFilm()) return false;
    if (p.menu != .closed) return false;
    if (ignore) return true;
    if (p.hovered) return false;
    if (page.user.focus == p.node) return false;
    return true;
}

// --- the page's time -------------------------------------------------------------------

/// What a tick found.
pub const Tick = struct {
    /// Microseconds until the next is due; 0 for none.
    next: u64 = 0,
    /// A film ended: the page is to be laid out again, its states with
    /// it.
    relay: bool = false,
    /// Its controls changed: the elements' boxes are to be painted
    /// again.
    repaint: bool = false,
    /// A film put up a new picture.
    pictures: bool = false,
};

/// Each player at the page's time: where its film is, what changed of
/// what is drawn, and when the next is due.
pub fn tick(page: *Page) Tick {
    var out = Tick{};
    const now = page.time;
    var next: f64 = std.math.inf(f64);
    for (page.media.list.items()) |p| {
        p.seeking = false;
        // Picture in picture (since 1.65): left as the program closed its
        // window - the film paused, as Chrome pauses it - or as the
        // element left the tree - the program told -; while it is in it,
        // looked at again now and then, for the program's window to be
        // closed meanwhile.
        if (p.pip) {
            if (p.pip_leave.swap(false, .acq_rel)) {
                leave(page, p, false);
                if (!p.paused) play(page, p, false);
                out.relay = true;
            } else if (!connected(page, p.node)) {
                leave(page, p, true);
                out.relay = true;
            } else next = @min(next, pip_still);
        }
        if (page.options.media) |s| if (p.handle) |h| {
            const st = s.state(h);
            if (st.pictures != p.pictures) {
                p.pictures = st.pictures;
                out.pictures = true;
                // The picture of the place moved to is up: the count
                // starts again with it.
                if (st.pictures > 0) p.picture_until = -std.math.inf(f64);
            }
            if (std.math.isFinite(p.picture_until)) {
                if (now >= p.picture_until) {
                    p.picture_until = -std.math.inf(f64);
                    out.pictures = true;
                } else if (p.paused) next = @min(next, pictureStep(p));
            }
            p.time = st.time;
            if (!p.paused and !st.playing and (st.ended or (std.math.isFinite(p.info.duration) and st.time >= p.info.duration))) {
                // Ended (HTML's §4.8.11.8): paused at its end.
                p.ended = true;
                p.paused = true;
                show(p, now);
                p.hide_at = std.math.inf(f64);
                out.relay = true;
            }
            // Played to its media fragment's end: paused there, the
            // first time (Chrome's `PlaybackProgressTimerFired`).
            if (!p.paused and p.time >= p.fragment_end) {
                p.fragment_end = std.math.inf(f64);
                play(page, p, false);
                out.relay = true;
            }
            if (!p.paused and std.math.isFinite(p.fragment_end)) next = @min(next, @max(0.001, (p.fragment_end - p.time) / pace(page, p)));
        };
        if (!hasControls(p.node)) {
            if (!p.paused and p.hasFilm()) next = @min(next, pictureStep(p) / pace(page, p));
            continue;
        }
        // Its controls hidden once the pointer rested on it long enough,
        // or at once where it is neither under the pointer nor focused.
        if (!p.paused and p.shown and hides(page, p, false)) {
            hide(p, now);
            out.repaint = true;
        } else if (!p.paused and p.shown and now >= p.hide_at and hides(page, p, true)) {
            hide(p, now);
            out.repaint = true;
        }
        if (p.fading(now)) {
            out.repaint = true;
            next = @min(next, 1.0 / 60.0);
        }
        // A new second on its time display.
        const second: i64 = @intFromFloat(@floor(@max(0, @min(p.time, 3.6e9))));
        if (second != p.drawn_second) out.repaint = true;
        if (!p.paused) {
            // Its film's next picture and its next second come at its
            // rate (since 1.66).
            if (p.hasFilm()) next = @min(next, pictureStep(p) / pace(page, p));
            next = @min(next, @max(0.001, (@as(f64, @floatFromInt(second + 1)) - p.time) / pace(page, p)));
            if (p.shown and std.math.isFinite(p.hide_at)) next = @min(next, @max(0.001, p.hide_at - now));
        }
        // Row 21 W4: cue changes - the next cue's start or end after
        // `p.time` (`p.cue_due`), the video's box painted again as its
        // time passes it.
        if (p.time >= p.cue_due) out.repaint = true;
        if (!p.paused and std.math.isFinite(p.cue_due) and p.cue_due > p.time) next = @min(next, (p.cue_due - p.time) / pace(page, p));
    }
    if (std.math.isFinite(next)) out.next = @intFromFloat(@max(1000, next * 1e6));
    return out;
}

/// The time to a film's next picture: its rate where it says, else a
/// thirtieth of a second.
fn pictureStep(p: *const Player) f64 {
    return if (p.info.rate > 0) 1 / p.info.rate else 1.0 / 30.0;
}

/// Where the items of the media elements whose controls or film changed
/// are drawn, as the viewport is now, in pixels; null for nowhere.
pub fn drawnArea(page: *const Page, films_only: bool) ?damage_mod.Span {
    var shifts = paint.Shifts{ .viewport = page.viewportRect() };
    var span: ?damage_mod.Span = null;
    for (page.display.items()) |*item| {
        if (shifts.take(item)) continue;
        // The ends of groups and clips are of no box.
        switch (item.kind) {
            .unclip, .ungroup, .unshift => continue,
            else => {},
        }
        if (films_only and item.kind != .film) continue;
        const node = item.box.node orelse continue;
        if (!isMedia(node)) continue;
        if (item.width <= 0 or item.height <= 0) continue;
        const u = seam.unit;
        const x = item.x +| shifts.x;
        const y = item.y +| shifts.y;
        const s = damage_mod.Span{ @divFloor(x, u), @divFloor(y, u), @divFloor(x +| item.width +| u - 1, u), @divFloor(y +| item.height +| u - 1, u) };
        span = if (span) |a| .{ @min(a[0], s[0]), @min(a[1], s[1]), @max(a[2], s[2]), @max(a[3], s[3]) } else s;
    }
    return span;
}

test "ease is CSS's" {
    try std.testing.expectApproxEqAbs(@as(f64, 0), ease(0), 1e-6);
    try std.testing.expectApproxEqAbs(@as(f64, 1), ease(1), 1e-6);
    // ease(0.5) is about 0.8024.
    try std.testing.expectApproxEqAbs(@as(f64, 0.8024), ease(0.5), 1e-3);
}

test "playable types" {
    try std.testing.expect(playable("video/webm; codecs=\"vp8, vorbis\""));
    try std.testing.expect(playable("audio/mpeg"));
    try std.testing.expect(!playable("video/x-unknown"));
}
