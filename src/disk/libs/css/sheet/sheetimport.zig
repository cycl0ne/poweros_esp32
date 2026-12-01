// SPDX-License-Identifier: MIT
//! SheetImport: the address of one of a sheet's imports.

const sdk = @import("sdk");
const css = sdk.css;
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// The address of a sheet's `index`-th @import, from 0, as the sheet
/// writes it; null past the last.
///
/// SYNOPSIS:
/// ```zig
/// fn SheetImport(cb: *CSSBase, sheet: *const css.Sheet, index: u32) ?[*:0]const u8
/// ```
///
/// SINCE: 1.0. LVO -28.
///
/// INPUTS:
/// - `sheet` - the sheet.
/// - `index` - which of its imports, from 0, in the sheet's order.
///
/// RESULT:
/// The address, ended by a zero, or null when the sheet has no import of
/// that number.
///
/// BEHAVIOR:
/// The imports counted are those a browser would fetch: an `@import`
/// before the sheet's other rules, with an address, and with a
/// `supports()` condition, if any, that holds. Those that do not count
/// are not numbered. The address is as the sheet writes it: the caller
/// reads it against the sheet's own address, fetches it, reads it with
/// `ParseSheetTagList` and hands it in with `ImportSheet`. The import's
/// media and layer are the sheet's to apply.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The address is the sheet's, and lasts as long as it does.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ImportSheet`, `ParseSheetTagList`
///
/// EXAMPLES:
/// ```zig
/// var index: u32 = 0;
/// while (cb.SheetImport(sheet, index)) |address| : (index += 1) {
///     const bytes = try fetch(address);
///     const imported = cb.ParseSheetTagList(bytes.ptr, bytes.len, null) orelse continue;
///     if (!cb.ImportSheet(sheet, index, imported)) cb.DisposeSheet(imported);
/// }
/// ```
pub fn SheetImport(cb: *CSSBase, sheet: *const css.Sheet, index: u32) ?[*:0]const u8 {
    _ = cb;
    const imports = _base.sheetOf(sheet).imports.items();
    if (index >= imports.len) return null;
    return imports[index].address.ptr;
}
