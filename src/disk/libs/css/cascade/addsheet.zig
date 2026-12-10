// SPDX-License-Identifier: MIT
//! AddSheet: a sheet added to a cascade.

const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// A sheet added after those added before it; false without the memory.
///
/// SYNOPSIS:
/// ```zig
/// fn AddSheet(cb: *CSSBase, cascade: *css.Cascade, sheet: *css.Sheet) bool
/// ```
///
/// SINCE: 1.0. LVO -52.
///
/// INPUTS:
/// - `cascade` - the cascade.
/// - `sheet` - a sheet, with its imports handed in.
///
/// RESULT:
/// True, or false when there was not the memory to add it.
///
/// BEHAVIOR:
/// The sheets count in the order they were added, each after its
/// imports: of two rules of the same origin, layer, nearness of scope
/// and specificity, the later one wins. The sheet's origin
/// (`CSSA_Origin`) puts it among the system's, the user's or the page's,
/// whatever the order. Its layers join those of the same name in the
/// other sheets of its origin. A sheet added after elements were styled
/// counts from the next element on; a page restyled with it is walked
/// again after `ResetCascade`.
///
/// Since 1.25 a page's sheet is of the tree its `CSSA_Tree` names: the
/// document's, or a shadow tree's, whose elements alone it styles - its
/// host with `:host`, the elements put in its slots with `::slotted()`,
/// the parts of its hosts' trees with `::part()` (`EnterShadowTree`) -,
/// its layers joining those of the page's sheets of that tree alone. The
/// system's and the user's sheets style every tree.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The sheet stays the caller's, and must last until the cascade is
/// given back; it is not changed. One sheet may be added to several
/// cascades, of several tasks.
///
/// NOTES:
/// It runs on the cascade's own stack, through exec's `StackRun`: of
/// the caller's it takes no more than the call.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CreateCascadeTagList`, `ParseSheetTagList`, `ImportSheet`
///
/// EXAMPLES:
/// ```zig
/// if (!cb.AddSheet(cascade, system_sheet)) return error.NoMemory;
/// if (!cb.AddSheet(cascade, page_sheet)) return error.NoMemory;
/// ```
pub fn AddSheet(cb: *CSSBase, cascade: *css.Cascade, sheet: *css.Sheet) bool {
    return _base.onCascadeStack(cb, cascade, addSheet, .{ _base.cascadeOf(cascade), _base.sheetOf(sheet) });
}

fn addSheet(c: *style.cascade.Cascade, sheet: *style.sheet.Sheet) bool {
    c.addSheet(sheet) catch return false;
    return true;
}
