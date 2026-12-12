// SPDX-License-Identifier: MIT
//! What `getenv` has handed out: a list on the opener's heap, one entry
//! for each name asked, its head in the base (`environment`).
//!
//! C's `getenv` answers a text that nobody frees, so the library has to
//! keep it, and to keep it where it is: the program may hold on to the
//! address for as long as it runs. Were each call to keep a new copy, a
//! program that asks for the same variable in a loop would fill its
//! heap. So a name has one entry, and asking again writes the value
//! into the entry it has. Only a value that has outgrown its entry gets
//! a new one, with twice the room or more, and the old one is taken off
//! the list and left on the heap, a string still: the rooms a name
//! leaves behind come to less than the room it has now. Everything
//! goes with the heap when the library is closed.

const std = @import("std");
const LibCBase = @import("../libc_base.zig").LibCBase;
const _heap = @import("../memory/_heap.zig");

/// One name's entry. Behind it in the same block: the name with its
/// NUL, then `room` bytes for the value.
const Entry = extern struct {
    next: ?*Entry,
    name_length: usize,
    /// How many bytes the value has room for, its NUL among them.
    room: usize,

    fn name(entry: *Entry) []u8 {
        const bytes: [*]u8 = @ptrCast(entry);
        return bytes[@sizeOf(Entry)..][0..entry.name_length];
    }

    fn value(entry: *Entry) [*:0]u8 {
        const bytes: [*]u8 = @ptrCast(entry);
        return @ptrCast(bytes + @sizeOf(Entry) + entry.name_length + 1);
    }
};

/// The value of `name` kept, and the kept text answered: the entry the
/// name has when the value fits into it, else a new one in its place on
/// the list. Null when there is no memory; the name's entry is then as
/// it was.
pub fn keep(base: *LibCBase, name: []const u8, value: []const u8) ?[*:0]u8 {
    // The link that leads to the name's entry: the head's, or the
    // `next` of the entry before it.
    var link: *?*Entry = @ptrCast(&base.environment);
    while (link.*) |entry| : (link = &entry.next) {
        if (std.mem.eql(u8, entry.name(), name)) break;
    }
    var room = value.len + 1;
    if (link.*) |entry| {
        if (value.len < entry.room) {
            const kept = entry.value();
            // Left alone when it says the same: a reader of the text
            // handed out before sees no byte change under it.
            if (!std.mem.eql(u8, std.mem.span(kept), value)) {
                @memcpy(kept[0..value.len], value);
                kept[value.len] = 0;
            }
            return kept;
        }
        // Twice the room it had, at least: the entries a growing value
        // leaves behind then come to less than the one it has.
        room = @max(room, std.math.mul(usize, entry.room, 2) catch return null);
    }
    const size = std.math.add(usize, @sizeOf(Entry) + name.len + 1, room) catch return null;
    const block = _heap.alloc(base, size) orelse return null;
    const entry: *Entry = @ptrCast(@alignCast(block));
    entry.* = .{ .next = null, .name_length = name.len, .room = room };
    @memcpy(entry.name(), name);
    entry.name().ptr[name.len] = 0;
    const kept = entry.value();
    @memcpy(kept[0..value.len], value);
    kept[value.len] = 0;
    // The entry it had leaves the list and stays on the heap: its text
    // may still be read by whoever was handed it.
    if (link.*) |old| entry.next = old.next;
    link.* = entry;
    return kept;
}

// --- what the opener changed (1.1) --------------------------------------------
//
// `setenv`, `unsetenv` and `putenv` change the calling process's own
// variables - the ones the shell's `Set` makes, which `getenv` looks at
// first and which every command the program starts with `system` is
// handed a copy of. A C program runs on the process of the shell that
// started it, though, and what it sets would stay in that shell when it
// has ended. So the first change of a name notes what the process's
// variable was, on a list in the opener's base (`more.changes`), and
// closing the library puts each one back: a program's environment ends
// with the program, as C code expects.
//
// A variable taken away is marked on the same list, and `getenv` then
// answers null for it even when ENV: holds a file of that name: the
// program took it out of its environment, and ENV: is everybody's.

const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const _errno = @import("../context/_errno.zig");

/// The process's own variables, and nothing of ENV:.
const local: u32 = dos.LV_VAR | dos.GVF_LOCAL_ONLY;

/// One name the opener changed. Behind it in the same block: the name
/// with its NUL, then the `old_length` bytes the process's variable held
/// before.
const Change = extern struct {
    next: ?*Change,
    name_length: usize,
    /// How long the process's variable was before the first change;
    /// `absent` when it had none of that name.
    old_length: usize,
    /// Whether it was set as binary (dos's GVF_BINARY_VAR).
    old_binary: bool,
    /// The opener took the variable away: `getenv` answers null for it.
    unset: bool,

    const absent = std.math.maxInt(usize);

    fn name(change: *Change) [*:0]u8 {
        const bytes: [*]u8 = @ptrCast(change);
        return @ptrCast(bytes + @sizeOf(Change));
    }

    fn old(change: *Change) [*]u8 {
        const bytes: [*]u8 = @ptrCast(change);
        return bytes + @sizeOf(Change) + change.name_length + 1;
    }
};

/// Whether two names are one variable to dos, as far as ASCII goes:
/// capitals and small letters are the same.
fn sameName(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    for (a, b) |x, y| {
        if (std.ascii.toLower(x) != std.ascii.toLower(y)) return false;
    }
    return true;
}

fn find(base: *LibCBase, name: []const u8) ?*Change {
    var next: ?*Change = @ptrCast(@alignCast(base.more.changes));
    while (next) |change| : (next = change.next) {
        if (sameName(change.name()[0..change.name_length], name)) return change;
    }
    return null;
}

/// The entry of `name`, made when the opener has not changed the name
/// before: what the process's variable holds now is kept in it. Null
/// when there is no memory.
fn noted(base: *LibCBase, name: [*:0]const u8) ?*Change {
    const letters = std.mem.span(name);
    if (find(base, letters)) |change| return change;
    const had = base.dos.FindVar(name, dos.LV_VAR);
    const old_length: usize = if (had) |variable| variable.len else 0;
    const block = _heap.alloc(base, @sizeOf(Change) + letters.len + 1 + old_length) orelse return null;
    const change: *Change = @ptrCast(@alignCast(block));
    change.* = .{
        .next = @ptrCast(@alignCast(base.more.changes)),
        .name_length = letters.len,
        .old_length = if (had != null) old_length else Change.absent,
        .old_binary = if (had) |variable| @as(u32, variable.flags) & dos.GVF_BINARY_VAR != 0 else false,
        .unset = false,
    };
    @memcpy(change.name()[0..letters.len], letters);
    change.name()[letters.len] = 0;
    if (had) |variable| @memcpy(change.old()[0..old_length], variable.value[0..old_length]);
    base.more.changes = change;
    return change;
}

/// Whether a name can be a variable's: not empty, and without a `=`.
pub fn validName(name: []const u8) bool {
    return name.len != 0 and std.mem.indexOfScalar(u8, name, '=') == null;
}

/// Whether the opener took the variable `name` away.
pub fn isUnset(base: *LibCBase, name: []const u8) bool {
    const change = find(base, name) orelse return false;
    return change.unset;
}

/// Whether the opener sees a variable `name`: the process's own or
/// ENV:'s, and not one it took away.
pub fn isSet(base: *LibCBase, name: [*:0]const u8) bool {
    if (isUnset(base, std.mem.span(name))) return false;
    var one: [8]u8 = undefined;
    return base.dos.GetVar(name, &one, one.len, dos.LV_VAR) >= 0;
}

/// The process's variable `name` set to `value`, what it was before
/// noted first. 0, or the errno value that says why not.
pub fn set(base: *LibCBase, name: [*:0]const u8, value: []const u8) c_int {
    const change = noted(base, name) orelse return libc.ENOMEM;
    if (!base.dos.SetVar(name, value.ptr, @intCast(value.len), local)) {
        const code = _errno.fromDos(base.dos.IoErr());
        return if (code == 0) libc.EIO else code;
    }
    change.unset = false;
    return 0;
}

/// The process's variable `name` taken away, what it was before noted
/// first, and the name marked so that ENV:'s is not seen in its place.
/// 0, or ENOMEM.
pub fn unset(base: *LibCBase, name: [*:0]const u8) c_int {
    const change = noted(base, name) orelse return libc.ENOMEM;
    _ = base.dos.DeleteVar(name, local);
    change.unset = true;
    return 0;
}

/// Every variable the opener changed put back as the process had it:
/// the library is being closed. The entries go with the heap.
pub fn restore(base: *LibCBase) void {
    var next: ?*Change = @ptrCast(@alignCast(base.more.changes));
    base.more.changes = null;
    while (next) |change| : (next = change.next) {
        if (change.old_length == Change.absent) {
            _ = base.dos.DeleteVar(change.name(), local);
        } else {
            const binary: u32 = if (change.old_binary) dos.GVF_BINARY_VAR else 0;
            _ = base.dos.SetVar(change.name(), change.old(), @intCast(change.old_length), local | binary);
        }
    }
}
