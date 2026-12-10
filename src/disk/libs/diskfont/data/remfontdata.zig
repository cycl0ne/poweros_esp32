// SPDX-License-Identifier: MIT
//! RemFontData: what AddFontData added, removed.

const sdk = @import("sdk");
const diskfont = sdk.diskfont;
const _base = @import("../diskfont_base.zig");
const DiskfontBase = _base.DiskfontBase;
const _data = @import("_data.zig");

/// What `AddFontData` added, removed: freed with the last font made of
/// it.
///
/// SYNOPSIS:
/// ```zig
/// fn RemFontData(dfb: *DiskfontBase, font: ?*diskfont.FontData) void
/// ```
///
/// SINCE: 1.19. LVO -68.
///
/// INPUTS:
/// - `font` - what `AddFontData` answered, or null.
///
/// RESULT:
/// Nothing.
///
/// BEHAVIOR:
/// The font is named by `DFA_FontData` no more: a call that names it
/// after this opens nothing. Every size made of it and every outline of
/// it that nobody holds is freed at once, and the copy of its file with
/// the last of them; a size or an outline still held keeps the copy
/// until it goes - closed, and then freed when memory runs short or at
/// the next `AddFontData` or `RemFontData`. Null, and a font the library
/// does not have or has removed, do nothing.
///
/// CONTEXT:
/// - Waits: yes: for another task loading a font.
/// - Interrupts: no.
/// - Locks: no spinlock may be held.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The font is no longer the caller's to name.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `AddFontData`
///
/// EXAMPLES:
/// ```zig
/// dfb.RemFontData(font);
/// ```
pub fn RemFontData(dfb: *DiskfontBase, font: ?*diskfont.FontData) void {
    const sys = dfb.sys_base;
    sys.ObtainSemaphore(&dfb.load_lock);
    defer sys.ReleaseSemaphore(&dfb.load_lock);
    const record = _data.find(dfb, font) orelse return;
    record.removed = true;
    _data.sweep(dfb);
}
