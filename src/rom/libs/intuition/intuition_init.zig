// SPDX-License-Identifier: MPL-2.0
//! intuition.library's ROM tag, and the init routine it names.
//!
//! The tag is a cold-start, auto-init resident at priority 18, under
//! layers.library and graphics.library, which the init opens along with
//! utility.library and, when it is there, keymap.library. exec builds the
//! library from the InitTable - the jump table is intuition_lvo.zig's - and
//! calls `init`, which makes the public classes.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const graphics = sdk.graphics;
const layers = sdk.layers;
const intuition = sdk.intuition;
const ExecBase = sdk.interface.exec.ExecBase;
const intuition_lvo = @import("intuition_lvo.zig");
const IntuitionBase = @import("intuition_base.zig").IntuitionBase;
const rootclass = @import("classes/rootclass.zig");
const imageclass = @import("classes/imageclass.zig");
const icclass = @import("classes/icclass.zig");
const modelclass = @import("classes/modelclass.zig");
const frameiclass = @import("classes/frameiclass.zig");
const sysiclass = @import("classes/sysiclass.zig");
const gadgetclass = @import("classes/gadgetclass.zig");
const buttongclass = @import("classes/buttongclass.zig");
const propgclass = @import("classes/propgclass.zig");
const frbuttonclass = @import("classes/frbuttonclass.zig");
const groupgclass = @import("classes/groupgclass.zig");
const fillrectclass = @import("classes/fillrectclass.zig");
const itexticlass = @import("classes/itexticlass.zig");
const strgclass = @import("classes/strgclass.zig");
const layoutgclass = @import("classes/layoutgclass.zig");
const windowclass = @import("classes/windowclass.zig");
const pointerclass = @import("classes/pointerclass.zig");

/// The version of utility.library the hook and pack calls are taken from.
const UTILITY_VERSION = 1;

/// The version of unicode.library the cluster calls are taken from.
const UNICODE_VERSION = 1;

/// The name it is opened by, and the name in its ROM tag and on exec's
/// library list. The SDK's, so a caller and the library cannot disagree.
pub const LIBRARY_NAME = intuition.INTUITIONNAME;
pub const LIBRARY_VERSION = 1;
/// 2: the object system. 3: icclass, modelclass and the image calls.
/// 4: screens. 5: windows, frameiclass and sysiclass. 6: gadgets:
/// gadgetclass, buttongclass and the gadget calls. 7: the rest of the
/// classes - propgclass, strgclass, groupgclass, frbuttonclass,
/// fillrectclass and itexticlass. 8: the classes read against their own
/// sources and put right, the input rules with them; a gadget draws in a
/// RastPort of its own; and the window tags - its pens, its flags in bulk,
/// which border holds the size gadget, zoom and GimmeZeroZero. 9: text
/// and lines drawn from a description (PrintIText, DrawBorder), a run of
/// text measured, and the screens held still (LockIBase). 10: a window's
/// box flipped (ZipWindow), its titles changed and its screen title shown,
/// its limits set, and a gadget turned off and on. 11: the easy
/// requester. 12: menus - the strip, its panels and subitems, checkmarks,
/// shortcuts, IDCMP_MENUVERIFY and IDCMP_MENUHELP, and lent menus. 13:
/// requesters in a window and the double-click requester, the requester
/// from IntuiTexts, ActivateGadget and DoGadgetMethodA. 14:
/// IDCMP_SIZEVERIFY, the verifies in a file of their own. 15:
/// layoutgclass and GM_DOMAIN; a group's member reports in its own name.
/// 16: windowclass, and WA_Position. 17: the check box and radio button
/// images, and menus made and laid out from a table (CreateMenusA,
/// FreeMenus, LayoutMenusA, LayoutMenuItemsA). 18: the mouse pointer,
/// pointerclass and SetWindowPointerA. 19: the system's fonts
/// (SetSystemFonts, OpenSystemFont, WA_SysFont). 20: styles - the look of
/// the parts of a gadget given as a tag list (SA_Style, GA_Style),
/// DrawPart and GetStyleAttr, DrawInfo version 3, and frameiclass drawn
/// from the style. 21: a style's background as a fill style - a gradient
/// or a tile (STYLE_BackgroundFill). 22: everything intuition draws from
/// the style - sysiclass, scroll bars, fields, window borders, the screen
/// bar, menus, requesters - and StylePens for the classes on the disk.
/// 23: hover and focus (GFLG_HOVERED, GFLG_FOCUSED), and SetStyle - a
/// screen's style or the system's replaced while it is open. 24:
/// QueueGadgetRefresh, GA_Animate and SA_Animate, for gadgets that move.
/// 25: WA_NoActivate, a window pressed beside whatever has the input, and
/// the on-screen keyboard while a field is typed into
/// (Preferences.keyboard); STYLE_BorderGap; ImpDraw.style. 26:
/// SetScreenPens - a screen's pens, or the system's, changed while open.
/// 27: STYLE_Alone, a style that stands on the default alone; a gadget
/// drawn for being hovered is drawn with GREDRAW_STATE. 28: GetPrefs,
/// GetDefPrefs and SetPrefs take tag lists (IPREFS_), the fonts, the
/// pens and the style among them. 29: a screen's place on its display -
/// MoveScreen, ScreenPositionTagList, SA_Top, SA_Draggable, SA_Exclusive -
/// and screens dragged by their bar. 30: an IntuiText is a tag list of
/// IT_ tags - PrintIText, IntuiTextLength, itexticlass, GA_IntuiText,
/// menu items, SYSREQ_ - with a style for each run (IT_Style). 31:
/// GadgetStyleState, a gadget's transition for a class of its own. 32:
/// the mouse wheel - GM_WHEEL to the gadget under the pointer,
/// IDCMP_MOUSEWHEEL and WMHI_MOUSEWHEEL to the window's program. 33:
/// GA_ClipRect, a gadget's clip, held by ObtainGIRPort; a layout's labels
/// move with it; a value the wheel changes reported as GADGETUP
/// (GMWR_VERIFY). 36: the active window closed, the window on its screen
/// that was active before it is active again. 37: a refresh with nothing
/// left to redraw draws nothing; only the part of the border that shows
/// is drawn; a GimmeZeroZero window's two layers move in one pass. 38: a
/// window sized without flicker - nothing cleared on it first, the
/// gadgets and what a size leaves behind drawn aside an area at a time -
/// and sized by the user a step at a time, each when the program has
/// answered the last IDCMP_NEWSIZE; a gadget drawn whole is drawn aside.
/// 39: the depth gadget brings a window another one overlaps from in
/// front to the front and sends one nothing covers to the back, Shift
/// always to the back; the bar's gadgets have the shape of their
/// drawings' grids, depth and zoom flush with the window's right edge.
/// 40: windowclass keeps the qualifier and the gadget of the message it
/// answered last (`WINDOWA_Qualifier`, `WINDOWA_GadgetID`) and makes
/// scroll bars in its window's borders (`WINDOWA_VertScroller`,
/// `WINDOWA_HorizScroller`).
/// 41: a mouse that says only how far it went - a USB mouse - moves the
/// pointer: its distances are added up into pointer positions, kept on
/// the front screen, its buttons pressed where the pointer is; the
/// keyboard on the screen stays away while a keyboard is plugged in.
/// 42: a tablet's place (IESUBCLASS_TABLET) puts the pointer as far across
/// the front screen. 43: IntuiMessages are the system's memory, not the
/// task's that set them off. 44: the windows a task leaves open are closed
/// when it ends (an end hook per task with windows open). 45: the title
/// bars' gadgets narrow, or wide with IPREFS_WideGadgets. 46: DisplayBeep
/// plays a sound through audio.device (IPREFS_BeepSound) and flashes as
/// IPREFS_BeepFlash says. 47: every window has a number no other window
/// is given (WA_Number), and FindWindowNumber finds it while it is open.
/// 48: a USB device plugged in or pulled out (IECLASS_USB) is told to
/// every window that asks (IDCMP_USBCHANGE, WMHI_USBCHANGE).
/// 49: what a screen's pixels are, read from it (SA_PixelFormat) or from
/// a window on it (WA_PixelFormat).
/// 50: input.device and the input and pointer tasks' stacks, started with
/// the first screen, are the system's, not that screen's opener's.
/// 51: a window is dragged a step a frame at most, as it is sized.
/// 52: a screen on a board that composes (RTGBF_COMPOSE) has its windows
/// composed, each in a buffer of its own.
/// 53: a tablet reaches no further down than the display, so a screen
/// pulled down follows the pointer and goes no further; a gadget's
/// RastPort holds its window's layer as the window's does.
/// 54: on a composed screen a window has round corners and casts a
/// shadow, and fades in as it opens and out as it closes, with motion
/// (IPREFS_WindowCorners, IPREFS_WindowShadow, IPREFS_WindowFade).
/// 55: a composed screen's ground has no buffer of its own
/// (LATAG_NoBuffer): it is painted by its backfill wherever it is seen.
/// 56: WA_NoBuffer - a window with no border painted by its backfill
/// alone, with no buffer of its own, on a composed screen.
/// 57: WA_StayInFront - a window in front of every ordinary one, as a
/// dock is; the on-screen keyboard in front of those too.
/// 58: SA_Dragging - whether a picture is dragged across a screen.
/// 59: a gadget in the border redrawn over the border in a picture of
/// its own size, in a window of any size.
/// 60: PART_TOOL, a tool's button flat until the pointer is over it, and
/// GFLG_HOVERLOOK - a gadget drawn again under the pointer whatever the
/// style.
/// 61: layoutgclass's CHILDA_Aspect - a child that keeps its shape - and
/// LAYOUTA_FrameRecessed, a sunk frame; a window grows to what its layout
/// needs once a row of it wrapped deeper or it was squeezed onto a small
/// screen.
/// 62: DIMTEXTPEN, the thirteenth pen (DRI_VERSION 4): text that says
/// less, mixed from TEXTPEN and BACKGROUNDPEN unless given.
/// 63: windowclass's WM_RETHINK - the layout measured and placed again
/// after a gadget in it changed size, the window grown to it; a window
/// grown to its layout is no smaller than it from then on.
/// 64: groupgclass's hit test names the member under the point or none,
/// keeping nothing from an earlier one - the pointer passing over a
/// member no longer leaves it the one a later press goes to.
/// 65: layoutgclass's LAYOUTA_AddSpace - a space that takes the spare
/// room of a row or column, so what follows it goes to the far end.
/// 66: a style's colour may be a blend of up to three screen pens
/// (`style.blend`); PART_TOOL's grounds and edges are blends, its frame
/// one pixel flat with round corners.
/// 67: the popup requester (POPUPREQ) a gadget puts up from where it is
/// pressed, over the screen - in front of every window, cut only at the
/// screen's edges and moved onto it where it would go off it - and taken
/// down by any of its gadgets used, a press beside it, the menu button,
/// Escape or the window losing the activation, one used in a popup put up
/// from a popup taking both down; GM_POPDOWN, which tells the gadget it is
/// down; GM_DOMAIN's attrs (gpd_Attrs), attributes to answer for as if
/// they were set; a member that joins a group in a window or a requester
/// is that window's or that requester's gadget too, and one that leaves is
/// neither, nor cut to the group's clip; a requester's layer paints its
/// fill as its ground, so a gadget in it that erases, or is drawn aside,
/// stands on the fill and not on junk; and a gadget on a layer that paints
/// no ground is drawn in place.
/// 68: windowclass replies IDCMP_NEWSIZE at the next WM_HANDLEINPUT, so a
/// sizing's next step waits until the program is done with the last one.
/// 69: PART_TOOL disabled has a text pen of its own, faded into the ground
/// as a disabled command picture is, so a tool button needs no ghost.
/// 70: layoutgclass hides a child and shows it again (CHILDA_Hidden), and
/// its CHILDA_ tags reach a child it has already (LAYOUTA_ModifyChild): a
/// part of a window that comes and goes - a ribbon, a find line - keeps
/// its place among the others.
/// 71: on a composed screen a step of a sizing reaches the display once it
/// is drawn: what intuition and the program draw in the window for it is
/// gathered until the program has replied its IDCMP_NEWSIZE.
/// 72: a group sized by its window (GA_RelWidth, GA_RelHeight) keeps that
/// size when a member joins: a layout's child shown again no longer turns
/// the window's layout into one as big as the whole window, over its
/// border.
/// 73: a sizing step's new size reaches the display with what is drawn at
/// it, the whole step at once - no grey band or bare shadow before the
/// window is drawn; a group draws only the members a band of the room
/// reaches, and a size draws the border and room once, not again for its
/// repair. The input task has the standard stack.
/// 74: layoutgclass CHILDA_Replace, a child put in another's place, a
/// hidden one hidden. A
/// line of text with the keys gives way to the menu button: it ends
/// without an answer, and the press opens the menus. Its edit goes to the
/// start or end with Shift and a cursor key, and Shift-Backspace and
/// Shift-Delete take out everything before or after the cursor.
/// 75: SA_Board - a screen's display, for a video layer - and
/// windowclass's WMHI_CHANGEWINDOW, the window moved or sized.
/// 76: Amiga-M and Amiga-N cycle the screens.
/// 77: a window grown to its layout stops at the screen's edges, and a
/// layout with less room than its children's least lengths takes the
/// shortfall off them in proportion rather than letting them stand past
/// its box.
/// 78: a group made with a size (GA_Width, GA_RelWidth, GA_Height,
/// GA_RelHeight) keeps it; only one made without starts at none.
/// 79: strgclass's STRINGA_Secret, a line that shows an asterisk for each
/// character typed into it.
/// 80: ActiveWindow, WindowUnderPointer, NextWindow, FrontScreen and
/// HidePointer - what a program that acts on the windows and the pointer
/// of the whole machine has to be able to ask.
/// 81: WA_Task - the task that opened a window, so a program listing the
/// windows can tell which program each belongs to.
/// 82: HideWindow and ShowWindow - a window put away without being
/// closed, nothing of it on the display and nothing of the input
/// reaching it, open all the while (WA_Hidden); layers 15's hidden layer
/// under it.
/// 83: HideControl and the hide gadget - a window takes in the hidden
/// windows of its screen, and while one does, the screen's other windows
/// carry a fourth gadget in the title bar that puts them away
/// (HIDEIMAGE, GTYP_WHIDE, WA_HideGadget); the host closing brings them
/// all back.
/// 84: a window put away fades out and the fade hides it, and one
/// brought back is shown unseen and fades in (IPREFS_WindowFade), on a
/// screen whose windows are composed; turned round where it is when it
/// is asked for the other way round while it fades.
/// 85: a window put away into a window that takes the hidden ones in
/// flies there instead of fading - a picture of its pixels stretched into
/// a box walking to the taker's own, the dock's row (layers 16's
/// FlyLayer) - and grows back out of it when it is brought back.
/// 86: a flight takes three times as long as a fade, which is what the
/// preference times: a fade is taken in where the window already is,
/// while a flight has to be followed across the screen.
/// 87: the mark of an item with subitems is written in UTF-8, as every
/// text graphics draws.
/// 88: a key is a code point - IDCMP_VANILLAKEY carries it, menu
/// shortcuts and gadget keys are matched by case folding - and a string
/// gadget's buffer is UTF-8, stepped and edited a character whole.
/// 89: a string gadget's cursor and the character a press lands on are
/// where graphics drew the line (TextOffsetToX, TextXToOffset), and a
/// label with a marked key is measured and drawn as one piece of text
/// (`gadgetclass.plainLabel`), so a font that shapes its text kerns
/// across the mark. A string gadget's cursor keys step over a letter
/// with its marks, and Delete takes them out together.
/// 90: a string gadget steps and deletes by Unicode's clusters - a
/// syllable of joined consonants is one - and a key that sends several
/// characters types them all, the edit hooks called for each.
/// 91: a window that stops being the active one takes the keys from its
/// gadget.
/// 92: a mouse's distance and a tablet's place go on down the input
/// chain as the pointer position they made, in the front screen's
/// pixels, so a console's text is selected with any pointer.
/// 93: a disk in or out, new preferences and a USB device plugged in or
/// pulled out reach intuition's task from the input chain, so the
/// windows that listen for them are told when it happens.
/// 94: a character typed by no key (IECLASS_CHARACTER) goes to the gadget
/// that has the keyboard, a string gadget takes it into its text, and a
/// window that listens for characters is told it (IDCMP_VANILLAKEY).
/// 95: ReturnActivation - a window that borrowed the keyboard gives it
/// back to the window it took it from, and to the gadget of that one
/// that had the input. 96: an event that is neither a key's nor the
/// pointer's - a character typed by no key, a disk, a device - leaves
/// the qualifiers held as they are.
/// 97: whether a display is in bands is written once a show has answered
/// RTGERR_OK, so a display that a refused show left in its bands is
/// asked again the next time its screens are shown; bands the board
/// refuses while others are up give way to the front screen alone.
/// 98: a screen's depth is what rtg.library says a pixel of its format
/// takes (RtgFormatBits).
/// 99: screens pulled down are shown as bands with ShowBoard, in the mode
/// the board is in.
/// 100: a screen's second buffer is handed on whole with RefreshRect.
/// 101: the first screen of a display opens in the mode the display's
/// settings line names (rtg.library, display.prefs): where that is not
/// the mode of its first picture, the display is put in it, with a
/// picture of that size.
/// 102: the screens follow the machine's display: the input task is
/// told when the boards change, and a screen that is not on the first
/// board is given to it with its buffers (RehomeBitMap), shown there in
/// the mode nearest its size, the pointer with it. ChangeScreenBuffer
/// gives a buffer made before the move to the screen's board.
/// 104: a gadget made with GA_MenuButton takes the menu button pressed
/// over it, as the select button presses it, and the menus stay shut.
/// 105: windowclass's WMHI_MOUSEMOVE, and WINDOWA_MouseX and
/// WINDOWA_MouseY, where the pointer was at the message answered last.
/// 106: WA_MenuBar - a window's menu titles kept in its screen's bar while
/// it is active, a click on one opening them.
/// 107, version 1: a sizing with the size gadget ends with an
/// IDCMP_NEWSIZE without the button in its qualifier, also when its last
/// step changed nothing.
/// 108: a gadget drawn for a change is drawn aside into a picture of its
/// box alone, whatever the box's size or place; a large one was drawn in
/// place, cleared and drawn over where it shows.
/// 109: the pointer is counted on the display and placed on a screen at
/// the ratio the display shows it: a screen shown scaled - its board put
/// in another mode under it - takes a click where the pointer is, and
/// the pointer reaches the whole display and no further.
/// 110: a screen pulled down when its display is put in a mode of another
/// width is moved with the band rtg.library moved, by the ratio of the
/// widths: the pointer finds it where it shows, and a drag of it starts
/// where it is. One moved to another display does the same.
/// 111: each board a screen is on is a display of its own - its home,
/// its bands - and an alert holds only the display it is shown on.
/// 112: a screen opens on the board SA_Board or SA_BoardName names, in
/// the mode SA_BoardMode asks for where it is the board's first; with
/// neither, on the display the pointer is on. A board that shows nothing
/// is lit by intuition in its settings line's mode, else its monitor's.
/// 113: the pointer is on one display at a time and goes across the
/// desk - the displays side by side in the boards' order - past an edge
/// another display meets, staying on its display while a button is held
/// or a picture dragged. FrontScreen, NextWindow, the alert and a screen
/// opened on no named board take the pointer's display; window messages
/// and SA_MouseX count the pointer on the window's own screen.
/// 114: at a change of the boards only the screens of a board that is
/// gone, and those of the board that was the first when another is the
/// first now, go to the first board; every other display keeps its
/// screens - through a mode set on its board, and while its monitor is
/// away.
/// 115: a display stands on the desk where its board's settings line
/// puts it (PLACE=x,y), the others side by side from the desk's 0,0 in
/// the boards' order; a line that moves one lays the desk again.
/// 116: a screen moves to another monitor (ScreenToBoard): made again in
/// the size of that display's screens, its RastPorts and layers carried
/// along, its windows laid out for the new size; the screens of a gone
/// or former first board are made again the same way where the first
/// board has screens in another size. An SB_SCREEN_BITMAP buffer stands
/// for the screen's own wherever it is; ChangeScreenBuffer refuses a
/// buffer of another size than the screen.
/// 117: a screen moved by hand: the left command key with Shift and M
/// sends the front screen of the pointer's display to the next monitor,
/// the pointer with it; a screen dragged by its bar past an edge where
/// another display meets goes over there, and the drag goes on.
/// 118: a plain screen of intuition's own on every monitor that has no
/// other once a screen is up (screen/_plain.zig): no bar, the screen
/// pens' background, on the board's picture, behind every screen that
/// comes; opened by the input task after a close, a move and a change of
/// the boards; refused by CloseScreen and ScreenToBoard; it gives way to
/// a screen asking for another mode, and closes with its board. The
/// menu and middle buttons reach the active window only from its own
/// display.
/// 119: GetDeskPlace, where a board's display stands on the desk.
/// 120: a display follows its board's settings line: a line that names
/// another mode puts it in that mode at once, every screen on it made
/// again at the new size.
/// 121: a public screen opened without a title is called by its public
/// name in its bar.
/// 122: a screen made again on another display or in another mode takes
/// its windows' gadgets along: they draw on its new picture. A display a
/// plain screen comes to shows the pointer again where it is on it. A
/// display other than the first whose settings line names no place
/// stands right of the one that ends furthest right on the desk, never
/// over a placed one.
/// 123: a window that is not the active one draws what shows a choice or a
/// value in grey - a knob, an indicator, a selection, anything pressed or
/// checked: its gadgets are handed the screen's DrawInfo with
/// DRIF_INACTIVE, and drawn again as the window gains or loses the
/// activation. A window that never takes it or has no border keeps its
/// colours.
/// 124: the system's pointers by name (E10): WA_PointerType with
/// POINTERTYPE_* for OpenWindowTagList and SetWindowPointerA - the text
/// pointer, the hand, the crosses, four ways, not allowed, the hands that
/// grab, zoom, the arrows that size, the arrow with a question mark, a
/// ring, a plus, a bent arrow and a menu. A gadget made with
/// GA_HoverMoves is told of the pointer's moves over it while nothing is
/// held, and when it leaves (GM_HOVER, GMHF_LEAVE); the pointer it
/// answers is shown while the pointer is over it, before the active
/// window's own but not its busy or hidden one. strgclass's gadgets are
/// made with it and answer the text pointer.
/// 125: the public screens under a semaphore of their own: LockPubScreen,
/// UnlockPubScreen, GetDefaultPubScreen, SetDefaultPubScreen,
/// PubScreenStatus and NextPubScreen no longer wait for the screen list's,
/// which is held while a gadget's class runs. A task laying out a
/// datatype's object - an SVG picture of a page, which looks up the
/// default public screen as it is made - deadlocked against a program
/// whose SetGadgetAttrsTagList disposed of the object, waiting for that
/// layout, with the screens held.
/// 126: a string gadget's clusters asked of unicode.library.
/// 127: a key typed in a window folded by unicode.library before the
/// gadgets are asked (GpKey's `folded`), a label's key with it.
/// 128: a display whose board is in no mode shows nothing rather than
/// failing: a driver loaded while screens are up (`Rtg RETRY`) can make
/// a board the first, and the screens move to it, before its mode is set.
/// 129: a gadget that has the input with no button held - a line of text
/// being typed into, a page that has the keys - holds nothing the pointer
/// does: what is under the pointer is hovered (GM_HOVER) and shows its
/// pointer, as with no gadget active. The text pointer a field answered
/// as it was pressed stayed wherever the pointer went until the field
/// was done with.
/// 130: the pointer's task on a stack as every task's: 16 KiB on the
/// 32-bit chips, 32 KiB on the 64-bit ones.
/// 131: a group keeps the member with the input while the pointer hovers
/// its others - a hit test while a member has it names only the member
/// under the point (groupgclass `under`, hover's `innermostUnder`) - so
/// a line of text in a layout clicked into keeps the keys with the
/// pointer over a page, a list or a button beside it; since 1.129 the
/// hover's hit test handed them to whatever the pointer passed over,
/// which gave them up at the next event while the line went on showing
/// its cursor.
/// 132: FindWindowTitle - an open window found by its title or a pattern
/// of utility.library's, case not counted, every screen front to back.
/// 133: the double-click time the system starts with is half a second: a
/// double-click's two presses come well inside it, and a second click
/// soon after a first - a film paused and played on - is a click of its
/// own again.
pub const LIBRARY_REVISION = 133;
const BUILD_DATE = "17.12.2026";
const LIBRARY_VERSION_STRING =
    "\x00$VER: " ++ LIBRARY_NAME ++ " " ++
    std.fmt.comptimePrint("{d}.{d}", .{ LIBRARY_VERSION, LIBRARY_REVISION }) ++
    " (" ++ BUILD_DATE ++ ")\r\n";

fn intuitionBase(lib: *exec.Library) *IntuitionBase {
    return @alignCast(@fieldParentPtr("lib", lib));
}

/// LibInit: open the libraries this one is built on, set up the class
/// and screen lists, and make the four public classes.
///
/// INPUTS:
/// - `lib` - the base exec made from the init table.
/// - `seg_list` - null: a module in the ROM has no segments.
/// - `sys_base` - SysBase, kept in the base.
///
/// RESULT:
/// The base, or null when utility, graphics or layers cannot be opened or there was no memory for the classes - after which
/// nothing it took is left behind.
///
/// CONTEXT:
/// - Waits: only for the semaphore it has just made, which nobody else
///   can hold yet.
/// - Interrupts: no; it runs on the exec task at cold start.
/// - Locks: none held. InitCode takes none.
/// - Process: a Task will do.
fn init(lib: *exec.Library, seg_list: ?*anyopaque, sys_base: *ExecBase) callconv(.c) ?*exec.Library {
    _ = seg_list;
    const ib = intuitionBase(lib);
    lib.revision = LIBRARY_REVISION;
    ib.sys_base = sys_base;
    sys_base.InitLock(&ib.look_lock, "intuition look", exec.LOCKORDER_DRIVER, 0);
    sys_base.InitLock(&ib.mark_lock, "intuition marks", exec.LOCKORDER_DRIVER, 0);
    sys_base.InitLock(&ib.desk_lock, "intuition desk", exec.LOCKORDER_DRIVER, 0);
    ib.font_height = @import("screen/_screen.zig").default_font_height;
    ib.system_fonts = @splat(null);
    sys_base.InitSemaphore(&ib.system_font_lock);

    const utility_lib = sys_base.OpenLibrary(sdk.interface.utility.NAME, UTILITY_VERSION) orelse return null;
    const graphics_lib = sys_base.OpenLibrary(graphics.GRAPHICSNAME, graphics.GRAPHICS_VERSION) orelse {
        sys_base.CloseLibrary(utility_lib);
        return null;
    };
    const layers_lib = sys_base.OpenLibrary(layers.LAYERSNAME, layers.LAYERS_VERSION) orelse {
        sys_base.CloseLibrary(graphics_lib);
        sys_base.CloseLibrary(utility_lib);
        return null;
    };
    const unicode_lib = sys_base.OpenLibrary(sdk.interface.unicode.NAME, UNICODE_VERSION) orelse {
        sys_base.CloseLibrary(layers_lib);
        sys_base.CloseLibrary(graphics_lib);
        sys_base.CloseLibrary(utility_lib);
        return null;
    };
    ib.rtg_base = @ptrCast(@alignCast(sys_base.OpenLibrary(sdk.rtg.RTGNAME, 0)));
    ib.utility_base = @ptrCast(utility_lib);
    ib.graphics_base = @ptrCast(graphics_lib);
    ib.layers_base = @ptrCast(layers_lib);
    ib.unicode_base = @ptrCast(unicode_lib);
    // The look every part has where nothing else says: constant data.
    ib.default_style = @import("style/_style.zig").defaultStyle();

    // No screen is opened here: a machine with no display boots, and the
    // default screen opens the first time something asks for it.
    ib.screen_list.init();
    ib.displays.init();
    ib.desk = .{};
    ib.first_board = null;
    ib.pub_screens.init(.unknown);
    ib.default_pub = null;
    ib.pub_modes = 0;
    ib.timer_io = .{};
    ib.timer_open = false;
    ib.beep_sound = null;
    ib.beep_io = .{};
    ib.beep_port = .{ .flags = exec.PA_IGNORE };
    ib.beep_port.msg_list.init(.message);
    ib.beep_open = false;
    ib.beep_sent = false;
    ib.beep_unheard = false;
    ib.beep_flash = 1;
    sys_base.InitSemaphore(&ib.beep_lock);
    ib.alert = .{};
    sys_base.InitSemaphore(&ib.alert_lock);
    ib.default_edit_hook = .{ .entry = &strgclass.defaultEdit };
    ib.edit_hook = &ib.default_edit_hook;
    sys_base.InitSemaphore(&ib.screen_lock);
    sys_base.InitSemaphore(&ib.pub_lock);

    ib.class_list.init();
    ib.openers.init();
    sys_base.InitSemaphore(&ib.class_lock);
    // Each from the one before it or from rootclass, so the first failure
    // leaves the rest unmade and they are given back newest first.
    ib.root_class = rootclass.make(ib);
    ib.image_class = if (ib.root_class != null) imageclass.make(ib) else null;
    ib.ic_class = if (ib.image_class != null) icclass.make(ib) else null;
    ib.model_class = if (ib.ic_class != null) modelclass.make(ib) else null;
    ib.frame_class = if (ib.model_class != null) frameiclass.make(ib) else null;
    ib.sys_class = if (ib.frame_class != null) sysiclass.make(ib) else null;
    ib.gadget_class = if (ib.sys_class != null) gadgetclass.make(ib) else null;
    ib.button_class = if (ib.gadget_class != null) buttongclass.make(ib) else null;
    ib.prop_class = if (ib.button_class != null) propgclass.make(ib) else null;
    ib.frbutton_class = if (ib.prop_class != null) frbuttonclass.make(ib) else null;
    ib.group_class = if (ib.frbutton_class != null) groupgclass.make(ib) else null;
    ib.fillrect_class = if (ib.group_class != null) fillrectclass.make(ib) else null;
    ib.itext_class = if (ib.fillrect_class != null) itexticlass.make(ib) else null;
    ib.string_class = if (ib.itext_class != null) strgclass.make(ib) else null;
    ib.layout_class = if (ib.string_class != null) layoutgclass.make(ib) else null;
    ib.window_class = if (ib.layout_class != null) windowclass.make(ib) else null;
    ib.pointer_class = if (ib.window_class != null) pointerclass.make(ib) else null;
    ib.active_window = null;
    ib.activations = 0;
    ib.window_numbers = 0;
    ib.input = .{};
    ib.pointer = .{};
    ib.pointer_mover = .{};
    ib.drag = .{};
    @import("input/menus.zig").init(ib);
    @import("input/verify.zig").init(ib);
    // Half a second, until there is a preference that says otherwise.
    ib.double_seconds = @import("prefs/_prefs.zig").default_double_seconds;
    ib.double_micros = @import("prefs/_prefs.zig").default_double_micros;
    ib.keyboard_mode = sdk.intuition.KEYBOARD_AUTO;
    ib.off_screen = 0;
    ib.wide_gadgets = 0;
    ib.window_corners = @import("window/_fade.zig").default_corners;
    ib.window_shadow = @import("window/_fade.zig").default_shadow;
    ib.window_fade = @import("window/_fade.zig").default_fade;
    ib.fades.init();
    ib.style_serial = 0;
    ib.system_pens = @import("screen/_screen.zig").default_pens;
    ib.keymap_base = @ptrCast(sys_base.OpenLibrary(sdk.keymap.KEYMAPNAME, sdk.keymap.KEYMAP_VERSION));
    if (ib.pointer_class == null) {
        _ = ib.iface().FreeClass(ib.window_class);
        _ = ib.iface().FreeClass(ib.layout_class);
        _ = ib.iface().FreeClass(ib.string_class);
        _ = ib.iface().FreeClass(ib.itext_class);
        _ = ib.iface().FreeClass(ib.fillrect_class);
        _ = ib.iface().FreeClass(ib.group_class);
        _ = ib.iface().FreeClass(ib.frbutton_class);
        _ = ib.iface().FreeClass(ib.prop_class);
        _ = ib.iface().FreeClass(ib.button_class);
        _ = ib.iface().FreeClass(ib.gadget_class);
        _ = ib.iface().FreeClass(ib.sys_class);
        _ = ib.iface().FreeClass(ib.frame_class);
        _ = ib.iface().FreeClass(ib.model_class);
        _ = ib.iface().FreeClass(ib.ic_class);
        _ = ib.iface().FreeClass(ib.image_class);
        _ = ib.iface().FreeClass(ib.root_class);
        if (ib.keymap_base) |kb| sys_base.CloseLibrary(@ptrCast(@alignCast(kb)));
        if (ib.rtg_base) |rb| sys_base.CloseLibrary(@ptrCast(@alignCast(rb)));
        sys_base.CloseLibrary(unicode_lib);
        sys_base.CloseLibrary(layers_lib);
        sys_base.CloseLibrary(graphics_lib);
        sys_base.CloseLibrary(utility_lib);
        return null;
    }
    return lib;
}

const init_table = exec.InitTable{
    .data_size = @sizeOf(IntuitionBase),
    .vectors = &intuition_lvo.vectors,
    .vector_count = intuition_lvo.vectors.len,
    .init = &init,
};

/// Cold start at 18: below layers.library (19) and graphics.library (20),
/// which it opens, and so below rtg.library and its drivers as well.
pub export const intuition_library_tag: exec.Resident linksection(".resident") = .{
    .match_tag = &intuition_library_tag,
    .flags = exec.RTF_COLDSTART | exec.RTF_AUTOINIT,
    .version = LIBRARY_VERSION,
    .type = .library,
    .pri = 18,
    .name = LIBRARY_NAME,
    .id_string = LIBRARY_VERSION_STRING[1..], // past the NUL: a C string
    .init = &init_table,
};
