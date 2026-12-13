// SPDX-License-Identifier: MIT
//! errno, set, and dos's error codes made into its values.

const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// The opener's errno set to `code`.
pub fn set(base: *LibCBase, code: c_int) void {
    base.errno_value = code;
}

/// The opener's errno set from dos's IoErr(), which is asked now: for
/// right after a dos call that failed.
pub fn setFromDos(base: *LibCBase) void {
    base.errno_value = fromDos(base.dos.IoErr());
}

/// The errno value that says what a dos error code says, EIO for one
/// that has no counterpart, 0 for 0.
pub fn fromDos(code: i32) c_int {
    return switch (code) {
        0 => 0,
        dos.ERROR_NO_FREE_STORE => libc.ENOMEM,
        dos.ERROR_OBJECT_NOT_FOUND, dos.ERROR_DIR_NOT_FOUND, dos.ERROR_NO_DISK => libc.ENOENT,
        dos.ERROR_DEVICE_NOT_MOUNTED, dos.ERROR_NO_HANDLER, dos.ERROR_NOT_A_DOS_DISK => libc.ENODEV,
        dos.ERROR_OBJECT_EXISTS => libc.EEXIST,
        dos.ERROR_OBJECT_IN_USE, dos.ERROR_LOCK_COLLISION => libc.EBUSY,
        dos.ERROR_OBJECT_WRONG_TYPE => libc.EISDIR,
        dos.ERROR_DIRECTORY_NOT_EMPTY => libc.ENOTEMPTY,
        dos.ERROR_DISK_FULL => libc.ENOSPC,
        dos.ERROR_OBJECT_TOO_LARGE => libc.EFBIG,
        dos.ERROR_DISK_WRITE_PROTECTED => libc.EROFS,
        dos.ERROR_DELETE_PROTECTED, dos.ERROR_WRITE_PROTECTED, dos.ERROR_READ_PROTECTED => libc.EACCES,
        dos.ERROR_RENAME_ACROSS_DEVICES => libc.EXDEV,
        dos.ERROR_TOO_MANY_LEVELS, dos.ERROR_IS_SOFT_LINK => libc.ELOOP,
        dos.ERROR_SEEK_ERROR, dos.ERROR_BAD_NUMBER, dos.ERROR_INVALID_COMPONENT_NAME, dos.ERROR_BAD_STREAM_NAME, dos.ERROR_INVALID_ARGUMENT => libc.EINVAL,
        dos.ERROR_LINE_TOO_LONG, dos.ERROR_BUFFER_OVERFLOW => libc.ENAMETOOLONG,
        dos.ERROR_ACTION_NOT_KNOWN, dos.ERROR_NOT_IMPLEMENTED => libc.ENOSYS,
        dos.ERROR_INVALID_LOCK => libc.EBADF,
        dos.ERROR_LOCK_TIMEOUT => libc.ETIMEDOUT,
        dos.ERROR_BREAK => libc.EINTR,
        dos.ERROR_NOT_EXECUTABLE, dos.ERROR_FILE_NOT_OBJECT, dos.ERROR_BAD_HUNK => libc.ENOEXEC,
        else => libc.EIO,
    };
}
