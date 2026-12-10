// SPDX-License-Identifier: MIT
//! markdown.datatype 3: a Markdown document as a page (the html and css
//! plan's decision F).
//!
//! A subclass of html.datatype 2. `OM_NEW` reads the document - a file or
//! memory -, makes it the HTML CommonMark says it is, with GitHub's
//! extensions - tables, struck-out text, lists of tasks, addresses found
//! in the text - and its headings named as GitHub names them, and hands
//! that to html.datatype as the bytes it was made from (`DTST_MEMORY`).
//! Everything after is html.datatype's and html.library's: laid out and
//! drawn as a page, scrolled, marked and copied, a link pressed told the
//! program, `DTM_GOTO` to `#a-heading`, the pictures it names fetched
//! from beside it as a page's are (`DTA_SourceAddress` is still the
//! file's name). Its look is html.library's for documents (`HPA_Look`'s
//! `HTMLLOOK_SYSTEM`): GitHub's, in the fonts font.prefs names for
//! documents and for code, dark where the user prefers it - the page
//! brings no style sheet, so that is the look it is shown in.
//!
//! A document that is not UTF-8 from first to last is read as code page
//! 1252, the Western code page of Windows, as 2.2 read it.
//!
//! The ESP32s, without html.library, keep 2.2 (`../markdown2/`), which
//! draws a document as text.datatype's text.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const utility = sdk.utility;
const intuition = sdk.intuition;
const classes = intuition.classes;
const classusr = intuition.classusr;
const gadgets = sdk.gadgets;
const datatypes = sdk.datatypes;
const subclass = datatypes.subclass;
const dtc = datatypes.datatypesclass;
const hdc = datatypes.htmlclass;
const commonmark = @import("commonmark.zig");
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const Class = classes.Class;
const Object = classes.Object;
const Base = gadgets.Base;
const TagItem = utility.TagItem;

/// The library the class is in; its ROM tag is `Library.resident_tag`.
pub const Library = gadgets.ClassLibrary(.{
    .name = "markdown.datatype",
    .version = 3,
    .revision = 1,
    .date = "08.12.2026",
    .super = hdc.HTMLDTCLASS,
    .opens = &.{ hdc.HTML_LIBRARY, dos.DOSNAME },
    .Instance = Data,
    .dispatch = dispatch,
});
comptime {
    _ = Library;
}

const opened_dos = 1;

/// markdown.datatype's part of an object: the page it was made of, and
/// the file it was read from, both kept until it goes - html.datatype
/// was told the page is its source.
pub const Data = extern struct {
    page: ?[*]u8 = null,
    file: ?*dos.FileLock = null,
};

/// exec's memory as Zig's allocator, for the converter: blocks of
/// `AllocVec`, none grown in place.
const ExecAllocator = struct {
    sys: *ExecBase,

    fn allocator(self: *ExecAllocator) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &vtable };
    }

    const vtable: std.mem.Allocator.VTable = .{
        .alloc = alloc,
        .resize = std.mem.Allocator.noResize,
        .remap = std.mem.Allocator.noRemap,
        .free = free,
    };

    fn alloc(context: *anyopaque, length: usize, alignment: std.mem.Alignment, _: usize) ?[*]u8 {
        if (alignment.toByteUnits() > 8) return null;
        const self: *ExecAllocator = @ptrCast(@alignCast(context));
        return @ptrCast(self.sys.AllocVec(@max(length, 1), exec.MEMF_ANY) orelse return null);
    }

    fn free(context: *anyopaque, memory: []u8, _: std.mem.Alignment, _: usize) void {
        const self: *ExecAllocator = @ptrCast(@alignCast(context));
        self.sys.FreeVec(memory.ptr);
    }
};

/// The document the object is made of, in memory of its own (`FreeVec`).
fn readDocument(base: *Base, dl: *DosBase, attrs: ?[*]const TagItem) subclass.Read {
    const sys = base.sys_base;
    const ub = base.utility_base;
    const handle = ub.GetTagData(dtc.DTA_Handle, 0, attrs);
    switch (ub.GetTagData(dtc.DTA_SourceType, dtc.DTST_FILE, attrs)) {
        dtc.DTST_FILE => return subclass.readWhole(sys, dl, @ptrFromInt(handle)),
        dtc.DTST_MEMORY => {
            const length = ub.GetTagData(dtc.DTA_SourceSize, 0, attrs);
            if (handle == 0 or length == 0) return .no_file;
            if (!subclass.roomFor(sys, length)) return .too_large;
            const memory = sys.AllocVec(length, exec.MEMF_ANY) orelse return .too_large;
            const bytes: [*]u8 = @ptrCast(memory);
            const given: [*]const u8 = @ptrFromInt(handle);
            @memcpy(bytes[0..length], given[0..length]);
            return .{ .got = bytes[0..length] };
        },
        else => return .no_file,
    }
}

/// The document as a page of HTML in `AllocVec`'s memory; null without
/// room.
fn pageOf(sys: *ExecBase, unicode_base: *sdk.interface.unicode.UnicodeBase, document: []const u8) ?[]u8 {
    const utf8 = utility.utf8;
    var from = document;
    var converted: ?[*]u8 = null;
    defer if (converted) |it| sys.FreeVec(it);
    if (!utf8.valid(document)) {
        const size = utf8.cp1252Length(document);
        const into: [*]u8 = @ptrCast(sys.AllocVec(@max(size, 1), exec.MEMF_ANY) orelse return null);
        converted = into;
        from = into[0..utf8.fromCp1252(document, into[0..size])];
    }
    var memory: ExecAllocator = .{ .sys = sys };
    return commonmark.toPage(memory.allocator(), unicode_base, from, .{ .gfm = true, .heading_ids = true }) catch null;
}

fn make(base: *Base, cl: *Class, o: ?*Object, msg: *classusr.OpSet) usize {
    const sys = base.sys_base;
    const ub = base.utility_base;
    const ib = base.intuition_base;
    const dl: *DosBase = @ptrCast(base.opened[opened_dos].?);
    const attrs = msg.attr_list;

    const document = switch (readDocument(base, dl, attrs)) {
        .got => |read| read,
        .too_large => {
            _ = dl.SetIoErr(datatypes.DTERROR_TOO_LARGE);
            return 0;
        },
        .no_file => {
            _ = dl.SetIoErr(datatypes.DTERROR_COULDNT_OPEN);
            return 0;
        },
    };
    const page = pageOf(sys, base.unicode_base, document);
    sys.FreeVec(document.ptr);
    const html = page orelse {
        _ = dl.SetIoErr(dos.ERROR_NO_FREE_STORE);
        return 0;
    };

    // The tags as given, with the page in memory for the file.
    const given = ub.CloneTagItems(attrs) orelse {
        sys.FreeVec(html.ptr);
        _ = dl.SetIoErr(dos.ERROR_NO_FREE_STORE);
        return 0;
    };
    defer ub.FreeTagItems(given);
    const file: ?*dos.FileLock = if (ub.GetTagData(dtc.DTA_SourceType, dtc.DTST_FILE, attrs) == dtc.DTST_FILE)
        @ptrFromInt(ub.GetTagData(dtc.DTA_Handle, 0, attrs))
    else
        null;
    var at: usize = 0;
    while (given[at].tag != utility.TAG_DONE) : (at += 1) {
        switch (given[at].tag) {
            dtc.DTA_SourceType, dtc.DTA_Handle, dtc.DTA_SourceSize => given[at].tag = utility.TAG_IGNORE,
            else => {},
        }
    }
    const tags = [_]TagItem{
        .{ .tag = dtc.DTA_SourceType, .data = dtc.DTST_MEMORY },
        .{ .tag = dtc.DTA_Handle, .data = @intFromPtr(html.ptr) },
        .{ .tag = dtc.DTA_SourceSize, .data = html.len },
        .{ .tag = utility.TAG_MORE, .data = @intFromPtr(given) },
    };
    var new = classusr.OpSet{ .method_id = classusr.OM_NEW, .attr_list = &tags, .gadget_info = msg.gadget_info };
    const made = ib.SendSuperMessage(cl, o, @ptrCast(&new));
    if (made == 0) {
        // The file stays the caller's to close: NewDTObject closes it.
        sys.FreeVec(html.ptr);
        return 0;
    }
    const own = classes.instData(Data, cl, @ptrFromInt(made));
    own.* = .{ .page = html.ptr, .file = file };
    return made;
}

fn dispatch(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const cl: *Class = @ptrCast(hook);
    const base = gadgets.baseOf(cl);
    const ib = base.intuition_base;
    const msg: *classusr.Msg = @ptrCast(@alignCast(message orelse return 0));
    const o: ?*Object = @ptrCast(object);

    switch (msg.method_id) {
        classusr.OM_NEW => return make(base, cl, o, @ptrCast(@alignCast(msg))),
        classusr.OM_DISPOSE => {
            // Read before the object goes with its memory.
            const own = classes.instData(Data, cl, o orelse return 0).*;
            const result = ib.SendSuperMessage(cl, o, msg);
            if (own.page) |page| base.sys_base.FreeVec(page);
            if (own.file) |file| {
                const dl: *DosBase = @ptrCast(base.opened[opened_dos].?);
                dl.UnLock(file);
            }
            return result;
        },
        else => return ib.SendSuperMessage(cl, o, msg),
    }
}
