// SPDX-License-Identifier: MPL-2.0
//! intuition.library as a library: its base, and the Expunge vector that
//! keeps it in memory.

const sdk = @import("sdk");
const exec = sdk.exec;
const intuition = sdk.intuition;
const graphics = sdk.graphics;
const ExecBase = sdk.interface.exec.ExecBase;
const UtilityBase = sdk.interface.utility.UtilityBase;
const GraphicsBase = sdk.interface.graphics.GraphicsBase;
const LayersBase = sdk.interface.layers.LayersBase;
const Class = intuition.Class;
const _window = @import("window/_window.zig");
const _input = @import("input/_input.zig");
const _menus = @import("input/menus.zig");
const _gadget = @import("gadget/_gadget.zig");

/// The base: everything about the library that can change.
///
/// A library's memory is exec's, not the image's, so nothing here may
/// become a global. What a caller holds is the `lib` field, handed out as
/// the opaque `sdk.interface.intuition.IntuitionBase`.
pub const IntuitionBase = extern struct {
    lib: exec.Library,
    /// SysBase, to call exec through its jump table.
    sys_base: *ExecBase,
    /// utility.library, opened by the init and kept: every message goes
    /// through CallHookPkt, and imageclass's attributes through its pack
    /// calls.
    utility_base: *UtilityBase,
    /// graphics.library, opened by the init and kept: an image draws
    /// through it, and a screen is a RastPort on a display.
    graphics_base: *GraphicsBase,
    /// layers.library, opened by the init and kept: a screen's windows and
    /// its title bar are layers of its display.
    layers_base: *LayersBase,
    /// unicode.library, opened by the init and kept: a string gadget's
    /// cursor steps over a text's clusters.
    unicode_base: *sdk.interface.unicode.UnicodeBase,
    /// rtg.library, opened by the init and kept when there is one: a screen
    /// is a buffer of its display's, allocated and shown through it.
    rtg_base: ?*sdk.interface.rtg.RtgBase,
    /// The open screens, front to back: the first of a display's is the
    /// one it shows.
    screen_list: exec.MinList,
    /// The displays screens are on (`Display`, screen/_screen.zig).
    displays: exec.MinList,
    /// Where the displays stand for the pointer (screen/_desk.zig): laid
    /// under `screen_lock`, and written and copied under `desk_lock` - the
    /// input handler reads it on input.device's task.
    desk: @import("screen/_desk.zig").Desk,
    /// The first board as the screens last followed it (screen/_follow.zig):
    /// the board whose screens go to the first board when another is the
    /// first. Under `screen_lock`; null until a display is added on the
    /// first board or the screens follow it.
    first_board: ?*sdk.rtg.RtgBoard,
    /// Guards `screen_list` and `displays`. Held while a gadget's class
    /// runs - the input task handles each event under it -, so it is never
    /// what a task waits for that a class may be waiting on.
    screen_lock: exec.SignalSemaphore,
    /// Guards `pub_screens`, the default public screen, and every public
    /// screen's lock count and `PSNF_` flags: `LockPubScreen` and its
    /// kind wait for this one only, so a task that runs no class - one
    /// that lays out a datatype's object, which a class may wait for while
    /// the screens are held - can lock a public screen. Taken after
    /// `screen_lock` when both are; a screen joins or leaves `pub_screens`
    /// with both held, so the list may be read under either.
    pub_lock: exec.SignalSemaphore,
    /// The public screens, as `PubScreenNode`s, oldest first.
    pub_screens: exec.List,
    /// The screen `LockPubScreen(null)` answers, or null for Workbench.
    default_pub: ?*@import("screen/_screen.zig").Screen,
    /// `SetPubScreenModes`' bits.
    pub_modes: u32,
    /// timer.device, opened the first time something waits (`_misc.wait`):
    /// the request each wait copies.
    timer_io: sdk.devices.timer.TimeRequest,
    timer_open: bool,
    /// DisplayBeep's sound (`IPREFS_BeepSound`): a copy of the one given,
    /// the samples after it in one block, or null for none. audio.device,
    /// opened for triggers alone the first time a beep is heard, the
    /// request each beep is sent in, and the port it comes back to, which
    /// signals nobody - the next beep finds it there. `beep_unheard`: the
    /// device would not open, so a beep only flashes until another sound
    /// is given. All under `beep_lock`.
    beep_sound: ?*intuition.BeepSound,
    beep_io: sdk.devices.audio.IOAudio,
    beep_port: exec.MsgPort,
    beep_open: bool,
    beep_sent: bool,
    beep_unheard: bool,
    /// Whether a beep flashes the display (`IPREFS_BeepFlash`): 0 or 1.
    beep_flash: u32,
    beep_lock: exec.SignalSemaphore,
    /// The alert up, if one is; one at a time, under `alert_lock`.
    alert: @import("misc/_misc.zig").AlertState,
    alert_lock: exec.SignalSemaphore,
    /// The system's fonts by `SYSFONT_*`, each held open here, or null for
    /// pospaz; set by `SetSystemFonts` and read under `system_font_lock`.
    system_fonts: [3]?*graphics.TextFont,
    system_font_lock: exec.SignalSemaphore,
    /// The global edit hook every string gadget's keys go through first
    /// (`SetEditHook`), and intuition's own, which it is until changed.
    edit_hook: *@import("sdk").utility.Hook,
    default_edit_hook: @import("sdk").utility.Hook,
    /// The public classes, newest first. Each node is a class's
    /// dispatcher hook, which is the class's first field.
    class_list: exec.MinList,
    /// The tasks that have windows open, an `Opener` each with the end
    /// hook that closes what the task leaves open; under the screen list's
    /// semaphore.
    openers: exec.MinList,
    /// Guards `class_list` and every class's counts while they are
    /// checked against it.
    class_lock: exec.SignalSemaphore,
    /// The classes this library makes for itself, kept so a test can give
    /// them back. None is ever freed on the machine.
    root_class: ?*Class,
    image_class: ?*Class,
    ic_class: ?*Class,
    model_class: ?*Class,
    /// Kept for the windows too: every border is made of a frameiclass
    /// frame and sysiclass gadget images.
    frame_class: ?*Class,
    sys_class: ?*Class,
    /// Every gadget is a gadgetclass object, and its part of one is how
    /// this library reaches a gadget's box and flags.
    gadget_class: ?*Class,
    button_class: ?*Class,
    /// propgclass, the slider.
    prop_class: ?*Class,
    /// frbuttonclass, a button with a frame of its own.
    frbutton_class: ?*Class,
    /// groupgclass, a gadget made of gadgets.
    group_class: ?*Class,
    /// fillrectclass, a box of one colour.
    fillrect_class: ?*Class,
    /// itexticlass, an image whose shape is words.
    itext_class: ?*Class,
    /// strgclass, a line of text a person types.
    string_class: ?*Class,
    /// layoutgclass, a group that places its members itself.
    layout_class: ?*Class,
    /// windowclass, a window described by an object.
    window_class: ?*Class,
    /// pointerclass, a mouse pointer a window can have.
    pointer_class: ?*Class,
    /// The height of the ROM font a screen opens with when it is given
    /// none, and what `IntuiTextLength` measures a run without a font in.
    /// It starts at `default_font_height`.
    font_height: u32,
    /// The window the border colours say is active, or null.
    active_window: ?*_window.Window,
    /// How many times a window has been made active: each activation's
    /// number goes into the window, so the one active before a closing
    /// window is the highest number left on its screen.
    activations: u32,
    /// The number the newest window was given (`Window.number`): each one
    /// opened takes the next, and 0 is never one.
    window_numbers: u32,
    /// The handler on input.device's chain, its task, and what the pointer
    /// is doing.
    input: _input.State,
    /// The mouse pointer: the picture its board has, and whether it shows.
    pointer: @import("input/pointer.zig").State,
    /// The task that moves it, which the input handler hands each move.
    pointer_mover: @import("input/pointer.zig").Mover,
    /// The drag on, if one is: the picture laid over the display.
    drag: @import("input/drag.zig").State,
    /// The menu session: what it is waiting for, and what it shows.
    menu: _menus.State,
    /// The verify out to a window, and where its reply comes back.
    verify: @import("input/verify.zig").State,
    /// How far apart two clicks may be and still be a double-click.
    double_seconds: u32,
    double_micros: u32,
    /// When the on-screen keyboard comes up (`IPREFS_Keyboard`).
    keyboard_mode: u32,
    /// Whether a window may be moved partly past its screen's edges
    /// (`IPREFS_OffScreen`): 0 or 1.
    off_screen: u32,
    /// Whether the gadgets in the title bars are wide
    /// (`IPREFS_WideGadgets`): 0 or 1.
    wide_gadgets: u32,
    /// What a window looks like on a screen whose windows are composed:
    /// the radius of its corners, the size of its shadow, how many
    /// milliseconds it fades in and out in (`IPREFS_WindowCorners`,
    /// `IPREFS_WindowShadow`, `IPREFS_WindowFade`); 0 for none.
    window_corners: u32,
    window_shadow: u32,
    window_fade: u32,
    /// The windows fading in or out, under the screen list's lock
    /// (window/_fade.zig).
    fades: exec.MinList,
    /// The RastPorts `ObtainGIRPort` has given out, and the layer held for
    /// each, so that the release can let the right one go.
    held: [_gadget.held_max]_gadget.Held,
    /// keymap.library, opened by the init when it is there: a key becomes
    /// IDCMP_VANILLAKEY through it. Null without it, and then keys are only
    /// ever IDCMP_RAWKEY.
    keymap_base: ?*sdk.interface.keymap.KeymapBase,
    /// The system's default style: what every part looks like where
    /// neither a gadget's own style nor its screen's says. Read by the
    /// compiler into the ROM's constant data, so it is never allocated
    /// and never freed.
    default_style: ?*const sdk.intuition.Style,
    /// The system's style (`SetStyle` with no screen): asked after a
    /// screen's own and before the default, so it changes every screen at
    /// once. Null until one is given; replaced under `look_lock`.
    system_style: ?*sdk.intuition.Style = null,
    /// Raised each time a screen's style or the system's is replaced
    /// (`SetStyle`): a class that keeps what it drew in a style draws it
    /// again when this has moved on.
    style_serial: u32 = 0,
    /// The system's pens: what a screen opened without pens of its own
    /// takes (`SetScreenPens` with no screen). The built-in ones until
    /// then.
    system_pens: [sdk.intuition.screens.NUMDRIPENS]sdk.graphics.Pen,
    /// motion.library, opened the first time a style asks for a
    /// transition; null before, and where there is none.
    motion_base: ?*sdk.interface.motion.MotionBase = null,
    /// The look as a drawing reads it: the system's style and each
    /// screen's (`draw_info.style`), which a lookup reads and `SetStyle`
    /// replaces, and the system's pens. A spinlock: a lookup is a few
    /// lines, made while drawing, on either core.
    look_lock: exec.Lock,
    /// A gadget's mark to be drawn again (`GFLG_REFRESH`), set by any task
    /// - motion.library's among them - and taken by the input task, and
    /// `motion_base` as it is first set. A spinlock.
    mark_lock: exec.Lock,
    /// `desk` while it is written, and while the input handler copies
    /// it. A spinlock.
    desk_lock: exec.Lock,

    /// This library as a caller sees it, to call its own functions through
    /// the jump table.
    pub fn iface(ib: *IntuitionBase) *sdk.interface.intuition.IntuitionBase {
        return @ptrCast(ib);
    }
};

/// LibExpunge: a module in the ROM stays. Its classes are on the list and
/// programs hold objects of them, and the image it came from cannot be
/// read back in.
pub fn expunge(_: *exec.Library) callconv(.c) ?*anyopaque {
    return null;
}
