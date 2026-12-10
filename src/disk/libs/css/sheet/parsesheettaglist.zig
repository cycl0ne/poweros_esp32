// SPDX-License-Identifier: MIT
//! ParseSheetTagList: a style sheet read.

const sdk = @import("sdk");
const css = sdk.css;
const utility = sdk.utility;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// `length` bytes of CSS read into a sheet; null without the memory.
///
/// SYNOPSIS:
/// ```zig
/// fn ParseSheetTagList(cb: *CSSBase, text: [*]const u8, length: usize, tags: ?[*]const utility.TagItem) ?*css.Sheet
/// ```
///
/// SINCE: 1.0. LVO -20.
///
/// INPUTS:
/// - `text`, `length` - the sheet's bytes, as fetched: any encoding CSS
///   Syntax 3 reads.
/// - `tags` - what the sheet is:
///   - `CSSA_Origin` - whose it is, a `css.Origin`: the system's
///     (`user_agent`), the user's or the page's (`author`, the default).
///   - `CSSA_Address` - the address it came from (`[*:0]const u8`), kept
///     with it for what it names: since 1.6 a background's picture has
///     it with its own address (`css.BackgroundImage.base`), as its
///     `url()` is read against it.
///   - `CSSA_Media` - the media it is for (`[*:0]const u8`), a media query
///     list as `<link media>` gives it; all when not given.
///   - `CSSA_Charset` - the encoding the protocol names, HTTP's `charset`
///     (`[*:0]const u8`).
///   - `CSSA_DocumentCharset` - the encoding of the document that refers
///     to the sheet (`[*:0]const u8`).
///   - `CSSA_Tree` - since 1.25, the shadow tree whose sheet it is (u32),
///     as the caller numbers its trees from 1 (`css.Element.shadow_tree`
///     of the host); 0, the default, the document's. A page's sheet of a
///     shadow tree styles that tree's elements, its host (`:host`,
///     `:host()`, `:host-context()`), the elements assigned to its slots
///     (`::slotted()`) and its own parts (`:host::part()`) - nothing
///     else -, and through `::part()` the parts of the shadow trees of
///     its hosts; its `@keyframes` are for its own rules alone, and its
///     `@font-face`, `@font-feature-values`, `@font-palette-values` and
///     `@property` are left out, as Blink leaves them out. The user
///     agent's and the user's sheets style every tree whatever it says.
///
/// RESULT:
/// The sheet, or null when there was not the memory for it.
///
/// BEHAVIOR:
/// The bytes are decoded as CSS Syntax 3 decodes a sheet: a byte order
/// mark first, then `CSSA_Charset`, then the sheet's own `@charset`, then
/// `CSSA_DocumentCharset`, and UTF-8 when none of them says. The sheet is
/// read as CSS Syntax 3 and CSS Nesting read one: its rules, nested rules
/// put in order after their parent, its `@layer`s, `@media`, `@scope`,
/// `@container` and `@starting-style` blocks, `@property` registrations
/// and `@import`s. `@supports` is answered here, once: a block the
/// library cannot take is left out. Whatever is no CSS, or CSS the
/// library does not read, is passed over as a browser passes over it;
/// the rest of the sheet still counts.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The sheet is the caller's until `DisposeSheet`. It is not changed by
/// a cascade, so it may be added to cascades of several tasks; it is
/// changed only by `ImportSheet`, before it is added to any. The bytes
/// and the tags' strings are read here and not kept.
///
/// NOTES:
/// A sheet's imports are fetched by the caller: `SheetImport` names each
/// and `ImportSheet` hands it in.
///
/// It reads on the library's stack, 256 KiB through exec's `StackRun`,
/// however deep the text nests: of the caller's it takes no more than
/// the call, and nothing is allocated for it after the first time. While
/// another task reads on that stack, it reads on one of its own, through
/// `NewStackRun`. Without the memory for a stack it answers null too.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `DisposeSheet`, `SheetImport`, `ImportSheet`, `AddSheet`
///
/// EXAMPLES:
/// ```zig
/// const tags = [_]utility.TagItem{
///     .{ .tag = css.CSSA_Origin, .data = @intFromEnum(css.Origin.author) },
///     .{ .tag = css.CSSA_Media, .data = @intFromPtr("screen and (min-width: 40em)") },
///     .{},
/// };
/// const sheet = cb.ParseSheetTagList(bytes.ptr, bytes.len, &tags) orelse return error.NoMemory;
/// defer cb.DisposeSheet(sheet);
/// ```
pub fn ParseSheetTagList(cb: *CSSBase, text: [*]const u8, length: usize, tags: ?[*]const utility.TagItem) ?*css.Sheet {
    var options = style.sheet.Options{};
    var walk = _base.Tags{ .at = tags };
    while (walk.next()) |item| switch (item.tag) {
        css.CSSA_Origin => options.origin = switch (item.data) {
            @intFromEnum(css.Origin.user_agent) => .user_agent,
            @intFromEnum(css.Origin.user) => .user,
            else => .author,
        },
        css.CSSA_Address => options.address = _base.textOf(item.data),
        css.CSSA_Media => options.media = _base.textOf(item.data),
        css.CSSA_Charset => options.charset = _base.textOf(item.data),
        css.CSSA_DocumentCharset => options.document_charset = _base.textOf(item.data),
        css.CSSA_Tree => options.tree = @truncate(item.data),
        else => {},
    };
    // Its memory a heap of its own (1.13).
    const memory = _base.sheetMemoryOf(cb) orelse return null;
    return _base.onReadStack(cb, parse, .{ memory, text[0..length], options }, null) orelse {
        _base.releaseHeap(memory.context);
        return null;
    };
}

fn parse(memory: style.memory.Memory, text: []const u8, options: style.sheet.Options) ?*css.Sheet {
    return @ptrCast(style.sheet.parse(memory, text, options) catch return null);
}
