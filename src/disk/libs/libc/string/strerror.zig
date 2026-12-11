// SPDX-License-Identifier: MIT
//! strerror: what an errno value means, in English.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Says what an errno value means, in English.
///
/// SYNOPSIS:
/// ```zig
/// fn strerror(base: *LibCBase, code: c_int) [*:0]const u8
/// ```
///
/// SINCE: 1.0. LVO -120.
///
/// INPUTS:
/// - `code`: an errno value, one of `E*`, or 0.
///
/// RESULT:
/// A text of the library's own: a few words, a capital first, no full
/// stop and no newline. "No error" for 0, "Unknown error" for a number
/// that is none of the library's errno values. Never null.
///
/// BEHAVIOR:
/// Every value of `sdk.libc`'s `E*` has a text of its own, the same on
/// every call. The number is not written into the text, so nothing is
/// made or kept for the call: two results may be held at once, and a
/// later call changes neither. errno is left as it is.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads only its input and allocates nothing.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The text is the library's: read it, and neither write into it nor
/// free it. It is there for as long as the library is in memory, and
/// an open base keeps it there.
///
/// NOTES:
/// English alone: the texts are not asked of locale.library. dos's own
/// error codes are not errno values; `Fault` says what those mean.
///
/// SEE ALSO:
/// `libc_errno`
pub fn strerror(_: *LibCBase, code: c_int) callconv(.c) [*:0]const u8 {
    return switch (code) {
        0 => "No error",
        libc.EPERM => "Operation not permitted",
        libc.ENOENT => "No such file or directory",
        libc.ESRCH => "No such process",
        libc.EINTR => "Interrupted call",
        libc.EIO => "Input or output error",
        libc.ENXIO => "No such device or address",
        libc.E2BIG => "Argument list too long",
        libc.ENOEXEC => "Not an executable file",
        libc.EBADF => "Bad file descriptor",
        libc.ECHILD => "No child process",
        libc.EAGAIN => "Resource temporarily unavailable",
        libc.ENOMEM => "Out of memory",
        libc.EACCES => "Permission denied",
        libc.EFAULT => "Bad address",
        libc.ENOTBLK => "Not a block device",
        libc.EBUSY => "Device or resource busy",
        libc.EEXIST => "File exists",
        libc.EXDEV => "Not on the same device",
        libc.ENODEV => "No such device",
        libc.ENOTDIR => "Not a directory",
        libc.EISDIR => "Is a directory",
        libc.EINVAL => "Invalid argument",
        libc.ENFILE => "Too many open files in the system",
        libc.EMFILE => "Too many open files",
        libc.ENOTTY => "Not a terminal",
        libc.ETXTBSY => "Program file busy",
        libc.EFBIG => "File too large",
        libc.ENOSPC => "No space left on device",
        libc.ESPIPE => "Seek on a stream that has no place",
        libc.EROFS => "Read-only file system",
        libc.EMLINK => "Too many links",
        libc.EPIPE => "Broken pipe",
        libc.EDOM => "Argument out of the function's domain",
        libc.ERANGE => "Result out of range",
        libc.EDEADLK => "Deadlock avoided",
        libc.ENAMETOOLONG => "File name too long",
        libc.ENOLCK => "No locks available",
        libc.ENOSYS => "Function not implemented",
        libc.ENOTEMPTY => "Directory not empty",
        libc.ELOOP => "Too many levels of links",
        libc.EPROTO => "Protocol error",
        libc.EBADMSG => "Bad message",
        libc.EOVERFLOW => "Value too large for its type",
        libc.EILSEQ => "Invalid byte sequence",
        libc.ENOTSOCK => "Not a socket",
        libc.EDESTADDRREQ => "Destination address required",
        libc.EMSGSIZE => "Message too long",
        libc.EPROTOTYPE => "Protocol of the wrong type for the socket",
        libc.ENOPROTOOPT => "Protocol option not available",
        libc.EPROTONOSUPPORT => "Protocol not supported",
        libc.ESOCKTNOSUPPORT => "Socket type not supported",
        libc.EOPNOTSUPP => "Operation not supported",
        libc.EPFNOSUPPORT => "Protocol family not supported",
        libc.EAFNOSUPPORT => "Address family not supported",
        libc.EADDRINUSE => "Address in use",
        libc.EADDRNOTAVAIL => "Address not available",
        libc.ENETDOWN => "Network is down",
        libc.ENETUNREACH => "Network unreachable",
        libc.ENETRESET => "Connection dropped by the network",
        libc.ECONNABORTED => "Connection aborted",
        libc.ECONNRESET => "Connection reset",
        libc.ENOBUFS => "No buffer space",
        libc.EISCONN => "Socket is connected",
        libc.ENOTCONN => "Socket is not connected",
        libc.ESHUTDOWN => "Socket is shut down",
        libc.ETIMEDOUT => "Timed out",
        libc.ECONNREFUSED => "Connection refused",
        libc.EHOSTDOWN => "Host is down",
        libc.EHOSTUNREACH => "Host unreachable",
        libc.EALREADY => "Operation already under way",
        libc.EINPROGRESS => "Operation under way",
        libc.ESTALE => "Stale file handle",
        libc.EDQUOT => "Quota exceeded",
        libc.ECANCELED => "Operation cancelled",
        else => "Unknown error",
    };
}
