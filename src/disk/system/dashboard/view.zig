// SPDX-License-Identifier: MIT
//! The picture in the window: the machine at a glance, in cards on a dark
//! ground, drawn into the canvas gadget.
//!
//! **The cards** are laid out for 1000 by 660 pixels and scaled by how
//! much of that the canvas has across and down, whichever is less; the
//! cards widen with the canvas, and the bottom row takes the height left:
//!
//!   - the processor: its load as a ring, its name and cores, its speed,
//!     the power the package draws and its temperature, and a bar for
//!     each core's load;
//!   - the system: a picture of the machine by its kind, its maker and
//!     model, its board, firmware and memory as its firmware names them,
//!     the system's release, the host name and the time up;
//!   - the load over the last looks, as a curve;
//!   - the memory as a ring: the system's, the running tasks', what
//!     ended tasks left behind, and what is free;
//!   - the temperatures and fans, each a bar in the colour of its heat;
//!   - the network: the interface shown, its address and speed, what it
//!     receives and sends now and over the last looks;
//!   - the drives, each a bar of how full it is, in the order they
//!     came, the machine's own before the shares; in three lines
//!     each while all of them have room so, else in two, and when not
//!     all have room even then, a page of them at a time, with a line
//!     under them that a click on shows the next page with (`clicked`).
//!
//! **How it is made.** Everything but the words is drawn with
//! vector.library onto pens of the program's own, the canvas's size
//! (`draw.zig`). What stays as it is between looks - the ground, the
//! cards with one soft shadow under them all, the machine's picture,
//! the rings' tracks and the charts' lines - is drawn once for each size
//! and kept (`backdrop`); a look copies it back and draws the figures
//! over it. The pens are put onto the canvas's RastPort in one
//! WritePixelArray, and the words written over them with graphics.library,
//! each over a shadow of its own, in fonts made from the screen's at the
//! picture's scale (diskfont.library; the screen's own font without it).
//!
//! **While the window is sized** nothing is drawn anew: the first step
//! keeps the last picture aside, words and all, and each step shows it
//! stretched to the canvas's new size (`stretch`). The sizing's end makes
//! the picture anew at the size it ended at.

const sdk = @import("sdk");
const exec = sdk.exec;
const graphics = sdk.graphics;
const intuition = sdk.intuition;
const vector = sdk.vector;
const locale = sdk.locale;
const rtg = sdk.rtg;
const utility = sdk.utility;
const st = sdk.expansion.systemtags;
const thermal = sdk.resources.thermal;
const ExecBase = sdk.interface.exec.ExecBase;
const GraphicsBase = sdk.interface.graphics.GraphicsBase;
const IntuitionBase = sdk.interface.intuition.IntuitionBase;
const VectorBase = sdk.interface.vector.VectorBase;
const DiskfontBase = sdk.interface.diskfont.DiskfontBase;
const TagItem = utility.TagItem;
const Pen = graphics.Pen;
const Object = intuition.Object;
const cv = sdk.gadgets.canvas;
const sc = intuition.screens;
const strings = @import("strings");
const Id = strings.Id;
const Text = locale.Strings(strings);
const draw = @import("draw.zig");
const machine = @import("machine.zig");
const figures = @import("figures.zig");
const looks_file = @import("looks.zig");
const drives_file = @import("drives.zig");
const Brush = draw.Brush;
const rgb = draw.rgb;
const Line = figures.Line;
const Looks = looks_file.Looks;
const Drives = drives_file.Drives;
const Drive = drives_file.Drive;

/// The size the layout is made for.
const design_width: f32 = 1000;
const design_height: f32 = 660;

const white = draw.white;

/// The fonts the words are written in, at one scale.
const Fonts = struct {
    /// The processor's load in its ring.
    huge: ?*graphics.TextFont = null,
    /// The machine's model, the processor's name.
    title: ?*graphics.TextFont = null,
    /// A figure: a speed, a temperature, an amount.
    figure: ?*graphics.TextFont = null,
    /// A card's title.
    heading: ?*graphics.TextFont = null,
    /// A row's words.
    body: ?*graphics.TextFont = null,
    /// What is said under or beside a figure.
    small: ?*graphics.TextFont = null,
};

pub const View = struct {
    sys: *ExecBase,
    gb: *GraphicsBase,
    ib: *IntuitionBase,
    vb: *VectorBase,
    dfb: ?*DiskfontBase,
    text: *const Text,
    gadget: *Object,
    window: *intuition.Window,
    /// The screen's font: what is written in without diskfont.library.
    screen_font: ?*graphics.TextFont,
    path: *vector.Path,
    /// The locale's decimal point, and whether temperatures are said in
    /// Fahrenheit.
    point: []const u8 = ".",
    fahrenheit: bool = false,

    rp: *graphics.RastPort = undefined,
    width: i32 = 0,
    height: i32 = 0,
    pens: ?[*]Pen = null,
    /// What stays between looks, drawn once for the size (`backdrop_drawn`).
    backdrop: ?[*]Pen = null,
    backdrop_drawn: bool = false,
    pens_size: usize = 0,
    canvas: ?*vector.Canvas = null,
    fonts: Fonts = .{},
    /// The scale the fonts were made at, in hundredths.
    fonts_scale: u32 = 0,
    /// The last picture made, kept aside while the window is sized, and
    /// its size.
    still: ?*rtg.Surface = null,
    still_width: i32 = 0,
    still_height: i32 = 0,
    /// The page of drives shown while not all of them have room
    /// (`Layout.driveRows`).
    drive_page: u32 = 0,

    pub fn free(view: *View) void {
        view.dropStill();
        view.closeFonts();
        view.vb.DisposeCanvas(view.canvas);
        view.canvas = null;
        view.freePens();
        view.vb.DisposePath(view.path);
    }

    fn freePens(view: *View) void {
        if (view.pens) |pens| view.sys.FreeVec(pens);
        if (view.backdrop) |pens| view.sys.FreeVec(pens);
        view.pens = null;
        view.backdrop = null;
        view.pens_size = 0;
    }

    /// The picture made as big as the gadget's box, and the pens and the
    /// canvas to match; false without the memory. A sizing is over: the
    /// picture kept aside for it goes.
    pub fn fit(view: *View) bool {
        view.dropStill();
        _ = view.ib.SetGadgetAttrsTagList(view.gadget, view.window, &[_]TagItem{
            .{ .tag = cv.CANVAS_Width, .data = 0 },
            .{ .tag = cv.CANVAS_Height, .data = 0 },
            .{},
        });
        var value: usize = 0;
        _ = view.ib.GetAttr(cv.CANVAS_RastPort, view.gadget, &value);
        view.rp = @ptrFromInt(value);
        _ = view.ib.GetAttr(cv.CANVAS_Width, view.gadget, &value);
        const width: i32 = @intCast(@max(value, 1));
        _ = view.ib.GetAttr(cv.CANVAS_Height, view.gadget, &value);
        const height: i32 = @intCast(@max(value, 1));
        if (width == view.width and height == view.height and view.canvas != null) return true;
        view.width = width;
        view.height = height;
        view.backdrop_drawn = false;
        view.vb.DisposeCanvas(view.canvas);
        view.canvas = null;
        const wanted: usize = @as(usize, @intCast(width)) * @as(usize, @intCast(height)) * @sizeOf(Pen);
        if (wanted != view.pens_size) {
            view.freePens();
            view.pens = @ptrCast(@alignCast(view.sys.AllocVec(wanted, exec.MEMF_ANY)));
            if (view.pens == null) return false;
            // Without the room for the backdrop, it is drawn at each look.
            view.backdrop = @ptrCast(@alignCast(view.sys.AllocVec(wanted, exec.MEMF_ANY)));
            view.pens_size = wanted;
        }
        const pens = view.pens orelse return false;
        view.canvas = view.vb.CreateCanvasTagList(&[_]TagItem{
            .{ .tag = vector.VCA_Pens, .data = @intFromPtr(pens) },
            .{ .tag = vector.VCA_Width, .data = @intCast(width) },
            .{ .tag = vector.VCA_Height, .data = @intCast(height) },
            .{},
        });
        return view.canvas != null;
    }

    /// A step of a sizing: the last picture shown stretched to the gadget's
    /// box, nothing drawn anew. The first step keeps the picture aside -
    /// the canvas still holds it at its size - and without the memory for
    /// that, each step shows what fits of it, as the canvas keeps it.
    pub fn stretch(view: *View) void {
        if (view.still == null and view.canvas != null) {
            var value: usize = 0;
            _ = view.ib.GetAttr(cv.CANVAS_BitMap, view.gadget, &value);
            if (value != 0) {
                const picture: *const rtg.Surface = @ptrFromInt(value);
                view.still = view.gb.AllocBitMapTagList(&[_]TagItem{
                    .{ .tag = graphics.BMTAG_Width, .data = @intCast(view.width) },
                    .{ .tag = graphics.BMTAG_Height, .data = @intCast(view.height) },
                    .{ .tag = graphics.BMTAG_Friend, .data = @intFromPtr(view.rp) },
                    .{},
                });
                if (view.still) |still| {
                    _ = view.gb.BltBitMap(picture, 0, 0, still, 0, 0, view.width, view.height);
                    view.still_width = view.width;
                    view.still_height = view.height;
                }
            }
        }
        _ = view.ib.SetGadgetAttrsTagList(view.gadget, view.window, &[_]TagItem{
            .{ .tag = cv.CANVAS_Width, .data = 0 },
            .{ .tag = cv.CANVAS_Height, .data = 0 },
            .{},
        });
        var value: usize = 0;
        _ = view.ib.GetAttr(cv.CANVAS_RastPort, view.gadget, &value);
        view.rp = @ptrFromInt(value);
        const still = view.still orelse return view.ib.QueueGadgetRefresh(view.gadget);
        _ = view.ib.GetAttr(cv.CANVAS_Width, view.gadget, &value);
        const width: i32 = @intCast(@max(value, 1));
        _ = view.ib.GetAttr(cv.CANVAS_Height, view.gadget, &value);
        const height: i32 = @intCast(@max(value, 1));
        view.gb.BitMapScale(still, &.{ .max_x = view.still_width, .max_y = view.still_height }, view.rp, &.{ .max_x = width, .max_y = height });
        view.ib.QueueGadgetRefresh(view.gadget);
    }

    fn dropStill(view: *View) void {
        view.gb.FreeBitMap(view.still);
        view.still = null;
    }

    // --- the fonts ------------------------------------------------------------------

    fn closeFonts(view: *View) void {
        // The RastPort let go of them first.
        if (view.width > 0) {
            if (view.screen_font) |font| graphics.SetFont(view.gb, view.rp, font);
        }
        inline for (.{ &view.fonts.huge, &view.fonts.title, &view.fonts.figure, &view.fonts.heading, &view.fonts.body, &view.fonts.small }) |slot| {
            if (slot.*) |font| view.gb.CloseFont(font);
            slot.* = null;
        }
        view.fonts_scale = 0;
    }

    /// The fonts made for `scale`, when they are not already.
    fn fontsFor(view: *View, scale: f32) void {
        const hundredths: u32 = @intFromFloat(scale * 100);
        if (hundredths == view.fonts_scale) return;
        view.closeFonts();
        view.fonts_scale = hundredths;
        const fonts = view.dfb orelse return;
        const system = view.ib.OpenSystemFont(sc.SYSFONT_DEFAULT) orelse return;
        defer view.gb.CloseFont(system);
        const name = system.node.name orelse return;
        const sizes = [_]struct { slot: *?*graphics.TextFont, rows: f32, style: graphics.FontStyle }{
            .{ .slot = &view.fonts.huge, .rows = 34, .style = graphics.FSF_BOLD },
            .{ .slot = &view.fonts.title, .rows = 19, .style = graphics.FSF_BOLD },
            .{ .slot = &view.fonts.figure, .rows = 16, .style = graphics.FSF_BOLD },
            .{ .slot = &view.fonts.heading, .rows = 13, .style = graphics.FSF_BOLD },
            .{ .slot = &view.fonts.body, .rows = 13, .style = 0 },
            .{ .slot = &view.fonts.small, .rows = 11, .style = 0 },
        };
        for (sizes) |size| {
            const rows: u16 = @intFromFloat(@max(size.rows * scale, 9));
            size.slot.* = fonts.OpenDiskFont(&.{ .name = name, .y_size = rows, .style = size.style });
        }
    }

    // --- the picture ------------------------------------------------------------------

    /// Everything drawn for `looks` and `drives`, and the gadget asked to
    /// show it. In a sizing - a look come in the middle of one - at the
    /// size the window has now.
    pub fn show(view: *View, looks: *const Looks, drives: *const Drives) void {
        if (view.still != null and !view.fit()) return;
        const canvas = view.canvas orelse return;
        const pens = view.pens orelse return;
        const layout = view.layoutNow();
        const scale = layout.scale;
        view.fontsFor(scale);
        const brush = Brush{ .vb = view.vb, .canvas = canvas, .path = view.path };
        const count = @as(usize, @intCast(view.width)) * @as(usize, @intCast(view.height));
        if (view.backdrop) |kept| {
            if (view.backdrop_drawn) {
                @memcpy(pens[0..count], kept[0..count]);
            } else {
                backdrop(&brush, layout, looks);
                @memcpy(kept[0..count], pens[0..count]);
                view.backdrop_drawn = true;
            }
        } else {
            backdrop(&brush, layout, looks);
        }
        processorFigures(&brush, layout, looks);
        loadCurve(&brush, layout, looks);
        memoryRing(&brush, layout, looks);
        heatBars(&brush, layout, looks);
        networkCurves(&brush, layout, looks);
        driveBars(&brush, layout, drives, view.drive_page);
        view.putDown(pens);
        var writer = Writer{ .view = view, .scale = scale };
        writer.processor(layout, looks);
        writer.system(layout, looks);
        writer.load(layout, looks);
        writer.memory(layout, looks);
        writer.heat(layout, looks);
        writer.network(layout, looks);
        writer.drives(layout, drives);
        view.ib.QueueGadgetRefresh(view.gadget);
    }

    /// The cards laid out for the canvas's size.
    fn layoutNow(view: *const View) Layout {
        const width: f32 = @floatFromInt(view.width);
        const height: f32 = @floatFromInt(view.height);
        const scale = @min(@max(@min(width / design_width, height / design_height), 0.5), 3);
        return Layout.of(width, height, scale);
    }

    /// A press of the picture let go of: on the line under the drives,
    /// while not all of them have room, the next page of them - after the
    /// last the first. True when the picture is to be drawn anew.
    pub fn clicked(view: *View, drives: *const Drives) bool {
        // While the window is sized, the picture shown is a stretched one.
        if (view.still != null) return false;
        var value: usize = 0;
        _ = view.ib.GetAttr(cv.CANVAS_X, view.gadget, &value);
        const x: f32 = @floatFromInt(@as(isize, @bitCast(value)));
        _ = view.ib.GetAttr(cv.CANVAS_Y, view.gadget, &value);
        const y: f32 = @floatFromInt(@as(isize, @bitCast(value)));
        const layout = view.layoutNow();
        const rows = layout.driveRows(drives.shown().len, view.drive_page);
        if (rows.pages == 1) return false;
        const area = layout.drives;
        const top = layout.driveRow(rows, rows.count);
        if (x < area.x or x >= area.right() or y < top or y >= top + rows.pitch) return false;
        view.drive_page = @intCast((rows.page + 1) % rows.pages);
        return true;
    }

    /// `tenths` of a percent as the locale writes a whole percent.
    fn percent(view: *const View, into: []u8, tenths: u32) [:0]const u8 {
        return view.text.format(into, .MSG_PERCENT, .{(tenths + 5) / 10});
    }

    /// A temperature in whole degrees, in the unit the locale measures in.
    fn degrees(view: *const View, line: *Line, millicelsius: i32) void {
        var buffer: [32]u8 = undefined;
        const value = figures.degrees(millicelsius, view.fahrenheit);
        const words = if (view.fahrenheit)
            view.text.format(&buffer, .MSG_DEGREES_F, .{value})
        else
            view.text.format(&buffer, .MSG_DEGREES_C, .{value});
        line.add(words);
    }

    /// The time up in days, hours and minutes.
    fn upTime(view: *const View, line: *Line, microseconds: u64) void {
        var buffer: [64]u8 = undefined;
        const up = figures.upOf(microseconds);
        const days: u32 = @intCast(@min(up.days, 999_999));
        const hours: u32 = @intCast(up.hours);
        const minutes: u32 = @intCast(up.minutes);
        const seconds: u32 = @intCast(up.seconds);
        const words = if (up.days > 1)
            view.text.format(&buffer, .MSG_UP_DAYS, .{ days, hours, minutes })
        else if (up.days == 1)
            view.text.format(&buffer, .MSG_UP_DAY, .{ hours, minutes })
        else if (up.hours > 0)
            view.text.format(&buffer, .MSG_UP_HOURS, .{ hours, minutes })
        else if (up.minutes > 0)
            view.text.format(&buffer, .MSG_UP_MINUTES, .{ minutes, seconds })
        else
            view.text.format(&buffer, .MSG_UP_SECONDS, .{seconds});
        line.add(words);
    }

    fn putDown(view: *View, pens: [*]Pen) void {
        view.gb.WritePixelArray(view.rp, @ptrCast(pens), @intCast(view.width * @sizeOf(Pen)), @intFromEnum(rtg.PixelFormat.bgra32), 0, 0, &.{
            .max_x = view.width,
            .max_y = view.height,
        });
    }
};

// --- what stays between looks -----------------------------------------------------------

/// The ground, the cards and their shadow, the machine's picture, and the
/// tracks and lines the figures are drawn on.
fn backdrop(brush: *const Brush, layout: Layout, looks: *const Looks) void {
    const scale = layout.scale;
    ground(brush, layout.width, layout.height);
    const cards = layout.cards();
    if (brush.layer(0.6)) {
        for (cards) |card| {
            brush.roundRect(card.x, card.y + 5 * scale, card.width, card.height, card_radius * scale);
            brush.fill(&draw.solid(rgb(draw.black, 1)));
        }
        brush.blur(9 * scale);
        brush.drop();
    }
    for (cards) |card| pane(brush, card, scale);

    // The machine.
    const kind = if (looks.machine) |named| named.kind else st.MACHINE_UNKNOWN;
    const box = layout.machineBox();
    if (brush.layer(0.45)) {
        machine.picture(brush, kind, .{ .x = box.x + 2 * scale, .y = box.y + 4 * scale, .size = box.size }, .shadow);
        brush.blur(3 * scale);
        brush.drop();
    }
    machine.picture(brush, kind, box, .picture);

    // The rings' tracks.
    for ([_]Circle{ layout.processorRing(), layout.memoryRing() }) |ring| {
        brush.circle(ring.x, ring.y, ring.radius);
        brush.strokeEnds(&draw.solid(rgb(white, 0.08)), ring.thick, vector.CAP_BUTT);
    }
    // Each core's track.
    const bars = layout.coreBars();
    for (0..looks.cores.len) |index| {
        const bar = coreBar(bars, index, looks.cores.len, scale);
        brush.roundRect(bar.x, bars.y, bar.width, bars.height, bar.radius);
        brush.fill(&draw.solid(rgb(white, 0.06)));
    }
    // The charts' lines.
    const load = layout.loadChart();
    for (0..5) |step| {
        const y = load.bottom() - @as(f32, @floatFromInt(step)) * load.height / 4;
        rule(brush, load.x, load.right(), y, if (step == 0 or step == 4) 0.12 else 0.06);
    }
    const network = layout.networkChart();
    for (0..3) |step| {
        const y = network.bottom() - @as(f32, @floatFromInt(step)) * network.height / 2;
        rule(brush, network.x, network.right(), y, if (step == 0) 0.12 else 0.06);
    }
}

/// The ground: deep blue-grey, darker downward, with a glow of blue at
/// its top left and of violet at its bottom right.
fn ground(brush: *const Brush, width: f32, height: f32) void {
    brush.roundRect(0, 0, width, height, 0);
    const shade = draw.two(rgb(0x1B2636, 1), rgb(0x0E131B, 1));
    brush.fill(&draw.linear(&shade, 0, 0, 0, height));
    const reach = @max(width, height);
    const blue_glow = draw.two(rgb(draw.blue.base, 0.22), rgb(draw.blue.base, 0));
    brush.circle(width * 0.12, 0, reach * 0.6);
    brush.fill(&draw.radial(&blue_glow, width * 0.12, 0, reach * 0.6));
    const violet_glow = draw.two(rgb(draw.violet.base, 0.16), rgb(draw.violet.base, 0));
    brush.circle(width, height, reach * 0.55);
    brush.fill(&draw.radial(&violet_glow, width, height, reach * 0.55));
}

const card_radius = 12;

/// A card: nearly opaque glass, lighter at its top, its edge catching the
/// light at the top.
fn pane(brush: *const Brush, area: Area, scale: f32) void {
    const radius = card_radius * scale;
    brush.roundRect(area.x, area.y, area.width, area.height, radius);
    const glass = draw.two(rgb(0x263349, 0.94), rgb(0x1C2637, 0.94));
    brush.fill(&draw.linear(&glass, 0, area.y, 0, area.bottom()));
    brush.roundRect(area.x + 0.5, area.y + 0.5, area.width - 1, area.height - 1, radius);
    const edge = draw.two(rgb(white, 0.2), rgb(white, 0.05));
    brush.strokeEnds(&draw.linear(&edge, 0, area.y, 0, area.bottom()), 1, vector.CAP_BUTT);
}

/// A line across a chart.
fn rule(brush: *const Brush, from: f32, to: f32, y: f32, alpha: f32) void {
    const at = @floor(y) + 0.5;
    brush.line(from, at, to, at);
    brush.strokeEnds(&draw.solid(rgb(white, alpha)), 1, vector.CAP_BUTT);
}

// --- the figures --------------------------------------------------------------------------

/// The processor's ring and each core's bar.
fn processorFigures(brush: *const Brush, layout: Layout, looks: *const Looks) void {
    const scale = layout.scale;
    const share = @as(f32, @floatFromInt(looks.load)) / 1000;
    ringArc(brush, layout.processorRing(), 0, share, draw.busyColour(share), true, vector.CAP_ROUND);
    const bars = layout.coreBars();
    for (looks.cores, 0..) |*core, index| {
        const bar = coreBar(bars, index, looks.cores.len, scale);
        const load = @as(f32, @floatFromInt(core.load)) / 1000;
        // A sliver even at rest, so a core is never missing.
        const tall = @max(bars.height * load, @min(bar.width, 3 * scale));
        const colour = draw.busyColour(load);
        const stops = draw.two(draw.lighter(colour, 0.35), colour);
        brush.roundRect(bar.x, bars.bottom() - tall, bar.width, tall, @min(bar.radius, tall / 2));
        brush.fill(&draw.linear(&stops, 0, bars.bottom() - tall, 0, bars.bottom()));
    }
}

/// An arc of a ring from `from` to `to` of a turn, in a gradient of
/// `colour` across it, over a soft glow of it when `glow`.
fn ringArc(brush: *const Brush, ring: Circle, from: f32, to: f32, colour: draw.Colour, glow: bool, cap: u32) void {
    if (to - from <= 0.0005) return;
    if (glow and brush.layer(0.5)) {
        if (brush.arc(ring.x, ring.y, ring.radius, from, to)) brush.strokeEnds(&draw.solid(colour), ring.thick, cap);
        brush.blur(ring.thick * 0.55);
        brush.drop();
    }
    const stops = draw.two(draw.lighter(colour, 0.45), colour);
    const paint = draw.linear(&stops, ring.x - ring.radius, ring.y - ring.radius, ring.x + ring.radius, ring.y + ring.radius);
    if (brush.arc(ring.x, ring.y, ring.radius, from, to)) brush.strokeEnds(&paint, ring.thick, cap);
}

/// The load of the last looks: a curve over a glow, the newest a dot.
fn loadCurve(brush: *const Brush, layout: Layout, looks: *const Looks) void {
    const chart = layout.loadChart();
    const history = &looks.load_history;
    const count: usize = history.count;
    if (count < 2) return;
    var points: [figures.max_history][2]f32 = undefined;
    const step = chart.width / @as(f32, figures.max_history - 1);
    for (points[0..count], 0..) |*point, index| {
        const value = @as(f32, @floatFromInt(history.at(@intCast(index)))) / 1000;
        point.* = .{ chart.right() - @as(f32, @floatFromInt(count - 1 - index)) * step, chart.bottom() - value * chart.height };
    }
    areaUnder(brush, points[0..count], chart, draw.blue, 0.45);
    const last = points[count - 1];
    brush.circle(last[0], last[1], 4.5 * layout.scale);
    brush.fill(&draw.solid(rgb(draw.blue.base, 1)));
    brush.circle(last[0], last[1], 2.2 * layout.scale);
    brush.fill(&draw.solid(rgb(white, 1)));
}

/// A curve through `points` in `tones`' light tone, the area under it
/// down to the chart's floor in its hue fading out.
fn areaUnder(brush: *const Brush, points: []const [2]f32, chart: Area, tones: draw.Tones, alpha: f32) void {
    const vb = brush.vb;
    smooth(vb, brush.begin(), points, chart);
    vb.LineTo(brush.path, points[points.len - 1][0], chart.bottom());
    vb.LineTo(brush.path, points[0][0], chart.bottom());
    vb.ClosePath(brush.path);
    const glow = draw.two(rgb(tones.base, alpha), rgb(tones.base, 0.02));
    brush.fill(&draw.linear(&glow, 0, chart.y, 0, chart.bottom()));
    smooth(vb, brush.begin(), points, chart);
    brush.stroke(&draw.solid(rgb(tones.light, 1)), 1.8 * @max(chart.height / 110, 0.6));
}

/// The memory's ring - the system's, the running tasks', what ended tasks
/// left - and the legend's marks.
fn memoryRing(brush: *const Brush, layout: Layout, looks: *const Looks) void {
    const memory = &looks.memory;
    const total = memory.total();
    if (!memory.walked or total == 0) return;
    const ring = layout.memoryRing();
    const parts = memoryParts(memory);
    var at: f32 = 0;
    for (parts, 0..) |part, index| {
        const share = @as(f32, @floatFromInt(part.bytes)) / @as(f32, @floatFromInt(total));
        if (part.tones != null and share > 0) {
            const to = at + share;
            // A hair between two parts.
            ringArc(brush, ring, at, @max(to - 0.004, at + 0.002), rgb(part.tones.?.base, 1), false, vector.CAP_BUTT);
            at = to;
        }
        const mark = layout.memoryLegend(index);
        brush.circle(mark.x + 5 * layout.scale, mark.y + mark.height / 2, 4.5 * layout.scale);
        const colour = if (part.tones) |tones| rgb(tones.base, 1) else rgb(white, 0.22);
        brush.fill(&draw.solid(colour));
    }
}

const MemoryPart = struct { id: Id, bytes: u64, tones: ?draw.Tones };

fn memoryParts(memory: *const looks_file.Memory) [4]MemoryPart {
    return .{
        .{ .id = .MSG_MEMORY_SYSTEM, .bytes = memory.system, .tones = draw.blue },
        .{ .id = .MSG_MEMORY_TASKS, .bytes = memory.tasks, .tones = draw.violet },
        .{ .id = .MSG_MEMORY_ENDED, .bytes = memory.ended, .tones = draw.red },
        .{ .id = .MSG_MEMORY_FREE, .bytes = memory.free, .tones = null },
    };
}

/// Each sensor's bar in the colour of its heat, a mark where it runs hot;
/// each fan's at the level it is turned to.
fn heatBars(brush: *const Brush, layout: Layout, looks: *const Looks) void {
    const scale = layout.scale;
    const area = layout.heat;
    const rows = layout.heatRows();
    const left = area.x + layout.pad;
    const across = area.width - 2 * layout.pad;
    const thick = 6 * scale;
    var row: u32 = 0;
    for (looks.sensors[0..looks.sensor_count]) |*sensor| {
        if (row == rows) return;
        const y = layout.heatRow(row) + 22 * scale;
        row += 1;
        brush.roundRect(left, y, across, thick, thick / 2);
        brush.fill(&draw.solid(rgb(white, 0.08)));
        const celsius = @as(f32, @floatFromInt(sensor.millicelsius)) / 1000;
        const top: f32 = if (sensor.critical_millicelsius > 30_000) @as(f32, @floatFromInt(sensor.critical_millicelsius)) / 1000 else 100;
        const share = @min(@max((celsius - 20) / (top - 20), 0.02), 1);
        const stops = draw.two(draw.heatColour(25), draw.heatColour(celsius));
        brush.roundRect(left, y, @max(across * share, thick), thick, thick / 2);
        brush.fill(&draw.linear(&stops, left, 0, left + @max(across * share, thick), 0));
        if (sensor.hot_millicelsius > 20_000) {
            const hot = @as(f32, @floatFromInt(sensor.hot_millicelsius)) / 1000;
            const x = left + across * @min(@max((hot - 20) / (top - 20), 0), 1);
            brush.line(x, y - 3 * scale, x, y + thick + 3 * scale);
            brush.strokeEnds(&draw.solid(rgb(white, 0.6)), 1.5 * scale, vector.CAP_BUTT);
        }
    }
    for (looks.fans[0..looks.fan_count]) |*fan| {
        if (row == rows) return;
        const y = layout.heatRow(row) + 22 * scale;
        row += 1;
        if (fan.flags & thermal.FANF_LEVEL == 0) continue;
        brush.roundRect(left, y, across, thick, thick / 2);
        brush.fill(&draw.solid(rgb(white, 0.08)));
        const share = @as(f32, @floatFromInt(@min(fan.percent, 100))) / 100;
        const stops = draw.two(rgb(draw.teal.light, 1), rgb(draw.teal.base, 1));
        brush.roundRect(left, y, @max(across * share, thick), thick, thick / 2);
        brush.fill(&draw.linear(&stops, left, 0, left + @max(across * share, thick), 0));
    }
}

/// The interface shown: its state's lamp, the marks of the two ways, and
/// what it received and sent over the last looks.
fn networkCurves(brush: *const Brush, layout: Layout, looks: *const Looks) void {
    const scale = layout.scale;
    const index = looks.shown orelse return;
    const link = &looks.links[index];
    const lamp = layout.networkLamp();
    brush.circle(lamp[0], lamp[1], 4.5 * scale);
    brush.fill(&draw.solid(rgb(if (!link.up) draw.red.base else if (link.address == 0) draw.yellow.base else draw.green.base, 1)));
    // The marks: down for what comes in, up for what goes out.
    for ([_]draw.Tones{ draw.teal, draw.orange }, 0..) |tones, direction| {
        const mark = layout.networkFigure(direction);
        const x = mark.x + 4 * scale;
        const y = mark.y + 7 * scale;
        const size = 4.5 * scale;
        const path = brush.begin();
        if (direction == looks_file.received) {
            brush.vb.MoveTo(path, x - size, y - size * 0.6);
            brush.vb.LineTo(path, x + size, y - size * 0.6);
            brush.vb.LineTo(path, x, y + size * 0.7);
        } else {
            brush.vb.MoveTo(path, x - size, y + size * 0.6);
            brush.vb.LineTo(path, x + size, y + size * 0.6);
            brush.vb.LineTo(path, x, y - size * 0.7);
        }
        brush.vb.ClosePath(path);
        brush.fill(&draw.solid(rgb(tones.base, 1)));
    }
    const chart = layout.networkChart();
    const top: f32 = @floatFromInt(networkTop(looks));
    for ([_]*const figures.Ring(u64){ &looks.received_history, &looks.sent_history }, [_]draw.Tones{ draw.teal, draw.orange }) |history, tones| {
        const count: usize = history.count;
        if (count < 2) continue;
        var points: [figures.max_history][2]f32 = undefined;
        const step = chart.width / @as(f32, figures.max_history - 1);
        for (points[0..count], 0..) |*point, at| {
            const value = @as(f32, @floatFromInt(history.at(@intCast(at)))) / top;
            point.* = .{ chart.right() - @as(f32, @floatFromInt(count - 1 - at)) * step, chart.bottom() - @min(value, 1) * chart.height };
        }
        areaUnder(brush, points[0..count], chart, tones, 0.32);
    }
}

/// The network chart's top: a round rate above the most of either way.
fn networkTop(looks: *const Looks) u64 {
    return figures.roundTop(@max(looks.received_history.most(), looks.sent_history.most()), 1000);
}

/// Each drive's bar: blue, orange from three quarters full, red from
/// nine tenths. While not all of them have room, the mark at the right of
/// the line under them that pages on: pointing down while more follow, up
/// on the last page.
fn driveBars(brush: *const Brush, layout: Layout, drives: *const Drives, page: u32) void {
    const scale = layout.scale;
    const area = layout.drives;
    const left = area.x + layout.pad;
    const across = area.width - 2 * layout.pad;
    const shown = drives.shown();
    const rows = layout.driveRows(shown.len, page);
    const below: f32 = (if (rows.compact) @as(f32, 18) else 21) * scale;
    const thick: f32 = (if (rows.compact) @as(f32, 5) else 7) * scale;
    for (shown[rows.first..][0..rows.count], 0..) |*drive, index| {
        const y = layout.driveRow(rows, index) + below;
        brush.roundRect(left, y, across, thick, thick / 2);
        brush.fill(&draw.solid(rgb(white, 0.08)));
        const share = @as(f32, @floatFromInt(figures.share(drive.used, drive.bytes))) / 1000;
        const tones = if (share >= 0.9) draw.red else if (share >= 0.75) draw.orange else draw.blue;
        const stops = draw.two(rgb(tones.light, 1), rgb(tones.base, 1));
        const filled = @max(across * share, thick);
        brush.roundRect(left, y, filled, thick, thick / 2);
        brush.fill(&draw.linear(&stops, left, 0, left + filled, 0));
    }
    if (rows.pages == 1) return;
    const x = area.right() - layout.pad - 5 * scale;
    const y = layout.driveRow(rows, rows.count) + rows.pitch / 2;
    const reach = 4 * scale;
    // The tip below the arms while more follow, above them on the last page.
    const tip: f32 = if (rows.page + 1 < rows.pages) reach / 2 else -reach / 2;
    const path = brush.begin();
    brush.vb.MoveTo(path, x - reach, y - tip);
    brush.vb.LineTo(path, x, y + tip);
    brush.vb.LineTo(path, x + reach, y - tip);
    brush.stroke(&draw.solid(rgb(draw.blue.light, 0.9)), 1.6 * scale);
}

/// A smooth curve through the points: a Catmull-Rom spline, as cubic
/// curves, its handles kept inside `chart` so the curve never leaves it.
fn smooth(vb: *VectorBase, path: *vector.Path, points: []const [2]f32, chart: Area) void {
    vb.MoveTo(path, points[0][0], points[0][1]);
    for (0..points.len - 1) |at| {
        const before = points[if (at == 0) 0 else at - 1];
        const from = points[at];
        const to = points[at + 1];
        const after = points[@min(at + 2, points.len - 1)];
        vb.CubicTo(
            path,
            from[0] + (to[0] - before[0]) / 6,
            inside(from[1] + (to[1] - before[1]) / 6, chart),
            to[0] - (after[0] - from[0]) / 6,
            inside(to[1] - (after[1] - from[1]) / 6, chart),
            to[0],
            to[1],
        );
    }
}

fn inside(y: f32, chart: Area) f32 {
    return @min(@max(y, chart.y), chart.bottom());
}

// --- where everything goes ---------------------------------------------------------------

const Area = struct {
    x: f32,
    y: f32,
    width: f32,
    height: f32,

    fn right(area: Area) f32 {
        return area.x + area.width;
    }

    fn bottom(area: Area) f32 {
        return area.y + area.height;
    }
};

const Circle = struct { x: f32, y: f32, radius: f32, thick: f32 };

/// From one drive's row to the next, in the design's pixels: a drive in
/// three lines, or in two.
const roomy_pitch = 46;
const compact_pitch = 30;

/// Which drives the card shows, and how.
const DriveRows = struct {
    /// From one row's top to the next's.
    pitch: f32,
    /// Two lines a drive: its name and figures, and its bar.
    compact: bool = false,
    /// The first drive shown, and how many are.
    first: usize = 0,
    count: usize = 0,
    /// The pages of drives, 1 while all of them are shown, and the one
    /// shown.
    pages: usize = 1,
    page: usize = 0,
};

/// How many rows `pitch` apart have room in `room`.
fn rowsIn(room: f32, pitch: f32) usize {
    return @intFromFloat(@max(@floor(room / pitch), 0));
}

/// One core's bar among `count` across `bars`.
const Bar = struct { x: f32, width: f32, radius: f32 };

fn coreBar(bars: Area, index: usize, count: usize, scale: f32) Bar {
    const slot = bars.width / @as(f32, @floatFromInt(@max(count, 1)));
    const width = @max(@min(slot * 0.62, 24 * scale), 1);
    return .{
        .x = bars.x + slot * @as(f32, @floatFromInt(index)) + (slot - width) / 2,
        .width = width,
        .radius = @min(width / 2, 4 * scale),
    };
}

const Layout = struct {
    scale: f32,
    width: f32,
    height: f32,
    /// Inside a card, from its edges.
    pad: f32,
    processor: Area,
    system: Area,
    load: Area,
    memory: Area,
    heat: Area,
    network: Area,
    drives: Area,

    fn of(width: f32, height: f32, scale: f32) Layout {
        const margin = 14 * scale;
        const gap = 12 * scale;
        const column = @max((width - 2 * margin - 2 * gap) / 3, 60 * scale);
        const wide = 2 * column + gap;
        const top_height = 232 * scale;
        const middle_height = 168 * scale;
        const middle_y = margin + top_height + gap;
        const bottom_y = middle_y + middle_height + gap;
        const bottom_height = @max(height - margin - bottom_y, 150 * scale);
        const right_x = margin + wide + gap;
        return .{
            .scale = scale,
            .width = width,
            .height = height,
            .pad = 16 * scale,
            .processor = .{ .x = margin, .y = margin, .width = wide, .height = top_height },
            .system = .{ .x = right_x, .y = margin, .width = column, .height = top_height },
            .load = .{ .x = margin, .y = middle_y, .width = wide, .height = middle_height },
            .memory = .{ .x = right_x, .y = middle_y, .width = column, .height = middle_height },
            .heat = .{ .x = margin, .y = bottom_y, .width = column, .height = bottom_height },
            .network = .{ .x = margin + column + gap, .y = bottom_y, .width = column, .height = bottom_height },
            .drives = .{ .x = right_x, .y = bottom_y, .width = column, .height = bottom_height },
        };
    }

    fn cards(layout: Layout) [7]Area {
        return .{ layout.processor, layout.system, layout.load, layout.memory, layout.heat, layout.network, layout.drives };
    }

    /// Where a card's figures start, under its title.
    fn below(layout: Layout, area: Area) f32 {
        return area.y + 38 * layout.scale;
    }

    // --- the processor -----------------------------------------------------------

    fn processorRing(layout: Layout) Circle {
        const scale = layout.scale;
        const area = layout.processor;
        const radius = 62 * scale;
        const thick = 13 * scale;
        const top = area.y + 36 * scale;
        return .{
            .x = area.x + layout.pad + 8 * scale + radius + thick / 2,
            .y = top + (area.bottom() - top - layout.pad * 0.5) / 2,
            .radius = radius,
            .thick = thick,
        };
    }

    /// Where the processor's words and the cores' bars go: right of the
    /// ring.
    fn processorText(layout: Layout) f32 {
        const ring = layout.processorRing();
        return ring.x + ring.radius + ring.thick / 2 + 30 * layout.scale;
    }

    fn coreBars(layout: Layout) Area {
        const area = layout.processor;
        const left = layout.processorText();
        const top = area.y + 140 * layout.scale;
        return .{ .x = left, .y = top, .width = @max(area.right() - layout.pad - left, 1), .height = @max(area.bottom() - layout.pad - top, 1) };
    }

    // --- the system ----------------------------------------------------------------

    fn machineBox(layout: Layout) machine.Box {
        return .{ .x = layout.system.x + layout.pad, .y = layout.system.y + 38 * layout.scale, .size = 58 * layout.scale };
    }

    // --- the load ---------------------------------------------------------------------

    fn loadChart(layout: Layout) Area {
        const area = layout.load;
        const left = area.x + layout.pad + 40 * layout.scale;
        const top = area.y + 44 * layout.scale;
        return .{ .x = left, .y = top, .width = @max(area.right() - layout.pad - left, 1), .height = @max(area.bottom() - layout.pad - top, 1) };
    }

    // --- the memory ------------------------------------------------------------------

    fn memoryRing(layout: Layout) Circle {
        const scale = layout.scale;
        const area = layout.memory;
        const radius = 46 * scale;
        const thick = 13 * scale;
        const top = area.y + 34 * scale;
        return .{
            .x = area.x + layout.pad + 2 * scale + radius + thick / 2,
            .y = top + (area.bottom() - top - layout.pad * 0.25) / 2,
            .radius = radius,
            .thick = thick,
        };
    }

    /// Row `index` of the memory's legend, right of its ring.
    fn memoryLegend(layout: Layout, index: usize) Area {
        const scale = layout.scale;
        const ring = layout.memoryRing();
        const left = ring.x + ring.radius + ring.thick / 2 + 18 * scale;
        const rows = 4;
        const row = 24 * scale;
        const top = ring.y - row * rows / 2;
        return .{ .x = left, .y = top + @as(f32, @floatFromInt(index)) * row, .width = @max(layout.memory.right() - layout.pad - left, 1), .height = row };
    }

    // --- the temperatures --------------------------------------------------------------

    fn heatRow(layout: Layout, row: u32) f32 {
        return layout.below(layout.heat) + @as(f32, @floatFromInt(row)) * 36 * layout.scale;
    }

    /// How many sensors and fans have room.
    fn heatRows(layout: Layout) u32 {
        const room = layout.heat.bottom() - layout.pad * 0.5 - layout.below(layout.heat);
        return @intFromFloat(@max(@floor(room / (36 * layout.scale)), 0));
    }

    // --- the network ---------------------------------------------------------------------

    /// The state's lamp, before the interface's name.
    fn networkLamp(layout: Layout) [2]f32 {
        return .{ layout.network.x + layout.pad + 5 * layout.scale, layout.below(layout.network) + 9 * layout.scale };
    }

    /// Where the figure of each way goes: received on the left, sent on
    /// the right.
    fn networkFigure(layout: Layout, direction: usize) Area {
        const area = layout.network;
        const half = (area.width - 2 * layout.pad) / 2;
        return .{ .x = area.x + layout.pad + @as(f32, @floatFromInt(direction)) * half, .y = layout.below(area) + 46 * layout.scale, .width = half, .height = 36 * layout.scale };
    }

    fn networkChart(layout: Layout) Area {
        const area = layout.network;
        const top = layout.below(area) + 88 * layout.scale;
        return .{ .x = area.x + layout.pad, .y = top, .width = @max(area.width - 2 * layout.pad, 1), .height = @max(area.bottom() - layout.pad - top, 8 * layout.scale) };
    }

    // --- the drives ------------------------------------------------------------------------

    /// The top of the drives' row `row`.
    fn driveRow(layout: Layout, rows: DriveRows, row: usize) f32 {
        return layout.below(layout.drives) + @as(f32, @floatFromInt(row)) * rows.pitch;
    }

    /// How `count` drives are shown: in three lines each while all of
    /// them have room so, else in two; and when not all have room even
    /// then, as many as have but one at a time - page `page` of them, after
    /// the last the first again - with a line under them that pages on.
    fn driveRows(layout: Layout, count: usize, page: u32) DriveRows {
        const room = layout.drives.bottom() - layout.pad * 0.5 - layout.below(layout.drives);
        const roomy = roomy_pitch * layout.scale;
        if (count <= rowsIn(room, roomy)) return .{ .pitch = roomy, .count = count };
        const pitch = compact_pitch * layout.scale;
        const fits = rowsIn(room, pitch);
        if (count <= fits) return .{ .pitch = pitch, .compact = true, .count = count };
        const per_page = @max(fits, 2) - 1;
        const pages = (count + per_page - 1) / per_page;
        const shown = @as(usize, page) % pages;
        const first = shown * per_page;
        return .{ .pitch = pitch, .compact = true, .first = first, .count = @min(per_page, count - first), .pages = pages, .page = shown };
    }
};

// --- the words -----------------------------------------------------------------------------

/// Words written over the picture, each over its shadow.
const Writer = struct {
    view: *View,
    scale: f32,

    const Align = enum { left, right, centre };

    fn wear(writer: *Writer, font: ?*graphics.TextFont) void {
        const chosen = font orelse writer.view.screen_font orelse return;
        writer.view.gb.SetRPAttrs(writer.view.rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(chosen) }, .{} });
    }

    fn attr(writer: *Writer, tag: utility.Tag) i32 {
        var value: usize = 0;
        writer.view.gb.GetRPAttrs(writer.view.rp, &[_]TagItem{ .{ .tag = tag, .data = @intFromPtr(&value) }, .{} });
        return @intCast(value);
    }

    /// The first of `choices` that `words` fit `room` in, else the last:
    /// a long name steps down a size before it is cut.
    fn fitting(writer: *Writer, choices: []const ?*graphics.TextFont, words: [*:0]const u8, room: f32) ?*graphics.TextFont {
        const count = lengthOf(words);
        for (choices) |font| {
            writer.wear(font);
            const width: f32 = @floatFromInt(writer.view.gb.TextLength(writer.view.rp, words, count));
            if (width <= room) return font;
        }
        return choices[choices.len - 1];
    }

    /// How tall a line of `font` is.
    fn heightOf(writer: *Writer, font: ?*graphics.TextFont) f32 {
        writer.wear(font);
        return @floatFromInt(writer.attr(graphics.RPTAG_FontHeight));
    }

    /// How far under a line's top `font` writes on its baseline.
    fn baselineOf(writer: *Writer, font: ?*graphics.TextFont) f32 {
        writer.wear(font);
        return @floatFromInt(writer.attr(graphics.RPTAG_FontBaseline));
    }

    /// How wide `words` come out in `font`.
    fn widthOf(writer: *Writer, font: ?*graphics.TextFont, words: [*:0]const u8) f32 {
        writer.wear(font);
        return @floatFromInt(writer.view.gb.TextLength(writer.view.rp, words, lengthOf(words)));
    }

    /// `words` in white; see `sayIn`.
    fn say(writer: *Writer, font: ?*graphics.TextFont, words: [*:0]const u8, x: f32, y: f32, alignment: Align, alpha: f32, room: f32) f32 {
        return writer.sayIn(font, words, x, y, alignment, white, alpha, room);
    }

    /// `words` in `font` and `colour` with their top at `y`, from `x` as
    /// `alignment` says, at most `room` wide (0: any); how wide they came
    /// out.
    fn sayIn(writer: *Writer, font: ?*graphics.TextFont, words: [*:0]const u8, x: f32, y: f32, alignment: Align, colour: u32, alpha: f32, room: f32) f32 {
        const view = writer.view;
        const gb = view.gb;
        const rp = view.rp;
        const count = lengthOf(words);
        if (count == 0) return 0;
        writer.wear(font);
        var width: f32 = @floatFromInt(gb.TextLength(rp, words, count));
        if (room > 0) width = @min(width, room);
        const left: f32 = switch (alignment) {
            .left => x,
            .right => x - width,
            .centre => x - width / 2,
        };
        const baseline = y + @as(f32, @floatFromInt(writer.attr(graphics.RPTAG_FontBaseline)));
        const shadow: i32 = @intFromFloat(@max(@round(writer.scale), 1));
        const opacity: u8 = @intFromFloat(@min(@max(alpha, 0), 1) * 255);
        const red: u8 = @intCast((colour >> 16) & 0xFF);
        const green: u8 = @intCast((colour >> 8) & 0xFF);
        const blue: u8 = @intCast(colour & 0xFF);
        const pens = [2]Pen{ graphics.penARGB(opacity / 2, 0, 0, 0), graphics.penARGB(opacity, red, green, blue) };
        for (pens, [2]i32{ shadow, 0 }) |pen, offset| {
            gb.SetRPAttrs(rp, &[_]TagItem{
                .{ .tag = graphics.RPTAG_APen, .data = pen },
                .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 | graphics.DRMD_BLEND },
                .{},
            });
            gb.Move(rp, @as(i32, @intFromFloat(left)) + offset, @as(i32, @intFromFloat(baseline)) + offset);
            if (room > 0) {
                _ = gb.TextFitted(rp, words, count, @intFromFloat(@max(room, 1)));
            } else {
                gb.Text(rp, words, count);
            }
        }
        return width;
    }

    /// A card's title, at its top left.
    fn heading(writer: *Writer, area: Area, id: Id) void {
        const pad = 16 * writer.scale;
        _ = writer.say(writer.view.fonts.heading, writer.view.text.get(id), area.x + pad, area.y + 13 * writer.scale, .left, 0.62, @max(area.width - 2 * pad, 1));
    }

    /// Words in the middle of what is left of a card under its title.
    fn middle(writer: *Writer, area: Area, words: [*:0]const u8) void {
        const top = area.y + 38 * writer.scale;
        const y = top + (area.bottom() - top) / 2 - writer.heightOf(writer.view.fonts.body) / 2;
        _ = writer.say(writer.view.fonts.body, words, area.x + area.width / 2, y, .centre, 0.55, @max(area.width - 32 * writer.scale, 1));
    }

    // --- the cards -------------------------------------------------------------------

    fn processor(writer: *Writer, layout: Layout, looks: *const Looks) void {
        const view = writer.view;
        const fonts = &view.fonts;
        const scale = layout.scale;
        const area = layout.processor;
        writer.heading(area, .MSG_CARD_PROCESSOR);
        // The load in the ring.
        const ring = layout.processorRing();
        var buffer: [48]u8 = undefined;
        const load_words = view.percent(&buffer, looks.load);
        const big = writer.heightOf(fonts.huge);
        _ = writer.say(fonts.huge, load_words.ptr, ring.x, ring.y - big / 2 - 7 * scale, .centre, 1, ring.radius * 1.6);
        _ = writer.say(fonts.small, view.text.get(.MSG_LOAD), ring.x, ring.y + big / 2 - 4 * scale, .centre, 0.6, ring.radius * 1.4);
        // Its name, its cores, and the figures.
        const left = layout.processorText();
        const room = @max(area.right() - layout.pad - left, 1);
        const name: [*:0]const u8 = if (looks.processor.length > 0) looks.processor.text() else view.text.get(.MSG_UNKNOWN);
        _ = writer.say(writer.fitting(&.{ fonts.title, fonts.figure }, name, room), name, left, area.y + 36 * scale, .left, 1, room);
        var cores_line = Line{};
        const cores: u32 = @intCast(looks.cores.len);
        if (cores == 1) {
            cores_line.addZ(view.text.get(.MSG_ONE_CORE));
        } else {
            cores_line.add(view.text.format(&buffer, .MSG_CORES, .{cores}));
        }
        if (looks.chip_name) |chip| {
            if (looks.machine == null) {
                cores_line.add("  \u{B7}  ");
                cores_line.addZ(chip);
            }
        }
        _ = writer.say(fonts.body, cores_line.text(), left, area.y + 62 * scale, .left, 0.66, room);
        // Speed, power, temperature: those there are, side by side.
        var shown: [3]Line = .{ .{}, .{}, .{} };
        var labels: [3]Id = undefined;
        var count: usize = 0;
        if (looks.mhz != 0 or looks.clock_hz != 0) {
            figures.clock(&shown[count], if (looks.mhz != 0) looks.mhz else looks.clock_hz / 1_000_000, view.point);
            labels[count] = .MSG_SPEED;
            count += 1;
        }
        if (looks.milliwatts) |milliwatts| {
            shown[count].hundredths(milliwatts / 10, if (milliwatts >= 100_000) 0 else 1, view.point);
            shown[count].add(" W");
            labels[count] = .MSG_POWER;
            count += 1;
        }
        if (looks.processor_sensor) |sensor| {
            view.degrees(&shown[count], looks.sensors[sensor].millicelsius);
            labels[count] = .MSG_TEMPERATURE;
            count += 1;
        }
        const column = room / 3;
        for (shown[0..count], labels[0..count], 0..) |*figure, label, index| {
            const x = left + column * @as(f32, @floatFromInt(index));
            _ = writer.say(fonts.small, view.text.get(label), x, area.y + 88 * scale, .left, 0.55, column - 8 * scale);
            _ = writer.say(fonts.figure, figure.text(), x, area.y + 104 * scale, .left, 1, column - 8 * scale);
        }
    }

    fn system(writer: *Writer, layout: Layout, looks: *const Looks) void {
        const view = writer.view;
        const fonts = &view.fonts;
        const scale = layout.scale;
        const area = layout.system;
        writer.heading(area, .MSG_CARD_SYSTEM);
        const box = layout.machineBox();
        const left = box.x + box.size + 14 * scale;
        const room = @max(area.right() - layout.pad - left, 1);
        // Who made it and what it is.
        var maker = Line{};
        var model = Line{};
        var about = Line{};
        const named = if (looks.machine) |found| (found.maker[0] != 0 or found.model[0] != 0) else false;
        if (named) {
            const found = looks.machine.?;
            maker.addField(&found.maker);
            model.addField(if (found.model[0] != 0) &found.model else &found.maker);
            if (kindWords(found.kind)) |id| about.addZ(view.text.get(id));
            if (found.version[0] != 0) {
                if (about.length > 0) about.add("  \u{B7}  ");
                about.addField(&found.version);
            }
        } else {
            if (looks.chip_name) |chip| maker.addZ(chip);
            if (looks.board_name) |board| model.addZ(board) else model.add(sdk.release.NAME);
        }
        _ = writer.say(fonts.body, maker.text(), left, area.y + 40 * scale, .left, 0.6, room);
        _ = writer.say(writer.fitting(&.{ fonts.title, fonts.figure }, model.text(), room), model.text(), left, area.y + 56 * scale, .left, 1, room);
        _ = writer.say(fonts.small, about.text(), left, area.y + 80 * scale, .left, 0.55, room);

        // The rows.
        var rows = Rows{ .writer = writer, .area = area, .layout = layout };
        if (named) {
            const found = looks.machine.?;
            var board = Line{};
            // The maker once: not before a name that names it again, as
            // all of it or as its first word ("GMKtec" and "GMKtec").
            const board_maker: [*:0]const u8 = @ptrCast(&found.board_maker);
            const board_model: [*:0]const u8 = @ptrCast(&found.board_model);
            const maker_length = lengthOf(board_maker);
            const named_again = maker_length != 0 and looks.ub.Strnicmp(board_model, board_maker, @intCast(maker_length)) == 0 and
                (board_model[maker_length] == 0 or board_model[maker_length] == ' ');
            if (!named_again) board.addField(&found.board_maker);
            if (found.board_model[0] != 0) {
                if (board.length > 0) board.add(" ");
                board.addField(&found.board_model);
            }
            if (board.length > 0) rows.add(.MSG_BOARD, board.text());
            var firmware = Line{};
            firmware.addField(&found.firmware_vendor);
            if (found.firmware_version[0] != 0) {
                if (firmware.length > 0) firmware.add(" ");
                firmware.addField(&found.firmware_version);
            }
            if (found.firmware_year != 0) {
                if (firmware.length > 0) firmware.add(", ");
                firmware.number(found.firmware_year);
            }
            if (firmware.length > 0) rows.add(.MSG_FIRMWARE, firmware.text());
            if (found.memory_bytes != 0) {
                var installed = Line{};
                figures.amount(&installed, found.memory_bytes, view.point);
                if (found.memory_kind[0] != 0) {
                    installed.add(" ");
                    installed.addField(&found.memory_kind);
                }
                if (found.memory_speed != 0) {
                    installed.add("  \u{B7}  ");
                    installed.number(found.memory_speed);
                    installed.add(" MT/s");
                }
                rows.add(.MSG_INSTALLED, installed.text());
            }
        }
        if (looks.release) |release| rows.add(.MSG_RELEASE, release);
        var kernel = Line{};
        kernel.add("exec.library ");
        kernel.number(looks.kernel_version);
        kernel.add(".");
        kernel.number(looks.kernel_revision);
        if (!named) rows.add(.MSG_KERNEL, kernel.text());
        if (looks.host[0] != 0) rows.add(.MSG_HOST, &looks.host);
        var up = Line{};
        view.upTime(&up, looks.up_us);
        rows.add(.MSG_UP, up.text());
    }

    fn load(writer: *Writer, layout: Layout, looks: *const Looks) void {
        const view = writer.view;
        const fonts = &view.fonts;
        const scale = layout.scale;
        const area = layout.load;
        writer.heading(area, .MSG_CARD_LOAD);
        var buffer: [48]u8 = undefined;
        const now = view.percent(&buffer, looks.load);
        _ = writer.say(fonts.figure, now.ptr, area.right() - layout.pad, area.y + 11 * scale, .right, 1, 0);
        const chart = layout.loadChart();
        const small = writer.heightOf(fonts.small);
        for ([_]u32{ 0, 500, 1000 }) |tenths| {
            const y = chart.bottom() - @as(f32, @floatFromInt(tenths)) / 1000 * chart.height;
            var mark: [48]u8 = undefined;
            const words = view.percent(&mark, tenths);
            _ = writer.say(fonts.small, words.ptr, chart.x - 8 * scale, y - small / 2, .right, 0.45, 0);
        }
    }

    fn memory(writer: *Writer, layout: Layout, looks: *const Looks) void {
        const view = writer.view;
        const fonts = &view.fonts;
        const scale = layout.scale;
        const area = layout.memory;
        writer.heading(area, .MSG_CARD_MEMORY);
        const memory_now = &looks.memory;
        if (!memory_now.walked) return;
        const ring = layout.memoryRing();
        var total = Line{};
        figures.amount(&total, memory_now.total(), view.point);
        const figure_height = writer.heightOf(fonts.figure);
        _ = writer.say(fonts.figure, total.text(), ring.x, ring.y - figure_height / 2 - 6 * scale, .centre, 1, ring.radius * 1.6);
        _ = writer.say(fonts.small, view.text.get(.MSG_MEMORY_TOTAL), ring.x, ring.y + figure_height / 2 - 4 * scale, .centre, 0.6, ring.radius * 1.5);
        const body = writer.heightOf(fonts.body);
        for (memoryParts(memory_now), 0..) |part, index| {
            const row = layout.memoryLegend(index);
            var amount = Line{};
            figures.amount(&amount, part.bytes, view.point);
            const y = row.y + row.height / 2 - body / 2;
            const amount_width = writer.say(fonts.body, amount.text(), row.right(), y, .right, 0.85, 0);
            _ = writer.say(fonts.body, view.text.get(part.id), row.x + 15 * scale, y, .left, 1, @max(row.width - 15 * scale - amount_width - 8 * scale, 1));
        }
    }

    fn heat(writer: *Writer, layout: Layout, looks: *const Looks) void {
        const view = writer.view;
        const fonts = &view.fonts;
        const area = layout.heat;
        writer.heading(area, .MSG_CARD_TEMPERATURES);
        if (looks.sensor_count == 0 and looks.fan_count == 0) return writer.middle(area, view.text.get(.MSG_NO_SENSORS));
        const rows = layout.heatRows();
        const left = area.x + layout.pad;
        const right = area.right() - layout.pad;
        var row: u32 = 0;
        for (looks.sensors[0..looks.sensor_count]) |*sensor| {
            if (row == rows) return;
            const y = layout.heatRow(row);
            row += 1;
            var value = Line{};
            view.degrees(&value, sensor.millicelsius);
            const value_width = writer.say(fonts.figure, value.text(), right, y, .right, 1, 0);
            const name: [*:0]const u8 = if (sensor.name[0] != 0) &sensor.name else view.text.get(.MSG_SENSOR);
            _ = writer.say(fonts.body, name, left, y + 2 * layout.scale, .left, 0.85, @max(right - left - value_width - 10 * layout.scale, 1));
        }
        for (looks.fans[0..looks.fan_count]) |*fan| {
            if (row == rows) return;
            const y = layout.heatRow(row);
            row += 1;
            var buffer: [48]u8 = undefined;
            const value = if (fan.flags & thermal.FANF_SPEED != 0)
                view.text.format(&buffer, .MSG_FAN_RPM, .{fan.rpm})
            else
                view.percent(&buffer, @min(fan.percent, 100) * 10);
            const value_width = writer.say(fonts.figure, value.ptr, right, y, .right, 1, 0);
            const name: [*:0]const u8 = if (fan.name[0] != 0) &fan.name else view.text.get(.MSG_FAN);
            _ = writer.say(fonts.body, name, left, y + 2 * layout.scale, .left, 0.85, @max(right - left - value_width - 10 * layout.scale, 1));
        }
    }

    fn network(writer: *Writer, layout: Layout, looks: *const Looks) void {
        const view = writer.view;
        const fonts = &view.fonts;
        const scale = layout.scale;
        const area = layout.network;
        writer.heading(area, .MSG_CARD_NETWORK);
        const index = looks.shown orelse return writer.middle(area, view.text.get(.MSG_NO_NETWORK));
        const link = &looks.links[index];
        const top = layout.below(area);
        const left = area.x + layout.pad + 16 * scale;
        const right = area.right() - layout.pad;
        // Its name and speed; its address or its state under them.
        var speed = Line{};
        if (link.speed != 0) figures.linkSpeed(&speed, link.speed, view.point);
        const speed_width = writer.say(fonts.small, speed.text(), right, top + 3 * scale, .right, 0.6, 0);
        _ = writer.say(fonts.figure, &link.name, left, top, .left, 1, @max(right - left - speed_width - 8 * scale, 1));
        var address = Line{};
        if (!link.up) {
            address.addZ(view.text.get(.MSG_LINK_DOWN));
        } else if (link.address == 0) {
            address.addZ(view.text.get(.MSG_NO_ADDRESS));
        } else {
            ipv4(&address, link.address);
        }
        _ = writer.say(fonts.body, address.text(), area.x + layout.pad, top + 22 * scale, .left, 0.7, right - area.x - layout.pad);
        // Each way now.
        for ([_]Id{ .MSG_RECEIVED, .MSG_SENT }, [_]u32{ draw.teal.light, draw.orange.light }, 0..) |label, colour, direction| {
            const place = layout.networkFigure(direction);
            _ = writer.sayIn(fonts.small, view.text.get(label), place.x + 12 * scale, place.y, .left, colour, 0.9, place.width - 14 * scale);
            var rate = Line{};
            figures.rate(&rate, link.rate[direction], view.point);
            _ = writer.say(fonts.figure, rate.text(), place.x, place.y + 15 * scale, .left, 1, place.width - 6 * scale);
        }
        // The chart's top.
        const chart = layout.networkChart();
        var top_rate = Line{};
        figures.rate(&top_rate, networkTop(looks), view.point);
        _ = writer.say(fonts.small, top_rate.text(), chart.right(), chart.y + 2 * scale, .right, 0.45, 0);
    }

    fn drives(writer: *Writer, layout: Layout, found: *const Drives) void {
        const view = writer.view;
        const fonts = &view.fonts;
        const scale = layout.scale;
        const area = layout.drives;
        writer.heading(area, .MSG_CARD_DRIVES);
        if (found.walks == 0) return writer.middle(area, view.text.get(.MSG_DRIVES_ASKED));
        const shown = found.shown();
        if (shown.len == 0) return writer.middle(area, view.text.get(.MSG_NO_DRIVES));
        const rows = layout.driveRows(shown.len, view.drive_page);
        const left = area.x + layout.pad;
        const right = area.right() - layout.pad;
        for (shown[rows.first..][0..rows.count], 0..) |*drive, index| {
            const y = layout.driveRow(rows, index);
            if (rows.compact) writer.driveLine(drive, left, right, y) else writer.driveLines(drive, left, right, y);
        }
        if (rows.pages == 1) return;
        // The line that pages on, in the colour of what is clicked.
        const after = shown.len - rows.first - rows.count;
        var words: [64]u8 = undefined;
        const said: [*:0]const u8 = if (after > 0)
            view.text.format(&words, .MSG_DRIVES_MORE, .{@as(u32, @intCast(after))}).ptr
        else
            view.text.get(.MSG_DRIVES_BACK);
        const y = layout.driveRow(rows, rows.count) + (rows.pitch - writer.heightOf(fonts.body)) / 2;
        _ = writer.sayIn(fonts.body, said, left, y, .left, draw.blue.light, 0.95, @max(right - left - 18 * scale, 1));
    }

    /// A drive in three lines: its name and how full it is, its bar
    /// (`driveBars`), and what is free of all it holds.
    fn driveLines(writer: *Writer, drive: *const Drive, left: f32, right: f32, y: f32) void {
        const view = writer.view;
        const fonts = &view.fonts;
        const scale = writer.scale;
        var buffer: [48]u8 = undefined;
        const full = view.percent(&buffer, figures.share(drive.used, drive.bytes));
        const full_width = writer.say(fonts.body, full.ptr, right, y + 1 * scale, .right, 0.85, 0);
        const name = driveName(drive);
        _ = writer.say(fonts.figure, name.text(), left, y, .left, 1, @max(right - left - full_width - 8 * scale, 1));
        var free_amount = Line{};
        figures.amount(&free_amount, drive.bytes - drive.used, view.point);
        var total_amount = Line{};
        figures.amount(&total_amount, drive.bytes, view.point);
        var words: [96]u8 = undefined;
        const said = view.text.format(&words, .MSG_DRIVE_FREE, .{ free_amount.text(), total_amount.text() });
        _ = writer.say(fonts.small, said.ptr, left, y + 31 * scale, .left, 0.6, right - left);
    }

    /// A drive in two lines: its name, what is free and how full it is,
    /// over its bar (`driveBars`). The name keeps two fifths of the line;
    /// what is free is said with the drive's size where there is room for
    /// that, without it where there is room for that alone, else not.
    fn driveLine(writer: *Writer, drive: *const Drive, left: f32, right: f32, y: f32) void {
        const view = writer.view;
        const fonts = &view.fonts;
        const gap = 10 * writer.scale;
        var buffer: [48]u8 = undefined;
        const full = view.percent(&buffer, figures.share(drive.used, drive.bytes));
        const full_width = writer.say(fonts.body, full.ptr, right, y, .right, 0.85, 0);
        const name = driveName(drive);
        const line = right - left;
        var name_room = line - full_width - gap;
        const free_room = name_room - @min(writer.widthOf(fonts.heading, name.text()), line * 0.4) - gap;
        var free_amount = Line{};
        figures.amount(&free_amount, drive.bytes - drive.used, view.point);
        var total_amount = Line{};
        figures.amount(&total_amount, drive.bytes, view.point);
        var long_words: [96]u8 = undefined;
        var short_words: [96]u8 = undefined;
        const choices = [2][*:0]const u8{
            view.text.format(&long_words, .MSG_DRIVE_FREE, .{ free_amount.text(), total_amount.text() }).ptr,
            view.text.format(&short_words, .MSG_DRIVE_FREE_SHORT, .{free_amount.text()}).ptr,
        };
        // On the percent's baseline.
        const lower = writer.baselineOf(fonts.body) - writer.baselineOf(fonts.small);
        for (choices) |words| {
            const width = writer.widthOf(fonts.small, words);
            if (width > free_room) continue;
            _ = writer.say(fonts.small, words, right - full_width - gap, y + lower, .right, 0.6, 0);
            name_room -= width + gap;
            break;
        }
        _ = writer.say(fonts.heading, name.text(), left, y, .left, 1, @max(name_room, 1));
    }
};

/// A drive's name: its volume's, and its device's after it where that is
/// another.
fn driveName(drive: *const Drive) Line {
    var name = Line{};
    name.addField(&drive.name);
    if (!sameField(&drive.name, &drive.device)) {
        name.add("  (");
        name.addField(&drive.device);
        name.add(":)");
    }
    return name;
}

/// The system card's rows: a label and its words, one under another while
/// there is room.
const Rows = struct {
    writer: *Writer,
    area: Area,
    layout: Layout,
    count: u32 = 0,

    fn add(rows: *Rows, label: Id, words: [*:0]const u8) void {
        const scale = rows.layout.scale;
        const y = rows.area.y + 104 * scale + @as(f32, @floatFromInt(rows.count)) * 19 * scale;
        if (y + 14 * scale > rows.area.bottom() - rows.layout.pad * 0.5) return;
        rows.count += 1;
        const view = rows.writer.view;
        const left = rows.area.x + rows.layout.pad;
        const label_width = 84 * scale;
        _ = rows.writer.say(view.fonts.small, view.text.get(label), left, y + 1 * scale, .left, 0.55, label_width - 6 * scale);
        _ = rows.writer.say(view.fonts.body, words, left + label_width, y, .left, 0.92, @max(rows.area.right() - rows.layout.pad - left - label_width, 1));
    }
};

// --- words for figures --------------------------------------------------------------------

/// The words for a kind of machine; null for one not named.
fn kindWords(kind: u32) ?Id {
    return switch (kind) {
        st.MACHINE_DESKTOP => .MSG_KIND_DESKTOP,
        st.MACHINE_LAPTOP => .MSG_KIND_LAPTOP,
        st.MACHINE_MINI => .MSG_KIND_MINI,
        st.MACHINE_ALL_IN_ONE => .MSG_KIND_ALL_IN_ONE,
        st.MACHINE_TABLET => .MSG_KIND_TABLET,
        st.MACHINE_SERVER => .MSG_KIND_SERVER,
        st.MACHINE_EMBEDDED => .MSG_KIND_EMBEDDED,
        else => null,
    };
}

/// An IPv4 address in network order as four numbers.
fn ipv4(line: *Line, address: u32) void {
    const bytes: [4]u8 = @bitCast(address);
    for (bytes, 0..) |byte, index| {
        if (index > 0) line.add(".");
        line.number(byte);
    }
}

fn sameField(one: []const u8, other: []const u8) bool {
    for (one, other) |a, b| {
        if (a != b) return false;
        if (a == 0) return true;
    }
    return true;
}

fn lengthOf(text: [*:0]const u8) u32 {
    var count: u32 = 0;
    while (text[count] != 0) count += 1;
    return count;
}
