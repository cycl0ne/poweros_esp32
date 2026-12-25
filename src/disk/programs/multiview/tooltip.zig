// SPDX-License-Identifier: MIT
//! A page's tooltip (since 1.21, with html.datatype 2.25's
//! `HTMLDTA_Title`): the object says when the `title` under the pointer
//! changes, and the program shows it after half a second in a small
//! window of its own just below and right of the pointer, as Chrome's
//! tooltip shows (`TooltipController`, `TooltipAura`): its lines where
//! the title breaks them, each wrapped at 800 pixels, a tab as eight
//! spaces. It goes as the title changes - the pointer on to another, off
//! the page, a press or a key on it - or the page goes; it stays while
//! the pointer moves within what has the same title, where Chrome's
//! stays too.
const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const utility = sdk.utility;
const graphics = sdk.graphics;
const intuition = sdk.intuition;
const wn = intuition.windows;
const sc = intuition.screens;
const timer = sdk.devices.timer;
const htmlclass = sdk.datatypes.htmlclass;
const ExecBase = sdk.interface.exec.ExecBase;
const IntuitionBase = sdk.interface.intuition.IntuitionBase;
const GraphicsBase = sdk.interface.graphics.GraphicsBase;
const Object = intuition.classusr.Object;
const TagItem = utility.TagItem;

/// How long the pointer rests before the tooltip shows: Chrome's
/// half a second (`kDefaultTooltipShowDelay`).
const delay_micro = 500_000;
/// Where it shows from the pointer (`TooltipAura`'s cursor offsets).
const offset_x = 10;
const offset_y = 15;
/// How wide a line goes before it is wrapped (`kTooltipMaxWidthPixels`),
/// and the room around the text.
const most_width = 800;
const pad_x = 8;
const pad_y = 4;
/// The most lines shown: what is beyond is left out.
const most_lines = 32;
/// The most bytes of a title (html.datatype's: 1,024 UTF-16 units).
const text_most = 3 * 1024;

/// Chrome's colours: black at 80 % for the ground and white at 87 % for
/// the text (`kColorTooltipBackground`, `kColorTooltipForeground`), put
/// over white.
const ground = graphics.penRGB(0x33, 0x33, 0x33);
const ink = graphics.penRGB(0xE4, 0xE4, 0xE4);

const Line = struct { from: u32, length: u32 };

pub const Tip = struct {
    sys: *ExecBase,
    ib: *IntuitionBase,
    graphics_lib: ?*exec.Library = null,
    font: ?*graphics.TextFont = null,
    port: ?*exec.MsgPort = null,
    clock: timer.TimeRequest = .{},
    timed: bool = false,
    running: bool = false,
    /// The title the object said last, a tab already eight spaces; empty
    /// for none.
    text: [text_most * 2 + 1]u8 = @splat(0),
    length: usize = 0,
    /// The tooltip's window while it shows.
    window: ?*intuition.Window = null,

    /// Ready, on MultiView's own task: without the timer no tooltip
    /// shows.
    pub fn begin(t: *Tip, sys: *ExecBase, ib: *IntuitionBase) void {
        t.* = .{ .sys = sys, .ib = ib };
        t.graphics_lib = sys.OpenLibrary(graphics.GRAPHICSNAME, 0);
        t.port = sys.CreateMsgPort();
        if (t.port) |port| {
            t.clock.node.message.reply_port = port;
            t.clock.node.message.length = @sizeOf(timer.TimeRequest);
            t.timed = sys.OpenDevice(sdk.interface.timer.NAME, timer.UNIT_MICROHZ, &t.clock.node, 0) == 0;
        }
    }

    /// Everything given back.
    pub fn end(t: *Tip) void {
        const sys = t.sys;
        t.hide();
        t.stop();
        if (t.timed) sys.CloseDevice(&t.clock.node);
        t.timed = false;
        if (t.port) |port| sys.DeleteMsgPort(port);
        t.port = null;
        if (t.font) |font| t.gb().?.CloseFont(font);
        t.font = null;
        if (t.graphics_lib) |lib| sys.CloseLibrary(lib);
        t.graphics_lib = null;
    }

    fn gb(t: *const Tip) ?*GraphicsBase {
        return @ptrCast(t.graphics_lib);
    }

    /// The signal the task waits for for the tooltip: the timer's.
    pub fn signals(t: *const Tip) u32 {
        return if (t.port) |port| port.sigMask() else 0;
    }

    fn stop(t: *Tip) void {
        if (!t.running) return;
        const sys = t.sys;
        if (sys.CheckIO(&t.clock.node) == null) _ = sys.AbortIO(&t.clock.node);
        _ = sys.WaitIO(&t.clock.node);
        t.running = false;
    }

    /// The tooltip taken away, and one waited for no longer.
    pub fn cancel(t: *Tip) void {
        t.stop();
        t.hide();
        t.length = 0;
    }

    /// What `object` - null for none - says is under the pointer now
    /// (`HTMLDTA_Title`), read as it says something changed: a new title
    /// waited for, the one shown taken away; the same one left as it is.
    pub fn follow(t: *Tip, object: ?*Object) void {
        var said: usize = 0;
        if (object) |o| {
            if (t.ib.GetAttr(htmlclass.HTMLDTA_Title, o, &said) == 0) said = 0;
        }
        const title: [*:0]const u8 = if (said != 0) @ptrFromInt(said) else "";
        // Compared as it would be kept, then kept: not on the stack.
        if (same(t.text[0..t.length], title)) return;
        t.stop();
        t.hide();
        t.length = keep(&t.text, title);
        if (t.length == 0 or !t.timed) return;
        const sys = t.sys;
        _ = sys.SetSignal(0, t.signals());
        t.clock.node.command = timer.TR_ADDREQUEST;
        t.clock.time = .{ .secs = 0, .micro = delay_micro };
        sys.SendIO(&t.clock.node);
        t.running = true;
    }

    /// The title as it is kept: a tab eight spaces, as Chrome's tooltip
    /// has it; its length.
    fn keep(into: []u8, title: [*:0]const u8) usize {
        var length: usize = 0;
        var i: usize = 0;
        while (title[i] != 0 and i < text_most) : (i += 1) {
            const n: usize = if (title[i] == '\t') 8 else 1;
            if (length + n > into.len - 1) break;
            if (n == 8) @memset(into[length..][0..8], ' ') else into[length] = title[i];
            length += n;
        }
        return length;
    }

    /// Whether `kept` is the title as `keep` would keep it.
    fn same(kept: []const u8, title: [*:0]const u8) bool {
        var at: usize = 0;
        var i: usize = 0;
        while (title[i] != 0 and i < text_most) : (i += 1) {
            if (title[i] == '\t') {
                if (at + 8 > kept.len or !std.mem.allEqual(u8, kept[at..][0..8], ' ')) return false;
                at += 8;
            } else {
                if (at >= kept.len or kept[at] != title[i]) return false;
                at += 1;
            }
        }
        return at == kept.len;
    }

    /// What the signals `got` say: the tooltip shown once the pointer
    /// has rested, on the screen of `over`, the program's window.
    pub fn handle(t: *Tip, got: u32, over: *intuition.Window) void {
        if (!t.running or got & t.signals() == 0) return;
        const sys = t.sys;
        if (sys.CheckIO(&t.clock.node) == null) return;
        _ = sys.WaitIO(&t.clock.node);
        t.running = false;
        if (t.length > 0) t.show(over);
    }

    /// The text's lines: where it breaks them (`\n`, `\r\n`, `\r`), and
    /// each wrapped between words - within one where a word alone is
    /// wider - at `most_width`, as Chrome's multi-line tooltip text.
    fn lines(t: *const Tip, g: *GraphicsBase, rp: *graphics.RastPort, out: *[most_lines]Line) u32 {
        const text = t.text[0..t.length];
        var count: u32 = 0;
        var at: usize = 0;
        while (at <= text.len and count < most_lines) {
            var line_end = at;
            while (line_end < text.len and text[line_end] != '\n' and text[line_end] != '\r') line_end += 1;
            // The line `at..line_end` wrapped.
            var from = at;
            while (count < most_lines) {
                var fit = from;
                var last_space: ?usize = null;
                var i = from;
                while (i < line_end) {
                    const size = std.unicode.utf8ByteSequenceLength(text[i]) catch 1;
                    const next = @min(i + size, line_end);
                    if (g.TextLength(rp, text[from..].ptr, @intCast(next - from)) > most_width and i > from) break;
                    if (text[i] == ' ') last_space = i;
                    i = next;
                    fit = i;
                }
                var cut_at = fit;
                if (fit < line_end) if (last_space) |space| if (space > from) {
                    cut_at = space;
                };
                out[count] = .{ .from = @intCast(from), .length = @intCast(cut_at - from) };
                count += 1;
                from = cut_at;
                while (from < line_end and text[from] == ' ' and cut_at < line_end) from += 1;
                if (from >= line_end) break;
            }
            if (line_end >= text.len) break;
            at = if (text[line_end] == '\r' and line_end + 1 < text.len and text[line_end + 1] == '\n') line_end + 2 else line_end + 1;
            if (at == text.len) {
                // A last break leaves an empty line after it.
                if (count < most_lines) {
                    out[count] = .{ .from = @intCast(at), .length = 0 };
                    count += 1;
                }
                break;
            }
        }
        return count;
    }

    fn show(t: *Tip, over: *intuition.Window) void {
        const ib = t.ib;
        const g = t.gb() orelse return;
        t.hide();
        var screen_ptr: usize = 0;
        ib.GetWindowAttrs(over, &[_]TagItem{ .{ .tag = wn.WA_Screen, .data = @intFromPtr(&screen_ptr) }, .{} });
        if (screen_ptr == 0) return;
        const screen: *intuition.Screen = @ptrFromInt(screen_ptr);
        var mouse_x: usize = 0;
        var mouse_y: usize = 0;
        var screen_width: usize = 0;
        var screen_height: usize = 0;
        ib.GetScreenAttrs(screen, &[_]TagItem{
            .{ .tag = sc.SA_MouseX, .data = @intFromPtr(&mouse_x) },
            .{ .tag = sc.SA_MouseY, .data = @intFromPtr(&mouse_y) },
            .{ .tag = sc.SA_Width, .data = @intFromPtr(&screen_width) },
            .{ .tag = sc.SA_Height, .data = @intFromPtr(&screen_height) },
            .{},
        });
        if (t.font == null) t.font = ib.OpenSystemFont(sc.SYSFONT_DEFAULT);
        // Measured on a RastPort of its own with the font, before the
        // window is there to be sized from it.
        const measure = g.CreateRastPortTagList(null) orelse return;
        defer g.FreeRastPort(measure);
        if (t.font) |font| g.SetRPAttrs(measure, &[_]TagItem{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(font) }, .{} });
        var font_height: usize = 0;
        var baseline: usize = 0;
        g.GetRPAttrs(measure, &[_]TagItem{
            .{ .tag = graphics.RPTAG_FontHeight, .data = @intFromPtr(&font_height) },
            .{ .tag = graphics.RPTAG_FontBaseline, .data = @intFromPtr(&baseline) },
            .{},
        });
        var rows: [most_lines]Line = undefined;
        const count = t.lines(g, measure, &rows);
        if (count == 0) return;
        var wide: i32 = 0;
        for (rows[0..count]) |r| wide = @max(wide, g.TextLength(measure, t.text[r.from..].ptr, r.length));
        const line_height: i32 = @intCast(@max(font_height, 1));
        const width: i32 = @min(wide, most_width) + 2 * pad_x;
        const height: i32 = line_height * @as(i32, @intCast(count)) + 2 * pad_y;
        const sw: i32 = @intCast(screen_width);
        const sh: i32 = @intCast(screen_height);
        const mx: i32 = @truncate(@as(isize, @bitCast(mouse_x)));
        const my: i32 = @truncate(@as(isize, @bitCast(mouse_y)));
        // Below and right of the pointer, kept on the screen: above it
        // where there is no room below, as Chrome's.
        var left = @min(mx + offset_x, sw - width);
        var top = my + offset_y;
        if (top + height > sh) top = my - height;
        left = @max(left, 0);
        top = @max(top, 0);
        const window = ib.OpenWindowTagList(&[_]TagItem{
            .{ .tag = wn.WA_PubScreen, .data = screen_ptr },
            .{ .tag = wn.WA_Left, .data = @bitCast(@as(isize, left)) },
            .{ .tag = wn.WA_Top, .data = @bitCast(@as(isize, top)) },
            .{ .tag = wn.WA_Width, .data = @intCast(width) },
            .{ .tag = wn.WA_Height, .data = @intCast(height) },
            .{ .tag = wn.WA_Borderless, .data = 1 },
            .{ .tag = wn.WA_NoActivate, .data = 1 },
            .{ .tag = wn.WA_StayInFront, .data = 1 },
            .{ .tag = wn.WA_SmartRefresh, .data = 1 },
            .{ .tag = wn.WA_NoCareRefresh, .data = 1 },
            .{},
        }) orelse return;
        t.window = window;
        var rp_ptr: usize = 0;
        ib.GetWindowAttrs(window, &[_]TagItem{ .{ .tag = wn.WA_RastPort, .data = @intFromPtr(&rp_ptr) }, .{} });
        if (rp_ptr == 0) return;
        const rp: *graphics.RastPort = @ptrFromInt(rp_ptr);
        if (t.font) |font| g.SetRPAttrs(rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(font) }, .{} });
        g.SetRPAttrs(rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 }, .{ .tag = graphics.RPTAG_APen, .data = ground }, .{} });
        g.RectFill(rp, &.{ .min_x = 0, .min_y = 0, .max_x = width, .max_y = height });
        g.SetRPAttrs(rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = ink }, .{} });
        for (rows[0..count], 0..) |r, i| {
            if (r.length == 0) continue;
            g.Move(rp, pad_x, pad_y + line_height * @as(i32, @intCast(i)) + @as(i32, @intCast(baseline)));
            g.Text(rp, t.text[r.from..].ptr, r.length);
        }
    }

    /// The tooltip's window closed, if it shows.
    pub fn hide(t: *Tip) void {
        const window = t.window orelse return;
        t.ib.CloseWindow(window);
        t.window = null;
    }
};
