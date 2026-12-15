// SPDX-License-Identifier: MIT
//! SQLite's files on dos.library: the VFS "poweros", the only one SQLite
//! has here (it is built with SQLITE_OS_OTHER, without its Unix and
//! Windows layers), registered when SQLite starts (`sqlite3_os_init`).
//!
//! **Names** are dos's. A name without a device is made whole from the
//! caller's current directory (`xFullPathname`), so that the journal
//! SQLite keeps beside a database - its name with `-journal` after it -
//! is found again whatever directory a later caller is in. A temporary
//! file SQLite asks for without a name is made in `T:`.
//!
//! **Reading and writing** are dos's `Read` and `Write` at a position
//! `Seek` sets, 64 bits wide; the handle's position is remembered, so a
//! page that follows the last costs no `Seek`. dos does not seek past a
//! file's end: a write there makes the file that long first
//! (`SetFileSize`), and a read there is a short read, the rest zeros, as
//! SQLite wants it. `xSync` hands the handle's bytes to its handler and
//! asks the handler to write what it holds to the medium (dos's `Flush`
//! and ACTION_FLUSH), as libc's `fsync` does.
//!
//! **Locks** are SQLite's own, its Unix layer's, on the same bytes:
//! record locks of dos's (`LockRecord`) on the byte PENDING_BYTE
//! (0x40000000), the one after it (RESERVED) and the 510 after those
//! (SHARED). A database file never holds data at those bytes - SQLite
//! leaves the page they are in unused - and the locks keep other record
//! locks out, not reading and writing. A record lock is a handle's, so
//! two connections to one file in one program keep each other out as two
//! programs do. Each range is held at most once at a time, shared or
//! exclusive, so each `UnLockRecord` names the one lock it gives back. A
//! handler without record locks (ERROR_ACTION_NOT_KNOWN) gets none: there
//! every lock is had at once.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const c = @import("../_c.zig");
const _base = @import("../sqlite_base.zig");
const DosBase = sdk.interface.dos.DosBase;

/// The VFS's name, as `sqlite3_vfs_find` knows it.
pub const name = "poweros";

/// The longest name a file of SQLite's has here, NUL and all.
const max_pathname = 512;

const pending_byte: u64 = 0x4000_0000;
const reserved_byte: u64 = pending_byte + 1;
const shared_first: u64 = pending_byte + 2;
const shared_size: u64 = 510;

/// What SQLite holds of a file: its methods, and after them the handle.
const OsFile = extern struct {
    file: c.File,
    handle: ?*dos.FileHandle = null,
    /// Where the handle is in the file; -1 when that is not known.
    position: i64 = -1,
    /// SQLite's lock on the file (SQLITE_LOCK_*).
    level: c_int = c.SQLITE_LOCK_NONE,
    /// The record locks the handle holds: `Held.*`.
    held: u8 = 0,
    /// Whether the handler keeps no record locks.
    no_locks: bool = false,
    /// The name to delete at the close (SQLITE_OPEN_DELETEONCLOSE): an
    /// `AllocVec` block of the VFS's.
    delete_name: ?[*:0]u8 = null,
};

const Held = struct {
    const pending_shared: u8 = 1 << 0;
    const pending_exclusive: u8 = 1 << 1;
    const reserved: u8 = 1 << 2;
    const shared_shared: u8 = 1 << 3;
    const shared_exclusive: u8 = 1 << 4;
};

fn osFile(file: *c.File) *OsFile {
    return @fieldParentPtr("file", file);
}

fn dosOf() *DosBase {
    return _base.the.dos;
}

// --- the file's methods -------------------------------------------------------

fn close(file: *c.File) callconv(.c) c_int {
    const os = osFile(file);
    const dl = dosOf();
    var answer = c.SQLITE_OK;
    // The locks go with the handle.
    if (os.handle) |handle| {
        if (!dl.Close(handle)) answer = c.SQLITE_IOERR_CLOSE;
    }
    os.handle = null;
    if (os.delete_name) |doomed| {
        _ = dl.DeleteFile(doomed);
        _base.the.sys_base.FreeVec(doomed);
        os.delete_name = null;
    }
    return answer;
}

/// The handle moved to `offset`; false when that is past the file's end.
fn seekTo(os: *OsFile, offset: i64) bool {
    if (os.position == offset) return true;
    if (dosOf().Seek(os.handle, offset, dos.OFFSET_BEGINNING) < 0) {
        os.position = -1;
        return false;
    }
    os.position = offset;
    return true;
}

fn read(file: *c.File, buffer: ?*anyopaque, amount: c_int, offset: i64) callconv(.c) c_int {
    const os = osFile(file);
    const dl = dosOf();
    const bytes: [*]u8 = @ptrCast(buffer.?);
    const wanted: usize = @intCast(amount);
    var got: usize = 0;
    if (seekTo(os, offset)) {
        while (got < wanted) {
            const count = dl.Read(os.handle, bytes + got, @intCast(wanted - got));
            if (count < 0) {
                os.position = -1;
                return c.SQLITE_IOERR_READ;
            }
            if (count == 0) break;
            got += @intCast(count);
            os.position += count;
        }
    }
    if (got == wanted) return c.SQLITE_OK;
    @memset(bytes[got..wanted], 0);
    return c.SQLITE_IOERR_SHORT_READ;
}

fn write(file: *c.File, buffer: ?*const anyopaque, amount: c_int, offset: i64) callconv(.c) c_int {
    const os = osFile(file);
    const dl = dosOf();
    const bytes: [*]const u8 = @ptrCast(buffer.?);
    const wanted: usize = @intCast(amount);
    if (!seekTo(os, offset)) {
        // Past the end: the file made that long, the gap zeros.
        if (dl.SetFileSize(os.handle, offset, dos.OFFSET_BEGINNING) < 0) return writeFailure(dl);
        os.position = -1;
        if (!seekTo(os, offset)) return c.SQLITE_IOERR_SEEK;
    }
    var put: usize = 0;
    while (put < wanted) {
        const count = dl.Write(os.handle, bytes + put, @intCast(wanted - put));
        if (count <= 0) {
            os.position = -1;
            return writeFailure(dl);
        }
        put += @intCast(count);
        os.position += count;
    }
    return c.SQLITE_OK;
}

fn writeFailure(dl: *DosBase) c_int {
    return if (dl.IoErr() == dos.ERROR_DISK_FULL) c.SQLITE_FULL else c.SQLITE_IOERR_WRITE;
}

fn truncate(file: *c.File, size: i64) callconv(.c) c_int {
    const os = osFile(file);
    os.position = -1;
    if (dosOf().SetFileSize(os.handle, size, dos.OFFSET_BEGINNING) < 0) return c.SQLITE_IOERR_TRUNCATE;
    return c.SQLITE_OK;
}

fn sync(file: *c.File, flags: c_int) callconv(.c) c_int {
    _ = flags;
    const os = osFile(file);
    const dl = dosOf();
    const handle = os.handle orelse return c.SQLITE_IOERR_FSYNC;
    if (!dl.Flush(handle)) return c.SQLITE_IOERR_FSYNC;
    const port = handle.task orelse return c.SQLITE_OK;
    if (dl.DoPkt(port, @intFromEnum(dos.ActionCode.flush), 0, 0, 0, 0, 0) == dos.DOSFALSE) {
        // A handler without the packet has nothing of its own to write.
        switch (dl.IoErr()) {
            0, dos.ERROR_ACTION_NOT_KNOWN, dos.ERROR_NOT_IMPLEMENTED => {},
            else => return c.SQLITE_IOERR_FSYNC,
        }
    }
    return c.SQLITE_OK;
}

fn fileSize(file: *c.File, size: *i64) callconv(.c) c_int {
    const os = osFile(file);
    var fib: dos.FileInfoBlock = .{};
    if (!dosOf().ExamineFH(os.handle, &fib)) return c.SQLITE_IOERR_FSTAT;
    size.* = @intCast(fib.size);
    return c.SQLITE_OK;
}

/// A range locked, at once or not at all: SQLITE_OK, SQLITE_BUSY when
/// another handle holds it, or an error.
fn lockRange(os: *OsFile, offset: u64, length: u64, exclusive: bool) c_int {
    if (os.no_locks) return c.SQLITE_OK;
    const dl = dosOf();
    const mode = if (exclusive) dos.record.REC_EXCLUSIVE_IMMED else dos.record.REC_SHARED_IMMED;
    if (dl.LockRecord(os.handle, offset, length, mode, 0)) return c.SQLITE_OK;
    return switch (dl.IoErr()) {
        dos.ERROR_LOCK_COLLISION, dos.ERROR_LOCK_TIMEOUT => c.SQLITE_BUSY,
        dos.ERROR_ACTION_NOT_KNOWN, dos.ERROR_NOT_IMPLEMENTED => blk: {
            os.no_locks = true;
            break :blk c.SQLITE_OK;
        },
        else => c.SQLITE_IOERR_LOCK,
    };
}

fn unlockRange(os: *OsFile, offset: u64, length: u64) void {
    if (os.no_locks) return;
    _ = dosOf().UnLockRecord(os.handle, offset, length);
}

/// One of the five ranges `Held` names taken, unless the handle has it.
fn take(os: *OsFile, which: u8) c_int {
    if (os.held & which != 0) return c.SQLITE_OK;
    const answer = switch (which) {
        Held.pending_shared => lockRange(os, pending_byte, 1, false),
        Held.pending_exclusive => lockRange(os, pending_byte, 1, true),
        Held.reserved => lockRange(os, reserved_byte, 1, true),
        Held.shared_shared => lockRange(os, shared_first, shared_size, false),
        Held.shared_exclusive => lockRange(os, shared_first, shared_size, true),
        else => unreachable,
    };
    if (answer == c.SQLITE_OK) os.held |= which;
    return answer;
}

/// One of them given back, if the handle has it.
fn give(os: *OsFile, which: u8) void {
    if (os.held & which == 0) return;
    switch (which) {
        Held.pending_shared, Held.pending_exclusive => unlockRange(os, pending_byte, 1),
        Held.reserved => unlockRange(os, reserved_byte, 1),
        Held.shared_shared, Held.shared_exclusive => unlockRange(os, shared_first, shared_size),
        else => unreachable,
    }
    os.held &= ~which;
}

/// SQLite's lock raised to `level`, as its Unix layer raises it: SHARED
/// from none through a shared PENDING byte, which a writer waiting for
/// EXCLUSIVE holds; RESERVED by its byte; EXCLUSIVE by the PENDING byte,
/// which lets no new reader in, and then the SHARED range for this
/// handle alone, which waits for no reader: SQLITE_BUSY while there are
/// any, the lock left at PENDING.
fn lock(file: *c.File, level: c_int) callconv(.c) c_int {
    const os = osFile(file);
    if (os.level >= level) return c.SQLITE_OK;
    switch (level) {
        c.SQLITE_LOCK_SHARED => {
            const pending = take(os, Held.pending_shared);
            if (pending != c.SQLITE_OK) return pending;
            const shared = take(os, Held.shared_shared);
            give(os, Held.pending_shared);
            if (shared != c.SQLITE_OK) return shared;
        },
        c.SQLITE_LOCK_RESERVED => {
            const reserved = take(os, Held.reserved);
            if (reserved != c.SQLITE_OK) return reserved;
        },
        c.SQLITE_LOCK_EXCLUSIVE => {
            const pending = take(os, Held.pending_exclusive);
            if (pending != c.SQLITE_OK) return pending;
            os.level = c.SQLITE_LOCK_PENDING;
            // The range for this handle alone: its shared lock given up
            // first, so that the range is held once. No other handle can
            // take it meanwhile - an exclusive lock on it wants the
            // PENDING byte, which this one has.
            give(os, Held.shared_shared);
            const exclusive = take(os, Held.shared_exclusive);
            if (exclusive != c.SQLITE_OK) {
                _ = take(os, Held.shared_shared);
                return exclusive;
            }
        },
        else => return c.SQLITE_IOERR_LOCK,
    }
    os.level = level;
    return c.SQLITE_OK;
}

/// SQLite's lock lowered to SHARED or to none.
fn unlock(file: *c.File, level: c_int) callconv(.c) c_int {
    const os = osFile(file);
    if (os.level <= level) return c.SQLITE_OK;
    if (level == c.SQLITE_LOCK_SHARED) {
        if (os.held & Held.shared_exclusive != 0) {
            give(os, Held.shared_exclusive);
            // Nobody else can have taken the range for themselves: the
            // PENDING byte is still this handle's.
            if (take(os, Held.shared_shared) != c.SQLITE_OK) {
                os.level = c.SQLITE_LOCK_NONE;
                give(os, Held.pending_exclusive);
                give(os, Held.reserved);
                return c.SQLITE_IOERR_UNLOCK;
            }
        }
        give(os, Held.pending_exclusive);
        give(os, Held.reserved);
    } else {
        give(os, Held.shared_exclusive);
        give(os, Held.shared_shared);
        give(os, Held.pending_exclusive);
        give(os, Held.reserved);
    }
    os.level = level;
    return c.SQLITE_OK;
}

/// Whether any handle holds RESERVED or more.
fn checkReservedLock(file: *c.File, out: *c_int) callconv(.c) c_int {
    const os = osFile(file);
    if (os.level >= c.SQLITE_LOCK_RESERVED) {
        out.* = 1;
        return c.SQLITE_OK;
    }
    switch (lockRange(os, reserved_byte, 1, true)) {
        c.SQLITE_OK => {
            unlockRange(os, reserved_byte, 1);
            out.* = 0;
        },
        c.SQLITE_BUSY => out.* = 1,
        else => return c.SQLITE_IOERR_CHECKRESERVEDLOCK,
    }
    return c.SQLITE_OK;
}

fn fileControl(file: *c.File, op: c_int, arg: ?*anyopaque) callconv(.c) c_int {
    _ = file;
    _ = op;
    _ = arg;
    return c.SQLITE_NOTFOUND;
}

/// As SQLite's Unix layer says of a file it knows nothing more about.
fn sectorSize(file: *c.File) callconv(.c) c_int {
    _ = file;
    return 4096;
}

fn deviceCharacteristics(file: *c.File) callconv(.c) c_int {
    _ = file;
    return 0;
}

const io_methods: c.IoMethods = .{
    .version = 1,
    .close = &close,
    .read = &read,
    .write = &write,
    .truncate = &truncate,
    .sync = &sync,
    .file_size = &fileSize,
    .lock = &lock,
    .unlock = &unlock,
    .check_reserved_lock = &checkReservedLock,
    .file_control = &fileControl,
    .sector_size = &sectorSize,
    .device_characteristics = &deviceCharacteristics,
};

// --- the VFS's methods --------------------------------------------------------

/// How many temporary files have been named: part of the next one's name.
var temporaries = std.atomic.Value(u32).init(0);

/// A copy of `text` in a block of the VFS's.
fn copyName(text: [*:0]const u8) ?[*:0]u8 {
    const length = std.mem.len(text);
    const block: [*]u8 = @ptrCast(_base.the.sys_base.AllocVec(length + 1, exec.MEMF_ANY) orelse return null);
    @memcpy(block[0 .. length + 1], text[0 .. length + 1]);
    return @ptrCast(block);
}

/// Whether the file is there and its protection forbids writing to it.
fn writeProtected(dl: *DosBase, handle: *dos.FileHandle) bool {
    var fib: dos.FileInfoBlock = .{};
    if (!dl.ExamineFH(handle, &fib)) return false;
    return fib.protection & dos.FIBF_WRITE != 0;
}

fn readOnly(flags: c_int) c_int {
    return (flags & ~(c.SQLITE_OPEN_READWRITE | c.SQLITE_OPEN_CREATE)) | c.SQLITE_OPEN_READONLY;
}

fn open(vfs: *c.Vfs, given: ?[*:0]const u8, file: *c.File, flags: c_int, out_flags: ?*c_int) callconv(.c) c_int {
    _ = vfs;
    const os = osFile(file);
    os.* = .{ .file = .{ .methods = null } };
    const dl = dosOf();
    var temporary: [48:0]u8 = undefined;
    const file_name: [*:0]const u8 = given orelse blk: {
        const number = temporaries.fetchAdd(1, .monotonic);
        const task = @intFromPtr(_base.the.sys_base.FindTask(null));
        break :blk (std.fmt.bufPrintZ(&temporary, "T:sqlite-{x}-{d}.tmp", .{ @as(u32, @truncate(task >> 4)), number }) catch unreachable).ptr;
    };
    var answered = flags;
    const create = flags & c.SQLITE_OPEN_CREATE != 0;
    const read_only = flags & c.SQLITE_OPEN_READONLY != 0;
    if (create and flags & c.SQLITE_OPEN_EXCLUSIVE != 0) {
        if (dl.Lock(file_name, dos.SHARED_LOCK)) |there| {
            dl.UnLock(there);
            return c.SQLITE_CANTOPEN;
        }
    }
    const mode: i32 = if (given == null) dos.MODE_NEWFILE else if (create) dos.MODE_READWRITE else dos.MODE_OLDFILE;
    // A file there that may not be written is read, and SQLite told so,
    // as its Unix layer does with one.
    const handle = dl.Open(file_name, mode) orelse retry: {
        if (read_only or given == null) return c.SQLITE_CANTOPEN;
        switch (dl.IoErr()) {
            dos.ERROR_WRITE_PROTECTED, dos.ERROR_DISK_WRITE_PROTECTED => {},
            else => return c.SQLITE_CANTOPEN,
        }
        answered = readOnly(flags);
        break :retry dl.Open(file_name, dos.MODE_OLDFILE) orelse return c.SQLITE_CANTOPEN;
    };
    if (!read_only and given != null and writeProtected(dl, handle)) answered = readOnly(flags);
    if (flags & c.SQLITE_OPEN_DELETEONCLOSE != 0) {
        os.delete_name = copyName(file_name) orelse {
            _ = dl.Close(handle);
            _ = dl.DeleteFile(file_name);
            return c.SQLITE_NOMEM;
        };
    }
    os.handle = handle;
    os.position = 0;
    os.file.methods = &io_methods;
    if (out_flags) |out| out.* = answered;
    return c.SQLITE_OK;
}

fn delete(vfs: *c.Vfs, file_name: [*:0]const u8, sync_dir: c_int) callconv(.c) c_int {
    _ = vfs;
    _ = sync_dir;
    const dl = dosOf();
    if (dl.DeleteFile(file_name)) return c.SQLITE_OK;
    return if (dl.IoErr() == dos.ERROR_OBJECT_NOT_FOUND) c.SQLITE_IOERR_DELETE_NOENT else c.SQLITE_IOERR_DELETE;
}

/// Whether a file is there - a file only when it holds something, as
/// SQLite's Unix layer has it, so that an empty journal left behind is
/// none - and whether it may be written.
fn access(vfs: *c.Vfs, file_name: [*:0]const u8, flags: c_int, out: *c_int) callconv(.c) c_int {
    _ = vfs;
    const dl = dosOf();
    out.* = 0;
    const there = dl.Lock(file_name, dos.SHARED_LOCK) orelse return c.SQLITE_OK;
    defer dl.UnLock(there);
    var fib: dos.FileInfoBlock = .{};
    if (!dl.Examine(there, &fib)) return c.SQLITE_OK;
    const directory = fib.dir_entry_type > 0;
    out.* = switch (flags) {
        c.SQLITE_ACCESS_EXISTS => @intFromBool(directory or fib.size > 0),
        c.SQLITE_ACCESS_READWRITE => @intFromBool(fib.protection & (dos.FIBF_READ | dos.FIBF_WRITE) == 0),
        else => @intFromBool(fib.protection & dos.FIBF_READ == 0),
    };
    return c.SQLITE_OK;
}

/// A name made whole: one with a device as it is; one without, after the
/// name of the caller's current directory.
fn fullPathname(vfs: *c.Vfs, file_name: [*:0]const u8, size: c_int, out: [*]u8) callconv(.c) c_int {
    _ = vfs;
    const dl = dosOf();
    const room: usize = @intCast(size);
    const text = std.mem.span(file_name);
    if (std.mem.indexOfScalar(u8, text, ':') == null) {
        if (dl.Lock("", dos.SHARED_LOCK)) |here| {
            defer dl.UnLock(here);
            if (dl.NameFromLock(here, out, @intCast(room)) and dl.AddPart(@ptrCast(out), file_name, @intCast(room))) return c.SQLITE_OK;
        }
    }
    if (text.len + 1 > room) return c.SQLITE_CANTOPEN_FULLPATH;
    @memcpy(out[0 .. text.len + 1], file_name[0 .. text.len + 1]);
    return c.SQLITE_OK;
}

/// Bytes from the clock, the uptime and the task, mixed (SplitMix64):
/// what SQLite seeds its own generator with.
fn randomness(vfs: *c.Vfs, count: c_int, out: [*]u8) callconv(.c) c_int {
    _ = vfs;
    const sys = _base.the.sys_base;
    var stamp: dos.DateStamp = .{};
    _ = dosOf().DateStamp(&stamp);
    var state: u64 = sys.UptimeUs() ^ @intFromPtr(sys.FindTask(null)) ^
        (@as(u64, @bitCast(@as(i64, stamp.days))) << 40) ^ (@as(u64, @bitCast(@as(i64, stamp.minute))) << 20) ^ @as(u64, @bitCast(@as(i64, stamp.tick)));
    const length: usize = @intCast(@max(count, 0));
    var i: usize = 0;
    while (i < length) {
        state +%= 0x9E37_79B9_7F4A_7C15;
        var z = state;
        z = (z ^ (z >> 30)) *% 0xBF58_476D_1CE4_E5B9;
        z = (z ^ (z >> 27)) *% 0x94D0_49BB_1331_11EB;
        z ^= z >> 31;
        const bytes = std.mem.asBytes(&z);
        const n = @min(bytes.len, length - i);
        @memcpy(out[i .. i + n], bytes[0..n]);
        i += n;
    }
    return count;
}

/// At least `microseconds`, in dos's ticks of 20 ms.
fn sleep(vfs: *c.Vfs, microseconds: c_int) callconv(.c) c_int {
    _ = vfs;
    if (microseconds <= 0) return 0;
    const ticks: u32 = @intCast(@divTrunc(microseconds + 19_999, 20_000));
    dosOf().Delay(ticks);
    return @intCast(@as(i64, ticks) * 20_000);
}

/// Milliseconds since noon on 24 November 4714 BC, UTC - the Julian day
/// in milliseconds, as SQLite counts time - from dos's clock, which
/// keeps local time, with utility.library's zone taken off.
fn currentTimeInt64(vfs: *c.Vfs, out: *i64) callconv(.c) c_int {
    _ = vfs;
    var stamp: dos.DateStamp = .{};
    _ = dosOf().DateStamp(&stamp);
    var nanoseconds: u32 = 0;
    const seconds = _base.the.utility.DateToUtc(&stamp, &nanoseconds);
    const unix_epoch_julian_ms: i64 = 210_866_760_000_000;
    out.* = unix_epoch_julian_ms + seconds * 1000 + nanoseconds / 1_000_000;
    return c.SQLITE_OK;
}

fn currentTime(vfs: *c.Vfs, out: *f64) callconv(.c) c_int {
    var ms: i64 = 0;
    _ = currentTimeInt64(vfs, &ms);
    out.* = @as(f64, @floatFromInt(ms)) / 86_400_000.0;
    return c.SQLITE_OK;
}

fn getLastError(vfs: *c.Vfs, size: c_int, out: [*]u8) callconv(.c) c_int {
    _ = vfs;
    _ = size;
    _ = out;
    return 0;
}

var vfs_poweros: c.Vfs = .{
    .version = 2,
    .os_file_size = @sizeOf(OsFile),
    .max_pathname = max_pathname,
    .name = name,
    .open = &open,
    .delete = &delete,
    .access = &access,
    .full_pathname = &fullPathname,
    .randomness = &randomness,
    .sleep = &sleep,
    .current_time = &currentTime,
    .get_last_error = &getLastError,
    .current_time_int64 = &currentTimeInt64,
};

/// What `sqlite3_initialize` calls of a system it does not know: the VFS
/// registered as the one there is.
export fn sqlite3_os_init() callconv(.c) c_int {
    return c.sqlite3_vfs_register(&vfs_poweros, 1);
}

/// What `sqlite3_shutdown` calls: nothing to give back.
export fn sqlite3_os_end() callconv(.c) c_int {
    return c.SQLITE_OK;
}
