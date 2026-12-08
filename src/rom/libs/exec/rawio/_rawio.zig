// SPDX-License-Identifier: MPL-2.0
//! RawDoFmt, the raw serial port (RawIOInit, RawPutChar, RawMayGetChar)
//! and kprintf.
//!
//! RawDoFmt is the system's one formatter: everything that prints in this
//! tree is built on it, so a conversion means the same thing in a shell
//! command, a device's error and a kernel panic. Its rules:
//!
//!   %[-][0][width][.limit][l|z]{d,D,u,U,x,X,s,c}
//!
//! - Hex is uppercase without leading zeros; 0 prints as "0".
//! - With zero fill, a "-" goes before the zeros: %03d of -5 is "-05".
//! - .limit cuts the text; a NULL %s prints nothing, not even padding.
//! - A %s's width and .limit count the cells its UTF-8 takes on a
//!   console - two for a wide character, none for a mark on the
//!   character before it - so a column lines up whatever a name is
//!   written in. A cut never ends inside a character, takes a
//!   character's marks with it, and leaves out a wide character that
//!   only half fits; a byte that is no UTF-8 is one cell, as text reads
//!   it.
//! - %c takes a code point and writes it in UTF-8, U+FFFD for a value
//!   that is none; its width counts the cells it takes.
//! - An unknown conversion prints its own character, so %% prints "%".
//! - The output function gets a final NUL, and RawDoFmt returns the data
//!   stream past the values it used.
//!
//! The data stream is this chip's:
//! - %d %u %x %c take 32 bits, with l 64 bits, with z a pointer's width
//!   (usize: 32 bits on the ESP32s, 64 on RV64). %s takes a pointer. The
//!   stream is packed and read with unaligned loads.
//! - A null output function stores the characters into put_ch_data as a
//!   buffer, which is how a string is formatted without writing a
//!   function for it.
//! - A format that ends in a lone "%" ends there rather than reading past
//!   the NUL.
//! - Left-justified text is padded with spaces even with the 0 flag,
//!   since zeros to the right of a number would change what it says.
//! - A null data stream gives 0 and null for every value rather than
//!   faulting, which keeps a bad format from taking the machine down.
//!
//! RawIOInit, RawPutChar and RawMayGetChar are the raw serial port: UART0,
//! polled, driven by exec itself (below; host tests put their stub into
//! `raw_io_hardware`). exec's init calls RawIOInit first of all, and until
//! then nothing goes out and nothing comes in - so a fault before that
//! point is silent.
//!
//! The port gets "\n" as "\r\n" and no NULs, so a terminal need not be in
//! any particular mode and RawDoFmt's terminating NUL costs nothing.
//! Where a line starts the time since the boot and the writer go in front
//! - `[  12.345678 exec] ` - the writer being the running task's name,
//! `int` in an interrupt, or `boot` before there are tasks. Every line,
//! its front included, is also kept in the system log (log/), from the
//! first byte on, whether or not the port is set up yet. RawPutFmt
//! formats as RawDoFmt does and writes what it makes; `kprintf` is the
//! same for kernel code, which may run before SysBase exists; RawPutChar
//! writes one character.
//!
//! **A line goes out whole.** A call holds what it formats until a line
//! is complete (`Line`), or as much of one as its room holds, then keeps
//! it in the log with its front in one hold of the ring, so that two
//! writers' lines never mix there, whichever cores they run on. A task
//! sends its lines to the port in its turn (`takePort`), which it waits
//! for while another task's line goes out: the port shows the lines in
//! the log's order. It takes the turn over from a holder that is not
//! running - one that sent last from the core the waiting task runs on,
//! or has sent nothing for MOST_STALL_US. What an interrupt writes, a
//! task that holds a spinlock or is between Disable and Enable, and
//! anything while an alert is shown or before exec runs, goes out at
//! once, without a turn, since nothing there may wait - its core may be
//! the one the holder needs - in the middle of a task's line, where one
//! is going out. A line a call leaves open - one without its "\n" - stays
//! its writer's: the writer's next call goes on with it, and another
//! writer's line closes it first, the rest following on a line of its
//! own.
//!
//! **A line has a level** (sdk/libs/exec/log.zig): one that starts with
//! `LOG_MARK` and a digit is at that level, any other is information. A
//! line below the level the log keeps goes nowhere - not to the port, not
//! to the log - and one that is not information gets its level's letter
//! after the front (`E: `, `W: `, `D: `). The mark is read where a call
//! starts a line, so a line's level comes with the call that writes it:
//! a mark that RawPutChar puts alone goes nowhere. While an alert is
//! shown every line goes out (`unfiltered`).
//!
//! **The USB console** gets a copy of what goes out (`mirror`) while the
//! log is wanted there and no driver has the port yet; usbserial.device
//! copies it from the log once it has (`LOGCTRL_USBPORT`).
//!
//! The calls are a file each in this folder; this file is everything else.
//! The formatter itself (`format`) and one character out on the raw port
//! (`putChar`) take no base, because `kprintf` uses them: it is the
//! kernel's own output, runs before SysBase exists and after the machine
//! has broken, and has no table to call through (codex rule 1). The
//! jump-table calls hand their work to them.
//!
//! **UART0** is the chip's hardware layer's console (`sdk.hardware.uart`:
//! `consoleInit`, `consolePut`, `consoleGet`), polled: exec needs a console
//! long before a device exists, and after the machine has stopped. Where
//! it is set up, it is set up as serial.device would set it, so
//! serial.device finds UART0 already running and leaves it alone, and the
//! two do not fight over the port.

const builtin = @import("builtin");
const sdk = @import("sdk");
// A character's cells, from unicode.library's tables: the raw output
// writes before any library is there, so it builds them in.
const unicode_tables = @import("unicode_tables");
const exec = @import("../exec.zig");
const _log = @import("../log/_log.zig");
const _interrupt = @import("../interrupt/_interrupt.zig");
const exec_base = @import("../exec_base.zig");

const PutChProc = sdk.exec.PutChProc;

/// What RawIOInit, RawPutChar and RawMayGetChar drive.
pub const RawIOHardware = struct {
    /// Set the port up (rate, frame).
    init: *const fn () void,
    put: *const fn (c: u8) void,
    /// A received character, or null if none is waiting.
    get: *const fn () ?u8,
};

/// exec's UART0 driver; in the host tests, nothing (or a test's stub).
pub var raw_io_hardware: RawIOHardware = if (builtin.is_test) no_raw_io else chip_raw_io;

/// Set by RawIOInit: before it, the raw port is silent.
pub var raw_ready = false;

/// Every line goes out, whatever its level: set while an alert is shown,
/// which must reach the port.
pub var unfiltered = false;

/// No hardware (host tests): output is dropped, and there is no input.
pub const no_raw_io: RawIOHardware = .{ .init = noInit, .put = noPut, .get = noGet };

/// UART0 as the chip's hardware layer drives it as the console.
pub const chip_raw_io: RawIOHardware = .{ .init = uart.consoleInit, .put = uart.consolePut, .get = uart.consoleGet };

/// The chip's own USB port, polled: what the ROM debugger talks on
/// beside UART0, since both boards' console is that port and a machine
/// that has stopped has no device to reach it through.
///
/// It is not what `RawPutChar` writes to. usbserial.device drives the
/// same registers while the system runs, and two writers on one FIFO
/// would tear each other's packets; the debugger takes it only with the
/// machine stopped, when nothing else is running. A machine under SBI or
/// PSCI firmware, or one started by UEFI, has no such port, and nothing
/// there.
pub const usb_jtag_raw_io: RawIOHardware = switch (sdk.hardware.chip) {
    .esp32s3, .esp32p4 => .{ .init = usbJtagInit, .put = usbJtagPut, .get = usbJtagGet },
    .rv64sbi, .a64psci, .a64v80, .x64uefi => no_raw_io,
};

fn noInit() void {}
fn noPut(_: u8) void {}
fn noGet() ?u8 {
    return null;
}

/// The USB console's copy set as the log's settings say: the port itself
/// while the log is wanted there and no driver has the port, else what
/// the board put there. An alert that took the port for itself puts it
/// back with this.
pub fn setMirror() void {
    mirror = if (_log.mirror_wanted and !_log.usb_taken and !builtin.is_test) &usb_jtag_raw_io else board_mirror;
}

/// A second port the raw output is copied to while this is set.
///
/// A Guru sets it to the chip's own USB port, so a board with one cable
/// - which is both of them - reads what happened. It is off the rest of
/// the time: usbserial.device drives the same registers while the system
/// runs, and two writers on one FIFO tear each other's packets. By the
/// time a dead-end alert sets it, nothing else is running.
pub var mirror: ?*const RawIOHardware = null;

/// The second place the kernel put the raw output while the machine has
/// one of its own: the screen a firmware lit, on a machine whose only
/// output that is. It is what the mirror falls back to, so the log's own
/// setting and an alert leave it where it was, and the kernel takes it
/// away when something else has the screen.
pub var board_mirror: ?*const RawIOHardware = null;

/// The board's second port, set or taken away.
pub fn setBoardMirror(second: ?*const RawIOHardware) void {
    board_mirror = second;
    setMirror();
}

// --- lines ------------------------------------------------------------------

/// The most of a line a call holds before it writes it: a longer one goes
/// out in parts this long, one after the other in the writer's turn.
const LINE_ROOM = 96;

/// The most of what goes in front of a part of a line: the newline that
/// closes another writer's line, the time, the writer and the letter.
const HEAD_ROOM = 80;

/// The writers that are no task: the boot, before exec runs, and an
/// interrupt, by its core's number after this. No task is at so low an
/// address.
const BOOT_WRITER: usize = 1;
const INTERRUPT_WRITER: usize = 2;
const FIRST_TASK_WRITER: usize = 0x100;

/// A line as one call writes it: held until it is complete, or its room
/// full, and then written (`flush`).
const Line = struct {
    bytes: [LINE_ROOM]u8 = undefined,
    length: usize = 0,
    /// Who writes it (`writerId`).
    writer: usize,
    /// Nothing of the line taken yet: its first character may be its mark.
    at_start: bool = true,
    /// The mark taken, the level's digit next.
    marked: bool = false,
    /// Its level: information, unless its mark says otherwise.
    level: u32 = sdk.exec.LOG_INFO,
    /// Below the level the log keeps: none of it goes anywhere.
    dropping: bool = false,
    /// Nothing of it written yet.
    first: bool = true,
    /// The port's turn taken for it (`takePort`).
    turn: bool = false,
};

/// What `format_string` makes of `data_stream`, written a whole line at a
/// time: RawPutFmt, and the kernel's kprintf and klog.
///
/// INPUTS:
/// - `format_string` - a RawDoFmt format.
/// - `data_stream` - its values, packed, as RawDoFmt takes them.
pub fn putFormat(format_string: [*:0]const u8, data_stream: ?*const anyopaque) void {
    var line: Line = .{ .writer = writerId() };
    _ = format(format_string, data_stream, &linePut, &line);
    finish(&line);
}

/// One character written at once: RawPutChar. A NUL goes nowhere, and a
/// mark alone neither.
///
/// INPUTS:
/// - `character` - the byte to send.
pub fn putChar(character: u8) void {
    var line: Line = .{ .writer = writerId() };
    take(&line, character);
    finish(&line);
}

/// `format`'s output function for a line.
fn linePut(character: u8, data: ?*anyopaque) callconv(.c) void {
    take(@ptrCast(@alignCast(data.?)), character);
}

/// The line's next character: its mark read at its start, a line at a
/// level the log does not keep left out, and the line written at its
/// "\n", or when its room is full.
fn take(line: *Line, character: u8) void {
    if (character == 0) return;
    if (line.marked) {
        line.marked = false;
        if (character >= '1' and character <= '4') {
            line.level = character - '0';
            begin(line);
            return;
        }
        // No level after the mark: the mark goes, the line is information.
        begin(line);
    } else if (line.at_start) {
        if (character == sdk.exec.log.LOG_MARK) {
            line.marked = true;
            return;
        }
        if (character != '\n') begin(line);
    }
    if (line.dropping) {
        if (character == '\n') line.* = .{ .writer = line.writer };
        return;
    }
    line.bytes[line.length] = character;
    line.length += 1;
    if (character == '\n') {
        flush(line, true);
    } else if (line.length == line.bytes.len) {
        flush(line, false);
    }
}

/// The line's first character taken: whether the log keeps its level.
fn begin(line: *Line) void {
    line.at_start = false;
    line.dropping = !unfiltered and line.level > _log.level;
}

/// The call's end: what the line holds written, open, and its turn given
/// back.
fn finish(line: *Line) void {
    if (line.length != 0) flush(line, false);
    if (line.turn) releasePort(line.writer);
}

/// What the line holds written - in its writer's turn on the port, taken
/// again where another task took it over meanwhile -, and the line done
/// where it `ends`.
fn flush(line: *Line, ends: bool) void {
    if (!line.turn or @atomicLoad(usize, &port_writer, .monotonic) != line.writer) line.turn = takePort(line.writer);
    write(line.writer, line.bytes[0..line.length], line.first, line.level, ends, line.turn);
    line.length = 0;
    line.first = false;
    if (!ends) return;
    if (line.turn) releasePort(line.writer);
    line.* = .{ .writer = line.writer };
}

/// Who has a line open in the log and on the port - its writer - or 0
/// where the next character starts one; and the writer whose open line
/// another's closed last, which its next part goes on with. Under the
/// ring's lock.
var open_by: usize = 0;
var cut_by: usize = 0;

/// What goes in front of a part of a line.
const Head = struct {
    bytes: [HEAD_ROOM]u8 = undefined,
    length: usize = 0,

    fn add(head: *Head, character: u8) void {
        if (head.length == head.bytes.len) return;
        head.bytes[head.length] = character;
        head.length += 1;
    }

    /// The letter of a level that is not information, and its colon.
    fn letter(head: *Head, level: u32) void {
        const name: u8 = switch (level) {
            sdk.exec.LOG_ERROR => 'E',
            sdk.exec.LOG_WARNING => 'W',
            sdk.exec.LOG_DEBUG => 'D',
            else => return,
        };
        head.add(name);
        head.add(':');
        head.add(' ');
    }
};

/// `format`'s output function for a line's front.
fn headPut(character: u8, data: ?*anyopaque) callconv(.c) void {
    if (character != 0) @as(*Head, @ptrCast(@alignCast(data.?))).add(character);
}

/// `piece`, a part of `writer`'s line - its first (`first`), at `level`,
/// the last where it `ends` -, kept in the log in one hold of the ring
/// with what goes in front of it, and sent, in the writer's turn where it
/// has one (`turn`): another writer's line open there closed first, and
/// the time, the writer and, on a line's first part, its level's letter
/// in front where a line starts. A line another writer closed goes on, on
/// a line of its own, with the time and the writer again; one whose rest
/// is its "\n" alone is done with nothing more.
fn write(writer: usize, piece: []const u8, first: bool, level: u32, ends: bool, turn: bool) void {
    var head: Head = .{};
    const newline_only = piece.len == 1 and piece[0] == '\n';
    const state = _log.lock();
    if (open_by != 0 and open_by != writer) {
        head.add('\n');
        cut_by = open_by;
        open_by = 0;
    }
    const starts = first and cut_by != writer;
    if (cut_by == writer) cut_by = 0;
    if (open_by == 0 and newline_only and !starts) {
        _log.unlock(state);
        return;
    }
    // A blank line has nothing in front of it either.
    if (open_by == 0 and !newline_only) {
        linePrefix(&head);
        if (starts) head.letter(level);
    }
    _log.keepHeld(head.bytes[0..head.length]);
    _log.keepHeld(piece);
    open_by = if (ends) 0 else writer;
    _log.unlock(state);
    send(head.bytes[0..head.length], turn);
    send(piece, turn);
}

/// A line's time and writer, `[  12.345678 exec] `, into `head`. The ring
/// is held, so the task is not moved to another core meanwhile.
fn linePrefix(head: *Head) void {
    const us = _log.clock();
    const name: [*:0]const u8 = if (!exec.initialized)
        "boot"
    else if (exec.SysBase.cpu().int_depth != 0)
        "int"
    else
        exec.SysBase.cpu().this_task.node.name orelse "?";
    const stream = sdk.exec.fmtStream(.{ us / 1_000_000, us % 1_000_000, name });
    comptime sdk.exec.checkFormat("[%4ld.%06ld %.24s] ", @TypeOf(.{ @as(u64, 0), @as(u64, 0), name }));
    _ = format("[%4ld.%06ld %.24s] ", &stream, &headPut, head);
}

/// Who writes: the running task, an interrupt on its core, or the boot.
/// Read with the core's interrupts masked, so that a task moved to
/// another core in between does not read the task that runs here now.
fn writerId() usize {
    if (!exec.initialized) return BOOT_WRITER;
    const state = _interrupt.mask();
    defer _interrupt.unmask(state);
    const cpu = exec.SysBase.cpu();
    if (cpu.int_depth != 0) return INTERRUPT_WRITER + exec_base.coreId();
    return @intFromPtr(cpu.this_task);
}

/// Characters out to the mirror and the port, "\n" as "\r\n"; by the
/// task that has the turn (`turn`), each with the core it is sent from.
fn send(bytes: []const u8, turn: bool) void {
    for (bytes) |character| {
        if (mirror) |second| {
            if (character == '\n') second.put('\r');
            second.put(character);
        }
        if (raw_ready) {
            if (character == '\n') raw_io_hardware.put('\r');
            raw_io_hardware.put(character);
        }
        @atomicStore(u32, &port_sent, port_sent +% 1, .monotonic);
        if (turn) @atomicStore(u32, &port_core, exec_base.coreId(), .monotonic);
    }
}

// --- the port's turn ----------------------------------------------------------

/// The task whose lines go out on the port, or 0: one task's at a time,
/// so that a line goes out whole. Internal memory (.bss), where the
/// compare-and-set is atomic.
var port_writer: usize = 0;

/// Counts the characters sent: a task waiting for the turn that sees it
/// stand still takes the turn over.
var port_sent: u32 = 0;

/// The core the task that has the turn sent from last, or took it on: a
/// task waiting on that core knows the holder is not running.
var port_core: u32 = 0;

/// How many looks of a waiting task go by between two that read its own
/// core: each masks the core's interrupts for a moment, which an
/// emulator makes dear.
const CORE_LOOKS = 256;

/// How long the port stands still before a waiting task takes the turn
/// from its holder - one moved off its core and not run since, or ended
/// -, in microseconds; and in looks, where the machine has no clock.
const MOST_STALL_US = 20_000;
const MOST_STALL_LOOKS = 50_000_000;

/// The port's turn for `writer`, a task: waited for while another task's
/// line goes out, and taken over from a holder that is not running - one
/// that sent last from the core this task runs on, or has sent nothing
/// for MOST_STALL_US. False, and nothing taken, where nothing may wait or
/// nothing has to: in an interrupt, in a task that holds a spinlock or is
/// between Disable and Enable, while an alert is shown, before exec runs,
/// and for the task that has the turn already - a line written while its
/// own goes out.
fn takePort(writer: usize) bool {
    if (writer < FIRST_TASK_WRITER or unfiltered) return false;
    var holder = @atomicLoad(usize, &port_writer, .monotonic);
    if (holder == writer or !mayWait()) return false;
    var sent = @atomicLoad(u32, &port_sent, .monotonic);
    var since = _log.clock();
    var looks: u32 = 0;
    var rounds: u32 = 0;
    while (true) : (rounds +%= 1) {
        if (holder == 0) {
            holder = @cmpxchgWeak(usize, &port_writer, 0, writer, .acquire, .monotonic) orelse return turnTaken();
            continue;
        }
        const now = @atomicLoad(u32, &port_sent, .monotonic);
        if (now != sent) {
            sent = now;
            since = _log.clock();
            looks = 0;
        } else {
            looks += 1;
        }
        const stalled = looks != 0 and (_log.clock() -% since > MOST_STALL_US or looks > MOST_STALL_LOOKS);
        if (stalled or (rounds % CORE_LOOKS == 0 and holderHere())) {
            holder = @cmpxchgStrong(usize, &port_writer, holder, writer, .acquire, .monotonic) orelse return turnTaken();
            continue;
        }
        holder = @atomicLoad(usize, &port_writer, .monotonic);
    }
}

/// The turn just taken, on the core the task runs on now.
fn turnTaken() bool {
    @atomicStore(u32, &port_core, exec_base.coreId(), .monotonic);
    return true;
}

/// Whether the running task may wait for the turn: one its core may
/// switch away from, holding no spinlock and not between Disable and
/// Enable. One that may not would spin while the task that has the turn
/// could be the one its core is kept from running.
fn mayWait() bool {
    const state = _interrupt.mask();
    defer _interrupt.unmask(state);
    const cpu = exec.SysBase.cpu();
    return cpu.hold_count == 0 and cpu.id_nest_cnt < 0;
}

/// Whether the task that has the turn sent last from the core the caller
/// runs on - so that it is not running, since the caller is. Read with
/// the core's interrupts masked, so that the caller is not moved between
/// the two reads.
fn holderHere() bool {
    const state = _interrupt.mask();
    defer _interrupt.unmask(state);
    return @atomicLoad(u32, &port_core, .monotonic) == exec_base.coreId();
}

/// `writer`'s turn given back - unless another task took it over.
fn releasePort(writer: usize) void {
    _ = @cmpxchgStrong(usize, &port_writer, writer, 0, .release, .monotonic);
}

/// For the host tests: the turn given to a holder that sends nothing,
/// which sent last from `core`, and who has it.
pub fn setStalledHolder(holder: usize, core: u32) void {
    if (!builtin.is_test) @compileError("for the host tests");
    port_writer = holder;
    port_core = core;
}
pub fn portHolder() usize {
    if (!builtin.is_test) @compileError("for the host tests");
    return port_writer;
}

/// kprintf for kernel code: `format_string` with `args` (checked at compile
/// time, as sdk.exec.kprintf's) through the formatter, each line written
/// whole.
///
/// INPUTS:
/// - `format_string` - a RawDoFmt format.
/// - `args` - a tuple of the values.
pub fn kprintf(comptime format_string: [:0]const u8, args: anytype) void {
    comptime sdk.exec.checkFormat(format_string, @TypeOf(args));
    const stream = sdk.exec.fmtStream(args);
    // Direct, not through the table: kprintf is the kernel's own output
    // and runs before SysBase exists and after the machine has broken,
    // where there is no table to call through (codex rule 1).
    putFormat(format_string, &stream);
}

/// kprintf at a level of the system log (sdk.exec.LOG_*): the line is
/// marked with it, and goes nowhere while the log keeps a higher level.
///
/// INPUTS:
/// - `level` - the line's level.
/// - `format_string` - a RawDoFmt format, one line.
/// - `args` - a tuple of the values.
pub fn klog(comptime level: u32, comptime format_string: [:0]const u8, args: anytype) void {
    kprintf(sdk.exec.log.levelMark(level) ++ format_string, args);
}

/// The characters of a NUL-terminated string, without it.
///
/// INPUTS:
/// - `text` - the string.
fn span(text: [*:0]const u8) []const u8 {
    var length: usize = 0;
    while (text[length] != 0) length += 1;
    return text[0..length];
}

// --- the formatter ----------------------------------------------------------

/// Where the characters go: the output function, or with none, the buffer
/// put_ch_data points to.
const Output = struct {
    proc: ?PutChProc,
    data: ?*anyopaque,

    fn put(out: *Output, character: u8) void {
        if (out.proc) |proc| return proc(character, out.data);
        const buffer: [*]u8 = @ptrCast(out.data orelse return);
        buffer[0] = character;
        out.data = buffer + 1;
    }

    fn repeat(out: *Output, character: u8, count: usize) void {
        for (0..count) |_| out.put(character);
    }
};

/// The next value of type T from the data stream (0 without one).
fn next(comptime T: type, data: *?[*]const u8) T {
    const at = data.* orelse return 0;
    data.* = at + @sizeOf(T);
    return @as(*align(1) const T, @ptrCast(at)).*;
}

/// A decimal number in the format: width or limit.
///
/// INPUTS:
/// - `cursor` - where the digits start; moved past them.
fn number(cursor: *[*:0]const u8) usize {
    var value: usize = 0;
    while (cursor.*[0] >= '0' and cursor.*[0] <= '9') : (cursor.* += 1) {
        value = value *% 10 +% (cursor.*[0] - '0');
    }
    return value;
}

/// `value` in `radix` at the end of `buffer`, uppercase, with a "-" in
/// front when `negative`.
fn digits(buffer: []u8, value: u64, radix: u8, negative: bool) []const u8 {
    var index = buffer.len;
    var rest = value;
    while (true) {
        index -= 1;
        buffer[index] = "0123456789ABCDEF"[@intCast(rest % radix)];
        rest /= radix;
        if (rest == 0) break;
    }
    if (negative) {
        index -= 1;
        buffer[index] = '-';
    }
    return buffer[index..];
}

/// How many cells of a console `text`'s UTF-8 takes.
fn cells(text: []const u8) usize {
    var count: usize = 0;
    var at: usize = 0;
    while (at < text.len) count += unicode_tables.width(sdk.utility.utf8.next(text, &at));
    return count;
}

/// The bytes of `text` that fit `count` cells: whole characters, each
/// with the marks written on it, and no wide one that only half fits.
fn firstCells(text: []const u8, count: usize) usize {
    var taken: usize = 0;
    var at: usize = 0;
    while (at < text.len) {
        var after = at;
        const wide = unicode_tables.width(sdk.utility.utf8.next(text, &after));
        if (taken + wide > count) break;
        taken += wide;
        at = after;
    }
    return at;
}

/// RawDoFmt's work, with no base: `kprintf` formats with it before there
/// is an ExecBase. Formats `format_string` with the values in `data_stream`
/// and hands the characters to `put_ch_proc` (with `put_ch_data`), then a
/// NUL.
///
/// INPUTS:
/// - `format_string` - the format; the rules are in the file header.
/// - `data_stream` - the values, packed; null gives 0 and null for each.
/// - `put_ch_proc` - where the characters go; null stores them into
///   `put_ch_data` as a buffer.
/// - `put_ch_data` - handed to `put_ch_proc`, or the buffer.
///
/// RESULT:
/// The data stream past the values it used.
pub fn format(format_string: [*:0]const u8, data_stream: ?*const anyopaque, put_ch_proc: ?PutChProc, put_ch_data: ?*anyopaque) ?*const anyopaque {
    var out: Output = .{ .proc = put_ch_proc, .data = put_ch_data };
    var data: ?[*]const u8 = @ptrCast(data_stream);
    var cursor = format_string;
    while (cursor[0] != 0) {
        const character = cursor[0];
        cursor += 1;
        if (character != '%') {
            out.put(character);
            continue;
        }
        var left = false;
        if (cursor[0] == '-') {
            left = true;
            cursor += 1;
        }
        const zero = cursor[0] == '0';
        const width = number(&cursor);
        var limit: usize = 0;
        if (cursor[0] == '.') {
            cursor += 1;
            limit = number(&cursor);
        }
        // l: 64 bits; z: a usize, which is 64 bits where pointers are.
        const long = cursor[0] == 'l' or (cursor[0] == 'z' and @sizeOf(usize) == 8);
        if (cursor[0] == 'l' or cursor[0] == 'z') cursor += 1;
        const conversion = cursor[0];
        if (conversion == 0) break;
        cursor += 1;

        var buffer: [24]u8 = undefined; // a 64-bit number: 20 digits and a sign
        var text: []const u8 = switch (conversion) {
            'd', 'D' => signed: {
                const value: i64 = if (long) next(i64, &data) else next(i32, &data);
                break :signed digits(&buffer, @abs(value), 10, value < 0);
            },
            'u', 'U' => digits(&buffer, if (long) next(u64, &data) else next(u32, &data), 10, false),
            'x', 'X' => digits(&buffer, if (long) next(u64, &data) else next(u32, &data), 16, false),
            'c' => char: {
                const code: u64 = if (long) next(u64, &data) else next(u32, &data);
                const code_point: u32 = if (code > sdk.utility.utf8.last) sdk.utility.utf8.replacement else @intCast(code);
                break :char buffer[0..sdk.utility.utf8.encode(code_point, buffer[0..4])];
            },
            's' => span(@as(?[*:0]const u8, @ptrFromInt(next(usize, &data))) orelse continue),
            else => {
                out.put(conversion);
                continue;
            },
        };
        const by_character = conversion == 's' or conversion == 'c';
        if (by_character) {
            if (limit != 0) text = text[0..firstCells(text, limit)];
        } else if (limit != 0 and limit < text.len) text = text[0..limit];
        const pad = width -| if (by_character) cells(text) else text.len;
        if (left) {
            for (text) |character_out| out.put(character_out);
            out.repeat(' ', pad);
            continue;
        }
        if (zero and text.len != 0 and text[0] == '-') {
            out.put('-');
            text = text[1..];
        }
        out.repeat(if (zero) '0' else ' ', pad);
        for (text) |character_out| out.put(character_out);
    }
    out.put(0);
    return data;
}

// --- the chip's own USB port ----------------------------------------------

const reg = sdk.hardware.mmio.reg;
const uart = sdk.hardware.uart;

// The chip's own USB port, polled. The boot ROM has already set it up -
// its own messages come out of it - so there is nothing to start.

const usj = sdk.hardware.usb_serial_jtag;

fn usbJtagInit() void {}

/// Whether a host took the last byte; cleared when a wait for room ran
/// out.
var usb_jtag_heard = true;

/// One byte into the FIFO, and the packet sent at once: a debugger types
/// a character at a time and a reply held back for a full packet would
/// never appear.
///
/// A host that is not listening fills the FIFO and never drains it, so
/// the wait is bounded and the byte is dropped rather than stopping a
/// machine that is already stopped. After one wait that ran out the port
/// counts as unheard: bytes are dropped at once, without waiting each one
/// out, until the FIFO has room again.
fn usbJtagPut(character: u8) void {
    if (!usb_jtag_heard) {
        if (reg(usj.EP1_CONF).* & usj.EP1_IN_EP_DATA_FREE == 0) return;
        usb_jtag_heard = true;
    }
    var spins: u32 = 0;
    while (reg(usj.EP1_CONF).* & usj.EP1_IN_EP_DATA_FREE == 0) : (spins += 1) {
        if (spins > 200_000) {
            usb_jtag_heard = false;
            return;
        }
    }
    reg(usj.EP1).* = character;
    reg(usj.EP1_CONF).* = usj.EP1_WR_DONE;
}

fn usbJtagGet() ?u8 {
    if (reg(usj.EP1_CONF).* & usj.EP1_OUT_EP_DATA_AVAIL == 0) return null;
    return @truncate(reg(usj.EP1).*);
}

// --- tests (host: ./zig build test) -----------------------------------------

const std = @import("std");
const testing = std.testing;
const native_endian = @import("builtin").cpu.arch.endian();

/// The formatter into a buffer, for the test below: the characters, and
/// how many NULs came.
const FmtSink = struct {
    var buffer: [128]u8 = undefined;
    var len: usize = 0;
    var nuls: u32 = 0;

    fn put(c: u8, _: ?*anyopaque) callconv(.c) void {
        if (c == 0) {
            nuls += 1;
            return;
        }
        buffer[len] = c;
        len += 1;
    }

    fn run(format_string: [*:0]const u8, args: anytype) []const u8 {
        len = 0;
        nuls = 0;
        const stream = sdk.exec.fmtStream(args);
        _ = format(format_string, &stream, &put, null);
        return buffer[0..len];
    }
};

test "format: conversions, width and fill, odd formats, the stream, a buffer, unaligned values" {
    const f = FmtSink.run;
    // Conversions take 32 bits, with l 64.
    {
        try testing.expectEqualStrings("-42 42 2A x", f("%d %u %x %c", .{ @as(i32, -42), @as(u32, 42), @as(u32, 42), @as(u8, 'x') }));
        try testing.expectEqualStrings("-42 42 2A", f("%D %U %X", .{ @as(i32, -42), @as(u32, 42), @as(u32, 42) }));
        try testing.expectEqualStrings("-2147483648 4294967295 DEADBEEF", f("%d %u %x", .{ @as(i32, std.math.minInt(i32)), @as(u32, std.math.maxInt(u32)), @as(u32, 0xDEADBEEF) }));
        try testing.expectEqualStrings("-5000000000 18446744073709551615 100000000", f("%ld %lu %lx", .{ @as(i64, -5_000_000_000), @as(u64, std.math.maxInt(u64)), @as(u64, 0x1_0000_0000) }));
        try testing.expectEqualStrings("0 0", f("%x %d", .{ @as(u32, 0), @as(i32, 0) }));
        // z: a usize, whatever its width here.
        try testing.expectEqualStrings("0000ABCD 7 -1", f("%08zx %zu %zd", .{ @as(usize, 0xABCD), @as(usize, 7), @as(isize, -1) }));
        try testing.expectEqualStrings("name: exec", f("name: %s", .{"exec"}));
        try testing.expectEqual(@as(u32, 1), FmtSink.nuls); // the final NUL
    }
    // Width, zero fill, left justification, limit.
    {
        try testing.expectEqualStrings("[   42]", f("[%5d]", .{@as(u32, 42)}));
        try testing.expectEqualStrings("[42   ]", f("[%-5d]", .{@as(u32, 42)}));
        try testing.expectEqualStrings("[00042]", f("[%05d]", .{@as(u32, 42)}));
        try testing.expectEqualStrings("[-05]", f("[%03d]", .{@as(i32, -5)})); // the sign before the zeros
        try testing.expectEqualStrings("[5    ]", f("[%-05d]", .{@as(u32, 5)}));
        try testing.expectEqualStrings("[ab]", f("[%.2s]", .{"abcd"}));
        try testing.expectEqualStrings("[    ab]", f("[%6.2s]", .{"abcd"}));
        try testing.expectEqualStrings("[12]", f("[%1d]", .{@as(u32, 12)})); // too narrow: the whole number
        try testing.expectEqualStrings("[]", f("[%5s]", .{null})); // NULL: no padding either
        // A string's width and limit count the cells it takes.
        try testing.expectEqualStrings("[Grüße  ]", f("[%-7s]", .{"Grüße"}));
        try testing.expectEqualStrings("[  日本]", f("[%6s]", .{"日本"}));
        try testing.expectEqualStrings("[日本.txt  ]", f("[%-10s]", .{"日本.txt"}));
        try testing.expectEqualStrings("[Grü]", f("[%.3s]", .{"Grüße"}));
        // A wide character that only half fits is left out.
        try testing.expectEqualStrings("[\u{1F600}x  ]", f("[%-5.3s]", .{"\u{1F600}xyz"}));
        try testing.expectEqualStrings("[日 ]", f("[%-3.3s]", .{"日本"}));
        // A mark takes no cell and goes with its character: मुँह is two
        // cells, e with an acute one.
        try testing.expectEqualStrings("[मुँह  ]", f("[%-4s]", .{"मुँह"}));
        try testing.expectEqualStrings("[e\u{301}]", f("[%.1s]", .{"e\u{301}x"}));
        try testing.expectEqualStrings("[ 日]", f("[%3c]", .{@as(u32, 0x65E5)}));
        // %c: a code point in UTF-8, as wide as its cells.
        try testing.expectEqualStrings("[€|ä|\u{1F600}|\u{FFFD}|\u{FFFD}]", f("[%c|%c|%c|%c|%lc]", .{ @as(u32, 0x20AC), @as(u32, 0xE4), @as(u32, 0x1F600), @as(u32, 0xD800), @as(u64, 0x1_0000_0000) }));
        try testing.expectEqualStrings("[  €|ä  ]", f("[%3c|%-3c]", .{ @as(u32, 0x20AC), @as(u32, 0xE4) }));
    }
    // %%, unknown conversions, a % at the end.
    {
        try testing.expectEqualStrings("100%", f("100%%", .{}));
        try testing.expectEqualStrings("q 7", f("%q %d", .{@as(u32, 7)}));
        try testing.expectEqualStrings("a", f("a%", .{}));
        try testing.expectEqualStrings("a", f("a%-5l", .{}));
        try testing.expectEqual(@as(u32, 1), FmtSink.nuls);
    }
    // Returns the stream past the values it used.
    {
        const stream = sdk.exec.fmtStream(.{ @as(u32, 1), @as(u32, 2) });
        const rest = format("%d", &stream, &FmtSink.put, null);
        try testing.expectEqual(@as(?*const anyopaque, @ptrCast(&stream[4])), rest);
        // No stream: every value is 0 (and a %s NULL).
        FmtSink.len = 0;
        try testing.expectEqual(@as(?*const anyopaque, null), format("%d%s", null, &FmtSink.put, null));
        try testing.expectEqualStrings("0", FmtSink.buffer[0..FmtSink.len]);
    }
    // Without an output function it fills put_ch_data.
    {
        const stream = sdk.exec.fmtStream(.{ @as(i32, -3), "ok" });
        var out: [16]u8 = @splat(0xAA);
        _ = format("n=%d %s", &stream, null, &out);
        try testing.expectEqualStrings("n=-3 ok", std.mem.sliceTo(&out, 0));
        try testing.expectEqual(@as(u8, 0xAA), out[8]); // the NUL at 7, nothing after
    }
    // A 64-bit value right after a 32-bit one (unaligned).
    {
        const stream = sdk.exec.fmtStream(.{ @as(u32, 7), @as(u64, 0x1122334455667788) });
        var hand: [12]u8 = undefined;
        std.mem.writeInt(u32, hand[0..4], 7, native_endian);
        std.mem.writeInt(u64, hand[4..12], 0x1122334455667788, native_endian);
        try testing.expectEqualSlices(u8, &hand, &stream);
        FmtSink.len = 0;
        _ = format("%d %lx", &stream, &FmtSink.put, null);
        try testing.expectEqualStrings("7 1122334455667788", FmtSink.buffer[0..FmtSink.len]);
    }
}
