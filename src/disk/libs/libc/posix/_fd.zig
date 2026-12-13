// SPDX-License-Identifier: MIT
//! Descriptors: the small numbers POSIX's calls name an open file by,
//! and the table of them each opener has in its base.
//!
//! **A descriptor is a number, a description is what is open.** The
//! table (`Posix.first`, on the heap once it has grown past 16) holds for
//! each number a pointer to a `Description` and the descriptor's own
//! flag (FD_CLOEXEC). `dup`, `dup2` and F_DUPFD make a second number for
//! the same description, which counts its numbers and is closed with
//! the last. A description is one of three things: a file - a handle of
//! dos's -, a directory - a lock of dos's, which `open` makes of one and
//! `dirfd` of a `DIR` -, or a socket of bsdsocket.library's (1.3). The
//! calls that take a descriptor look it up with `get` and switch on its
//! kind.
//!
//! **0, 1 and 2 are the process's `Input()`, `Output()` and
//! `ErrorOutput()`**, the handles `stdin`, `stdout` and `stderr` are
//! streams on. Their three descriptions are in the base and close
//! nothing: the handles are the process's.
//!
//! **A descriptor and a stream on one handle share dos's buffer.** A
//! stream reads and writes with dos's buffered calls (`FRead`,
//! `FWrite`), a descriptor with its unbuffered ones (`Read`, `Write`,
//! `Seek`), and dos keeps the two in step on one handle: `Read` gives
//! what was read ahead first, `Write` and `Seek` write the waiting
//! bytes out and give the bytes read ahead back before they act. So
//! `write(1, ...)` after `printf` comes out after it, and `read(0, ...)`
//! after `fgets` goes on where that stopped. What a stream alone knows
//! - the bytes `ungetc` pushed back, its end and error marks - a
//! descriptor does not see.
//!
//! **Standard stream n follows descriptor n.** When 0, 1 or 2 is
//! closed, its stream is written out and has no handle from then on;
//! when `dup2` or the next `open` puts another file there, the stream
//! reads or writes that file (`streamLeaves`, `streamTakes`). That is
//! how a program sends its `printf` to a file: `dup2(file, 1)`.
//!
//! **Who closes a handle.** `open`'s handle is its description's, and
//! closed with the last descriptor. `fileno` of a stream `fopen` made
//! gives a descriptor that borrows the stream's handle: `fclose` closes
//! the handle, and every descriptor on it goes with it
//! (`streamCloses`). `fdopen` makes a stream that borrows the
//! description's handle and remembers the descriptor (`StreamLink`):
//! `fclose` writes it out and closes that one descriptor, and the
//! handle goes when the description's last descriptor does. A stream
//! whose descriptor was closed under it has no handle any more, and
//! every call on it fails.
//!
//! **Past the end.** dos's `Seek` refuses a place past a file's end.
//! POSIX lets a descriptor stand there, and has the next write fill
//! the gap with zeros: `Description.beyond` is that place, `settle`
//! grows the file to it (`SetFileSize`) before a write.
//!
//! **Deleted while open.** dos does not delete a file somebody has
//! open. `unlink` of a file one of the opener's own descriptors has
//! open marks its descriptions instead (`doom`): the file is deleted
//! when the last of them is closed, by the name it has in its directory
//! (`inDirectory`).

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _heap = @import("../memory/_heap.zig");
const _stream = @import("../stdio/_stream.zig");
const _record = @import("_record.zig");
const _dir = @import("_dir.zig");
const _socket = @import("../socket/_socket.zig");

/// What a description is.
pub const Kind = enum(u8) {
    /// Not open: a description of the base's that was closed.
    gone,
    /// A handle of dos's.
    file,
    /// A lock of dos's on a directory.
    directory,
    /// A socket of bsdsocket.library's.
    socket,
};

/// What is open, behind one descriptor or several.
pub const Description = extern struct {
    /// How many descriptors name it.
    refs: u32 = 0,
    kind: Kind = .gone,
    /// The handle, the lock or the socket is closed with the last
    /// descriptor. Not so for the process's own three handles, a
    /// stream's handle (`fileno`) and a `DIR`'s lock (`dirfd`).
    owned: bool = false,
    /// A file whose handle is a console.
    console: bool = false,
    /// One of the base's three: not on the heap.
    fixed: bool = false,
    /// O_RDONLY, O_WRONLY or O_RDWR, and O_APPEND, O_NONBLOCK, O_SYNC,
    /// O_DSYNC: what F_GETFL answers.
    status: c_int = 0,
    handle: ?*dos.FileHandle = null,
    lock: ?*dos.FileLock = null,
    socket: i32 = -1,
    /// A place past the file's end the descriptor stands at, or -1.
    beyond: i64 = -1,
    /// A file that is to be deleted at the last close: its name in its
    /// directory, and a lock on that directory.
    doomed: ?[*:0]u8 = null,
    doomed_in: ?*dos.FileLock = null,
    /// `st_dev` and `st_ino`, once they were asked for; 0 until then.
    dev: u64 = 0,
    ino: u64 = 0,
    /// The record locks the opener holds on this file, when a lock call
    /// was made through this description: `_record.File`.
    records: ?*anyopaque = null,
};

/// A descriptor: what is open under the number, and the number's own
/// flag.
pub const Entry = extern struct {
    description: ?*Description = null,
    /// FD_CLOEXEC or 0.
    flags: c_int = 0,
};

/// A stream `fdopen` made, and the descriptor it was made of.
pub const StreamLink = extern struct {
    next: ?*StreamLink = null,
    stream: *_stream.Stream,
    fd: c_int,
};

/// How many descriptors the base holds before the table goes to the
/// heap.
pub const first_count = 16;

/// What a base holds of POSIX's files.
pub const Posix = extern struct {
    /// The table once it has grown; null while it is `first`.
    entries: ?[*]Entry = null,
    capacity: u32 = first_count,
    first: [first_count]Entry = @splat(.{}),
    /// The descriptions of 0, 1 and 2 as the process starts with them.
    standard: [3]Description = @splat(.{}),
    /// The streams `fdopen` made.
    links: ?*StreamLink = null,
    /// `umask`'s bits.
    mask: libc.mode_t = 0o022,
    /// Paths are POSIX's (`_path.zig`).
    posix_paths: bool = false,
    /// `chdir` changed the process's current directory: `start_dir` is
    /// the lock it had, put back when the library is closed.
    moved: bool = false,
    start_dir: ?*dos.FileLock = null,
    /// The files record locks are held on: `_record.File`s.
    records: ?*anyopaque = null,
    /// The directories `opendir` has open: `_dir.Dir`s.
    dirs: ?*anyopaque = null,
    /// What `getpwuid` answers, once it was asked.
    user: ?*anyopaque = null,
    /// utility.library, once a date was converted (`_stat.zig`).
    utility: ?*sdk.interface.utility.UtilityBase = null,
    /// `mkstemp`'s sequence.
    names: u64 = 0,
    /// bsdsocket.library, once a socket call needed it:
    /// `socket/_socket.zig`'s.
    sockets: _socket.Sockets = .{},
};

/// The opener's table.
pub fn entriesOf(base: *LibCBase) []Entry {
    const p = &base.posix;
    const start: [*]Entry = if (p.entries) |grown| grown else &p.first;
    return start[0..p.capacity];
}

/// 0, 1 and 2 made of the handles the standard streams have: called
/// when the library is opened, after the streams are made. A stream
/// without a handle leaves its number free.
pub fn openStandard(base: *LibCBase) void {
    const p = &base.posix;
    for (&p.standard, &base.streams.standard, 0..) |*description, *stream, n| {
        const handle = stream.handle orelse continue;
        const console = stream.flags & _stream.F_CONSOLE != 0;
        description.* = .{
            .refs = 1,
            .kind = .file,
            .fixed = true,
            .console = console,
            .handle = handle,
            .status = if (console) libc.O_RDWR else if (n == 0) libc.O_RDONLY else libc.O_WRONLY,
        };
        p.first[n] = .{ .description = description };
    }
}

/// Everything POSIX's calls left open given back: the library is being
/// closed. Called before the streams are closed, so every handle is
/// still there: a stream on a handle that goes now lets go of it first.
pub fn closeAll(base: *LibCBase) void {
    const p = &base.posix;
    var link = p.links;
    while (link) |one| : (link = one.next) {
        if (one.stream.handle) |handle| _ = base.dos.Flush(handle);
        one.stream.handle = null;
    }
    for (&base.streams.standard) |*stream| {
        const handle = stream.handle orelse continue;
        if (ownedBy(base, handle)) _ = _stream.closeStandard(base, stream);
    }
    // A file `freopen` put under a standard stream is closed with the
    // stream: another standard stream that followed a number onto it
    // is written out and lets go before that.
    for (&base.streams.standard, 0..) |*stream, n| {
        const handle = stream.handle orelse continue;
        if (stream.flags & _stream.F_OWNED != 0) borrowersGo(base, handle, n);
    }
    for (entriesOf(base)) |*entry| {
        const description = entry.description orelse continue;
        if (description.kind == .file) _record.closing(base, description);
        entry.* = .{};
        _ = release(base, description);
    }
    _dir.closeAll(base);
    _socket.closeAll(base);
    if (p.moved) base.dos.UnLock(base.dos.CurrentDir(p.start_dir));
    p.moved = false;
    if (p.utility) |utility| base.sys_base.CloseLibrary(utility.lib());
    p.utility = null;
}

/// Whether a description that closes its handle has `handle`.
fn ownedBy(base: *LibCBase, handle: *dos.FileHandle) bool {
    for (entriesOf(base)) |entry| {
        const description = entry.description orelse continue;
        if (description.kind == .file and description.owned and description.handle == handle) return true;
    }
    return false;
}

/// What is open under `fd`. Null with errno EBADF for a number that
/// names nothing.
pub fn get(base: *LibCBase, fd: c_int) ?*Description {
    const entries = entriesOf(base);
    if (fd >= 0 and @as(usize, @intCast(fd)) < entries.len) {
        if (entries[@intCast(fd)].description) |description| return description;
    }
    _errno.set(base, libc.EBADF);
    return null;
}

/// The file a descriptor names, for a call that only a file can
/// answer. Null with errno EBADF for no descriptor, EISDIR for a
/// directory and `socket_error` for a socket.
pub fn fileOf(base: *LibCBase, fd: c_int, socket_error: c_int) ?*Description {
    const description = get(base, fd) orelse return null;
    switch (description.kind) {
        .file => if (description.handle != null) return description,
        .directory => {
            _errno.set(base, libc.EISDIR);
            return null;
        },
        .socket => {
            _errno.set(base, socket_error);
            return null;
        },
        .gone => {},
    }
    _errno.set(base, libc.EBADF);
    return null;
}

/// Whether a description may be read, and written.
pub fn readable(description: *const Description) bool {
    return description.status & libc.O_ACCMODE != libc.O_WRONLY;
}
pub fn writable(description: *const Description) bool {
    return description.status & libc.O_ACCMODE != libc.O_RDONLY;
}

/// A description on the heap, named by no descriptor yet. Null with
/// errno ENOMEM.
pub fn describe(base: *LibCBase, what: Description) ?*Description {
    const block = _heap.alloc(base, @sizeOf(Description)) orelse {
        _errno.set(base, libc.ENOMEM);
        return null;
    };
    const description: *Description = @ptrCast(@alignCast(block));
    description.* = what;
    description.refs = 0;
    description.fixed = false;
    return description;
}

/// The table made to hold number `fd`. False with errno EBADF for a
/// number no table holds, EMFILE when there is no memory for it.
pub fn reserve(base: *LibCBase, fd: c_int) bool {
    const p = &base.posix;
    if (fd < 0 or fd >= libc.OPEN_MAX) {
        _errno.set(base, libc.EBADF);
        return false;
    }
    const want: u32 = @intCast(fd);
    if (want < p.capacity) return true;
    var capacity = p.capacity;
    while (capacity <= want) capacity *= 2;
    const block = _heap.alloc(base, @as(usize, capacity) * @sizeOf(Entry)) orelse {
        _errno.set(base, libc.EMFILE);
        return false;
    };
    const grown: [*]Entry = @ptrCast(@alignCast(block));
    const entries = entriesOf(base);
    @memcpy(grown[0..entries.len], entries);
    for (grown[entries.len..capacity]) |*entry| entry.* = .{};
    if (p.entries) |old| _heap.release(base, @ptrCast(old));
    p.entries = grown;
    p.capacity = capacity;
    return true;
}

/// A description put under the lowest free number from `from` on, the
/// number's flag `flags`. Null, the description as it was, with errno
/// EINVAL for a `from` no table holds and EMFILE when every number is
/// taken.
pub fn attach(base: *LibCBase, description: *Description, from: c_int, flags: c_int) ?c_int {
    if (from < 0 or from >= libc.OPEN_MAX) {
        _errno.set(base, libc.EINVAL);
        return null;
    }
    var at: usize = @intCast(from);
    while (true) : (at += 1) {
        if (at >= libc.OPEN_MAX) {
            _errno.set(base, libc.EMFILE);
            return null;
        }
        if (!reserve(base, @intCast(at))) {
            _errno.set(base, libc.EMFILE);
            return null;
        }
        if (entriesOf(base)[at].description == null) break;
    }
    put(base, @intCast(at), description, flags);
    return @intCast(at);
}

/// A description put under `fd`, which is free and in the table.
pub fn put(base: *LibCBase, fd: c_int, description: *Description, flags: c_int) void {
    entriesOf(base)[@intCast(fd)] = .{ .description = description, .flags = flags };
    description.refs += 1;
    if (fd < 3) streamTakes(base, @intCast(fd));
}

/// A new description under the lowest free number: what `open` and its
/// like end with. -1 with errno when there is no memory or no number;
/// the caller still has what it opened then.
pub fn open(base: *LibCBase, what: Description, flags: c_int) c_int {
    const description = describe(base, what) orelse return -1;
    return attach(base, description, 0, flags) orelse {
        _heap.release(base, @ptrCast(description));
        return -1;
    };
}

/// A descriptor closed: its number free, and what was open under it
/// closed when that was its last number. False with errno EBADF for a
/// number that names nothing, or what dos's `Close` failed with.
pub fn close(base: *LibCBase, fd: c_int) bool {
    const description = get(base, fd) orelse return false;
    if (description.kind == .file) _record.closing(base, description);
    if (fd < 3) streamLeaves(base, @intCast(fd));
    entriesOf(base)[@intCast(fd)] = .{};
    return release(base, description);
}

/// One number less for a description; with the last, what it has open
/// is closed. False with errno when the closing failed.
fn release(base: *LibCBase, description: *Description) bool {
    description.refs -= 1;
    if (description.refs != 0) return true;
    var closed = true;
    switch (description.kind) {
        .file => if (description.owned) {
            if (description.handle) |handle| {
                letGo(base, handle);
                if (!base.dos.Close(handle)) {
                    _errno.set(base, _stream.dosError(base));
                    closed = false;
                }
            }
            if (description.doomed) |name| {
                _ = inDirectory(base, description.doomed_in, name, 0, .delete);
                base.dos.UnLock(description.doomed_in);
                _heap.release(base, @ptrCast(name));
            }
        },
        .directory => if (description.owned) base.dos.UnLock(description.lock),
        .socket => closed = _socket.closeSocket(base, description.socket),
        .gone => {},
    }
    if (description.fixed) {
        description.* = .{};
    } else {
        _heap.release(base, @ptrCast(description));
    }
    return closed;
}

/// The streams `fdopen` made on a handle that is about to be closed
/// let go of it, their bytes written out first.
fn letGo(base: *LibCBase, handle: *dos.FileHandle) void {
    var link = base.posix.links;
    while (link) |one| : (link = one.next) {
        if (one.stream.handle != handle) continue;
        _ = base.dos.Flush(handle);
        one.stream.handle = null;
    }
}

/// A stream is about to close a handle that is its own to close - one
/// `fopen` made, or `freopen` put under a standard stream: nothing may
/// be left on it. Every number that borrowed the handle (`fileno`,
/// `streamReopened`, and what `dup` made of those) is closed, but for
/// number `but`, which the caller closes itself; a standard stream that
/// followed such a number is written out and has no handle from now
/// on, and so has every stream `fdopen` made on one.
fn borrowersGo(base: *LibCBase, handle: *dos.FileHandle, but: ?usize) void {
    for (entriesOf(base), 0..) |*entry, fd| {
        const description = entry.description orelse continue;
        if (description.kind != .file or description.owned or description.fixed or description.handle != handle) continue;
        if (but != null and but.? == fd) continue;
        _record.closing(base, description);
        if (fd < 3) streamLeaves(base, fd);
        entry.* = .{};
        description.refs -= 1;
        if (description.refs == 0) _heap.release(base, @ptrCast(description));
    }
    letGo(base, handle);
}

/// Before descriptor `n` (0, 1 or 2) is closed or given another file:
/// its standard stream, when it is on the descriptor's handle, is
/// written out and has no handle from now on. errno stays as it is.
fn streamLeaves(base: *LibCBase, n: usize) void {
    const stream = &base.streams.standard[n];
    const handle = stream.handle orelse return;
    const description = entriesOf(base)[n].description orelse return;
    if (description.kind != .file or description.handle != handle) return;
    const kept = base.errno_value;
    // The stream's own file (`freopen`) is closed with it.
    if (stream.flags & _stream.F_OWNED != 0) borrowersGo(base, handle, n);
    _ = _stream.closeStandard(base, stream);
    base.errno_value = kept;
}

/// After a file was put under descriptor `n` (0, 1 or 2): its standard
/// stream, when it has no handle, reads or writes that file from now
/// on.
fn streamTakes(base: *LibCBase, n: usize) void {
    const stream = &base.streams.standard[n];
    if (stream.handle != null) return;
    const description = entriesOf(base)[n].description orelse return;
    if (description.kind != .file) return;
    stream.handle = description.handle;
    stream.pushed_count = 0;
    stream.flags &= _stream.F_READ | _stream.F_WRITE | _stream.F_STANDARD | _stream.F_UNBUFFERED;
    if (description.console) stream.flags |= _stream.F_CONSOLE;
}

/// Whether `stream` is one `fopen` or `fdopen` made and has not closed.
fn isOpened(base: *LibCBase, stream: *const _stream.Stream) bool {
    var next = base.streams.opened;
    while (next) |one| : (next = one.next) {
        if (one == stream) return true;
    }
    return false;
}

/// What `fclose` does of a stream's descriptors, before it closes the
/// stream itself. Null when the stream is still `fclose`'s to close;
/// otherwise the closing is done, and the answer is whether it went
/// well (errno says why not).
/// - A standard stream on its own number's handle: the stream is
///   written out and has no handle, and the number is closed.
/// - A stream `fdopen` made: it is written out, lets go of the handle
///   and is freed, and the descriptor it was made of is closed - which
///   closes the handle when that was its last.
/// - A stream `fopen` made: every descriptor `fileno` made on its
///   handle is closed, since the handle goes with the stream; null.
/// A pointer that is no stream of the opener's is left alone: null.
pub fn streamCloses(base: *LibCBase, stream: *_stream.Stream) ?bool {
    if (_stream.isStandard(base, stream)) {
        const handle = stream.handle orelse return null;
        const n = (@intFromPtr(stream) - @intFromPtr(&base.streams.standard)) / @sizeOf(_stream.Stream);
        const entry = &entriesOf(base)[n];
        const description = entry.description orelse return null;
        if (description.kind != .file or description.handle != handle) return null;
        // The locks first, and whatever else is on a file that is the
        // stream's own (`freopen`): the handle may go with the stream.
        _record.closing(base, description);
        if (stream.flags & _stream.F_OWNED != 0) borrowersGo(base, handle, n);
        const written = _stream.closeStandard(base, stream);
        entry.* = .{};
        return release(base, description) and written;
    }
    if (!isOpened(base, stream)) return null;
    const handle = stream.handle orelse {
        _ = unlinked(base, stream);
        return null;
    };
    if (unlinked(base, stream)) |fd| {
        var written = true;
        if (stream.flags & _stream.F_WRITE != 0 and !base.dos.Flush(handle)) {
            _errno.set(base, _stream.dosError(base));
            written = false;
        }
        stream.handle = null;
        _ = _stream.closeOpened(base, stream);
        const entries = entriesOf(base);
        if (fd >= 0 and @as(usize, @intCast(fd)) < entries.len) {
            if (entries[@intCast(fd)].description) |description| {
                if (description.kind == .file and description.handle == handle) return close(base, fd) and written;
            }
        }
        return written;
    }
    borrowersGo(base, handle, null);
    return null;
}

/// What `freopen` does of a stream's descriptors before it closes the
/// stream's file and opens another under the same `FILE`.
/// - A stream `fdopen` made: it is written out and lets go of the
///   handle, and the descriptor it was made of is closed - which closes
///   the handle when that was its last. The stream has no handle after.
/// - A stream `fopen` made: every descriptor `fileno` made on its handle
///   is closed, since the handle goes with the file.
/// - A standard stream on a file an earlier `freopen` put under it: its
///   number, which borrowed that handle, is closed. On the process's own
///   handle, or on a file `dup2` put under the number, the number stays
///   what it is until `streamReopened`.
/// errno stays as it is.
pub fn streamReopens(base: *LibCBase, stream: *_stream.Stream) void {
    const kept = base.errno_value;
    defer base.errno_value = kept;
    const handle = stream.handle orelse {
        _ = unlinked(base, stream);
        return;
    };
    if (_stream.isStandard(base, stream)) {
        const n = (@intFromPtr(stream) - @intFromPtr(&base.streams.standard)) / @sizeOf(_stream.Stream);
        if (stream.flags & _stream.F_OWNED != 0) borrowersGo(base, handle, n);
        const entry = &entriesOf(base)[n];
        const description = entry.description orelse return;
        if (description.kind != .file or description.handle != handle or description.owned or description.fixed) return;
        _record.closing(base, description);
        entry.* = .{};
        _ = release(base, description);
        return;
    }
    if (unlinked(base, stream)) |fd| {
        if (stream.flags & _stream.F_WRITE != 0) _ = base.dos.Flush(handle);
        stream.handle = null;
        const entries = entriesOf(base);
        if (fd >= 0 and @as(usize, @intCast(fd)) < entries.len) {
            if (entries[@intCast(fd)].description) |description| {
                if (description.kind == .file and description.handle == handle) _ = close(base, fd);
            }
        }
        return;
    }
    borrowersGo(base, handle, null);
}

/// After `freopen` put a file under a standard stream: the stream's
/// number names that file from now on, on the stream's handle, which
/// stays the stream's to close - so `write(1, ...)` goes where `printf`
/// goes. What the number named before is closed as `close` closes it,
/// but for the stream, which has its new file already. Without memory
/// for it the number is closed and stays so. errno stays as it is.
pub fn streamReopened(base: *LibCBase, stream: *_stream.Stream) void {
    if (!_stream.isStandard(base, stream)) return;
    const handle = stream.handle orelse return;
    const kept = base.errno_value;
    defer base.errno_value = kept;
    const n = (@intFromPtr(stream) - @intFromPtr(&base.streams.standard)) / @sizeOf(_stream.Stream);
    const entry = &entriesOf(base)[n];
    if (entry.description) |old| {
        if (old.kind == .file and old.handle == handle) return;
        if (old.kind == .file) _record.closing(base, old);
        entry.* = .{};
        _ = release(base, old);
    }
    var status: c_int = libc.O_RDWR;
    if (stream.flags & _stream.F_WRITE == 0) status = libc.O_RDONLY;
    if (stream.flags & _stream.F_READ == 0) status = libc.O_WRONLY;
    if (stream.flags & _stream.F_APPEND != 0) status |= libc.O_APPEND;
    const description = describe(base, .{
        .kind = .file,
        .handle = handle,
        .console = stream.flags & _stream.F_CONSOLE != 0,
        .status = status,
    }) orelse return;
    put(base, @intCast(n), description, 0);
}

/// A stream's `StreamLink` taken off the list and freed: the descriptor
/// it names, or null for a stream `fdopen` did not make.
fn unlinked(base: *LibCBase, stream: *const _stream.Stream) ?c_int {
    var link: *?*StreamLink = &base.posix.links;
    while (link.*) |one| : (link = &one.next) {
        if (one.stream != stream) continue;
        const fd = one.fd;
        link.* = one.next;
        _heap.release(base, @ptrCast(one));
        return fd;
    }
    return null;
}

/// The descriptor of a stream (`fileno`): the stream's own number for a
/// standard stream on its descriptor's handle, the descriptor that has
/// the stream's handle already, or a new one that borrows it. -1 with
/// errno EBADF for a stream without a handle, EMFILE or ENOMEM.
pub fn ofStream(base: *LibCBase, stream: *_stream.Stream) c_int {
    const handle = stream.handle orelse {
        _errno.set(base, libc.EBADF);
        return -1;
    };
    for (entriesOf(base), 0..) |entry, fd| {
        const description = entry.description orelse continue;
        if (description.kind == .file and description.handle == handle) {
            // Output() and ErrorOutput() may be one handle: each stream
            // has its own number.
            if (fd < 3 and &base.streams.standard[fd] != stream and _stream.isStandard(base, stream)) continue;
            return @intCast(fd);
        }
    }
    var status: c_int = libc.O_RDWR;
    if (stream.flags & _stream.F_WRITE == 0) status = libc.O_RDONLY;
    if (stream.flags & _stream.F_READ == 0) status = libc.O_WRONLY;
    if (stream.flags & _stream.F_APPEND != 0) status |= libc.O_APPEND;
    return open(base, .{
        .kind = .file,
        .handle = handle,
        .console = stream.flags & _stream.F_CONSOLE != 0,
        .status = status,
    }, 0);
}

/// A stream `fdopen` made is remembered with its descriptor. False
/// with errno ENOMEM.
pub fn remember(base: *LibCBase, stream: *_stream.Stream, fd: c_int) bool {
    const block = _heap.alloc(base, @sizeOf(StreamLink)) orelse {
        _errno.set(base, libc.ENOMEM);
        return false;
    };
    const one: *StreamLink = @ptrCast(@alignCast(block));
    one.* = .{ .next = base.posix.links, .stream = stream, .fd = fd };
    base.posix.links = one;
    return true;
}

/// The errno value for a `Seek` or `SetFileSize` that failed just now.
fn placeError(base: *LibCBase) c_int {
    return switch (base.dos.IoErr()) {
        dos.ERROR_ACTION_NOT_KNOWN => libc.ESPIPE,
        dos.ERROR_SEEK_ERROR => libc.EINVAL,
        else => _stream.dosError(base),
    };
}

/// Where a file's descriptor stands, in bytes from the file's start.
/// -1 with errno ESPIPE for a console or a handler that knows no
/// places.
pub fn position(base: *LibCBase, description: *Description) i64 {
    if (description.console) {
        _errno.set(base, libc.ESPIPE);
        return -1;
    }
    if (description.beyond >= 0) return description.beyond;
    const at = base.dos.Seek(description.handle, 0, dos.OFFSET_CURRENT);
    if (at < 0) _errno.set(base, placeError(base));
    return at;
}

/// How long a file is. The descriptor stands at the file's end
/// afterwards: the caller moves it where it belongs. -1 with errno.
pub fn length(base: *LibCBase, description: *Description) i64 {
    if (description.console) {
        _errno.set(base, libc.ESPIPE);
        return -1;
    }
    description.beyond = -1;
    if (base.dos.Seek(description.handle, 0, dos.OFFSET_END) >= 0) {
        const size = base.dos.Seek(description.handle, 0, dos.OFFSET_CURRENT);
        if (size >= 0) return size;
    }
    _errno.set(base, placeError(base));
    return -1;
}

/// A file's descriptor moved to `target` bytes from the file's start,
/// which may be past its end. False with errno EINVAL for a place
/// before the start, ESPIPE where there are no places.
pub fn moveTo(base: *LibCBase, description: *Description, target: i64) bool {
    if (description.console) {
        _errno.set(base, libc.ESPIPE);
        return false;
    }
    if (target < 0) {
        _errno.set(base, libc.EINVAL);
        return false;
    }
    if (base.dos.Seek(description.handle, target, dos.OFFSET_BEGINNING) >= 0) {
        description.beyond = -1;
        return true;
    }
    if (base.dos.IoErr() != dos.ERROR_SEEK_ERROR) {
        _errno.set(base, placeError(base));
        return false;
    }
    // dos has no place past the end: the descriptor remembers it.
    const size = length(base, description);
    if (size < 0) return false;
    if (target < size) {
        _errno.set(base, libc.EINVAL);
        return false;
    }
    description.beyond = target;
    return true;
}

/// Before a write: a descriptor that stands past its file's end has
/// the file grown to there, the gap zeros, and stands at the new end.
/// False with errno when the file cannot be grown.
pub fn settle(base: *LibCBase, description: *Description) bool {
    if (description.beyond < 0) return true;
    const target = description.beyond;
    if (base.dos.SetFileSize(description.handle, target, dos.OFFSET_BEGINNING) < 0 or
        base.dos.Seek(description.handle, target, dos.OFFSET_BEGINNING) < 0)
    {
        const code = base.dos.IoErr();
        _errno.set(base, if (code == dos.ERROR_ACTION_NOT_KNOWN or code == dos.ERROR_SEEK_ERROR) libc.EFBIG else _stream.dosError(base));
        return false;
    }
    description.beyond = -1;
    return true;
}

/// What `inDirectory` does of a name.
pub const ByName = enum { delete, protect, own };

/// A call of dos's that takes a name, made of the name `name` has in
/// the directory `directory` is a lock on: the process's current
/// directory is that one for the length of the call. An open file is
/// reached so whatever became of the path it was opened by - dos
/// deletes, protects and sets an owner by name alone. `bits` is the
/// protection for `.protect` and the owner for `.own`. False with IoErr() saying why; false from a task that is
/// no process, which has no current directory.
pub fn inDirectory(base: *LibCBase, directory: ?*dos.FileLock, name: [*:0]const u8, bits: u32, what: ByName) bool {
    if (base.task.node.type != .process) return false;
    const before = base.dos.CurrentDir(directory);
    const done = switch (what) {
        .delete => base.dos.DeleteFile(name),
        .protect => base.dos.SetProtection(name, bits),
        .own => base.dos.SetOwner(name, bits),
    };
    _ = base.dos.CurrentDir(before);
    return done;
}

/// `unlink` of a file that is open: every description of the opener's
/// own that has the file `name` open is marked, and the file deleted
/// when the last of them is closed. False when none has it open, or
/// there is no memory for its name.
pub fn doom(base: *LibCBase, name: [*:0]const u8) bool {
    if (base.task.node.type != .process) return false;
    const lock = base.dos.Lock(name, dos.SHARED_LOCK) orelse return false;
    defer base.dos.UnLock(lock);
    var fib: dos.FileInfoBlock = .{};
    if (!base.dos.Examine(lock, &fib)) return false;
    const text = std.mem.sliceTo(&fib.file_name, 0);
    var marked = false;
    for (entriesOf(base)) |entry| {
        const description = entry.description orelse continue;
        if (description.kind != .file or !description.owned or description.doomed != null) continue;
        const other = base.dos.DupLockFromFH(description.handle) orelse continue;
        const same = base.dos.SameLock(lock, other) == dos.LOCK_SAME;
        base.dos.UnLock(other);
        if (!same) continue;
        const directory = base.dos.ParentOfFH(description.handle) orelse continue;
        const block = _heap.alloc(base, text.len + 1) orelse {
            base.dos.UnLock(directory);
            continue;
        };
        @memcpy(block[0..text.len], text);
        block[text.len] = 0;
        description.doomed = @ptrCast(block);
        description.doomed_in = directory;
        marked = true;
    }
    return marked;
}
