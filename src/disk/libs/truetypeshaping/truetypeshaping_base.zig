// SPDX-License-Identifier: MIT
//! truetypeshaping.library's base: exec's Library header, what it was
//! loaded as, truetype.library, through which every font is read, and
//! unicode.library, which says what each character of a text is. What
//! a call works on - the run, the buffer it shapes in - is the
//! caller's or made for the call, so one base is shared by every opener
//! and holds nothing else.

const sdk = @import("sdk");
const exec = sdk.exec;
const ExecBase = sdk.interface.exec.ExecBase;
const TrueTypeBase = sdk.interface.truetype.TrueTypeBase;
const UnicodeBase = sdk.interface.unicode.UnicodeBase;

pub const TrueTypeShapingBase = extern struct {
    lib: exec.Library,
    sys_base: *ExecBase,
    seg_list: ?*anyopaque = null,
    /// Opened at init, closed at Expunge.
    truetype_base: *TrueTypeBase,
    /// Opened at init, closed at Expunge.
    unicode_base: *UnicodeBase,
};

/// The base from exec's Library header.
pub fn trueTypeShapingBase(lib: *exec.Library) *TrueTypeShapingBase {
    return @fieldParentPtr("lib", lib);
}
