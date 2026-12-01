// SPDX-License-Identifier: MPL-2.0
//! exec.library's jump table: every `lvo<Name>` wrapper, the table of them
//! in slot order, and the checks that hold the table to the SDK's contract.
//!
//! Each wrapper is the slot a caller reaches through the table. It hands
//! the work to the implementation - a file of its own in the folder for its
//! area, which carries the call's full contract in the form docs/style.md
//! sets out - with exec's base first.
//!
//! The sections follow the table's order: libraries, lists and holding the
//! scheduler, memory, interrupts, tasks, signals, messages and ports,
//! semaphores, devices and I/O, residents, the raw port, resources, the
//! caches, looking at the system, and memory pools.

const std = @import("std");
const sdk = @import("sdk");
const exec = @import("exec.zig");
const exec_base = @import("exec_base.zig");
const _interrupt = @import("interrupt/_interrupt.zig");
const int_vector = @import("interrupt/intvector.zig");

const vec = sdk.exec.vec;
const ExecBase = exec.ExecBase;
const Device = sdk.exec.Device;
const IORequest = sdk.exec.IORequest;
const Interrupt = sdk.exec.Interrupt;
const IntVector = sdk.exec.IntVector;
const Library = sdk.exec.Library;
const LibraryInit = sdk.exec.LibraryInit;
const List = sdk.exec.List;
const MemDamage = sdk.exec.MemDamage;
const MemDebugInfo = sdk.exec.MemDebugInfo;
const Waitable = sdk.exec.Waitable;
const WorkFn = sdk.exec.WorkFn;
const MemHeader = sdk.exec.MemHeader;
const Message = sdk.exec.Message;
const MsgPort = sdk.exec.MsgPort;
const Node = sdk.exec.Node;
const PutChProc = sdk.exec.PutChProc;
const Resident = sdk.exec.Resident;
const SemaphoreMessage = sdk.exec.SemaphoreMessage;
const SignalSemaphore = sdk.exec.SignalSemaphore;
const Task = sdk.exec.Task;
const TaskFn = sdk.exec.TaskFn;
const TrapFn = sdk.exec.TrapFn;

// exec implements the SDK's contract: every function in LVO is an lvo*
// function here, with the signature the SDK gives it (after the base).
comptime {
    @setEvalBranchQuota(20_000);
    for (@typeInfo(exec.LVO).@"struct".decls) |d| {
        if (!sdk.exec.libraries.sameSignature(@TypeOf(&@field(@This(), "lvo" ++ d.name)), @field(exec.interface.Fn, d.name))) {
            @compileError("exec's lvo" ++ d.name ++ " doesn't match the SDK's Fn." ++ d.name);
        }
    }
}

// Every call's contract is in the list, once, and documents the LVO the
// .fd gives it. The number in a SINCE line is written by hand and read by
// whoever writes against exec, so nothing else would ever compare the two;
// and a file left out of the list would be read by nothing. It caught two
// numbers wrong already, the second in a file the list did not hold.
comptime {
    // One quota for the whole run: the files' branches add up.
    @setEvalBranchQuota(50_000_000);
    sdk.exec.libraries.checkContractFiles(&contract_files, exec.LVO, exec.LIBRARY_NAME, "pub fn ");
}

/// The files whose call carries its contract, above `pub fn <Name>`: every
/// call of the table.
const contract_files = [_][]const u8{
    @embedFile("task/corecount.zig"),
    @embedFile("time/gettimebase.zig"),
    @embedFile("time/uptimeus.zig"),
    @embedFile("time/spinus.zig"),
    @embedFile("memory/flushmemory.zig"),
    @embedFile("task/gettaskspot.zig"),
    @embedFile("task/killtask.zig"),
    @embedFile("task/findtaskbyid.zig"),
    @embedFile("rawio/rawputfmt.zig"),
    @embedFile("task/lockcoretasks.zig"),
    @embedFile("task/unlockcoretasks.zig"),
    @embedFile("list/lockexeclist.zig"),
    @embedFile("list/unlockexeclist.zig"),
    @embedFile("library/detachlibrary.zig"),
    @embedFile("task/settaskendmsg.zig"),
    @embedFile("ports/removemsg.zig"),
    @embedFile("ports/safeputtoport.zig"),
    @embedFile("memory/beginsystemmemory.zig"),
    @embedFile("memory/endsystemmemory.zig"),
    @embedFile("memory/setmemowner.zig"),
    @embedFile("memory/memdebug.zig"),
    @embedFile("interrupt/intvector.zig"),
    @embedFile("resident/resmodules.zig"),
    @embedFile("library/setramlib.zig"),
    @embedFile("library/ramlib.zig"),
    @embedFile("library/makelibrary.zig"),
    @embedFile("library/addlibrary.zig"),
    @embedFile("library/remlibrary.zig"),
    @embedFile("library/openlibrary.zig"),
    @embedFile("library/closelibrary.zig"),
    @embedFile("library/setfunction.zig"),
    @embedFile("library/createlibrary.zig"),
    @embedFile("list/findname.zig"),
    @embedFile("list/insert.zig"),
    @embedFile("list/addhead.zig"),
    @embedFile("list/addtail.zig"),
    @embedFile("list/remove.zig"),
    @embedFile("list/remhead.zig"),
    @embedFile("list/remtail.zig"),
    @embedFile("list/enqueue.zig"),
    @embedFile("list/newlist.zig"),
    @embedFile("memory/creatememheader.zig"),
    @embedFile("memory/addmemlist.zig"),
    @embedFile("memory/allocate.zig"),
    @embedFile("memory/deallocate.zig"),
    @embedFile("memory/allocmem.zig"),
    @embedFile("memory/freemem.zig"),
    @embedFile("memory/availmem.zig"),
    @embedFile("memory/addmemhandler.zig"),
    @embedFile("memory/remmemhandler.zig"),
    @embedFile("interrupt/setintvector.zig"),
    @embedFile("interrupt/addintserver.zig"),
    @embedFile("interrupt/remintserver.zig"),
    @embedFile("interrupt/disable.zig"),
    @embedFile("interrupt/enable.zig"),
    @embedFile("interrupt/cause.zig"),
    @embedFile("interrupt/alert.zig"),
    @embedFile("interrupt/settrapcode.zig"),
    @embedFile("task/addtask.zig"),
    @embedFile("task/remtask.zig"),
    @embedFile("task/addtaskendhook.zig"),
    @embedFile("task/remtaskendhook.zig"),
    @embedFile("log/readlog.zig"),
    @embedFile("log/setlogsignal.zig"),
    @embedFile("log/logcontrol.zig"),
    @embedFile("locks/initlock.zig"),
    @embedFile("locks/acquirelock.zig"),
    @embedFile("locks/attemptlock.zig"),
    @embedFile("locks/releaselock.zig"),
    @embedFile("interrupt/holdothercores.zig"),
    @embedFile("interrupt/releaseothercores.zig"),
    @embedFile("task/settaskaffinity.zig"),
    @embedFile("task/coretask.zig"),
    @embedFile("task/readcoretimes.zig"),
    @embedFile("debug/debug.zig"),
    @embedFile("task/findtask.zig"),
    @embedFile("task/settaskpri.zig"),
    @embedFile("task/signal.zig"),
    @embedFile("task/wait.zig"),
    @embedFile("task/setsignal.zig"),
    @embedFile("task/allocsignal.zig"),
    @embedFile("task/freesignal.zig"),
    @embedFile("task/createtask.zig"),
    @embedFile("task/setexcept.zig"),
    @embedFile("ports/putmsg.zig"),
    @embedFile("ports/getmsg.zig"),
    @embedFile("ports/replymsg.zig"),
    @embedFile("ports/waitport.zig"),
    @embedFile("ports/addport.zig"),
    @embedFile("ports/remport.zig"),
    @embedFile("ports/findport.zig"),
    @embedFile("ports/createmsgport.zig"),
    @embedFile("ports/deletemsgport.zig"),
    @embedFile("locks/initsemaphore.zig"),
    @embedFile("locks/obtainsemaphore.zig"),
    @embedFile("locks/releasesemaphore.zig"),
    @embedFile("locks/attemptsemaphore.zig"),
    @embedFile("locks/obtainsemaphorelist.zig"),
    @embedFile("locks/releasesemaphorelist.zig"),
    @embedFile("locks/findsemaphore.zig"),
    @embedFile("locks/addsemaphore.zig"),
    @embedFile("locks/remsemaphore.zig"),
    @embedFile("locks/obtainsemaphoreshared.zig"),
    @embedFile("locks/attemptsemaphoreshared.zig"),
    @embedFile("locks/procure.zig"),
    @embedFile("locks/vacate.zig"),
    @embedFile("memory/allocvec.zig"),
    @embedFile("memory/freevec.zig"),
    @embedFile("memory/copymem.zig"),
    @embedFile("memory/copymemquick.zig"),
    @embedFile("memory/setmem.zig"),
    @embedFile("device/adddevice.zig"),
    @embedFile("device/remdevice.zig"),
    @embedFile("device/opendevice.zig"),
    @embedFile("device/closedevice.zig"),
    @embedFile("device/doio.zig"),
    @embedFile("device/sendio.zig"),
    @embedFile("device/waitio.zig"),
    @embedFile("device/replyio.zig"),
    @embedFile("device/checkio.zig"),
    @embedFile("device/abortio.zig"),
    @embedFile("resident/findresident.zig"),
    @embedFile("resident/initcode.zig"),
    @embedFile("resident/initresident.zig"),
    @embedFile("device/createiorequest.zig"),
    @embedFile("device/deleteiorequest.zig"),
    @embedFile("rawio/rawdofmt.zig"),
    @embedFile("rawio/rawputchar.zig"),
    @embedFile("rawio/rawmaygetchar.zig"),
    @embedFile("rawio/rawioinit.zig"),
    @embedFile("library/addresource.zig"),
    @embedFile("library/remresource.zig"),
    @embedFile("library/openresource.zig"),
    @embedFile("interrupt/coldreboot.zig"),
    @embedFile("cache/cacheclearu.zig"),
    @embedFile("cache/cachecleare.zig"),
    @embedFile("cache/cachepredma.zig"),
    @embedFile("cache/cachepostdma.zig"),
    @embedFile("task/newstackrun.zig"),
    @embedFile("task/stackrun.zig"),
    @embedFile("cache/codeaddress.zig"),
    @embedFile("memory/createpool.zig"),
    @embedFile("memory/deletepool.zig"),
    @embedFile("memory/allocpooled.zig"),
    @embedFile("memory/freepooled.zig"),
    @embedFile("task/sharework.zig"),
    @embedFile("task/postwork.zig"),
    @embedFile("interrupt/alertat.zig"),
    @embedFile("waitable/signalwaitable.zig"),
    @embedFile("waitable/resetwaitable.zig"),
    @embedFile("waitable/waitforany.zig"),
};

/// How many slots of the table are kept free.
const reserved_slots = 2;

/// exec.library's jump table, in slot order: the four standard vectors,
/// then every call of the SDK's LVO.
pub const exec_vectors = [_]*const anyopaque{
    vec(exec_base.libOpen),
    vec(exec_base.libClose),
    vec(exec_base.execExpunge),
    vec(exec_base.libExtFunc),
    vec(lvoMakeLibrary),
    vec(lvoAddLibrary),
    vec(lvoRemLibrary),
    vec(lvoOpenLibrary),
    vec(lvoCloseLibrary),
    vec(lvoSetFunction),
    vec(lvoCreateLibrary),
    vec(lvoFindName),
    vec(reserved),
    vec(reserved),
    vec(lvoInsert),
    vec(lvoAddHead),
    vec(lvoAddTail),
    vec(lvoRemove),
    vec(lvoRemHead),
    vec(lvoRemTail),
    vec(lvoEnqueue),
    vec(lvoNewList),
    vec(lvoCreateMemHeader),
    vec(lvoAddMemList),
    vec(lvoAllocate),
    vec(lvoDeallocate),
    vec(lvoAllocMem),
    vec(lvoFreeMem),
    vec(lvoAvailMem),
    vec(lvoAddMemHandler),
    vec(lvoRemMemHandler),
    vec(lvoSetIntVector),
    vec(lvoAddIntServer),
    vec(lvoRemIntServer),
    vec(lvoDisable),
    vec(lvoEnable),
    vec(lvoCause),
    vec(lvoAlert),
    vec(lvoSetTrapCode),
    vec(lvoAddTask),
    vec(lvoRemTask),
    vec(lvoFindTask),
    vec(lvoSetTaskPri),
    vec(lvoSignal),
    vec(lvoWait),
    vec(lvoSetSignal),
    vec(lvoAllocSignal),
    vec(lvoFreeSignal),
    vec(lvoCreateTask),
    vec(lvoSetExcept),
    vec(lvoPutMsg),
    vec(lvoGetMsg),
    vec(lvoReplyMsg),
    vec(lvoWaitPort),
    vec(lvoAddPort),
    vec(lvoRemPort),
    vec(lvoFindPort),
    vec(lvoCreateMsgPort),
    vec(lvoDeleteMsgPort),
    vec(lvoInitSemaphore),
    vec(lvoObtainSemaphore),
    vec(lvoReleaseSemaphore),
    vec(lvoAttemptSemaphore),
    vec(lvoObtainSemaphoreList),
    vec(lvoReleaseSemaphoreList),
    vec(lvoFindSemaphore),
    vec(lvoAddSemaphore),
    vec(lvoRemSemaphore),
    vec(lvoObtainSemaphoreShared),
    vec(lvoAttemptSemaphoreShared),
    vec(lvoProcure),
    vec(lvoVacate),
    vec(lvoAllocVec),
    vec(lvoFreeVec),
    vec(lvoCopyMem),
    vec(lvoCopyMemQuick),
    vec(lvoSetMem),
    vec(lvoAddDevice),
    vec(lvoRemDevice),
    vec(lvoOpenDevice),
    vec(lvoCloseDevice),
    vec(lvoDoIO),
    vec(lvoSendIO),
    vec(lvoWaitIO),
    vec(lvoReplyIO),
    vec(lvoCheckIO),
    vec(lvoAbortIO),
    vec(lvoFindResident),
    vec(lvoInitCode),
    vec(lvoInitResident),
    vec(lvoCreateIORequest),
    vec(lvoDeleteIORequest),
    vec(lvoRawDoFmt),
    vec(lvoRawPutChar),
    vec(lvoRawMayGetChar),
    vec(lvoRawIOInit),
    vec(lvoAddResource),
    vec(lvoRemResource),
    vec(lvoOpenResource),
    vec(lvoColdReboot),
    vec(lvoCacheClearU),
    vec(lvoCacheClearE),
    vec(lvoCachePreDMA),
    vec(lvoCachePostDMA),
    vec(lvoNewStackRun),
    vec(lvoCodeAddress),
    vec(lvoLockExecList),
    vec(lvoIntVector),
    vec(lvoResModules),
    vec(lvoSetRamLib),
    vec(lvoRamLib),
    vec(lvoCreatePool),
    vec(lvoDeletePool),
    vec(lvoAllocPooled),
    vec(lvoFreePooled),
    vec(lvoAlertAt),
    vec(lvoReadLog),
    vec(lvoSetLogSignal),
    vec(lvoDebug),
    vec(lvoAddTaskEndHook),
    vec(lvoRemTaskEndHook),
    vec(lvoLogControl),
    vec(lvoInitLock),
    vec(lvoAcquireLock),
    vec(lvoAttemptLock),
    vec(lvoReleaseLock),
    vec(lvoHoldOtherCores),
    vec(lvoReleaseOtherCores),
    vec(lvoSetTaskAffinity),
    vec(lvoCoreTask),
    vec(lvoReadCoreTimes),
    vec(lvoUnlockExecList),
    vec(lvoDetachLibrary),
    vec(lvoSetTaskEndMsg),
    vec(lvoRemoveMsg),
    vec(lvoSafePutToPort),
    vec(lvoBeginSystemMemory),
    vec(lvoEndSystemMemory),
    vec(lvoSetMemOwner),
    vec(lvoMemDebug),
    vec(lvoSignalWaitable),
    vec(lvoResetWaitable),
    vec(lvoWaitForAny),
    vec(lvoShareWork),
    vec(lvoPostWork),
    vec(lvoLockCoreTasks),
    vec(lvoUnlockCoreTasks),
    vec(lvoCoreCount),
    vec(lvoGetTimeBase),
    vec(lvoUptimeUs),
    vec(lvoSpinUs),
    vec(lvoFlushMemory),
    vec(lvoGetTaskSpot),
    vec(lvoKillTask),
    vec(lvoFindTaskById),
    vec(lvoRawPutFmt),
    vec(lvoStackRun),
};

// --- libraries --------------------------------------------------------------

fn lvoMakeLibrary(base: *ExecBase, vectors: [*]const *const anyopaque, count: usize, data_size: usize, init_fn: ?sdk.exec.InitFn, seg_list: ?*anyopaque) callconv(.c) ?*Library {
    return exec.MakeLibrary(base, vectors[0..count], data_size, init_fn, seg_list);
}

fn lvoAddLibrary(base: *ExecBase, lib: *Library) callconv(.c) void {
    exec.AddLibrary(base, lib);
}

fn lvoRemLibrary(base: *ExecBase, lib: *Library) callconv(.c) ?*anyopaque {
    return exec.RemLibrary(base, lib);
}

fn lvoOpenLibrary(base: *ExecBase, name: [*:0]const u8, ver: u32) callconv(.c) ?*Library {
    return exec.OpenLibrary(base, name, ver);
}

fn lvoCloseLibrary(base: *ExecBase, lib: ?*Library) callconv(.c) void {
    exec.CloseLibrary(base, lib);
}

fn lvoSetFunction(base: *ExecBase, lib: *Library, offset: isize, new: *const anyopaque) callconv(.c) *const anyopaque {
    return exec.SetFunction(base, lib, offset, new);
}

fn lvoCreateLibrary(base: *ExecBase, desc: *const LibraryInit) callconv(.c) ?*Library {
    return exec.CreateLibrary(base, desc);
}
// --- lists, and holding the scheduler ---------------------------------------

fn lvoFindName(base: *ExecBase, list: *List, name: [*:0]const u8) callconv(.c) ?*Node {
    return exec.FindName(base, list, name);
}

/// The slots kept free (`##reserve` in the `.fd`), so the slots after them
/// stay where they are: each does nothing.
///
/// INPUTS:
/// - `_` - exec's base, unused.
fn reserved(_: *ExecBase) callconv(.c) void {}

fn lvoInsert(base: *ExecBase, list: *List, node: *Node, pred: ?*Node) callconv(.c) void {
    exec.Insert(base, list, node, pred);
}

fn lvoAddHead(base: *ExecBase, list: *List, node: *Node) callconv(.c) void {
    exec.AddHead(base, list, node);
}

fn lvoAddTail(base: *ExecBase, list: *List, node: *Node) callconv(.c) void {
    exec.AddTail(base, list, node);
}

fn lvoRemove(base: *ExecBase, node: *Node) callconv(.c) void {
    exec.Remove(base, node);
}

fn lvoRemHead(base: *ExecBase, list: *List) callconv(.c) ?*Node {
    return exec.RemHead(base, list);
}

fn lvoRemTail(base: *ExecBase, list: *List) callconv(.c) ?*Node {
    return exec.RemTail(base, list);
}

fn lvoEnqueue(base: *ExecBase, list: *List, node: *Node) callconv(.c) void {
    exec.Enqueue(base, list, node);
}

fn lvoNewList(base: *ExecBase, list: *List) callconv(.c) void {
    exec.NewList(base, list);
}
// --- memory -----------------------------------------------------------------

fn lvoCreateMemHeader(base: *ExecBase, size: usize, attributes: u32, pri: i8, region: *anyopaque, name: ?[*:0]const u8) callconv(.c) ?*MemHeader {
    return exec.CreateMemHeader(base, size, attributes, pri, region, name);
}

fn lvoAddMemList(base: *ExecBase, size: usize, attributes: u32, pri: i8, region: *anyopaque, name: ?[*:0]const u8) callconv(.c) ?*MemHeader {
    return exec.AddMemList(base, size, attributes, pri, region, name);
}

fn lvoAllocate(base: *ExecBase, mh: *MemHeader, byte_size: usize) callconv(.c) ?*anyopaque {
    return exec.Allocate(base, mh, byte_size);
}

fn lvoDeallocate(base: *ExecBase, mh: *MemHeader, memory_block: ?*anyopaque, byte_size: usize) callconv(.c) void {
    exec.Deallocate(base, mh, memory_block, byte_size);
}

fn lvoAllocMem(base: *ExecBase, byte_size: usize, requirements: u32) callconv(.c) ?*anyopaque {
    return exec.AllocMem(base, byte_size, requirements);
}

fn lvoFreeMem(base: *ExecBase, memory_block: ?*anyopaque, byte_size: usize) callconv(.c) void {
    exec.FreeMem(base, memory_block, byte_size);
}

fn lvoAvailMem(base: *ExecBase, requirements: u32) callconv(.c) usize {
    return exec.AvailMem(base, requirements);
}

fn lvoAddMemHandler(base: *ExecBase, handler: *Interrupt) callconv(.c) void {
    exec.AddMemHandler(base, handler);
}

fn lvoRemMemHandler(base: *ExecBase, handler: *Interrupt) callconv(.c) void {
    exec.RemMemHandler(base, handler);
}
// --- interrupts and alerts --------------------------------------------------

fn lvoSetIntVector(base: *ExecBase, int_number: u32, interrupt: ?*Interrupt) callconv(.c) ?*Interrupt {
    return exec.SetIntVector(base, int_number, interrupt);
}

fn lvoAddIntServer(base: *ExecBase, int_number: u32, interrupt: *Interrupt) callconv(.c) void {
    exec.AddIntServer(base, int_number, interrupt);
}

fn lvoRemIntServer(base: *ExecBase, int_number: u32, interrupt: *Interrupt) callconv(.c) void {
    exec.RemIntServer(base, int_number, interrupt);
}

fn lvoDisable(base: *ExecBase) callconv(.c) void {
    exec.Disable(base);
}

fn lvoEnable(base: *ExecBase) callconv(.c) void {
    exec.Enable(base);
}

fn lvoCause(base: *ExecBase, interrupt: *Interrupt) callconv(.c) void {
    exec.Cause(base, interrupt);
}

fn lvoAlert(_: *ExecBase, alert_num: u32) callconv(.c) void {
    _interrupt.alertAt(alert_num, @returnAddress(), null);
}

fn lvoSetTrapCode(base: *ExecBase, code: ?TrapFn, data: ?*anyopaque) callconv(.c) ?TrapFn {
    return exec.SetTrapCode(base, code, data);
}
// --- tasks ------------------------------------------------------------------

fn lvoAddTask(base: *ExecBase, task: *Task, init_pc: TaskFn, final_pc: ?TaskFn) callconv(.c) *Task {
    return exec.AddTask(base, task, init_pc, final_pc);
}

fn lvoRemTask(base: *ExecBase, task: ?*Task) callconv(.c) void {
    exec.RemTask(base, task);
}

fn lvoFindTask(base: *ExecBase, name: ?[*:0]const u8) callconv(.c) ?*Task {
    return exec.FindTask(base, name);
}

fn lvoSetTaskPri(base: *ExecBase, task: *Task, pri: i8) callconv(.c) i8 {
    return exec.SetTaskPri(base, task, pri);
}
// --- signals ----------------------------------------------------------------

fn lvoSignal(base: *ExecBase, task: *Task, signals: u32) callconv(.c) void {
    exec.Signal(base, task, signals);
}

fn lvoWait(base: *ExecBase, signal_set: u32) callconv(.c) u32 {
    return exec.Wait(base, signal_set);
}

fn lvoSetSignal(base: *ExecBase, new_signals: u32, signal_mask: u32) callconv(.c) u32 {
    return exec.SetSignal(base, new_signals, signal_mask);
}

fn lvoAllocSignal(base: *ExecBase, signal_num: i8) callconv(.c) i8 {
    return exec.AllocSignal(base, signal_num);
}

fn lvoFreeSignal(base: *ExecBase, signal_num: i8) callconv(.c) void {
    exec.FreeSignal(base, signal_num);
}
fn lvoCreateTask(base: *ExecBase, name: [*:0]const u8, pri: i8, init_pc: TaskFn, stack_size: usize) callconv(.c) ?*Task {
    return exec.CreateTask(base, name, pri, init_pc, stack_size);
}
fn lvoSetExcept(base: *ExecBase, new_signals: u32, signal_set: u32) callconv(.c) u32 {
    return exec.SetExcept(base, new_signals, signal_set);
}
// --- messages and ports -----------------------------------------------------

fn lvoPutMsg(base: *ExecBase, port: *MsgPort, msg: *Message) callconv(.c) void {
    exec.PutMsg(base, port, msg);
}

fn lvoGetMsg(base: *ExecBase, port: *MsgPort) callconv(.c) ?*Message {
    return exec.GetMsg(base, port);
}

fn lvoReplyMsg(base: *ExecBase, msg: *Message) callconv(.c) void {
    exec.ReplyMsg(base, msg);
}

fn lvoWaitPort(base: *ExecBase, port: *MsgPort) callconv(.c) *Message {
    return exec.WaitPort(base, port);
}

fn lvoAddPort(base: *ExecBase, port: *MsgPort) callconv(.c) void {
    exec.AddPort(base, port);
}

fn lvoRemPort(base: *ExecBase, port: *MsgPort) callconv(.c) void {
    exec.RemPort(base, port);
}

fn lvoFindPort(base: *ExecBase, name: [*:0]const u8) callconv(.c) ?*MsgPort {
    return exec.FindPort(base, name);
}

fn lvoCreateMsgPort(base: *ExecBase) callconv(.c) ?*MsgPort {
    return exec.CreateMsgPort(base);
}

fn lvoDeleteMsgPort(base: *ExecBase, port: ?*MsgPort) callconv(.c) void {
    exec.DeleteMsgPort(base, port);
}
// --- semaphores -------------------------------------------------------------

fn lvoInitSemaphore(base: *ExecBase, sem: *SignalSemaphore) callconv(.c) void {
    exec.InitSemaphore(base, sem);
}

fn lvoObtainSemaphore(base: *ExecBase, sem: *SignalSemaphore) callconv(.c) void {
    exec.ObtainSemaphore(base, sem);
}

fn lvoReleaseSemaphore(base: *ExecBase, sem: *SignalSemaphore) callconv(.c) void {
    exec.ReleaseSemaphore(base, sem);
}

fn lvoAttemptSemaphore(base: *ExecBase, sem: *SignalSemaphore) callconv(.c) bool {
    return exec.AttemptSemaphore(base, sem);
}

fn lvoObtainSemaphoreList(base: *ExecBase, list: *List) callconv(.c) void {
    exec.ObtainSemaphoreList(base, list);
}

fn lvoReleaseSemaphoreList(base: *ExecBase, list: *List) callconv(.c) void {
    exec.ReleaseSemaphoreList(base, list);
}

fn lvoFindSemaphore(base: *ExecBase, name: [*:0]const u8) callconv(.c) ?*SignalSemaphore {
    return exec.FindSemaphore(base, name);
}

fn lvoAddSemaphore(base: *ExecBase, sem: *SignalSemaphore) callconv(.c) void {
    exec.AddSemaphore(base, sem);
}

fn lvoRemSemaphore(base: *ExecBase, sem: *SignalSemaphore) callconv(.c) void {
    exec.RemSemaphore(base, sem);
}

fn lvoObtainSemaphoreShared(base: *ExecBase, sem: *SignalSemaphore) callconv(.c) void {
    exec.ObtainSemaphoreShared(base, sem);
}

fn lvoAttemptSemaphoreShared(base: *ExecBase, sem: *SignalSemaphore) callconv(.c) bool {
    return exec.AttemptSemaphoreShared(base, sem);
}

fn lvoProcure(base: *ExecBase, sem: *SignalSemaphore, bid: *SemaphoreMessage) callconv(.c) void {
    exec.Procure(base, sem, bid);
}

fn lvoVacate(base: *ExecBase, sem: *SignalSemaphore, bid: *SemaphoreMessage) callconv(.c) void {
    exec.Vacate(base, sem, bid);
}
// --- memory that remembers its size, and moving bytes -----------------------

fn lvoAllocVec(base: *ExecBase, byte_size: usize, requirements: u32) callconv(.c) ?*anyopaque {
    return exec.AllocVec(base, byte_size, requirements);
}

fn lvoFreeVec(base: *ExecBase, memory_block: ?*anyopaque) callconv(.c) void {
    exec.FreeVec(base, memory_block);
}

fn lvoCopyMem(base: *ExecBase, source: *const anyopaque, dest: *anyopaque, size: usize) callconv(.c) void {
    exec.CopyMem(base, source, dest, size);
}

fn lvoCopyMemQuick(base: *ExecBase, source: *const anyopaque, dest: *anyopaque, size: usize) callconv(.c) void {
    exec.CopyMemQuick(base, source, dest, size);
}

fn lvoSetMem(base: *ExecBase, dest: *anyopaque, value: u8, size: usize) callconv(.c) void {
    exec.SetMem(base, dest, value, size);
}
// --- devices and I/O --------------------------------------------------------

fn lvoAddDevice(base: *ExecBase, dev: *Device) callconv(.c) void {
    exec.AddDevice(base, dev);
}

fn lvoRemDevice(base: *ExecBase, dev: *Device) callconv(.c) ?*anyopaque {
    return exec.RemDevice(base, dev);
}

fn lvoOpenDevice(base: *ExecBase, name: [*:0]const u8, unit: u32, io: *IORequest, flags: u32) callconv(.c) i32 {
    return exec.OpenDevice(base, name, unit, io, flags);
}

fn lvoCloseDevice(base: *ExecBase, io: *IORequest) callconv(.c) void {
    exec.CloseDevice(base, io);
}

fn lvoDoIO(base: *ExecBase, io: *IORequest) callconv(.c) i32 {
    return exec.DoIO(base, io);
}

fn lvoSendIO(base: *ExecBase, io: *IORequest) callconv(.c) void {
    exec.SendIO(base, io);
}

fn lvoWaitIO(base: *ExecBase, io: *IORequest) callconv(.c) i32 {
    return exec.WaitIO(base, io);
}

fn lvoReplyIO(base: *ExecBase, io: *IORequest) callconv(.c) void {
    exec.ReplyIO(base, io);
}

fn lvoCheckIO(base: *ExecBase, io: *IORequest) callconv(.c) ?*IORequest {
    return exec.CheckIO(base, io);
}

fn lvoAbortIO(base: *ExecBase, io: *IORequest) callconv(.c) i32 {
    return exec.AbortIO(base, io);
}
// --- resident modules -------------------------------------------------------

fn lvoFindResident(base: *ExecBase, name: [*:0]const u8) callconv(.c) ?*const Resident {
    return exec.FindResident(base, name);
}

fn lvoInitCode(base: *ExecBase, start_class: u32, min_version: u32) callconv(.c) ?*anyopaque {
    return exec.InitCode(base, start_class, min_version);
}

fn lvoInitResident(base: *ExecBase, tag: *const Resident, seg_list: ?*anyopaque) callconv(.c) ?*anyopaque {
    return exec.InitResident(base, tag, seg_list);
}
fn lvoCreateIORequest(base: *ExecBase, reply_port: ?*MsgPort, size: u32) callconv(.c) ?*IORequest {
    return exec.CreateIORequest(base, reply_port, size);
}

fn lvoDeleteIORequest(base: *ExecBase, io: ?*IORequest) callconv(.c) void {
    exec.DeleteIORequest(base, io);
}
// --- formatting, and exec's own console -------------------------------------

fn lvoRawDoFmt(base: *ExecBase, format_string: [*:0]const u8, data_stream: ?*const anyopaque, put_ch_proc: ?PutChProc, put_ch_data: ?*anyopaque) callconv(.c) ?*const anyopaque {
    return exec.RawDoFmt(base, format_string, data_stream, put_ch_proc, put_ch_data);
}

fn lvoRawPutChar(base: *ExecBase, ch: u8) callconv(.c) void {
    exec.RawPutChar(base, ch);
}

fn lvoRawPutFmt(base: *ExecBase, format_string: [*:0]const u8, data_stream: ?*const anyopaque) callconv(.c) void {
    exec.RawPutFmt(base, format_string, data_stream);
}

fn lvoRawMayGetChar(base: *ExecBase) callconv(.c) i32 {
    return exec.RawMayGetChar(base);
}

fn lvoRawIOInit(base: *ExecBase) callconv(.c) void {
    exec.RawIOInit(base);
}
// --- resources, and starting again ------------------------------------------

fn lvoAddResource(base: *ExecBase, resource: *anyopaque) callconv(.c) void {
    exec.AddResource(base, resource);
}

fn lvoRemResource(base: *ExecBase, resource: *anyopaque) callconv(.c) void {
    exec.RemResource(base, resource);
}

fn lvoOpenResource(base: *ExecBase, res_name: [*:0]const u8) callconv(.c) ?*anyopaque {
    return exec.OpenResource(base, res_name);
}

fn lvoColdReboot(base: *ExecBase) callconv(.c) noreturn {
    exec.ColdReboot(base);
}
// --- the caches -------------------------------------------------------------

fn lvoCacheClearU(base: *ExecBase) callconv(.c) void {
    exec.CacheClearU(base);
}

fn lvoCacheClearE(base: *ExecBase, address: *anyopaque, length: u32, caches: u32) callconv(.c) void {
    exec.CacheClearE(base, address, length, caches);
}

fn lvoCachePreDMA(base: *ExecBase, address: *anyopaque, length: *u32, flags: u32) callconv(.c) *anyopaque {
    return exec.CachePreDMA(base, address, length, flags);
}

fn lvoCachePostDMA(base: *ExecBase, address: *anyopaque, length: *u32, flags: u32) callconv(.c) void {
    exec.CachePostDMA(base, address, length, flags);
}
fn lvoNewStackRun(base: *ExecBase, code: sdk.exec.StackFn, arg: ?*anyopaque, stack_size: u32) callconv(.c) i32 {
    return exec.NewStackRun(base, code, arg, stack_size);
}
fn lvoStackRun(base: *ExecBase, code: sdk.exec.StackFn, arg: ?*anyopaque, stack: *anyopaque, stack_size: u32) callconv(.c) i32 {
    return exec.StackRun(base, code, arg, stack, stack_size);
}
fn lvoCodeAddress(base: *ExecBase, address: *anyopaque, length: u32) callconv(.c) ?*anyopaque {
    return exec.CodeAddress(base, address, length);
}

// --- looking at the system --------------------------------------------------

fn lvoLockExecList(base: *ExecBase, which: u32) callconv(.c) ?*List {
    return exec.LockExecList(base, which);
}

fn lvoUnlockExecList(base: *ExecBase, which: u32) callconv(.c) void {
    exec.UnlockExecList(base, which);
}

fn lvoIntVector(base: *ExecBase, int_number: u32) callconv(.c) ?*IntVector {
    return int_vector.IntVector(base, int_number);
}

fn lvoResModules(base: *ExecBase) callconv(.c) ?[*]const ?*const Resident {
    return exec.ResModules(base);
}

fn lvoSetRamLib(base: *ExecBase, loader: ?*anyopaque) callconv(.c) void {
    exec.SetRamLib(base, loader);
}

fn lvoRamLib(base: *ExecBase) callconv(.c) ?*anyopaque {
    return exec.RamLib(base);
}

// --- memory pools -----------------------------------------------------------

fn lvoCreatePool(base: *ExecBase, requirements: u32, puddle_size: usize, thresh_size: usize) callconv(.c) ?*anyopaque {
    return exec.CreatePool(base, requirements, puddle_size, thresh_size);
}

fn lvoDeletePool(base: *ExecBase, pool: ?*anyopaque) callconv(.c) void {
    exec.DeletePool(base, pool);
}

fn lvoAllocPooled(base: *ExecBase, pool: ?*anyopaque, byte_size: usize) callconv(.c) ?*anyopaque {
    return exec.AllocPooled(base, pool, byte_size);
}

fn lvoFreePooled(base: *ExecBase, pool: ?*anyopaque, memory_block: ?*anyopaque, byte_size: usize) callconv(.c) void {
    exec.FreePooled(base, pool, memory_block, byte_size);
}

fn lvoAlertAt(base: *ExecBase, alert_num: u32, where: usize, text: ?[*:0]const u8) callconv(.c) void {
    exec.AlertAt(base, alert_num, where, text);
}

fn lvoReadLog(base: *ExecBase, position: *u64, buffer: [*]u8, size: u32) callconv(.c) u32 {
    return exec.ReadLog(base, position, buffer, size);
}

fn lvoSetLogSignal(base: *ExecBase, task: ?*Task, signal_mask: u32) callconv(.c) bool {
    return exec.SetLogSignal(base, task, signal_mask);
}

fn lvoDebug(base: *ExecBase, flags: u32) callconv(.c) void {
    exec.Debug(base, flags);
}
fn lvoAddTaskEndHook(base: *ExecBase, task: ?*Task, hook: *sdk.exec.TaskEndHook) callconv(.c) void {
    exec.AddTaskEndHook(base, task, hook);
}
fn lvoRemTaskEndHook(base: *ExecBase, hook: *sdk.exec.TaskEndHook) callconv(.c) void {
    exec.RemTaskEndHook(base, hook);
}

fn lvoLogControl(base: *ExecBase, what: u32, value: isize) callconv(.c) isize {
    return exec.LogControl(base, what, value);
}

fn lvoInitLock(base: *ExecBase, lock: *sdk.exec.Lock, name: ?[*:0]const u8, order: u32, flags: u32) callconv(.c) void {
    exec.InitLock(base, lock, name, order, flags);
}

fn lvoAcquireLock(base: *ExecBase, lock: *sdk.exec.Lock) callconv(.c) void {
    exec.AcquireLock(base, lock);
}

fn lvoAttemptLock(base: *ExecBase, lock: *sdk.exec.Lock) callconv(.c) bool {
    return exec.AttemptLock(base, lock);
}

fn lvoReleaseLock(base: *ExecBase, lock: *sdk.exec.Lock) callconv(.c) void {
    exec.ReleaseLock(base, lock);
}

fn lvoHoldOtherCores(base: *ExecBase) callconv(.c) void {
    exec.HoldOtherCores(base);
}

fn lvoReleaseOtherCores(base: *ExecBase) callconv(.c) void {
    exec.ReleaseOtherCores(base);
}

fn lvoSetTaskAffinity(base: *ExecBase, task: ?*Task, core: u32) callconv(.c) u32 {
    return exec.SetTaskAffinity(base, task, core);
}

fn lvoCoreTask(base: *ExecBase, core: u32) callconv(.c) ?*Task {
    return exec.CoreTask(base, core);
}

fn lvoReadCoreTimes(base: *ExecBase, core: u32, times: *sdk.exec.CoreTimes) callconv(.c) bool {
    return exec.ReadCoreTimes(base, core, times);
}

fn lvoDetachLibrary(base: *ExecBase, library: *Library) callconv(.c) void {
    exec.DetachLibrary(base, library);
}

fn lvoSetTaskEndMsg(base: *ExecBase, task: ?*Task, msg: ?*Message) callconv(.c) void {
    exec.SetTaskEndMsg(base, task, msg);
}

fn lvoRemoveMsg(base: *ExecBase, port: *MsgPort, msg: *Message) callconv(.c) bool {
    return exec.RemoveMsg(base, port, msg);
}

fn lvoSafePutToPort(base: *ExecBase, message: *Message, name: [*:0]const u8) callconv(.c) bool {
    return exec.SafePutToPort(base, message, name);
}

fn lvoBeginSystemMemory(base: *ExecBase) callconv(.c) void {
    exec.BeginSystemMemory(base);
}

fn lvoEndSystemMemory(base: *ExecBase) callconv(.c) void {
    exec.EndSystemMemory(base);
}

fn lvoSetMemOwner(base: *ExecBase, memory_block: ?*anyopaque, task: ?*Task) callconv(.c) bool {
    return exec.SetMemOwner(base, memory_block, task);
}

fn lvoMemDebug(base: *ExecBase, action: u32, info: ?*MemDebugInfo, found: ?[*]MemDamage, found_max: u32) callconv(.c) u32 {
    return exec.MemDebug(base, action, info, found, found_max);
}

// --- waitables -----------------------------------------------------------------

fn lvoSignalWaitable(base: *ExecBase, waitable: *Waitable) callconv(.c) void {
    exec.SignalWaitable(base, waitable);
}

fn lvoResetWaitable(base: *ExecBase, waitable: *Waitable) callconv(.c) void {
    exec.ResetWaitable(base, waitable);
}

fn lvoWaitForAny(base: *ExecBase, waitables: [*]const *Waitable, count: u32, timeout_us: u64) callconv(.c) i32 {
    return exec.WaitForAny(base, waitables, count, timeout_us);
}

// --- work shared between the cores ------------------------------------------

fn lvoShareWork(base: *ExecBase, work: WorkFn, data: ?*anyopaque, parts: u32) callconv(.c) u32 {
    return exec.ShareWork(base, work, data, parts);
}
fn lvoLockCoreTasks(base: *ExecBase, core: u32) callconv(.c) ?*sdk.exec.CoreTasks {
    return exec.LockCoreTasks(base, core);
}
fn lvoUnlockCoreTasks(base: *ExecBase, core: u32) callconv(.c) void {
    exec.UnlockCoreTasks(base, core);
}
fn lvoCoreCount(base: *ExecBase) callconv(.c) u32 {
    return exec.CoreCount(base);
}
fn lvoGetTimeBase(base: *ExecBase) callconv(.c) u64 {
    return exec.GetTimeBase(base);
}
fn lvoUptimeUs(base: *ExecBase) callconv(.c) u64 {
    return exec.UptimeUs(base);
}
fn lvoSpinUs(base: *ExecBase, us: u64) callconv(.c) void {
    exec.SpinUs(base, us);
}
fn lvoFlushMemory(base: *ExecBase, hook: ?*sdk.exec.FlushHook) callconv(.c) usize {
    return exec.FlushMemory(base, hook);
}
fn lvoGetTaskSpot(base: *ExecBase, task: *Task, spot: *sdk.exec.TaskSpot) callconv(.c) bool {
    return exec.GetTaskSpot(base, task, spot);
}
fn lvoKillTask(base: *ExecBase, task: *Task) callconv(.c) bool {
    return exec.KillTask(base, task);
}
fn lvoFindTaskById(base: *ExecBase, id: u32) callconv(.c) ?*Task {
    return exec.FindTaskById(base, id);
}
fn lvoPostWork(base: *ExecBase, job: *sdk.exec.WorkJob) callconv(.c) void {
    exec.PostWork(base, job);
}

// --- tests (host: ./zig build test) -----------------------------------------

const testing = std.testing;

test "LockExecList hands back exec's own lists, and IntVector its own vectors" {
    try exec.setUp();
    defer exec.deinit();
    const base = exec.SysBase;

    // Each number is the list it says it is, and it is exec's list, not a
    // copy: the addresses are the ones in the base.
    try testing.expectEqual(&base.lib_list, lvoLockExecListFor(sdk.exec.EXECLIST_LIBRARIES).?);
    lvoUnlockExecList(base, sdk.exec.EXECLIST_LIBRARIES);
    try testing.expectEqual(&base.device_list, lvoLockExecListFor(sdk.exec.EXECLIST_DEVICES).?);
    lvoUnlockExecList(base, sdk.exec.EXECLIST_DEVICES);
    try testing.expectEqual(&base.resource_list, lvoLockExecListFor(sdk.exec.EXECLIST_RESOURCES).?);
    lvoUnlockExecList(base, sdk.exec.EXECLIST_RESOURCES);
    try testing.expectEqual(&base.port_list, lvoLockExecListFor(sdk.exec.EXECLIST_PORTS).?);
    lvoUnlockExecList(base, sdk.exec.EXECLIST_PORTS);
    try testing.expectEqual(&base.sem_list, lvoLockExecListFor(sdk.exec.EXECLIST_SEMAPHORES).?);
    lvoUnlockExecList(base, sdk.exec.EXECLIST_SEMAPHORES);
    try testing.expectEqual(&base.mem_list, lvoLockExecListFor(sdk.exec.EXECLIST_MEMORY).?);
    lvoUnlockExecList(base, sdk.exec.EXECLIST_MEMORY);
    // The tasks are no one list: each core has its own, which
    // LockCoreTasks answers.
    try testing.expect(lvoLockExecListFor(sdk.exec.EXECLIST_TASK_READY) == null);
    try testing.expect(lvoLockExecListFor(sdk.exec.EXECLIST_TASK_WAIT) == null);
    try testing.expectEqual(&base.cpus_at[0].tasks, lvoLockCoreTasks(base, 0).?);
    try testing.expect(base.cpus_at[0].tasks_lock != 0);
    lvoUnlockCoreTasks(base, 0);
    try testing.expectEqual(@as(u32, 0), base.cpus_at[0].tasks_lock);
    // Past the last core the machine runs: nothing, and nothing taken.
    try testing.expect(lvoLockCoreTasks(base, base.cores_running) == null);
    lvoUnlockCoreTasks(base, base.cores_running);
    // And that last core is the one CoreCount names, so a program that
    // asks it and then walks what it said reaches every core and stops.
    try testing.expectEqual(base.cores_running, lvoCoreCount(base));
    try testing.expect(lvoCoreCount(base) >= 1);
    // The counter's rate: the host tests' is the ESP32-S3's, and through
    // the table it is what the function answers.
    try testing.expectEqual(@as(u64, sdk.hardware.systimer.SYSTIMER_HZ), lvoGetTimeBase(base));
    try testing.expectEqual(lvoGetTimeBase(base), @as(*sdk.interface.exec.ExecBase, @ptrCast(base)).GetTimeBase());
    // UptimeUs and SpinUs read the chip's counter, which the host has
    // not got: that each is at its slot is the table's own test.
    var counted: u32 = 0;
    while (lvoLockCoreTasks(base, counted)) |_| {
        lvoUnlockCoreTasks(base, counted);
        counted += 1;
    }
    try testing.expectEqual(lvoCoreCount(base), counted);
    try testing.expectEqual(&base.mem_handlers, lvoLockExecListFor(sdk.exec.EXECLIST_MEM_HANDLERS).?);
    lvoUnlockExecList(base, sdk.exec.EXECLIST_MEM_HANDLERS);
    // A number it has not got is no list at all.
    try testing.expect(lvoLockExecListFor(9999) == null);
    lvoUnlockExecList(base, 9999);

    // exec.library is on the list this call hands back, which is the whole
    // point of handing it back.
    try testing.expect(exec.FindName(exec.SysBase, lvoLockExecListFor(sdk.exec.EXECLIST_LIBRARIES).?, exec.LIBRARY_NAME) != null);
    lvoUnlockExecList(base, sdk.exec.EXECLIST_LIBRARIES);

    // A vector per source, and nothing past the last.
    try testing.expect(lvoIntVector(base, 0) != null);
    try testing.expect(lvoIntVector(base, sdk.hardware.intbits.INTB_COUNT - 1) != null);
    try testing.expect(lvoIntVector(base, sdk.hardware.intbits.INTB_COUNT) == null);
    try testing.expectEqual(&base.int_vects[7], lvoIntVector(base, 7).?);
}

/// The call as a program makes it, without a jump table to go through.
fn lvoLockExecListFor(which: u32) ?*List {
    return lvoLockExecList(exec.SysBase, which);
}

test "every wrapper hands its parameters on, in order, to the call it is named after" {
    // Alert takes the caller's address, which only the wrapper has, and
    // hands on to the helper that takes it.
    try sdk.exec.libraries.checkForwarding(@embedFile("exec_lvo.zig"), exec.LVO, &.{"Alert"});
}

test "the vector table: every function of the SDK's LVO at its slot" {
    // The two reserved slots are in the table but not in the LVO.
    try testing.expectEqual(sdk.exec.libraries.standard_vectors + @typeInfo(exec.LVO).@"struct".decls.len + reserved_slots, exec_vectors.len);
    inline for (@typeInfo(exec.LVO).@"struct".decls) |d| {
        const index: usize = @intCast(@divExact(-@field(exec.LVO, d.name), sdk.exec.slot_size) - 1);
        try testing.expectEqual(vec(@field(@This(), "lvo" ++ d.name)), exec_vectors[index]);
    }
}

/// A table of three calls with a slot left out between them, as the
/// generated interface would have it, for the test of the contract check.
const MadeUpLVO = struct {
    pub const First = sdk.exec.libraries.lvo(4);
    pub const Second = sdk.exec.libraries.lvo(5);
    pub const Third = sdk.exec.libraries.lvo(7);
};

test "a module's contract files hold one contract for each call, or the calls are named" {
    const faults = sdk.exec.libraries.contractFaults;
    const first =
        \\//! The first call's file.
        \\
        \\/// Does the first thing.
        \\///
        \\/// SINCE: 1.0. LVO -20.
        \\pub fn First(base: *Base) void {}
        \\
    ;
    const second_and_third =
        \\/// Does the second thing.
        \\///
        \\/// SYNOPSIS:
        \\/// ```zig
        \\/// pub fn Third(base: *Base) void
        \\/// ```
        \\///
        \\/// SINCE: 1.0. LVO -24.
        \\pub fn Second(base: *Base) void {}
        \\
        \\/// Does the third thing.
        \\///
        \\/// SINCE: 1.2. LVO -32.
        \\pub fn Third(base: *Base) void {}
        \\
    ;
    // A helper named like nothing in the table, and a call whose doc
    // comment names no LVO: neither is a contract.
    const no_contract =
        \\/// Helps.
        \\pub fn helper(base: *Base) void {}
        \\
        \\/// Does the third thing, and says no LVO.
        \\pub fn Third(base: *Base) void {}
        \\
    ;
    // A doc comment parted from its call by a line is no longer its.
    const parted =
        \\/// Does the first thing.
        \\///
        \\/// SINCE: 1.0. LVO -20.
        \\
        \\pub fn First(base: *Base) void {}
        \\
    ;
    const who = "made-up.library";
    // One contract each, in any order of the files: nothing to say.
    try testing.expectEqualStrings("", comptime faults(&.{ first, second_and_third }, MadeUpLVO, who, "pub fn "));
    try testing.expectEqualStrings("", comptime faults(&.{ second_and_third, no_contract, first }, MadeUpLVO, who, "pub fn "));
    // A file left out: its calls are named, in the table's order.
    try testing.expectEqualStrings(" First", comptime faults(&.{second_and_third}, MadeUpLVO, who, "pub fn "));
    try testing.expectEqualStrings(" Second Third", comptime faults(&.{first}, MadeUpLVO, who, "pub fn "));
    try testing.expectEqualStrings(" First Second Third", comptime faults(&.{}, MadeUpLVO, who, "pub fn "));
    // What is no contract does not count as one.
    try testing.expectEqualStrings(" First Second Third", comptime faults(&.{no_contract}, MadeUpLVO, who, "pub fn "));
    try testing.expectEqualStrings(" First", comptime faults(&.{ parted, second_and_third }, MadeUpLVO, who, "pub fn "));
    // A file in the list twice: as many contracts too many.
    try testing.expectEqualStrings(" First(twice)", comptime faults(&.{ first, second_and_third, first }, MadeUpLVO, who, "pub fn "));
    try testing.expectEqualStrings(" Second(twice) Third(twice)", comptime faults(&.{ first, second_and_third, second_and_third }, MadeUpLVO, who, "pub fn "));
    // Both at once: what is missing first, then what is there twice.
    try testing.expectEqualStrings(" First Second(twice) Third(twice)", comptime faults(&.{ second_and_third, second_and_third }, MadeUpLVO, who, "pub fn "));
}
