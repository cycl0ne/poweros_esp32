// SPDX-License-Identifier: MIT
//! What `open`, `creat` and `mkstemp` share: a path opened by O_* flags
//! as a descriptor.
//!
//! **dos's three ways and POSIX's flags.** dos opens a file that is
//! there (MODE_OLDFILE), a file that is there or a new one
//! (MODE_READWRITE), or a new one in place of what was there
//! (MODE_NEWFILE) - and the last is the opener's alone until it is
//! closed, which no descriptor of POSIX's is. So a descriptor never
//! uses it: O_CREAT is MODE_READWRITE, O_TRUNC cuts the open file to
//! nothing (`SetFileSize`), and O_EXCL looks first whether the name is
//! taken. Every file a descriptor has open is shared: it can be opened
//! again, and looked at with `stat`. `fopen`'s "w" opens a file on a
//! file system the same way.
//!
//! **Protection.** dos's handlers look at a file's protection bits when
//! they like: one at every read and write, another never. `open` looks
//! itself at a file that was there (`ExamineFH`) and refuses with
//! EACCES the way of opening its bits forbid.
//!
//! A directory cannot be opened as a file; `open` for reading alone
//! makes a descriptor of a lock on it, for `fstat`, `fsync`, `fchdir`
//! and `close`.

const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _stream = @import("../stdio/_stream.zig");
const _fd = @import("_fd.zig");
const _path = @import("_path.zig");
const _stat = @import("_stat.zig");

/// The flags a description keeps, which F_GETFL answers.
pub const kept_flags = libc.O_ACCMODE | libc.O_APPEND | libc.O_NONBLOCK | libc.O_SYNC | libc.O_DSYNC;

fn fail(base: *LibCBase, code: c_int) c_int {
    _errno.set(base, code);
    return -1;
}

/// Whether something has the name already: it can be locked, or
/// somebody has it for itself alone.
fn exists(base: *LibCBase, name: [*:0]const u8) bool {
    if (base.dos.Lock(name, dos.SHARED_LOCK)) |lock| {
        base.dos.UnLock(lock);
        return true;
    }
    return base.dos.IoErr() == dos.ERROR_OBJECT_IN_USE;
}

/// Whether a file's protection forbids the way it was just opened. A
/// handler looks at the bits when it likes - at each read and write,
/// or never (the RAM disk writes a file protected from writing) - so
/// `open` looks itself, and a program is told when it opens the file,
/// as POSIX tells it. What cannot be examined (a console, NIL:) is
/// allowed. `fopen`'s "w" looks the same way.
pub fn forbidden(base: *LibCBase, handle: *dos.FileHandle, access: c_int) bool {
    var fib: dos.FileInfoBlock = .{};
    if (!base.dos.ExamineFH(handle, &fib)) return false;
    if (access != libc.O_RDONLY and fib.protection & dos.FIBF_WRITE != 0) return true;
    return access != libc.O_WRONLY and fib.protection & dos.FIBF_READ != 0;
}

/// A path opened as `open` opens it: the descriptor, or -1 with errno.
pub fn openPath(base: *LibCBase, path: [*:0]const u8, flags: c_int, mode: libc.mode_t) c_int {
    var buffer: _path.Buffer = undefined;
    const name = _path.toDos(base, path, &buffer) orelse return -1;
    const access = flags & libc.O_ACCMODE;
    if (access == libc.O_ACCMODE) return fail(base, libc.EINVAL);
    var made = false;
    var opened: ?*dos.FileHandle = null;
    if (flags & libc.O_CREAT != 0) {
        const there = exists(base, name);
        if (there and flags & libc.O_EXCL != 0) return fail(base, libc.EEXIST);
        opened = base.dos.Open(name, dos.MODE_READWRITE);
        made = opened != null and !there;
    } else {
        opened = base.dos.Open(name, dos.MODE_OLDFILE);
    }
    const handle = opened orelse {
        if (base.dos.IoErr() == dos.ERROR_OBJECT_WRONG_TYPE) return openDirectory(base, name, flags);
        return fail(base, _stream.dosError(base));
    };
    if (flags & libc.O_DIRECTORY != 0) {
        _ = base.dos.Close(handle);
        return fail(base, libc.ENOTDIR);
    }
    if (made) {
        const bits = _stat.protectionOf(mode & ~base.posix.mask, 0);
        if (bits != 0) _ = base.dos.SetProtection(name, bits);
    } else if (forbidden(base, handle, access)) {
        _ = base.dos.Close(handle);
        return fail(base, libc.EACCES);
    }
    if (flags & libc.O_TRUNC != 0 and access != libc.O_RDONLY and !made) {
        if (base.dos.SetFileSize(handle, 0, dos.OFFSET_BEGINNING) < 0) {
            // What has no size - a console, NIL: - is empty as it is.
            const code = base.dos.IoErr();
            if (code != dos.ERROR_ACTION_NOT_KNOWN and code != dos.ERROR_NOT_IMPLEMENTED) {
                _errno.set(base, _stream.dosError(base));
                _ = base.dos.Close(handle);
                return -1;
            }
        }
    }
    const fd = _fd.open(base, .{
        .kind = .file,
        .owned = true,
        .handle = handle,
        .console = base.dos.IsInteractive(handle),
        .status = flags & kept_flags,
    }, if (flags & libc.O_CLOEXEC != 0) libc.FD_CLOEXEC else 0);
    if (fd < 0) {
        const kept = base.errno_value;
        _ = base.dos.Close(handle);
        base.errno_value = kept;
    }
    return fd;
}

/// A directory opened for reading alone: a descriptor on a lock.
/// EISDIR for any other way of opening it.
fn openDirectory(base: *LibCBase, name: [*:0]const u8, flags: c_int) c_int {
    if (flags & libc.O_ACCMODE != libc.O_RDONLY or flags & (libc.O_CREAT | libc.O_TRUNC) != 0) return fail(base, libc.EISDIR);
    const lock = base.dos.Lock(name, dos.SHARED_LOCK) orelse return fail(base, _stream.dosError(base));
    const fd = _fd.open(base, .{
        .kind = .directory,
        .owned = true,
        .lock = lock,
        .status = libc.O_RDONLY,
    }, if (flags & libc.O_CLOEXEC != 0) libc.FD_CLOEXEC else 0);
    if (fd < 0) base.dos.UnLock(lock);
    return fd;
}
