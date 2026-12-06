// SPDX-License-Identifier: MIT
//! PageText: the text of a page from one place to another.

const sdk = @import("sdk");
const html = sdk.html;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// The text of a page from one place to another, as it reads.
///
/// SYNOPSIS:
/// ```zig
/// fn PageText(hb: *HTMLBase, page: *html.Page, from: *const html.Place, to: *const html.Place, buffer: ?[*]u8, size: usize) usize
/// ```
///
/// SINCE: 1.1. LVO -104.
///
/// INPUTS:
/// - `page`: a page `LayoutPage` laid out.
/// - `from`, `to`: two places, as `HitPage` gives them, in either
///   order; one whose node is null is the page's start for `from` and
///   its end for `to`.
/// - `buffer`, `size`: where the text goes, and how much room there is;
///   a null buffer, or 0, asks only how long it is.
///
/// RESULT:
/// The length of the whole text in bytes, without its NUL: as much of
/// it as fits goes into `buffer`, cut at a character's start, with a
/// NUL after it. 0 for a page not laid out, a place that is not on it,
/// or without the memory.
///
/// BEHAVIOR:
/// The text as the page shows it: its white space collapsed as it was
/// laid out, a line feed after each block and for each `<br>`, an
/// inline block's text where it stands. Generated content - a list's
/// markers, `::before` and `::after` - is left out, as a browser leaves
/// it out of what is copied.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the page.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The buffer is the caller's.
///
/// NOTES:
/// What a program copies when the user has marked text from one
/// `HitPage` to another.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `HitPage`, `HTMLText`
///
/// EXAMPLES:
/// ```zig
/// const length = hb.PageText(page, &start.place, &end.place, null, 0);
/// const text = allocate(length + 1);
/// _ = hb.PageText(page, &start.place, &end.place, text.ptr, text.len);
/// ```
pub fn PageText(hb: *HTMLBase, page: *html.Page, from: *const html.Place, to: *const html.Place, buffer: ?[*]u8, size: usize) usize {
    const h = _page.heldOf(page);
    _ = hb;
    // What the engine fills, in its page's memory.
    const memory = h.page.memory;
    var out: engine.memory.List(u8) = .{};
    defer out.deinit(memory);
    h.page.text(from.*, to.*, &out) catch {
        if (buffer) |b| {
            if (size > 0) b[0] = 0;
        }
        return 0;
    };
    const text = out.items();
    if (buffer) |b| {
        if (size > 0) {
            var n = @min(text.len, size - 1);
            // Not in the middle of a character.
            if (n < text.len) {
                while (n > 0 and text[n] & 0xC0 == 0x80) n -= 1;
            }
            @memcpy(b[0..n], text[0..n]);
            b[n] = 0;
        }
    }
    return text.len;
}
