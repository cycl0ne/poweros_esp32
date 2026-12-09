// SPDX-License-Identifier: MIT
//! regexp.library's base, shared by every opener: exec's Library header,
//! unicode.library - opened at the library's init and kept until its
//! expunge, for every character fact the classes and the case need -
//! and what the library was loaded from.

const sdk = @import("sdk");
const exec = sdk.exec;
const ExecBase = sdk.interface.exec.ExecBase;
const UnicodeBase = sdk.interface.unicode.UnicodeBase;

pub const RegExpBase = extern struct {
    lib: exec.Library,
    sys_base: *ExecBase,
    unicode_base: *UnicodeBase,
    /// What LoadSeg made, handed back at the expunge.
    seg_list: ?*anyopaque = null,
};

pub fn regexpBase(lib: *exec.Library) *RegExpBase {
    return @fieldParentPtr("lib", lib);
}

/// The library's own jump table, for a call that uses another of its
/// calls: those go through the table like anyone's.
pub fn iface(base: *RegExpBase) *sdk.interface.regexp.RegExpBase {
    return @ptrCast(base);
}
