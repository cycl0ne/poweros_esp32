// SPDX-License-Identifier: MPL-2.0
//! unicode.library as a library: its base, and the Expunge vector that
//! keeps it in memory.

const sdk = @import("sdk");
const exec = sdk.exec;
const ExecBase = sdk.interface.exec.ExecBase;

/// The base. The tables are constant data; the library keeps nothing
/// else.
pub const UnicodeBase = extern struct {
    lib: exec.Library,
    sys_base: *ExecBase,
};

/// Whether the tables only text layout asks for are in the library: the
/// line and word breaks, the full case, Cased and Case_Ignorable, the
/// final sigma. They are on the 64-bit machines; the ESP32s' disks hold
/// nothing that lays text out (their disk is `base`), and their ROM has
/// the room for other things. Where they are not, the calls that need
/// them answer as their documentation says.
pub const layout_tables = @sizeOf(usize) == 8;

/// Whether the tables of Unicode's properties are in the library: the
/// sets `GetCharSet`, `GetCharStrings` and `FoldCharSet` hand out, which
/// the regular expressions of the 64-bit machines ask for, the
/// properties `IsIdStart`, `IsIdContinue`, `IsSpace`, `IsSoftDotted` and
/// `CombiningClass` answer, the full folding and the normal forms. Where
/// they are not, those calls answer as their documentation says.
pub const property_tables = @sizeOf(usize) == 8;

/// LibExpunge: a module in the ROM stays, and every part of the system
/// that reads text calls it.
pub fn expunge(_: *exec.Library) callconv(.c) ?*anyopaque {
    return null;
}
