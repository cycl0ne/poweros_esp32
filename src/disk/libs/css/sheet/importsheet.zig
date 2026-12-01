// SPDX-License-Identifier: MIT
//! ImportSheet: the sheet an import names, handed in.

const sdk = @import("sdk");
const css = sdk.css;
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// The sheet the caller fetched for a sheet's `index`-th @import, which
/// the sheet then holds; false past the last.
///
/// SYNOPSIS:
/// ```zig
/// fn ImportSheet(cb: *CSSBase, sheet: *css.Sheet, index: u32, imported: *css.Sheet) bool
/// ```
///
/// SINCE: 1.0. LVO -32.
///
/// INPUTS:
/// - `sheet` - the sheet that imports.
/// - `index` - which of its imports, as `SheetImport` numbers them.
/// - `imported` - the sheet read from what that import names.
///
/// RESULT:
/// True when the sheet took it. False when it has no import of that
/// number, when `imported` is `sheet` itself or imports it - a sheet is
/// never in itself -, or when it would put an import more than 16 deep:
/// a sheet's import is one deep, an import of that two. The caller
/// keeps `imported` then.
///
/// BEHAVIOR:
/// The imported sheet's rules count where the `@import` stands: before
/// the sheet's own, in the import's layer, under the import's media. A
/// sheet handed in for an import that had one already replaces it, and
/// the one before is given back. Imports whose sheets are never handed
/// in count as empty sheets.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// On true, `imported` is the sheet's: `DisposeSheet` of the sheet gives
/// it back, and the caller must not. The sheet is changed, so this comes
/// before it is added to a cascade.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `SheetImport`, `ParseSheetTagList`, `DisposeSheet`
///
/// EXAMPLES:
/// ```zig
/// if (!cb.ImportSheet(sheet, index, imported)) cb.DisposeSheet(imported);
/// ```
pub fn ImportSheet(cb: *CSSBase, sheet: *css.Sheet, index: u32, imported: *css.Sheet) bool {
    _ = cb;
    return _base.sheetOf(sheet).attach(index, _base.sheetOf(imported));
}
