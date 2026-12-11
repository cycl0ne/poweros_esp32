// SPDX-License-Identifier: MIT
//! DisposeCascade: a cascade given back.

const sdk = @import("sdk");
const css = sdk.css;
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// A cascade and every style it made given back; its sheets stay the
/// caller's. Null does nothing.
///
/// SYNOPSIS:
/// ```zig
/// fn DisposeCascade(cb: *CSSBase, cascade: ?*css.Cascade) void
/// ```
///
/// SINCE: 1.0. LVO -48.
///
/// INPUTS:
/// - `cascade` - what `CreateCascadeTagList` answered, or null.
///
/// RESULT:
/// Nothing.
///
/// BEHAVIOR:
/// The cascade's memory goes back: its stack, its order of the sheets,
/// the walk, and every `css.Style` it answered. A walk still open is closed. The
/// sheets added to it are left as they are.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The cascade is gone, and with it the styles it made: neither the
/// handle nor any style it answered may be used again. The sheets are the
/// caller's to give back, now that this cascade no longer points at them.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CreateCascadeTagList`, `DisposeSheet`
///
/// EXAMPLES:
/// ```zig
/// cb.DisposeCascade(cascade);
/// ```
pub fn DisposeCascade(cb: *CSSBase, cascade: ?*css.Cascade) void {
    const held = _base.heldOf(cascade orelse return);
    held.cascade.deinit();
    _base.freeHelpers(held);
    held.heap.deinit();
    cb.sys_base.FreeVec(held.stack);
    _base.memoryOf(cb).destroy(_base.Held, held);
}
