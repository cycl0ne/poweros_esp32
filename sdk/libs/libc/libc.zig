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

/// The revision of libc.library 1 whose table this SDK has: what the
/// stubs of a C program (`sdk/libc`) are made for, and the least a
/// program built with it runs on.
pub const REVISION: u16 = 4;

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

// --- 1.1: numbers and time (math.h, time.h, locale.h, signal.h) ---------------

/// What `ilogb` answers for 0: `math.h`'s FP_ILOGB0.
pub const FP_ILOGB0: c_int = -0x8000_0000;
/// What `ilogb` answers for a NaN: `math.h`'s FP_ILOGBNAN. An infinity
/// answers the same number, INT_MAX.
pub const FP_ILOGBNAN: c_int = 0x7FFF_FFFF;

/// `time.h`'s struct tm: a moment as the calendar has it. The first nine
/// are C's; `tm_gmtoff` and `tm_zone` are what `localtime` and `gmtime`
/// add about the zone the moment is told in.
pub const tm = extern struct {
    /// Seconds after the minute: 0 to 60.
    tm_sec: c_int = 0,
    /// Minutes after the hour: 0 to 59.
    tm_min: c_int = 0,
    /// Hours since midnight: 0 to 23.
    tm_hour: c_int = 0,
    /// The day of the month: 1 to 31.
    tm_mday: c_int = 0,
    /// Months since January: 0 to 11.
    tm_mon: c_int = 0,
    /// Years since 1900.
    tm_year: c_int = 0,
    /// Days since Sunday: 0 to 6.
    tm_wday: c_int = 0,
    /// Days since 1 January: 0 to 365.
    tm_yday: c_int = 0,
    /// Above 0 in summer time, 0 in standard time, below 0 when that is
    /// not known.
    tm_isdst: c_int = 0,
    /// Seconds east of UTC.
    tm_gmtoff: c_long = 0,
    /// The zone's name, the library's own text; null in a `tm` no call
    /// of the library filled.
    tm_zone: ?[*:0]const u8 = null,
};

/// The clocks `clock_gettime` reads: the time of day, which the user
/// sets, and the time since the machine came up, which nothing sets.
pub const CLOCK_REALTIME: clockid_t = 0;
pub const CLOCK_MONOTONIC: clockid_t = 1;
/// The one time base `timespec_get` knows.
pub const TIME_UTC: c_int = 1;

/// What `time.h`'s `tzname`, `timezone` and `daylight` are: where
/// `libc_timezone` points.
pub const TimeZone = extern struct {
    /// The zone's name in standard time and in summer time.
    tzname: [2]?[*:0]u8 = .{ null, null },
    /// Seconds west of UTC in standard time.
    timezone: c_long = 0,
    /// Not 0 when the zone has a summer time.
    daylight: c_int = 0,
};

/// `locale.h`'s categories, for `setlocale`.
pub const LC_CTYPE: c_int = 0;
pub const LC_NUMERIC: c_int = 1;
pub const LC_TIME: c_int = 2;
pub const LC_COLLATE: c_int = 3;
pub const LC_MONETARY: c_int = 4;
pub const LC_MESSAGES: c_int = 5;
pub const LC_ALL: c_int = 6;

/// `locale.h`'s struct lconv: how numbers and money are written, which
/// `localeconv` answers. A text that is empty and a number that is
/// CHAR_MAX say that the locale has nothing to say, which is all the "C"
/// locale says about money.
pub const lconv = extern struct {
    decimal_point: [*:0]const u8,
    thousands_sep: [*:0]const u8,
    grouping: [*:0]const u8,
    int_curr_symbol: [*:0]const u8,
    currency_symbol: [*:0]const u8,
    mon_decimal_point: [*:0]const u8,
    mon_thousands_sep: [*:0]const u8,
    mon_grouping: [*:0]const u8,
    positive_sign: [*:0]const u8,
    negative_sign: [*:0]const u8,
    int_frac_digits: c_char,
    frac_digits: c_char,
    p_cs_precedes: c_char,
    p_sep_by_space: c_char,
    n_cs_precedes: c_char,
    n_sep_by_space: c_char,
    p_sign_posn: c_char,
    n_sign_posn: c_char,
    int_p_cs_precedes: c_char,
    int_p_sep_by_space: c_char,
    int_n_cs_precedes: c_char,
    int_n_sep_by_space: c_char,
    int_p_sign_posn: c_char,
    int_n_sign_posn: c_char,
};

/// `signal.h`'s signals: C's six, numbered as most systems number them.
pub const SIGINT: c_int = 2;
pub const SIGILL: c_int = 4;
pub const SIGABRT: c_int = 6;
pub const SIGFPE: c_int = 8;
pub const SIGSEGV: c_int = 11;
pub const SIGTERM: c_int = 15;
/// One more than the highest signal number.
pub const NSIG: c_int = 16;

/// A signal's handler as `signal` takes and answers it: the address of a
/// `fn (c_int) callconv(.c) void`, or one of the three below, which are
/// no function's address.
pub const SignalHandler = usize;
/// The default action: the program ends.
pub const SIG_DFL: SignalHandler = 0;
/// The signal is ignored.
pub const SIG_IGN: SignalHandler = 1;
/// What `signal` answers when it fails.
pub const SIG_ERR: SignalHandler = ~@as(usize, 0);
/// A handler that is a function.
pub const SignalFn = *const fn (c_int) callconv(.c) void;

/// The way out of a program, which its start hands the library
/// (`libc_way_out`): called with the program's return code, it does not
/// come back.
pub const LeaveFn = *const fn (c_int) callconv(.c) noreturn;
// POSIX's files (libc.library 1.2): descriptors, `fcntl.h`, `unistd.h`,
// `sys/stat.h`, `dirent.h`, `utime.h`, `pwd.h`. The numbers are the ones
// most systems have; the headers say the same to C.

/// The descriptors every program starts with.
pub const STDIN_FILENO: c_int = 0;
pub const STDOUT_FILENO: c_int = 1;
pub const STDERR_FILENO: c_int = 2;
/// How many descriptors an opener can have open at once.
pub const OPEN_MAX: c_int = 1024;
/// The longest path a call takes or answers, its NUL counted.
pub const PATH_MAX: usize = 1024;

// open's flags, and what F_GETFL answers.
pub const O_RDONLY: c_int = 0;
pub const O_WRONLY: c_int = 1;
pub const O_RDWR: c_int = 2;
/// The bits of a flag word that say which of the three it is.
pub const O_ACCMODE: c_int = 3;
pub const O_CREAT: c_int = 0o100;
pub const O_EXCL: c_int = 0o200;
pub const O_NOCTTY: c_int = 0o400;
pub const O_TRUNC: c_int = 0o1000;
pub const O_APPEND: c_int = 0o2000;
pub const O_NONBLOCK: c_int = 0o4000;
pub const O_DSYNC: c_int = 0o10000;
pub const O_SYNC: c_int = 0o4010000;
pub const O_DIRECTORY: c_int = 0o200000;
pub const O_NOFOLLOW: c_int = 0o400000;
pub const O_CLOEXEC: c_int = 0o2000000;

// fcntl's commands.
pub const F_DUPFD: c_int = 0;
pub const F_GETFD: c_int = 1;
pub const F_SETFD: c_int = 2;
pub const F_GETFL: c_int = 3;
pub const F_SETFL: c_int = 4;
pub const F_GETLK: c_int = 5;
pub const F_SETLK: c_int = 6;
pub const F_SETLKW: c_int = 7;
pub const F_DUPFD_CLOEXEC: c_int = 1030;
/// F_GETFD's and F_SETFD's one flag. Kept and answered; nothing here
/// replaces a program by another, so it closes nothing.
pub const FD_CLOEXEC: c_int = 1;
// A record lock's kinds (`flock.l_type`).
pub const F_RDLCK: c_short = 0;
pub const F_WRLCK: c_short = 1;
pub const F_UNLCK: c_short = 2;

/// A record lock, as fcntl's F_GETLK, F_SETLK and F_SETLKW take one.
pub const flock = extern struct {
    /// F_RDLCK, F_WRLCK or F_UNLCK.
    l_type: c_short = F_UNLCK,
    /// What `l_start` counts from: SEEK_SET, SEEK_CUR or SEEK_END.
    l_whence: c_short = 0,
    l_start: off_t = 0,
    /// How many bytes; 0 for all from `l_start` on, whatever the file
    /// grows to.
    l_len: off_t = 0,
    /// F_GETLK: who holds the lock in the way. dos does not say: 0.
    l_pid: pid_t = 0,
};

// access's questions.
pub const F_OK: c_int = 0;
pub const X_OK: c_int = 1;
pub const W_OK: c_int = 2;
pub const R_OK: c_int = 4;

// sysconf's names.
pub const _SC_ARG_MAX: c_int = 0;
pub const _SC_CHILD_MAX: c_int = 1;
pub const _SC_CLK_TCK: c_int = 2;
pub const _SC_NGROUPS_MAX: c_int = 3;
pub const _SC_OPEN_MAX: c_int = 4;
pub const _SC_PAGESIZE: c_int = 30;
pub const _SC_LINE_MAX: c_int = 43;
pub const _SC_GETPW_R_SIZE_MAX: c_int = 70;
pub const _SC_NPROCESSORS_CONF: c_int = 83;
pub const _SC_NPROCESSORS_ONLN: c_int = 84;
pub const _SC_PHYS_PAGES: c_int = 85;
pub const _SC_AVPHYS_PAGES: c_int = 86;
pub const _SC_HOST_NAME_MAX: c_int = 180;
/// What sysconf answers for _SC_PAGESIZE: the unit programs round
/// their buffers to. No call here maps memory by pages.
pub const PAGE_SIZE: c_long = 4096;

// A file's kind in `stat.st_mode`, and its protection bits.
pub const S_IFMT: mode_t = 0o170000;
pub const S_IFIFO: mode_t = 0o010000;
pub const S_IFCHR: mode_t = 0o020000;
pub const S_IFDIR: mode_t = 0o040000;
pub const S_IFBLK: mode_t = 0o060000;
pub const S_IFREG: mode_t = 0o100000;
pub const S_IFLNK: mode_t = 0o120000;
pub const S_IFSOCK: mode_t = 0o140000;
pub const S_ISUID: mode_t = 0o4000;
pub const S_ISGID: mode_t = 0o2000;
pub const S_ISVTX: mode_t = 0o1000;
pub const S_IRWXU: mode_t = 0o700;
pub const S_IRUSR: mode_t = 0o400;
pub const S_IWUSR: mode_t = 0o200;
pub const S_IXUSR: mode_t = 0o100;
pub const S_IRWXG: mode_t = 0o070;
pub const S_IRGRP: mode_t = 0o040;
pub const S_IWGRP: mode_t = 0o020;
pub const S_IXGRP: mode_t = 0o010;
pub const S_IRWXO: mode_t = 0o007;
pub const S_IROTH: mode_t = 0o004;
pub const S_IWOTH: mode_t = 0o002;
pub const S_IXOTH: mode_t = 0o001;

/// What `stat`, `fstat` and `lstat` fill in.
pub const stat = extern struct {
    /// The volume the file is on: a number made from its name.
    st_dev: dev_t = 0,
    /// The file: a number made from its whole name, the volume's first.
    st_ino: ino_t = 0,
    st_mode: mode_t = 0,
    /// Always 1: dos does not count a file's names.
    st_nlink: nlink_t = 1,
    st_uid: uid_t = 0,
    st_gid: gid_t = 0,
    st_rdev: dev_t = 0,
    st_size: off_t = 0,
    st_blksize: blksize_t = 4096,
    /// In units of 512 bytes, from the size.
    st_blocks: blkcnt_t = 0,
    /// dos keeps one date for a file, when it was last changed: all
    /// three are that one.
    st_atim: timespec = .{},
    st_mtim: timespec = .{},
    st_ctim: timespec = .{},
};

// What `dirent.d_type` says.
pub const DT_UNKNOWN: u8 = 0;
pub const DT_FIFO: u8 = 1;
pub const DT_CHR: u8 = 2;
pub const DT_DIR: u8 = 4;
pub const DT_BLK: u8 = 6;
pub const DT_REG: u8 = 8;
pub const DT_LNK: u8 = 10;
pub const DT_SOCK: u8 = 12;
/// The longest name of a file, without its NUL: dos's.
pub const NAME_MAX: usize = 255;

/// A directory's entry, as `readdir` answers one.
pub const dirent = extern struct {
    /// Never 0, and nothing else: dos lists names without a number.
    d_ino: ino_t = 1,
    /// DT_DIR, DT_REG or DT_LNK.
    d_type: u8 = DT_UNKNOWN,
    d_name: [NAME_MAX + 1]u8 = @splat(0),
};

/// A directory being read, as `opendir` makes one. What is in it is the
/// library's.
pub const DIR = opaque {};

/// What `utime` sets: seconds from 1.1.1970, UTC.
pub const utimbuf = extern struct { actime: time_t = 0, modtime: time_t = 0 };

/// The one user there is, as `getpwuid` and `getpwnam` answer it.
pub const passwd = extern struct {
    pw_name: ?[*:0]u8 = null,
    pw_passwd: ?[*:0]u8 = null,
    pw_uid: uid_t = 0,
    pw_gid: gid_t = 0,
    pw_gecos: ?[*:0]u8 = null,
    pw_dir: ?[*:0]u8 = null,
    pw_shell: ?[*:0]u8 = null,
};

// --- libc.library 1.3: sockets ----------------------------------------------
//
// A socket of libc.library's is one of bsdsocket.library's under a
// descriptor, and the calls hand addresses, options and lists through
// as they are: the layouts and numbers are bsdsocket's own
// (sdk/libs/bsdsocket/bsdsocket.zig), named here as C names them. An
// address begins with its length and its family, a byte each, as BSD
// has it. What is libc.library's alone - the sets `select` takes, which
// hold descriptors and not the stack's numbers, and `poll`'s list -
// follows them.
const bsd = @import("../bsdsocket/bsdsocket.zig");

pub const socklen_t = c_uint;
pub const sa_family_t = u8;
pub const in_port_t = u16;
pub const in_addr_t = u32;
pub const in_addr = bsd.in_addr;
pub const in6_addr = bsd.in6_addr;
pub const sockaddr = bsd.sockaddr;
pub const sockaddr_in = bsd.sockaddr_in;
pub const sockaddr_in6 = bsd.sockaddr_in6;
pub const sockaddr_storage = bsd.sockaddr_storage;
pub const linger = bsd.linger;
pub const ip_mreq = bsd.ip_mreq;
pub const ipv6_mreq = bsd.ipv6_mreq;
pub const hostent = bsd.hostent;
pub const addrinfo = bsd.addrinfo;

pub const AF_UNSPEC: c_int = bsd.AF_UNSPEC;
pub const AF_INET: c_int = bsd.AF_INET;
pub const AF_INET6: c_int = bsd.AF_INET6;
pub const SOCK_STREAM: c_int = bsd.SOCK_STREAM;
pub const SOCK_DGRAM: c_int = bsd.SOCK_DGRAM;
pub const SOCK_RAW: c_int = bsd.SOCK_RAW;
/// Or'ed into `socket`'s kind: O_NONBLOCK and FD_CLOEXEC from the start.
/// libc.library's own; the stack never sees them.
pub const SOCK_NONBLOCK: c_int = 0x800;
pub const SOCK_CLOEXEC: c_int = 0x80000;
pub const INADDR_ANY: in_addr_t = bsd.INADDR_ANY;
pub const INADDR_LOOPBACK: in_addr_t = bsd.INADDR_LOOPBACK;
pub const INADDR_NONE: in_addr_t = bsd.INADDR_NONE;
pub const INET_ADDRSTRLEN: usize = bsd.INET_ADDRSTRLEN;
pub const INET6_ADDRSTRLEN: usize = bsd.INET6_ADDRSTRLEN;
pub const SOL_SOCKET: c_int = bsd.SOL_SOCKET;
pub const MSG_OOB: c_int = bsd.MSG_OOB;
pub const MSG_PEEK: c_int = bsd.MSG_PEEK;
pub const MSG_DONTWAIT: c_int = bsd.MSG_DONTWAIT;
pub const SHUT_RD: c_int = bsd.SHUT_RD;
pub const SHUT_WR: c_int = bsd.SHUT_WR;
pub const SHUT_RDWR: c_int = bsd.SHUT_RDWR;

/// `ioctl`'s requests: the bytes a read would get, and whether the
/// descriptor waits.
pub const FIONREAD: c_ulong = bsd.FIONREAD;
pub const FIONBIO: c_ulong = bsd.FIONBIO;

/// `h_errno`'s values: why `gethostbyname` found nothing.
pub const HOST_NOT_FOUND: c_int = bsd.HOST_NOT_FOUND;
pub const TRY_AGAIN: c_int = bsd.TRY_AGAIN;
pub const NO_RECOVERY: c_int = bsd.NO_RECOVERY;
pub const NO_DATA: c_int = bsd.NO_DATA;

/// What `getaddrinfo` and `getnameinfo` fail with. EAI_SYSTEM is
/// libc.library's own: errno says what failed. They are no values of
/// errno's, and typed as the stack types them to say so.
pub const EAI_AGAIN: i32 = bsd.EAI_AGAIN;
pub const EAI_BADFLAGS: i32 = bsd.EAI_BADFLAGS;
pub const EAI_FAIL: i32 = bsd.EAI_FAIL;
pub const EAI_FAMILY: i32 = bsd.EAI_FAMILY;
pub const EAI_MEMORY: i32 = bsd.EAI_MEMORY;
pub const EAI_NONAME: i32 = bsd.EAI_NONAME;
pub const EAI_SERVICE: i32 = bsd.EAI_SERVICE;
pub const EAI_SOCKTYPE: i32 = bsd.EAI_SOCKTYPE;
pub const EAI_SYSTEM: i32 = 11;
pub const EAI_OVERFLOW: i32 = bsd.EAI_OVERFLOW;

/// The descriptors a set of `select`'s can hold: every number the
/// table can give out.
pub const FD_SETSIZE = 1024;

/// A set of descriptors, a bit for each, as `select` takes three.
pub const fd_set = extern struct {
    fds_bits: [FD_SETSIZE / @bitSizeOf(c_ulong)]c_ulong = @splat(0),

    /// FD_SET
    pub fn set(bits: *fd_set, fd: c_int) void {
        const n: usize = @intCast(fd);
        bits.fds_bits[n / @bitSizeOf(c_ulong)] |= @as(c_ulong, 1) << @intCast(n % @bitSizeOf(c_ulong));
    }
    /// FD_ISSET
    pub fn isSet(bits: *const fd_set, fd: c_int) bool {
        const n: usize = @intCast(fd);
        return bits.fds_bits[n / @bitSizeOf(c_ulong)] & (@as(c_ulong, 1) << @intCast(n % @bitSizeOf(c_ulong))) != 0;
    }
};

/// One descriptor of `poll`'s list: what is waited for, and what came.
pub const pollfd = extern struct {
    /// The descriptor; negative for an entry to skip.
    fd: c_int = -1,
    events: c_short = 0,
    revents: c_short = 0,
};
/// How `poll`'s list is counted.
pub const nfds_t = c_ulong;

/// `pollfd`'s events: something to read, urgent data, room to write.
pub const POLLIN: c_short = 0x001;
pub const POLLPRI: c_short = 0x002;
pub const POLLOUT: c_short = 0x004;
/// Answered only, and never by this library but for POLLNVAL: a number
/// that names nothing.
pub const POLLERR: c_short = 0x008;
pub const POLLHUP: c_short = 0x010;
pub const POLLNVAL: c_short = 0x020;
/// POLLIN and POLLOUT under their other names.
pub const POLLRDNORM: c_short = 0x040;
pub const POLLWRNORM: c_short = 0x100;
// Wide characters and what 1.1 added to stdio.h and stdlib.h, as
// `wchar.h`, `wctype.h`, `stdio.h` and `stdlib.h` say it to C.
/// A wide character: a Unicode code point. C's `wchar_t` is 32 bits wide
/// on every machine, unsigned on AArch64 and signed on RISC-V 64 and
/// x86-64; a code point is the same number in both, and the same
/// register.
pub const wchar_t = u32;
/// A wide character, or `WEOF`.
pub const wint_t = u32;
/// What a wide read answers at a stream's end or on an error: no code
/// point.
pub const WEOF: wint_t = 0xFFFF_FFFF;
/// The most bytes a character takes as a multibyte one: UTF-8's four
/// (`MB_CUR_MAX`, `MB_LEN_MAX`).
pub const MB_LEN_MAX: usize = 4;
/// Where a multibyte character read in pieces has come to. All zeros is
/// the state between two characters.
pub const mbstate_t = extern struct {
    /// How many bytes the character begun still wants, and in the next
    /// byte how many it has in all; 0 between characters.
    state: u32 = 0,
    /// The bits read of it so far.
    value: u32 = 0,
};
/// A class of wide characters, as `wctype` names one; 0 for none.
pub const wctype_t = c_ulong;
/// A mapping of wide characters, as `wctrans` names one; 0 for none.
pub const wctrans_t = c_ulong;
/// A place in a stream, as `fgetpos` notes one.
pub const fpos_t = extern struct { place: i64 = 0 };
/// The bytes a name of `tmpnam` takes at most, its NUL counted.
pub const L_tmpnam: usize = 40;
/// How many names `tmpnam` makes before one may come again.
pub const TMP_MAX: c_int = 0x7FFF_FFFF;
/// How many streams a program may count on having open at once.
pub const FOPEN_MAX: c_int = 20;
/// What `at_quick_exit` is handed, and how many of them an opener keeps.
pub const QUICK_EXIT_MAX: usize = 32;
// What a program used of the machine, as `sys/resource.h` says it to C.
/// `getrusage`'s `who`: the program itself, and the programs it started
/// and waited for.
pub const RUSAGE_SELF: c_int = 0;
pub const RUSAGE_CHILDREN: c_int = -1;
/// What `getrusage` tells: BSD's sixteen fields in BSD's order. This
/// library fills `ru_utime` alone and leaves the rest 0.
pub const rusage = extern struct {
    /// The time spent running the program's own code.
    ru_utime: timeval = .{},
    /// The time the system spent working for it.
    ru_stime: timeval = .{},
    ru_maxrss: c_long = 0,
    ru_ixrss: c_long = 0,
    ru_idrss: c_long = 0,
    ru_isrss: c_long = 0,
    ru_minflt: c_long = 0,
    ru_majflt: c_long = 0,
    ru_nswap: c_long = 0,
    ru_inblock: c_long = 0,
    ru_oublock: c_long = 0,
    ru_msgsnd: c_long = 0,
    ru_msgrcv: c_long = 0,
    ru_nsignals: c_long = 0,
    ru_nvcsw: c_long = 0,
    ru_nivcsw: c_long = 0,
};
