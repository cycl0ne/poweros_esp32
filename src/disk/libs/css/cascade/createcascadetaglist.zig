// SPDX-License-Identifier: MIT
//! CreateCascadeTagList: a cascade for a screen.

const sdk = @import("sdk");
const css = sdk.css;
const utility = sdk.utility;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// A cascade for a screen; null without the memory.
///
/// SYNOPSIS:
/// ```zig
/// fn CreateCascadeTagList(cb: *CSSBase, tags: ?[*]const utility.TagItem) ?*css.Cascade
/// ```
///
/// SINCE: 1.0, `CSSA_MonospaceSize` since 1.4, `CSSA_ReducedMotion`
/// since 1.17, `CSSA_Workers` since 1.30. LVO -44.
///
/// INPUTS:
/// - `tags` - what the page is shown on:
///   - `CSSA_Width`, `CSSA_Height` - the viewport in CSS pixels (1024 by
///     768): `vw` and `vh`, and what media queries ask.
///   - `CSSA_Scheme` - the colour scheme the user prefers, a
///     `css.Scheme` (light).
///   - `CSSA_Dpi` - the screen's dots per CSS inch (96: a pixel a CSS
///     pixel), for `resolution`.
///   - `CSSA_FontSize` - `medium` in pixels (16), what `rem` and `em`
///     come to at the root.
///   - `CSSA_MonospaceSize` - `medium` in pixels for a text whose
///     `font-family` is `monospace` alone (13), as browsers keep it: a
///     `<pre>` on a page that sets no size is 13 pixels.
///   - `CSSA_Palette` - the system's colours, a `*const css.Palette`, for
///     `Canvas`, `LinkText` and the rest; the library's own without it.
///   - `CSSA_FontHook` - a `*const css.FontHook`, which the cascade asks
///     for a font's measures: `ex`, `cap`, `ch` and `ic`, and
///     `font-size-adjust`; since 1.26 for the parent's font's MATH
///     scales, which `font-size: math` scales the size by. Without it
///     they are CSS's fallbacks (0.71 a level of `math-depth`).
///   - `CSSA_Quirks` - the document is in quirks mode (false), as its
///     doctype says: ids and classes are matched in any case.
///   - `CSSA_Language` - the document's language where its root names
///     none (`[*:0]const u8`, none), HTTP's `Content-Language`, for
///     `:lang()`.
///   - `CSSA_ReducedMotion` - the user prefers less motion (false):
///     `prefers-reduced-motion: reduce`.
///   - `CSSA_Workers` - how many tasks may style for it at once, the
///     caller's among them (1): exec's workers for `StyleAheadTagList`,
///     no more than `CoreCount()`.
///
/// RESULT:
/// The cascade, or null when there was not the memory for it and its
/// stack.
///
/// BEHAVIOR:
/// A cascade puts the sheets added to it in order and walks a tree with
/// them: `StyleElement` as each element is entered, in document order,
/// `LeaveElement` once its children are done. It keeps the open
/// elements and the siblings before each, so every selector is matched
/// without calling back into the caller's tree, and the styles it made
/// until it is reset or given back. Media queries are asked of what the
/// tags say, when the first element is styled. Each cascade has a stack
/// of its own, 256 KiB, which every call on it runs on, through exec's
/// `StackRun`: styling takes no more of the caller's stack than the
/// call, however deep the sheets nest.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The cascade is the caller's until `DisposeCascade`, and one task's at
/// a time: the library holds no lock for it. The workers
/// `StyleAheadTagList` styles with (1.30) work for that task while it
/// waits for them. The palette, the hook and
/// the language must last as long as the cascade.
///
/// NOTES:
/// The hook is called while an element is styled, on the caller's task:
/// it may wait for a font to be opened. It is called on the cascade's
/// stack, where styling leaves it more than 100 KiB; a hook that needs
/// more takes a stack of its own with `NewStackRun`.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `DisposeCascade`, `AddSheet`, `StyleElement`, `ResetCascade`
///
/// EXAMPLES:
/// ```zig
/// const tags = [_]utility.TagItem{
///     .{ .tag = css.CSSA_Width, .data = 800 },
///     .{ .tag = css.CSSA_Height, .data = 600 },
///     .{ .tag = css.CSSA_Scheme, .data = @intFromEnum(css.Scheme.dark) },
///     .{},
/// };
/// const cascade = cb.CreateCascadeTagList(&tags) orelse return error.NoMemory;
/// defer cb.DisposeCascade(cascade);
/// ```
pub fn CreateCascadeTagList(cb: *CSSBase, tags: ?[*]const utility.TagItem) ?*css.Cascade {
    const memory = _base.memoryOf(cb);
    const held = memory.create(_base.Held) orelse return null;
    const stack = cb.sys_base.AllocVec(_base.cascade_stack, sdk.exec.MEMF_ANY) orelse {
        memory.destroy(_base.Held, held);
        return null;
    };
    const settings = _base.settingsOf(tags, .{});
    held.heap = .{ .sys = cb.sys_base };
    // The kept tables in exec's memory, which several tasks take from at
    // once while the cascade styles ahead (1.30).
    const cascade = style.cascade.Cascade.initWith(_base.heapMemoryOf(cb, &held.heap), memory, settings) catch {
        held.heap.deinit();
        cb.sys_base.FreeVec(stack);
        memory.destroy(_base.Held, held);
        return null;
    };
    held.cascade = cascade;
    held.stack = stack;
    _base.initHelpers(cb, held);
    if (cb.sys_base.CoreCount() > 1) cascade.helpers = _base.helpersOf(cb, held);
    return @ptrCast(held);
}
