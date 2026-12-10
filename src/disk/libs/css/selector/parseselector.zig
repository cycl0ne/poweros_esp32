// SPDX-License-Identifier: MIT
//! ParseSelector: a selector list read on its own.

const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// A selector list read on its own; null when it is none or without the
/// memory.
///
/// SYNOPSIS:
/// ```zig
/// fn ParseSelector(cb: *CSSBase, text: [*]const u8, length: usize) ?*css.Selector
/// ```
///
/// SINCE: 1.0. LVO -76.
///
/// INPUTS:
/// - `text`, `length` - the selectors, in UTF-8, separated by commas:
///   `nav > a:hover, .menu li:has(> ul)`.
///
/// RESULT:
/// The selector list, or null: the text is not a selector list the
/// library reads, or there was not the memory for it.
///
/// BEHAVIOR:
/// The text is read as `querySelector()` reads one, by Selectors 4:
/// every selector of a rule, a namespace prefix excepted, since the list
/// has no sheet to declare one. One selector of the list that is none
/// makes the whole list none. A pseudo-element in a selector means it
/// matches no element.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The list is the caller's until `DisposeSelector`, and may be matched
/// in cascades of several tasks: matching does not change it. The text
/// is read here and not kept.
///
/// NOTES:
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
/// `DisposeSelector`, `MatchSelector`
///
/// EXAMPLES:
/// ```zig
/// const text = "a[href^='http']:not([href*='example.org'])";
/// const external = cb.ParseSelector(text.ptr, text.len) orelse return error.NoSelector;
/// defer cb.DisposeSelector(external);
/// ```
pub fn ParseSelector(cb: *CSSBase, text: [*]const u8, length: usize) ?*css.Selector {
    return _base.onReadStack(cb, parse, .{ _base.memoryOf(cb), text[0..length] }, null);
}

fn parse(memory: style.memory.Memory, text: []const u8) ?*css.Selector {
    const selector = (style.cascade.parseSelector(memory, text) catch return null) orelse return null;
    return @ptrCast(selector);
}
