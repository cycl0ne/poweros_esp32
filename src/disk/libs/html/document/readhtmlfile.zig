// SPDX-License-Identifier: MIT
//! ReadHTMLFile: a file read into a document.

const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const html = sdk.html;
const utility = sdk.utility;
const HTMLBase = @import("../html_base.zig").HTMLBase;
const DosBase = sdk.interface.dos.DosBase;
const _read = @import("_read.zig");

/// How much is read at first; the room grows by doubling.
const first_room: usize = 16 * 1024;

/// A file read into a new document, as `ParseHTMLTagList` reads bytes.
///
/// SYNOPSIS:
/// ```zig
/// fn ReadHTMLFile(hb: *HTMLBase, name: [*:0]const u8, tags: ?[*]const utility.TagItem) ?*html.Document
/// ```
///
/// SINCE: 1.0. LVO -24.
///
/// INPUTS:
/// - `name`: the file, as dos.library names one.
/// - `tags`: as `ParseHTMLTagList` takes them.
///
/// RESULT:
/// The document; null when the file cannot be read - `IoErr()` says
/// why - or without the memory.
///
/// BEHAVIOR:
/// The file is read to its end into memory that grows as it fills, so a
/// stream with no size - a pipe, a console - is read as a file is, then
/// read as `ParseHTMLTagList` reads bytes. The file's name is not the
/// document's address: `HTMLA_Address` gives one.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Process: dos.library's calls need one.
///
/// OWNERSHIP:
/// The document is the caller's, given back with
/// `DisposeHTMLDocument`. The file is closed and its bytes given back
/// before the call answers.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ParseHTMLTagList`, `DisposeHTMLDocument`
///
/// EXAMPLES:
/// ```zig
/// const book = hb.ReadHTMLFile("Work:Book/chapter1.xhtml", &.{
///     .{ .tag = html.HTMLA_XML, .data = 1 },
///     .{},
/// }) orelse return error.Unreadable;
/// defer hb.DisposeHTMLDocument(book);
/// ```
pub fn ReadHTMLFile(hb: *HTMLBase, name: [*:0]const u8, tags: ?[*]const utility.TagItem) ?*html.Document {
    const sys = hb.sys_base;
    const dos_lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return null;
    defer sys.CloseLibrary(dos_lib);
    const dl: *DosBase = @ptrCast(dos_lib);
    const file = dl.Open(name, dos.MODE_OLDFILE) orelse return null;
    defer _ = dl.Close(file);

    var room = first_room;
    var bytes: [*]u8 = @ptrCast(sys.AllocVec(room, exec.MEMF_ANY) orelse return null);
    defer sys.FreeVec(bytes);
    var length: usize = 0;
    while (true) {
        if (length == room) {
            const larger: [*]u8 = @ptrCast(sys.AllocVec(room * 2, exec.MEMF_ANY) orelse return null);
            @memcpy(larger[0..length], bytes[0..length]);
            sys.FreeVec(bytes);
            bytes = larger;
            room *= 2;
        }
        const got = dl.Read(file, bytes + length, @intCast(room - length));
        if (got < 0) return null;
        if (got == 0) break;
        length += @intCast(got);
    }
    return _read.read(hb, bytes[0..length], tags);
}
