// SPDX-License-Identifier: MPL-2.0
//! gadgetclass: what every gadget is.
//!
//! It keeps what intuition.library needs to drive a gadget - its box, its
//! flags, its ID, the next gadget in its window's list - and what it tells
//! when something changes: `ICA_TARGET` and `ICA_MAP`, as icclass has them.
//! It draws nothing and takes no input: it answers `GM_HITTEST` with a hit
//! everywhere in its box and refuses `GM_GOACTIVE`, so a class made from it
//! decides what it looks like and what the pointer does to it.
//!
//! `OM_NOTIFY` is how a gadget tells: the changed attributes are mapped in a
//! copy and sent to the target as `OM_UPDATE`, or, for `ICTARGET_IDCMP`, to
//! the gadget's window as `IDCMP_IDCMPUPDATE` - which is where the window
//! comes from the message's GadgetInfo. A gadget already passing something
//! on passes nothing more, so two gadgets that are each other's target stop
//! after one round.

const sdk = @import("sdk");
const utility = sdk.utility;
const intuition = sdk.intuition;
const classes = intuition.classes;
const classusr = intuition.classusr;
const gc = intuition.gadgetclass;
const icc = intuition.icclass;
const ic = intuition.imageclass;
const sc = intuition.screens;
const graphics = sdk.graphics;
const Class = classes.Class;
const Object = classes.Object;
const TagItem = utility.TagItem;
const IntuitionBase = @import("../intuition.zig").IntuitionBase;
const _window = @import("../window/_window.zig");
const _style = @import("../style/_style.zig");
const _transition = @import("../style/_transition.zig");
const d = @import("draw.zig");

/// gadgetclass's part of an object: the gadget.
pub const Data = extern struct {
    /// The next gadget in its list.
    next: ?*Object = null,
    /// The box, as given: GFLG_REL* say which are measured from the window's
    /// right and bottom edges.
    left: i32 = 0,
    top: i32 = 0,
    /// A gadget made without a size gets one, rather than a box of nothing
    /// that can be neither seen nor pressed. The numbers say nothing in
    /// particular - they are there so that a gadget whose maker forgot is
    /// visibly wrong rather than invisibly absent.
    width: i32 = 80,
    height: i32 = 40,
    /// The size it was given with `GA_Width` and `GA_Height` - or the one
    /// above, without them: what it answers `GM_DOMAIN` with unless its
    /// class knows better. Kept apart from the box, because a layout sets
    /// the box and would otherwise hear its own last answer back.
    given_width: i32 = 80,
    given_height: i32 = 40,
    flags: u32 = 0,
    activation: u32 = 0,
    id: u32 = 0,
    user_data: usize = 0,
    image: ?*Object = null,
    /// What it shows while selected, for `GFLG_GADGHIMAGE`.
    select_render: ?*Object = null,
    /// Its label: one of the three at a time - a string, an IntuiText (a
    /// tag list of `IT_` tags, and the runs it links), or an image.
    text: ?[*:0]const u8 = null,
    itext: ?[*]const TagItem = null,
    label_image: ?*Object = null,
    /// `GA_Key`: the character that works it from the keyboard, case
    /// folded; 0 for none.
    key: u32 = 0,
    /// `GFLG_GADGH*`: how it shows being selected.
    highlight: u32 = gc.GFLG_GADGHCOMP,
    /// `GA_Bounds`, when `GFLG_BOUNDS`.
    bounds: gc.Box = .{},
    /// `GTYP_*` of the window gadget it stands for, when `GA_SysGadget`.
    sys_type: u32 = 0,
    draw_info: ?*intuition.DrawInfo = null,
    /// ICA_TARGET, ICA_MAP (not copied), and how deep in telling it is.
    target: usize = 0,
    map: ?[*]const TagItem = null,
    loop_count: u32 = 0,
    /// The window it is in, while it is in one.
    window: ?*_window.Window = null,
    /// The requester of that window it is in, while that is up; null for
    /// one of the window's own.
    requester: ?*intuition.Requester = null,
    /// `GA_Style`, as kept: read once when it is set, given back when it is
    /// set again or the gadget goes.
    style: ?*intuition.Style = null,
    /// A transition of its look in progress (`style/_transition.zig`).
    transition: ?*anyopaque = null,
    /// `GA_ClipRect`, as kept; put in every GadgetInfo made for it.
    clip: graphics.Rect = classusr.unclipped,
};

// The flags are the SDK's: `gc.Gadget` is the public view of `Data`.
pub const GFLG_SELECTED = gc.GFLG_SELECTED;
pub const GFLG_DISABLED = gc.GFLG_DISABLED;
pub const GFLG_RELRIGHT = gc.GFLG_RELRIGHT;
pub const GFLG_RELBOTTOM = gc.GFLG_RELBOTTOM;
pub const GFLG_RELWIDTH = gc.GFLG_RELWIDTH;
pub const GFLG_RELHEIGHT = gc.GFLG_RELHEIGHT;
pub const GFLG_RELATIVE = gc.GFLG_RELATIVE;
pub const GFLG_TABCYCLE = gc.GFLG_TABCYCLE;
pub const GFLG_GZZGADGET = gc.GFLG_GZZGADGET;
pub const GFLG_GADGETHELP = gc.GFLG_GADGETHELP;
pub const GFLG_BOUNDS = gc.GFLG_BOUNDS;
pub const GFLG_SYSGADGET = gc.GFLG_SYSGADGET;
pub const GFLG_HOVERED = gc.GFLG_HOVERED;
pub const GFLG_FOCUSED = gc.GFLG_FOCUSED;
pub const GFLG_STILL = gc.GFLG_STILL;
pub const GFLG_REFRESH = gc.GFLG_REFRESH;
pub const GFLG_HOVERLOOK = gc.GFLG_HOVERLOOK;
pub const GACT_IMMEDIATE = gc.GACT_IMMEDIATE;
pub const GACT_RELVERIFY = gc.GACT_RELVERIFY;
pub const GACT_TOGGLESELECT = gc.GACT_TOGGLESELECT;
pub const GACT_ENDGADGET = gc.GACT_ENDGADGET;
pub const GACT_RIGHTBORDER = gc.GACT_RIGHTBORDER;
pub const GACT_LEFTBORDER = gc.GACT_LEFTBORDER;
pub const GACT_TOPBORDER = gc.GACT_TOPBORDER;
pub const GACT_BOTTOMBORDER = gc.GACT_BOTTOMBORDER;
pub const GACT_BORDER = gc.GACT_BORDER;
pub const GACT_FOLLOWMOUSE = gc.GACT_FOLLOWMOUSE;
pub const GACT_MENUBUTTON = gc.GACT_MENUBUTTON;

// `Data` is what `gc.Gadget` shows a class: the same fields at the same
// places, checked here so that the two cannot drift apart.
comptime {
    const Public = gc.Gadget;
    if (@sizeOf(Public) != @sizeOf(Data)) @compileError("gc.Gadget and gadgetclass.Data differ in size");
    for (@typeInfo(Public).@"struct".fields) |field| {
        if (@offsetOf(Public, field.name) != @offsetOf(Data, field.name) or
            @sizeOf(field.type) != @sizeOf(@FieldType(Data, field.name)))
            @compileError("gc.Gadget." ++ field.name ++ " is not where gadgetclass.Data has it");
    }
    if (@typeInfo(Public).@"struct".fields.len != @typeInfo(Data).@"struct".fields.len) @compileError("gc.Gadget and gadgetclass.Data have different fields");
}

/// The state a gadget of `highlight` is drawn in: its own selected look
/// for `GFLG_GADGHCOMP` and `GFLG_GADGHIMAGE`, its normal one for
/// `GFLG_GADGHBOX` and `GFLG_GADGHNONE`, which show being selected some
/// other way or not at all.
pub fn drawnState(g: *const Data, state: u32) u32 {
    if (g.highlight != gc.GFLG_GADGHBOX and g.highlight != gc.GFLG_GADGHNONE) return state;
    return switch (state) {
        ic.IDS_SELECTED => ic.IDS_NORMAL,
        ic.IDS_INACTIVESELECTED => ic.IDS_INACTIVENORMAL,
        else => state,
    };
}

/// The image a gadget shows: `GA_SelectRender` while it is selected and
/// highlights so, else `GA_Image`.
pub fn shownImage(g: *const Data) ?*Object {
    if (g.flags & GFLG_SELECTED != 0 and g.highlight == gc.GFLG_GADGHIMAGE) {
        if (g.select_render) |other| return other;
    }
    return g.image;
}

/// A selected gadget of `GFLG_GADGHBOX`: its box outlined the other way
/// round.
pub fn drawHighlightBox(ib: *IntuitionBase, g: *const Data, rp: *graphics.RastPort, left: i32, top: i32, width: i32, height: i32) void {
    if (g.highlight != gc.GFLG_GADGHBOX or g.flags & GFLG_SELECTED == 0) return;
    const gb = ib.graphics_base;
    var mode: u32 = 0;
    const ask = [_]TagItem{ .{ .tag = graphics.RPTAG_DrMd, .data = @intFromPtr(&mode) }, .{} };
    gb.GetRPAttrs(rp, &ask);
    const complement = [_]TagItem{ .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_COMPLEMENT }, .{} };
    gb.SetRPAttrs(rp, &complement);
    gb.DrawRect(rp, &.{ .min_x = left, .min_y = top, .max_x = left + width, .max_y = top + height });
    const put = [_]TagItem{ .{ .tag = graphics.RPTAG_DrMd, .data = mode }, .{} };
    gb.SetRPAttrs(rp, &put);
}

/// How big a gadget's label is: its string in the RastPort's font, its
/// IntuiText's first run, or its image; zero without one.
pub fn labelSize(ib: *IntuitionBase, g: *const Data, rp: ?*graphics.RastPort, font: ?*graphics.TextFont) struct { width: i32, height: i32 } {
    const it = ib.iface();
    if (g.label_image) |image| {
        var width: usize = 0;
        var height: usize = 0;
        _ = it.GetAttr(ic.IA_Width, image, &width);
        _ = it.GetAttr(ic.IA_Height, image, &height);
        return .{ .width = @intCast(width), .height = @intCast(height) };
    }
    const gb = ib.graphics_base;
    var height: u32 = 0;
    if (rp) |port| {
        const metric = [_]TagItem{ .{ .tag = graphics.RPTAG_FontHeight, .data = @intFromPtr(&height) }, .{} };
        gb.GetRPAttrs(port, &metric);
    } else if (font) |f| {
        var extent = graphics.FontExtent{};
        gb.FontExtent(f, &extent);
        height = @intCast(extent.height);
    }
    if (g.itext) |run| return .{ .width = it.IntuiTextLength(run), .height = @intCast(height) };
    if (g.text) |text| {
        // Measured as it is drawn: without the `_` that marks its key,
        // as one piece of text.
        if (rp) |port| return .{ .width = d.labelWidth(gb, port, text), .height = @intCast(height) };
        var plain = gc.PlainLabel{};
        const at = gc.labelMark(text);
        if (at != null and gc.plainLabel(text[0..d.textLen(text)], at.? - 1, &plain)) {
            const run = intuition.text.plainRun(&plain.bytes, font);
            return .{ .width = it.IntuiTextLength(&run), .height = @intCast(height) };
        }
        const run = intuition.text.plainRun(text, font);
        const mark = intuition.text.plainRun("_", font);
        const whole: i32 = it.IntuiTextLength(&run);
        return .{ .width = if (at == null) whole else whole - it.IntuiTextLength(&mark), .height = @intCast(height) };
    }
    return .{ .width = 0, .height = 0 };
}

/// The font a gadget is measured in: its window's, when it is asked in
/// one; else the one its `GA_DrawInfo` names; else the ROM's font at the
/// height a screen opens with, opened for the purpose - `opened` says it
/// has to be closed again (`done`).
pub const Measure = struct {
    font: ?*graphics.TextFont,
    opened: bool,
    /// The screen the font was borrowed from, let go of with it.
    screen: ?*intuition.Screen = null,
    draw_info: ?*intuition.DrawInfo = null,

    pub fn done(m: Measure, ib: *IntuitionBase) void {
        if (m.opened) ib.graphics_base.CloseFont(m.font.?);
        const screen = m.screen orelse return;
        ib.iface().FreeScreenDrawInfo(screen, m.draw_info);
        ib.iface().UnlockPubScreen(null, screen);
    }
};

/// The font a gadget is measured in: its window's, when it is asked in
/// one; else the one its `GA_DrawInfo` names; else the default public
/// screen's, which is where a window made without saying opens.
///
/// That last one matters more than it looks. A layout is measured once
/// before its window exists - that is how the window learns what size to
/// be - and again inside it. Measured in a font the window will not use,
/// the two answers differ, and the window is opened to fit a size it
/// then does not need.
pub fn measureFont(ib: *IntuitionBase, g: *const Data, gi: ?*classusr.GadgetInfo) Measure {
    if (gi) |info| if (info.draw_info.font) |font| return .{ .font = font, .opened = false };
    if (g.draw_info) |dri| if (dri.font) |font| return .{ .font = font, .opened = false };
    const it = ib.iface();
    if (it.LockPubScreen(null)) |screen| {
        const dri = it.GetScreenDrawInfo(screen);
        if (dri.font) |font| return .{ .font = font, .opened = false, .screen = screen, .draw_info = dri };
        it.FreeScreenDrawInfo(screen, dri);
        it.UnlockPubScreen(null, screen);
    }
    const font = it.OpenSystemFont(intuition.screens.SYSFONT_DEFAULT);
    return .{ .font = font, .opened = font != null };
}

/// How wide a character of `font` is and how tall a line; nothing
/// without one.
pub fn fontCell(ib: *IntuitionBase, font: ?*graphics.TextFont) gc.Box {
    const f = font orelse return .{};
    var extent = graphics.FontExtent{};
    ib.graphics_base.FontExtent(f, &extent);
    return .{ .width = extent.width, .height = extent.height };
}

/// The label in the middle of the box: a string in the text pen - the
/// fill-text pen while selected - an IntuiText in what its runs name, an
/// image in the gadget's state.
pub fn drawLabel(ib: *IntuitionBase, g: *const Data, rp: *graphics.RastPort, left: i32, top: i32, width: i32, height: i32, dri: *intuition.DrawInfo, state: u32) void {
    const it = ib.iface();
    const gb = ib.graphics_base;
    const size = labelSize(ib, g, rp, null);
    const x = left + @divTrunc(width - size.width, 2);
    const y = top + @divTrunc(height - size.height, 2);
    if (g.label_image) |image| return it.DrawImageState(rp, image, x, y, state, dri);
    if (g.itext) |run| return it.PrintIText(rp, run, x, y);
    const text = g.text orelse return;
    var baseline: u32 = 0;
    const metric = [_]TagItem{ .{ .tag = graphics.RPTAG_FontBaseline, .data = @intFromPtr(&baseline) }, .{} };
    gb.GetRPAttrs(rp, &metric);
    const selected = state == ic.IDS_SELECTED or state == ic.IDS_INACTIVESELECTED;
    // The text colour of a gadget's body, pressed or not, from the style
    // with the gadget's own asked first.
    // In the state the frame is drawn in, part of the way into the next
    // while its look changes.
    const to = (if (selected) intuition.style.STATE_PRESSED else intuition.style.STATE_NORMAL) | gc.styleStates(g.flags);
    const ink: graphics.Pen = @truncate(it.GetStyleAttr(dri, g.style, intuition.style.PART_MAIN, _transition.shown(@ptrCast(g), to), intuition.style.STYLE_TextPen));
    const tags = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = ink }, .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 }, .{} };
    gb.SetRPAttrs(rp, &tags);
    d.labelText(gb, rp, x, y + @as(i32, @intCast(baseline)), text);
}

/// A disabled gadget's look, laid over what it has drawn: the hatch of the
/// screen's block pen, unless the style gives the disabled state an
/// opacity - then the gadget is faded under the window's ground by that
/// much, which is a disabled look that keeps it readable. The gadget's own
/// style is asked first.
///
/// INPUTS:
/// - `ib` - the library.
/// - `o` - the gadget, for its own style.
/// - `gi` - where it is drawn: the screen's DrawInfo, its block pen.
/// - `rp` - the RastPort it drew in.
/// - `x`, `y`, `width`, `height` - its box.
pub fn ghost(ib: *IntuitionBase, o: *Object, gi: *const classusr.GadgetInfo, rp: *graphics.RastPort, x: i32, y: i32, width: i32, height: i32) void {
    const it = ib.iface();
    const gb = ib.graphics_base;
    const own_style: ?*const intuition.Style = gadgetOf(ib, o).style;
    const opacity = it.GetStyleAttr(gi.draw_info, own_style, intuition.style.PART_MAIN, intuition.style.STATE_DISABLED, intuition.style.STYLE_Opacity);
    if (opacity >= 255) return d.ghost(gb, rp, x, y, width, height, gi.block_pen);
    if (width <= 0 or height <= 0) return;
    const ground = gi.draw_info.pens[sc.BACKGROUNDPEN];
    const veil: graphics.Pen = (ground & 0x00FF_FFFF) | @as(graphics.Pen, @intCast(255 - opacity)) << 24;
    d.pen(gb, rp, veil);
    gb.RectFill(rp, &.{ .min_x = x, .min_y = y, .max_x = x + width, .max_y = y + height });
}

/// Make gadgetclass, from rootclass, and put it on the public list.
pub fn make(ib: *IntuitionBase) ?*Class {
    const it = ib.iface();
    const cl = it.MakeClass(classusr.GADGETCLASS, classusr.ROOTCLASS, null, @sizeOf(Data)) orelse return null;
    cl.dispatcher.entry = &dispatch;
    cl.user_data = @intFromPtr(ib);
    it.AddClass(cl);
    return cl;
}

/// The gadget of any object made from gadgetclass.
pub fn gadgetOf(ib: *IntuitionBase, o: *Object) *Data {
    return classes.instData(Data, ib.gadget_class.?, o);
}

/// Whether an object is a gadget: gadgetclass is its class or one of the
/// classes it is made from.
pub fn isGadget(ib: *IntuitionBase, o: *Object) bool {
    var cl: ?*Class = classes.objectClass(o);
    while (cl) |c| : (cl = c.super) {
        if (c == ib.gadget_class) return true;
    }
    return false;
}

fn setFlag(word: *u32, bit: u32, on: bool) void {
    if (on) word.* |= bit else word.* &= ~bit;
}

/// The attributes; nonzero when something that shows changed.
fn setAttrs(ib: *IntuitionBase, g: *Data, tags: ?[*]const TagItem) usize {
    var changed: usize = 0;
    var state = tags;
    while (ib.utility_base.NextTagItem(&state)) |item| {
        const v = item.data;
        const n: i32 = @bitCast(@as(u32, @truncate(v)));
        switch (item.tag) {
            gc.GA_Left, gc.GA_RelRight => {
                g.left = n;
                setFlag(&g.flags, GFLG_RELRIGHT, item.tag == gc.GA_RelRight);
                changed = 1;
            },
            gc.GA_Top, gc.GA_RelBottom => {
                g.top = n;
                setFlag(&g.flags, GFLG_RELBOTTOM, item.tag == gc.GA_RelBottom);
                changed = 1;
            },
            gc.GA_Width, gc.GA_RelWidth => {
                g.width = n;
                if (item.tag == gc.GA_Width) g.given_width = n;
                setFlag(&g.flags, GFLG_RELWIDTH, item.tag == gc.GA_RelWidth);
                changed = 1;
            },
            gc.GA_Height, gc.GA_RelHeight => {
                g.height = n;
                if (item.tag == gc.GA_Height) g.given_height = n;
                setFlag(&g.flags, GFLG_RELHEIGHT, item.tag == gc.GA_RelHeight);
                changed = 1;
            },
            gc.GA_Text => {
                g.text = @ptrFromInt(v);
                g.itext = null;
                g.label_image = null;
                // A `_` in the label names the key; a `GA_Key` of the
                // same call has the last word, whichever order they come
                // in, because it is read again at the end.
                g.key = gc.labelKey(ib.unicode_base, g.text);
                changed = 1;
            },
            gc.GA_Animate => setFlag(&g.flags, GFLG_STILL, v == 0),
            gc.GA_ClipRect => g.clip = if (v == 0) classusr.unclipped else @as(*const graphics.Rect, @ptrFromInt(v)).*,
            gc.GA_Style => {
                _style.drop(ib, g.style);
                g.style = _style.keep(ib, @ptrFromInt(v));
                changed = 1;
            },
            gc.GA_IntuiText => {
                g.itext = @ptrFromInt(v);
                g.text = null;
                g.label_image = null;
                changed = 1;
            },
            gc.GA_LabelImage => {
                g.label_image = @ptrFromInt(v);
                g.text = null;
                g.itext = null;
                changed = 1;
            },
            gc.GA_SelectRender => {
                g.select_render = @ptrFromInt(v);
                changed = 1;
            },
            gc.GA_Highlight => {
                g.highlight = @as(u32, @truncate(v)) & 3;
                changed = 1;
            },
            gc.GA_Bounds => if (v != 0) {
                g.bounds = @as(*const gc.Box, @ptrFromInt(v)).*;
                g.flags |= GFLG_BOUNDS;
            } else {
                g.flags &= ~GFLG_BOUNDS;
            },
            gc.GA_Next => g.next = @ptrFromInt(v),
            gc.GA_SysGadget => setFlag(&g.flags, GFLG_SYSGADGET, v != 0),
            gc.GA_SysGType => g.sys_type = @truncate(v),
            gc.GA_FollowMouse => setFlag(&g.activation, GACT_FOLLOWMOUSE, v != 0),
            gc.GA_MenuButton => setFlag(&g.activation, GACT_MENUBUTTON, v != 0),
            gc.GA_HoverMoves => setFlag(&g.flags, gc.GFLG_HOVERMOVES, v != 0),
            gc.GA_Image => {
                g.image = @ptrFromInt(v);
                changed = 1;
            },
            gc.GA_Disabled => {
                setFlag(&g.flags, GFLG_DISABLED, v != 0);
                changed = 1;
            },
            gc.GA_Selected => {
                setFlag(&g.flags, GFLG_SELECTED, v != 0);
                changed = 1;
            },
            gc.GA_TabCycle => setFlag(&g.flags, GFLG_TABCYCLE, v != 0),
            gc.GA_GZZGadget => setFlag(&g.flags, GFLG_GZZGADGET, v != 0),
            gc.GA_GadgetHelp => setFlag(&g.flags, GFLG_GADGETHELP, v != 0),
            gc.GA_ToggleSelect => setFlag(&g.activation, GACT_TOGGLESELECT, v != 0),
            gc.GA_EndGadget => setFlag(&g.activation, GACT_ENDGADGET, v != 0),
            gc.GA_RightBorder => setFlag(&g.activation, GACT_RIGHTBORDER, v != 0),
            gc.GA_LeftBorder => setFlag(&g.activation, GACT_LEFTBORDER, v != 0),
            gc.GA_TopBorder => setFlag(&g.activation, GACT_TOPBORDER, v != 0),
            gc.GA_BottomBorder => setFlag(&g.activation, GACT_BOTTOMBORDER, v != 0),
            gc.GA_ID => g.id = @truncate(v),
            gc.GA_UserData => g.user_data = v,
            gc.GA_Immediate => setFlag(&g.activation, GACT_IMMEDIATE, v != 0),
            gc.GA_RelVerify => setFlag(&g.activation, GACT_RELVERIFY, v != 0),
            gc.GA_DrawInfo => g.draw_info = @ptrFromInt(v),
            gc.GA_Key => {
                g.key = ib.unicode_base.FoldChar(@truncate(v));
                changed = 1;
            },
            icc.ICA_TARGET => g.target = v,
            icc.ICA_MAP => g.map = @ptrFromInt(v),
            else => {},
        }
    }
    return changed;
}

fn get(g: *Data, msg: *classusr.OpGet) bool {
    const out = msg.storage;
    switch (msg.attr_id) {
        gc.GA_ID => out.* = g.id,
        gc.GA_UserData => out.* = g.user_data,
        gc.GA_Selected => out.* = @intFromBool(g.flags & GFLG_SELECTED != 0),
        gc.GA_Disabled => out.* = @intFromBool(g.flags & GFLG_DISABLED != 0),
        gc.GA_Text => out.* = @intFromPtr(g.text),
        gc.GA_Key => out.* = g.key,
        gc.GA_Style => out.* = @intFromPtr(g.style),
        gc.GA_Animate => out.* = @intFromBool(g.flags & GFLG_STILL == 0),
        gc.GA_ClipRect => out.* = @intFromPtr(&g.clip),
        gc.GA_IntuiText => out.* = @intFromPtr(g.itext),
        gc.GA_LabelImage => out.* = @intFromPtr(g.label_image),
        gc.GA_SelectRender => out.* = @intFromPtr(g.select_render),
        gc.GA_Highlight => out.* = g.highlight,
        gc.GA_Next => out.* = @intFromPtr(g.next),
        gc.GA_SysGadget => out.* = @intFromBool(g.flags & GFLG_SYSGADGET != 0),
        gc.GA_SysGType => out.* = g.sys_type,
        gc.GA_FollowMouse => out.* = @intFromBool(g.activation & GACT_FOLLOWMOUSE != 0),
        gc.GA_MenuButton => out.* = @intFromBool(g.activation & GACT_MENUBUTTON != 0),
        gc.GA_HoverMoves => out.* = @intFromBool(g.flags & gc.GFLG_HOVERMOVES != 0),
        gc.GA_GadgetHelp => out.* = @intFromBool(g.flags & GFLG_GADGETHELP != 0),
        gc.GA_Image => out.* = @intFromPtr(g.image),
        gc.GA_Left, gc.GA_RelRight => out.* = @bitCast(@as(isize, g.left)),
        gc.GA_Top, gc.GA_RelBottom => out.* = @bitCast(@as(isize, g.top)),
        gc.GA_Width, gc.GA_RelWidth => out.* = @bitCast(@as(isize, g.width)),
        gc.GA_Height, gc.GA_RelHeight => out.* = @bitCast(@as(isize, g.height)),
        else => return false,
    }
    return true;
}

/// Tell the target what changed, mapped, unless already telling it.
fn notify(ib: *IntuitionBase, g: *Data, msg: *const classusr.OpUpdate) void {
    if (g.target == 0 or g.loop_count != 0 or msg.attr_list == null) return;
    const ub = ib.utility_base;
    g.loop_count += 1;
    defer g.loop_count -= 1;

    // A copy, so the sender's list comes back as it went.
    const copy = ub.CloneTagItems(msg.attr_list) orelse return;
    if (g.map != null) ub.MapTags(copy, g.map, utility.tagitem.MAP_KEEP_NOT_FOUND);
    if (g.target == icc.ICTARGET_IDCMP) {
        // The window keeps the copy until the message is replied.
        const gi = msg.gadget_info orelse {
            ub.FreeTagItems(copy);
            return;
        };
        const interim = msg.flags & classusr.OPUF_INTERIM != 0;
        if (!_window.sendUpdate(ib, @ptrCast(@alignCast(gi.window)), copy, interim)) ub.FreeTagItems(copy);
        return;
    }
    defer ub.FreeTagItems(copy);
    var out = classusr.OpUpdate{
        .method_id = classusr.OM_UPDATE,
        .attr_list = copy,
        .gadget_info = msg.gadget_info,
        .flags = msg.flags,
    };
    _ = ib.iface().SendMessage(@ptrFromInt(g.target), @ptrCast(&out));
}

/// `GA_Previous`: where in a window's list this gadget goes.
///
/// **Only when the gadget is made.** A gadget is linked in after the one
/// named, keeping the rest of the chain behind it. Setting it again on a
/// gadget already in a list would splice it a second time and lose
/// whatever followed, so a gadget that is already somewhere is moved with
/// `RemoveGList` and `AddGList`, which is what those calls are for.
fn linkAfter(ib: *IntuitionBase, o: *Object, g: *Data, tags: ?[*]const TagItem) void {
    const item = ib.utility_base.FindTagItem(gc.GA_Previous, tags) orelse return;
    if (item.data == 0) return;
    const prev = gadgetOf(ib, @ptrFromInt(item.data));
    g.next = prev.next;
    prev.next = o;
}

fn dispatch(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const cl: *Class = @ptrCast(hook);
    const ib: *IntuitionBase = @ptrFromInt(cl.user_data);
    const it = ib.iface();
    const msg: *classusr.Msg = @ptrCast(@alignCast(message orelse return 0));
    const o: ?*Object = @ptrCast(object);

    switch (msg.method_id) {
        classusr.OM_NEW => {
            const made = it.SendSuperMessage(cl, o, msg);
            if (made == 0) return 0;
            const new: *classusr.OpSet = @ptrCast(@alignCast(msg));
            const obj: *Object = @ptrFromInt(made);
            const g = classes.instData(Data, cl, obj);
            // Made cleared, and a cleared clip would cut everything.
            g.clip = classusr.unclipped;
            _ = setAttrs(ib, g, new.attr_list);
            linkAfter(ib, obj, g, new.attr_list);
            return made;
        },
        classusr.OM_SET, classusr.OM_UPDATE => {
            const set: *classusr.OpSet = @ptrCast(@alignCast(msg));
            const obj = o orelse return 0;
            return setAttrs(ib, classes.instData(Data, cl, obj), set.attr_list) | it.SendSuperMessage(cl, o, msg);
        },
        classusr.OM_GET => {
            if (get(classes.instData(Data, cl, o orelse return 0), @ptrCast(@alignCast(msg)))) return 1;
            return it.SendSuperMessage(cl, o, msg);
        },
        classusr.OM_DISPOSE => {
            _style.drop(ib, classes.instData(Data, cl, o orelse return 0).style);
            _transition.free(ib, gc.gadget(o.?));
            return it.SendSuperMessage(cl, o, msg);
        },
        classusr.OM_NOTIFY => {
            notify(ib, classes.instData(Data, cl, o orelse return 0), @ptrCast(@alignCast(msg)));
            return 1;
        },
        gc.GM_HITTEST => return gc.GMR_GADGETHIT,
        // The size it was given, as small as it goes and as it looks
        // right; any larger is the layout's to decide.
        gc.GM_DOMAIN => {
            const ask: *gc.GpDomain = @ptrCast(@alignCast(msg));
            const g = classes.instData(Data, cl, o orelse return 0);
            ask.domain = if (ask.which == gc.GDOMAIN_MAXIMUM)
                .{ .width = gc.GDOMAIN_UNLIMITED, .height = gc.GDOMAIN_UNLIMITED }
            else
                .{ .width = g.given_width, .height = g.given_height };
            return 1;
        },
        gc.GM_RENDER, gc.GM_GOINACTIVE => return 0,
        // A gadget with nothing of its own to do for a key does nothing:
        // the window then reports the key to the program as it came.
        gc.GM_KEY => return gc.GMKR_NOTHING,
        // A gadget that moves nothing with the wheel leaves it to the
        // window.
        gc.GM_WHEEL => return 0,
        // A gadget with no pointer of its own to show leaves the window's.
        gc.GM_HOVER => return 0,
        // Asked about a point already known to be in the box: it is this
        // gadget's, and it has nothing more particular to say about which
        // part of itself was pointed at.
        gc.GM_HELPTEST => return gc.GMR_HELPHIT,
        gc.GM_GOACTIVE, gc.GM_HANDLEINPUT => return gc.GMR_NOREUSE,
        else => return it.SendSuperMessage(cl, o, msg),
    }
}
