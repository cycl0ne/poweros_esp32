// SPDX-License-Identifier: MIT
//! SQLite's C API as far as the library uses it: the functions of
//! `sqlite3.c`, compiled into the library, and the structures it is given
//! its memory, its mutexes and its files through - each as `sqlite3.h`
//! 3.49.1 declares it, field for field.

/// A connection, SQLite's own.
pub const sqlite3 = opaque {};
/// A compiled statement, SQLite's own.
pub const sqlite3_stmt = opaque {};

pub const SQLITE_OK: c_int = 0;
pub const SQLITE_ERROR: c_int = 1;
pub const SQLITE_BUSY: c_int = 5;
pub const SQLITE_NOMEM: c_int = 7;
pub const SQLITE_IOERR: c_int = 10;
pub const SQLITE_NOTFOUND: c_int = 12;
pub const SQLITE_FULL: c_int = 13;
pub const SQLITE_CANTOPEN: c_int = 14;
pub const SQLITE_MISUSE: c_int = 21;
pub const SQLITE_ABORT: c_int = 4;
pub const SQLITE_ROW: c_int = 100;
pub const SQLITE_DONE: c_int = 101;

pub const SQLITE_IOERR_READ: c_int = SQLITE_IOERR | (1 << 8);
pub const SQLITE_IOERR_SHORT_READ: c_int = SQLITE_IOERR | (2 << 8);
pub const SQLITE_IOERR_WRITE: c_int = SQLITE_IOERR | (3 << 8);
pub const SQLITE_IOERR_FSYNC: c_int = SQLITE_IOERR | (4 << 8);
pub const SQLITE_IOERR_TRUNCATE: c_int = SQLITE_IOERR | (6 << 8);
pub const SQLITE_IOERR_FSTAT: c_int = SQLITE_IOERR | (7 << 8);
pub const SQLITE_IOERR_UNLOCK: c_int = SQLITE_IOERR | (8 << 8);
pub const SQLITE_IOERR_DELETE: c_int = SQLITE_IOERR | (10 << 8);
pub const SQLITE_IOERR_CHECKRESERVEDLOCK: c_int = SQLITE_IOERR | (14 << 8);
pub const SQLITE_IOERR_LOCK: c_int = SQLITE_IOERR | (15 << 8);
pub const SQLITE_IOERR_CLOSE: c_int = SQLITE_IOERR | (16 << 8);
pub const SQLITE_IOERR_SEEK: c_int = SQLITE_IOERR | (22 << 8);
pub const SQLITE_IOERR_DELETE_NOENT: c_int = SQLITE_IOERR | (23 << 8);
pub const SQLITE_CANTOPEN_FULLPATH: c_int = SQLITE_CANTOPEN | (3 << 8);

pub const SQLITE_OPEN_READONLY: c_int = 0x0000_0001;
pub const SQLITE_OPEN_READWRITE: c_int = 0x0000_0002;
pub const SQLITE_OPEN_CREATE: c_int = 0x0000_0004;
pub const SQLITE_OPEN_DELETEONCLOSE: c_int = 0x0000_0008;
pub const SQLITE_OPEN_EXCLUSIVE: c_int = 0x0000_0010;

pub const SQLITE_LOCK_NONE: c_int = 0;
pub const SQLITE_LOCK_SHARED: c_int = 1;
pub const SQLITE_LOCK_RESERVED: c_int = 2;
pub const SQLITE_LOCK_PENDING: c_int = 3;
pub const SQLITE_LOCK_EXCLUSIVE: c_int = 4;

pub const SQLITE_ACCESS_EXISTS: c_int = 0;
pub const SQLITE_ACCESS_READWRITE: c_int = 1;
pub const SQLITE_ACCESS_READ: c_int = 2;

pub const SQLITE_CONFIG_MALLOC: c_int = 4;
pub const SQLITE_CONFIG_MUTEX: c_int = 10;

pub const SQLITE_MUTEX_FAST: c_int = 0;
pub const SQLITE_MUTEX_RECURSIVE: c_int = 1;
/// The first of the static mutexes, SQLITE_MUTEX_STATIC_MAIN; the last is
/// SQLITE_MUTEX_STATIC_VFS3.
pub const SQLITE_MUTEX_STATIC_MAIN: c_int = 2;
pub const SQLITE_MUTEX_STATIC_VFS3: c_int = 13;

/// SQLITE_TRANSIENT: what a bound text or blob is, copied by SQLite
/// before the call answers.
pub const SQLITE_TRANSIENT: ?*const anyopaque = @ptrFromInt(@as(usize, @bitCast(@as(isize, -1))));

/// struct sqlite3_file: what an open file is to SQLite - its methods,
/// and after them the VFS's own (`szOsFile` bytes in all).
pub const File = extern struct {
    methods: ?*const IoMethods,
};

/// struct sqlite3_io_methods, version 1: no shared memory (WAL), no
/// mapping of the file.
pub const IoMethods = extern struct {
    version: c_int,
    close: *const fn (*File) callconv(.c) c_int,
    read: *const fn (*File, ?*anyopaque, c_int, i64) callconv(.c) c_int,
    write: *const fn (*File, ?*const anyopaque, c_int, i64) callconv(.c) c_int,
    truncate: *const fn (*File, i64) callconv(.c) c_int,
    sync: *const fn (*File, c_int) callconv(.c) c_int,
    file_size: *const fn (*File, *i64) callconv(.c) c_int,
    lock: *const fn (*File, c_int) callconv(.c) c_int,
    unlock: *const fn (*File, c_int) callconv(.c) c_int,
    check_reserved_lock: *const fn (*File, *c_int) callconv(.c) c_int,
    file_control: *const fn (*File, c_int, ?*anyopaque) callconv(.c) c_int,
    sector_size: *const fn (*File) callconv(.c) c_int,
    device_characteristics: *const fn (*File) callconv(.c) c_int,
    shm_map: ?*const anyopaque = null,
    shm_lock: ?*const anyopaque = null,
    shm_barrier: ?*const anyopaque = null,
    shm_unmap: ?*const anyopaque = null,
    fetch: ?*const anyopaque = null,
    unfetch: ?*const anyopaque = null,
};

/// struct sqlite3_vfs, version 2: the files, the clock, the randomness
/// and sleep; no extensions loaded from files.
pub const Vfs = extern struct {
    version: c_int,
    os_file_size: c_int,
    max_pathname: c_int,
    next: ?*Vfs = null,
    name: [*:0]const u8,
    app_data: ?*anyopaque = null,
    open: *const fn (*Vfs, ?[*:0]const u8, *File, c_int, ?*c_int) callconv(.c) c_int,
    delete: *const fn (*Vfs, [*:0]const u8, c_int) callconv(.c) c_int,
    access: *const fn (*Vfs, [*:0]const u8, c_int, *c_int) callconv(.c) c_int,
    full_pathname: *const fn (*Vfs, [*:0]const u8, c_int, [*]u8) callconv(.c) c_int,
    dl_open: ?*const anyopaque = null,
    dl_error: ?*const anyopaque = null,
    dl_sym: ?*const anyopaque = null,
    dl_close: ?*const anyopaque = null,
    randomness: *const fn (*Vfs, c_int, [*]u8) callconv(.c) c_int,
    sleep: *const fn (*Vfs, c_int) callconv(.c) c_int,
    current_time: *const fn (*Vfs, *f64) callconv(.c) c_int,
    get_last_error: *const fn (*Vfs, c_int, [*]u8) callconv(.c) c_int,
    current_time_int64: *const fn (*Vfs, *i64) callconv(.c) c_int,
};

/// struct sqlite3_mem_methods.
pub const MemMethods = extern struct {
    malloc: *const fn (c_int) callconv(.c) ?*anyopaque,
    free: *const fn (?*anyopaque) callconv(.c) void,
    realloc: *const fn (?*anyopaque, c_int) callconv(.c) ?*anyopaque,
    size: *const fn (?*anyopaque) callconv(.c) c_int,
    roundup: *const fn (c_int) callconv(.c) c_int,
    init: *const fn (?*anyopaque) callconv(.c) c_int,
    shutdown: *const fn (?*anyopaque) callconv(.c) void,
    app_data: ?*anyopaque = null,
};

/// A mutex, as SQLite has it from the methods: the library's.
pub const Mutex = opaque {};

/// struct sqlite3_mutex_methods.
pub const MutexMethods = extern struct {
    init: *const fn () callconv(.c) c_int,
    end: *const fn () callconv(.c) c_int,
    alloc: *const fn (c_int) callconv(.c) ?*Mutex,
    free: *const fn (?*Mutex) callconv(.c) void,
    enter: *const fn (?*Mutex) callconv(.c) void,
    try_enter: *const fn (?*Mutex) callconv(.c) c_int,
    leave: *const fn (?*Mutex) callconv(.c) void,
    held: *const fn (?*Mutex) callconv(.c) c_int,
    not_held: *const fn (?*Mutex) callconv(.c) c_int,
};

pub extern fn sqlite3_config(op: c_int, ...) c_int;
pub extern fn sqlite3_initialize() c_int;
pub extern fn sqlite3_shutdown() c_int;
pub extern fn sqlite3_vfs_register(vfs: *Vfs, make_default: c_int) c_int;
pub extern fn sqlite3_libversion() [*:0]const u8;

pub extern fn sqlite3_open_v2(name: [*:0]const u8, db: *?*sqlite3, flags: c_int, vfs: ?[*:0]const u8) c_int;
pub extern fn sqlite3_close(db: ?*sqlite3) c_int;
pub extern fn sqlite3_close_v2(db: ?*sqlite3) c_int;
pub extern fn sqlite3_get_clientdata(db: *sqlite3, name: [*:0]const u8) ?*anyopaque;
pub extern fn sqlite3_set_clientdata(db: *sqlite3, name: [*:0]const u8, data: ?*anyopaque, destructor: ?*const fn (?*anyopaque) callconv(.c) void) c_int;
pub extern fn sqlite3_db_handle(statement: *sqlite3_stmt) ?*sqlite3;
pub extern fn sqlite3_next_stmt(db: ?*sqlite3, statement: ?*sqlite3_stmt) ?*sqlite3_stmt;
pub extern fn sqlite3_errcode(db: ?*sqlite3) c_int;
pub extern fn sqlite3_errmsg(db: ?*sqlite3) [*:0]const u8;
pub extern fn sqlite3_errstr(code: c_int) [*:0]const u8;
pub extern fn sqlite3_last_insert_rowid(db: ?*sqlite3) i64;
pub extern fn sqlite3_changes64(db: ?*sqlite3) i64;
pub extern fn sqlite3_busy_timeout(db: ?*sqlite3, ms: c_int) c_int;

pub extern fn sqlite3_prepare_v2(db: ?*sqlite3, text: [*]const u8, length: c_int, statement: *?*sqlite3_stmt, tail: ?*?[*]const u8) c_int;
pub extern fn sqlite3_step(statement: ?*sqlite3_stmt) c_int;
pub extern fn sqlite3_reset(statement: ?*sqlite3_stmt) c_int;
pub extern fn sqlite3_clear_bindings(statement: ?*sqlite3_stmt) c_int;
pub extern fn sqlite3_finalize(statement: ?*sqlite3_stmt) c_int;

pub extern fn sqlite3_bind_int64(statement: ?*sqlite3_stmt, index: c_int, value: i64) c_int;
pub extern fn sqlite3_bind_double(statement: ?*sqlite3_stmt, index: c_int, value: f64) c_int;
pub extern fn sqlite3_bind_text(statement: ?*sqlite3_stmt, index: c_int, text: [*]const u8, length: c_int, destructor: ?*const anyopaque) c_int;
pub extern fn sqlite3_bind_blob(statement: ?*sqlite3_stmt, index: c_int, data: ?*const anyopaque, length: c_int, destructor: ?*const anyopaque) c_int;
pub extern fn sqlite3_bind_zeroblob(statement: ?*sqlite3_stmt, index: c_int, length: c_int) c_int;
/// The two result calls that take SQLITE_TRANSIENT, with the destructor
/// as a pointer of no type: -1 is no function's address.
pub extern fn sqlite3_result_text(context: ?*anyopaque, text: [*]const u8, length: c_int, destructor: ?*const anyopaque) void;
pub extern fn sqlite3_result_blob(context: ?*anyopaque, data: *const anyopaque, length: c_int, destructor: ?*const anyopaque) void;
pub extern fn sqlite3_bind_null(statement: ?*sqlite3_stmt, index: c_int) c_int;
pub extern fn sqlite3_bind_parameter_index(statement: ?*sqlite3_stmt, name: [*:0]const u8) c_int;
pub extern fn sqlite3_bind_parameter_count(statement: ?*sqlite3_stmt) c_int;

pub extern fn sqlite3_column_count(statement: ?*sqlite3_stmt) c_int;
pub extern fn sqlite3_column_name(statement: ?*sqlite3_stmt, column: c_int) ?[*:0]const u8;
pub extern fn sqlite3_column_type(statement: ?*sqlite3_stmt, column: c_int) c_int;
pub extern fn sqlite3_column_int64(statement: ?*sqlite3_stmt, column: c_int) i64;
pub extern fn sqlite3_column_double(statement: ?*sqlite3_stmt, column: c_int) f64;
pub extern fn sqlite3_column_text(statement: ?*sqlite3_stmt, column: c_int) ?[*:0]const u8;
pub extern fn sqlite3_column_blob(statement: ?*sqlite3_stmt, column: c_int) ?*const anyopaque;
pub extern fn sqlite3_column_bytes(statement: ?*sqlite3_stmt, column: c_int) c_int;
