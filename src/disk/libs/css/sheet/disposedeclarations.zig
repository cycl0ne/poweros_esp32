// SPDX-License-Identifier: MIT
//! DisposeDeclarations: a declaration block given back.

const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// A declaration block given back. Null does nothing.
///
/// SYNOPSIS:
/// ```zig
/// fn DisposeDeclarations(cb: *CSSBase, declarations: ?*css.Declarations) void
/// ```
///
/// SINCE: 1.0. LVO -40.
///
/// INPUTS:
/// - `declarations` - what `ParseDeclarations` answered, or null.
///
/// RESULT:
/// Nothing.
///
/// BEHAVIOR:
/// The block's memory goes back. Styles made with it stay as they are:
/// they hold its values, not the block.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The block is gone: the handle must not be used again, nor handed to
/// `StyleElement` in an element.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ParseDeclarations`
///
/// EXAMPLES:
/// ```zig
/// cb.DisposeDeclarations(block);
/// ```
pub fn DisposeDeclarations(cb: *CSSBase, declarations: ?*css.Declarations) void {
    _ = cb;
    if (declarations) |it| style.sheet.disposeDeclarations(_base.declarationsOf(it));
}
