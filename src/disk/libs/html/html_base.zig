// SPDX-License-Identifier: MIT
//! html.library's base, shared by every opener: exec's Library header and
//! what it was loaded from. A document is the caller's, made in exec's
//! memory; dos.library is opened for a call that reads a file, and
//! css.library for one that finds elements by a selector.

const sdk = @import("sdk");
const exec = sdk.exec;
const utility = sdk.utility;
const ExecBase = sdk.interface.exec.ExecBase;
const engine = @import("html");

pub const HTMLBase = extern struct {
    lib: exec.Library,
    sys_base: *ExecBase,
    /// What LoadSeg made, handed back at the expunge.
    seg_list: ?*anyopaque = null,
};

/// The base from exec's Library header.
pub fn htmlBase(lib: *exec.Library) *HTMLBase {
    return @fieldParentPtr("lib", lib);
}

/// Where a document's memory, and a call's, comes from: exec's, any
/// kind.
pub fn memoryOf(hb: *const HTMLBase) engine.memory.Memory {
    return .{ .context = hb.sys_base, .allocFn = alloc, .freeFn = free };
}

fn alloc(context: ?*anyopaque, bytes: usize) ?[*]align(8) u8 {
    const sys: *ExecBase = @ptrCast(@alignCast(context.?));
    return @ptrCast(@alignCast(sys.AllocVec(bytes, exec.MEMF_ANY) orelse return null));
}

fn free(context: ?*anyopaque, block: [*]align(8) u8, bytes: usize) void {
    _ = bytes;
    const sys: *ExecBase = @ptrCast(@alignCast(context.?));
    sys.FreeVec(block);
}

/// The module's document behind the handle a program holds.
pub fn docOf(document: *const sdk.html.Document) *engine.tree.Doc {
    return engine.tree.Doc.of(document);
}

/// A tag list walked as utility.library's NextTagItem walks one: past
/// TAG_IGNORE and what TAG_SKIP passes over, on through TAG_MORE, to
/// TAG_DONE.
pub const Tags = struct {
    at: ?[*]const utility.TagItem,

    pub fn next(walk: *Tags) ?utility.TagItem {
        while (walk.at) |list| {
            const item = list[0];
            switch (item.tag) {
                utility.TAG_DONE => {
                    walk.at = null;
                    return null;
                },
                utility.TAG_IGNORE => walk.at = list + 1,
                utility.TAG_MORE => walk.at = @ptrFromInt(item.data),
                utility.TAG_SKIP => walk.at = list + item.data + 1,
                else => {
                    walk.at = list + 1;
                    return item;
                },
            }
        }
        return null;
    }
};
