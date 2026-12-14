// SPDX-License-Identifier: MIT
//! A `<video>`'s and an `<audio>`'s controls (`controls`), laid out as
//! Chrome 158 lays out its own (row 21, since html.library 1.58): where
//! each part is in the element's content box, which of them it has room
//! for, what the time display says, and which part a point is on. What
//! they look like is painted from this (`paint.zig`'s `mediaControls`),
//! their icons Chromium's Material ones (`icons`).
//!
//! **A video's** (Chrome's `sizing-small`; all widths): a button panel
//! 48 pixels high, 72 above the bottom, over the bottom 112 pixels of a
//! black gradient - the play button at the left, the time played and
//! the length after it (`0:00 / 0:05`), the mute, full screen and more
//! buttons at the right, each 48 square, its icon 20 square in the
//! middle -; under it the timeline, 24 high, its track 4 high at its
//! top, 16 in from each side. Where the box is less than 72 high the
//! timeline goes first (48 to 71: the panel alone, 24 to 47: the
//! timeline alone, less: neither). Across, as Chrome's
//! `UpdateOverflowMenuWanted` decides it: 26 pixels kept, the play, the
//! mute and the full screen buttons, the time played and the length
//! given room in that order while each fits - a button 48, a time as
//! Chrome estimates it, 8 a digit and 3 a colon, the length 9 more -,
//! the more button's 48 kept after the last, which goes where it is not.
//!
//! **An audio's**: a pill as high as the box but 54 at most, at its
//! bottom, its ends round, 10 pixels in at each end; the play button,
//! the times, the timeline taking what is left, the mute and the more
//! buttons, each 32 square, all in a line across its middle; 20 kept,
//! the buttons counted 48 but the more button 32.
//!
//! What is shown with no film to play: the play button and the time
//! played; the length only once the film is had; the buttons that do
//! nothing at 30% (Chrome's disabled ones).
//!
//! **Under the pointer** (`Look.hover`, since 1.62; Chrome 159's): a
//! button that does something has a circle behind its icon - a video's
//! 36 across in the middle of its 48, rgba(32, 33, 36, 0.71); an
//! audio's its whole 32, rgba(32, 33, 36, 0.06) -; the timeline shows
//! its thumb, 12 across, where the film is; the mute button of a film
//! with sound opens its volume slider at its left (`Look.open`): a pill
//! as dark under both, the slider 52 wide 16 in from the pill's left
//! end - its track 4 high, the volume over it -, its thumb shown while
//! the pointer is on the slider. A video's open slider takes its room
//! from the gap in the middle of the row, then from the length, wrapped
//! to its last line (`0:10` without its `/ `) and no narrower than that,
//! then pushes the parts at its right past the box's edge, as Chrome's
//! row of flex items does; an audio's takes its room from the timeline.

const std = @import("std");
const css = @import("sdk").css;

/// What the controls are of, and as it is.
pub const Look = struct {
    audio: bool = false,
    /// The element's content box, in pixels.
    width: f32,
    height: f32,
    source: Source = .none,
    /// The film has sound: the mute button does something.
    sound: bool = false,
    playing: bool = false,
    muted: bool = false,
    /// Where it is and how long it is, in seconds; NaN for not known.
    time: f64 = 0,
    duration: f64 = std.math.nan(f64),
    /// Its volume as the slider shows it, 0 to 1: 0 where it is muted
    /// (since 1.62).
    volume: f32 = 1,
    /// The volume slider open beside the mute button (since 1.62).
    open: bool = false,
    /// The part under the pointer, drawn as Chrome draws it hovered
    /// (since 1.62).
    hover: Part = .none,
    /// The length's own text's width - `0:10`, without its `/ ` -,
    /// what an open slider squeezes it to at the least (since 1.62).
    length_width: f32 = 0,
    /// A video's full screen button wanted: not where its `controlslist`
    /// says `nofullscreen` (since 1.64).
    fullscreen: bool = true,
};

/// What an element has to play.
pub const Source = enum {
    /// Nothing it names can be had (Chrome's `state-no-source`).
    none,
    /// One it names, not had yet: `preload="none"`, or no seam.
    named,
    /// One had, its length known.
    ready,
};

/// A part of the controls; `volume` the volume slider, open (since
/// 1.62).
pub const Part = enum(u8) { none, play, timeline, mute, fullscreen, overflow, picture, volume };

/// A rectangle in the content box, in pixels.
pub const Rect = struct {
    x: f32 = 0,
    y: f32 = 0,
    width: f32 = 0,
    height: f32 = 0,

    pub fn holds(r: Rect, x: f32, y: f32) bool {
        return x >= r.x and y >= r.y and x < r.x + r.width and y < r.y + r.height;
    }
};

/// Where each part is, in the content box; null for one not shown.
pub const Bar = struct {
    /// A video's gradient: the bottom 112 pixels (all of a box less
    /// high).
    gradient: ?Rect = null,
    /// An audio's pill.
    pill: ?Rect = null,
    play: ?Rect = null,
    /// The time played's text box, and the length's (`/ 0:05`).
    current: ?Rect = null,
    duration: ?Rect = null,
    mute: ?Rect = null,
    fullscreen: ?Rect = null,
    overflow: ?Rect = null,
    /// The timeline's box - pressed anywhere in it -, and its track.
    timeline: ?Rect = null,
    track: ?Rect = null,
    /// The text's baseline, from the top of the content box.
    baseline: f32 = 0,
    /// What keeps the volume slider open under the pointer: the mute
    /// button, and with the slider open the pill under both and the
    /// room at its left (since 1.62).
    volume_area: ?Rect = null,
    /// The volume slider, open: the pill drawn under it and the mute
    /// button, its box - pressed anywhere in it -, and its track.
    volume_ground: ?Rect = null,
    volume: ?Rect = null,
    volume_track: ?Rect = null,
    /// The length's text wrapped, its last line - `0:10` - alone shown:
    /// an open slider left it less room than its whole.
    duration_cut: bool = false,
};

/// The video panel's height and the timeline's, as Chrome's
/// `sizing-small` has them.
pub const panel_height: f32 = 48;
pub const timeline_height: f32 = 24;
/// What a video's cues are lifted by where its controls are shown.
pub const lift: f32 = panel_height + timeline_height;
/// The gradient's height.
pub const gradient_height: f32 = 112;
/// An audio's pill at its highest.
pub const pill_height: f32 = 54;
/// The mute button's room with its volume slider open: a video's 48
/// and an audio's 32, each with the slider's 52 and 16 at its left.
pub const volume_room_video: f32 = 116;
pub const volume_room_audio: f32 = 100;
/// The volume slider's width, and the thumb's of it and the timeline.
pub const slider_width: f32 = 52;
pub const thumb_size: f32 = 12;
/// How far an audio's thumb's glow - a box shadow 10 pixels blurred -
/// reaches past it, drawn.
pub const glow_reach: f32 = 16;

/// The text's size (Chrome's 14px Roboto, here the system's sans-serif)
/// and the menu's.
pub const time_size: f32 = 14;
pub const menu_size: f32 = 12;

const sans = [_]css.Family{.{ .name = "sans-serif", .generic = .sans_serif }};
/// The fonts the controls are written in: their faces are kept by these
/// addresses (`flow.Layout.face`).
pub const time_font = css.Font{ .families = &sans, .family_count = 1, .size = time_size };
pub const menu_font = css.Font{ .families = &sans, .family_count = 1, .size = menu_size };

/// What a video in picture in picture says over its box (since 1.65),
/// Chrome 159's interstitial message.
pub const pip_message = "Playing in picture-in-picture";

/// How the message is set (Chrome 159's `sizing-small`, `-medium` and
/// `-large`, by the box's width): its font, the margin at its sides and
/// above it, and its lines' height.
pub const PipMessage = struct { font: *const css.Font, margin: [2]f32, line: f32 };

const pip_small_font = css.Font{ .families = &sans, .family_count = 1, .size = 14 };
const pip_medium_font = css.Font{ .families = &sans, .family_count = 1, .size = 24 };
const pip_large_font = css.Font{ .families = &sans, .family_count = 1, .size = 40 };

/// The message's look in a content box `width` pixels wide: 14px on
/// 20px lines 16 in and 8 down below 741; 24 on 28, 64 in and 32 down
/// below 1441; 40 on 47, 96 in and 64 down from there.
pub fn pipMessage(width: f32) PipMessage {
    if (width < 741) return .{ .font = &pip_small_font, .margin = .{ 16, 8 }, .line = 20 };
    if (width < 1441) return .{ .font = &pip_medium_font, .margin = .{ 64, 32 }, .line = 28 };
    return .{ .font = &pip_large_font, .margin = .{ 96, 64 }, .line = 47 };
}

/// A time as Chrome writes it (`FormatTime`): `m:ss`, `mm:ss`, then
/// `h:mm:ss`; whole seconds, cut down; 0 for one not known.
pub fn formatTime(seconds: f64, out: []u8) []const u8 {
    const t = if (std.math.isFinite(seconds)) seconds else 0;
    const whole: u64 = @intFromFloat(@min(@abs(t), 3.6e9));
    const s = whole % 60;
    const m = (whole / 60) % 60;
    const h = whole / 3600;
    const sign: []const u8 = if (t <= -1) "-" else "";
    if (h > 0) return std.fmt.bufPrint(out, "{s}{d}:{d:0>2}:{d:0>2}", .{ sign, h, m, s }) catch out[0..0];
    return std.fmt.bufPrint(out, "{s}{d}:{d:0>2}", .{ sign, m, s }) catch out[0..0];
}

/// A time's width as Chrome estimates it where it is not laid out: 8
/// a digit, 3 a colon.
fn estimate(seconds: f64) f32 {
    var room: [24]u8 = undefined;
    const text = formatTime(seconds, &room);
    const colons: usize = if (text.len > 5) 2 else 1;
    return @floatFromInt(3 * colons + 8 * (text.len - colons));
}

/// Whether the length is shown: an audio's always, a video's once its
/// film is had.
pub fn showsDuration(look: Look) bool {
    return look.audio or look.source == .ready;
}

/// Whether the mute button does something.
pub fn muteEnabled(look: Look) bool {
    return look.source == .ready and look.sound;
}

/// Where the parts go, with the time played's text `current_width`
/// pixels wide and the length's `duration_width`, as measured.
pub fn layout(look: Look, current_width: f32, duration_width: f32) Bar {
    return if (look.audio) audioBar(look, current_width, duration_width) else videoBar(look, current_width, duration_width);
}

const Row = struct {
    play: bool = false,
    mute: bool = false,
    fullscreen: bool = false,
    current: bool = false,
    duration: bool = false,
};

/// Which of the row's parts have room in `room` pixels (Chrome's
/// `UpdateOverflowMenuWanted`): each in turn while it fits, the more
/// button's room kept after the last, which is hidden where it is not.
fn fit(look: Look, room: f32, button: f32, more: f32) Row {
    var left = room;
    var row = Row{};
    const Slot = struct { on: *bool, width: f32, wanted: bool };
    const slots = [_]Slot{
        .{ .on = &row.play, .width = button, .wanted = true },
        .{ .on = &row.mute, .width = button, .wanted = true },
        .{ .on = &row.fullscreen, .width = button, .wanted = !look.audio and look.fullscreen },
        .{ .on = &row.current, .width = estimate(look.time), .wanted = true },
        .{ .on = &row.duration, .width = 9 + estimate(look.duration), .wanted = showsDuration(look) },
    };
    var last: ?*bool = null;
    for (slots) |s| {
        if (!s.wanted) continue;
        if (left - s.width < 0) break;
        left -= s.width;
        s.on.* = true;
        last = s.on;
    }
    // The more button is always wanted: Chrome puts the playback speed
    // in its menu whatever else is there.
    if (left < more) if (last) |l| {
        l.* = false;
    };
    return row;
}

fn videoBar(look: Look, current_width: f32, duration_width: f32) Bar {
    var bar = Bar{};
    const w = look.width;
    const h = look.height;
    if (w <= 0 or h <= 0) return bar;
    bar.gradient = .{ .x = 0, .y = @max(0, h - gradient_height), .width = w, .height = @min(h, gradient_height) };
    // The panel first, then the timeline, where each fits.
    const panel = h >= panel_height;
    const timeline = h - (if (panel) panel_height else 0) >= timeline_height;
    if (timeline) {
        const ty = h - timeline_height;
        bar.timeline = .{ .x = 0, .y = ty, .width = w, .height = timeline_height };
        bar.track = .{ .x = 16, .y = ty, .width = @max(0, w - 32), .height = 4 };
    }
    if (!panel) return bar;
    const py = h - (if (timeline) timeline_height else 0) - panel_height;
    const row = fit(look, w - 26, 48, 48);
    // From the left: the play button, then the times (16 in where the
    // play button is not there).
    var x: f32 = 16;
    if (row.play) {
        bar.play = .{ .x = 0, .y = py, .width = 48, .height = 48 };
        x = 48;
    }
    if (row.current) {
        bar.current = .{ .x = x, .y = py, .width = current_width, .height = 48 };
        x += current_width;
        if (row.duration) {
            bar.duration = .{ .x = x + 4, .y = py, .width = duration_width, .height = 48 };
            x += 4 + duration_width;
        }
    }
    // At the right: the mute button - with its volume slider at its
    // left where that is open -, full screen, more.
    const open = look.open and row.mute;
    const volume_width: f32 = if (open) volume_room_video else 48;
    var r = w - 48 - (if (row.fullscreen) @as(f32, 48) else 0) - (if (row.mute) volume_width else 0);
    if (open) {
        // The open slider's room taken from the gap, then from the
        // length - wrapped to its last line, no narrower than that -,
        // then the parts at its right pushed past the box's edge.
        if (bar.duration) |*d| if (r < d.x + d.width) {
            const cut = @max(look.length_width, r - d.x);
            if (cut < d.width) {
                d.width = cut;
                bar.duration_cut = true;
            }
            x = d.x + d.width;
        };
        r = @max(r, x);
        bar.volume_area = .{ .x = r, .y = py, .width = volume_width, .height = 48 };
        bar.volume_ground = .{ .x = r, .y = py + 6, .width = volume_width - 4, .height = 36 };
        bar.volume = .{ .x = r + 16, .y = py, .width = slider_width, .height = 48 };
        bar.volume_track = .{ .x = r + 16, .y = py + 22, .width = slider_width, .height = 4 };
        bar.mute = .{ .x = r + 16 + slider_width, .y = py, .width = 48, .height = 48 };
        r += volume_width;
    } else if (row.mute) {
        bar.mute = .{ .x = r, .y = py, .width = 48, .height = 48 };
        bar.volume_area = bar.mute;
        r += 48;
    }
    if (row.fullscreen) {
        bar.fullscreen = .{ .x = r, .y = py, .width = 48, .height = 48 };
        r += 48;
    }
    bar.overflow = .{ .x = r, .y = py, .width = 48, .height = 48 };
    bar.baseline = py;
    return bar;
}

fn audioBar(look: Look, current_width: f32, duration_width: f32) Bar {
    var bar = Bar{};
    const w = look.width;
    const h = look.height;
    if (w <= 0 or h <= 0) return bar;
    const ph = @min(h, pill_height);
    const top = h - ph;
    bar.pill = .{ .x = 0, .y = top, .width = w, .height = ph };
    const by = top + (ph - 32) / 2;
    const row = fit(look, w - 20, 48, 32);
    var x: f32 = 10;
    if (row.play) {
        bar.play = .{ .x = 10, .y = by, .width = 32, .height = 32 };
        x = 42;
    }
    if (row.current) {
        x += 5;
        bar.current = .{ .x = x, .y = top + (ph - 16) / 2, .width = current_width, .height = 16 };
        x += current_width;
        if (row.duration) {
            bar.duration = .{ .x = x + 4, .y = top + (ph - 16) / 2, .width = duration_width, .height = 16 };
            x += 4 + duration_width;
        }
    }
    var r = w - 10;
    bar.overflow = .{ .x = r - 32, .y = by, .width = 32, .height = 32 };
    r -= 32;
    const open = look.open and row.mute;
    if (open) {
        r -= volume_room_audio;
    } else if (row.mute) {
        bar.mute = .{ .x = r - 32, .y = by, .width = 32, .height = 32 };
        bar.volume_area = bar.mute;
        r -= 32;
    }
    // The timeline takes what is left, 32 at least, its track 16 in
    // from each side.
    const tw = @max(32, r - x);
    bar.timeline = .{ .x = x, .y = by, .width = tw, .height = 32 };
    bar.track = .{ .x = x + 16, .y = top + (ph - 4) / 2, .width = @max(0, tw - 32), .height = 4 };
    bar.baseline = top + (ph - 16) / 2;
    if (open) {
        // The open slider after the timeline, its room taken from it;
        // where the timeline has no more to give, it and more pushed
        // past the box's edge.
        const v = x + tw;
        bar.volume_area = .{ .x = v, .y = by, .width = volume_room_audio, .height = 32 };
        bar.volume_ground = bar.volume_area;
        bar.volume = .{ .x = v + 16, .y = by, .width = slider_width, .height = 32 };
        bar.volume_track = .{ .x = v + 16, .y = top + (ph - 4) / 2, .width = slider_width, .height = 4 };
        bar.mute = .{ .x = v + 16 + slider_width, .y = by, .width = 32, .height = 32 };
        bar.overflow.?.x = @max(bar.overflow.?.x, v + volume_room_audio);
    }
    return bar;
}

/// The part at (`x`, `y`) in the content box; `picture` elsewhere in a
/// video's box, `none` elsewhere in an audio's.
pub fn partAt(bar: Bar, look: Look, x: f32, y: f32) Part {
    const parts = [_]struct { r: ?Rect, part: Part }{
        .{ .r = bar.play, .part = .play },
        .{ .r = bar.mute, .part = .mute },
        .{ .r = bar.volume, .part = .volume },
        .{ .r = bar.fullscreen, .part = .fullscreen },
        .{ .r = bar.overflow, .part = .overflow },
        .{ .r = bar.timeline, .part = .timeline },
    };
    for (parts) |p| if (p.r) |r| if (r.holds(x, y)) return p.part;
    if (look.audio) return .none;
    return if (x >= 0 and y >= 0 and x < look.width and y < look.height) .picture else .none;
}

/// How far along its track a press at `x` puts the timeline, 0 to 1:
/// the thumb's middle, 12 wide, under the point.
pub fn shareAt(bar: Bar, x: f32) f64 {
    return along(bar.track orelse return 0, x);
}

/// The volume a press at `x` on the open volume slider sets, 0 to 1:
/// the thumb's middle under the point, as on the timeline (since 1.62).
pub fn volumeAt(bar: Bar, x: f32) f32 {
    return @floatCast(along(bar.volume_track orelse return 0, x));
}

fn along(t: Rect, x: f32) f64 {
    const span = t.width - thumb_size;
    if (span <= 0) return 0;
    return std.math.clamp((x - t.x - thumb_size / 2) / span, 0, 1);
}

/// A thumb 12 across on track `t`, `share` along it, in the middle of
/// its height.
pub fn thumbOn(t: Rect, share: f64) Rect {
    const s: f32 = @floatCast(std.math.clamp(share, 0, 1));
    return .{ .x = t.x + s * @max(0, t.width - thumb_size), .y = t.y + t.height / 2 - thumb_size / 2, .width = thumb_size, .height = thumb_size };
}

/// Where the timeline's thumb is: as far along as the film; null where
/// it has none to show - no film had, its length not known.
pub fn timelineThumb(bar: Bar, look: Look) ?Rect {
    const t = bar.track orelse return null;
    if (look.source != .ready or !std.math.isFinite(look.duration) or look.duration <= 0) return null;
    return thumbOn(t, look.time / look.duration);
}

/// Where the volume slider's thumb is: as far along as the volume.
pub fn volumeThumb(bar: Bar, look: Look) ?Rect {
    return thumbOn(bar.volume_track orelse return null, look.volume);
}

/// Whether `part` does something now, and is drawn hovered as Chrome
/// draws it: the play and more buttons with something to play, full
/// screen with a film had, the mute button and the slider with sound.
pub fn enabled(look: Look, part: Part) bool {
    return switch (part) {
        .play, .overflow => look.source != .none,
        .fullscreen => look.source == .ready,
        .mute, .volume => muteEnabled(look),
        .timeline => look.source == .ready and std.math.isFinite(look.duration) and look.duration > 0,
        .none, .picture => false,
    };
}

/// What is drawn otherwise while `part` is under the pointer, in the
/// content box: a button's circle, a thumb - an audio's with its glow
/// -; null for nothing. The volume slider's opening is a change of
/// where the parts are, not of this.
pub fn hoverArea(bar: Bar, look: Look, part: Part) ?Rect {
    if (!enabled(look, part)) return null;
    const glow: f32 = if (look.audio) glow_reach else 0;
    const r = switch (part) {
        .play => bar.play,
        .fullscreen => bar.fullscreen,
        .overflow => bar.overflow,
        .timeline => timelineThumb(bar, look),
        .volume => volumeThumb(bar, look),
        else => null,
    } orelse return null;
    const grow: f32 = if (part == .timeline or part == .volume) glow else 0;
    return .{ .x = r.x - grow, .y = r.y - grow, .width = r.width + 2 * grow, .height = r.height + 2 * grow };
}

/// The overflow menu (`⋮`) and the lists it opens, as Chrome 159 has
/// them (since 1.64): 200 wide, its right edge and its bottom 4 in from
/// the more button's - a video's 4 in from its box's right edge and 28
/// above its bottom, an audio's 14 in and 15 above -, at most 250 high:
/// what it holds past that scrolled, a scroll bar 15 wide at its right
/// (Chrome's own, as a box's: `paint.zig`'s `barParts`). The menu's rows
/// (`MenuRow`): a row with the Captions' second line 44 high, the others 46;
/// a list's header and items 48, its Caption settings row 49 with the
/// line under it.
pub const menu_width: f32 = 200;
pub const menu_most: f32 = 250;
/// The scroll bar of a list past its height.
pub const menu_bar: f32 = 15;

/// A row of the overflow menu, in Chrome's order: the buttons the row
/// across had no room for (`fit`) - the play and full screen buttons,
/// Download (since 1.65: a film or a sound not had from a file, where
/// the program saves one), the mute button -, then the captions, the
/// playback speed and picture in picture.
pub const MenuRow = enum(u8) { play, fullscreen, download, mute, captions, speed, picture };

pub fn rowHeight(row: MenuRow) f32 {
    return if (row == .captions) captions_row_height else menu_row_height;
}

pub const menu_row_height: f32 = 46;
pub const captions_row_height: f32 = 44;
pub const list_row_height: f32 = 48;
pub const settings_row_height: f32 = 49;

/// The playback speeds Chrome's list offers, from its header down, and
/// what each is called.
pub const speeds = [_]f64{ 0.25, 0.5, 0.75, 1, 1.25, 1.5, 1.75, 2 };
pub const speed_names = [_][]const u8{ "0.25", "0.5", "0.75", "Normal", "1.25", "1.5", "1.75", "2" };

/// The menu or a list open, in the content box: where it is and how high
/// it is seen - `whole` all its rows -, scrolled by `scroll`.
pub const Menu = struct {
    x: f32,
    y: f32,
    width: f32 = menu_width,
    height: f32,
    whole: f32,
    scroll: f32 = 0,

    /// Its rows' width: less its scroll bar where it has one.
    pub fn rowsWidth(m: Menu) f32 {
        return m.width - (if (m.scrolls()) menu_bar else 0);
    }

    pub fn scrolls(m: Menu) bool {
        return m.whole > m.height + 0.01;
    }

    pub fn holds(m: Menu, x: f32, y: f32) bool {
        return x >= m.x and x < m.x + m.width and y >= m.y and y < m.y + m.height;
    }

    /// Whether (`x`, `y`) is on its scroll bar.
    pub fn onBar(m: Menu, x: f32, y: f32) bool {
        return m.scrolls() and m.holds(x, y) and x >= m.x + m.rowsWidth();
    }

    /// How far down it may be scrolled.
    pub fn most(m: Menu) f32 {
        return @max(0, m.whole - m.height);
    }
};

/// Where a list's scroll bar's thumb is, from the menu's top, and how
/// long, as Blink places a bar's (`paint.zig`'s `barParts`): its arrows
/// 18 long, the thumb as long of the track as what is seen is of the
/// list, 17 at least; `.{ 0, 0 }` for none.
pub fn menuThumb(m: Menu) [2]f32 {
    const long: i32 = @intFromFloat(m.height);
    const button: i32 = if (long < 36) @divTrunc(long, 2) else 18;
    const track = long - 2 * button;
    const most = m.most();
    if (track <= 0 or most <= 0) return .{ 0, 0 };
    const proportional: i32 = @intFromFloat(@round(m.height / m.whole * @as(f32, @floatFromInt(track))));
    const length = @min(@max(proportional, 17), track);
    const place = @max(0, m.scroll) * @as(f32, @floatFromInt(track - length)) / most;
    const moved: i32 = if (place > 0 and place < 1) 1 else @intFromFloat(@min(place, @as(f32, @floatFromInt(track))));
    return .{ @floatFromInt(button + moved), @floatFromInt(length) };
}

/// A menu `whole` high, scrolled by `scroll`, placed by the more button
/// `more`.
pub fn menuAt(more: Rect, whole: f32, scroll: f32) Menu {
    const height = @min(whole, menu_most);
    var m = Menu{ .x = more.x + more.width - 4 - menu_width, .y = more.y + more.height - 4 - height, .height = height, .whole = whole };
    m.scroll = std.math.clamp(scroll, 0, m.most());
    return m;
}

/// The icons, Chromium's media controls' (Material Design's, in a 24 by
/// 24 box; BSD, see THIRD_PARTY_NOTICES.md), drawn 20 square in the
/// middle of their buttons, 24 in the menu.
pub const icons = struct {
    pub const play = "M8 5v14l11-7z";
    pub const pause = "M6 19h4V5H6v14zm8-14v14h4V5h-4z";
    pub const volume_up = "M3 9v6h4l5 5V4L7 9H3zm13.5 3c0-1.77-1.02-3.29-2.5-4.03v8.05c1.48-.73 2.5-2.25 2.5-4.02zM14 3.23v2.06c2.89.86 5 3.54 5 6.71s-2.11 5.85-5 6.71v2.06c4.01-.91 7-4.49 7-8.77s-2.99-7.86-7-8.77z";
    pub const volume_off = "M16.5 12c0-1.77-1.02-3.29-2.5-4.03v2.21l2.45 2.45c.03-.2.05-.41.05-.63zm2.5 0c0 .94-.2 1.82-.54 2.64l1.51 1.51C20.63 14.91 21 13.5 21 12c0-4.28-2.99-7.86-7-8.77v2.06c2.89.86 5 3.54 5 6.71zM4.27 3L3 4.27 7.73 9H3v6h4l5 5v-6.73l4.25 4.25c-.67.52-1.42.93-2.25 1.18v2.06c1.38-.31 2.63-.95 3.69-1.81L19.73 21 21 19.73l-9-9L4.27 3zM12 4L9.91 6.09 12 8.18V4z";
    pub const fullscreen = "M7 14H5v5h5v-2H7v-3zm-2-4h2V7h3V5H5v5zm12 7h-3v2h5v-5h-2v3zM14 5v2h3v3h2V5h-5z";
    /// Three dots, circles of radius 2 at (12, 6), (12, 12), (12, 18).
    pub const menu = "M12 4a2 2 0 1 1 0 4a2 2 0 1 1 0-4zM12 10a2 2 0 1 1 0 4a2 2 0 1 1 0-4zM12 16a2 2 0 1 1 0 4a2 2 0 1 1 0-4z";
    pub const closed_caption = "M19 4H5c-1.11 0-2 .9-2 2v12c0 1.1.89 2 2 2h14c1.1 0 2-.9 2-2V6c0-1.1-.9-2-2-2zm-8 7H9.5v-.5h-2v3h2V13H11v1c0 .55-.45 1-1 1H7c-.55 0-1-.45-1-1v-4c0-.55.45-1 1-1h3c.55 0 1 .45 1 1v1zm7 0h-1.5v-.5h-2v3h2V13H18v1c0 .55-.45 1-1 1h-3c-.55 0-1-.45-1-1v-4c0-.55.45-1 1-1h3c.55 0 1 .45 1 1v1z";
    pub const arrow_back = "M20 11H7.83l5.59-5.59L12 4l-8 8 8 8 1.41-1.41L7.83 13H20v-2z";
    /// Chrome 159's list check, #4285F4.
    pub const check = "M9 16.2L4.8 12l-1.4 1.4L9 19L21 7l-1.4-1.4L9 16.2z";
    pub const playback_speed = "M13.05 9.79L10 7.5v9l3.05-2.29L16 12l-2.95-2.21zM11 4.07V2.05c-2.01.2-3.84 1-5.32 2.21L7.1 5.69A7.941 7.941 0 0 1 11 4.07zM5.69 7.1L4.26 5.68A9.949 9.949 0 0 0 2.05 11h2.02c.18-1.46.76-2.79 1.62-3.9zM4.07 13H2.05c.2 2.01 1 3.84 2.21 5.32l1.43-1.43A7.868 7.868 0 0 1 4.07 13zm1.61 6.74A9.981 9.981 0 0 0 11 21.95v-2.02a7.941 7.941 0 0 1-3.9-1.62l-1.42 1.43zM22 12c0 5.16-3.92 9.42-8.95 9.95v-2.02C16.97 19.41 20 16.05 20 12s-3.03-7.41-6.95-7.93V2.05C18.08 2.58 22 6.84 22 12z";
    pub const picture_in_picture = "M19 11h-8v6h8v-6zm4 8V4.98C23 3.88 22.1 3 21 3H3c-1.1 0-2 .88-2 1.98V19c0 1.1.9 2 2 2h18c1.1 0 2-.9 2-2zm-2 .02H3V4.97h18v14.05z";
    pub const settings = "M19.14 12.94c.04-.3.06-.61.06-.94 0-.32-.02-.64-.07-.94l2.03-1.58c.18-.14.23-.41.12-.61l-1.92-3.32c-.12-.22-.37-.29-.59-.22l-2.39.96c-.5-.38-1.03-.7-1.62-.94l-.36-2.54c-.04-.24-.24-.41-.48-.41h-3.84c-.24 0-.43.17-.47.41l-.36 2.54c-.59.24-1.13.57-1.62.94l-2.39-.96c-.22-.08-.47 0-.59.22L2.74 8.87c-.12.21-.08.47.12.61l2.03 1.58c-.05.3-.09.63-.09.94s.02.64.07.94l-2.03 1.58c-.18.14-.23.41-.12.61l1.92 3.32c.12.22.37.29.59.22l2.39-.96c.5.38 1.03.7 1.62.94l.36 2.54c.05.24.24.41.48.41h3.84c.24 0 .44-.17.47-.41l.36-2.54c.59-.24 1.13-.56 1.62-.94l2.39.96c.22.08.47 0 .59-.22l1.92-3.32c.12-.22.07-.47-.12-.61l-2.01-1.58zM12 15.6c-1.98 0-3.6-1.62-3.6-3.6s1.62-3.6 3.6-3.6 3.6 1.62 3.6 3.6-1.62 3.6-3.6 3.6z";
    /// Chrome 159's Download row (`ic_download`).
    pub const download = "M19 9h-4V3H9v6H5l7 7 7-7zM5 18v2h14v-2H5z";
    /// Chrome 159's Exit picture-in-picture row (since 1.65): its own
    /// icon, 22 by 18 in a box of its own (`picture_in_picture_exit_box`),
    /// drawn 24 wide in the middle of the 24 square, at 0.87.
    pub const picture_in_picture_exit = "M18 4H4v10h14V4zm4 12V1.98C22 .88 21.1 0 20 0H2C.9 0 0 .88 0 1.98V16c0 1.1.9 2 2 2h18c1.1 0 2-.9 2-2zm-2 .02H2V1.97h18v14.05z";
    pub const picture_in_picture_exit_box: [2]f32 = .{ 22, 18 };
    pub const open_in_new = "M19 19H5V5h7V3H5c-1.11 0-2 .9-2 2v14c0 1.1.89 2 2 2h14c1.1 0 2-.9 2-2v-7h-2v7zM14 3v2h3.59l-9.83 9.83 1.41 1.41L19 6.41V10h2V3h-7z";
};

test "formatTime as Chrome writes it" {
    var room: [24]u8 = undefined;
    try std.testing.expectEqualStrings("0:00", formatTime(0, &room));
    try std.testing.expectEqualStrings("0:05", formatTime(5.9, &room));
    try std.testing.expectEqualStrings("10:00", formatTime(600, &room));
    try std.testing.expectEqualStrings("1:00:01", formatTime(3601, &room));
    try std.testing.expectEqualStrings("0:00", formatTime(std.math.nan(f64), &room));
}

test "a video's controls fit as Chrome's at its widths" {
    const Case = struct { w: f32, play: bool, mute: bool, fs: bool, cur: bool, dur: bool };
    const cases = [_]Case{
        .{ .w = 121, .play = false, .mute = false, .fs = false, .cur = false, .dur = false },
        .{ .w = 122, .play = true, .mute = false, .fs = false, .cur = false, .dur = false },
        .{ .w = 169, .play = true, .mute = false, .fs = false, .cur = false, .dur = false },
        .{ .w = 170, .play = true, .mute = true, .fs = false, .cur = false, .dur = false },
        .{ .w = 197, .play = true, .mute = true, .fs = true, .cur = false, .dur = false },
        .{ .w = 233, .play = true, .mute = true, .fs = true, .cur = true, .dur = false },
        .{ .w = 280, .play = true, .mute = true, .fs = true, .cur = true, .dur = false },
        .{ .w = 281, .play = true, .mute = true, .fs = true, .cur = true, .dur = true },
    };
    for (cases) |c| {
        const look = Look{ .width = c.w, .height = 150, .source = .ready, .sound = true, .duration = 5 };
        const bar = layout(look, 27.25, 35.03);
        try std.testing.expectEqual(c.play, bar.play != null);
        try std.testing.expectEqual(c.mute, bar.mute != null);
        try std.testing.expectEqual(c.fs, bar.fullscreen != null);
        try std.testing.expectEqual(c.cur, bar.current != null);
        try std.testing.expectEqual(c.dur, bar.duration != null);
    }
    // At 300 by 150: the panel at 78, the timeline at 126.
    const bar = layout(.{ .width = 300, .height = 150, .source = .ready, .sound = true, .duration = 5 }, 27.25, 35.03);
    try std.testing.expectEqual(@as(f32, 78), bar.play.?.y);
    try std.testing.expectEqual(@as(f32, 48), bar.current.?.x);
    try std.testing.expectEqual(@as(f32, 79.25), bar.duration.?.x);
    try std.testing.expectEqual(@as(f32, 156), bar.mute.?.x);
    try std.testing.expectEqual(@as(f32, 204), bar.fullscreen.?.x);
    try std.testing.expectEqual(@as(f32, 252), bar.overflow.?.x);
    try std.testing.expectEqual(@as(f32, 126), bar.track.?.y);
    try std.testing.expectEqual(@as(f32, 268), bar.track.?.width);
}

test "a video's controls by its height" {
    const look = Look{ .width = 300, .height = 60, .source = .ready, .duration = 5 };
    const b = layout(look, 27, 35);
    try std.testing.expect(b.timeline == null);
    try std.testing.expectEqual(@as(f32, 12), b.play.?.y);
    const t = layout(.{ .width = 300, .height = 30, .source = .ready, .duration = 5 }, 27, 35);
    try std.testing.expect(t.play == null and t.timeline != null);
    try std.testing.expect(layout(.{ .width = 300, .height = 20, .source = .ready }, 27, 35).timeline == null);
}

test "an audio's controls fit as Chrome's at its widths" {
    const Case = struct { w: f32, play: bool, mute: bool, cur: bool, dur: bool };
    const cases = [_]Case{
        .{ .w = 99, .play = false, .mute = false, .cur = false, .dur = false },
        .{ .w = 100, .play = true, .mute = false, .cur = false, .dur = false },
        .{ .w = 143, .play = true, .mute = true, .cur = false, .dur = false },
        .{ .w = 174, .play = true, .mute = true, .cur = false, .dur = false },
        .{ .w = 175, .play = true, .mute = true, .cur = true, .dur = false },
        .{ .w = 211, .play = true, .mute = true, .cur = true, .dur = true },
    };
    for (cases) |c| {
        const look = Look{ .audio = true, .width = c.w, .height = 54, .source = .ready, .sound = true, .duration = 5 };
        const bar = layout(look, 27.25, 35.03);
        try std.testing.expectEqual(c.play, bar.play != null);
        try std.testing.expectEqual(c.mute, bar.mute != null);
        try std.testing.expectEqual(c.cur, bar.current != null);
        try std.testing.expectEqual(c.dur, bar.duration != null);
    }
    // At 300: play 10..42, the time at 47, mute 226..258, more 258..290,
    // the track 129.28..210 at 25.
    const bar = layout(.{ .audio = true, .width = 300, .height = 54, .source = .ready, .sound = true, .duration = 5 }, 27.25, 35.03);
    try std.testing.expectEqual(@as(f32, 10), bar.play.?.x);
    try std.testing.expectEqual(@as(f32, 11), bar.play.?.y);
    try std.testing.expectEqual(@as(f32, 47), bar.current.?.x);
    try std.testing.expectEqual(@as(f32, 226), bar.mute.?.x);
    try std.testing.expectEqual(@as(f32, 258), bar.overflow.?.x);
    try std.testing.expectApproxEqAbs(@as(f32, 129.28), bar.track.?.x, 0.01);
    try std.testing.expectApproxEqAbs(@as(f32, 210), bar.track.?.x + bar.track.?.width, 0.01);
    try std.testing.expectEqual(@as(f32, 25), bar.track.?.y);
}
