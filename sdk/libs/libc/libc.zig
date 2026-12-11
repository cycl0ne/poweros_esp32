// SPDX-License-Identifier: MIT
//! libc.library's types and numbers: what the C library's calls take and
//! answer, as Zig has them. The C headers (`sdk/include`) say the same
//! things to a C compiler, and the two are held equal by hand: a number
//! changed here is changed there.
//!
//! **A base for each opener.** `OpenLibrary("libc.library", 1)` answers a
//! base of the opener's own - its errno, its heap, its streams, its
//! random sequence - and `CloseLibrary` gives all of it back: every
//! stream written out and closed, every block of `malloc` freed, whatever
//! the program left behind. A C program is one opener; a library that
//! carries C code is another, for all of its callers.
//!
//! **Formatting asks for its arguments.** A `va_list` has a shape of its
//! own on every architecture, which only the C compiler knows. So the
//! calls that format (`libc_print_stream`, `libc_print_buffer`) take an
//! `Arguments`: a function the library calls once for each argument the
//! format names, saying what kind it wants (`ARG_*`), and the caller's
//! own pointer for it. The SDK's `sdk/libc/variadic.c` is that function
//! over a `va_list`; a test hands out values from an array.
//!
//! **On the 64-bit machines alone**: `long`, `size_t` and a pointer are
//! 64 bits wide, `int` is 32.

/// The name to open it by.
pub const LIBCNAME = "libc.library";

/// A stream, as `fopen` makes one. What is in it is the library's.
pub const FILE = opaque {};

/// What `qsort` and `bsearch` order by: below 0, 0 or above, as the first
/// item stands before, with or after the second.
pub const CompareFn = *const fn (*const anyopaque, *const anyopaque) callconv(.c) c_int;

/// What `atexit` is handed: called once, with nothing, when the program
/// ends through `exit`.
pub const ExitFn = *const fn () callconv(.c) void;

/// How many functions `atexit` keeps for an opener.
pub const ATEXIT_MAX: usize = 32;

/// What `div` answers.
pub const div_t = extern struct { quot: c_int, rem: c_int };

/// What `ldiv` answers - and `lldiv` and `imaxdiv`, whose numbers are as
/// wide here.
pub const ldiv_t = extern struct { quot: c_long, rem: c_long };

/// One argument of a format, as `Arguments.next` hands it over.
pub const Value = extern union {
    /// ARG_INT, ARG_LONG: sign-extended to 64 bits.
    integer: i64,
    /// ARG_UINT, ARG_ULONG: zero-extended.
    unsigned: u64,
    /// ARG_DOUBLE, ARG_LONG_DOUBLE: as a double.
    number: f64,
    /// ARG_POINTER.
    pointer: ?*anyopaque,
};

/// An `int`, and everything narrower, which C promotes to one.
pub const ARG_INT: c_int = 0;
/// An `unsigned int`.
pub const ARG_UINT: c_int = 1;
/// A `long`, `long long`, `intmax_t`, `ptrdiff_t` or `ssize_t`: 64 bits.
pub const ARG_LONG: c_int = 2;
/// An `unsigned long`, `unsigned long long`, `uintmax_t` or `size_t`.
pub const ARG_ULONG: c_int = 3;
/// A `double`, and a `float`, which C promotes to one.
pub const ARG_DOUBLE: c_int = 4;
/// A `long double`, handed over as the double nearest it.
pub const ARG_LONG_DOUBLE: c_int = 5;
/// A pointer of any kind: a string, a `%p`, where `%n` writes.
pub const ARG_POINTER: c_int = 6;

/// Where a format's arguments come from: `next` is called once for each,
/// in the order the format names them, with the kind wanted (`ARG_*`),
/// and fills in `value`. `list` is the caller's own.
pub const Arguments = extern struct {
    next: *const fn (arguments: *Arguments, kind: c_int, value: *Value) callconv(.c) void,
    list: ?*anyopaque = null,
};

/// What a read answers at a stream's end or on an error.
pub const EOF: c_int = -1;
/// fseek: from the stream's start.
pub const SEEK_SET: c_int = 0;
/// fseek: from the place it is at.
pub const SEEK_CUR: c_int = 1;
/// fseek: from its end.
pub const SEEK_END: c_int = 2;
/// setvbuf: a whole buffer at a time.
pub const _IOFBF: c_int = 0;
/// setvbuf: a line at a time.
pub const _IOLBF: c_int = 1;
/// setvbuf: nothing held back.
pub const _IONBF: c_int = 2;
/// The size of a stream's buffer unless `setvbuf` says another.
pub const BUFSIZ: usize = 4096;
/// The longest file name a call takes, its NUL counted.
pub const FILENAME_MAX: usize = 1024;
/// The highest number `rand` answers.
pub const RAND_MAX: c_int = 0x7FFF_FFFF;

/// What `exit` answers the shell for a program that failed: dos's
/// RETURN_FAIL.
pub const EXIT_FAILURE: c_int = 20;
pub const EXIT_SUCCESS: c_int = 0;

/// The stack `main` runs on unless the program names another
/// (`__stack_size`), in bytes.
pub const stack_default: usize = 256 * 1024;

// What POSIX's calls count and name things in, as `sys/types.h` and
// `bits/time.h` say it to C.
/// A size, or -1.
pub const ssize_t = isize;
/// A place in a file, or a file's length.
pub const off_t = i64;
/// A file's kind and protection bits.
pub const mode_t = c_uint;
pub const pid_t = c_int;
pub const uid_t = c_uint;
pub const gid_t = c_uint;
pub const dev_t = c_ulong;
pub const ino_t = c_ulong;
pub const nlink_t = c_ulong;
pub const blksize_t = c_long;
pub const blkcnt_t = c_long;
pub const useconds_t = c_uint;
pub const clockid_t = c_int;
/// Seconds from 1.1.1970, 00:00 UTC.
pub const time_t = c_long;
/// Microseconds: `CLOCKS_PER_SEC` of them make a second.
pub const clock_t = c_long;
pub const suseconds_t = c_long;
pub const CLOCKS_PER_SEC: clock_t = 1_000_000;
/// Seconds and the billionths of the one begun.
pub const timespec = extern struct { tv_sec: time_t = 0, tv_nsec: c_long = 0 };
/// Seconds and the millionths of the one begun.
pub const timeval = extern struct { tv_sec: time_t = 0, tv_usec: suseconds_t = 0 };

// errno's values, numbered as most systems number them. EWOULDBLOCK is
// EAGAIN and ENOTSUP is EOPNOTSUPP: the header has the second names.
pub const EPERM: c_int = 1;
pub const ENOENT: c_int = 2;
pub const ESRCH: c_int = 3;
pub const EINTR: c_int = 4;
pub const EIO: c_int = 5;
pub const ENXIO: c_int = 6;
pub const E2BIG: c_int = 7;
pub const ENOEXEC: c_int = 8;
pub const EBADF: c_int = 9;
pub const ECHILD: c_int = 10;
pub const EAGAIN: c_int = 11;
pub const ENOMEM: c_int = 12;
pub const EACCES: c_int = 13;
pub const EFAULT: c_int = 14;
pub const ENOTBLK: c_int = 15;
pub const EBUSY: c_int = 16;
pub const EEXIST: c_int = 17;
pub const EXDEV: c_int = 18;
pub const ENODEV: c_int = 19;
pub const ENOTDIR: c_int = 20;
pub const EISDIR: c_int = 21;
pub const EINVAL: c_int = 22;
pub const ENFILE: c_int = 23;
pub const EMFILE: c_int = 24;
pub const ENOTTY: c_int = 25;
pub const ETXTBSY: c_int = 26;
pub const EFBIG: c_int = 27;
pub const ENOSPC: c_int = 28;
pub const ESPIPE: c_int = 29;
pub const EROFS: c_int = 30;
pub const EMLINK: c_int = 31;
pub const EPIPE: c_int = 32;
pub const EDOM: c_int = 33;
pub const ERANGE: c_int = 34;
pub const EDEADLK: c_int = 35;
pub const ENAMETOOLONG: c_int = 36;
pub const ENOLCK: c_int = 37;
pub const ENOSYS: c_int = 38;
pub const ENOTEMPTY: c_int = 39;
pub const ELOOP: c_int = 40;
pub const EPROTO: c_int = 71;
pub const EBADMSG: c_int = 74;
pub const EOVERFLOW: c_int = 75;
pub const EILSEQ: c_int = 84;
pub const ENOTSOCK: c_int = 88;
pub const EDESTADDRREQ: c_int = 89;
pub const EMSGSIZE: c_int = 90;
pub const EPROTOTYPE: c_int = 91;
pub const ENOPROTOOPT: c_int = 92;
pub const EPROTONOSUPPORT: c_int = 93;
pub const ESOCKTNOSUPPORT: c_int = 94;
pub const EOPNOTSUPP: c_int = 95;
pub const EPFNOSUPPORT: c_int = 96;
pub const EAFNOSUPPORT: c_int = 97;
pub const EADDRINUSE: c_int = 98;
pub const EADDRNOTAVAIL: c_int = 99;
pub const ENETDOWN: c_int = 100;
pub const ENETUNREACH: c_int = 101;
pub const ENETRESET: c_int = 102;
pub const ECONNABORTED: c_int = 103;
pub const ECONNRESET: c_int = 104;
pub const ENOBUFS: c_int = 105;
pub const EISCONN: c_int = 106;
pub const ENOTCONN: c_int = 107;
pub const ESHUTDOWN: c_int = 108;
pub const ETIMEDOUT: c_int = 110;
pub const ECONNREFUSED: c_int = 111;
pub const EHOSTDOWN: c_int = 112;
pub const EHOSTUNREACH: c_int = 113;
pub const EALREADY: c_int = 114;
pub const EINPROGRESS: c_int = 115;
pub const ESTALE: c_int = 116;
pub const EDQUOT: c_int = 122;
pub const ECANCELED: c_int = 125;
