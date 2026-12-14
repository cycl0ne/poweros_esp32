// SPDX-License-Identifier: MIT
//! DrawMediaFrame: a video's film drawn in the program's own window -
//! picture in picture.

const std = @import("std");
const sdk = @import("sdk");
const html = sdk.html;
const graphics = sdk.graphics;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");
const _media = @import("_media.zig");

/// The picture a video's film is at drawn into the program's window,
/// while the video is in picture in picture.
///
/// SYNOPSIS:
/// ```zig
/// fn DrawMediaFrame(hb: *HTMLBase, page: *html.Page, node: *const html.Node, rp: ?*graphics.RastPort, x: i32, y: i32, width: i32, height: i32) u32
/// ```
///
/// SINCE: 1.65. LVO -204.
///
/// INPUTS:
/// - `page`: a page made with `HPA_Media` and `HPA_PictureInPicture`.
/// - `node`: the `<video>` the program's `PictureInPictureHook` was
///   called for.
/// - `rp`: where to draw - the program's window's RastPort -; null where
///   the program closed its window.
/// - `x`, `y`, `width`, `height`: the box to draw in, in `rp`'s pixels.
///
/// RESULT:
/// The microseconds until the film's next picture - its frame's while it
/// plays (a 30th of a second where it does not say), a quarter of a
/// second while it stands, as it may be played or moved by its controls
/// on the page meanwhile -: when to draw it again. 0 where the element
/// is not in picture in picture: nothing is drawn, and the program
/// closes its window. 0 for a null `rp`.
///
/// BEHAVIOR:
/// The picture the film is at is drawn scaled into the box, its shape
/// kept, in its middle - the rest of the box left as it is, which the
/// program fills (Chrome's window is black there) -, as the film's
/// object draws it on the page. Where the film has no picture up yet,
/// nothing is drawn. A null `rp` tells the page the program's window
/// was closed: picture in picture is left and the film paused, as Chrome
/// pauses one whose window's close button is pressed; the element is
/// drawn again as it is at the page's next frame (`AnimatePage`), which
/// the page asks for within a quarter of a second while one is in
/// picture in picture. The program is not called back for that.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none taken. It may be called on the program's own task
///   while another lays the page out or animates it: it reads only what
///   the page keeps of the element's film, and the film's object draws
///   itself, as it does for the page's own drawing.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// None.
///
/// NOTES:
/// The program stops drawing as its hook is called to close the window:
/// the page and its films may be given back right after that call.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CreatePageTagList` (`HPA_PictureInPicture`), `AnimatePage`
///
/// EXAMPLES:
/// ```zig
/// const next = hb.DrawMediaFrame(page, node, window.rport, left, top, width, height);
/// if (next == 0) closeWindow() else waitMicroseconds(next);
/// // The window's close gadget pressed:
/// _ = hb.DrawMediaFrame(page, node, null, 0, 0, 0, 0);
/// ```
pub fn DrawMediaFrame(hb: *HTMLBase, page: *html.Page, node: *const html.Node, rp: ?*graphics.RastPort, x: i32, y: i32, width: i32, height: i32) u32 {
    _ = hb;
    const h = _page.heldOf(page);
    const port = rp orelse {
        _ = engine.page_media.askLeave(h.page, node);
        return 0;
    };
    const frame = engine.page_media.frameOf(h.page, node) orelse return 0;
    const step: u32 = @intFromFloat(std.math.clamp(frame.step * 1e6, 1000, 1e6));
    const box = fitted(frame.width, frame.height, x, y, width, height) orelse return step;
    _media.draw(h, port, frame.handle, box[0], box[1], box[2], box[3]);
    return step;
}

/// A picture `fw` by `fh` (in any unit) scaled into the box at (`x`,
/// `y`), `w` by `h` pixels, its shape kept, in its middle: where, and
/// how large; null for nothing to draw.
pub fn fitted(fw: i32, fh: i32, x: i32, y: i32, w: i32, h: i32) ?[4]i32 {
    if (fw <= 0 or fh <= 0 or w <= 0 or h <= 0) return null;
    const sx = @as(f64, @floatFromInt(w)) / @as(f64, @floatFromInt(fw));
    const sy = @as(f64, @floatFromInt(h)) / @as(f64, @floatFromInt(fh));
    const s = @min(sx, sy);
    const dw: i32 = @min(w, @as(i32, @intFromFloat(@round(@as(f64, @floatFromInt(fw)) * s))));
    const dh: i32 = @min(h, @as(i32, @intFromFloat(@round(@as(f64, @floatFromInt(fh)) * s))));
    if (dw <= 0 or dh <= 0) return null;
    return .{ x + @divTrunc(w - dw, 2), y + @divTrunc(h - dh, 2), dw, dh };
}

test "a film fitted into a box keeps its shape, in its middle" {
    try std.testing.expectEqual([4]i32{ 0, 0, 284, 213 }, fitted(320, 240, 0, 0, 284, 213).?);
    try std.testing.expectEqual([4]i32{ 10 + 72, 5, 320, 240 }, fitted(320, 240, 10, 5, 464, 240).?);
    try std.testing.expectEqual([4]i32{ 0, 0 + 60, 640, 360 }, fitted(1280, 720, 0, 0, 640, 480).?);
    try std.testing.expect(fitted(0, 240, 0, 0, 10, 10) == null);
}
