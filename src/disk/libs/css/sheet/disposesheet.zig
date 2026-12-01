// SPDX-License-Identifier: MIT
//! DisposeSheet: a sheet given back.

const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// A sheet given back with the sheets imported into it. Null does nothing.
///
/// SYNOPSIS:
/// ```zig
/// fn DisposeSheet(cb: *CSSBase, sheet: ?*css.Sheet) void
/// ```
///
/// SINCE: 1.0. LVO -24.
///
/// INPUTS:
/// - `sheet` - what `ParseSheetTagList` answered, or null.
///
/// RESULT:
/// Nothing.
///
/// BEHAVIOR:
/// The sheet's rules and memory go back, and with them every sheet
/// `ImportSheet` handed in for its imports, and theirs.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The sheet is gone: the handle must not be used again, nor those of the
/// sheets imported into it. A cascade the sheet was added to keeps
/// pointing at it, so the cascades go first (`DisposeCascade`).
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ParseSheetTagList`, `ImportSheet`, `DisposeCascade`
///
/// EXAMPLES:
/// ```zig
/// cb.DisposeCascade(cascade);
/// cb.DisposeSheet(sheet);
/// ```
pub fn DisposeSheet(cb: *CSSBase, sheet: ?*css.Sheet) void {
    _ = cb;
    if (sheet) |it| style.sheet.dispose(_base.sheetOf(it));
}
