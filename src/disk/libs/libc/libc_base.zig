// SPDX-License-Identifier: MIT
//! libc.library's two bases. The library's own (`RootBase`) is the one on
//! exec's list, which nobody is handed: it holds what every opener
//! shares. Open answers each opener a `LibCBase` - the same jump table in
//! front of it, and behind it the state C keeps in globals: errno, the
//! heap, the streams, the random sequence.

const sdk = @import("sdk");
const exec = sdk.exec;
const libc = sdk.libc;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const _heap = @import("memory/_heap.zig");
const _stream = @import("stdio/_stream.zig");
const _time = @import("time/_time.zig");
const _signal = @import("signal/_signal.zig");
const _fd = @import("posix/_fd.zig");

/// The library itself: on exec's list, opened by nobody directly.
pub const RootBase = extern struct {
    lib: exec.Library,
    sys_base: *ExecBase,
    /// What LoadSeg made, handed back at the expunge.
    seg_list: ?*anyopaque = null,
    /// dos.library, opened at init and closed at the expunge.
    dos: ?*DosBase = null,
};

/// An opener's base: what a C program's globals would hold.
pub const LibCBase = extern struct {
    lib: exec.Library,
    root: *RootBase,
    sys_base: *ExecBase,
    dos: *DosBase,
    /// The task that opened it: its Input() and Output() are the
    /// standard streams.
    task: *exec.Task,
    /// errno.
    errno_value: c_int = 0,
    /// `rand`'s sequence: `stdlib/rand.zig`'s.
    random: u64 = 1,
    /// Where `strtok` goes on: `string/strtok.zig`'s.
    token: ?[*:0]u8 = null,
    /// What `atexit` was handed, in the order it was: `context/atexit.zig`'s.
    exit_handlers: [libc.ATEXIT_MAX]?libc.ExitFn = @splat(null),
    exit_count: usize = 0,
    /// What `getenv` has handed out: `stdlib/`'s own, null until it
    /// keeps something.
    environment: ?*anyopaque = null,
    /// malloc's pool: `memory/_heap.zig`'s.
    heap: _heap.Heap = .{},
    /// The streams open, the standard three among them:
    /// `stdio/_stream.zig`'s.
    streams: _stream.Streams = .{},
    /// The zone, the clocks' device and library, and what `gmtime` and
    /// `asctime` answer the address of: `time/_time.zig`'s.
    time: _time.State = .{},
    /// What each signal does, and the program's way out:
    /// `signal/_signal.zig`'s.
    signals: _signal.State = .{},
    /// The descriptors open, and what POSIX's files keep for the opener:
    /// `posix/_fd.zig`'s.
    posix: _fd.Posix = .{},
    /// What 1.1's wide characters, temporary files, `setenv` and
    /// `at_quick_exit` keep: `context/_more.zig`'s.
    more: @import("context/_more.zig").State = .{},
};

pub fn rootBase(lib: *exec.Library) *RootBase {
    return @fieldParentPtr("lib", lib);
}

pub fn libcBase(lib: *exec.Library) *LibCBase {
    return @fieldParentPtr("lib", lib);
}
