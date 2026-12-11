// SPDX-License-Identifier: MPL-2.0
//! exec's ROM tag, and the init routine it names.
//!
//! The bootstrap (src/bootstrap.zig) finds the tag by its name, builds
//! exec.library from its InitTable - the jump table is exec_lvo.zig's - and
//! calls `initExec`, which makes the rest of the machine: the lists, exec
//! on the library list, the memory handler, the boot and idle tasks, and
//! then the system start: the ROM scan, the exec task and the residents of
//! each start class.
//!
//! The tag is an export in `.resident`, found there by its address, so
//! whoever compares a tag with it takes it from this file.

const std = @import("std");
const sdk = @import("sdk");
const exec = @import("exec.zig");
const exec_lvo = @import("exec_lvo.zig");
const _library = @import("library/_library.zig");
const _resident = @import("resident/_resident.zig");
const _task = @import("task/_task.zig");
const _workers = @import("task/_workers.zig");
const _locks = @import("locks/_locks.zig");

const ExecBase = exec.ExecBase;
const InitTable = sdk.exec.InitTable;
const Library = sdk.exec.Library;
const Resident = sdk.exec.Resident;
const vec = sdk.exec.vec;

/// What exec is on the library list as, and what `OpenLibrary` finds it
/// by. Nothing opens it in practice - every module is handed SysBase - but
/// it is on the list like everything else.
pub const LIBRARY_NAME = "exec.library";
pub const LIBRARY_VERSION = 1;
/// 1: end hooks in the TCB (AddTaskEndHook, RemTaskEndHook), run by
/// RemTask. 2: the system log's levels and settings (LogControl), its
/// ring as large as the board says, six followers. 3: spinlocks
/// (InitLock, AcquireLock, AttemptLock, ReleaseLock) and their rules,
/// checked on every call; the semaphores, the memory and the ports kept
/// under exec's own locks. 4: the second
/// core - its own state, its own dispatcher, HoldOtherCores and
/// ReleaseOtherCores, SetTaskAffinity and CoreTask. 5: each core's time
/// in tasks, idle and in interrupts (ReadCoreTimes). 6: every list under a
/// lock of its own - LockExecList and UnlockExecList for a program that
/// walks one, a library's own lock and pin around its vectors,
/// DetachLibrary - SetTaskEndMsg and RemoveMsg, and Forbid and Permit gone.
/// 7: SafePutToPort. 8: DoIO and SendIO keep the command's flags. 9: on a
/// RISC-V chip, every core fences its instruction fetch after the
/// instruction caches are invalidated (CacheClearU, CacheClearE). 10:
/// each task's own time (Task.timeRun), counted as the cores' are. 11:
/// every block has an owner (MemBlock), BeginSystemMemory,
/// EndSystemMemory, SetMemOwner, and memory debugging. 12: a task's end
/// gives back its semaphores (Task.holds) and its private memory; Kill
/// (the Software Failure requester, now exec's on every chip); MemDebug,
/// and memory debugging from the start (BOOTF_MEMDEBUG). 13: CopyMem,
/// CopyMemQuick and SetMem a word at a time, shifting where the two
/// areas are differently aligned; they are the kernel's memcpy, memmove
/// and memset, and a program's. 14: waitables - SignalWaitable,
/// ResetWaitable, and WaitForAny, which waits for any of several and for
/// no longer than it is told. 15: ShareWork, a job done by a worker task
/// on each core at once; CacheClearE, CachePreDMA and CachePostDMA share
/// a long range between them where the cores each drive the cache
/// controller, and on the JH7110 CacheClearE writes a range back once,
/// since its write-back drops the lines as well. 16: the Software Failure
/// requester's screen is brought in front of the others. 17: the ROM
/// debugger runs on a stack of its own and lists exec's lists - the rows
/// `s3>` shows, read with no lock and every node checked. 18: a released
/// semaphore's grant is the last thing the releaser touches of the
/// waiter's request, which is on the waiter's stack; a task alone on its
/// core has its stack checked as each slice ends, as a switch would. 19:
/// on an AArch64 machine whose devices see the caches (SYSTAG_DmaCoherent,
/// QEMU's virt), CacheClearE, CachePreDMA and CachePostDMA leave the data
/// caches alone. 20: on a RISC-V machine only the sources its PLIC has
/// (SYSTAG_PlicSources) are set up and taken - QEMU's virt's 95, not the
/// JH7110's 136. 21: a core parks for another's hold with its interrupts
/// masked whatever the spin that asked had, so a task in AcquireLock's
/// spin is not switched away inside the park and counted as parked - the
/// machine stuck in ReleaseOtherCores, with flash.device's writes on
/// QEMU's virt. 22: a semaphore's state is one word: one that can be had
/// at once is taken and given back with a compare-and-swap on it, without
/// exec's semaphore lock, which only queueing and handing on take -
/// 1714 cycles for an Obtain and Release with nothing in the way, and
/// twice that with the cores busy, before; Procure's grants are counted
/// in a table of their own (`Task.bid_holds`). 23: a spinlock is taken in
/// one stretch with the core's interrupts masked and given back in
/// another - it was five, each two calls through the interrupt table -
/// and exec's locks, Disable, Enable, FindTask and the cache calls mask
/// inline; a task's table of holds is kept packed, so a search ends at
/// its first free entry. 24: DeletePool lets go of the pool's lock before
/// it frees the pool - the hold stayed on the caller's table naming freed
/// memory, and the task's end "gave it back", writing into whatever had
/// the memory by then. 25: the segments an Expunge hands back when its
/// module goes - at its last close, at the close of an opener's own base,
/// in the low-memory flush - go to ramlib.library's UnLoadModule, which
/// unloads them; exec dropped them, and every disk module that went left
/// its code in memory. 26: a core that leaves a task behind - ended, or
/// stopped for RemTask - pokes itself, so the next exception exit frees it
/// at once: a task's end was heard up to a tick late, 4.3 ms on the VF2,
/// and is now in 14 us; a process's in 71 us rather than 6.8 ms. 27:
/// PostWork - a job run beside its poster on another core's worker, and
/// replied when done; the workers take posted jobs by priority, ShareWork
/// hands parts to the idle ones only, and their stacks are the standard
/// (32 KiB on 64-bit). 28: x86-64 - the core's number from the segment
/// register the machine keeps it in, the interrupt flag masked and
/// unmasked in its own place, caches that need nothing said about them,
/// the Guru's backtrace by frame pointers, and the debug shell's own
/// instruction to fault on. 29: the core a task keeps to is a number of
/// its own (`Task.core`, `SetTaskAffinity`, `ANY_CORE`) rather than flags
/// in its flags byte, so no machine has more cores than a task can name.
/// 30: each core's state is cut beside exec's base as it is built, one for
/// every core the kernel found, in place of an array of a fixed size -
/// with the raw port's line and the cache engine's figures in it, which
/// were arrays of their own - so what exec keeps is what the machine has.
/// 31: every core has ready and waiting lists of its own, under a lock of
/// its own, in place of the one ready list every core shared under
/// Disable - a task is on the lists of the core that owns it, a core with
/// nothing worth running takes the best task it may run from another's
/// (LockCoreTasks answers one core's), and the two numbers that named the
/// machine's ready and waiting lists answer no list now. So a signal to a
/// task waits only for the core that owns it, and a core choosing what to
/// run next waits for no handler and for no other core's signal.
/// 37: a `%s`'s width and limit, and a `%c`'s width, count the cells the
/// text takes on a console, so a column lines up after a wide character
/// or a marked one.
/// 41: GetTimeBase - the rate of the machine's counter, for a module
/// loaded from the disk, which has no part in what the kernel learned of
/// it as it started.
/// 42: UptimeUs and SpinUs - the time since the machine came up and the
/// wait that does not give the CPU away, as calls, so that a module
/// counts by the kernel's rate wherever it was loaded from.
/// 46: GetTaskSpot - where another task stands, its instruction and the
/// calls it came through, a running one read on its own core without
/// being stopped - and KillTask, the Software Failure requester's Kill as
/// a call, so a tool in a shell can look into a task that is stuck and
/// end it; FindTaskById, a task by the number the listings show.
/// 47: ShareWork's caller, its own part done, does each part whose worker
/// has not begun it: a worker whose core a task of a higher priority kept
/// busy held the job until that task waited, and every job shared
/// meanwhile was done by its asker alone - on the NucBox a copy of 14 MiB
/// in 126 ms that the cores do in 10.
/// 49: StackRun - NewStackRun on a stack the caller gives, which it keeps:
/// nothing allocated for each call, so a library whose calls go deep (a
/// cascade of css.library's styling a page an element at a time) runs
/// them on a stack of its own whatever stack its caller has.
/// 50: FindTaskById walks the cores with the caller's interrupts masked,
/// each core's running task read under that core's lists, and walks again
/// when a task was moving between cores meanwhile: a caller switched out
/// while it held a core's lists left them held for good, and every core
/// then waited for them.
/// 54: a time limit in WaitForAny is kept to its own time: exec tells the
/// kernel the soonest one, and the kernel sets core 0's timer for it when
/// it comes before the next tick - a limit was met by the tick alone, so
/// a wait of 200 us took up to 10 ms, and a hardware job waited for in
/// slices of 200 us was held to 200 a second.
pub const LIBRARY_REVISION = 54;
const BUILD_DATE = "11.12.2026";
const LIBRARY_VERSION_STRING =
    "\x00$VER: " ++ LIBRARY_NAME ++ " " ++
    std.fmt.comptimePrint("{d}.{d}", .{ LIBRARY_VERSION, LIBRARY_REVISION }) ++
    " (" ++ BUILD_DATE ++ ")\r\n";

const exec_init_table = InitTable{
    .data_size = @sizeOf(ExecBase),
    .vectors = &exec_lvo.exec_vectors,
    .vector_count = exec_lvo.exec_vectors.len,
    .init = &initExec,
};

/// exec's own ROM tag. The bootstrap (src/bootstrap.zig, outside exec)
/// finds it by name and builds exec.library from its InitTable with
/// Allocate, since AllocMem needs a SysBase. It puts the memory regions on
/// MemList and calls initExec. RTF_AUTOINIT because rt_Init is an
/// InitTable. No start class: InitCode never starts it, and InitResident
/// refuses it.
pub export const exec_tag: Resident linksection(".resident") = .{
    .match_tag = &exec_tag,
    .flags = sdk.exec.RTF_AUTOINIT,
    .version = LIBRARY_VERSION,
    .type = .library,
    .pri = 126,
    .name = LIBRARY_NAME,
    .id_string = LIBRARY_VERSION_STRING[1..], // past the NUL: a C string
    .init = &exec_init_table,
};

/// exec's init routine. The bootstrap has built the
/// base from exec_tag (name, version and ID string are in) and put the
/// memory regions on MemList. This sets up the rest: the lists, exec on
/// LibList, the memory handler, the boot and idle tasks. With a BootInfo it
/// switches memory debugging on where BOOTF_MEMDEBUG asks, right after
/// those two tasks, and goes on with the system start.
fn initExec(lib: *Library, seg_list: ?*anyopaque, _: *exec.interface.ExecBase) callconv(.c) ?*Library {
    // Every core's own state as it starts, as many as the kernel said the
    // machine has: no Disable, no locks held. First of all, since the raw
    // port keeps each core's line in it.
    const sys: *ExecBase = @fieldParentPtr("lib", lib);
    for (sys.cpus()) |*cpu| cpu.* = .{};
    // Then the raw serial port, for kprintf: nothing is printed before.
    // Direct, not through the table: SysBase is set further down, so there
    // is nothing to call a vector through yet (codex rule 1).
    exec.RawIOInit(sys);
    sys.log_followers = @splat(.{});
    sys.log_told = 0;
    sys.log_ticks = 0;
    sys.waiting = null;
    sys.wake_us = sdk.exec.WAIT_FOREVER;
    sys.lock_guard = 0;
    // One core running and nothing held: the base is allocated, not made
    // from the struct's defaults. A second core counts itself in when it
    // starts.
    sys.disable_lock = 0;
    sys.multitasking = 0;
    sys.cores_running = 1;
    sys.share_cores = 0;
    exec.InitLock(sys, &sys.lock_semaphores, "exec semaphores", _locks.order_semaphores, 0);
    exec.InitLock(sys, &sys.lock_memory, "exec memory", _locks.order_memory, 0);
    exec.InitLock(sys, &sys.lock_ports, "exec ports", _locks.order_ports, sdk.exec.LOCKF_INTERRUPT);
    exec.InitSemaphore(sys, &sys.sem_libraries);
    exec.InitSemaphore(sys, &sys.sem_memhandlers);
    sys.lib_list.init(.library);
    sys.device_list.init(.device);
    sys.resource_list.init(.resource);
    sys.port_list.init(.msgport);
    sys.sem_list.init(.signalsem);
    sys.mem_handlers.init(.interrupt);
    for (&sys.int_vects) |*v| v.servers.init(.interrupt);
    for (&sys.soft_ints) |*queue| queue.init(.softint);
    lib.revision = LIBRARY_REVISION;
    exec.SysBase = sys;
    // From here the table exists, so exec calls itself through it.
    const sys_base = sys.iface();
    // The tasks first: adding takes the library list's semaphore, and a
    // semaphore is held by a task.
    _task.initTasks(sys) catch return null;
    const boot_info: ?*const exec.BootInfo = @ptrCast(@alignCast(seg_list));
    // Memory debugging from here, where the kernel was built for it: the
    // first blocks walled are the library list's and the residents'.
    if (boot_info) |boot| {
        if (boot.flags & exec.BOOTF_MEMDEBUG != 0) _ = sys_base.MemDebug(sdk.exec.MEMDEBUG_ON, null, null, 0);
        // The debug lines kept from here, where the kernel was built for
        // it: what the modules say as they start is then in the log and
        // on whatever the machine's output is.
        if (boot.flags & exec.BOOTF_LOGDEBUG != 0) _ = sys_base.LogControl(sdk.exec.LOGCTRL_LEVEL, sdk.exec.LOG_DEBUG);
    }
    sys_base.AddLibrary(lib);
    // When memory runs out, the libraries and devices nobody has open are
    // expunged. Priority 0, so a handler that frees something cheaper - a
    // cache, a buffer - can be given a higher one and be asked first. It
    // finds exec's base in its data.
    sys.library_flusher = .{
        .node = .{ .type = .interrupt, .pri = 0, .name = "library flusher" },
        .data = sys,
        .code = vec(_library.flushLibraries),
    };
    sys_base.AddMemHandler(&sys.library_flusher);
    exec.initialized = true;
    const boot = boot_info orelse return lib;
    // Before any resident runs: from here code without a base finds exec.
    if (boot.abs_exec_base != 0) {
        const cell: *volatile *ExecBase = @ptrFromInt(boot.abs_exec_base);
        cell.* = sys;
    }
    startSystem(sys, boot) catch return null;
    return lib;
}

/// initExec's second half, the system start: scans the ROM tags, creates
/// the exec task, and starts the RTF_SINGLETASK residents. Multitasking is
/// not started yet (`ExecBase.multitasking`), so the exec task waits for
/// the kernel's `startMultitasking`.
///
/// INPUTS:
/// - `base` - exec, just made.
/// - `boot` - where the other ROM tags are.
pub fn startSystem(base: *ExecBase, boot: *const exec.BootInfo) error{OutOfMemory}!void {
    const sys_base = base.iface();
    base.multitasking = 0;
    try _resident.initResidents(base, boot.rom_start, boot.rom_end);
    const exec_task = sys_base.CreateTask("exec", exec_task_pri, &execTask, exec_task_stack) orelse
        return error.OutOfMemory;
    // It makes the COLDSTART residents: what they allocate is the system's.
    _task.makeSystemTask(exec_task);
    _ = sys_base.InitCode(sdk.exec.RTF_SINGLETASK, 0);
}

/// Above the boot task: the exec task runs as soon as multitasking starts.
const exec_task_pri = 5;
const exec_task_stack = 4096 * @sizeOf(usize);

/// The exec task. It makes the workers ShareWork hands parts to, a task
/// on each core. The RTF_COLDSTART residents need multitasking and a
/// proper stack, so they start here. The last one is dos.library, whose
/// init starts the RTF_AFTERDOS residents. Then the task returns and ends
/// quietly: RemTask frees it.
pub fn execTask(_: *exec.interface.ExecBase) callconv(.c) void {
    exec.klog(sdk.exec.LOG_DEBUG, "a worker on each core\n", .{});
    _workers.setUp(exec.SysBase);
    if (heldOnConsole(exec.SysBase)) {
        exec.kprintf("Ctrl-D on the console: the startup is held\n", .{});
        _ = exec.SysBase.iface().SetSignal(sdk.exec.SIGBREAKF_CTRL_D, sdk.exec.SIGBREAKF_CTRL_D);
    }
    exec.klog(sdk.exec.LOG_DEBUG, "cold start\n", .{});
    _ = exec.SysBase.iface().InitCode(sdk.exec.RTF_COLDSTART, 0);
}

/// Whether a Ctrl-D, or a Ctrl-C, waits on the console as the cold start
/// begins: then this task's own Ctrl-D is raised, and dos.library's init,
/// the last of the COLDSTART residents and run here, starts no shell and
/// no S:Startup-Sequence (its `startupHeld`). What is waiting is the raw
/// port's FIFO, since nothing else reads the port yet: serial.device,
/// whose init empties it and whose input is dropped until a unit is
/// opened, is one of the residents to come. So the other end sends the
/// key over and over while the machine is switched on, and some of it is
/// there when this asks (tools/cm5-hold.py on the bench).
///
/// It is the way back where the disk's programs do not belong to the
/// kernel that started - an update's system half written, the start on
/// its new kernel never come - and the first program S:Startup-Sequence
/// runs stops the machine at every start: held, the kernel shell's
/// `reboot tryboot` starts the kernel the disk belongs to.
fn heldOnConsole(base: *ExecBase) bool {
    var looked: u32 = 0;
    while (looked < held_looks) : (looked += 1) {
        const character = exec.RawMayGetChar(base);
        if (character < 0) return false;
        if (character == ctrl_c or character == ctrl_d) return true;
    }
    return false;
}

/// The keys that hold the start, and how many waiting characters are
/// looked at for one: a FIFO's worth, twice over.
const ctrl_c: i32 = 0x03;
const ctrl_d: i32 = 0x04;
const held_looks: u32 = 64;
