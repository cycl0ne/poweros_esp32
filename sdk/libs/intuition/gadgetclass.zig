// SPDX-License-Identifier: MIT
//! Gadgets: objects in a window that the pointer can press.
//!
//! A gadget is an object of gadgetclass or a class made from it. It has a
//! box in its window - `GA_Left`, `GA_Top`, `GA_Width`, `GA_Height`, or
//! the `GA_Rel` forms measured from the window's right and bottom edges -
//! and intuition.library drives it with the `GM_` methods:
//!
//!   - `GM_HITTEST`: is this point, relative to the box, the gadget's?
//!   - `GM_GOACTIVE`: the pointer pressed it. `GMR_MEACTIVE` asks for the
//!     input that follows; anything else ends it there.
//!   - `GM_HANDLEINPUT`: each event while it is active - the pointer's
//!     moves and release, keys, the tick - until it answers something other
//!     than `GMR_MEACTIVE`.
//!   - `GM_GOINACTIVE`: it is no longer active, because it said so or
//!     because it was taken away (`abort`).
//!   - `GM_RENDER`: draw yourself.
//!   - `GM_LAYOUT`: the room you are measured against has changed.
//!   - `GM_DOMAIN`: how big would you be - at the least, as you look
//!     right, at the most? Asked by a layout before it places you.
//!   - `GM_KEY`: the key that works you was typed. Sent by the window the
//!     gadget is in, down through the layout, when a character matches a
//!     gadget's `GA_Key`.
//!
//! What a gadget did reaches the program as `IDCMP_GADGETDOWN` (pressed,
//! with `GA_Immediate`) and `IDCMP_GADGETUP` (finished with `GMR_VERIFY`,
//! with `GA_RelVerify`). Both carry the gadget in `iaddress`, read with
//! `GetAttr(GA_ID, ...)`, and the gadget's termination value in `code`. A
//! gadget with `ICA_TARGET` also tells its target what changed, mapped
//! through `ICA_MAP`; `ICTARGET_IDCMP` makes that an `IDCMP_IDCMPUPDATE`.
//!
//! A class that draws gets its RastPort for a moment with `ObtainGIRPort`
//! and gives it back with `ReleaseGIRPort`, in the middle of which it holds
//! the window's layer.

const graphics = @import("../graphics/graphics.zig");
const utility = @import("../utility/utility.zig");
const utf8 = utility.utf8;
const UnicodeBase = @import("../../interface/unicode.zig").UnicodeBase;
const classusr = @import("classusr.zig");
const ie = @import("../../devices/inputevent.zig");
const MethodID = classusr.MethodID;
const screens = @import("screens.zig");
const style = @import("style.zig");
const windows = @import("windows.zig");
const requesters = @import("requesters.zig");
const GadgetInfo = classusr.GadgetInfo;

// --- attributes -------------------------------------------------------------

pub const GA_Dummy = utility.TAG_USER + 0x30000;
/// Where the box is in its window, border included.
pub const GA_Left = GA_Dummy + 0x01;
/// Left, measured from the window's right edge: the box's left is the
/// window's width - 1 + this, so a negative value is inside the window.
pub const GA_RelRight = GA_Dummy + 0x02;
pub const GA_Top = GA_Dummy + 0x03;
/// Top, measured from the window's bottom edge, as GA_RelRight.
pub const GA_RelBottom = GA_Dummy + 0x04;
pub const GA_Width = GA_Dummy + 0x05;
/// Width, as the window's width plus this.
pub const GA_RelWidth = GA_Dummy + 0x06;
pub const GA_Height = GA_Dummy + 0x07;
/// Height, as the window's height plus this.
pub const GA_RelHeight = GA_Dummy + 0x08;
/// A label: a C string, not copied. An `_` in it marks the character
/// after it as the key that works the gadget: the `_` is not drawn, the
/// character it marks is underlined, and the gadget's `GA_Key` becomes
/// that character. A `_` at the end of the text marks nothing and is
/// drawn as itself.
pub const GA_Text = GA_Dummy + 0x09;
/// An image object that is the gadget's look.
pub const GA_Image = GA_Dummy + 0x0A;
/// An image drawn in place of `GA_Image` while the gadget is selected,
/// when `GA_Highlight` says `GFLG_GADGHIMAGE`.
pub const GA_SelectRender = GA_Dummy + 0x0C;
/// How a selected gadget shows it (`GFLG_GADGH*`): `GFLG_GADGHCOMP`, the
/// default, is the gadget's own pressed look - its image or frame in the
/// selected state; `GFLG_GADGHBOX` its normal look with the box outlined
/// the other way round; `GFLG_GADGHIMAGE` the `GA_SelectRender` image;
/// `GFLG_GADGHNONE` no change at all.
pub const GA_Highlight = GA_Dummy + 0x0D;
/// True: while the gadget is held, its window is told of the pointer's
/// moves (IDCMP_MOUSEMOVE, when it listens for them), whether or not it
/// reports the mouse otherwise.
pub const GA_FollowMouse = GA_Dummy + 0x17;
/// True, with `GA_SysGType`: the gadget does what one of the window's own
/// does - drags the window, sizes it, closes it, changes its depth, zooms
/// it or puts it away - wherever it is placed.
pub const GA_SysGadget = GA_Dummy + 0x1D;
/// Which of the window's own gadgets it stands for: `GTYP_WDRAGGING`,
/// `GTYP_SIZING`, `GTYP_CLOSE`, `GTYP_WDEPTH`, `GTYP_WZOOM` or
/// `GTYP_WHIDE`.
pub const GA_SysGType = GA_Dummy + 0x1E;
/// The gadget that comes after this one in its list.
pub const GA_Next = GA_Dummy + 0x20;
/// The label as an IntuiText - a tag list of `IT_` tags, and the runs it
/// links - in place of `GA_Text`, drawn in the middle of the gadget.
pub const GA_IntuiText = GA_Dummy + 0x22;
/// The label as an image, in place of `GA_Text`, drawn in the middle of
/// the gadget in the gadget's state.
pub const GA_LabelImage = GA_Dummy + 0x23;
/// A `*const Box`: a box larger than the gadget's own that still counts as
/// the gadget for gadget help - a label beside it, say. Copied.
pub const GA_Bounds = GA_Dummy + 0x26;

/// `GA_Highlight`'s values.
pub const GFLG_GADGHCOMP: u32 = 0x0000;
pub const GFLG_GADGHBOX: u32 = 0x0001;
pub const GFLG_GADGHIMAGE: u32 = 0x0002;
pub const GFLG_GADGHNONE: u32 = 0x0003;

/// `GA_SysGType`'s values: which of the window's own gadgets it is.
pub const GTYP_SIZING: u32 = 0x0010;
pub const GTYP_WDRAGGING: u32 = 0x0020;
pub const GTYP_WDEPTH: u32 = 0x0040;
pub const GTYP_WZOOM: u32 = 0x0060;
pub const GTYP_CLOSE: u32 = 0x0080;
pub const GTYP_WHIDE: u32 = 0x00A0;

/// A box, x/y/width/height.
pub const Box = extern struct { left: i32 = 0, top: i32 = 0, width: i32 = 0, height: i32 = 0 };
/// Not to be pressed: drawn as such, and GM_GOACTIVE is never sent.
pub const GA_Disabled = GA_Dummy + 0x0E;
/// A number the program chooses, to tell its gadgets apart.
pub const GA_ID = GA_Dummy + 0x10;
/// Whatever the program wants to keep with the gadget.
pub const GA_UserData = GA_Dummy + 0x11;
/// Drawn pressed.
pub const GA_Selected = GA_Dummy + 0x13;
/// Send IDCMP_GADGETDOWN when pressed.
pub const GA_Immediate = GA_Dummy + 0x15;
/// Send IDCMP_GADGETUP when it finishes and says so (GMR_VERIFY): for a
/// button, let go over it.
pub const GA_RelVerify = GA_Dummy + 0x16;
/// The gadget this one follows in a list: made with this, the new gadget is
/// linked in after it. A list made this way is what AddGList and WA_Gadgets
/// take.
pub const GA_Previous = GA_Dummy + 0x1F;
/// True: a press turns the gadget on or off and leaves it that way, rather
/// than selecting it only while the button is held. A box that is ticked or
/// not is this; a button that does something is not.
pub const GA_ToggleSelect = GA_Dummy + 0x1C;
/// Bool: in a requester, finishing the way that counts - a button let go
/// over it - also ends the requester, after the window has its
/// IDCMP_GADGETUP.
pub const GA_EndGadget = GA_Dummy + 0x14;
/// True: this gadget belongs to the border of a GimmeZeroZero window rather
/// than to the part inside it. It means nothing to any other window, whose
/// border and interior are one layer.
pub const GA_GZZGadget = GA_Dummy + 0x0F;
/// True: the gadget lives in that border of its window - a scroller down
/// the right edge, a row of buttons along the bottom. The border is made
/// wide enough to hold it when the window opens with it (`WA_Gadgets`),
/// it is drawn with the border each time the border is, and in a
/// GimmeZeroZero window it belongs to the border, as `GA_GZZGadget`.
/// A right or bottom one is placed with `GA_RelRight` / `GA_RelBottom`
/// so it stays at that edge as the window is sized.
pub const GA_RightBorder = GA_Dummy + 0x18;
pub const GA_LeftBorder = GA_Dummy + 0x19;
pub const GA_TopBorder = GA_Dummy + 0x1A;
pub const GA_BottomBorder = GA_Dummy + 0x1B;
/// Whether Tab moves the keyboard from one gadget to the next. A line of
/// text answers Tab with `GMR_NEXTACTIVE`, and the next gadget of the
/// window that has this set takes over.
pub const GA_TabCycle = GA_Dummy + 0x24;
/// True: the gadget has something to say when gadget help is on and the
/// pointer rests over it - its window is sent IDCMP_GADGETHELP with the
/// gadget as the address (`HelpControl`).
pub const GA_GadgetHelp = GA_Dummy + 0x25;
/// The pens to draw with, for a class that wants them when it is made.
pub const GA_DrawInfo = GA_Dummy + 0x21;
/// The key that works the gadget from the keyboard: one character, a code
/// point, which is matched whatever case it is typed in; 0 for none. It is set from
/// the `_` of a `GA_Text` or of the `CHILDA_Label` a layout gives the
/// gadget, and this tag names one where there is no label to mark - or a
/// different one from the letter that is underlined. Made, set and read.
///
/// The number is far enough above the tags of the gadget attributes named
/// here that any of them can still be added at the number it is known by.
pub const GA_Key = GA_Dummy + 0x30;
/// A `[*]const TagItem`: the gadget's own style (`style.zig`), saying only
/// how it differs from its screen's. Read when it is set and kept; the list
/// may go away afterwards, and null takes it off again. Read back with
/// OM_GET it is the style as kept, which is what to hand `DrawPart`.
pub const GA_Style = GA_Dummy + 0x31;
/// Bool: whether the gadget may move - fill, slide, fade - rather than
/// jump to a new look (true). Turned off for one gadget, it changes at
/// once; its screen can turn it off for all (`SA_Animate`). A class asks
/// with `animates`.
pub const GA_Animate = GA_Dummy + 0x32;
/// `*const graphics.Rect`: what the gadget may draw on, in the coordinates
/// of its box; null for everything. A gadget that shows only part of what
/// it holds - a scrolled group - sets it on what is inside, and a group
/// hands it on to its members. Intuition puts it in the GadgetInfo it
/// makes for the gadget (`clip`), and `ObtainGIRPort` holds the RastPort
/// to it. Read back: a pointer to the rectangle as kept.
pub const GA_ClipRect = GA_Dummy + 0x33;
/// Bool: the gadget takes the menu button as well as the select button
/// (`GACT_MENUBUTTON`). Pressed over it in the active window, the menu
/// button presses it as the select button would - `GM_GOACTIVE` with the
/// press in its event (`IECODE_RBUTTON`), `IDCMP_GADGETDOWN` with
/// `IEQUALIFIER_RBUTTON` in its qualifier - and the menus stay shut;
/// anywhere else in the window it opens them as before. For a class that
/// tells the two buttons apart and ends a press on its own button's
/// release - canvas.gadget; one that waits for the select button's would
/// hold the input until then. Since intuition 0.104.
pub const GA_MenuButton = GA_Dummy + 0x34;
/// (BOOL) Tell it of the pointer's moves over it while nothing is held
/// (`GM_HOVER`), and show the pointer it answers while the pointer is
/// over it: a page that lights what is under the pointer and shows the
/// hand over a link. strgclass's gadgets are made with it. `OM_NEW`,
/// `OM_SET`, `OM_GET`; since intuition 1.124. A gadget that has the input
/// with no button held - a line of text being typed into - holds
/// nothing: the moves are told while it has it, to it and to the others,
/// since intuition 1.129.
pub const GA_HoverMoves = GA_Dummy + 0x35;

// --- the gadget -------------------------------------------------------------

/// What gadgetclass keeps of every gadget: its box, flags, ID and look.
/// It is the first thing in a gadget object, so `gadget` finds it at the
/// object's handle whatever class the object is.
///
/// A class made from gadgetclass reads it - its box, whether it is
/// selected or disabled - and changes it only through attributes, with one
/// exception: a class that keeps its own selected state sets and clears
/// `GFLG_SELECTED` in `flags`, as buttongclass does.
pub const Gadget = extern struct {
    /// The next gadget in its list.
    next: ?*classusr.Object = null,
    /// The box as given: `GFLG_REL*` in `flags` say which of the four are
    /// measured from the window's right and bottom edges. `boxIn` answers
    /// the box itself.
    left: i32 = 0,
    top: i32 = 0,
    width: i32 = 80,
    height: i32 = 40,
    /// The size it was made with (`GA_Width`, `GA_Height`), which a layout
    /// does not change.
    given_width: i32 = 80,
    given_height: i32 = 40,
    /// `GFLG_*`.
    flags: u32 = 0,
    /// `GACT_*`.
    activation: u32 = 0,
    id: u32 = 0,
    user_data: usize = 0,
    image: ?*classusr.Object = null,
    select_render: ?*classusr.Object = null,
    /// Its label: one of the three at a time.
    text: ?[*:0]const u8 = null,
    itext: ?[*]const utility.TagItem = null,
    label_image: ?*classusr.Object = null,
    /// `GA_Key`: the character that works it from the keyboard, case
    /// folded (`keyOf`); 0 for none.
    key: u32 = 0,
    /// `GFLG_GADGH*`.
    highlight: u32 = GFLG_GADGHCOMP,
    bounds: Box = .{},
    sys_type: u32 = 0,
    /// `GA_DrawInfo`.
    draw_info: ?*screens.DrawInfo = null,
    target: usize = 0,
    map: ?[*]const utility.TagItem = null,
    loop_count: u32 = 0,
    /// The window it is in, while it is in one.
    window: ?*windows.Window = null,
    requester: ?*requesters.Requester = null,
    /// `GA_Style`, as kept.
    style: ?*style.Style = null,
    /// intuition's own: a transition of its look in progress, made the
    /// first time its style asks for one.
    transition: ?*anyopaque = null,
    /// `GA_ClipRect`, as kept: `classusr.unclipped` while nothing narrows
    /// it.
    clip: graphics.Rect = classusr.unclipped,
};

/// `Gadget.flags`.
pub const GFLG_SELECTED: u32 = 1 << 0;
pub const GFLG_DISABLED: u32 = 1 << 1;
pub const GFLG_RELRIGHT: u32 = 1 << 2;
pub const GFLG_RELBOTTOM: u32 = 1 << 3;
pub const GFLG_RELWIDTH: u32 = 1 << 4;
pub const GFLG_RELHEIGHT: u32 = 1 << 5;
pub const GFLG_RELATIVE: u32 = GFLG_RELRIGHT | GFLG_RELBOTTOM | GFLG_RELWIDTH | GFLG_RELHEIGHT;
/// Tab moves the keyboard to this gadget.
pub const GFLG_TABCYCLE: u32 = 1 << 6;
/// It belongs to the border of a GimmeZeroZero window, not to the part
/// inside it.
pub const GFLG_GZZGADGET: u32 = 1 << 7;
/// It has something to say under gadget help (`GA_GadgetHelp`).
pub const GFLG_GADGETHELP: u32 = 1 << 8;
/// It has a bounding box of its own (`GA_Bounds`).
pub const GFLG_BOUNDS: u32 = 1 << 9;
/// It stands for one of the window's own gadgets (`GA_SysGadget`).
pub const GFLG_SYSGADGET: u32 = 1 << 10;
/// The pointer is over it and nothing is held - a mouse's pointer, never a
/// finger, which has no hover. Set and cleared by intuition alone.
pub const GFLG_HOVERED: u32 = 1 << 11;
/// It has the input: the keyboard reaches it. Set and cleared by intuition
/// alone, while it is the active gadget.
pub const GFLG_FOCUSED: u32 = 1 << 12;

/// It does not move: `GA_Animate` false.
pub const GFLG_STILL: u32 = 1 << 13;
/// It is waiting to be drawn again by intuition, at a class's asking
/// (`QueueGadgetRefresh`). Set and cleared by intuition alone.
pub const GFLG_REFRESH: u32 = 1 << 14;
/// It is typed into while it has the input, as a line of text is: on a
/// board without a keyboard the on-screen one comes up for it. Set by a
/// class that takes text, as it makes the gadget - or, for one that is
/// typed into only in a part of it, as it goes active there; strgclass
/// and the classes made from it need not.
pub const GFLG_TYPING: u32 = 1 << 15;
/// Its look follows the pointer whatever style is in force: intuition
/// draws it again as the pointer comes onto it and leaves it, as it does
/// every gadget only once a style names the hovered state. Set by a class
/// whose look changes under the pointer under the system's default too -
/// one drawn as `imageclass.PART_TOOL`, flat until pointed at - as it
/// makes the gadget.
pub const GFLG_HOVERLOOK: u32 = 1 << 16;
/// It is told of the pointer's moves over it while nothing is held
/// (`GA_HoverMoves`, `GM_HOVER`). Since intuition 1.124.
pub const GFLG_HOVERMOVES: u32 = 1 << 17;

/// Whether a class should move a gadget rather than change it at once:
/// neither the gadget (`GA_Animate`) nor its screen (`SA_Animate`) said
/// no. `draw_info` may be null.
pub fn animates(g: *const Gadget, draw_info: ?*const screens.DrawInfo) bool {
    if (g.flags & GFLG_STILL != 0) return false;
    const dri = draw_info orelse return true;
    return dri.flags & screens.DRIF_STILL == 0;
}

/// The style states a gadget's flags say that an image state (`IDS_`)
/// cannot: `STATE_HOVERED` and `STATE_FOCUSED`, for `ImpDraw.style_state`.
pub fn styleStates(flags: u32) u32 {
    var states: u32 = 0;
    if (flags & GFLG_HOVERED != 0) states |= style.STATE_HOVERED;
    if (flags & GFLG_FOCUSED != 0) states |= style.STATE_FOCUSED;
    return states;
}

/// `Gadget.activation`.
pub const GACT_IMMEDIATE: u32 = 1 << 0;
pub const GACT_RELVERIFY: u32 = 1 << 1;
/// A press turns it on or off and leaves it that way, rather than selecting
/// it only for as long as the button is held.
pub const GACT_TOGGLESELECT: u32 = 1 << 2;
/// In a requester, finishing the way that counts ends the requester.
pub const GACT_ENDGADGET: u32 = 1 << 3;
/// It lives in that border of its window (`GA_RightBorder`, ...).
pub const GACT_RIGHTBORDER: u32 = 1 << 4;
pub const GACT_LEFTBORDER: u32 = 1 << 5;
pub const GACT_TOPBORDER: u32 = 1 << 6;
pub const GACT_BOTTOMBORDER: u32 = 1 << 7;
pub const GACT_BORDER: u32 = GACT_RIGHTBORDER | GACT_LEFTBORDER | GACT_TOPBORDER | GACT_BOTTOMBORDER;
/// While held, the window hears the pointer's moves (`GA_FollowMouse`).
pub const GACT_FOLLOWMOUSE: u32 = 1 << 8;
/// The menu button presses it too (`GA_MenuButton`).
pub const GACT_MENUBUTTON: u32 = 1 << 9;

/// The gadget of any object made from gadgetclass.
pub inline fn gadget(o: *classusr.Object) *Gadget {
    return @ptrCast(@alignCast(o));
}

/// A gadget's box in a domain `width` by `height` - the GadgetInfo's
/// `domain_width` and `domain_height` - with its relative edges worked out.
pub fn boxIn(g: *const Gadget, width: i32, height: i32) Box {
    return .{
        .left = if (g.flags & GFLG_RELRIGHT != 0) width - 1 + g.left else g.left,
        .top = if (g.flags & GFLG_RELBOTTOM != 0) height - 1 + g.top else g.top,
        .width = if (g.flags & GFLG_RELWIDTH != 0) width + g.width else g.width,
        .height = if (g.flags & GFLG_RELHEIGHT != 0) height + g.height else g.height,
    };
}

/// A gadget's box where a message says it is: in the GadgetInfo's domain,
/// or at 0,0 at its own size without one.
pub fn boxFor(g: *const Gadget, gi: ?*const GadgetInfo) Box {
    const info = gi orelse return .{ .width = g.width, .height = g.height };
    return boxIn(g, info.domain_width, info.domain_height);
}

// --- methods ----------------------------------------------------------------

/// `GpHitTest`; answer GMR_GADGETHIT if the point is the gadget's.
pub const GM_HITTEST: MethodID = 0;
/// `GpRender`: draw.
pub const GM_RENDER: MethodID = 1;
/// `GpInput`: pressed. Answer GMR_MEACTIVE for more input.
pub const GM_GOACTIVE: MethodID = 2;
/// `GpInput`: one event while active.
pub const GM_HANDLEINPUT: MethodID = 3;
/// `GpGoInactive`: no longer active.
pub const GM_GOINACTIVE: MethodID = 4;
/// `GpLayout`: work out where you are again, because the room you are
/// measured against has changed - the window was opened with you in it, or
/// it has just been resized.
pub const GM_LAYOUT: MethodID = 6;
/// `GpHitTest`: is this point one you have something to say about? Answered
/// while the pointer rests over a window whose program asked to be told.
pub const GM_HELPTEST: MethodID = 5;

/// `GpDomain`: how big would you be? Asked by whatever places gadgets for
/// itself - layoutgclass - before it decides where each one goes.
pub const GM_DOMAIN: MethodID = 7;

/// `GpKey`: the key that works you was typed. A window sends it to its
/// layout, which hands it to each of its children in turn until one
/// answers something other than `GMKR_NOTHING`; a child answers only for
/// the key that is its own (`keyIsFor`).
pub const GM_KEY: MethodID = 8;

/// `GpWheel`: the mouse's wheel turned with the pointer over you. intuition
/// sends it to the gadget under the pointer in the window under it, active
/// or not; a group (and so a layout) hands it to the member under the
/// pointer. Answer `GMWR_TAKEN` when it moved a view or a knob,
/// `GMWR_VERIFY` when it changed the gadget's value - which reports it to
/// the program as a press let go does (`IDCMP_GADGETUP`, with the code in
/// `termination`, from a gadget made with `GA_RelVerify`) - and
/// `GMWR_NOTHING` to leave it to the window, which tells its program
/// (`IDCMP_MOUSEWHEEL`). It never makes a gadget active.
pub const GM_WHEEL: MethodID = 9;
/// A popup the gadget put up has come down (`GpPopDown`): a requester
/// made with `POPUPREQ` whose `owner` it is, taken down however that came
/// - a gadget of it used, a press beside it, Escape, `EndRequest`, its
/// window closing. Its gadgets are the gadget's to take back. The answer
/// is not read.
pub const GM_POPDOWN: MethodID = 10;
/// `GpHover`: the pointer moved over you with nothing held, or left you
/// (`GMHF_LEAVE`). Sent only to a gadget made with `GA_HoverMoves`, the
/// innermost under the pointer - a member of a group itself -, in the
/// window under the pointer, active or not. Answer the pointer intuition
/// shows while the pointer is over you, a `windows.POINTERTYPE_*`: 0 for
/// the window's own. The answer to a leave is not read. Since intuition
/// 1.124. A gadget that has the input with no button held holds nothing:
/// since intuition 1.129 it and the others hear the moves while it has
/// it - the gadget with the input between its `GM_HANDLEINPUT`s.
pub const GM_HOVER: MethodID = 11;

/// GM_HOVER.
pub const GpHover = extern struct {
    method_id: MethodID = GM_HOVER,
    gadget_info: ?*GadgetInfo,
    /// Where the pointer is, relative to the gadget's box; where it was
    /// last over it, for a leave.
    mouse: graphics.Point,
    /// `GMHF_*`.
    flags: u32 = 0,
};

/// GM_HOVER's `flags`: the pointer left you - for another gadget, a
/// window's edge, another window -, or you were taken out of the
/// window.
pub const GMHF_LEAVE: u32 = 1 << 0;

/// GM_DOMAIN's `which`: the smallest a gadget can be and still work, the
/// size it looks right at, and the largest it is any use at.
pub const GDOMAIN_MINIMUM: u32 = 0;
pub const GDOMAIN_NOMINAL: u32 = 1;
pub const GDOMAIN_MAXIMUM: u32 = 2;

/// A size a gadget has no limit to: GM_DOMAIN's `GDOMAIN_MAXIMUM` answer
/// for a gadget that can be stretched as far as there is room.
pub const GDOMAIN_UNLIMITED: i32 = 0x7FFF;

/// GM_DOMAIN. The gadget fills `domain`'s width and height (left and top
/// are 0) and answers 1; 0 means it has no answer, and whoever asked
/// keeps the size it has.
pub const GpDomain = extern struct {
    method_id: MethodID = GM_DOMAIN,
    /// The window it is asked in, when there is one: its font is what a
    /// label is measured in. Null before the gadget is in a window, when
    /// the gadget's `GA_DrawInfo` or the ROM's font is used.
    gadget_info: ?*GadgetInfo = null,
    /// `GDOMAIN_*`.
    which: u32,
    domain: Box = .{},
    /// gpd_Attrs: attributes to answer for as if they were set - the size
    /// a tool button would be at another of its sizes - without setting
    /// them. A class reads the ones it knows and leaves the rest; null for
    /// the gadget as it is.
    attrs: ?[*]const utility.TagItem = null,
};

/// GM_HELPTEST: nothing here worth saying anything about.
pub const GMR_NOHELPHIT: usize = 0;
/// GM_HELPTEST: this point is the gadget's, and the message says so with a
/// code of all ones.
pub const GMR_HELPHIT: usize = 0xFFFFFFFF;
/// GM_HELPTEST, or'd with a code of the gadget's own choosing in the low
/// sixteen bits, for a gadget with more than one part to talk about.
pub const GMR_HELPCODE: usize = 0x00010000;

/// GM_HITTEST: `mouse` is relative to the gadget's box.
pub const GpHitTest = extern struct {
    method_id: MethodID = GM_HITTEST,
    gadget_info: ?*GadgetInfo,
    mouse: graphics.Point,
};

/// GM_HITTEST's answer for a hit.
pub const GMR_GADGETHIT: usize = 0x04;

/// GM_RENDER.
pub const GpRender = extern struct {
    method_id: MethodID = GM_RENDER,
    gadget_info: ?*GadgetInfo,
    /// Obtained with ObtainGIRPort by whoever sends the message.
    rast_port: *graphics.RastPort,
    /// GREDRAW_: the whole of it, or only what changed.
    redraw: u32,
};

/// Draw all of it.
pub const GREDRAW_REDRAW: u32 = 1;
/// Draw what changed, such as the pressed state.
pub const GREDRAW_UPDATE: u32 = 2;
/// Only its marks changed - hovered as the pointer comes and goes: draw
/// what shows them. A class whose look does not follow them draws
/// nothing; one that does not know this draws all of it.
pub const GREDRAW_STATE: u32 = 3;

/// GM_GOACTIVE and GM_HANDLEINPUT.
pub const GpInput = extern struct {
    method_id: MethodID,
    gadget_info: ?*GadgetInfo,
    /// The event: the press for GM_GOACTIVE, then each one after.
    event: ?*const ie.InputEvent,
    /// Set with GMR_VERIFY: it becomes IDCMP_GADGETUP's code.
    termination: *i32,
    /// Where the pointer is, relative to the gadget's box.
    mouse: graphics.Point,
};

/// Keep sending input.
pub const GMR_MEACTIVE: usize = 0;
/// Done, and the event is used up.
pub const GMR_NOREUSE: usize = 1 << 1;
/// Done, and the event is to be handled as though no gadget had been
/// active - a press elsewhere that ended it, say.
pub const GMR_REUSE: usize = 1 << 2;
/// Done, and it finished the way that counts: IDCMP_GADGETUP for a
/// GA_RelVerify gadget.
pub const GMR_VERIFY: usize = 1 << 3;
/// Done, and the gadget after this one in the window's list that takes the
/// keyboard should have it - what Tab does in a line of text. Answered
/// instead of `GMR_NOREUSE` or `GMR_REUSE`, not as well.
pub const GMR_NEXTACTIVE: usize = 1 << 4;
/// The same, backwards: shifted Tab.
pub const GMR_PREVACTIVE: usize = 1 << 5;

/// GM_WHEEL: the wheel turned over the gadget.
pub const GpWheel = extern struct {
    method_id: MethodID = GM_WHEEL,
    gadget_info: ?*GadgetInfo = null,
    /// Where the pointer is, relative to the gadget's box.
    mouse: graphics.Point = .{},
    /// The notches: `down` down (up negative), `across` right (left
    /// negative). A wheel of one direction turned with Shift held comes as
    /// `across`, so a gadget that moves only one way reads the one it has.
    across: i32 = 0,
    down: i32 = 0,
    /// The qualifiers as they were.
    qualifier: u32 = 0,
    /// What the window reports as the code, filled in with `GMWR_VERIFY`
    /// (`wheelVerify`); null from a caller that wants no report.
    termination: ?*i32 = null,
    /// Filled in with the gadget that took the turn, by whatever handed the
    /// message on, so that the window can name it.
    gadget: ?*classusr.Object = null,
};

/// GM_POPDOWN.
pub const GpPopDown = extern struct {
    method_id: MethodID = GM_POPDOWN,
    /// The window the gadget is in, to draw itself again; null when the
    /// window is closing, or the gadget is in none.
    gadget_info: ?*GadgetInfo = null,
    /// The popup, down: its gadgets are the program's again.
    requester: *@import("requesters.zig").Requester,
    /// Why: `POPDOWN_USED`, `POPDOWN_DISMISSED` or `POPDOWN_ENDED`.
    how: u32,
};

/// GpPopDown's `how`: a gadget of the popup was used the way that counts,
/// and the window has had its `IDCMP_GADGETUP`.
pub const POPDOWN_USED: u32 = 0;
/// A press beside it, the menu button, Escape, or another window taking
/// the activation.
pub const POPDOWN_DISMISSED: u32 = 1;
/// `EndRequest`, or its window closing.
pub const POPDOWN_ENDED: u32 = 2;

/// GM_WHEEL's answers: not this gadget's - the window's program hears of
/// the turn - ...
pub const GMWR_NOTHING: usize = 0;
/// ...taken, a view or a knob moved and nothing to report...
pub const GMWR_TAKEN: usize = 1;
/// ...or taken and the gadget's value changed: reported as a press let
/// go is, with the code in `termination`.
pub const GMWR_VERIFY: usize = 3;

/// A gadget's value changed by the wheel: the code it is reported with,
/// and the answer that reports it.
pub fn wheelVerify(w: *const GpWheel, code: i32) usize {
    if (w.termination) |t| t.* = code;
    return GMWR_VERIFY;
}

/// What a gadget that moves along one direction takes from a GM_WHEEL: its
/// own direction's notches, or the other direction's when its own are 0 -
/// a slider lying across turns with the plain wheel too.
pub fn wheelNotches(w: *const GpWheel, vertical: bool) i32 {
    const own = if (vertical) w.down else w.across;
    return if (own != 0) own else if (vertical) w.across else w.down;
}

/// GM_KEY: the key that works a gadget was typed.
pub const GpKey = extern struct {
    method_id: MethodID = GM_KEY,
    gadget_info: ?*GadgetInfo = null,
    /// The character, as IDCMP_VANILLAKEY gave it.
    key: u32 = 0,
    /// The same case folded (unicode.library's `FoldChar`), which is what
    /// a gadget's key is compared with: the window folds it, so that a
    /// key matches whatever case it is typed in.
    folded: u32 = 0,
    /// The qualifiers as they were. A gadget that steps through choices
    /// steps back with a Shift key held.
    qualifier: u32 = 0,
    /// What the window reports as the code, filled in with `GMKR_VERIFY`.
    termination: *i32,
    /// Filled in with the gadget that answered, by whatever handed the
    /// message on, so that the window can name it.
    gadget: ?*classusr.Object = null,
};

/// GM_KEY: the key is not this gadget's, or it did nothing.
pub const GMKR_NOTHING: usize = 0;
/// GM_KEY: it worked the gadget, and there is nothing to report.
pub const GMKR_DONE: usize = 1 << 0;
/// GM_KEY: it worked the gadget; the window reports it as a press that
/// finished, with `termination` as the code.
pub const GMKR_VERIFY: usize = 1 << 1;
/// GM_KEY: give the gadget the keyboard, as a press on a line of text
/// would.
pub const GMKR_ACTIVATE: usize = 1 << 2;

/// Whether a `GM_KEY` is this gadget's: the character is the one the
/// gadget answers to, and the gadget is not disabled. Every class that
/// answers `GM_KEY` asks this first.
pub fn keyIsFor(o: *classusr.Object, k: *const GpKey) bool {
    const g = gadget(o);
    return g.key != 0 and g.key == k.folded and g.flags & GFLG_DISABLED == 0;
}

/// Where the key a label marks is: the index in `text` of the character
/// the first `_` marks, or null when nothing is marked. A `_` at the end
/// of the text marks nothing.
pub fn labelMark(text: ?[*:0]const u8) ?u32 {
    const s = text orelse return null;
    var i: u32 = 0;
    while (s[i] != 0) : (i += 1) {
        if (s[i] == '_' and s[i + 1] != 0) return i + 1;
    }
    return null;
}

/// How many bytes the character at `at` in a label takes: the one its `_`
/// marks, which is underlined whole.
pub fn markedLength(text: [*:0]const u8, at: u32) u32 {
    return @intCast(utf8.readZ(text + at).length);
}

/// The most bytes of a label `plainLabel` takes.
pub const plain_label_room = 120;

/// A label, or a line of one, with the `_` that marks its key taken
/// out. Measured and drawn from here it is one piece of text: the
/// letters either side of the mark are kerned and joined as in any
/// other, which pieces drawn one after the other are not, and the
/// marked character is found in it with graphics' `TextOffsetToX`.
pub const PlainLabel = struct {
    /// The text, with a NUL after it.
    bytes: [plain_label_room:0]u8 = undefined,
    /// Its length in bytes.
    len: u32 = 0,
};

/// `piece` put in `plain` without its byte `underscore`, the `_` (below
/// `piece.len`): the marked character then starts at `underscore` of
/// what was put. False, and nothing put, when the piece without the `_`
/// is longer than `plain_label_room`.
pub fn plainLabel(piece: []const u8, underscore: u32, plain: *PlainLabel) bool {
    if (piece.len - 1 > plain_label_room) return false;
    @memcpy(plain.bytes[0..underscore], piece[0..underscore]);
    @memcpy(plain.bytes[underscore .. piece.len - 1], piece[underscore + 1 ..]);
    plain.bytes[piece.len - 1] = 0;
    plain.len = @intCast(piece.len - 1);
    return true;
}

/// The key a label names: the character its `_` marks, case folded by
/// `unicode_base`'s `FoldChar`, or 0 for none.
pub fn labelKey(unicode_base: *UnicodeBase, text: ?[*:0]const u8) u32 {
    const at = labelMark(text) orelse return 0;
    return unicode_base.FoldChar(utf8.readZ(text.? + at).char);
}

/// GM_LAYOUT: the room this gadget is measured against has changed.
pub const GpLayout = extern struct {
    method_id: MethodID = GM_LAYOUT,
    gadget_info: ?*classusr.GadgetInfo = null,
    /// Nonzero when the window was opened with this gadget in it or it has
    /// just been added; zero when the window was resized under it.
    initial: u32 = 0,
};

/// GM_GOINACTIVE.
pub const GpGoInactive = extern struct {
    method_id: MethodID = GM_GOINACTIVE,
    gadget_info: ?*GadgetInfo,
    /// 1 when intuition took it away - the window closed, the gadget was
    /// removed - and 0 when it said it was done.
    abort: u32,
};

// --- strgclass: a line of text a person types ---------------------------------

pub const STRINGA_Dummy = utility.TAG_USER + 0x32000;
/// How much room the buffer has in bytes, the terminating NUL counted: the
/// text is UTF-8, and a character goes in only when all its bytes fit. A
/// gadget made with this and no buffer takes one of its own and gives it
/// back.
pub const STRINGA_MaxChars = STRINGA_Dummy + 0x01;
/// The buffer itself, the caller's: what it holds is what the gadget
/// starts with, and what it holds afterwards is what was typed.
pub const STRINGA_Buffer = STRINGA_Dummy + 0x02;
/// Room to keep what the text was when it was activated, so that Escape
/// puts it back. One of its own if the gadget made its buffer.
pub const STRINGA_UndoBuffer = STRINGA_Dummy + 0x03;
/// Open only: where an edit hook's work goes, as long as the buffer. The
/// gadget takes its own when it is not given one.
pub const STRINGA_WorkBuffer = STRINGA_Dummy + 0x04;
/// Where the cursor is, in bytes; a position inside a character is moved
/// back to where the character starts.
pub const STRINGA_BufferPos = STRINGA_Dummy + 0x05;
/// Which character is the first one shown, for a line longer than the box,
/// in bytes as `STRINGA_BufferPos` is.
pub const STRINGA_DispPos = STRINGA_Dummy + 0x06;
/// The keymap the keys are read through. Null is the default one.
pub const STRINGA_AltKeyMap = STRINGA_Dummy + 0x07;
/// The font the text is drawn in. Not read yet: the text is drawn in the
/// RastPort's own.
pub const STRINGA_Font = STRINGA_Dummy + 0x08;
/// Two pens - the text's and the ground's - as a `[*]const graphics.Pen`,
/// drawn in while the gadget is not being typed into. A pen here is a
/// whole 0xAARRGGBB colour, so two do not fit in one value as two pen
/// numbers once did: the value is where they are.
pub const STRINGA_Pens = STRINGA_Dummy + 0x09;
/// The same two while it is being typed into; without them, `STRINGA_Pens`.
pub const STRINGA_ActivePens = STRINGA_Dummy + 0x0A;
/// True types over what is there rather than pushing it along.
pub const STRINGA_ReplaceMode = STRINGA_Dummy + 0x0D;
/// The gadget's own edit hook, a `*utility.Hook` called for each key after
/// the global one, with the `SGWork` as its object (`sghooks.zig`).
pub const STRINGA_EditHook = STRINGA_Dummy + 0x0B;
/// All the `SGM_` modes at once.
pub const STRINGA_EditModes = STRINGA_Dummy + 0x0C;
/// True: the text keeps its length - `SGM_FIXEDFIELD`.
pub const STRINGA_FixedFieldMode = STRINGA_Dummy + 0x0E;
/// True: control characters go into the text - `SGM_NOFILTER`.
pub const STRINGA_NoFilterMode = STRINGA_Dummy + 0x0F;
/// True: the Help key ends the gadget with a code of 0x5F - `SGM_EXITHELP`.
pub const STRINGA_ExitHelp = STRINGA_Dummy + 0x13;
/// Where the text sits in its box: `GACT_STRINGLEFT`, `GACT_STRINGCENTER`
/// or `GACT_STRINGRIGHT`.
pub const STRINGA_Justification = STRINGA_Dummy + 0x10;
/// The text read as a number, for a gadget that holds one.
pub const STRINGA_LongVal = STRINGA_Dummy + 0x11;
/// The text itself, as a C string: what a program reads when the gadget
/// says it has finished.
pub const STRINGA_TextVal = STRINGA_Dummy + 0x12;
/// `(bool)` The text is not shown: an asterisk is drawn for each of its
/// characters, and a press lands where one of those is. What was typed is
/// in the buffer as it always is - this hides it from whoever is looking
/// at the screen, nothing more.
pub const STRINGA_Secret = STRINGA_Dummy + 0x14;

/// The text against the left edge of the box, the middle, or the right.
pub const GACT_STRINGLEFT: u32 = 0x0000;
pub const GACT_STRINGCENTER: u32 = 0x0200;
pub const GACT_STRINGRIGHT: u32 = 0x0400;

/// How much room a string gadget takes when it is told none.
pub const SG_DEFAULTMAXCHARS: u32 = 128;
