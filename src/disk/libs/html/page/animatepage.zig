// SPDX-License-Identifier: MIT
//! AnimatePage: a frame of a page's CSS animations and transitions.

const std = @import("std");
const sdk = @import("sdk");
const html = sdk.html;
const graphics = sdk.graphics;
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// A frame of the page's CSS animations and transitions at the time now:
/// what they move styled again, and drawn again.
///
/// SYNOPSIS:
/// ```zig
/// fn AnimatePage(hb: *HTMLBase, page: *html.Page, damage: *graphics.Rect) u32
/// ```
///
/// SINCE: 1.12. LVO -160.
///
/// INPUTS:
/// - `page`: a page `LayoutPage` laid out.
/// - `damage`: where what must be drawn again goes, in pixels.
///
/// RESULT:
/// How long until the next frame is due, in microseconds: a sixtieth of
/// a second while an animation or a transition runs - one waiting for
/// its delay too -; 0 where none does, and for a page not laid out.
/// Since 1.75 also as long as till the `<meta http-equiv=refresh>` of
/// one of its frames' documents is due: the call that comes after shows
/// that frame's document again, or where it names, as Chrome 159 does,
/// and the page is drawn again (the page's own refresh is the
/// program's: `HPA_Refresh`).
///
/// BEHAVIOR:
/// The page's time is timer.device's E-clock, in seconds since the page
/// was made (`CreatePageTagList`). An element's animations begin as it
/// is first styled with their names in `animation-name` - a name it
/// keeps as its style changes goes on where it was -, and stand still
/// while `animation-play-state` pauses them; its transitions start as a
/// state given it (`SetNodeState`, `ActivateNode`, `PageKey`) changes
/// its style, and, as the page is laid out the first time, from its
/// starting style (`@starting-style`). css.library 1.17 interpolates the
/// values; an older one runs none.
///
/// Each call styles again the elements whose animations or transitions
/// ran at the last frame, at the time now, as a state given each would:
/// where only what is drawn changed - a colour, an opacity, a transform
/// -, their boxes are painted again, and the damage is where what is
/// drawn changed (since 1.16, as `SetNodeState` finds it); where a
/// size or a place changed, the page is laid out again at the size it
/// has, and the program reads `PageSize` again. A transition a state
/// started is shown at once, from where it starts, by the call that
/// gave the state.
///
/// A program shows the page's motion by calling it on a timer - after
/// `LayoutPage`, and after each call that gave a state, while the last
/// answer was not 0 -, and drawing the damage (`DrawPage`). The page
/// keeps the styles of the frames it painted again until it is styled
/// whole: every 600 frames it is laid out again, which gives them back.
///
/// `prefers-reduced-motion: reduce` holds where the page was made with
/// `HPA_ReducedMotion`: the page's own rules choose what moves less.
///
/// Since 1.58 each call plays the page's films and sounds on, where it
/// was made with `HPA_Media`: where a film put up a new picture, the
/// damage is its box - the program draws it again (`DrawPage`), and the
/// film draws its picture -; where its controls changed - a new second
/// in their time, a fade, hidden 2.5 seconds after it plays as Chrome
/// hides them -, the page is painted again; where it ended, paused at
/// its end (`:paused`), the page is laid out again. While one plays the
/// next frame is due at its next picture: as often as its pictures a
/// second say.
///
/// CONTEXT:
/// - Waits: yes, where the page is laid out again: a picture or a font
///   the page names may be fetched.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the page.
/// - Process: a Process, as for `LayoutPage`.
///
/// OWNERSHIP:
/// None.
///
/// NOTES:
/// Animations on a scroll or view timeline (`animation-timeline:
/// scroll()`, `view()`) are not run: they stand at their start.
///
/// BUGS:
/// Where what moved is moved by a scroll - in a box that scrolls, fixed
/// to the viewport or sticky -, or where something on the page reads
/// what is drawn under it, the damage is the whole page, even where one
/// box moved; before 1.16 it always was.
///
/// SEE ALSO:
/// `LayoutPage`, `DrawPage`, `SetNodeState`, `PageSize`
///
/// EXAMPLES:
/// ```zig
/// var damage: graphics.Rect = .{};
/// const next = hb.AnimatePage(page, &damage);
/// if (damage.max_x > damage.min_x) redraw(damage);
/// if (next != 0) wakeIn(next);
/// ```
pub fn AnimatePage(hb: *HTMLBase, page: *html.Page, damage: *graphics.Rect) u32 {
    _ = hb;
    const h = _page.heldOf(page);
    damage.* = .{};
    const next = h.page.animate() catch {
        damage.* = whole(h);
        return 0;
    };
    damage.* = _page.redrawnPart(h);
    return @intCast(@min(next, std.math.maxInt(u32)));
}

/// The whole page, in pixels.
fn whole(h: *const _page.Held) graphics.Rect {
    return .{
        .min_x = 0,
        .min_y = 0,
        .max_x = _page.pixelsUp(h.page.width),
        .max_y = _page.pixelsUp(h.page.height),
    };
}
