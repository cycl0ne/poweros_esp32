// SPDX-License-Identifier: MIT
//! numeral.library's base, shared by every opener: exec's Library header
//! and what the library was loaded from. The calls keep nothing between
//! them, so there is nothing else.

const sdk = @import("sdk");
const exec = sdk.exec;
const ExecBase = sdk.interface.exec.ExecBase;

pub const NumeralBase = extern struct {
    lib: exec.Library,
    sys_base: *ExecBase,
    /// What LoadSeg made, handed back at the expunge.
    seg_list: ?*anyopaque = null,
};

pub fn numeralBase(lib: *exec.Library) *NumeralBase {
    return @fieldParentPtr("lib", lib);
}
