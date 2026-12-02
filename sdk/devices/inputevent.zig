// SPDX-License-Identifier: MIT
//! Input events: what the input devices hand out, and what a console and
//! the windowing system will take in.
//!
//! One structure for every kind of input, told apart by `class`: a key is
//! IECLASS_RAWKEY with the key's code, the mouse IECLASS_RAWMOUSE with its
//! buttons and movement, a character that no key typed IECLASS_CHARACTER
//! with its code point. `qualifier` says which modifiers were held when it
//! happened - shift, control, alt, the command keys, and the mouse buttons -
//! so an event can be understood on its own, without the ones before it.
//!
//! Every field is 32 bits.

const timer = @import("timer.zig");

pub const InputEvent = extern struct {
    /// ie_NextEvent: the next event of the same read, or null for the last.
    next: ?*InputEvent = null,
    /// ie_Class: IECLASS_.
    class: u32 = IECLASS_NULL,
    /// ie_SubClass: more about the class; 0 for keys.
    subclass: u32 = 0,
    /// ie_Code: for a key its rawkey code, with IECODE_UP_PREFIX when it
    /// went up.
    code: u32 = 0,
    /// ie_Qualifier: IEQUALIFIER_ bits, as they are after this event.
    qualifier: u32 = 0,
    /// ie_X, ie_Y: where, for events that have a position. For
    /// IECLASS_RAWKEY, the two keys down before this one, the last first,
    /// each `IE_PREVKEY_VALID | rawkey << 8 | its qualifiers & 0xFF`, or 0
    /// for none - which is what a dead key changes the key after it by.
    x: i32 = 0,
    y: i32 = 0,
    /// ie_TimeStamp: when, as timer.device's system time.
    time: timer.TimeVal = .{},
    /// ie_EventAddress: what the event is about, when its class says so -
    /// the window, for the window events intuition writes, and the rtg
    /// board whose display the place is on, for the IECLASS_NEWPOINTERPOS
    /// events intuition passes on.
    address: ?*anyopaque = null,
};

// --- classes ------------------------------------------------------------------

pub const IECLASS_NULL: u32 = 0x00;
/// A key went down or up.
pub const IECLASS_RAWKEY: u32 = 0x01;
/// The mouse moved or a button changed.
pub const IECLASS_RAWMOUSE: u32 = 0x02;
/// Something happened to a window: `code` says what and `address` is the
/// window. intuition writes these beside the IDCMP message it sends, so a
/// console on that window hears about it without taking the program's
/// messages.
pub const IECLASS_EVENT: u32 = 0x03;
/// Time passed: a tick for whoever wants one.
pub const IECLASS_TIMER: u32 = 0x06;
/// A window became active, or stopped being: `address` is the window.
/// The settings changed: every window that asked hears
/// `IDCMP_NEWPREFS`.
pub const IECLASS_NEWPREFS: u32 = 0x0E;
/// A medium was taken out of a drive, or put in: every window that asked
/// hears `IDCMP_DISKREMOVED` or `IDCMP_DISKINSERTED`. The driver of the
/// drive writes the event (`IND_WRITEEVENT`); which drive it was is not
/// in it, so a program that cares looks at the device list again.
pub const IECLASS_DISKREMOVED: u32 = 0x0F;
pub const IECLASS_DISKINSERTED: u32 = 0x10;
pub const IECLASS_ACTIVEWINDOW: u32 = 0x11;
pub const IECLASS_INACTIVEWINDOW: u32 = 0x12;

/// IECLASS_EVENT's codes.
pub const IECODE_NEWSIZE: u32 = 0x02;
pub const IECODE_REFRESHWINDOW: u32 = 0x03;
/// The pointer went to a position, rather than moving by an amount: `x`
/// and `y` are display pixels, `code` a button as for IECLASS_RAWMOUSE
/// (IECODE_LBUTTON, with IECODE_UP_PREFIX when it was let go) or
/// IECODE_NOBUTTON when only the position changed.
pub const IECLASS_NEWPOINTERPOS: u32 = 0x13;
/// IECLASS_NEWPOINTERPOS's `subclass` when a finger moved the pointer
/// rather than a mouse: a program that treats the two differently - a
/// drag that waits out a finger's wobble, menus opened by a tap - looks
/// here. 0 is a mouse's, or a program's own event.
pub const IESUBCLASS_FINGER: u32 = 1;
/// IECLASS_RAWMOUSE's and IECLASS_NEWPOINTERPOS's `subclass` when the
/// place comes from a tablet - a pointer that says where it is on a
/// surface of its own, as QEMU's `usb-tablet` does: `x` and `y` are how
/// far across it, 0 at the left and top edge to IETABLET_MAX at the right
/// and bottom. intuition puts the pointer as far across the screen in
/// front, and passes it on in that screen's pixels.
pub const IESUBCLASS_TABLET: u32 = 2;
/// A tablet place's far edge.
pub const IETABLET_MAX: i32 = 0xFFFF;
/// A finger on a touch panel: `subclass` is TOUCH_DOWN, TOUCH_MOVE or
/// TOUCH_UP (devices/touch), `code` the contact's id, `x` and `y` where it
/// is in the panel's pixels. Every finger is reported this way; the first
/// one down is also the pointer.
pub const IECLASS_TOUCH: u32 = 0x16;
/// A USB device was plugged in or pulled out: `subclass` is
/// IESUBCLASS_USB_ATTACHED or IESUBCLASS_USB_DETACHED, `code` the bus and
/// the device's address (`bus << 8 | address`), `x` its vendor and `y` its
/// product id. usb.library writes it on the bus's process: for a device
/// that came once it is set up and its interfaces offered to the class
/// drivers - a hub before what is plugged into it - and for one that went
/// once its drivers were told and it is off the device list. A device
/// that could not be set up comes too, USBDF_FAILED in the list. The
/// device itself is read from usb.library's list (ObtainUSBDeviceList).
pub const IECLASS_USB: u32 = 0x17;
/// IECLASS_USB's `subclass`.
pub const IESUBCLASS_USB_ATTACHED: u32 = 1;
pub const IESUBCLASS_USB_DETACHED: u32 = 2;
/// A character typed by something that is no key - a picker of
/// characters, an input method: `code` is its code point, U+0020 or
/// above. A text of several characters is an event for each, written in
/// their order. intuition gives it to the gadget that has the keyboard,
/// or tells the active window (`IDCMP_VANILLAKEY`, the code point its
/// code); console.device gives the active window's reader its UTF-8. What
/// a key does that is no character - Return, Tab, the cursor keys - stays
/// a key's: an event whose code is none of a text's characters
/// (`character`) is passed by.
pub const IECLASS_CHARACTER: u32 = 0x18;

// --- codes ---------------------------------------------------------------------

/// Set in a key's code when it went up.
pub const IECODE_UP_PREFIX: u32 = 0x80;
/// Set in a RAWKEY event's x or y when it holds a key down before it.
pub const IE_PREVKEY_VALID: u32 = 1 << 16;

/// The code without the up bit.
pub const IECODE_KEY_CODE_MASK: u32 = 0x7F;
/// The pointer's buttons, as codes of IECLASS_RAWMOUSE and
/// IECLASS_NEWPOINTERPOS, with IECODE_UP_PREFIX when let go.
pub const IECODE_LBUTTON: u32 = 0x68;
pub const IECODE_RBUTTON: u32 = 0x69;
pub const IECODE_MBUTTON: u32 = 0x6A;
/// The mouse's wheel turned: an IECLASS_RAWMOUSE event whose `y` is the
/// notches down (up negative) and `x` the notches right (left negative) -
/// counts, not a position, so it has no IECLASS_NEWPOINTERPOS after it.
/// Its qualifiers are the keys held, so Shift with it means across.
pub const IECODE_WHEEL: u32 = 0x6B;
/// No button changed: the event is about the position.
pub const IECODE_NOBUTTON: u32 = 0xFF;

// --- qualifiers ----------------------------------------------------------------

pub const IEQUALIFIER_LSHIFT: u32 = 0x0001;
pub const IEQUALIFIER_RSHIFT: u32 = 0x0002;
pub const IEQUALIFIER_CAPSLOCK: u32 = 0x0004;
pub const IEQUALIFIER_CONTROL: u32 = 0x0008;
pub const IEQUALIFIER_LALT: u32 = 0x0010;
pub const IEQUALIFIER_RALT: u32 = 0x0020;
/// The left and right command (Amiga) keys.
pub const IEQUALIFIER_LCOMMAND: u32 = 0x0040;
pub const IEQUALIFIER_RCOMMAND: u32 = 0x0080;
/// The key is on the numeric keypad.
pub const IEQUALIFIER_NUMERICPAD: u32 = 0x0100;
/// The key is repeating, held down.
pub const IEQUALIFIER_REPEAT: u32 = 0x0200;
pub const IEQUALIFIER_MIDBUTTON: u32 = 0x1000;
pub const IEQUALIFIER_RBUTTON: u32 = 0x2000;
pub const IEQUALIFIER_LEFTBUTTON: u32 = 0x4000;
/// An IECLASS_RAWMOUSE event's `x` and `y` are how far the mouse went,
/// not where it is. intuition adds the distance to where the pointer was
/// and passes the event on as the IECLASS_NEWPOINTERPOS that makes, in
/// the display's pixels: a handler before intuition in the chain sees the
/// distance, one behind it the place.
pub const IEQUALIFIER_RELATIVEMOUSE: u32 = 0x8000;

/// The character an IECLASS_CHARACTER event types: its code point, or
/// null for an event of another class and for a code that is no
/// character of a text - a control code, half of a surrogate pair, or
/// past U+10FFFF.
pub fn character(event: *const InputEvent) ?u32 {
    if (event.class != IECLASS_CHARACTER) return null;
    const code = event.code;
    if (code < 0x20 or (code >= 0x7F and code < 0xA0)) return null;
    if (code >= 0xD800 and code <= 0xDFFF) return null;
    if (code > 0x10FFFF) return null;
    return code;
}
