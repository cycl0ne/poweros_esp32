// SPDX-License-Identifier: MIT
//! The user's settings of captions opened from a film's list of
//! captions (since 1.18, with html.library 1.65): a page's objects are
//! made with a `CaptionSettingsHook` that starts Prefs on its captions
//! page, as Chrome's Caption settings row opens its own settings' page.
//! Prefs runs on its own - MultiView does not wait for it -, and a page
//! made after it saved shows its captions as they were set.

const sdk = @import("sdk");
const dos = sdk.dos;
const utility = sdk.utility;
const html = sdk.html;
const DosBase = sdk.interface.dos.DosBase;
const TagItem = utility.TagItem;

/// What starts the settings.
pub const COMMAND = "SYS:Programs/Prefs PAGE=CAPTIONS";

/// The hook an object is made with (`HPA_CaptionSettings`), its data
/// dos.library's base.
pub fn hookFor(dl: *DosBase) html.CaptionSettingsHook {
    return .{ .function = asked, .data = dl };
}

/// The tag an object is made with: the hook, which any object but a
/// page passes by.
pub fn tag(hook: *const html.CaptionSettingsHook) TagItem {
    return .{ .tag = html.HPA_CaptionSettings, .data = @intFromPtr(hook) };
}

/// The page's hook, on the object's layout process: Prefs started on
/// its captions page, with NIL: for its input and output, which its
/// shell closes as it ends. Nothing comes of it where it cannot start.
fn asked(hook: *const html.CaptionSettingsHook) callconv(.c) void {
    const dl: *DosBase = @ptrCast(@alignCast(hook.data orelse return));
    const input = dl.Open("NIL:", dos.MODE_OLDFILE) orelse return;
    const output = dl.Open("NIL:", dos.MODE_NEWFILE) orelse {
        _ = dl.Close(input);
        return;
    };
    const tags = [_]TagItem{
        .{ .tag = dos.SYS_Asynch, .data = 1 },
        .{ .tag = dos.SYS_Input, .data = @intFromPtr(input) },
        .{ .tag = dos.SYS_Output, .data = @intFromPtr(output) },
        .{},
    };
    if (dl.SystemTagList(COMMAND, &tags) < 0) {
        _ = dl.Close(input);
        _ = dl.Close(output);
    }
}
