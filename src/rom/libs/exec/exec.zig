// SPDX-License-Identifier: MPL-2.0
//! exec, the kernel core. It owns the system memory list and the library
//! list, and SysBase is its own library base - on that list as
//! "exec.library", with exec's functions in its jump table, so that exec
//! is reached exactly as every other module is.
//!
//! **The jump table is exec_lvo.zig.** Each of its 111 entries is an
//! `lvo<Name>` wrapper there that hands over to an implementation in the
//! folders beside this file - list/, library/, memory/, interrupt/, task/,
//! ports/, locks/, device/, resident/, cache/ and rawio/ - a file per call,
//! carrying the call's full contract. The wrapper is the slot, which is why
//! it is the one piece of code allowed to reach an implementation directly.
//!
//! exec's ROM tag and init routine are exec_init.zig. This file holds
//! ExecBase and SysBase, what the bootstrap hands exec, the names the rest
//! of the kernel reaches exec by, and exec's host tests; the tests of the
//! jump table itself are with it.

const std = @import("std");
const sdk = @import("sdk");
/// exec.library's jump table: the wrapper in each slot, and the table.
const exec_lvo = @import("exec_lvo.zig");
/// exec's ROM tag and its init routine.
const exec_init = @import("exec_init.zig");

// The tag is an export in .resident, found there by its address; this
// keeps it in whatever is built from exec.
comptime {
    _ = &exec_init.exec_tag;
}
/// Libraries: making, adding, opening, patching, expunging (library/, and
/// the four standard vectors in exec_base.zig).
const _library = @import("library/_library.zig");
const _workers = @import("task/_workers.zig");
const exec_base = @import("exec_base.zig");
/// Memory regions, pools and the allocation trace (memory/).
const _memory = @import("memory/_memory.zig");
const _index = @import("memory/_index.zig");
const _spares = @import("memory/_spares.zig");
/// The allocation trace the shell reads and sets, in the base
/// (`ExecBase.mem_trace`).
pub const Trace = _memory.Trace;
/// Interrupt handlers, server chains, software interrupts, Disable
/// (interrupt/).
pub const Interrupt = sdk.exec.Interrupt;
pub const IntVector = sdk.exec.IntVector;
pub const IntHandlerFn = sdk.exec.IntHandlerFn;
pub const IntServerFn = sdk.exec.IntServerFn;
pub const InterruptHardware = _interrupt.InterruptHardware;
pub const SetIntVector = @import("interrupt/setintvector.zig").SetIntVector;
pub const AddIntServer = @import("interrupt/addintserver.zig").AddIntServer;
pub const RemIntServer = @import("interrupt/remintserver.zig").RemIntServer;
pub const Disable = @import("interrupt/disable.zig").Disable;
pub const Enable = @import("interrupt/enable.zig").Enable;
pub const dispatchInterrupt = _interrupt.dispatchInterrupt;
pub const Cause = @import("interrupt/cause.zig").Cause;
pub const SoftIntFn = sdk.exec.SoftIntFn;
pub const dispatchSoftInts = _interrupt.dispatchSoftInts;

/// CPU exceptions, trap codes and alerts (interrupt/).
const _interrupt = @import("interrupt/_interrupt.zig");
pub const TrapInfo = sdk.exec.TrapInfo;
pub const TrapFn = sdk.exec.TrapFn;
pub const AlertFn = _interrupt.AlertFn;
pub const Alert = @import("interrupt/alert.zig").Alert;
pub const AlertAt = @import("interrupt/alertat.zig").AlertAt;
pub const SetTrapCode = @import("interrupt/settrapcode.zig").SetTrapCode;
pub const dispatchTrap = _interrupt.dispatchTrap;
pub const AT_DeadEnd = sdk.exec.AT_DeadEnd;
pub const AT_Recovery = sdk.exec.AT_Recovery;
pub const ACPU_Base = sdk.exec.ACPU_Base;
pub const AN_KernelPanic = sdk.exec.AN_KernelPanic;
pub const AN_ProgramPanic = sdk.exec.AN_ProgramPanic;
pub const kernelPanic = _interrupt.kernelPanic;
pub const ColdReboot = @import("interrupt/coldreboot.zig").ColdReboot;

/// How alerts are shown; the kernel sets it before the bootstrap.
pub const alert_hook = &_interrupt.alert_hook;
/// Software Failure (failure/): a failed task held and asked about on the
/// display - Suspend, Kill or Reboot - which the chip's alert display
/// hands it to, and a recoverable alert shown there too.
pub const failure = @import("failure/_failure.zig");

/// RawDoFmt, the system's one formatter, and exec's own console (rawio/).
const _rawio = @import("rawio/_rawio.zig");
pub const RawDoFmt = @import("rawio/rawdofmt.zig").RawDoFmt;
pub const RawPutChar = @import("rawio/rawputchar.zig").RawPutChar;
pub const RawPutFmt = @import("rawio/rawputfmt.zig").RawPutFmt;
pub const RawMayGetChar = @import("rawio/rawmaygetchar.zig").RawMayGetChar;
pub const RawIOInit = @import("rawio/rawioinit.zig").RawIOInit;

/// The system log (log/): everything the raw port writes, kept in a ring.
const _log = @import("log/_log.zig");
pub const ReadLog = @import("log/readlog.zig").ReadLog;
pub const SetLogSignal = @import("log/setlogsignal.zig").SetLogSignal;
pub const LogControl = @import("log/logcontrol.zig").LogControl;
pub const InitLock = @import("locks/initlock.zig").InitLock;
pub const AcquireLock = @import("locks/acquirelock.zig").AcquireLock;
pub const AttemptLock = @import("locks/attemptlock.zig").AttemptLock;
pub const ReleaseLock = @import("locks/releaselock.zig").ReleaseLock;
pub const HoldOtherCores = @import("interrupt/holdothercores.zig").HoldOtherCores;
pub const ReleaseOtherCores = @import("interrupt/releaseothercores.zig").ReleaseOtherCores;
pub const Debug = @import("debug/debug.zig").Debug;
pub const DebugHardware = @import("debug/_debug.zig").DebugHardware;
/// The chip's part of the ROM debugger, which the kernel installs.
pub const debug_hardware = &@import("debug/_debug.zig").debug_hardware;
pub const tickLog = _log.tickLog;
/// From core 0's tick, and from the kernel's timer at the soonest time
/// limit it was told (`clock_hardware.wake`): the waiters of WaitForAny
/// whose time has run out.
pub const expireWaitables = @import("waitable/_waitable.zig").expireWaitables;
/// The log's clock, microseconds since the boot; the kernel sets it.
pub const log_clock = &_log.clock;
/// The machine's clock, which the kernel's root sets before exec is made
/// (`time/_time.zig`).
pub const clock_hardware = &@import("time/_time.zig").clock;
pub const log_ring = &_log.ring;
pub const log_mirror = &_log.mirror_wanted;
pub const setLogMirror = _rawio.setMirror;
pub const kprintf = _rawio.kprintf;
/// One byte to the raw port and the log, as kprintf sends each: for an
/// output function that hands on bytes another formatter wrote.
pub const kputc = _rawio.putChar;
pub const klog = _rawio.klog;
pub const PutChProc = sdk.exec.PutChProc;
pub const RawIOHardware = _rawio.RawIOHardware;
/// A second place the kernel sends the raw output to, where the machine
/// has one: the screen a firmware lit, on a machine with no serial port.
pub const setBoardMirror = _rawio.setBoardMirror;
/// The raw port's hardware: exec's own UART0 driver (rawio/_rawio.zig). Host
/// tests put their stub here.
pub const raw_io_hardware = &_rawio.raw_io_hardware;

/// The caches, and the two buses onto external memory (cache/).
const _cache = @import("cache/_cache.zig");
pub const CacheClearU = @import("cache/cacheclearu.zig").CacheClearU;
pub const CacheClearE = @import("cache/cachecleare.zig").CacheClearE;
pub const CachePreDMA = @import("cache/cachepredma.zig").CachePreDMA;
pub const CachePostDMA = @import("cache/cachepostdma.zig").CachePostDMA;
pub const CodeAddress = @import("cache/codeaddress.zig").CodeAddress;
pub const CodeMap = _cache.CodeMap;
/// Where loaded code runs (dos's LoadSeg); host tests point it at their own
/// memory.
pub const code_map = &_cache.code_map;
pub const CacheHardware = _cache.CacheHardware;
/// The caches' hardware: exec's own cache driver (cache/_cache.zig). Host
/// tests put their stub here.
pub const cache_hardware = &_cache.cache_hardware;

/// Tasks, signals and the scheduler (task/).
const _task = @import("task/_task.zig");
pub const Task = sdk.exec.Task;
pub const TaskState = sdk.exec.TaskState;
pub const TaskFn = sdk.exec.TaskFn;
pub const TaskSwitchFn = sdk.exec.TaskSwitchFn;
pub const TF_SWITCH = sdk.exec.TF_SWITCH;
pub const TF_LAUNCH = sdk.exec.TF_LAUNCH;
pub const TaskHardware = _task.TaskHardware;
pub const AddTask = @import("task/addtask.zig").AddTask;
pub const RemTask = @import("task/remtask.zig").RemTask;
pub const AddTaskEndHook = @import("task/addtaskendhook.zig").AddTaskEndHook;
pub const RemTaskEndHook = @import("task/remtaskendhook.zig").RemTaskEndHook;
pub const FindTask = @import("task/findtask.zig").FindTask;
pub const SetTaskPri = @import("task/settaskpri.zig").SetTaskPri;
pub const SetTaskAffinity = @import("task/settaskaffinity.zig").SetTaskAffinity;
pub const CoreTask = @import("task/coretask.zig").CoreTask;
pub const GetTaskSpot = @import("task/gettaskspot.zig").GetTaskSpot;
pub const KillTask = @import("task/killtask.zig").KillTask;
pub const FindTaskById = @import("task/findtaskbyid.zig").FindTaskById;
pub const ReadCoreTimes = @import("task/readcoretimes.zig").ReadCoreTimes;
pub const DetachLibrary = @import("library/detachlibrary.zig").DetachLibrary;
pub const SetTaskEndMsg = @import("task/settaskendmsg.zig").SetTaskEndMsg;
pub const RemoveMsg = @import("ports/removemsg.zig").RemoveMsg;
pub const SafePutToPort = @import("ports/safeputtoport.zig").SafePutToPort;
pub const BeginSystemMemory = @import("memory/beginsystemmemory.zig").BeginSystemMemory;
pub const EndSystemMemory = @import("memory/endsystemmemory.zig").EndSystemMemory;
pub const SetMemOwner = @import("memory/setmemowner.zig").SetMemOwner;
pub const MemDebug = @import("memory/memdebug.zig").MemDebug;
pub const SignalWaitable = @import("waitable/signalwaitable.zig").SignalWaitable;
pub const ResetWaitable = @import("waitable/resetwaitable.zig").ResetWaitable;
pub const WaitForAny = @import("waitable/waitforany.zig").WaitForAny;
pub const ShareWork = @import("task/sharework.zig").ShareWork;
pub const PostWork = @import("task/postwork.zig").PostWork;
pub const CoreCount = @import("task/corecount.zig").CoreCount;
pub const GetTimeBase = @import("time/gettimebase.zig").GetTimeBase;
pub const UptimeUs = @import("time/uptimeus.zig").UptimeUs;
pub const SpinUs = @import("time/spinus.zig").SpinUs;
pub const LockCoreTasks = @import("task/lockcoretasks.zig").LockCoreTasks;
pub const UnlockCoreTasks = @import("task/unlockcoretasks.zig").UnlockCoreTasks;
pub const CreateTask = @import("task/createtask.zig").CreateTask;
pub const NewStackRun = @import("task/newstackrun.zig").NewStackRun;
pub const StackRun = @import("task/stackrun.zig").StackRun;
pub const startMultitasking = _task.startMultitasking;
pub const interruptEnter = _task.interruptEnter;
pub const interruptExit = _task.interruptExit;
pub const tickQuantum = _task.tickQuantum;
/// The other cores' part (task/_task.zig): a core's idle task made before
/// it starts, its start, its idle loop, and its cross-core interrupt; and
/// an idle task's sleep its cycle counter missed.
pub const prepareCore = _task.prepareCore;
pub const coreStarted = _task.coreStarted;
pub const idleHere = _task.idleHere;
pub const idleSlept = _task.idleSlept;
pub const crossCorePoke = _task.crossCorePoke;

/// Signals and task exceptions (task/).
pub const Signal = @import("task/signal.zig").Signal;
pub const Wait = @import("task/wait.zig").Wait;
pub const SetSignal = @import("task/setsignal.zig").SetSignal;
pub const AllocSignal = @import("task/allocsignal.zig").AllocSignal;
pub const FreeSignal = @import("task/freesignal.zig").FreeSignal;
pub const SetExcept = @import("task/setexcept.zig").SetExcept;
pub const ExceptFn = sdk.exec.tasks.ExceptFn;
pub const SIGF_ABORT = sdk.exec.tasks.SIGF_ABORT;
pub const SIGF_CHILD = sdk.exec.tasks.SIGF_CHILD;
pub const SIGF_SINGLE = sdk.exec.tasks.SIGF_SINGLE;
pub const SIGF_DOS = sdk.exec.tasks.SIGF_DOS;
pub const SIGBREAKF_CTRL_C = sdk.exec.tasks.SIGBREAKF_CTRL_C;
pub const SIGBREAKF_CTRL_D = sdk.exec.tasks.SIGBREAKF_CTRL_D;
pub const SIGBREAKF_CTRL_E = sdk.exec.tasks.SIGBREAKF_CTRL_E;
pub const SIGBREAKF_CTRL_F = sdk.exec.tasks.SIGBREAKF_CTRL_F;

/// Messages, which are passed by pointer and never copied (ports/).
pub const Message = sdk.exec.Message;
pub const PutMsg = @import("ports/putmsg.zig").PutMsg;
pub const GetMsg = @import("ports/getmsg.zig").GetMsg;
pub const ReplyMsg = @import("ports/replymsg.zig").ReplyMsg;

/// Message ports, and what each does when a message arrives (ports/).
pub const MsgPort = sdk.exec.MsgPort;
pub const WaitPort = @import("ports/waitport.zig").WaitPort;
pub const AddPort = @import("ports/addport.zig").AddPort;
pub const RemPort = @import("ports/remport.zig").RemPort;
pub const FindPort = @import("ports/findport.zig").FindPort;
pub const CreateMsgPort = @import("ports/createmsgport.zig").CreateMsgPort;
pub const DeleteMsgPort = @import("ports/deletemsgport.zig").DeleteMsgPort;
pub const PF_ACTION = sdk.exec.PF_ACTION;
pub const PA_SIGNAL = sdk.exec.PA_SIGNAL;
pub const PA_SOFTINT = sdk.exec.PA_SOFTINT;
pub const PA_IGNORE = sdk.exec.PA_IGNORE;

/// Signal semaphores: the lock for a holder that may wait (locks/).
const _locks = @import("locks/_locks.zig");
pub const SignalSemaphore = sdk.exec.SignalSemaphore;
pub const SemaphoreRequest = sdk.exec.SemaphoreRequest;
pub const InitSemaphore = @import("locks/initsemaphore.zig").InitSemaphore;
pub const ObtainSemaphore = @import("locks/obtainsemaphore.zig").ObtainSemaphore;
pub const ObtainSemaphoreShared = @import("locks/obtainsemaphoreshared.zig").ObtainSemaphoreShared;
pub const AttemptSemaphore = @import("locks/attemptsemaphore.zig").AttemptSemaphore;
pub const AttemptSemaphoreShared = @import("locks/attemptsemaphoreshared.zig").AttemptSemaphoreShared;
pub const ReleaseSemaphore = @import("locks/releasesemaphore.zig").ReleaseSemaphore;
pub const ObtainSemaphoreList = @import("locks/obtainsemaphorelist.zig").ObtainSemaphoreList;
pub const ReleaseSemaphoreList = @import("locks/releasesemaphorelist.zig").ReleaseSemaphoreList;
pub const AddSemaphore = @import("locks/addsemaphore.zig").AddSemaphore;
pub const RemSemaphore = @import("locks/remsemaphore.zig").RemSemaphore;
pub const FindSemaphore = @import("locks/findsemaphore.zig").FindSemaphore;
pub const AN_SemCorrupt = sdk.exec.AN_SemCorrupt;
pub const SemaphoreMessage = sdk.exec.SemaphoreMessage;
pub const Procure = @import("locks/procure.zig").Procure;
pub const Vacate = @import("locks/vacate.zig").Vacate;
pub const SM_EXCLUSIVE = sdk.exec.SM_EXCLUSIVE;
pub const SM_SHARED = sdk.exec.SM_SHARED;
pub const SFF_SAR = _task.SFF_SAR;
pub const SFF_TQE = _task.SFF_TQE;

/// How exec builds and switches task contexts; the kernel sets it before
/// the bootstrap (the default switches nothing, for host tests).
pub const task_hardware = &_task.task_hardware;
/// A context's frames walked, and the ROM's addresses marked: the parts
/// of a CPU's `TaskHardware.spot`.
pub const walkFrames = _task.walkFrames;
pub const markRom = _task.markRom;

/// True once initExec has run (the kernel's trap code checks it).
pub var initialized = false;

/// Doubly linked lists, and the nodes on them (list/).
pub const Node = sdk.exec.Node;
pub const NodeType = sdk.exec.NodeType;
pub const List = sdk.exec.List;
pub const NewList = @import("list/newlist.zig").NewList;
pub const AddHead = @import("list/addhead.zig").AddHead;
pub const AddTail = @import("list/addtail.zig").AddTail;
pub const Insert = @import("list/insert.zig").Insert;
pub const Remove = @import("list/remove.zig").Remove;
pub const RemHead = @import("list/remhead.zig").RemHead;
pub const RemTail = @import("list/remtail.zig").RemTail;
pub const Enqueue = @import("list/enqueue.zig").Enqueue;
pub const FindName = @import("list/findname.zig").FindName;
pub const LockExecList = @import("list/lockexeclist.zig").LockExecList;
pub const UnlockExecList = @import("list/unlockexeclist.zig").UnlockExecList;

pub const MemHeader = sdk.exec.MemHeader;
pub const MemChunk = sdk.exec.MemChunk;
pub const CreateMemHeader = @import("memory/creatememheader.zig").CreateMemHeader;
pub const AddMemList = @import("memory/addmemlist.zig").AddMemList;
pub const Allocate = @import("memory/allocate.zig").Allocate;
pub const Deallocate = @import("memory/deallocate.zig").Deallocate;
pub const AllocMem = @import("memory/allocmem.zig").AllocMem;
pub const FreeMem = @import("memory/freemem.zig").FreeMem;
pub const AvailMem = @import("memory/availmem.zig").AvailMem;
pub const AllocVec = @import("memory/allocvec.zig").AllocVec;
pub const FreeVec = @import("memory/freevec.zig").FreeVec;
pub const CreatePool = @import("memory/createpool.zig").CreatePool;
pub const DeletePool = @import("memory/deletepool.zig").DeletePool;
pub const AllocPooled = @import("memory/allocpooled.zig").AllocPooled;
pub const FreePooled = @import("memory/freepooled.zig").FreePooled;
/// Copying and filling memory (memory/).
pub const CopyMem = @import("memory/copymem.zig").CopyMem;
pub const CopyMemQuick = @import("memory/copymemquick.zig").CopyMemQuick;
pub const SetMem = @import("memory/setmem.zig").SetMem;

/// Devices: a library with BeginIO and AbortIO, opened with a request
/// (device/).
pub const Device = sdk.exec.Device;
pub const Unit = sdk.exec.Unit;
pub const IORequest = sdk.exec.IORequest;
pub const IOStdReq = sdk.exec.IOStdReq;
pub const AddDevice = @import("device/adddevice.zig").AddDevice;
pub const RemDevice = @import("device/remdevice.zig").RemDevice;
pub const OpenDevice = @import("device/opendevice.zig").OpenDevice;
pub const CloseDevice = @import("device/closedevice.zig").CloseDevice;
pub const DEV_BEGINIO = sdk.exec.DEV_BEGINIO;
pub const DEV_ABORTIO = sdk.exec.DEV_ABORTIO;
pub const IOF_QUICK = sdk.exec.IOF_QUICK;
pub const IOERR_OPENFAIL = sdk.exec.IOERR_OPENFAIL;
pub const IOERR_ABORTED = sdk.exec.IOERR_ABORTED;
pub const IOERR_NOCMD = sdk.exec.IOERR_NOCMD;
pub const IOERR_BADLENGTH = sdk.exec.IOERR_BADLENGTH;
pub const IOERR_NOREPLYPORT = sdk.exec.IOERR_NOREPLYPORT;
pub const CMD_READ = sdk.exec.CMD_READ;
pub const CMD_WRITE = sdk.exec.CMD_WRITE;

/// Resources: named system objects with no open count.
pub const AddResource = @import("library/addresource.zig").AddResource;
pub const RemResource = @import("library/remresource.zig").RemResource;
pub const OpenResource = @import("library/openresource.zig").OpenResource;

/// I/O on an open device, and the IOF_QUICK protocol it turns on
/// (device/; the protocol is described in device/doio.zig).
pub const DoIO = @import("device/doio.zig").DoIO;
pub const SendIO = @import("device/sendio.zig").SendIO;
pub const WaitIO = @import("device/waitio.zig").WaitIO;
pub const ReplyIO = @import("device/replyio.zig").ReplyIO;
pub const CheckIO = @import("device/checkio.zig").CheckIO;
pub const AbortIO = @import("device/abortio.zig").AbortIO;
pub const CreateIORequest = @import("device/createiorequest.zig").CreateIORequest;
pub const DeleteIORequest = @import("device/deleteiorequest.zig").DeleteIORequest;

/// ROM tags: what marks a module in an image, and what starts one
/// (resident/).
const _resident = @import("resident/_resident.zig");
pub const Resident = sdk.exec.Resident;
pub const InitTable = sdk.exec.InitTable;
pub const ResidentInitFn = sdk.exec.ResidentInitFn;
pub const RTC_MATCHWORD = sdk.exec.RTC_MATCHWORD;
pub const RTF_COLDSTART = sdk.exec.RTF_COLDSTART;
pub const RTF_SINGLETASK = sdk.exec.RTF_SINGLETASK;
pub const RTF_AFTERDOS = sdk.exec.RTF_AFTERDOS;
pub const RTF_AUTOINIT = sdk.exec.RTF_AUTOINIT;
pub const AG_MakeLib = sdk.exec.AG_MakeLib;
pub const FindResident = @import("resident/findresident.zig").FindResident;
pub const InitCode = @import("resident/initcode.zig").InitCode;
pub const InitResident = @import("resident/initresident.zig").InitResident;
pub const ResModules = @import("resident/resmodules.zig").ResModules;
pub const initResidents = _resident.initResidents;
/// A ROM tag by name, with no exec needed; the bootstrap finds exec's own
/// tag with it.
pub const findTag = _resident.findTag;
/// Laying exec.library out, for the bootstrap, which builds it before
/// there is an ExecBase (library/_library.zig).
pub const librarySizes = _library.librarySizes;
pub const buildLibrary = _library.buildLibrary;
/// Frees a library's memory, jump table included (library/_library.zig).
pub const freeLibraryMemory = _library.freeLibraryMemory;
/// A task's own code, run as its entry runs it (task/_task.zig).
pub const runCode = _task.runCode;
/// Whether anything listens to an interrupt number (interrupt/_interrupt.zig).
pub const inUse = _interrupt.inUse;
/// The formatter with no base, for the path that reports a broken machine
/// and may run before there is one (rawio/_rawio.zig).
pub const format = _rawio.format;
pub const AddMemHandler = @import("memory/addmemhandler.zig").AddMemHandler;
pub const RemMemHandler = @import("memory/remmemhandler.zig").RemMemHandler;
pub const FlushMemory = @import("memory/flushmemory.zig").FlushMemory;
pub const MemHandlerData = sdk.exec.MemHandlerData;
pub const MemHandlerFn = sdk.exec.MemHandlerFn;
pub const MEMHF_RECYCLE = sdk.exec.MEMHF_RECYCLE;
pub const MEMHF_FLUSH = sdk.exec.MEMHF_FLUSH;
pub const FlushHook = sdk.exec.FlushHook;
pub const FLUSH_EXPUNGING = sdk.exec.FLUSH_EXPUNGING;
pub const FLUSH_GONE = sdk.exec.FLUSH_GONE;
pub const FLUSH_KEPT = sdk.exec.FLUSH_KEPT;
pub const MEM_DID_NOTHING = sdk.exec.MEM_DID_NOTHING;
pub const MEM_ALL_DONE = sdk.exec.MEM_ALL_DONE;
pub const MEM_TRY_AGAIN = sdk.exec.MEM_TRY_AGAIN;
pub const MEM_BLOCKSIZE = sdk.exec.MEM_BLOCKSIZE;
pub const MEM_BLOCKMASK = sdk.exec.MEM_BLOCKMASK;
pub const MEMF_ANY = sdk.exec.MEMF_ANY;
pub const MEMF_PRIVATE = sdk.exec.MEMF_PRIVATE;
pub const MEMF_INTERNAL = sdk.exec.MEMF_INTERNAL;
pub const MEMF_EXTERNAL = sdk.exec.MEMF_EXTERNAL;
pub const MEMF_DMA = sdk.exec.MEMF_DMA;
pub const MEMF_CLEAR = sdk.exec.MEMF_CLEAR;
pub const MEMF_LARGEST = sdk.exec.MEMF_LARGEST;
pub const MEMF_REVERSE = sdk.exec.MEMF_REVERSE;
pub const MEMF_TOTAL = sdk.exec.MEMF_TOTAL;
pub const MEMF_SYSTEM = sdk.exec.MEMF_SYSTEM;
pub const MEMF_NO_EXPUNGE = sdk.exec.MEMF_NO_EXPUNGE;

pub const Library = sdk.exec.Library;
pub const LibraryInit = sdk.exec.LibraryInit;
pub const MakeLibrary = @import("library/makelibrary.zig").MakeLibrary;
pub const AddLibrary = @import("library/addlibrary.zig").AddLibrary;
pub const RemLibrary = @import("library/remlibrary.zig").RemLibrary;
pub const OpenLibrary = @import("library/openlibrary.zig").OpenLibrary;
pub const CloseLibrary = @import("library/closelibrary.zig").CloseLibrary;
pub const CreateLibrary = @import("library/createlibrary.zig").CreateLibrary;
pub const SetFunction = @import("library/setfunction.zig").SetFunction;
pub const SetRamLib = @import("library/setramlib.zig").SetRamLib;
pub const RamLib = @import("library/ramlib.zig").RamLib;
pub const SumLibrary = _library.SumLibrary;
pub const lvo = sdk.exec.lvo;
pub const vec = sdk.exec.vec;
pub const LIB_OPEN = sdk.exec.LIB_OPEN;
pub const LIB_CLOSE = sdk.exec.LIB_CLOSE;
pub const LIB_EXPUNGE = sdk.exec.LIB_EXPUNGE;
pub const LIB_EXTFUNC = sdk.exec.LIB_EXTFUNC;
pub const LIB_USERDEF = sdk.exec.LIB_USERDEF;
pub const LIBF_SUMMING = sdk.exec.LIBF_SUMMING;
pub const LIBF_CHANGED = sdk.exec.LIBF_CHANGED;
pub const LIBF_SUMUSED = sdk.exec.LIBF_SUMUSED;
pub const LIBF_DELEXP = sdk.exec.LIBF_DELEXP;
pub const LIBF_GOING = sdk.exec.LIBF_GOING;

/// What exec is on the library list as, and its version: the ROM tag's
/// (exec_init.zig).
pub const LIBRARY_NAME = exec_init.LIBRARY_NAME;
pub const LIBRARY_VERSION = exec_init.LIBRARY_VERSION;
pub const LIBRARY_REVISION = exec_init.LIBRARY_REVISION;

/// struct ExecBase (exec_base.zig).
pub const ExecBase = exec_base.ExecBase;
pub const CpuState = exec_base.CpuState;
pub const coresStateSize = exec_base.coresStateSize;
pub const coresStateAt = exec_base.coresStateAt;

/// Where exec routes interrupt numbers and masks interrupts; the kernel
/// sets it before the bootstrap (the default does nothing, for host tests).
pub const interrupt_hardware = &_interrupt.interrupt_hardware;

/// The system's one ExecBase. The bootstrap builds it before anything else
/// exists and this is where the kernel finds it again; a module outside the
/// kernel is handed it at init and keeps its own copy, since this symbol is
/// not reachable from there.
///
/// It is the kernel's own state and not a module's, which is why rule 2 of
/// the codex does not apply to it: there is exactly one machine.
pub var SysBase: *ExecBase = undefined;

/// A block of RAM handed to exec at startup.
pub const MemRegion = struct {
    name: [*:0]const u8,
    base: *anyopaque,
    size: usize,
    /// MEMF_* attributes of the region.
    attributes: u32,
    /// Position on the memory list; AllocMem tries higher priorities first.
    pri: i8 = 0,
};

/// What the bootstrap hands exec's init routine as its seg_list: where the
/// other ROM tags are, and where SysBase is to be kept for code that has
/// no base (`sdk.exec.AbsExecBase`). Without it (the host tests) exec starts
/// no residents and no exec task.
pub const BootInfo = extern struct {
    rom_start: usize,
    rom_end: usize,
    /// The address of the AbsExecBase word, or 0 for none.
    abs_exec_base: usize = 0,
    /// BOOTF_* bits: how the kernel was built to start.
    flags: u32 = 0,
};

/// In BootInfo.flags: memory debugging on from exec's start (MemDebug), as
/// soon as exec's own first tasks exist - the kernel built with
/// -Dmemdebug=true.
pub const BOOTF_MEMDEBUG: u32 = 1 << 0;

/// In BootInfo.flags: the log keeps the debug lines from exec's start -
/// the kernel built with -Dlogdebug=true. What a boot that stops before
/// there is a shell to ask with says for itself, above all which module
/// it was in the hands of.
pub const BOOTF_LOGDEBUG: u32 = 1 << 1;

/// exec.library's own block, cut by the bootstrap from the first region
/// with room, before there is an exec to allocate with: a block like any
/// other, with the system's MemBlock in front, so that the region can be
/// walked from its start (`sdk.exec.RegionWalk`).
///
/// INPUTS:
/// - `mh` - the region.
/// - `bytes` - the library's jump table and base together, or the cores'
///   state beside it.
pub fn allocateExecBlock(mh: *MemHeader, bytes: usize) ?*anyopaque {
    const whole = _memory.wholeSize(bytes, false) orelse return null;
    const at = _index.take(mh, whole, false) orelse return null;
    return _memory.markBlock(@ptrFromInt(at), whole, sdk.exec.MEMOWNER_SYSTEM, sdk.exec.MEMF_SYSTEM, false, false);
}

/// A region for exec's memory list before exec exists: its MemHeader and
/// the index its free space is kept in (`_index.create`). The kernel's
/// bootstrap makes each of the board's regions with it; AddMemList the
/// rest.
pub const createRegion = _index.create;

/// Take exec.library down again, giving its memory back to its region.
/// Host tests only; every other library must be gone already.
pub fn deinit() void {
    _resident.deinitResidents(SysBase);
    _task.deinitTasks(SysBase);
    initialized = false;
    const sys = SysBase;
    SysBase.iface().Remove(&sys.lib.node);
    const start = @intFromPtr(&sys.lib) - sys.lib.neg_size;
    const size = @as(usize, sys.lib.neg_size) + sys.lib.pos_size;
    var it = sys.mem_list.iterator();
    while (it.next()) |node| {
        const mh: *MemHeader = @fieldParentPtr("node", node);
        if (start >= @intFromPtr(mh.lower) and start < @intFromPtr(mh.upper)) {
            // The cores' state first, while the base is still there to
            // say where it is and how much of it there is.
            const cpus_header = sdk.exec.MemBlock.of(sys.cpus_block.?);
            const cpus_whole = _memory.alignUp(exec_base.coresStateSize(sys.cores_state), MEM_BLOCKSIZE) + MEM_BLOCKSIZE;
            cpus_header.size &= sdk.exec.MEMBF_PREVFREE;
            _index.give(mh, @intFromPtr(cpus_header), cpus_whole, false);
            // Through the table like everything else: the vector is read
            // before the call, and what it frees is the memory holding
            // both the table and SysBase, so nothing may use either after.
            // The block goes with its MemBlock, as allocateExecBlock made it.
            const header = sdk.exec.MemBlock.of(@ptrFromInt(start));
            const whole = _memory.alignUp(size, MEM_BLOCKSIZE) + MEM_BLOCKSIZE;
            header.size &= sdk.exec.MEMBF_PREVFREE;
            return _index.give(mh, @intFromPtr(header), whole, false);
        }
    }
}

/// exec.library's own vectors after Open, Close, Expunge and ExtFunc, and
/// their types: the SDK's contract (sdk/interface/exec.zig).
pub const interface = sdk.interface.exec;
pub const LVO = interface.LVO;

// --- tests (host: ./zig build test) -----------------------------------------

const testing = std.testing;

/// The four standard vectors, for the libraries the tests make: each
/// library brings its own table.
const test_vectors = [_]*const anyopaque{
    vec(exec_base.libOpen),
    vec(exec_base.libClose),
    vec(exec_base.libExpunge),
    vec(exec_base.libExtFunc),
};

/// The six vectors of a device with no units that knows no command, for
/// the devices the tests make: each device brings its own.
const test_device_vectors = [_]*const anyopaque{
    vec(testDevOpen),
    vec(testDevClose),
    vec(exec_base.libExpunge),
    vec(exec_base.libExtFunc),
    vec(testDevBeginIO),
    vec(testDevAbortIO),
};

/// A test device's Open: counts the opener and cancels a pending expunge.
fn testDevOpen(dev: *Device, io: *IORequest, unit: u32, flags: u32) callconv(.c) i32 {
    _ = io;
    _ = unit;
    _ = flags;
    dev.open_cnt += 1;
    dev.flags &= ~LIBF_DELEXP;
    return 0;
}

/// A test device's Close: the library Close, since there are no units.
fn testDevClose(dev: *Device, io: *IORequest) callconv(.c) ?*anyopaque {
    _ = io;
    return exec_base.libClose(dev);
}

/// A test device's BeginIO: every command is unknown, and the request is
/// replied unless a quick answer was asked for.
fn testDevBeginIO(dev: *Device, io: *IORequest) callconv(.c) void {
    _ = dev;
    io.err = IOERR_NOCMD;
    if (io.flags & IOF_QUICK == 0) SysBase.iface().ReplyMsg(&io.message);
}

/// A test device's AbortIO: nothing is ever outstanding to abort.
fn testDevAbortIO(dev: *Device, io: *IORequest) callconv(.c) i32 {
    _ = dev;
    _ = io;
    return 0;
}
const native_endian = @import("builtin").cpu.arch.endian();

test {
    _ = exec_lvo;
    _ = @import("list/_list.zig");
    _ = @import("list/newlist.zig");
    _ = @import("list/addhead.zig");
    _ = @import("list/addtail.zig");
    _ = @import("list/insert.zig");
    _ = @import("list/remove.zig");
    _ = @import("list/remhead.zig");
    _ = @import("list/remtail.zig");
    _ = @import("list/enqueue.zig");
    _ = @import("list/findname.zig");
    _ = @import("list/lockexeclist.zig");
    _ = @import("list/unlockexeclist.zig");
    _ = @import("debug/_lists.zig");
    _ = @import("library/detachlibrary.zig");
    _ = @import("task/settaskendmsg.zig");
    _ = @import("ports/removemsg.zig");
    _ = @import("ports/safeputtoport.zig");
    _ = @import("memory/beginsystemmemory.zig");
    _ = @import("memory/endsystemmemory.zig");
    _ = @import("memory/setmemowner.zig");
    _ = @import("interrupt/intvector.zig");
    _ = @import("resident/resmodules.zig");
    _ = @import("library/setramlib.zig");
    _ = @import("library/ramlib.zig");
    _ = @import("memory/_memory.zig");
    _ = @import("memory/_index.zig");
    _ = @import("memory/_spares.zig");
    _ = @import("memory/creatememheader.zig");
    _ = @import("memory/allocate.zig");
    _ = @import("memory/deallocate.zig");
    _ = @import("memory/allocmem.zig");
    _ = @import("memory/freemem.zig");
    _ = @import("memory/allocvec.zig");
    _ = @import("memory/freevec.zig");
    _ = @import("memory/availmem.zig");
    _ = @import("memory/addmemlist.zig");
    _ = @import("memory/addmemhandler.zig");
    _ = @import("memory/remmemhandler.zig");
    _ = @import("memory/createpool.zig");
    _ = @import("memory/deletepool.zig");
    _ = @import("memory/allocpooled.zig");
    _ = @import("memory/freepooled.zig");
    _ = @import("ports/_ports.zig");
    _ = @import("ports/putmsg.zig");
    _ = @import("ports/getmsg.zig");
    _ = @import("ports/replymsg.zig");
    _ = @import("ports/waitport.zig");
    _ = @import("ports/addport.zig");
    _ = @import("ports/remport.zig");
    _ = @import("ports/findport.zig");
    _ = @import("ports/createmsgport.zig");
    _ = @import("ports/deletemsgport.zig");
    _ = @import("resident/_resident.zig");
    _ = @import("resident/findresident.zig");
    _ = @import("resident/initcode.zig");
    _ = @import("resident/initresident.zig");
    _ = @import("locks/_locks.zig");
    _ = @import("locks/initsemaphore.zig");
    _ = @import("locks/obtainsemaphore.zig");
    _ = @import("locks/obtainsemaphoreshared.zig");
    _ = @import("locks/attemptsemaphore.zig");
    _ = @import("locks/attemptsemaphoreshared.zig");
    _ = @import("locks/releasesemaphore.zig");
    _ = @import("locks/obtainsemaphorelist.zig");
    _ = @import("locks/releasesemaphorelist.zig");
    _ = @import("locks/addsemaphore.zig");
    _ = @import("locks/remsemaphore.zig");
    _ = @import("locks/findsemaphore.zig");
    _ = @import("locks/procure.zig");
    _ = @import("locks/vacate.zig");
    _ = @import("task/_task.zig");
    _ = @import("task/addtask.zig");
    _ = @import("task/createtask.zig");
    _ = @import("task/remtask.zig");
    _ = @import("task/addtaskendhook.zig");
    _ = @import("task/remtaskendhook.zig");
    _ = @import("task/findtask.zig");
    _ = @import("task/settaskpri.zig");
    _ = @import("task/newstackrun.zig");
    _ = @import("task/stackrun.zig");
    _ = @import("task/signal.zig");
    _ = @import("task/wait.zig");
    _ = @import("task/setsignal.zig");
    _ = @import("task/allocsignal.zig");
    _ = @import("task/freesignal.zig");
    _ = @import("task/setexcept.zig");
    _ = @import("cache/_cache.zig");
    _ = @import("cache/cacheclearu.zig");
    _ = @import("cache/cachecleare.zig");
    _ = @import("cache/cachepredma.zig");
    _ = @import("cache/cachepostdma.zig");
    _ = @import("cache/codeaddress.zig");
    _ = @import("memory/copymem.zig");
    _ = @import("memory/copymemquick.zig");
    _ = @import("memory/setmem.zig");
    _ = @import("memory/words.zig");
    _ = @import("device/adddevice.zig");
    _ = @import("device/remdevice.zig");
    _ = @import("device/opendevice.zig");
    _ = @import("device/closedevice.zig");
    _ = @import("rawio/_rawio.zig");
    _ = @import("rawio/rawdofmt.zig");
    _ = @import("rawio/rawputchar.zig");
    _ = @import("rawio/rawmaygetchar.zig");
    _ = @import("rawio/rawioinit.zig");
    _ = @import("interrupt/alert.zig");
    _ = @import("interrupt/coldreboot.zig");
    _ = @import("interrupt/settrapcode.zig");
    _ = @import("interrupt/_interrupt.zig");
    _ = @import("interrupt/disable.zig");
    _ = @import("interrupt/enable.zig");
    _ = @import("interrupt/setintvector.zig");
    _ = @import("interrupt/addintserver.zig");
    _ = @import("interrupt/remintserver.zig");
    _ = @import("interrupt/cause.zig");
    _ = @import("device/doio.zig");
    _ = @import("device/sendio.zig");
    _ = @import("device/waitio.zig");
    _ = @import("device/replyio.zig");
    _ = @import("device/checkio.zig");
    _ = @import("device/abortio.zig");
    _ = @import("device/createiorequest.zig");
    _ = @import("device/deleteiorequest.zig");
    _ = @import("library/_library.zig");
    _ = @import("exec_base.zig");
    _ = @import("library/makelibrary.zig");
    _ = @import("library/addlibrary.zig");
    _ = @import("library/remlibrary.zig");
    _ = @import("library/openlibrary.zig");
    _ = @import("library/closelibrary.zig");
    _ = @import("library/setfunction.zig");
    _ = @import("library/createlibrary.zig");
    _ = @import("library/addresource.zig");
    _ = @import("library/remresource.zig");
    _ = @import("library/openresource.zig");
}

var test_ram: [160 * 1024]u8 align(16) = undefined;
var test_ram_free: usize = 0;

/// exec with 160 KiB of test RAM, 32 KiB of it the idle task's stack. It
/// claims no attribute and sits at the lowest priority, so a region a test
/// adds itself is always picked first. Also for the tests of the other
/// libraries.
pub fn setUp() !void {
    try testBoot(&.{.{
        .name = "test ram",
        .base = &test_ram,
        .size = test_ram.len,
        .attributes = MEMF_ANY,
        .pri = -128,
    }}, null);
    test_ram_free = testRam().free;
}

/// The kernel's bootstrap (src/bootstrap.zig) for the host tests: the same
/// steps, with exec_tag at hand instead of looked up. Without a BootInfo,
/// exec starts no residents and no exec task.
fn testBoot(regions: []const MemRegion, boot: ?*const BootInfo) error{OutOfMemory}!void {
    const table: *const InitTable = @ptrCast(@alignCast(exec_init.exec_tag.init.?));
    const vectors = table.vectors[0..table.vector_count];
    const sizes = _library.librarySizes(vectors.len, table.data_size).?;
    // No ExecBase yet, as in the bootstrap: these calls get `undefined`
    // for it, and none of them reads it.
    const no_base: *ExecBase = undefined;
    var pending: List = .{};
    pending.init(.memory);
    var block: ?*anyopaque = null;
    // The tests run on one core, so there is one core's state.
    var cpus: ?*anyopaque = null;
    for (regions) |r| {
        const mh = createRegion(r.size, r.attributes, r.pri, r.base, r.name) orelse continue;
        if (block == null) {
            block = allocateExecBlock(mh, sizes.neg + sizes.pos);
            if (block != null) cpus = allocateExecBlock(mh, exec_base.coresStateSize(1));
        }
        Enqueue(no_base, &pending, &mh.node);
    }
    const lib = _library.buildLibrary(@ptrCast(block orelse return error.OutOfMemory), vectors, sizes);
    lib.node.name = exec_init.exec_tag.name;
    lib.node.type = exec_init.exec_tag.type;
    lib.version = exec_init.exec_tag.version;
    lib.id_string = exec_init.exec_tag.id_string;
    const sys: *ExecBase = @fieldParentPtr("lib", lib);
    const cpus_block = cpus orelse return error.OutOfMemory;
    sys.cpus_block = cpus_block;
    sys.cpus_at = exec_base.coresStateAt(cpus_block);
    sys.cores_state = 1;
    sys.mem_list.init(.memory);
    while (RemHead(sys, &pending)) |node| Enqueue(sys, &sys.mem_list, node);
    _ = table.init.?(lib, @constCast(boot), @ptrCast(sys)) orelse return error.OutOfMemory;
    // The tests run as a running system does, multitasking started; the
    // start's own test takes it back to before.
    if (boot == null) sys.multitasking = 1;
}

fn testRam() *MemHeader {
    return @fieldParentPtr("node", FindName(SysBase, &SysBase.mem_list, "test ram").?);
}

/// Everything the test took from exec's RAM (library bases) is back.
pub fn expectNoLeaks() !void {
    try testing.expectEqual(test_ram_free, testRam().free);
}

test "the bootstrap builds exec.library in the first region and lists the regions" {
    var other: [4096]u8 align(16) = undefined;
    try testBoot(&.{
        .{ .name = "first", .base = &test_ram, .size = test_ram.len, .attributes = MEMF_INTERNAL, .pri = -10 },
        .{ .name = "second", .base = &other, .size = other.len, .attributes = MEMF_EXTERNAL, .pri = 0 },
    }, null);
    try testing.expectEqualStrings(LIBRARY_NAME, SysBase.lib.name());
    try testing.expectEqual(@as(u16, LIBRARY_VERSION), SysBase.lib.version);
    try testing.expectEqual(@as(u16, LIBRARY_REVISION), SysBase.lib.revision);
    try testing.expectEqual(&SysBase.lib.node, FindName(SysBase, &SysBase.lib_list, LIBRARY_NAME).?);
    // exec is made once, by the bootstrap: InitResident refuses its tag.
    try testing.expect(InitResident(SysBase, &exec_init.exec_tag, null) == null);
    const first: *MemHeader = @fieldParentPtr("node", FindName(SysBase, &SysBase.mem_list, "first").?);
    const second: *MemHeader = @fieldParentPtr("node", FindName(SysBase, &SysBase.mem_list, "second").?);
    const sys = @intFromPtr(SysBase);
    try testing.expect(sys >= @intFromPtr(first.lower) and sys < @intFromPtr(first.upper));
    try testing.expectEqual(&second.node, SysBase.mem_list.first().?); // higher priority first

    // deinit gives back exec and the boot and idle tasks.
    const first_free = first.free;
    deinit();
    try testing.expectEqual(@intFromPtr(first.upper) - @intFromPtr(first.lower), @as(usize, first.free));
    try testing.expectEqual(@intFromPtr(second.upper) - @intFromPtr(second.lower), @as(usize, second.free));
    try testing.expect(first.free > first_free);

    try testing.expectError(error.OutOfMemory, testBoot(&.{}, null));
}

test "OpenLibrary: by name and version, counts openers" {
    try setUp();
    defer deinit();

    const lib = CreateLibrary(SysBase, &.{ .name = "test.library", .version = 3, .revision = 7, .id_string = "test 3.7", .vectors = &test_vectors }).?;
    try testing.expectEqualStrings("test.library", lib.name());
    try testing.expectEqualStrings("test 3.7", std.mem.span(lib.id_string.?));
    try testing.expect(OpenLibrary(SysBase, "test.library", 4) == null);
    try testing.expect(OpenLibrary(SysBase, "nope.library", 0) == null);

    const a = OpenLibrary(SysBase, "test.library", 3).?;
    const b = OpenLibrary(SysBase, "test.library", 0).?;
    try testing.expectEqual(lib, a);
    try testing.expectEqual(lib, b);
    try testing.expectEqual(@as(u16, 2), lib.open_cnt);
    CloseLibrary(SysBase, a);
    CloseLibrary(SysBase, b);
    CloseLibrary(SysBase, null);
    try testing.expectEqual(@as(u16, 0), lib.open_cnt);

    try testing.expect(RemLibrary(SysBase, lib) == null);
    try testing.expect(OpenLibrary(SysBase, "test.library", 0) == null);
    try testing.expectEqual(@as(u8, 0), SysBase.cpu().hold_count);
    try expectNoLeaks();
}

test "RemLibrary while open delays the expunge to the last close" {
    try setUp();
    defer deinit();

    _ = CreateLibrary(SysBase, &.{ .name = "busy.library", .vectors = &test_vectors }).?;
    const lib = OpenLibrary(SysBase, "busy.library", 0).?;
    _ = RemLibrary(SysBase, lib);
    try testing.expect(lib.flags & LIBF_DELEXP != 0);
    try testing.expect(FindName(SysBase, &SysBase.lib_list, "busy.library") != null);

    // Opening again cancels the pending expunge.
    _ = OpenLibrary(SysBase, "busy.library", 0).?;
    try testing.expect(lib.flags & LIBF_DELEXP == 0);
    _ = RemLibrary(SysBase, lib);
    CloseLibrary(SysBase, lib);
    try testing.expect(FindName(SysBase, &SysBase.lib_list, "busy.library") != null);
    CloseLibrary(SysBase, lib); // last close: expunged and freed
    try testing.expect(FindName(SysBase, &SysBase.lib_list, "busy.library") == null);
    try expectNoLeaks();
}

test "a library an Open is on its way to is not expunged, and one going is not opened" {
    try setUp();
    defer deinit();

    const lib = CreateLibrary(SysBase, &.{ .name = "pinned.library", .vectors = &test_vectors }).?;
    // Found and pinned, its Open not run yet: RemLibrary leaves it.
    lib.pins += 1;
    _ = RemLibrary(SysBase, lib);
    try testing.expect(FindName(SysBase, &SysBase.lib_list, "pinned.library") != null);
    try testing.expect(lib.flags & LIBF_DELEXP == 0);
    lib.pins -= 1;

    // Being expunged: no Open finds it.
    lib.flags |= LIBF_GOING;
    try testing.expect(OpenLibrary(SysBase, "pinned.library", 0) == null);
    lib.flags &= ~LIBF_GOING;
    try testing.expectEqual(lib, OpenLibrary(SysBase, "pinned.library", 0).?);
    try testing.expectEqual(@as(u16, 0), lib.pins);
    CloseLibrary(SysBase, lib);

    _ = RemLibrary(SysBase, lib);
    try testing.expect(FindName(SysBase, &SysBase.lib_list, "pinned.library") == null);
    // Every lock given back: the list's is free.
    try testing.expectEqual(@as(u32, 0), SysBase.sem_libraries.state);
    try expectNoLeaks();
}

test "the low-memory flush expunges one idle library per call, and passes over a pinned one" {
    try setUp();
    defer deinit();

    const lib = CreateLibrary(SysBase, &.{ .name = "idle.library", .vectors = &test_vectors }).?;
    var data: MemHandlerData = .{ .request_size = 64, .request_flags = 0, .flags = 0 };
    lib.pins = 1;
    try testing.expectEqual(MEM_DID_NOTHING, _library.flushLibraries(&data, SysBase));
    try testing.expect(FindName(SysBase, &SysBase.lib_list, "idle.library") != null);
    lib.pins = 0;
    const opened = OpenLibrary(SysBase, "idle.library", 0).?;
    try testing.expectEqual(MEM_DID_NOTHING, _library.flushLibraries(&data, SysBase));
    CloseLibrary(SysBase, opened);
    // exec.library refuses and keeps its place; this one goes.
    try testing.expectEqual(MEM_TRY_AGAIN, _library.flushLibraries(&data, SysBase));
    try testing.expect(FindName(SysBase, &SysBase.lib_list, "idle.library") == null);
    try testing.expect(FindName(SysBase, &SysBase.lib_list, LIBRARY_NAME) != null);
    try testing.expect(SysBase.lib.flags & LIBF_GOING == 0);
    try testing.expectEqual(@as(u32, 0), SysBase.sem_libraries.state);
    try expectNoLeaks();
}

/// What a FlushHook was told, in order: the stages, and the names that
/// came with FLUSH_EXPUNGING.
const FlushLog = struct {
    stages: [8]u32 = undefined,
    /// Copied as they are told: a library's name goes with its memory.
    names: [8][32:0]u8 = undefined,
    told: usize = 0,
    named: usize = 0,
};

fn flushTold(_: *sdk.interface.exec.ExecBase, hook: *FlushHook, stage: u32, name: ?[*:0]const u8) callconv(.c) void {
    const log: *FlushLog = @ptrCast(@alignCast(hook.data.?));
    log.stages[log.told] = stage;
    log.told += 1;
    if (name) |named| {
        const span = std.mem.span(named);
        const kept = @min(span.len, 32);
        @memcpy(log.names[log.named][0..kept], span[0..kept]);
        log.names[log.named][kept] = 0;
        log.named += 1;
    }
}

test "FlushMemory: each idle library tried once, the hook told before and after, a handler asked until it is done" {
    try setUp();
    defer deinit();

    _ = CreateLibrary(SysBase, &.{ .name = "first.library", .vectors = &test_vectors }).?;
    _ = CreateLibrary(SysBase, &.{ .name = "second.library", .vectors = &test_vectors }).?;
    const busy = CreateLibrary(SysBase, &.{ .name = "busy.library", .vectors = &test_vectors }).?;
    _ = OpenLibrary(SysBase, "busy.library", 0).?;
    // A handler with two blocks to give back, one per call.
    var release_log: HandlerLog = .{};
    var release: Interrupt = .{ .node = .{ .type = .interrupt, .pri = 5, .name = "release" }, .data = &release_log, .code = vec(releaseBlocks) };
    AddMemHandler(SysBase, &release);
    release_log.blocks[0] = AllocMem(SysBase, 256, MEMF_ANY).?;
    release_log.blocks[1] = AllocMem(SysBase, 256, MEMF_ANY).?;

    var log: FlushLog = .{};
    var hook: FlushHook = .{ .code = flushTold, .data = &log };
    const freed = FlushMemory(SysBase, &hook);
    // Both blocks back - the handler asked again with MEMHF_RECYCLE - and
    // both idle libraries gone; the open one and exec.library stay.
    try testing.expectEqual(@as(u32, 2), release_log.calls);
    try testing.expectEqual(@as(u32, 1), release_log.recycle_calls);
    try testing.expect(freed >= 2 * (256 + MEM_BLOCKSIZE));
    try testing.expect(FindName(SysBase, &SysBase.lib_list, "first.library") == null);
    try testing.expect(FindName(SysBase, &SysBase.lib_list, "second.library") == null);
    try testing.expect(FindName(SysBase, &SysBase.lib_list, "busy.library") != null);
    try testing.expect(FindName(SysBase, &SysBase.lib_list, LIBRARY_NAME) != null);
    // exec.library tried once and kept, each of the others named before
    // it went; the open one never named.
    const told = [_]u32{ FLUSH_EXPUNGING, FLUSH_KEPT, FLUSH_EXPUNGING, FLUSH_GONE, FLUSH_EXPUNGING, FLUSH_GONE };
    try testing.expectEqualSlices(u32, &told, log.stages[0..log.told]);
    try testing.expectEqual(@as(usize, 3), log.named);
    try testing.expectEqualStrings(LIBRARY_NAME, std.mem.sliceTo(&log.names[0], 0));
    try testing.expectEqualStrings("first.library", std.mem.sliceTo(&log.names[1], 0));
    try testing.expectEqualStrings("second.library", std.mem.sliceTo(&log.names[2], 0));

    // Nothing left to free: nothing gained, and without a hook nothing told.
    try testing.expectEqual(@as(usize, 0), FlushMemory(SysBase, null));
    try testing.expectEqual(@as(u32, 0), SysBase.sem_libraries.state);
    try testing.expectEqual(@as(u32, 0), SysBase.sem_memhandlers.state);

    RemMemHandler(SysBase, &release);
    CloseLibrary(SysBase, busy);
    _ = RemLibrary(SysBase, busy);
    try expectNoLeaks();
}

/// A module loaded from a disk, as exec sees one: its Expunge hands back
/// the segments it was made from - a stand-in here, only compared - and
/// the loader kept with SetRamLib records what it is handed to unload.
const DiskModule = struct {
    var segments: u32 = 0;
    var unloaded: [4]?*anyopaque = @splat(null);
    var count: usize = 0;

    fn expunge(lib: *Library) callconv(.c) ?*anyopaque {
        const open = lib.open_cnt != 0;
        _ = exec_base.libExpunge(lib);
        return if (open) null else @ptrCast(&segments);
    }

    /// An opener's own base, on no list: its Close frees it, and its
    /// library went with it.
    fn closeOwnBase(lib: *Library) callconv(.c) ?*anyopaque {
        _library.freeLibraryMemory(SysBase, lib);
        return @ptrCast(&segments);
    }

    fn unload(_: *Library, seg_list: ?*anyopaque) callconv(.c) void {
        unloaded[count] = seg_list;
        count += 1;
    }

    /// How many were handed over since last asked - each the module's.
    fn handed() !usize {
        defer count = 0;
        for (unloaded[0..count]) |seg_list| {
            try testing.expectEqual(@as(?*anyopaque, @ptrCast(&segments)), seg_list);
        }
        return count;
    }
};

const disk_module_vectors = [_]*const anyopaque{
    vec(exec_base.libOpen),
    vec(exec_base.libClose),
    vec(DiskModule.expunge),
    vec(exec_base.libExtFunc),
};

const disk_device_vectors = [_]*const anyopaque{
    vec(testDevOpen),
    vec(testDevClose),
    vec(DiskModule.expunge),
    vec(exec_base.libExtFunc),
    vec(testDevBeginIO),
    vec(testDevAbortIO),
};

const own_base_vectors = [_]*const anyopaque{
    vec(exec_base.libOpen),
    vec(DiskModule.closeOwnBase),
    vec(exec_base.libExpunge),
    vec(exec_base.libExtFunc),
};

/// The loader exec keeps with SetRamLib: ramlib.library's UnLoadModule in
/// the slot after the standard four.
const test_loader_vectors = [_]*const anyopaque{
    vec(exec_base.libOpen),
    vec(exec_base.libClose),
    vec(exec_base.execExpunge),
    vec(exec_base.libExtFunc),
    vec(DiskModule.unload),
};

test "the segments of a module that went go to the loader: at its last close, a device's, an opener's base's, in the flush" {
    try setUp();
    defer deinit();
    comptime std.debug.assert(sdk.interface.ramlib.LVO.UnLoadModule == sdk.exec.libraries.lvo(4));
    const loader = MakeLibrary(SysBase, &test_loader_vectors, @sizeOf(Library), null, null).?;
    SetRamLib(SysBase, loader);
    defer SetRamLib(SysBase, null);

    // Marked while open, it goes at the last close, and only then.
    _ = CreateLibrary(SysBase, &.{ .name = "disk.library", .vectors = &disk_module_vectors }).?;
    const lib = OpenLibrary(SysBase, "disk.library", 0).?;
    try testing.expect(RemLibrary(SysBase, lib) == null);
    try testing.expectEqual(@as(usize, 0), try DiskModule.handed());
    CloseLibrary(SysBase, lib);
    try testing.expect(FindName(SysBase, &SysBase.lib_list, "disk.library") == null);
    try testing.expectEqual(@as(usize, 1), try DiskModule.handed());

    // A device the same.
    const dev = MakeLibrary(SysBase, &disk_device_vectors, @sizeOf(Device), null, null).?;
    dev.node.name = "disk.device";
    AddDevice(SysBase, dev);
    var io: IORequest = .{};
    try testing.expectEqual(@as(i32, 0), OpenDevice(SysBase, "disk.device", 0, &io, 0));
    _ = RemDevice(SysBase, dev);
    CloseDevice(SysBase, &io);
    try testing.expect(FindName(SysBase, &SysBase.device_list, "disk.device") == null);
    try testing.expectEqual(@as(usize, 1), try DiskModule.handed());

    // An opener's own base, whose Close let its library go.
    const own = MakeLibrary(SysBase, &own_base_vectors, @sizeOf(Library), null, null).?;
    try testing.expect(own.node.pred == null);
    CloseLibrary(SysBase, own);
    try testing.expectEqual(@as(usize, 1), try DiskModule.handed());

    // The low-memory flush: one that went, its segments with it.
    _ = CreateLibrary(SysBase, &.{ .name = "idle.library", .vectors = &disk_module_vectors }).?;
    const data: MemHandlerData = .{ .request_size = 64, .request_flags = 0, .flags = 0 };
    try testing.expectEqual(MEM_TRY_AGAIN, _library.flushLibraries(&data, SysBase));
    try testing.expectEqual(@as(usize, 1), try DiskModule.handed());

    // Without a loader nothing is handed anywhere: a ROM machine.
    SetRamLib(SysBase, null);
    _ = CreateLibrary(SysBase, &.{ .name = "rom.library", .vectors = &disk_module_vectors }).?;
    try testing.expectEqual(MEM_TRY_AGAIN, _library.flushLibraries(&data, SysBase));
    try testing.expectEqual(@as(usize, 0), try DiskModule.handed());

    _library.freeLibraryMemory(SysBase, loader);
    try expectNoLeaks();
}

/// A base made for one opener, as bsdsocket.library makes them: on no
/// list, freed by its own Close, which counts the library it came from
/// under that library's lock.
const OwnBase = extern struct {
    lib: Library,
    of: *Library,
};

fn ownOpen(lib: *Library, _: u32) callconv(.c) ?*Library {
    const copy = MakeLibrary(SysBase, &own_vectors, @sizeOf(OwnBase), null, null) orelse return null;
    const own: *OwnBase = @fieldParentPtr("lib", copy);
    own.of = lib;
    lib.open_cnt += 1;
    return copy;
}

fn ownClose(lib: *Library) callconv(.c) ?*anyopaque {
    const own: *OwnBase = @fieldParentPtr("lib", lib);
    const of = own.of;
    _library.freeLibraryMemory(SysBase, lib);
    ObtainSemaphore(SysBase, &of.lock);
    of.open_cnt -= 1;
    ReleaseSemaphore(SysBase, &of.lock);
    return null;
}

const own_vectors = [_]*const anyopaque{
    vec(ownOpen),
    vec(ownClose),
    vec(exec_base.libExpunge),
    vec(exec_base.libExtFunc),
};

test "CloseLibrary leaves a base made for one opener to its own Close" {
    try setUp();
    defer deinit();

    const lib = CreateLibrary(SysBase, &.{ .name = "own.library", .vectors = &own_vectors }).?;
    const a = OpenLibrary(SysBase, "own.library", 0).?;
    const b = OpenLibrary(SysBase, "own.library", 0).?;
    try testing.expect(a != lib and b != lib and a != b);
    try testing.expectEqual(@as(u16, 2), lib.open_cnt);
    CloseLibrary(SysBase, a);
    CloseLibrary(SysBase, b);
    try testing.expectEqual(@as(u16, 0), lib.open_cnt);
    _ = RemLibrary(SysBase, lib);
    try testing.expect(FindName(SysBase, &SysBase.lib_list, "own.library") == null);
    try expectNoLeaks();
}

test "DetachLibrary takes a library off the list once, and leaves one never added alone" {
    try setUp();
    defer deinit();

    const lib = CreateLibrary(SysBase, &.{ .name = "detach.library", .vectors = &test_vectors }).?;
    DetachLibrary(SysBase, lib);
    try testing.expect(FindName(SysBase, &SysBase.lib_list, "detach.library") == null);
    try testing.expect(lib.node.pred == null and lib.node.succ == null);
    DetachLibrary(SysBase, lib); // twice: nothing
    _library.freeLibraryMemory(SysBase, lib);

    const loose = MakeLibrary(SysBase, &test_vectors, @sizeOf(Library), null, null).?;
    DetachLibrary(SysBase, loose);
    _library.freeLibraryMemory(SysBase, loose);
    try expectNoLeaks();
}

test "LockExecList takes each list's own lock, and UnlockExecList gives it back" {
    try setUp();
    defer deinit();

    _ = LockExecList(SysBase, sdk.exec.EXECLIST_LIBRARIES).?;
    // Shared: held, by nobody in particular.
    try testing.expect(SysBase.sem_libraries.state != 0 and SysBase.sem_libraries.state & sdk.exec.SEMF_EXCLUSIVE == 0);
    UnlockExecList(SysBase, sdk.exec.EXECLIST_LIBRARIES);
    try testing.expectEqual(@as(u32, 0), SysBase.sem_libraries.state);

    _ = LockExecList(SysBase, sdk.exec.EXECLIST_MEMORY).?;
    try testing.expect(SysBase.lock_memory.state != 0);
    UnlockExecList(SysBase, sdk.exec.EXECLIST_MEMORY);
    try testing.expectEqual(@as(u32, 0), SysBase.lock_memory.state);

    // The tasks are each core's own, under that core's lock.
    try testing.expect(LockExecList(SysBase, sdk.exec.EXECLIST_TASK_READY) == null);
    _ = LockCoreTasks(SysBase, 0).?;
    try testing.expect(SysBase.cpus_at[0].tasks_lock != 0);
    UnlockCoreTasks(SysBase, 0);
    try testing.expectEqual(@as(u32, 0), SysBase.cpus_at[0].tasks_lock);

    // No list, nothing taken - and nothing to give back.
    try testing.expect(LockExecList(SysBase, 9999) == null);
    UnlockExecList(SysBase, 9999);
}

const CounterBase = extern struct {
    lib: Library,
    count: u32,
};
const BumpFn = *const fn (base: *CounterBase) callconv(.c) u32;

fn bump(base: *CounterBase) callconv(.c) u32 {
    base.count += 1;
    return base.count;
}
fn bumpTwice(base: *CounterBase) callconv(.c) u32 {
    base.count += 2;
    return base.count;
}
fn counterInit(lib: *Library, _: ?*anyopaque, _: *interface.ExecBase) callconv(.c) ?*Library {
    const base: *CounterBase = @fieldParentPtr("lib", lib);
    base.count = 100;
    return lib;
}
fn refuse(_: *Library, _: ?*anyopaque, _: *interface.ExecBase) callconv(.c) ?*Library {
    return null;
}

test "library functions go through the jump table; SetFunction patches it" {
    try setUp();
    defer deinit();

    const vectors = test_vectors ++ [_]*const anyopaque{vec(bump)};
    const lib = CreateLibrary(SysBase, &.{
        .name = "counter.library",
        .data_size = @sizeOf(CounterBase),
        .vectors = &vectors,
        .init = counterInit,
    }).?;
    lib.flags |= LIBF_SUMUSED | LIBF_CHANGED;
    SumLibrary(lib);

    const base: *CounterBase = @fieldParentPtr("lib", OpenLibrary(SysBase, "counter.library", 0).?);
    try testing.expectEqual(@as(u32, 101), lib.vector(BumpFn, LIB_USERDEF)(base));

    const old = SetFunction(SysBase, lib, LIB_USERDEF, vec(bumpTwice));
    try testing.expectEqual(vec(bump), old);
    try testing.expectEqual(@as(u32, 103), lib.vector(BumpFn, LIB_USERDEF)(base));
    SumLibrary(lib); // checksum was updated by SetFunction
    _ = SetFunction(SysBase, lib, LIB_USERDEF, old);

    CloseLibrary(SysBase, lib);
    _ = RemLibrary(SysBase, lib);
    try testing.expect(FindName(SysBase, &SysBase.lib_list, "counter.library") == null);
    try expectNoLeaks();
}

test "a library's base is 8-aligned whatever its vector count" {
    try setUp();
    defer deinit();
    const odd = test_vectors ++ [_]*const anyopaque{vec(bump)};
    const even = odd ++ [_]*const anyopaque{vec(bumpTwice)};
    inline for (.{ &odd, &even }) |vectors| {
        const lib = MakeLibrary(SysBase, vectors, @sizeOf(CounterBase), null, null).?;
        try testing.expectEqual(@as(usize, 0), @intFromPtr(lib) % 8);
        try testing.expectEqual(vec(bump), lib.vector(*const anyopaque, LIB_USERDEF));
        const start: *anyopaque = @ptrFromInt(@intFromPtr(lib) - lib.neg_size);
        FreeMem(SysBase, start, @as(usize, lib.neg_size) + lib.pos_size);
    }
    try expectNoLeaks();
}

test "a refusing init leaves nothing behind" {
    try setUp();
    defer deinit();
    try testing.expect(CreateLibrary(SysBase, &.{ .name = "no.library", .init = refuse, .vectors = &test_vectors }) == null);
    try testing.expect(FindName(SysBase, &SysBase.lib_list, "no.library") == null);
    try testing.expect(CreateLibrary(SysBase, &.{ .name = "tiny.library", .data_size = 4, .vectors = &test_vectors }) == null);
    try expectNoLeaks();
}

test "exec.library is a library too: on the list, found and opened by name" {
    try setUp();
    defer deinit();

    try testing.expectEqual(&SysBase.lib, OpenLibrary(SysBase, "exec.library", 0).?);
    CloseLibrary(SysBase, &SysBase.lib);

    const made = CreateLibrary(SysBase, &.{ .name = "viajump.library", .version = 2, .vectors = &test_vectors }).?;
    const opened = OpenLibrary(SysBase, "viajump.library", 2).?;
    try testing.expectEqual(made, opened);
    CloseLibrary(SysBase, opened);
    _ = RemLibrary(SysBase, made);

    // exec refuses to be expunged.
    _ = RemLibrary(SysBase, &SysBase.lib);
    try testing.expect(FindName(SysBase, &SysBase.lib_list, "exec.library") != null);
    try expectNoLeaks();
}

test "list functions: a list built with every one of them" {
    try setUp();
    defer deinit();

    const sys = SysBase;

    var list: List = .{ .type = .message };
    NewList(sys, &list);
    try testing.expect(list.isEmpty());
    try testing.expectEqual(NodeType.message, list.type); // NewList leaves lh_Type alone
    var a: Node = .{ .name = "a", .pri = 0 };
    var b: Node = .{ .name = "b", .pri = 5 };
    var c: Node = .{ .name = "c", .pri = 0 };
    var d: Node = .{ .name = "d", .pri = -5 };
    var e: Node = .{ .name = "e" };

    AddTail(sys, &list, &a); // a
    AddHead(sys, &list, &b); // b a
    Enqueue(sys, &list, &c); // b a c
    Enqueue(sys, &list, &d); // b a c d
    Insert(sys, &list, &e, &a); // b a e c d

    const expected = [_]*Node{ &b, &a, &e, &c, &d };
    var it = list.iterator();
    for (expected) |want| try testing.expectEqual(want, it.next().?);
    try testing.expect(it.next() == null);

    try testing.expectEqual(&e, FindName(sys, &list, "e").?);
    Remove(sys, &e);
    try testing.expectEqual(&b, RemHead(sys, &list).?);
    try testing.expectEqual(&d, RemTail(sys, &list).?);
    try testing.expectEqual(&a, list.first().?);
    try testing.expectEqual(&c, list.last().?);
}

test "CreateMemHeader sets up a region, AddMemList puts it on MemList" {
    try setUp();
    defer deinit();

    var buf: [1000]u8 align(16) = undefined;
    const mh = CreateMemHeader(SysBase, buf.len, MEMF_EXTERNAL, 0, &buf, "test memory").?;
    const start = @intFromPtr(&buf);
    const lower = std.mem.alignForward(usize, start + @sizeOf(MemHeader), MEM_BLOCKSIZE);
    const upper = std.mem.alignBackward(usize, start + buf.len, MEM_BLOCKSIZE);
    try testing.expectEqual(start, @intFromPtr(mh));
    try testing.expectEqual(NodeType.memory, mh.node.type);
    try testing.expectEqualStrings("test memory", mh.name());
    try testing.expectEqual(@as(u16, MEMF_EXTERNAL), mh.attributes);
    try testing.expectEqual(lower, @intFromPtr(mh.lower));
    try testing.expectEqual(upper, @intFromPtr(mh.upper));
    try testing.expectEqual(lower, @intFromPtr(mh.first.?));
    try testing.expect(mh.first.?.next == null);
    try testing.expectEqual(@as(u32, @intCast(upper - lower)), mh.first.?.bytes);
    try testing.expectEqual(mh.first.?.bytes, mh.free);
    try testing.expect(FindName(SysBase, &SysBase.mem_list, "test memory") == null); // not added

    var tiny: [@sizeOf(MemHeader)]u8 align(16) = undefined;
    try testing.expect(CreateMemHeader(SysBase, tiny.len, MEMF_ANY, 0, &tiny, "tiny") == null);

    var low_buf: [512]u8 align(16) = undefined;
    var high_buf: [512]u8 align(16) = undefined;
    const low = AddMemList(SysBase, low_buf.len, MEMF_EXTERNAL, -10, &low_buf, "low").?;
    const high = AddMemList(SysBase, high_buf.len, MEMF_INTERNAL, 10, &high_buf, "high").?;
    try testing.expectEqual(&high.node, SysBase.mem_list.first().?);
    try testing.expectEqual(&low.node, FindName(SysBase, &SysBase.mem_list, "low").?);

    // A third region goes in between, by its priority.
    var more: [256]u8 align(16) = undefined;
    const mid = AddMemList(SysBase, more.len, MEMF_ANY, 0, &more, "more").?;
    try testing.expectEqual(&mid.node, low.node.pred.?); // between high (10) and low (-10)
}

test "Allocate and Deallocate on a region of the caller's" {
    try setUp();
    defer deinit();

    var buf: [512]u8 align(16) = undefined;
    const mh = CreateMemHeader(SysBase, buf.len, MEMF_ANY, 0, &buf, "jump").?;
    const free = mh.free;

    const block = Allocate(SysBase, mh, 64).?;
    try testing.expectEqual(free - 64, mh.free);
    Deallocate(SysBase, mh, block, 64);
    try testing.expectEqual(free, mh.free);
}

fn inRegion(mh: *MemHeader, p: *anyopaque) bool {
    return @intFromPtr(p) >= @intFromPtr(mh.lower) and @intFromPtr(p) < @intFromPtr(mh.upper);
}

test "AllocMem picks regions by attributes and priority, FreeMem returns blocks" {
    try setUp();
    defer deinit();

    var external_buf: [1024]u8 align(16) = undefined;
    var internal_buf: [1024]u8 align(16) = undefined;
    @memset(&external_buf, 0xAA);
    @memset(&internal_buf, 0xAA);
    const external = AddMemList(SysBase, external_buf.len, MEMF_EXTERNAL, 0, &external_buf, "external").?;
    const internal = AddMemList(SysBase, internal_buf.len, MEMF_INTERNAL, -10, &internal_buf, "internal").?;
    const external_free = external.free;
    const internal_free = internal.free;

    try testing.expect(AllocMem(SysBase, 0, MEMF_ANY) == null);
    try testing.expect(AllocMem(SysBase, 16, MEMF_INTERNAL | MEMF_EXTERNAL) == null); // no region has both

    const any = AllocMem(SysBase, 100, MEMF_ANY).?; // highest priority: the external region
    try testing.expect(inRegion(external, any));
    // Not cleared: the MemChunk CreateMemHeader put at the start of the
    // free space is the block's MemBlock now, and past it the old contents
    // are still there.
    const dirty: [*]u8 = @ptrCast(any);
    try testing.expect(std.mem.allEqual(u8, dirty[0..100], 0xAA));

    const cleared = AllocMem(SysBase, 100, MEMF_INTERNAL | MEMF_CLEAR).?;
    try testing.expect(inRegion(internal, cleared));
    const zeroed: [*]u8 = @ptrCast(cleared);
    try testing.expect(std.mem.allEqual(u8, zeroed[0..100], 0));

    const top = AllocMem(SysBase, 64, MEMF_EXTERNAL | MEMF_REVERSE).?;
    try testing.expectEqual(@intFromPtr(external.upper), @intFromPtr(top) + 64);

    // When external is full, MEMF_ANY falls through to internal (before
    // test ram). The largest block there is is what is left, less its
    // MemBlock.
    const rest_size = AvailMem(SysBase, MEMF_EXTERNAL | MEMF_LARGEST);
    const rest = AllocMem(SysBase, rest_size, MEMF_EXTERNAL).?;
    try testing.expectEqual(@as(u32, 0), external.free);
    const spill = AllocMem(SysBase, 32, MEMF_ANY).?;
    try testing.expect(inRegion(internal, spill));

    FreeMem(SysBase, rest, rest_size);
    FreeMem(SysBase, top, 64);
    FreeMem(SysBase, any, 100);
    FreeMem(SysBase, cleared, 100);
    FreeMem(SysBase, spill, 32);
    FreeMem(SysBase, null, 32);
    try testing.expectEqual(external_free, external.free);
    try testing.expectEqual(internal_free, internal.free);

    // A block from the internal region goes back to it.
    const block = AllocMem(SysBase, 48, MEMF_INTERNAL).?;
    try testing.expect(inRegion(internal, block));
    FreeMem(SysBase, block, 48);
    try testing.expectEqual(internal_free, internal.free);
    try expectNoLeaks();
}

test "a block's MemBlock: its owner, its size, MEMF_PRIVATE" {
    try setUp();
    defer deinit();
    const boot = SysBase.cpu().this_task;
    const rounded = struct {
        fn of(bytes: usize) usize {
            return _memory.alignUp(bytes, MEM_BLOCKSIZE);
        }
    }.of;

    // The boot task is exec's own: what it allocates is the system's.
    const by_boot = AllocMem(SysBase, 40, MEMF_ANY).?;
    const header = sdk.exec.MemBlock.of(by_boot);
    try testing.expectEqual(sdk.exec.MEMOWNER_SYSTEM, header.owner);
    try testing.expectEqual(rounded(40), header.bytes());
    try testing.expect(header.inUse() and !header.private());

    // Any other task's allocations are its own, library code or not.
    var task: Task = .{ .id = 42 };
    SysBase.cpu().this_task = &task;
    defer SysBase.cpu().this_task = boot;
    const mine = AllocMem(SysBase, 24, MEMF_PRIVATE | MEMF_CLEAR).?;
    try testing.expectEqual(@as(u32, 42), sdk.exec.MemBlock.of(mine).owner);
    try testing.expect(sdk.exec.MemBlock.of(mine).private());
    const kept = AllocMem(SysBase, 24, MEMF_SYSTEM).?;
    try testing.expectEqual(sdk.exec.MEMOWNER_SYSTEM, sdk.exec.MemBlock.of(kept).owner);
    try testing.expect(!sdk.exec.MemBlock.of(kept).private());

    // Inside BeginSystemMemory everything is the system's; pairs nest.
    BeginSystemMemory(SysBase);
    BeginSystemMemory(SysBase);
    const inner = AllocVec(SysBase, 8, MEMF_ANY).?;
    EndSystemMemory(SysBase);
    const outer = AllocVec(SysBase, 8, MEMF_ANY).?;
    EndSystemMemory(SysBase);
    EndSystemMemory(SysBase); // one too many: nothing
    try testing.expectEqual(@as(u32, 0), task.system_memory_nest);
    const after = AllocVec(SysBase, 8, MEMF_ANY).?;
    try testing.expectEqual(sdk.exec.MEMOWNER_SYSTEM, sdk.exec.MemBlock.of(inner).owner);
    try testing.expectEqual(sdk.exec.MEMOWNER_SYSTEM, sdk.exec.MemBlock.of(outer).owner);
    try testing.expectEqual(@as(u32, 42), sdk.exec.MemBlock.of(after).owner);

    // A region gives up the block and its MemBlock, and the trace counts
    // both, so its outstanding figure is the fall in AvailMem.
    const free_before = AvailMem(SysBase, MEMF_ANY);
    SysBase.mem_trace.start(false);
    const traced = AllocMem(SysBase, 100, MEMF_ANY).?;
    try testing.expectEqual(free_before - AvailMem(SysBase, MEMF_ANY), @as(usize, @intCast(SysBase.mem_trace.outstanding())));
    try testing.expectEqual(rounded(100) + MEM_BLOCKSIZE, free_before - AvailMem(SysBase, MEMF_ANY));
    FreeMem(SysBase, traced, 100);
    try testing.expectEqual(@as(i64, 0), SysBase.mem_trace.outstanding());
    SysBase.mem_trace.on = false;

    FreeVec(SysBase, after);
    FreeVec(SysBase, outer);
    FreeVec(SysBase, inner);
    FreeMem(SysBase, kept, 24);
    FreeMem(SysBase, mine, 24);
    FreeMem(SysBase, by_boot, 40);
    try expectNoLeaks();
}

test "memory debugging: a wall behind each block, patterns in new and freed memory" {
    try setUp();
    defer deinit();
    FakeAlert.install();
    defer FakeAlert.uninstall();
    const rounded = struct {
        fn of(bytes: usize) usize {
            return _memory.alignUp(bytes, MEM_BLOCKSIZE);
        }
    }.of;
    _memory.debugOn(SysBase);
    defer SysBase.mem_debug.on = false;
    var found: [4]_memory.Damage = undefined;
    try testing.expectEqual(@as(u32, 0), _memory.debugCheck(SysBase, &found));

    // A block: the pattern for what is not written yet, the wall behind the
    // size asked for, and the region giving up block, MemBlock and wall.
    const free_before = AvailMem(SysBase, MEMF_ANY);
    const block = AllocMem(SysBase, 100, MEMF_ANY).?;
    const header = sdk.exec.MemBlock.of(block);
    try testing.expect(header.walled());
    try testing.expectEqual(@as(usize, 100), header.askedSize());
    try testing.expectEqual(rounded(100) + sdk.exec.MEM_WALLSIZE, header.extent());
    try testing.expectEqual(rounded(100) + sdk.exec.MEM_WALLSIZE + MEM_BLOCKSIZE, free_before - AvailMem(SysBase, MEMF_ANY));
    const words: [*]const u32 = @ptrCast(@alignCast(block));
    try testing.expectEqual(sdk.exec.MEM_PATTERN_NEW, words[0]);
    try testing.expectEqual(sdk.exec.MEM_PATTERN_NEW, words[24]);
    try testing.expect(header.wallDamage() == null);
    // One byte past its end - inside the rounding - is found, and told by
    // FreeMem, which frees the block all the same.
    const bytes: [*]u8 = @ptrCast(block);
    bytes[100] = 0;
    try testing.expectEqual(@as(?usize, 100), header.wallDamage());
    try testing.expectEqual(@as(u32, 1), _memory.debugCheck(SysBase, &found));
    try testing.expectEqual(sdk.exec.MEMDAMAGE_WALL, found[0].kind);
    FreeMem(SysBase, block, 100);
    try testing.expectEqual(@as(u32, 1), FakeAlert.count);
    try testing.expectEqual(sdk.exec.AN_MemWall, FakeAlert.last_num);
    try testing.expectEqual(free_before, AvailMem(SysBase, MEMF_ANY));

    // MEMF_CLEAR clears what was asked for; the wall follows it.
    const cleared = AllocMem(SysBase, 30, MEMF_CLEAR).?;
    const cleared_bytes: [*]const u8 = @ptrCast(cleared);
    for (cleared_bytes[0..30]) |byte| try testing.expectEqual(@as(u8, 0), byte);
    try testing.expect(sdk.exec.MemBlock.of(cleared).wallDamage() == null);
    FreeVec(SysBase, cleared); // the size from the MemBlock fits a walled block too

    // Freed blocks next to each other merge, and all of the free memory
    // still holds the pattern behind each chunk's MemChunk.
    const a = AllocMem(SysBase, 40, MEMF_ANY).?;
    const b = AllocMem(SysBase, 40, MEMF_ANY).?;
    const c = AllocMem(SysBase, 40, MEMF_ANY).?;
    FreeMem(SysBase, b, 40);
    FreeMem(SysBase, a, 40);
    FreeMem(SysBase, c, 40);
    try testing.expectEqual(@as(u32, 0), _memory.debugCheck(SysBase, &found));

    // Memory written after its free: found by a check, and by AllocMem
    // when it hands the memory out again.
    const freed = AllocMem(SysBase, 64, MEMF_ANY).?;
    FreeMem(SysBase, freed, 64);
    const stale: [*]u8 = @ptrCast(freed);
    stale[20] = 0x55;
    try testing.expectEqual(@as(u32, 1), _memory.debugCheck(SysBase, &found));
    try testing.expectEqual(sdk.exec.MEMDAMAGE_FREED, found[0].kind);
    try testing.expectEqual(@intFromPtr(freed) + 20, found[0].at);
    const again = AllocMem(SysBase, 64, MEMF_ANY).?;
    try testing.expectEqual(freed, again);
    try testing.expectEqual(@as(u32, 1), SysBase.mem_debug.freed_writes);
    FreeMem(SysBase, again, 64);

    // The largest block there is takes its wall into account.
    const largest = AvailMem(SysBase, MEMF_ANY | MEMF_LARGEST);
    const all = AllocMem(SysBase, largest, MEMF_ANY).?;
    FreeMem(SysBase, all, largest);
    try testing.expectEqual(@as(u32, 1), FakeAlert.count);
    try expectNoLeaks();
}

test "MemDebug: switched on and off, asked, and a check that tells each kind" {
    try setUp();
    defer deinit();
    FakeAlert.install();
    defer FakeAlert.uninstall();
    var state: sdk.exec.MemDebugInfo = .{ .on = true };
    try testing.expectEqual(@as(u32, 0), MemDebug(SysBase, sdk.exec.MEMDEBUG_ASK, &state, null, 0));
    try testing.expect(!state.on);

    _ = MemDebug(SysBase, sdk.exec.MEMDEBUG_ON, &state, null, 0);
    defer SysBase.mem_debug.on = false;
    try testing.expect(state.on);
    var found: [2]sdk.exec.MemDamage = undefined;
    try testing.expectEqual(@as(u32, 0), MemDebug(SysBase, sdk.exec.MEMDEBUG_CHECK, null, &found, found.len));

    // A wall written over and free memory written after its free: both
    // found, each with its kind, and no more kept than there is room for.
    const block = AllocMem(SysBase, 40, MEMF_ANY).?;
    const freed = AllocMem(SysBase, 64, MEMF_ANY).?;
    FreeMem(SysBase, freed, 64);
    const bytes: [*]u8 = @ptrCast(block);
    bytes[40] = 0;
    const stale: [*]u8 = @ptrCast(freed);
    const kept = stale[20];
    stale[20] = 0x55;
    try testing.expectEqual(@as(u32, 2), MemDebug(SysBase, sdk.exec.MEMDEBUG_CHECK, null, &found, found.len));
    var walls: u32 = 0;
    var frees: u32 = 0;
    for (found) |damage| switch (damage.kind) {
        sdk.exec.MEMDAMAGE_WALL => {
            walls += 1;
            try testing.expectEqual(@intFromPtr(block) + 40, damage.at);
            try testing.expectEqual(sdk.exec.MemBlock.of(block).owner, damage.owner);
        },
        sdk.exec.MEMDAMAGE_FREED => {
            frees += 1;
            try testing.expectEqual(@intFromPtr(freed) + 20, damage.at);
        },
        else => return error.TestUnexpectedResult,
    };
    try testing.expectEqual(@as(u32, 1), walls);
    try testing.expectEqual(@as(u32, 1), frees);
    var one: [2]sdk.exec.MemDamage = .{ .{}, .{ .at = 1 } };
    try testing.expectEqual(@as(u32, 2), MemDebug(SysBase, sdk.exec.MEMDEBUG_CHECK, null, &one, 1));
    try testing.expectEqual(@as(usize, 1), one[1].at); // past found_max: not written
    try testing.expectEqual(@as(u32, 2), MemDebug(SysBase, sdk.exec.MEMDEBUG_CHECK, null, null, 0));
    stale[20] = kept;

    // FreeMem tells the wall and counts it; off keeps the counts, on
    // starts them over.
    FreeMem(SysBase, block, 40);
    try testing.expectEqual(@as(u32, 1), FakeAlert.count);
    _ = MemDebug(SysBase, sdk.exec.MEMDEBUG_OFF, &state, null, 0);
    try testing.expect(!state.on);
    try testing.expectEqual(@as(u32, 1), state.walls);
    _ = MemDebug(SysBase, sdk.exec.MEMDEBUG_ON, &state, null, 0);
    try testing.expect(state.on);
    try testing.expectEqual(@as(u32, 0), state.walls);
    try testing.expectEqual(@as(u32, 0), MemDebug(SysBase, sdk.exec.MEMDEBUG_CHECK, null, null, 0));
    try expectNoLeaks();
}

test "a task's block: its stack below, the Task above; a wide guard while memory debugging is on" {
    try setUp();
    defer deinit();
    FakeTaskHardware.install();
    defer FakeTaskHardware.uninstall();

    const narrow = CreateTask(SysBase, "narrow", -1, &idleCode, 4096).?;
    try testing.expectEqual(@intFromPtr(narrow.mem_block.?), narrow.sp_lower);
    try testing.expectEqual(@intFromPtr(narrow), narrow.sp_upper); // the Task above its stack
    try testing.expect(narrow.flags & sdk.exec.TF_WIDEGUARD == 0);
    try testing.expectEqual(@as(usize, _task.guard_words), _task.guardWords(narrow));

    _memory.debugOn(SysBase);
    const wide = CreateTask(SysBase, "wide", -1, &idleCode, 4096).?;
    const small = CreateTask(SysBase, "small", -1, &idleCode, 1024).?;
    SysBase.mem_debug.on = false;
    try testing.expect(wide.flags & sdk.exec.TF_WIDEGUARD != 0);
    try testing.expect(_task.guardIntact(wide.sp_lower, _task.wide_guard_words));
    try testing.expect(small.flags & sdk.exec.TF_WIDEGUARD == 0); // no room for it
    // A wide guard is a wide one to the end: written over past the narrow
    // part, it is not intact.
    const guard: [*]u32 = @ptrFromInt(wide.sp_lower);
    guard[40] = 0;
    try testing.expect(!_task.guardIntact(wide.sp_lower, _task.wide_guard_words));
    try testing.expect(_task.guardIntact(wide.sp_lower, _task.guard_words));
    guard[40] = guard[0];

    RemTask(SysBase, small);
    RemTask(SysBase, wide);
    RemTask(SysBase, narrow);
    try expectNoLeaks();
}

test "FreeMem refuses a block that is not in use, and a size that is not the block's" {
    try setUp();
    defer deinit();
    FakeAlert.install();
    defer FakeAlert.uninstall();

    const block = AllocMem(SysBase, 100, MEMF_ANY).?;
    const held = testRam().free;
    // The wrong size: refused, the block left as it is.
    FreeMem(SysBase, block, 200);
    try testing.expectEqual(@as(u32, 1), FakeAlert.count);
    try testing.expectEqual(sdk.exec.AN_BadFreeSize, FakeAlert.last_num);
    try testing.expectEqual(held, testRam().free);
    try testing.expect(sdk.exec.MemBlock.of(block).inUse());
    // Any size that rounds up to the block's is its size.
    FreeMem(SysBase, block, 97);
    try testing.expectEqual(@as(u32, 1), FakeAlert.count);
    try expectNoLeaks();
    // Freed twice, by either call: refused, nothing changes.
    FreeMem(SysBase, block, 100);
    try testing.expectEqual(@as(u32, 2), FakeAlert.count);
    try testing.expectEqual(sdk.exec.AN_FreeTwice, FakeAlert.last_num);
    FreeVec(SysBase, block);
    try testing.expectEqual(@as(u32, 3), FakeAlert.count);
    try testing.expectEqual(sdk.exec.AN_FreeTwice, FakeAlert.last_num);
    try expectNoLeaks();
}

test "each core's spares: a small block given back is handed out again, counted as free, refused twice, given back" {
    try setUp();
    defer deinit();
    FakeAlert.install();
    defer FakeAlert.uninstall();
    const ram = testRam();
    _spares.start(SysBase);
    try testing.expectEqual(ram, SysBase.spare_region.?);
    const whole = _memory.alignUp(100, MEM_BLOCKSIZE) + MEM_BLOCKSIZE;

    // The first block of a size: a batch from the region, the rest kept.
    const a = AllocMem(SysBase, 100, MEMF_ANY).?;
    try testing.expectEqual(sdk.exec.MEMOWNER_SYSTEM, sdk.exec.MemBlock.of(a).owner);
    try testing.expectEqual((_spares.batch - 1) * whole, _spares.held(SysBase));
    // Given back, kept, and counted as free; taken again, the same block,
    // cleared as asked.
    FreeMem(SysBase, a, 100);
    try testing.expectEqual(sdk.exec.MEMOWNER_SPARE, sdk.exec.MemBlock.of(a).owner);
    try testing.expectEqual(_spares.batch * whole, _spares.held(SysBase));
    try testing.expectEqual(@as(usize, ram.free) + _spares.held(SysBase), AvailMem(SysBase, MEMF_ANY));
    const b = AllocMem(SysBase, 100, MEMF_ANY | MEMF_CLEAR).?;
    try testing.expectEqual(a, b);
    const bytes: [*]const u8 = @ptrCast(b);
    try testing.expect(std.mem.allEqual(u8, bytes[0..100], 0));
    // Kept again, then freed once more: refused, and still kept.
    FreeMem(SysBase, b, 100);
    FreeMem(SysBase, b, 100);
    try testing.expectEqual(@as(u32, 1), FakeAlert.count);
    try testing.expectEqual(sdk.exec.AN_FreeTwice, FakeAlert.last_num);
    try testing.expectEqual(_spares.batch * whole, _spares.held(SysBase));
    // A private block goes to the region, not to the spares.
    const private = AllocMem(SysBase, 100, MEMF_ANY | MEMF_PRIVATE).?;
    const held = _spares.held(SysBase);
    FreeMem(SysBase, private, 100);
    try testing.expectEqual(held, _spares.held(SysBase));
    // More of a size than are kept: the rest back to the region.
    var blocks: [2 * _spares.depth + 1]*anyopaque = undefined;
    for (&blocks) |*slot| slot.* = AllocMem(SysBase, 40, MEMF_ANY).?;
    for (blocks) |block| FreeMem(SysBase, block, 40);
    const class = _spares.classOf(_memory.alignUp(40, MEM_BLOCKSIZE) + MEM_BLOCKSIZE).?;
    try testing.expect(SysBase.cpu().spares.?.counts[class] <= _spares.depth);
    try _index.expectConsistent(ram);
    // All given back: the region as it was.
    _spares.flush(SysBase);
    try testing.expectEqual(@as(usize, 0), _spares.held(SysBase));
    try _index.expectConsistent(ram);
    _spares.stop(SysBase);
    try expectNoLeaks();
}

test "tasks get numbers, own their own block, and exec's own tasks are the system's" {
    try setUp();
    defer deinit();
    FakeTaskHardware.install();
    defer FakeTaskHardware.uninstall();

    const idle = FindTask(SysBase, "idle").?;
    try testing.expectEqual(sdk.exec.MEMOWNER_SYSTEM, idle.id);
    try testing.expectEqual(sdk.exec.MEMOWNER_SYSTEM, sdk.exec.MemBlock.of(idle.mem_block.?).owner);

    // Made by the boot task, which is the system's: each block is its
    // task's own once AddTask has given it a number.
    const first = CreateTask(SysBase, "first", -1, &idleCode, 1024).?;
    const second = CreateTask(SysBase, "second", -1, &idleCode, 1024).?;
    try testing.expect(first.id != sdk.exec.MEMOWNER_SYSTEM);
    try testing.expect(second.id > first.id);
    try testing.expectEqual(first.id, sdk.exec.MemBlock.of(first.mem_block.?).owner);
    try testing.expectEqual(second.id, sdk.exec.MemBlock.of(second.mem_block.?).owner);
    RemTask(SysBase, first);
    RemTask(SysBase, second);
    try expectNoLeaks();
}

test "SetMemOwner: a block given to a task, to the system, and to a task not started yet" {
    try setUp();
    defer deinit();
    const block = AllocMem(SysBase, 64, MEMF_CLEAR).?;
    const header = sdk.exec.MemBlock.of(block);

    var running: Task = .{ .node = .{ .name = "running", .pri = -1 } };
    _ = AddTask(SysBase, &running, &idleCode, null);
    try testing.expect(SetMemOwner(SysBase, block, &running));
    try testing.expectEqual(running.id, header.owner);
    try testing.expect(!header.private() and header.inUse()); // the rest stays
    try testing.expect(!running.private_memory);
    try testing.expect(SetMemOwner(SysBase, block, null));
    try testing.expectEqual(sdk.exec.MEMOWNER_SYSTEM, header.owner);

    // A task not started yet gets its number here, and AddTask keeps it.
    var later: Task = .{ .node = .{ .name = "later", .pri = -1 } };
    try testing.expect(SetMemOwner(SysBase, block, &later));
    const early = later.id;
    try testing.expect(early != sdk.exec.MEMOWNER_SYSTEM and early != running.id);
    _ = AddTask(SysBase, &later, &idleCode, null);
    try testing.expectEqual(early, later.id);
    try testing.expectEqual(early, header.owner);
    // Started again after it ended, it is another task: a new number.
    RemTask(SysBase, &later);
    _ = AddTask(SysBase, &later, &idleCode, null);
    try testing.expect(later.id != early);
    RemTask(SysBase, &later);
    RemTask(SysBase, &running);

    // Nothing to mark: null, and a block that is not in use.
    try testing.expect(!SetMemOwner(SysBase, null, null));
    FreeMem(SysBase, block, 64);
    try testing.expect(!SetMemOwner(SysBase, block, null));
    try expectNoLeaks();
}

test "a task's end frees its private memory, a batch at a time, and leaves its shared memory" {
    try setUp();
    defer deinit();
    const free_before = AvailMem(SysBase, MEMF_ANY);
    var task: Task = .{ .node = .{ .name = "ending", .pri = -1 } };
    _ = AddTask(SysBase, &task, &idleCode, null);
    try testing.expect(!task.private_memory);
    // Its blocks, made here and handed over, as a parent makes them.
    const shared = AllocMem(SysBase, 200, MEMF_ANY).?;
    const private = AllocMem(SysBase, 300, MEMF_PRIVATE).?;
    try testing.expect(SetMemOwner(SysBase, shared, &task));
    try testing.expect(!task.private_memory);
    try testing.expect(SetMemOwner(SysBase, private, &task));
    try testing.expect(task.private_memory);
    // More than one look takes.
    var many: [_task.private_batch + 8]*anyopaque = undefined;
    for (&many) |*block| {
        block.* = AllocMem(SysBase, 24, MEMF_PRIVATE).?;
        try testing.expect(SetMemOwner(SysBase, block.*, &task));
    }
    // The caller's own private block is not the task's: the system's, as
    // what the boot task allocates is, which no task's end looks for.
    const mine = AllocMem(SysBase, 40, MEMF_PRIVATE).?;
    try testing.expectEqual(sdk.exec.MEMOWNER_SYSTEM, sdk.exec.MemBlock.of(mine).owner);
    try testing.expect(!SysBase.cpu().this_task.private_memory);

    RemTask(SysBase, &task);
    try testing.expect(sdk.exec.MemBlock.of(shared).inUse());
    try testing.expect(!sdk.exec.MemBlock.of(private).inUse());
    for (many) |block| try testing.expect(!sdk.exec.MemBlock.of(block).inUse());
    try testing.expect(sdk.exec.MemBlock.of(mine).inUse());
    FreeMem(SysBase, mine, 40);
    FreeMem(SysBase, shared, 200);
    try testing.expectEqual(free_before, AvailMem(SysBase, MEMF_ANY));
    try expectNoLeaks();
}

test "Kill: started again at its end on its own stack, out of a semaphore's queue; its Task kept, its stack freed" {
    try setUp();
    defer deinit();
    FakeTaskHardware.install();
    defer FakeTaskHardware.uninstall();
    const boot = SysBase.cpu().this_task;
    const task = CreateTask(SysBase, "victim", -1, &idleCode, 4096).?;
    const block = task.mem_block.?;
    // As NewStackRun leaves it, on another stack with its own named, and
    // queued for a semaphore as ObtainSemaphore queues it.
    const lower = task.sp_lower;
    const upper = task.sp_upper;
    task.home_lower = lower;
    task.home_upper = upper;
    task.sp_lower = upper - 64;
    task.sp_upper = upper;
    var sem: SignalSemaphore = .{};
    InitSemaphore(SysBase, &sem);
    ObtainSemaphore(SysBase, &sem);
    var request: SemaphoreRequest = .{ .waiter = task };
    try testing.expect(!_locks.enter(SysBase, &sem, &request));
    task.waiting = &request;
    task.waiting_for = &sem;

    // The caller and exec's own are refused.
    try testing.expect(!_task.killTask(SysBase, boot));
    try testing.expect(_task.killTask(SysBase, task));
    try testing.expect(task.killed);
    try testing.expectEqual(lower, task.sp_lower);
    try testing.expectEqual(upper, task.sp_upper);
    try testing.expectEqual(@as(usize, 0), task.home_upper);
    try testing.expect(task.waiting == null and sem.wait_queue.isEmpty());
    try testing.expectEqual(sdk.exec.SEMF_EXCLUSIVE | 1, sem.state);
    try testing.expectEqual(sdk.exec.TaskState.ready, task.state);
    try testing.expectEqual(@as(i8, -1), task.id_nest_cnt);
    // Its context made anew; the host's makes the task its own context.
    try testing.expectEqual(@as(?*anyopaque, task), task.sp_reg);

    // Its end, as killEntry's RemTask has it - from outside here: the
    // stack goes, the Task and its name stay, a block of the task's own.
    const free_before = AvailMem(SysBase, MEMF_ANY);
    RemTask(SysBase, task);
    try testing.expectEqual(free_before + 4096, AvailMem(SysBase, MEMF_ANY));
    try testing.expect(!sdk.exec.MemBlock.of(block).inUse());
    const kept = sdk.exec.MemBlock.of(task);
    try testing.expect(kept.inUse());
    try testing.expectEqual(task.id, kept.owner);
    try testing.expectEqualStrings("victim", task.name());
    try testing.expect(!_task.killTask(SysBase, task)); // ended
    FreeMem(SysBase, task, kept.bytes());
    ReleaseSemaphore(SysBase, &sem);
    try expectNoLeaks();
}

/// A CPU's reading of a context, as the host has none: the context's
/// address as `pc`, the stack's bounds as `sp` and `link`.
const Spotting = struct {
    fn read(context: *anyopaque, lower: usize, upper: usize, spot: *sdk.exec.TaskSpot) void {
        spot.pc = @intFromPtr(context);
        spot.sp = lower;
        spot.link = upper;
    }
};

test "GetTaskSpot: a task switched out read from its saved context; the caller and an ended task refused" {
    try setUp();
    defer deinit();
    FakeTaskHardware.install();
    defer FakeTaskHardware.uninstall();
    task_hardware.spot = Spotting.read;
    const boot = SysBase.cpu().this_task;
    const task = CreateTask(SysBase, "looked at", -1, &idleCode, 2048).?;

    var spot: sdk.exec.TaskSpot = .{ .pc = 1, .depth = 3 };
    try testing.expect(GetTaskSpot(SysBase, task, &spot));
    try testing.expectEqual(@intFromPtr(task.sp_reg.?), spot.pc);
    try testing.expectEqual(task.sp_lower, spot.sp);
    try testing.expectEqual(task.sp_upper, spot.link);
    try testing.expectEqual(@as(u32, 0), spot.depth);
    try testing.expectEqual(sdk.exec.ANY_CORE, spot.core);

    // The caller, and a task that has ended: nothing read.
    try testing.expect(!GetTaskSpot(SysBase, boot, &spot));
    try testing.expectEqual(@as(usize, 0), spot.pc);
    var ended: Task = .{ .state = .removed };
    try testing.expect(!GetTaskSpot(SysBase, &ended, &spot));
    RemTask(SysBase, task);
    try expectNoLeaks();
}

test "GetTaskSpot: a running task asked for is read at its core's exception exit, and runs on" {
    try setUp();
    defer deinit();
    FakeTaskHardware.install();
    defer FakeTaskHardware.uninstall();
    task_hardware.spot = Spotting.read;
    const cpu = SysBase.cpu();
    const boot = cpu.this_task;

    // As GetTaskSpot on another core leaves this one's state.
    var spot: sdk.exec.TaskSpot = .{};
    cpu.peek_into = &spot;
    cpu.peeking = boot;
    try testing.expectEqual(boot_ctx, exceptionExit(boot_ctx));
    try testing.expectEqual(@intFromPtr(boot_ctx), spot.pc);
    try testing.expectEqual(boot.sp_lower, spot.sp);
    try testing.expectEqual(@as(u32, 0), spot.core);
    try testing.expect(cpu.peeking == null and cpu.peek_into == null);
    try testing.expectEqual(boot, cpu.this_task); // it runs on

    // Gone from the core before the exit: nothing read, the request
    // cleared all the same, for the asker to look again.
    const other = CreateTask(SysBase, "elsewhere", -1, &idleCode, 2048).?;
    var missed: sdk.exec.TaskSpot = .{};
    cpu.peek_into = &missed;
    cpu.peeking = other;
    _ = exceptionExit(boot_ctx);
    try testing.expectEqual(@as(usize, 0), missed.pc);
    try testing.expectEqual(sdk.exec.ANY_CORE, missed.core);
    try testing.expect(cpu.peeking == null);

    // The lists held by the code the exception came into: not read then,
    // at the next exit instead.
    cpu.peek_into = &spot;
    cpu.peeking = boot;
    spot = .{};
    interruptEnter(SysBase);
    _task.takeTaskLists(SysBase, 0);
    _ = interruptExit(SysBase, boot_ctx);
    _task.dropTaskLists(SysBase);
    try testing.expect(cpu.peeking == boot);
    _ = exceptionExit(boot_ctx);
    try testing.expect(cpu.peeking == null);
    try testing.expectEqual(@intFromPtr(boot_ctx), spot.pc);
    RemTask(SysBase, other);
    try expectNoLeaks();
}

test "walkFrames: return addresses up the records inside the stack, the chain ended at one outside it" {
    var stack: [16]u64 = @splat(0);
    const lower = @intFromPtr(&stack);
    const upper = lower + @sizeOf(@TypeOf(stack));
    // Three records, each {frame pointer before, return address}, the
    // last pointing out of the stack.
    stack[2] = lower + 6 * 8;
    stack[3] = 0x1000;
    stack[6] = lower + 10 * 8;
    stack[7] = 0x2000;
    stack[10] = upper + 64;
    stack[11] = 0x3000;
    var spot: sdk.exec.TaskSpot = .{};
    _task.walkFrames(u64, &spot, lower + 2 * 8, lower, upper, 0, 8);
    try testing.expectEqual(@as(u32, 3), spot.depth);
    try testing.expectEqualSlices(usize, &.{ 0x1000, 0x2000, 0x3000 }, spot.calls[0..3]);

    // A record below the one before ends it: no loop.
    stack[10] = lower + 2 * 8;
    spot = .{};
    _task.walkFrames(u64, &spot, lower + 2 * 8, lower, upper, 0, 8);
    try testing.expectEqual(@as(u32, 3), spot.depth);
    // A frame pointer outside the stack reads nothing.
    spot = .{};
    _task.walkFrames(u64, &spot, upper, lower, upper, 0, 8);
    try testing.expectEqual(@as(u32, 0), spot.depth);
    // The RISC-V layout, below the frame pointer.
    spot = .{};
    stack[4] = 0;
    stack[5] = 0x4000;
    _task.walkFrames(u64, &spot, lower + 6 * 8, lower, upper, -16, -8);
    try testing.expectEqual(@as(u32, 1), spot.depth);
    try testing.expectEqual(@as(usize, 0x4000), spot.calls[0]);

    // The ROM's marked: pc, link and calls[1].
    const Rom = struct {
        fn holds(address: usize) bool {
            return address == 0x1000 or address == 0x2000;
        }
    };
    spot = .{ .pc = 0x1000, .link = 0x2000, .depth = 3, .calls = .{ 0x3000, 0x2000, 0x5000 } ++ @as([13]usize, @splat(0)) };
    _task.markRom(&spot, Rom.holds);
    try testing.expectEqual(@as(u32, 1 | 2 | 8), spot.in_rom);
}

test "KillTask, GetTaskSpot, FindTaskById: through the table; the caller refused, a task by its number" {
    try setUp();
    defer deinit();
    const sys = SysBase.iface();
    try testing.expect(!sys.KillTask(sys.FindTask(null).?));
    var spot: sdk.exec.TaskSpot = .{};
    try testing.expect(!sys.GetTaskSpot(sys.FindTask(null).?, &spot));
    const boot = sys.FindTask(null).?;
    try testing.expectEqual(boot, sys.FindTaskById(boot.id).?);
    const task = CreateTask(SysBase, "numbered", -1, &idleCode, 2048).?;
    try testing.expectEqual(task, sys.FindTaskById(task.id).?);
    const id = task.id;
    RemTask(SysBase, task);
    try testing.expect(sys.FindTaskById(id) == null);
    try expectNoLeaks();
}

test "a pool's puddles are the pool's owner's, whichever task takes them" {
    try setUp();
    defer deinit();
    const boot = SysBase.cpu().this_task;
    var task: Task = .{ .id = 7 };
    SysBase.cpu().this_task = &task;
    const pool_handle = CreatePool(SysBase, MEMF_ANY, 1024, 0).?;
    try testing.expectEqual(@as(u32, 7), sdk.exec.MemBlock.of(pool_handle).owner);
    // Another task - here the system's - takes the first puddle.
    SysBase.cpu().this_task = boot;
    _ = AllocPooled(SysBase, pool_handle, 16).?;
    const pool: *_memory.Pool = @ptrCast(@alignCast(pool_handle));
    const puddle: *_memory.Puddle = @fieldParentPtr("node", pool.puddles.first().?);
    try testing.expectEqual(@as(u32, 7), sdk.exec.MemBlock.of(puddle).owner);
    DeletePool(SysBase, pool_handle);
    try expectNoLeaks();
}

test "RegionWalk: a region's blocks and free space in order, and where it is damaged" {
    try setUp();
    defer deinit();
    const boot = SysBase.cpu().this_task;
    var region_buf: [2048]u8 align(16) = undefined;
    const region = AddMemList(SysBase, region_buf.len, MEMF_INTERNAL, 0, &region_buf, "walked").?;
    const first = AllocMem(SysBase, 40, MEMF_INTERNAL).?;
    var task: Task = .{ .id = 9 };
    SysBase.cpu().this_task = &task;
    const hole = AllocMem(SysBase, 100, MEMF_INTERNAL | MEMF_PRIVATE).?;
    const last = AllocMem(SysBase, 64, MEMF_INTERNAL | MEMF_PRIVATE).?;
    SysBase.cpu().this_task = boot;

    // Before the hole: three blocks and the rest free, end to end.
    var walk = sdk.exec.RegionWalk.init(region);
    const expected = [_]struct { at: *anyopaque, owner: u32, private: bool }{
        .{ .at = first, .owner = 0, .private = false },
        .{ .at = hole, .owner = 9, .private = true },
        .{ .at = last, .owner = 9, .private = true },
    };
    var covered: usize = 0;
    for (expected) |want| {
        const stretch = walk.next().?;
        try testing.expect(!stretch.free);
        try testing.expectEqual(@intFromPtr(want.at) - MEM_BLOCKSIZE, stretch.start);
        try testing.expectEqual(want.owner, stretch.owner);
        try testing.expectEqual(want.private, stretch.private);
        covered += stretch.bytes;
    }
    const tail = walk.next().?;
    try testing.expect(tail.free);
    covered += tail.bytes;
    try testing.expect(walk.next() == null and walk.damaged == null);
    try testing.expectEqual(@intFromPtr(region.upper) - @intFromPtr(region.lower), covered);

    // The hole freed is free space between two blocks.
    FreeMem(SysBase, hole, 100);
    walk = sdk.exec.RegionWalk.init(region);
    try testing.expect(!walk.next().?.free);
    const gap = walk.next().?;
    try testing.expect(gap.free);
    try testing.expectEqual(@intFromPtr(hole) - MEM_BLOCKSIZE, gap.start);
    try testing.expect(!walk.next().?.free);
    try testing.expect(walk.next().?.free);
    try testing.expect(walk.next() == null and walk.damaged == null);

    // A block below running past its end into the next one's MemBlock:
    // the walk ends there and says where.
    const last_header = sdk.exec.MemBlock.of(last);
    const saved = last_header.*;
    last_header.size = 0x5555_5550;
    walk = sdk.exec.RegionWalk.init(region);
    while (walk.next()) |_| {}
    try testing.expectEqual(@as(?usize, @intFromPtr(last_header)), walk.damaged);
    last_header.* = saved;

    FreeMem(SysBase, last, 64);
    FreeMem(SysBase, first, 40);
    try _index.expectWhole(region);
    try expectNoLeaks();
}

test "memowners.Tally: what each owner holds, named after the tasks there are" {
    try setUp();
    defer deinit();
    FakeTaskHardware.install();
    defer FakeTaskHardware.uninstall();
    const boot = SysBase.cpu().this_task;

    // A task that is there (its own block is its) and one that is not.
    const living = CreateTask(SysBase, "living", -1, &idleCode, 1024).?;
    var gone: Task = .{ .id = 999 };
    SysBase.cpu().this_task = &gone;
    const left = AllocMem(SysBase, 300, MEMF_PRIVATE).?;
    SysBase.cpu().this_task = boot;

    var tally: sdk.exec.memowners.Tally(8) = .{};
    tally.take(SysBase.iface());
    tally.name(SysBase.iface());
    tally.sort();
    try testing.expect(tally.damaged == null);
    try testing.expectEqual(@as(u32, 1), tally.regions);
    const by_living = tally.of(living.id).?;
    try testing.expect(by_living.living);
    try testing.expectEqualStrings("living", std.mem.sliceTo(&by_living.name, 0));
    try testing.expectEqual(living.mem_size + MEM_BLOCKSIZE, by_living.bytes);
    const by_gone = tally.of(999).?;
    try testing.expect(!by_gone.living);
    try testing.expectEqual(@as(u32, 1), by_gone.blocks);
    try testing.expectEqual(by_gone.bytes, by_gone.private_bytes);
    try testing.expect(tally.of(sdk.exec.MEMOWNER_SYSTEM).?.system());
    // The most first, and everything counted: blocks and free space make
    // the region.
    for (tally.owners[1..tally.used], 1..) |*owner, index| try testing.expect(owner.bytes <= tally.owners[index - 1].bytes);
    var held: usize = tally.free_bytes;
    for (tally.owners[0..tally.used]) |*owner| held += owner.bytes;
    const ram = testRam();
    try testing.expectEqual(@intFromPtr(ram.upper) - @intFromPtr(ram.lower), held);

    // Owners past the tally's room are counted together.
    var small: sdk.exec.memowners.Tally(1) = .{};
    small.take(SysBase.iface());
    try testing.expectEqual(@as(usize, 1), small.used);
    try testing.expect(small.rest_owners >= 2 and small.rest.bytes > 0);

    FreeMem(SysBase, left, 300);
    RemTask(SysBase, living);
    try expectNoLeaks();
}

test "InitResident makes a module's memory the system's" {
    try setUp();
    defer deinit();
    const Module = struct {
        var block: ?*anyopaque = null;
        fn init(_: ?*anyopaque, sys: *interface.ExecBase) callconv(.c) ?*anyopaque {
            block = sys.AllocMem(32, MEMF_ANY);
            return sys;
        }
    };
    var tag: Resident = .{ .match_tag = undefined, .version = 1, .name = "owned", .init = @ptrCast(&Module.init) };
    tag.match_tag = &tag;
    const boot = SysBase.cpu().this_task;
    var task: Task = .{ .id = 5 };
    SysBase.cpu().this_task = &task;
    defer SysBase.cpu().this_task = boot;
    _ = InitResident(SysBase, &tag, null).?;
    try testing.expectEqual(sdk.exec.MEMOWNER_SYSTEM, sdk.exec.MemBlock.of(Module.block.?).owner);
    try testing.expectEqual(@as(u32, 0), task.system_memory_nest);
    FreeMem(SysBase, Module.block, 32);
    try expectNoLeaks();
}

test "MEMF_DMA picks the regions a DMA engine addresses" {
    try setUp();
    defer deinit();

    var external_buf: [1024]u8 align(16) = undefined;
    var internal_buf: [1024]u8 align(16) = undefined;
    const external = AddMemList(SysBase, external_buf.len, MEMF_EXTERNAL, 0, &external_buf, "external").?;
    const internal = AddMemList(SysBase, internal_buf.len, MEMF_INTERNAL | MEMF_DMA, -10, &internal_buf, "internal").?;
    const external_free = external.free;
    const internal_free = internal.free;

    // The external region has the higher priority, but only the internal one
    // says a DMA engine reaches it, so that is where a descriptor chain goes.
    const chain = AllocMem(SysBase, 64, MEMF_DMA).?;
    try testing.expect(inRegion(internal, chain));
    try testing.expectEqual(external_free, external.free);

    // Both bits together still mean one region with both, which this is.
    const both = AllocMem(SysBase, 64, MEMF_INTERNAL | MEMF_DMA).?;
    try testing.expect(inRegion(internal, both));

    // With the internal region full, nothing else can answer for it.
    const rest_size = AvailMem(SysBase, MEMF_DMA | MEMF_LARGEST);
    const rest = AllocMem(SysBase, rest_size, MEMF_DMA).?;
    try testing.expect(AllocMem(SysBase, 16, MEMF_DMA) == null);

    FreeMem(SysBase, rest, rest_size);
    FreeMem(SysBase, both, 64);
    FreeMem(SysBase, chain, 64);
    try testing.expectEqual(internal_free, internal.free);
    try expectNoLeaks();
}

test "AvailMem: free, largest and total memory per attribute" {
    try setUp();
    defer deinit();

    try testing.expectEqual(@as(usize, 0), AvailMem(SysBase, MEMF_INTERNAL)); // test ram claims nothing

    var external_buf: [2048]u8 align(16) = undefined;
    var internal_buf: [1024]u8 align(16) = undefined;
    const external = AddMemList(SysBase, external_buf.len, MEMF_EXTERNAL, 0, &external_buf, "external").?;
    const internal = AddMemList(SysBase, internal_buf.len, MEMF_INTERNAL, -10, &internal_buf, "internal").?;
    const ram = testRam();
    const external_size = @intFromPtr(external.upper) - @intFromPtr(external.lower);
    const internal_size = @intFromPtr(internal.upper) - @intFromPtr(internal.lower);
    const ram_size = @intFromPtr(ram.upper) - @intFromPtr(ram.lower);
    const all_free = @as(usize, external.free) + internal.free + ram.free;

    try testing.expectEqual(all_free, AvailMem(SysBase, MEMF_ANY));
    try testing.expectEqual(@as(usize, internal.free), AvailMem(SysBase, MEMF_INTERNAL));
    try testing.expectEqual(@as(usize, 0), AvailMem(SysBase, MEMF_INTERNAL | MEMF_EXTERNAL));
    try testing.expectEqual(external_size + internal_size + ram_size, AvailMem(SysBase, MEMF_TOTAL));
    try testing.expectEqual(internal_size, AvailMem(SysBase, MEMF_INTERNAL | MEMF_TOTAL | MEMF_LARGEST));

    // Cut the external region into two free chunks; LARGEST sees the bigger
    // one, less the MemBlock a block taken from it would carry.
    const a = AllocMem(SysBase, 256, MEMF_EXTERNAL).?;
    const hole = AllocMem(SysBase, 512, MEMF_EXTERNAL).?;
    const b = AllocMem(SysBase, 64, MEMF_EXTERNAL).?;
    FreeMem(SysBase, hole, 512);
    const tail = external_size - 256 - 512 - 64 - 3 * MEM_BLOCKSIZE;
    try testing.expectEqual(@max(@as(usize, 512 + MEM_BLOCKSIZE), tail) - MEM_BLOCKSIZE, AvailMem(SysBase, MEMF_EXTERNAL | MEMF_LARGEST));
    try testing.expectEqual(@as(usize, external.free) + internal.free + ram.free, AvailMem(SysBase, MEMF_ANY));
    try testing.expectEqual(external_size + internal_size + ram_size, AvailMem(SysBase, MEMF_TOTAL)); // allocations don't change it

    try testing.expectEqual(@as(usize, internal.free), AvailMem(SysBase, MEMF_INTERNAL));

    FreeMem(SysBase, a, 256);
    FreeMem(SysBase, b, 64);
    try testing.expectEqual(external_size - MEM_BLOCKSIZE, AvailMem(SysBase, MEMF_EXTERNAL | MEMF_LARGEST));
}

test "AllocMem flushes unused libraries when memory runs out" {
    try setUp();
    defer deinit();

    // Test RAM: SysBase, then big.library (20 KiB, unused), then
    // busy.library (open), then everything else taken by a filler block.
    const big = CreateLibrary(SysBase, &.{ .name = "big.library", .data_size = 20 * 1024, .vectors = &test_vectors }).?;
    _ = CreateLibrary(SysBase, &.{ .name = "busy.library", .vectors = &test_vectors }).?;
    const busy = OpenLibrary(SysBase, "busy.library", 0).?;
    const filler_size = AvailMem(SysBase, MEMF_ANY | MEMF_LARGEST);
    const filler = AllocMem(SysBase, filler_size, MEMF_ANY).?;
    try testing.expect(AvailMem(SysBase, MEMF_ANY | MEMF_LARGEST) < 10 * 1024);

    // MEMF_NO_EXPUNGE: fail, flush nothing.
    try testing.expect(AllocMem(SysBase, 10 * 1024, MEMF_ANY | MEMF_NO_EXPUNGE) == null);
    try testing.expectEqual(&big.node, FindName(SysBase, &SysBase.lib_list, "big.library").?);

    // Otherwise the unused library goes; the open one and exec stay.
    const block = AllocMem(SysBase, 10 * 1024, MEMF_ANY).?;
    try testing.expect(FindName(SysBase, &SysBase.lib_list, "big.library") == null);
    try testing.expect(FindName(SysBase, &SysBase.lib_list, "busy.library") != null);
    try testing.expect(FindName(SysBase, &SysBase.lib_list, "exec.library") != null);

    // Nothing left to flush: fails cleanly.
    try testing.expect(AllocMem(SysBase, 64 * 1024, MEMF_ANY) == null);

    FreeMem(SysBase, block, 10 * 1024);
    FreeMem(SysBase, filler, filler_size);
    CloseLibrary(SysBase, busy);
    _ = RemLibrary(SysBase, busy);
    try expectNoLeaks();
}

const HandlerLog = struct {
    calls: u32 = 0,
    recycle_calls: u32 = 0,
    blocks: [2]?*anyopaque = .{ null, null },
    block_size: usize = 256,
};

fn doNothing(_: *const MemHandlerData, is_data: ?*anyopaque) callconv(.c) i32 {
    const log: *HandlerLog = @ptrCast(@alignCast(is_data.?));
    log.calls += 1;
    return MEM_DID_NOTHING;
}

/// Frees one held block per call: MEM_TRY_AGAIN while more are held,
/// MEM_ALL_DONE with the last one.
fn releaseBlocks(data: *const MemHandlerData, is_data: ?*anyopaque) callconv(.c) i32 {
    const log: *HandlerLog = @ptrCast(@alignCast(is_data.?));
    log.calls += 1;
    if (data.flags & MEMHF_RECYCLE != 0) log.recycle_calls += 1;
    for (&log.blocks, 0..) |*slot, i| {
        const block = slot.* orelse continue;
        FreeMem(SysBase, block, log.block_size);
        slot.* = null;
        return if (i + 1 < log.blocks.len) MEM_TRY_AGAIN else MEM_ALL_DONE;
    }
    return MEM_DID_NOTHING;
}

test "memory handlers: priority order, MEM_TRY_AGAIN with recycle, MEM_ALL_DONE" {
    try setUp();
    defer deinit();

    // Room for the region's index and the blocks below.
    var internal_buf: [2048]u8 align(16) = undefined;
    _ = AddMemList(SysBase, internal_buf.len, MEMF_INTERNAL, 0, &internal_buf, "internal").?;

    var nothing_log: HandlerLog = .{};
    var release_log: HandlerLog = .{};
    var nothing: Interrupt = .{ .node = .{ .type = .interrupt, .pri = 10, .name = "nothing" }, .data = &nothing_log, .code = vec(doNothing) };
    var release: Interrupt = .{ .node = .{ .type = .interrupt, .pri = 5, .name = "release" }, .data = &release_log, .code = vec(releaseBlocks) };
    AddMemHandler(SysBase, &nothing);
    AddMemHandler(SysBase, &release);
    try testing.expectEqual(&nothing.node, SysBase.mem_handlers.first().?);

    // The release handler holds two adjacent 256-byte blocks; the rest of
    // the region is taken by a filler.
    release_log.blocks[0] = AllocMem(SysBase, 256, MEMF_INTERNAL).?;
    release_log.blocks[1] = AllocMem(SysBase, 256, MEMF_INTERNAL).?;
    const filler_size = AvailMem(SysBase, MEMF_INTERNAL | MEMF_LARGEST);
    const filler = AllocMem(SysBase, filler_size, MEMF_INTERNAL).?;

    // 400 bytes need both blocks: the first release is not enough, so the
    // handler is called again with MEMHF_RECYCLE.
    const block = AllocMem(SysBase, 400, MEMF_INTERNAL).?;
    try testing.expectEqual(@as(u32, 1), nothing_log.calls);
    try testing.expectEqual(@as(u32, 2), release_log.calls);
    try testing.expectEqual(@as(u32, 1), release_log.recycle_calls);

    // Nobody can help any more: every handler is asked, then null.
    try testing.expect(AllocMem(SysBase, 4096, MEMF_INTERNAL) == null);
    try testing.expectEqual(@as(u32, 2), nothing_log.calls);
    try testing.expectEqual(@as(u32, 3), release_log.calls);

    RemMemHandler(SysBase, &nothing);
    RemMemHandler(SysBase, &release);
    try testing.expect(AllocMem(SysBase, 4096, MEMF_INTERNAL) == null);
    try testing.expectEqual(@as(u32, 2), nothing_log.calls); // no longer asked

    FreeMem(SysBase, block, 400);
    FreeMem(SysBase, filler, filler_size);
    try expectNoLeaks();
}

/// Interrupt hardware for tests: records routing and masking.
const FakeHardware = struct {
    var enabled: [sdk.hardware.intbits.INTB_COUNT]bool = @splat(false);
    /// Whether each source was last routed as one that may share a line.
    var shareable_as: [sdk.hardware.intbits.INTB_COUNT]bool = @splat(false);
    var routings: u32 = 0;
    var masks: u32 = 0;
    var restores: u32 = 0;
    var last_restore: u32 = 0;
    var causes: u32 = 0;

    fn causeSoftint() void {
        causes += 1;
    }

    fn enableSource(n: u32, shareable: bool) bool {
        shareable_as[n] = shareable;
        routings += 1;
        enabled[n] = true;
        return true;
    }
    fn disableSource(n: u32) void {
        enabled[n] = false;
    }
    fn mask() u32 {
        masks += 1;
        return masks; // a token naming this Disable
    }
    fn restore(state: u32) void {
        restores += 1;
        last_restore = state;
    }

    fn install() void {
        enabled = @splat(false);
        shareable_as = @splat(false);
        routings = 0;
        masks = 0;
        restores = 0;
        last_restore = 0;
        causes = 0;
        interrupt_hardware.* = .{
            .enable_source = enableSource,
            .disable_source = disableSource,
            .disable = mask,
            .restore = restore,
            .cause_softint = causeSoftint,
        };
    }
    fn uninstall() void {
        interrupt_hardware.* = _interrupt.no_hardware;
    }
};

var last_int_number: u32 = 0;

fn addOne(data: ?*anyopaque, int_number: u32) callconv(.c) void {
    const hits: *u32 = @ptrCast(@alignCast(data.?));
    hits.* += 1;
    last_int_number = int_number;
}
fn addTen(data: ?*anyopaque, _: u32) callconv(.c) void {
    const hits: *u32 = @ptrCast(@alignCast(data.?));
    hits.* += 10;
}

test "SetIntVector: one handler per number, routed while installed" {
    try setUp();
    defer deinit();
    FakeHardware.install();
    defer FakeHardware.uninstall();

    var hits: u32 = 0;
    var a: Interrupt = .{ .node = .{ .type = .interrupt, .name = "a" }, .data = &hits, .code = vec(addOne) };
    var b: Interrupt = .{ .node = .{ .type = .interrupt, .name = "b" }, .data = &hits, .code = vec(addTen) };

    try testing.expect(SetIntVector(SysBase, 79, &a) == null);
    try testing.expect(FakeHardware.enabled[79]);
    dispatchInterrupt(SysBase, 79);
    try testing.expectEqual(@as(u32, 1), hits);
    try testing.expectEqual(@as(u32, 79), last_int_number);

    try testing.expectEqual(&a, SetIntVector(SysBase, 79, &b).?);
    dispatchInterrupt(SysBase, 79);
    try testing.expectEqual(@as(u32, 11), hits);
    try testing.expect(FakeHardware.enabled[79]);

    try testing.expectEqual(&b, SetIntVector(SysBase, 79, null).?);
    try testing.expect(!FakeHardware.enabled[79]);
    try testing.expectEqual(@as(u32, 2), SysBase.int_vects[79].count);
}

test "interrupt routing: servers may share a line, a handler keeps its own" {
    try setUp();
    defer deinit();
    FakeHardware.install();
    defer FakeHardware.uninstall();

    var hits: u32 = 0;
    var server: Interrupt = .{ .node = .{ .type = .interrupt, .name = "s" }, .data = &hits, .code = vec(countServer) };
    var handler: Interrupt = .{ .node = .{ .type = .interrupt, .name = "h" }, .data = &hits, .code = vec(addOne) };

    // Servers only: routed as shareable, once.
    AddIntServer(SysBase, 81, &server);
    try testing.expect(FakeHardware.enabled[81]);
    try testing.expect(FakeHardware.shareable_as[81]);
    try testing.expectEqual(@as(u32, 1), FakeHardware.routings);

    // A handler joins: routed again, now to a line of its own.
    _ = SetIntVector(SysBase, 81, &handler);
    try testing.expect(!FakeHardware.shareable_as[81]);
    try testing.expectEqual(@as(u32, 2), FakeHardware.routings);

    // The handler goes and the server stays: shareable again.
    _ = SetIntVector(SysBase, 81, null);
    try testing.expect(FakeHardware.enabled[81]);
    try testing.expect(FakeHardware.shareable_as[81]);
    try testing.expectEqual(@as(u32, 3), FakeHardware.routings);

    RemIntServer(SysBase, 81, &server);
    try testing.expect(!FakeHardware.enabled[81]);
}

fn countServer(data: ?*anyopaque, _: u32) callconv(.c) i32 {
    const hits: *u32 = @ptrCast(@alignCast(data.?));
    hits.* += 1;
    return 0;
}

const ServerLog = struct {
    order: [8]u8 = undefined,
    len: usize = 0,
};
const ServerProbe = struct {
    log: *ServerLog,
    id: u8,
    result: i32,
};

fn probeServer(data: ?*anyopaque, _: u32) callconv(.c) i32 {
    const probe: *ServerProbe = @ptrCast(@alignCast(data.?));
    probe.log.order[probe.log.len] = probe.id;
    probe.log.len += 1;
    return probe.result;
}
fn probeHandler(data: ?*anyopaque, _: u32) callconv(.c) void {
    _ = probeServer(data, 0);
}

test "AddIntServer: chain by priority, stops at a non-zero server" {
    try setUp();
    defer deinit();
    FakeHardware.install();
    defer FakeHardware.uninstall();

    var log: ServerLog = .{};
    var high_probe: ServerProbe = .{ .log = &log, .id = 'H', .result = 0 };
    var mid_probe: ServerProbe = .{ .log = &log, .id = 'M', .result = 1 };
    var low_probe: ServerProbe = .{ .log = &log, .id = 'L', .result = 0 };
    var handler_probe: ServerProbe = .{ .log = &log, .id = 'h', .result = 0 };
    var high: Interrupt = .{ .node = .{ .type = .interrupt, .pri = 10, .name = "high" }, .data = &high_probe, .code = vec(probeServer) };
    var mid: Interrupt = .{ .node = .{ .type = .interrupt, .pri = 0, .name = "mid" }, .data = &mid_probe, .code = vec(probeServer) };
    var low: Interrupt = .{ .node = .{ .type = .interrupt, .pri = -10, .name = "low" }, .data = &low_probe, .code = vec(probeServer) };
    var handler: Interrupt = .{ .node = .{ .type = .interrupt, .name = "handler" }, .data = &handler_probe, .code = vec(probeHandler) };

    AddIntServer(SysBase, 80, &low);
    AddIntServer(SysBase, 80, &high);
    AddIntServer(SysBase, 80, &mid);
    try testing.expect(FakeHardware.enabled[80]);

    dispatchInterrupt(SysBase, 80); // mid handles it: low never runs
    try testing.expectEqualStrings("HM", log.order[0..log.len]);

    log.len = 0;
    RemIntServer(SysBase, 80, &mid);
    dispatchInterrupt(SysBase, 80);
    try testing.expectEqualStrings("HL", log.order[0..log.len]);

    // A handler and servers on the same number: handler first.
    log.len = 0;
    _ = SetIntVector(SysBase, 80, &handler);
    dispatchInterrupt(SysBase, 80);
    try testing.expectEqualStrings("hHL", log.order[0..log.len]);
    _ = SetIntVector(SysBase, 80, null);

    RemIntServer(SysBase, 80, &high);
    try testing.expect(FakeHardware.enabled[80]);
    RemIntServer(SysBase, 80, &low);
    try testing.expect(!FakeHardware.enabled[80]);
}

test "Disable/Enable nest; only the outermost Enable restores" {
    try setUp();
    defer deinit();
    FakeHardware.install();
    defer FakeHardware.uninstall();

    Disable(SysBase); // token 1: the state to restore later
    Disable(SysBase);
    Disable(SysBase);
    try testing.expectEqual(@as(i8, 2), SysBase.cpu().id_nest_cnt);
    Enable(SysBase);
    Enable(SysBase);
    try testing.expectEqual(@as(u32, 0), FakeHardware.restores);
    Enable(SysBase);
    try testing.expectEqual(@as(u32, 1), FakeHardware.restores);
    try testing.expectEqual(@as(u32, 1), FakeHardware.last_restore);
    try testing.expectEqual(@as(i8, -1), SysBase.cpu().id_nest_cnt);

    // One Disable and Enable pair from the start.
    Disable(SysBase);
    try testing.expectEqual(@as(i8, 0), SysBase.cpu().id_nest_cnt);
    Enable(SysBase);
    try testing.expectEqual(@as(i8, -1), SysBase.cpu().id_nest_cnt);
    try testing.expectEqual(@as(u32, 2), FakeHardware.restores);

    var hits: u32 = 0;
    var a: Interrupt = .{ .node = .{ .type = .interrupt, .name = "a" }, .data = &hits, .code = vec(addOne) };
    AddIntServer(SysBase, 81, &a);
    try testing.expect(FakeHardware.enabled[81]);
    RemIntServer(SysBase, 81, &a);
    try testing.expect(!FakeHardware.enabled[81]);
    try testing.expect(SetIntVector(SysBase, 82, &a) == null);
    dispatchInterrupt(SysBase, 82);
    try testing.expectEqual(@as(u32, 1), hits);
    try testing.expectEqual(&a, SetIntVector(SysBase, 82, null).?);
}

const SoftProbe = struct {
    log: *ServerLog,
    id: u8,
    /// Caused from inside this software interrupt.
    chain: ?*Interrupt = null,
};

fn softProbe(data: ?*anyopaque) callconv(.c) void {
    const probe: *SoftProbe = @ptrCast(@alignCast(data.?));
    probe.log.order[probe.log.len] = probe.id;
    probe.log.len += 1;
    if (probe.chain) |next| Cause(SysBase, next);
}

test "Cause: software interrupts run once each, highest priority first" {
    try setUp();
    defer deinit();
    FakeHardware.install();
    defer FakeHardware.uninstall();

    var log: ServerLog = .{};
    var p_low: SoftProbe = .{ .log = &log, .id = 'l' };
    var p_mid: SoftProbe = .{ .log = &log, .id = 'm' };
    var p_odd: SoftProbe = .{ .log = &log, .id = 'o' };
    var p_high: SoftProbe = .{ .log = &log, .id = 'h' };
    var low: Interrupt = .{ .node = .{ .type = .interrupt, .pri = -32, .name = "low" }, .data = &p_low, .code = vec(softProbe) };
    var mid: Interrupt = .{ .node = .{ .type = .interrupt, .pri = 0, .name = "mid" }, .data = &p_mid, .code = vec(softProbe) };
    var odd: Interrupt = .{ .node = .{ .type = .interrupt, .pri = 5, .name = "odd" }, .data = &p_odd, .code = vec(softProbe) };
    var high: Interrupt = .{ .node = .{ .type = .interrupt, .pri = 32, .name = "high" }, .data = &p_high, .code = vec(softProbe) };

    Cause(SysBase, &low);
    Cause(SysBase, &mid);
    Cause(SysBase, &mid); // already queued: ignored
    Cause(SysBase, &odd); // priority 5 rounds down to the 0 queue, behind mid
    Cause(SysBase, &high);
    try testing.expectEqual(@as(u32, 4), FakeHardware.causes);
    try testing.expectEqual(NodeType.softint, mid.node.type);

    dispatchSoftInts(SysBase);
    try testing.expectEqualStrings("hmol", log.order[0..log.len]);
    try testing.expectEqual(NodeType.interrupt, mid.node.type);
    log.len = 0;
    dispatchSoftInts(SysBase);
    try testing.expectEqual(@as(usize, 0), log.len);

    // A software interrupt may Cause another; it runs in the same pass.
    p_high.chain = &low;
    Cause(SysBase, &high);
    dispatchSoftInts(SysBase);
    try testing.expectEqualStrings("hl", log.order[0..log.len]);

    // A single one, caused and run.
    p_high.chain = null;
    log.len = 0;
    Cause(SysBase, &mid);
    dispatchSoftInts(SysBase);
    try testing.expectEqualStrings("m", log.order[0..log.len]);
}

test "the system log: lines kept with a prefix, read by number, followers woken by the tick" {
    try setUp();
    defer deinit();
    const sys = SysBase.iface();

    // A line goes into the ring with its time and writer in front.
    var position = _log.end();
    kprintf("\nhello log %d\n", .{@as(u32, 7)});
    var buffer: [256]u8 = undefined;
    const count = sys.ReadLog(&position, &buffer, buffer.len);
    const text = buffer[0..count];
    try testing.expect(std.mem.indexOf(u8, text, "] hello log 7\n") != null);
    try testing.expect(std.mem.indexOf(u8, text, "[   0.000000 ") != null);
    try testing.expectEqual(_log.end(), position);
    // Nothing after the end.
    try testing.expectEqual(@as(u32, 0), sys.ReadLog(&position, &buffer, buffer.len));

    // A small buffer reads part, and the position moves by as much.
    var partial = position;
    kprintf("0123456789\n", .{});
    try testing.expectEqual(@as(u32, 4), sys.ReadLog(&partial, &buffer, 4));
    try testing.expectEqual(position + 4, partial);

    // A reader that fell behind gets the oldest byte kept, and sees how
    // much it missed.
    var behind: u64 = 0;
    for (0.._log.ring.len / 16 + 1) |_| kprintf("sixteen bytes..\n", .{});
    const got = sys.ReadLog(&behind, &buffer, buffer.len);
    try testing.expectEqual(@as(u32, buffer.len), got);
    try testing.expectEqual(_log.end() - _log.ring.len, behind - got);

    // A follower gets its signal on the tenth tick after something new,
    // once.
    const bit = sys.AllocSignal(-1);
    try testing.expect(bit >= 0);
    const mask = @as(u32, 1) << @intCast(bit);
    try testing.expect(sys.SetLogSignal(null, mask));
    _ = sys.SetSignal(0, mask);
    kprintf("wake up\n", .{});
    for (0..10) |_| tickLog(SysBase);
    try testing.expect(sys.SetSignal(0, mask) & mask != 0);
    for (0..10) |_| tickLog(SysBase);
    try testing.expect(sys.SetSignal(0, mask) & mask == 0);
    try testing.expect(sys.SetLogSignal(null, 0));
    kprintf("no one follows\n", .{});
    for (0..10) |_| tickLog(SysBase);
    try testing.expect(sys.SetSignal(0, mask) & mask == 0);
    sys.FreeSignal(bit);
}

test "the system log: levels kept and dropped, LogControl, the end from a line's start" {
    try setUp();
    defer deinit();
    const sys = SysBase.iface();
    var buffer: [512]u8 = undefined;

    // Information is kept; a debug line is not at the level kept, a
    // warning is, with its letter after the prefix.
    var position = _log.end();
    kprintf("\n", .{});
    position = _log.end();
    kprintf("plain\n", .{});
    klog(sdk.exec.LOG_DEBUG, "not kept\n", .{});
    klog(sdk.exec.LOG_WARNING, "careful\n", .{});
    var text = buffer[0..sys.ReadLog(&position, &buffer, buffer.len)];
    try testing.expect(std.mem.indexOf(u8, text, "] plain\n") != null);
    try testing.expect(std.mem.indexOf(u8, text, "not kept") == null);
    try testing.expect(std.mem.indexOf(u8, text, "] W: careful\n") != null);

    // The level set by LogControl: from warning up, plain lines go too;
    // asking changes nothing, and what is not a level is refused.
    try testing.expectEqual(@as(isize, sdk.exec.LOG_INFO), sys.LogControl(sdk.exec.LOGCTRL_LEVEL, sdk.exec.LOG_WARNING));
    try testing.expectEqual(@as(isize, sdk.exec.LOG_WARNING), sys.LogControl(sdk.exec.LOGCTRL_LEVEL, sdk.exec.LOGCTRL_ASK));
    try testing.expectEqual(@as(isize, -1), sys.LogControl(sdk.exec.LOGCTRL_LEVEL, 9));
    try testing.expectEqual(@as(isize, -1), sys.LogControl(77, 1));
    kprintf("gone\n", .{});
    klog(sdk.exec.LOG_ERROR, "broken\n", .{});
    text = buffer[0..sys.ReadLog(&position, &buffer, buffer.len)];
    try testing.expect(std.mem.indexOf(u8, text, "gone") == null);
    try testing.expect(std.mem.indexOf(u8, text, "] E: broken\n") != null);
    // Debug lines kept once asked for.
    _ = sys.LogControl(sdk.exec.LOGCTRL_LEVEL, sdk.exec.LOG_DEBUG);
    klog(sdk.exec.LOG_DEBUG, "detail\n", .{});
    text = buffer[0..sys.ReadLog(&position, &buffer, buffer.len)];
    try testing.expect(std.mem.indexOf(u8, text, "] D: detail\n") != null);
    _ = sys.LogControl(sdk.exec.LOGCTRL_LEVEL, sdk.exec.LOG_INFO);

    // The mirror's two settings answer what they were.
    try testing.expectEqual(@as(isize, 0), sys.LogControl(sdk.exec.LOGCTRL_MIRROR, 1));
    try testing.expectEqual(@as(isize, 1), sys.LogControl(sdk.exec.LOGCTRL_MIRROR, 0));
    try testing.expectEqual(@as(isize, -1), sys.LogControl(sdk.exec.LOGCTRL_MIRROR, 2));

    // The end of the log, from the start of a line.
    kprintf("the last line\n", .{});
    var into: [40]u8 = undefined;
    const tail = _log.tail(&into);
    try testing.expect(std.mem.endsWith(u8, tail, "the last line\n"));
    try testing.expectEqual(@as(u8, '['), tail[0]);
}

/// Alert hook for tests: records instead of halting.
const FakeAlert = struct {
    var count: u32 = 0;
    var last_num: u32 = 0;
    var last_where: usize = 0;
    var last_info: ?*const TrapInfo = null;
    var last_text: ?[*:0]const u8 = null;
    /// The text copied: an alert's text may be on its raiser's stack.
    var text_copy: [200:0]u8 = @splat(0);

    fn show(alert_num: u32, where: usize, info: ?*const TrapInfo, text: ?[*:0]const u8) void {
        count += 1;
        last_num = alert_num;
        last_where = where;
        last_info = info;
        last_text = null;
        if (text) |given| {
            var at: usize = 0;
            while (given[at] != 0 and at < text_copy.len) : (at += 1) text_copy[at] = given[at];
            text_copy[at] = 0;
            last_text = &text_copy;
        }
    }
    fn install() void {
        count = 0;
        last_num = 0;
        last_where = 0;
        last_info = null;
        last_text = null;
        alert_hook.* = show;
    }
    fn uninstall() void {
        alert_hook.* = _interrupt.default_alert;
    }
};

fn skipThree(info: *TrapInfo, data: ?*anyopaque) callconv(.c) i32 {
    const handled: *u32 = @ptrCast(@alignCast(data.?));
    handled.* += 1;
    info.pc += 3;
    return 1;
}
fn decline(_: *TrapInfo, _: ?*anyopaque) callconv(.c) i32 {
    return 0;
}

test "spinlocks: taken and given back, tried, and their rules" {
    try setUp();
    defer deinit();
    FakeAlert.install();
    defer FakeAlert.uninstall();
    const sys = SysBase.iface();
    const lk = sdk.exec.locks;

    var outer: sdk.exec.Lock = undefined;
    var inner: sdk.exec.Lock = undefined;
    sys.InitLock(&outer, "outer", sdk.exec.LOCKORDER_DRIVER, 0);
    sys.InitLock(&inner, "inner", sdk.exec.LOCKORDER_DRIVER + 1, 0);
    try testing.expectEqual(sdk.exec.NodeType.lock, outer.node.type);
    try testing.expectEqual(@as(u32, 0), outer.state);

    // Taken: held by this task, on the core's list, task switching off
    // until it is given back.
    const holds = SysBase.cpu().hold_count;
    sys.AcquireLock(&outer);
    try testing.expect(outer.state != 0);
    try testing.expectEqual(SysBase.cpu().this_task, outer.owner.?);
    try testing.expectEqual(@as(u32, 1), SysBase.cpu().lock_count);
    try testing.expectEqual(holds + 1, SysBase.cpu().hold_count);
    // In the order: no alert.
    sys.AcquireLock(&inner);
    try testing.expectEqual(@as(u32, 0), FakeAlert.count);
    // Given back in either order.
    sys.ReleaseLock(&outer);
    sys.ReleaseLock(&inner);
    try testing.expectEqual(@as(u32, 0), outer.state);
    try testing.expect(outer.owner == null);
    try testing.expectEqual(@as(u32, 0), SysBase.cpu().lock_count);
    try testing.expectEqual(holds, SysBase.cpu().hold_count);

    // Out of order: a recoverable alert naming both, and the lock taken
    // all the same.
    sys.AcquireLock(&inner);
    sys.AcquireLock(&outer);
    try testing.expectEqual(@as(u32, 1), FakeAlert.count);
    try testing.expectEqual(sdk.exec.AN_LockRule, FakeAlert.last_num);
    try testing.expect(std.mem.indexOf(u8, std.mem.span(FakeAlert.last_text.?), "outer") != null);
    try testing.expect(std.mem.indexOf(u8, std.mem.span(FakeAlert.last_text.?), "inner") != null);
    sys.ReleaseLock(&outer);
    sys.ReleaseLock(&inner);

    // Tried: free is taken; held by another core is refused at once, and
    // switching is back as it was. A try is not held to the order.
    try testing.expect(sys.AttemptLock(&outer));
    sys.ReleaseLock(&outer);
    outer.state = 2;
    try testing.expect(!sys.AttemptLock(&outer));
    try testing.expectEqual(holds, SysBase.cpu().hold_count);
    outer.state = 0;

    // Taken again on the core that holds it: a dead end, not a spin; a
    // try just says no.
    sys.AcquireLock(&outer);
    try testing.expect(!sys.AttemptLock(&outer));
    FakeAlert.count = 0;
    sys.AcquireLock(&outer);
    try testing.expectEqual(sdk.exec.AN_LockDeadlock, FakeAlert.last_num);
    try testing.expect(FakeAlert.last_num & sdk.exec.AT_DeadEnd != 0);
    try testing.expectEqual(holds + 1, SysBase.cpu().hold_count);

    // Wait with a lock held: an alert, and the Wait goes on.
    FakeAlert.count = 0;
    const bit = sys.AllocSignal(-1);
    const mask = @as(u32, 1) << @intCast(bit);
    sys.Signal(sys.FindTask(null).?, mask);
    try testing.expectEqual(mask, sys.Wait(mask));
    try testing.expectEqual(@as(u32, 1), FakeAlert.count);
    try testing.expect(std.mem.indexOf(u8, std.mem.span(FakeAlert.last_text.?), "Wait") != null);
    sys.FreeSignal(bit);
    sys.ReleaseLock(&outer);

    // Given back without being held: an alert, and switching untouched.
    FakeAlert.count = 0;
    sys.ReleaseLock(&outer);
    try testing.expectEqual(@as(u32, 1), FakeAlert.count);
    try testing.expectEqual(holds, SysBase.cpu().hold_count);

    // In an interrupt only a LOCKF_INTERRUPT lock, taken with the core's
    // interrupts masked.
    var shared: sdk.exec.Lock = undefined;
    sys.InitLock(&shared, "shared", sdk.exec.LOCKORDER_DRIVER, lk.LOCKF_INTERRUPT);
    const disables = SysBase.cpu().id_nest_cnt;
    SysBase.cpu().int_depth = 1;
    FakeAlert.count = 0;
    sys.AcquireLock(&shared);
    try testing.expectEqual(@as(u32, 0), FakeAlert.count);
    try testing.expectEqual(disables + 1, SysBase.cpu().id_nest_cnt);
    sys.ReleaseLock(&shared);
    try testing.expectEqual(disables, SysBase.cpu().id_nest_cnt);
    sys.AcquireLock(&inner);
    try testing.expectEqual(@as(u32, 1), FakeAlert.count);
    try testing.expect(std.mem.indexOf(u8, std.mem.span(FakeAlert.last_text.?), "interrupt") != null);
    sys.ReleaseLock(&inner);
    SysBase.cpu().int_depth = 0;
}

test "CPU exceptions: the trap code first, otherwise a dead-end Alert" {
    try setUp();
    defer deinit();
    FakeAlert.install();
    defer FakeAlert.uninstall();

    // No trap code: Guru Meditation #8000001C.<pc>
    var info: TrapInfo = .{ .number = 28, .pc = 0x1000, .address = 0x10, .frame = null };
    dispatchTrap(SysBase, &info);
    try testing.expectEqual(@as(u32, 1), FakeAlert.count);
    try testing.expectEqual(@as(u32, 0x8000_001C), FakeAlert.last_num);
    try testing.expectEqual(@as(usize, 0x1000), FakeAlert.last_where);
    try testing.expectEqual(@as(?*const TrapInfo, &info), FakeAlert.last_info);

    // Trap code that handles it: no alert, execution continues at the new pc.
    var handled: u32 = 0;
    try testing.expect(SetTrapCode(SysBase, &skipThree, &handled) == null);
    dispatchTrap(SysBase, &info);
    try testing.expectEqual(@as(u32, 1), FakeAlert.count);
    try testing.expectEqual(@as(u32, 1), handled);
    try testing.expectEqual(@as(usize, 0x1003), info.pc);

    // Trap code that declines: the alert again.
    try testing.expectEqual(@as(?TrapFn, &skipThree), SetTrapCode(SysBase, &decline, null));
    dispatchTrap(SysBase, &info);
    try testing.expectEqual(@as(u32, 2), FakeAlert.count);
    _ = SetTrapCode(SysBase, null, null);

    // A recoverable alert returns.
    Alert(SysBase, AT_Recovery | 0x0001_0000);
    try testing.expectEqual(@as(u32, 3), FakeAlert.count);
    try testing.expectEqual(@as(u32, 0x0001_0000), FakeAlert.last_num);
    try testing.expect(FakeAlert.last_info == null);
    try testing.expect(FakeAlert.last_where != 0);

    // A recoverable Alert, and setting the trap code.
    Alert(SysBase, 0x0100_0000);
    try testing.expectEqual(@as(u32, 4), FakeAlert.count);
    try testing.expectEqual(@as(u32, 0x0100_0000), FakeAlert.last_num);
    try testing.expect(SetTrapCode(SysBase, &decline, null) == null);
    try testing.expectEqual(@as(?TrapFn, &decline), SysBase.cpu().this_task.trap_code);
    _ = SetTrapCode(SysBase, null, null);

    // AlertAt, through the table: the caller's address and its text.
    SysBase.iface().AlertAt(AT_Recovery | AN_ProgramPanic, 0x4200_1234, "integer overflow");
    try testing.expectEqual(@as(u32, 5), FakeAlert.count);
    try testing.expectEqual(AN_ProgramPanic, FakeAlert.last_num);
    try testing.expectEqual(@as(usize, 0x4200_1234), FakeAlert.last_where);
    try testing.expectEqualStrings("integer overflow", std.mem.span(FakeAlert.last_text.?));
}

/// Task hardware for tests: counts switch requests. The context of a task
/// is the task itself (_task.no_task_hardware.init_context).
const FakeTaskHardware = struct {
    var switches: u32 = 0;
    /// The context an exception was pushed onto, and what it returned.
    var pushed: ?*anyopaque = null;
    const exception_ctx: *anyopaque = @ptrFromInt(0x2000);

    fn switchNow() void {
        switches += 1;
    }
    fn pushException(context: *anyopaque, _: *const anyopaque) *anyopaque {
        pushed = context;
        return exception_ctx;
    }
    fn install() void {
        switches = 0;
        pushed = null;
        task_hardware.* = .{
            .init_context = _task.no_task_hardware.init_context,
            .switch_now = switchNow,
            .idle = _task.no_task_hardware.idle,
            .push_exception = pushException,
            .leave_exception = _task.no_task_hardware.leave_exception,
            .call_on_stack = _task.no_task_hardware.call_on_stack,
        };
    }
    fn uninstall() void {
        task_hardware.* = _task.no_task_hardware;
    }
};

fn idleCode(_: *interface.ExecBase) callconv(.c) void {}

/// What the kernel does on its way out of an exception.
fn exceptionExit(context: *anyopaque) *anyopaque {
    interruptEnter(SysBase);
    return interruptExit(SysBase, context);
}

fn ctx(task: *Task) *anyopaque {
    return task;
}

const boot_ctx: *anyopaque = @ptrFromInt(0x1000);

/// An end hook that counts its runs and where it came in the order.
const Ended = struct {
    hook: sdk.exec.TaskEndHook = .{ .code = &ran },
    runs: u32 = 0,
    at: u32 = 0,
    task: ?*Task = null,
    var order: u32 = 0;

    fn ran(_: *sdk.interface.exec.ExecBase, task: *Task, hook: *sdk.exec.TaskEndHook) callconv(.c) void {
        const ended: *Ended = @fieldParentPtr("hook", hook);
        ended.runs += 1;
        order += 1;
        ended.at = order;
        ended.task = task;
        // Off the list before it runs.
        std.debug.assert(hook.task == null);
    }
};

/// The alert a stack check raises, caught rather than halting.
const Probed = struct {
    var number: u32 = 0;
    fn caught(alert_num: u32, _: usize, _: ?*const sdk.exec.TrapInfo, _: ?[*:0]const u8) void {
        number = alert_num;
    }
};

test "tasks: a stack's guard is written by AddTask and NewStackRun, and a guard written over is a stack alert" {
    try setUp();
    defer deinit();
    FakeTaskHardware.install();
    defer FakeTaskHardware.uninstall();
    const task = CreateTask(SysBase, "guarded", -1, &idleCode, 2048).?;
    try testing.expect(task.flags & sdk.exec.TF_GUARDED != 0);
    try testing.expect(_task.guardIntact(task.sp_lower, _task.guard_words));

    // Its guard written over, as a stack that ran past its end does: the
    // dispatcher, switching away from it, stops the machine.
    Probed.number = 0;
    alert_hook.* = Probed.caught;
    defer alert_hook.* = _interrupt.default_alert;
    const boot = SysBase.cpu().this_task;
    const boot_context = boot_ctx;
    _ = SetTaskPri(SysBase, task, 10);
    _ = exceptionExit(boot_context);
    try testing.expectEqual(task, SysBase.cpu().this_task);
    @as(*u32, @ptrFromInt(task.sp_lower)).* = 0;
    _ = SetTaskPri(SysBase, task, -1);
    _ = exceptionExit(ctx(task));
    try testing.expectEqual(sdk.exec.AT_DeadEnd | sdk.exec.AN_StackProbe, Probed.number);
    try testing.expectEqual(boot, SysBase.cpu().this_task);
    RemTask(SysBase, task);
    try expectNoLeaks();
}

/// What StackRun's test sees from inside the code it runs.
const OnBlock = struct {
    var block: [8192]u8 align(16) = undefined;
    var lower: usize = 0;
    var upper: usize = 0;
    var home: usize = 0;
    var guarded = false;
    var inner: i32 = 0;
    var inner_lower: usize = 0;

    /// Where it runs, and - handed the block - StackRun once more on it.
    fn code(arg: ?*anyopaque) callconv(.c) i32 {
        const task = FindTask(SysBase, null).?;
        lower = task.sp_lower;
        upper = task.sp_upper;
        home = task.home_upper;
        guarded = task.flags & sdk.exec.TF_GUARDED != 0;
        if (arg) |again| inner = StackRun(SysBase, &onItAlready, null, again, block.len);
        return 7;
    }

    fn onItAlready(_: ?*anyopaque) callconv(.c) i32 {
        inner_lower = FindTask(SysBase, null).?.sp_lower;
        return 3;
    }

    /// A stack run past its end: its guard written over.
    fn overrun(_: ?*anyopaque) callconv(.c) i32 {
        @as(*u32, @ptrFromInt(FindTask(SysBase, null).?.sp_lower)).* = 0;
        return 0;
    }
};

test "StackRun: the code on the caller's block with the task's bounds on it, on it already where it is, a block too small not at all, a guard written over an alert" {
    try setUp();
    defer deinit();
    const task = FindTask(SysBase, null).?;
    const own_lower = task.sp_lower;
    const own_upper = task.sp_upper;
    const own_flags = task.flags;
    const start = @intFromPtr(&OnBlock.block);
    try testing.expectEqual(@as(i32, 7), StackRun(SysBase, &OnBlock.code, &OnBlock.block, &OnBlock.block, OnBlock.block.len));
    try testing.expectEqual(start, OnBlock.lower);
    try testing.expectEqual(start + OnBlock.block.len, OnBlock.upper);
    try testing.expectEqual(own_upper, OnBlock.home);
    try testing.expect(OnBlock.guarded);
    try testing.expect(_task.guardIntact(start, _task.guard_words));
    // Called again with the same block from on it: run where it was.
    try testing.expectEqual(@as(i32, 3), OnBlock.inner);
    try testing.expectEqual(start, OnBlock.inner_lower);
    // Back on its own stack as it was.
    try testing.expectEqual(own_lower, task.sp_lower);
    try testing.expectEqual(own_upper, task.sp_upper);
    try testing.expectEqual(@as(usize, 0), task.home_upper);
    try testing.expectEqual(own_flags, task.flags);

    // Smaller than a task's smallest stack, once its ends are on 16 bytes:
    // not run.
    OnBlock.lower = 0;
    try testing.expectEqual(@as(i32, -1), StackRun(SysBase, &OnBlock.code, null, &OnBlock.block, _task.min_stack_size - 1));
    try testing.expectEqual(@as(i32, -1), StackRun(SysBase, &OnBlock.code, null, @ptrCast(&OnBlock.block[1]), _task.min_stack_size));
    try testing.expectEqual(@as(usize, 0), OnBlock.lower);

    // Its guard written over: a dead-end stack alert as it comes back.
    Probed.number = 0;
    alert_hook.* = Probed.caught;
    defer alert_hook.* = _interrupt.default_alert;
    _ = StackRun(SysBase, &OnBlock.overrun, null, &OnBlock.block, OnBlock.block.len);
    try testing.expectEqual(sdk.exec.AT_DeadEnd | sdk.exec.AN_StackProbe, Probed.number);
    try expectNoLeaks();
}

test "tasks: end hooks run when the task ends, in their order, once; one taken off does not" {
    try setUp();
    defer deinit();
    Ended.order = 0;
    var first: Ended = .{};
    var second: Ended = .{};
    var dropped: Ended = .{};
    var task: Task = .{ .node = .{ .name = "ending", .pri = -1 } };
    _ = AddTask(SysBase, &task, &idleCode, null);
    AddTaskEndHook(SysBase, &task, &first.hook);
    AddTaskEndHook(SysBase, &task, &dropped.hook);
    AddTaskEndHook(SysBase, &task, &second.hook);
    try testing.expectEqual(@as(?*Task, &task), first.hook.task);
    RemTaskEndHook(SysBase, &dropped.hook);
    try testing.expectEqual(@as(?*Task, null), dropped.hook.task);
    // Taking off one that is on no list is nothing.
    RemTaskEndHook(SysBase, &dropped.hook);

    RemTask(SysBase, &task);
    try testing.expectEqual(@as(u32, 1), first.runs);
    try testing.expectEqual(@as(u32, 1), second.runs);
    try testing.expectEqual(@as(u32, 0), dropped.runs);
    try testing.expectEqual(@as(u32, 1), first.at);
    try testing.expectEqual(@as(u32, 2), second.at);
    try testing.expectEqual(@as(?*Task, &task), first.task);
    try testing.expectEqual(@as(?*Task, null), second.hook.task);
    // A hook on a task that never had one put on before: the list is made
    // then; the caller's own task when none is named.
    var own: Ended = .{};
    AddTaskEndHook(SysBase, null, &own.hook);
    try testing.expectEqual(@as(?*Task, SysBase.cpu().this_task), own.hook.task);
    RemTaskEndHook(SysBase, &own.hook);
    try expectNoLeaks();
}

test "tasks: preemption, their code, NT_TASK, time slices, a spinlock held, FindTask and RemTask, switch and launch" {
    // A higher priority task preempts at the next exception exit.
    {
        try setUp();
        defer deinit();
        FakeTaskHardware.install();
        defer FakeTaskHardware.uninstall();

        const boot = SysBase.cpu().this_task;
        try testing.expectEqualStrings("kernel", boot.name());
        try testing.expectEqual(TaskState.run, boot.state);
        try testing.expect(FindTask(SysBase, "idle") != null);

        const same = CreateTask(SysBase, "same", 0, &idleCode, 1024).?;
        try testing.expectEqual(@as(u32, 0), FakeTaskHardware.switches); // equal priority: no preemption
        try testing.expectEqual(boot_ctx, exceptionExit(boot_ctx));

        const high = CreateTask(SysBase, "high", 10, &idleCode, 1024).?;
        try testing.expectEqual(@as(u32, 1), FakeTaskHardware.switches); // switch asked for at once
        try testing.expectEqual(ctx(high), exceptionExit(boot_ctx));
        try testing.expectEqual(high, SysBase.cpu().this_task);
        try testing.expectEqual(TaskState.ready, boot.state);
        try testing.expectEqual(boot_ctx, boot.sp_reg.?);

        // high drops below the others: the first ready one (same, FIFO) runs.
        try testing.expectEqual(@as(i8, 10), SetTaskPri(SysBase, high, -1));
        try testing.expectEqual(ctx(same), exceptionExit(ctx(high)));
        _ = SetTaskPri(SysBase, same, -2);
        try testing.expectEqual(boot_ctx, exceptionExit(ctx(same)));
        try testing.expectEqual(boot, SysBase.cpu().this_task);

        RemTask(SysBase, high);
        RemTask(SysBase, same);
        try testing.expect(FindTask(SysBase, "high") == null);
        try expectNoLeaks();
    }
    // InitialPC and finalPC get SysBase.
    {
        try setUp();
        defer deinit();
        TaskCode.calls = 0;

        var task: Task = .{ .node = .{ .name = "code", .pri = -1 } };
        _ = AddTask(SysBase, &task, &TaskCode.initial, &TaskCode.final);
        _task.runCode(SysBase, &task); // what taskEntry runs on the task's stack
        try testing.expectEqual(@as(u32, 2), TaskCode.calls);
        try testing.expectEqual(@as(u32, 0), TaskCode.initial_at);
        try testing.expectEqual(@as(u32, 1), TaskCode.final_at);
        try testing.expectEqual(SysBase.iface(), TaskCode.initial_sys.?);
        try testing.expectEqual(SysBase.iface(), TaskCode.final_sys.?);

        RemTask(SysBase, &task);
        try expectNoLeaks();
    }
    // AddTask makes a node NT_TASK, but leaves NT_PROCESS.
    {
        try setUp();
        defer deinit();
        var task: Task = .{ .node = .{ .name = "untyped", .pri = -1 } };
        _ = AddTask(SysBase, &task, &idleCode, null);
        try testing.expectEqual(NodeType.task, task.node.type);
        RemTask(SysBase, &task);
        var proc: Task = .{ .node = .{ .type = .process, .name = "process", .pri = -1 } };
        _ = AddTask(SysBase, &proc, &idleCode, null);
        try testing.expectEqual(NodeType.process, proc.node.type);
        RemTask(SysBase, &proc);
        try expectNoLeaks();
    }
    // Equal priorities take turns when the time slice is up.
    {
        try setUp();
        defer deinit();
        FakeTaskHardware.install();
        defer FakeTaskHardware.uninstall();

        const boot = SysBase.cpu().this_task;
        const other = CreateTask(SysBase, "other", 0, &idleCode, 1024).?;
        var tick: u32 = 1;
        while (tick < SysBase.quantum) : (tick += 1) {
            tickQuantum(SysBase);
            try testing.expectEqual(boot_ctx, exceptionExit(boot_ctx));
        }
        tickQuantum(SysBase); // time slice used up
        try testing.expectEqual(ctx(other), exceptionExit(boot_ctx));

        for (0..SysBase.quantum) |_| tickQuantum(SysBase);
        try testing.expectEqual(boot_ctx, exceptionExit(ctx(other)));
        try testing.expectEqual(boot, SysBase.cpu().this_task);

        RemTask(SysBase, other);
        try expectNoLeaks();
    }
    // A spinlock held holds off the switch until ReleaseLock.
    {
        try setUp();
        defer deinit();
        FakeTaskHardware.install();
        defer FakeTaskHardware.uninstall();

        var lock: sdk.exec.Lock = .{};
        InitLock(SysBase, &lock, "held", sdk.exec.LOCKORDER_DRIVER, 0);
        AcquireLock(SysBase, &lock);
        const high = CreateTask(SysBase, "high", 10, &idleCode, 1024).?;
        try testing.expectEqual(@as(u32, 0), FakeTaskHardware.switches);
        try testing.expectEqual(boot_ctx, exceptionExit(boot_ctx)); // held
        ReleaseLock(SysBase, &lock);
        try testing.expectEqual(@as(u32, 1), FakeTaskHardware.switches);
        try testing.expectEqual(ctx(high), exceptionExit(boot_ctx));

        _ = SetTaskPri(SysBase, high, -5);
        try testing.expectEqual(boot_ctx, exceptionExit(ctx(high)));
        RemTask(SysBase, high);
        try expectNoLeaks();
    }
    // FindTask and RemTask.
    {
        try setUp();
        defer deinit();

        const boot = SysBase.cpu().this_task;
        const t = CreateTask(SysBase, "finder", -3, &idleCode, 1024).?;
        try testing.expectEqual(t, FindTask(SysBase, "finder").?);
        try testing.expectEqual(boot, FindTask(SysBase, null).?);
        try testing.expect(FindTask(SysBase, "nope") == null);

        try testing.expectEqual(t, FindTask(SysBase, "finder").?);
        Signal(SysBase, t, SIGBREAKF_CTRL_C);
        try testing.expectEqual(SIGBREAKF_CTRL_C, t.sig_recvd);

        RemTask(SysBase, t);
        try testing.expect(FindTask(SysBase, "finder") == null);
        try expectNoLeaks();
    }
    // Tc_Switch when a task loses the CPU, tc_Launch when it gets it.
    {
        try setUp();
        defer deinit();
        FakeTaskHardware.install();
        defer FakeTaskHardware.uninstall();
        SwitchHooks.reset();

        const boot = SysBase.cpu().this_task;
        boot.switch_code = SwitchHooks.onSwitch;
        boot.launch_code = SwitchHooks.onLaunch;
        boot.flags |= TF_SWITCH | TF_LAUNCH;
        const high = CreateTask(SysBase, "high", 10, &idleCode, 1024).?;
        high.switch_code = SwitchHooks.onSwitch;
        high.launch_code = SwitchHooks.onLaunch;
        high.flags |= TF_LAUNCH; // no TF_SWITCH

        // boot loses the CPU to high: boot's tc_Switch, then high's tc_Launch.
        try testing.expectEqual(ctx(high), exceptionExit(boot_ctx));
        try testing.expectEqual(boot, SwitchHooks.switched.?);
        try testing.expectEqual(high, SwitchHooks.launched.?);
        try testing.expectEqual(@as(u32, 1), SwitchHooks.switches);
        try testing.expectEqual(@as(u32, 1), SwitchHooks.launches);
        try testing.expectEqual(SysBase.iface(), SwitchHooks.sys_base.?);

        // Back to boot: high has no TF_SWITCH, boot's tc_Launch runs.
        _ = SetTaskPri(SysBase, high, -1);
        try testing.expectEqual(boot_ctx, exceptionExit(ctx(high)));
        try testing.expectEqual(@as(u32, 1), SwitchHooks.switches);
        try testing.expectEqual(boot, SwitchHooks.launched.?);
        try testing.expectEqual(@as(u32, 2), SwitchHooks.launches);

        // A task that keeps the CPU calls neither.
        try testing.expectEqual(boot_ctx, exceptionExit(boot_ctx));
        try testing.expectEqual(@as(u32, 2), SwitchHooks.launches);

        // Without the flags the functions aren't called.
        boot.flags &= ~(TF_SWITCH | TF_LAUNCH);
        _ = SetTaskPri(SysBase, high, 10);
        try testing.expectEqual(ctx(high), exceptionExit(boot_ctx));
        try testing.expectEqual(@as(u32, 1), SwitchHooks.switches);
        try testing.expectEqual(@as(u32, 3), SwitchHooks.launches); // high's

        // A task that removes itself is gone: no tc_Switch for it.
        high.flags |= TF_SWITCH;
        RemTask(SysBase, null);
        try testing.expectEqual(boot_ctx, exceptionExit(ctx(high)));
        try testing.expectEqual(@as(u32, 1), SwitchHooks.switches);
        try testing.expectEqual(@as(u32, 3), SwitchHooks.launches);
        try expectNoLeaks();
    }
}

/// initialPC and finalPC for the test below: what they got, and in which
/// order they ran.
const TaskCode = struct {
    var calls: u32 = 0;
    var initial_sys: ?*interface.ExecBase = null;
    var initial_at: u32 = 0;
    var final_sys: ?*interface.ExecBase = null;
    var final_at: u32 = 0;

    fn initial(sys: *interface.ExecBase) callconv(.c) void {
        initial_sys = sys;
        initial_at = calls;
        calls += 1;
    }
    fn final(sys: *interface.ExecBase) callconv(.c) void {
        final_sys = sys;
        final_at = calls;
        calls += 1;
    }
};

test "tasks: SetTaskAffinity - a task pinned to another core is passed over, and runs here once let go" {
    try setUp();
    defer deinit();
    const boot = SysBase.cpu().this_task;
    const task = CreateTask(SysBase, "pinned", -1, &idleCode, 2048).?;

    // On core 1 alone, and core 1 not running: core 0 never takes it,
    // however high it is raised.
    try testing.expectEqual(sdk.exec.ANY_CORE, SetTaskAffinity(SysBase, task, 1));
    _ = SetTaskPri(SysBase, task, 10);
    try testing.expectEqual(boot_ctx, exceptionExit(boot_ctx));
    try testing.expectEqual(boot, SysBase.cpu().this_task);

    // Let go: it outranks the running task, and runs.
    try testing.expectEqual(@as(u32, 1), SetTaskAffinity(SysBase, task, sdk.exec.ANY_CORE));
    try testing.expectEqual(ctx(task), exceptionExit(boot_ctx));
    try testing.expectEqual(task, SysBase.cpu().this_task);

    // Kept to another core by itself: switched out at once, and the boot
    // task - which keeps to core 0 - goes on.
    try testing.expectEqual(sdk.exec.ANY_CORE, SetTaskAffinity(SysBase, null, 1));
    try testing.expectEqual(@as(u32, 1), task.core);
    try testing.expectEqual(boot_ctx, exceptionExit(ctx(task)));
    try testing.expectEqual(boot, SysBase.cpu().this_task);
    try testing.expectEqual(TaskState.ready, task.state);

    RemTask(SysBase, task);
    try expectNoLeaks();
}

test "tasks: ReadCoreTimes - a running core answers, and its times only grow" {
    try setUp();
    defer deinit();
    var first: sdk.exec.CoreTimes = .{};
    try testing.expect(ReadCoreTimes(SysBase, 0, &first));
    _ = exceptionExit(boot_ctx);
    var second: sdk.exec.CoreTimes = .{};
    try testing.expect(ReadCoreTimes(SysBase, 0, &second));
    try testing.expect(second.tasks >= first.tasks);
    try testing.expect(second.idle >= first.idle);
    try testing.expect(second.interrupts >= first.interrupts);
    // One core running: core 1 answers nothing, and its times stay put.
    var untouched: sdk.exec.CoreTimes = .{ .tasks = 7 };
    try testing.expect(!ReadCoreTimes(SysBase, 1, &untouched));
    try testing.expectEqual(@as(u64, 7), untouched.tasks);
}

test "tasks: CoreTask - each running core's task, null past the last" {
    try setUp();
    defer deinit();
    try testing.expectEqual(SysBase.cpu().this_task, CoreTask(SysBase, 0).?);
    try testing.expectEqual(FindTask(SysBase, null).?, CoreTask(SysBase, 0).?);
    try testing.expect(CoreTask(SysBase, 1) == null); // one core running
    try testing.expect(CoreTask(SysBase, 7) == null);
}

test "signals: Signal wakes a waiting task, Wait, SetSignal, AllocSignal" {
    try setUp();
    defer deinit();
    FakeTaskHardware.install();
    defer FakeTaskHardware.uninstall();

    const boot = SysBase.cpu().this_task;
    const waiter = CreateTask(SysBase, "waiter", 5, &idleCode, 1024).?;
    try testing.expectEqual(ctx(waiter), exceptionExit(boot_ctx));

    // The waiter waits for bit 20 (the part of Wait before its switch).
    const sig: u32 = 1 << 20;
    _task.blockCurrent(SysBase, SysBase.cpu().this_task, sig);
    try testing.expectEqual(boot_ctx, exceptionExit(ctx(waiter)));
    try testing.expectEqual(TaskState.wait, waiter.state);

    Signal(SysBase, waiter, 1 << 3); // not waited for: still waiting
    try testing.expectEqual(TaskState.wait, waiter.state);
    const switches = FakeTaskHardware.switches;
    Signal(SysBase, waiter, sig); // wakes it; higher priority: switch
    try testing.expectEqual(TaskState.ready, waiter.state);
    try testing.expectEqual(switches + 1, FakeTaskHardware.switches);
    try testing.expectEqual(ctx(waiter), exceptionExit(boot_ctx));

    // Back in the waiter: Wait finds the signal and returns it.
    try testing.expectEqual(sig, Wait(SysBase, sig | (1 << 21)));
    try testing.expect(SetSignal(SysBase, 0, 0) & sig == 0);
    try testing.expect(SetSignal(SysBase, 0, 1 << 3) & (1 << 3) != 0); // old value, then cleared
    _ = SetSignal(SysBase, 1 << 7, 1 << 7); // set bit 7
    try testing.expect(SetSignal(SysBase, 0, 0) & (1 << 7) != 0);
    _ = SetSignal(SysBase, 0, 0xFFFF_FFFF);

    try testing.expectEqual(@as(i8, 31), AllocSignal(SysBase, -1));
    try testing.expectEqual(@as(i8, 30), AllocSignal(SysBase, -1));
    try testing.expectEqual(@as(i8, -1), AllocSignal(SysBase, 31));
    FreeSignal(SysBase, 31);
    try testing.expectEqual(@as(i8, 31), AllocSignal(SysBase, 31));
    try testing.expectEqual(@as(i8, -1), AllocSignal(SysBase, 4)); // a system signal

    _ = SetTaskPri(SysBase, waiter, -5);
    try testing.expectEqual(boot_ctx, exceptionExit(ctx(waiter)));
    try testing.expectEqual(boot, SysBase.cpu().this_task);
    RemTask(SysBase, waiter);
    try expectNoLeaks();
}

test "ShareWork: the whole job the caller's, as one part, without workers or where it may not wait" {
    try setUp();
    defer deinit();
    const Calls = struct {
        count: u32 = 0,
        part: u32 = 99,
        parts: u32 = 99,

        fn work(data: ?*anyopaque, part: u32, parts: u32) callconv(.c) void {
            const calls: *@This() = @ptrCast(@alignCast(data.?));
            calls.count += 1;
            calls.part = part;
            calls.parts = parts;
        }
    };
    var calls = Calls{};

    // No workers: the host has one core, and no exec task made any.
    try testing.expectEqual(@as(u32, 1), ShareWork(SysBase, &Calls.work, &calls, 4));
    try testing.expectEqual(@as(u32, 1), calls.count);
    try testing.expectEqual(@as(u32, 0), calls.part);
    try testing.expectEqual(@as(u32, 1), calls.parts);

    // With workers, still alone where the caller may not wait for them:
    // before multitasking, inside Disable, in an interrupt, holding a
    // spinlock; and when one part is asked for.
    SysBase.workers.count = 2;
    defer SysBase.workers.count = 0;
    SysBase.multitasking = 0;
    try testing.expectEqual(@as(u32, 1), ShareWork(SysBase, &Calls.work, &calls, 4));
    SysBase.multitasking = 1;
    Disable(SysBase);
    try testing.expectEqual(@as(u32, 1), ShareWork(SysBase, &Calls.work, &calls, 4));
    Enable(SysBase);
    SysBase.cpu().int_depth = 1;
    try testing.expectEqual(@as(u32, 1), ShareWork(SysBase, &Calls.work, &calls, 4));
    SysBase.cpu().int_depth = 0;
    SysBase.cpu().hold_count = 1;
    try testing.expectEqual(@as(u32, 1), ShareWork(SysBase, &Calls.work, &calls, 4));
    SysBase.cpu().hold_count = 0;
    try testing.expectEqual(@as(u32, 1), ShareWork(SysBase, &Calls.work, &calls, 1));
    try testing.expectEqual(@as(u32, 6), calls.count);
    try testing.expectEqual(@as(u32, 1), calls.parts);
}

/// Posted jobs that count how often they ran, and in what order.
const Jobs = struct {
    var order: [8]u8 = @splat(0);
    var ran: usize = 0;
    var then: ?*sdk.exec.WorkJob = null;

    fn note(job: *sdk.exec.WorkJob) callconv(.c) void {
        order[ran] = @truncate(@intFromPtr(job.data));
        ran += 1;
    }

    /// A job that posts another.
    fn postAnother(job: *sdk.exec.WorkJob) callconv(.c) void {
        note(job);
        PostWork(SysBase, then.?);
    }
};

test "PostWork: run at once and replied with one core; with workers queued by the poster's priority, taken in order, and ShareWork does without a busy worker" {
    try setUp();
    defer deinit();
    Jobs.ran = 0;
    const port = CreateMsgPort(SysBase).?;

    // One core - the host - and no workers: the poster runs it, and it is
    // replied before PostWork returns.
    var alone = sdk.exec.WorkJob{ .message = .{ .reply_port = port }, .work = &Jobs.note, .data = @ptrFromInt(1) };
    PostWork(SysBase, &alone);
    try testing.expectEqual(@as(usize, 1), Jobs.ran);
    try testing.expectEqual(@as(?*sdk.exec.Message, &alone.message), GetMsg(SysBase, port));
    try testing.expectEqual(NodeType.replymsg, alone.message.node.type);

    // Two workers, both claimed for a part: posted jobs wait in the queue,
    // the poster's priority first, the order posted among the same.
    const pool = &SysBase.workers;
    _workers.initQueue(SysBase);
    // The pool's own block is the exec task's to allocate; these two are
    // this test's, which is what the pool points at while it runs.
    var two_workers = [_]_workers.Worker{
        .{ .core = 0, .state = .part },
        .{ .core = 1, .state = .part },
    };
    pool.workers_at = &two_workers;
    pool.count = 2;
    defer pool.count = 0;
    const me = FindTask(SysBase, null).?;
    const pri = me.node.pri;
    defer me.node.pri = pri;
    var jobs: [4]sdk.exec.WorkJob = undefined;
    for (&jobs, 0..) |*job, i| job.* = .{ .message = .{ .reply_port = port }, .work = &Jobs.note, .data = @ptrFromInt(10 + i) };
    me.node.pri = 0;
    PostWork(SysBase, &jobs[0]);
    me.node.pri = 5;
    PostWork(SysBase, &jobs[1]);
    PostWork(SysBase, &jobs[2]);
    try testing.expectEqual(@as(usize, 1), Jobs.ran);
    try testing.expectEqual(@as(i8, 5), jobs[2].message.node.pri);

    // A worker claimed for a part takes none; an idle one takes them all.
    const worker = &two_workers[1];
    try testing.expect(_workers.take(SysBase.iface(), pool, worker) == null);
    worker.state = .idle;
    const first = _workers.take(SysBase.iface(), pool, worker).?;
    try testing.expectEqual(&jobs[1], first);
    try testing.expectEqual(_workers.State.jobs, worker.state);

    // While it runs posted jobs, ShareWork does without it: the job alone.
    const Nothing = struct {
        fn work(_: ?*anyopaque, _: u32, _: u32) callconv(.c) void {}
    };
    InitSemaphore(SysBase, &pool.lock);
    two_workers[0].state = .jobs;
    try testing.expectEqual(@as(u32, 1), ShareWork(SysBase, &Nothing.work, null, 4));

    // A job that posts a job: the new one queued behind its equals.
    Jobs.then = &jobs[3];
    first.work = &Jobs.postAnother;
    first.work(first);
    try testing.expectEqual(&jobs[2], _workers.take(SysBase.iface(), pool, worker).?);
    try testing.expectEqual(&jobs[3], _workers.take(SysBase.iface(), pool, worker).?);
    try testing.expectEqual(&jobs[0], _workers.take(SysBase.iface(), pool, worker).?);
    try testing.expect(_workers.take(SysBase.iface(), pool, worker) == null);
    try testing.expectEqual(_workers.State.idle, worker.state);
    try testing.expectEqual(@as(u32, 0), pool.job_lock.state);
    DeleteMsgPort(SysBase, port);
    try expectNoLeaks();
}

/// A job in three parts that counts each part, notes its order and
/// whether a worker did it, and can play a worker that begins its part
/// while part 0 runs.
const Parts = struct {
    var done: [3]u32 = @splat(0);
    var by_worker: [3]bool = @splat(false);
    var order: [3]u32 = @splat(9);
    var count: usize = 0;
    var during: ?*_workers.Worker = null;
    var in_worker = false;

    fn reset() void {
        done = @splat(0);
        by_worker = @splat(false);
        order = @splat(9);
        count = 0;
        during = null;
    }

    fn work(_: ?*anyopaque, part: u32, _: u32) callconv(.c) void {
        done[part] += 1;
        by_worker[part] = in_worker;
        order[count] = part;
        count += 1;
        if (part != 0) return;
        const worker = during orelse return;
        in_worker = true;
        _workers.serve(SysBase.iface(), &SysBase.workers, worker);
        in_worker = false;
    }
};

test "ShareWork: a part no worker has begun by the end of part 0 is the caller's; one begun is its worker's" {
    try setUp();
    defer deinit();
    const pool = &SysBase.workers;
    _workers.initQueue(SysBase);
    InitSemaphore(SysBase, &pool.lock);
    // Two workers of other cores whose tasks never run here - as workers
    // whose cores a task of a higher priority keeps - and the caller's
    // core's, never handed a part.
    const me = FindTask(SysBase, null).?;
    const go: u32 = 1 << 16;
    const first = CreateTask(SysBase, "worker 1", me.node.pri - 1, &idleCode, 2048).?;
    const second = CreateTask(SysBase, "worker 2", me.node.pri - 1, &idleCode, 2048).?;
    var three_workers = [_]_workers.Worker{
        .{ .core = 0 },
        .{ .task = first, .core = 1, .go = go },
        .{ .task = second, .core = 2, .go = go },
    };
    pool.workers_at = &three_workers;
    pool.count = 3;
    defer pool.count = 0;

    // Neither begins: the caller does both parts after its own, in order,
    // and each worker is let go, its signal waiting for it.
    Parts.reset();
    try testing.expectEqual(@as(u32, 3), ShareWork(SysBase, &Parts.work, null, 3));
    try testing.expectEqual([3]u32{ 1, 1, 1 }, Parts.done);
    try testing.expectEqual([3]u32{ 0, 1, 2 }, Parts.order);
    try testing.expectEqual([3]bool{ false, false, false }, Parts.by_worker);
    for (three_workers[1..]) |*worker| {
        try testing.expectEqual(_workers.State.idle, worker.state);
        try testing.expectEqual(@as(u32, 0), worker.handed);
        try testing.expect(worker.task.?.sig_recvd & go != 0);
    }
    try testing.expectEqual(@as(u32, 0), pool.remaining);
    try testing.expect(SetSignal(SysBase, 0, 0) & SIGF_SINGLE == 0);
    // Woken at last, a worker finds nothing handed and does nothing.
    _workers.serve(SysBase.iface(), pool, &three_workers[1]);
    try testing.expectEqual([3]u32{ 1, 1, 1 }, Parts.done);
    try testing.expectEqual(_workers.State.idle, three_workers[1].state);

    // Worker 1 begins its part while part 0 runs: it is its own, counted
    // out by it, and the caller does only worker 2's.
    Parts.reset();
    Parts.during = &three_workers[1];
    try testing.expectEqual(@as(u32, 3), ShareWork(SysBase, &Parts.work, null, 3));
    try testing.expectEqual([3]u32{ 1, 1, 1 }, Parts.done);
    try testing.expectEqual([3]u32{ 0, 1, 2 }, Parts.order);
    try testing.expectEqual([3]bool{ false, true, false }, Parts.by_worker);
    try testing.expectEqual(@as(u32, 0), pool.remaining);
    for (three_workers[1..]) |*worker| try testing.expectEqual(_workers.State.idle, worker.state);
    try testing.expect(SetSignal(SysBase, 0, 0) & SIGF_SINGLE == 0);
    try testing.expectEqual(@as(u32, 0), pool.job_lock.state);

    RemTask(SysBase, first);
    RemTask(SysBase, second);
    try expectNoLeaks();
}

test "waitables: SignalWaitable, ResetWaitable, WaitForAny's answers, a waiter woken, timed out and withdrawn" {
    try setUp();
    defer deinit();
    FakeTaskHardware.install();
    defer FakeTaskHardware.uninstall();
    const _waitable = @import("waitable/_waitable.zig");
    const Waitable = sdk.exec.Waitable;
    const TIMEOUT = sdk.exec.WAIT_TIMEOUT;
    const FOREVER = sdk.exec.WAIT_FOREVER;
    const SINGLE = sdk.exec.tasks.SIGF_SINGLE;

    // Nothing signalled: 0 only looks, and a count out of range answers
    // at once.
    var one: Waitable = .{};
    var two: Waitable = .{};
    const both = [_]*Waitable{ &one, &two };
    try testing.expectEqual(TIMEOUT, WaitForAny(SysBase, &both, 2, 0));
    try testing.expectEqual(TIMEOUT, WaitForAny(SysBase, &both, 0, FOREVER));
    try testing.expectEqual(TIMEOUT, WaitForAny(SysBase, &both, sdk.exec.WAIT_MAX + 1, FOREVER));
    // One signalled before the wait is found at once; of two, the first
    // in the list; it stays signalled until it is reset.
    SignalWaitable(SysBase, &two);
    try testing.expectEqual(@as(i32, 1), WaitForAny(SysBase, &both, 2, FOREVER));
    SignalWaitable(SysBase, &one);
    try testing.expectEqual(@as(i32, 0), WaitForAny(SysBase, &both, 2, FOREVER));
    try testing.expectEqual(@as(i32, 0), WaitForAny(SysBase, &both, 2, 0));
    ResetWaitable(SysBase, &one);
    ResetWaitable(SysBase, &two);
    try testing.expectEqual(TIMEOUT, WaitForAny(SysBase, &both, 2, 0));

    // A task waiting on `one` alone (the part of WaitForAny before its
    // Wait): `two` does not wake it, `one` does.
    const boot = SysBase.cpu().this_task;
    const waiter = CreateTask(SysBase, "waiter", 5, &idleCode, 1024).?;
    try testing.expectEqual(ctx(waiter), exceptionExit(boot_ctx));
    var record = _waitable.Record{ .task = waiter, .waitables = &both, .count = 1, .deadline = 1000 };
    _waitable.enlist(SysBase, &record);
    _task.blockCurrent(SysBase, waiter, SINGLE);
    try testing.expectEqual(boot_ctx, exceptionExit(ctx(waiter)));
    SignalWaitable(SysBase, &two);
    try testing.expectEqual(TaskState.wait, waiter.state);
    SignalWaitable(SysBase, &one);
    try testing.expectEqual(TaskState.ready, waiter.state);
    try testing.expectEqual(ctx(waiter), exceptionExit(boot_ctx));
    try testing.expectEqual(SINGLE, Wait(SysBase, SINGLE));
    ResetWaitable(SysBase, &one);

    // Its time: not yet at 999 microseconds, out at 1000.
    _task.blockCurrent(SysBase, waiter, SINGLE);
    try testing.expectEqual(boot_ctx, exceptionExit(ctx(waiter)));
    _waitable.expire(SysBase, 999);
    try testing.expect(!record.timed_out);
    try testing.expectEqual(TaskState.wait, waiter.state);
    _waitable.expire(SysBase, 1000);
    try testing.expect(record.timed_out);
    try testing.expectEqual(TaskState.ready, waiter.state);
    try testing.expectEqual(ctx(waiter), exceptionExit(boot_ctx));
    _ = Wait(SysBase, SINGLE);

    // Removed while it waits: off the list, which the next signal walks.
    _ = SetTaskPri(SysBase, waiter, -5);
    try testing.expectEqual(boot_ctx, exceptionExit(ctx(waiter)));
    try testing.expectEqual(boot, SysBase.cpu().this_task);
    try testing.expect(SysBase.waiting == &record);
    RemTask(SysBase, waiter);
    try testing.expect(SysBase.waiting == null);
    SignalWaitable(SysBase, &one);
    try expectNoLeaks();
}

test "waitables: the kernel told the soonest time limit as waiters come and go and their time runs out" {
    try setUp();
    defer deinit();
    const _waitable = @import("waitable/_waitable.zig");
    const _time = @import("time/_time.zig");
    const FOREVER = sdk.exec.WAIT_FOREVER;
    const SINGLE = sdk.exec.tasks.SIGF_SINGLE;
    const Told = struct {
        var times: u32 = 0;
        var last: u64 = 0;
        var uptime: u64 = 0;
        fn wake(us: u64) void {
            times += 1;
            last = us;
        }
        fn now() u64 {
            return uptime;
        }
    };
    const clock_before = _time.clock;
    defer _time.clock = clock_before;
    _time.clock.wake = &Told.wake;
    _time.clock.uptimeUs = &Told.now;
    Told.times = 0;
    Told.uptime = 0;
    try testing.expectEqual(FOREVER, SysBase.wake_us);

    // Each sooner limit told as it comes; a later one, or none, is not.
    const boot = SysBase.cpu().this_task;
    var never: sdk.exec.Waitable = .{};
    const list = [_]*sdk.exec.Waitable{&never};
    var first = _waitable.Record{ .task = boot, .waitables = &list, .count = 1, .deadline = 5000 };
    var sooner = _waitable.Record{ .task = boot, .waitables = &list, .count = 1, .deadline = 3000 };
    var unlimited = _waitable.Record{ .task = boot, .waitables = &list, .count = 1, .deadline = FOREVER };
    var between = _waitable.Record{ .task = boot, .waitables = &list, .count = 1, .deadline = 4000 };
    _waitable.enlist(SysBase, &first);
    try testing.expectEqual(@as(u32, 1), Told.times);
    try testing.expectEqual(@as(u64, 5000), Told.last);
    _waitable.enlist(SysBase, &sooner);
    try testing.expectEqual(@as(u32, 2), Told.times);
    try testing.expectEqual(@as(u64, 3000), Told.last);
    _waitable.enlist(SysBase, &unlimited);
    _waitable.enlist(SysBase, &between);
    try testing.expectEqual(@as(u32, 2), Told.times);

    // A waiter gone that was not the soonest changes nothing; the
    // soonest's gone tells the next.
    _waitable.delist(SysBase, &between);
    try testing.expectEqual(@as(u32, 2), Told.times);
    _waitable.delist(SysBase, &sooner);
    try testing.expectEqual(@as(u32, 3), Told.times);
    try testing.expectEqual(@as(u64, 5000), Told.last);
    try testing.expectEqual(@as(u64, 5000), SysBase.wake_us);

    // Before its time nothing runs out, and the limit is told again, for
    // a kernel that sets its timer only for one before its next tick; at
    // its time it runs out, the task is woken, and none is left to tell.
    Told.uptime = 4999;
    expireWaitables(SysBase);
    try testing.expect(!first.timed_out);
    try testing.expectEqual(@as(u32, 4), Told.times);
    try testing.expectEqual(@as(u64, 5000), Told.last);
    Told.uptime = 5000;
    expireWaitables(SysBase);
    try testing.expect(first.timed_out);
    try testing.expect(SetSignal(SysBase, 0, SINGLE) & SINGLE != 0);
    try testing.expectEqual(@as(u32, 5), Told.times);
    try testing.expectEqual(FOREVER, Told.last);
    // With no limit left nothing more is told: not from the tick, not as
    // the rest go.
    Told.uptime = 6000;
    expireWaitables(SysBase);
    _waitable.delist(SysBase, &first);
    _waitable.delist(SysBase, &unlimited);
    try testing.expect(SysBase.waiting == null);
    expireWaitables(SysBase);
    try testing.expectEqual(@as(u32, 5), Told.times);

    // A task removed while it waits takes its limit with it.
    var last = _waitable.Record{ .task = boot, .waitables = &list, .count = 1, .deadline = 7000 };
    _waitable.enlist(SysBase, &last);
    try testing.expectEqual(@as(u64, 7000), Told.last);
    _waitable.withdraw(SysBase, boot);
    try testing.expect(SysBase.waiting == null);
    try testing.expectEqual(@as(u32, 7), Told.times);
    try testing.expectEqual(FOREVER, Told.last);
    try testing.expectEqual(FOREVER, SysBase.wake_us);
    try expectNoLeaks();
}

const FakeExcept = struct {
    var calls: u32 = 0;
    var last_signals: u32 = 0;
    var last_data: ?*anyopaque = null;
    var enable_again: u32 = 0;

    fn code(signals: u32, data: ?*anyopaque) callconv(.c) u32 {
        calls += 1;
        last_signals = signals;
        last_data = data;
        return enable_again;
    }
};

test "task exceptions: SetExcept, raised at the exception exit, after a spinlock, in Wait" {
    try setUp();
    defer deinit();
    FakeTaskHardware.install();
    defer FakeTaskHardware.uninstall();
    FakeExcept.calls = 0;
    FakeExcept.enable_again = 0;

    const boot = SysBase.cpu().this_task;
    const ctrl_d = SIGBREAKF_CTRL_D;
    const ctrl_e = SIGBREAKF_CTRL_E;
    boot.except_code = &FakeExcept.code;
    boot.except_data = @ptrFromInt(0x55);
    try testing.expectEqual(@as(u32, 0), SetExcept(SysBase, ctrl_d | ctrl_e, ctrl_d | ctrl_e));
    try testing.expectEqual(boot_ctx, exceptionExit(boot_ctx)); // nothing pending

    // A signal for the running task: raised at the next exception exit,
    // on top of where the task was.
    Signal(SysBase, boot, ctrl_d);
    try testing.expectEqual(FakeTaskHardware.exception_ctx, exceptionExit(boot_ctx));
    try testing.expectEqual(boot_ctx, FakeTaskHardware.pushed.?);
    try testing.expectEqual(@as(u32, 0), FakeExcept.calls); // runs once resumed
    _task.exceptionBody(SysBase);
    try testing.expectEqual(@as(u32, 1), FakeExcept.calls);
    try testing.expectEqual(ctrl_d, FakeExcept.last_signals);
    try testing.expectEqual(@as(?*anyopaque, @ptrFromInt(0x55)), FakeExcept.last_data);
    try testing.expectEqual(@as(u32, 0), boot.sig_recvd & ctrl_d);
    try testing.expectEqual(ctrl_e, boot.sig_except); // the code enabled nothing again

    // CTRL-D is an ordinary signal now.
    Signal(SysBase, boot, ctrl_d);
    try testing.expectEqual(boot_ctx, exceptionExit(boot_ctx));
    try testing.expectEqual(ctrl_d, SetSignal(SysBase, 0, ctrl_d) & ctrl_d);

    // With a spinlock held it waits for ReleaseLock.
    FakeExcept.enable_again = ctrl_e;
    var lock: sdk.exec.Lock = .{};
    InitLock(SysBase, &lock, "held", sdk.exec.LOCKORDER_DRIVER, 0);
    AcquireLock(SysBase, &lock);
    Signal(SysBase, boot, ctrl_e);
    try testing.expectEqual(boot_ctx, exceptionExit(boot_ctx));
    const switches = FakeTaskHardware.switches;
    ReleaseLock(SysBase, &lock);
    try testing.expectEqual(switches + 1, FakeTaskHardware.switches);
    try testing.expectEqual(FakeTaskHardware.exception_ctx, exceptionExit(boot_ctx));
    _task.exceptionBody(SysBase);
    try testing.expectEqual(@as(u32, 2), FakeExcept.calls);
    try testing.expectEqual(ctrl_e, boot.sig_except); // enabled again by the code

    // Wait runs it itself, then returns what it waited for.
    Signal(SysBase, boot, ctrl_e | SIGF_SINGLE);
    try testing.expectEqual(SIGF_SINGLE, Wait(SysBase, SIGF_SINGLE));
    try testing.expectEqual(@as(u32, 3), FakeExcept.calls);
    try testing.expectEqual(boot_ctx, exceptionExit(boot_ctx));

    // SetExcept with the signal already there raises it at once.
    try testing.expectEqual(ctrl_e, SetExcept(SysBase, 0, ctrl_e));
    Signal(SysBase, boot, ctrl_e);
    try testing.expectEqual(boot_ctx, exceptionExit(boot_ctx));
    _ = SetExcept(SysBase, ctrl_e, ctrl_e);
    try testing.expectEqual(FakeTaskHardware.exception_ctx, exceptionExit(boot_ctx));
    _task.exceptionBody(SysBase);
    try testing.expectEqual(@as(u32, 4), FakeExcept.calls);

    // A waiting task wakes for its exception and gets it when it runs.
    const waiter = CreateTask(SysBase, "waiter", 5, &idleCode, 1024).?;
    try testing.expectEqual(ctx(waiter), exceptionExit(boot_ctx));
    waiter.except_code = &FakeExcept.code;
    _ = SetExcept(SysBase, ctrl_d, ctrl_d);
    _task.blockCurrent(SysBase, SysBase.cpu().this_task, 1 << 20);
    try testing.expectEqual(boot_ctx, exceptionExit(ctx(waiter)));
    Signal(SysBase, waiter, ctrl_d);
    try testing.expectEqual(TaskState.ready, waiter.state);
    try testing.expectEqual(FakeTaskHardware.exception_ctx, exceptionExit(boot_ctx));
    try testing.expectEqual(ctx(waiter), FakeTaskHardware.pushed.?);
    _task.exceptionBody(SysBase);
    try testing.expectEqual(@as(u32, 5), FakeExcept.calls);
    try testing.expectEqual(ctrl_d, FakeExcept.last_signals);

    _ = SetTaskPri(SysBase, waiter, -5);
    try testing.expectEqual(boot_ctx, exceptionExit(ctx(waiter)));
    RemTask(SysBase, waiter);
    try expectNoLeaks();
}

const SoftMsg = struct {
    var port: ?*MsgPort = null;
    var got: u32 = 0;

    fn code(_: ?*anyopaque) callconv(.c) void {
        while (GetMsg(SysBase, port.?)) |_| got += 1;
    }
};

test "messages: PutMsg, GetMsg, ReplyMsg, WaitPort and the port actions" {
    try setUp();
    defer deinit();
    FakeTaskHardware.install();
    defer FakeTaskHardware.uninstall();

    const boot = SysBase.cpu().this_task;
    const port = CreateMsgPort(SysBase).?;
    const reply = CreateMsgPort(SysBase).?;
    try testing.expectEqual(@as(u8, 31), port.sig_bit);
    try testing.expectEqual(@as(u8, 30), reply.sig_bit);
    try testing.expectEqual(@as(?*anyopaque, boot), port.sig_task);
    _ = SetSignal(SysBase, 0, 0xFFFF_FFFF);

    // PA_SIGNAL: queued, and the port's task gets the signal.
    var msg: Message = .{ .reply_port = reply };
    var second: Message = .{};
    PutMsg(SysBase, port, &msg);
    PutMsg(SysBase, port, &second);
    try testing.expectEqual(NodeType.message, msg.node.type);
    try testing.expect(SetSignal(SysBase, 0, 0) & port.sigMask() != 0);
    try testing.expectEqual(&msg, WaitPort(SysBase, port)); // there already: no waiting
    try testing.expectEqual(&msg, GetMsg(SysBase, port).?); // oldest first
    try testing.expectEqual(&second, GetMsg(SysBase, port).?);
    try testing.expect(GetMsg(SysBase, port) == null);

    // ReplyMsg: back to the reply port, or NT_FREEMSG without one.
    ReplyMsg(SysBase, &msg);
    try testing.expectEqual(NodeType.replymsg, msg.node.type);
    try testing.expect(SetSignal(SysBase, 0, 0) & reply.sigMask() != 0);
    try testing.expectEqual(&msg, GetMsg(SysBase, reply).?);
    ReplyMsg(SysBase, &second);
    try testing.expectEqual(NodeType.freemsg, second.node.type);

    // PA_IGNORE: only queued.
    _ = SetSignal(SysBase, 0, 0xFFFF_FFFF);
    port.flags = PA_IGNORE;
    PutMsg(SysBase, port, &msg);
    try testing.expectEqual(@as(u32, 0), SetSignal(SysBase, 0, 0));
    try testing.expectEqual(&msg, GetMsg(SysBase, port).?);

    // PA_SOFTINT: causes the software interrupt, which takes the message.
    var soft: Interrupt = .{ .code = vec(SoftMsg.code) };
    SoftMsg.port = port;
    SoftMsg.got = 0;
    port.flags = PA_SOFTINT;
    port.sig_task = &soft;
    PutMsg(SysBase, port, &msg);
    try testing.expectEqual(NodeType.softint, soft.node.type);
    dispatchSoftInts(SysBase);
    try testing.expectEqual(@as(u32, 1), SoftMsg.got);
    port.flags = PA_SIGNAL;
    port.sig_task = boot;

    // A task waiting on its port wakes for a message.
    const waiter = CreateTask(SysBase, "waiter", 5, &idleCode, 1024).?;
    try testing.expectEqual(ctx(waiter), exceptionExit(boot_ctx));
    const wport = CreateMsgPort(SysBase).?;
    try testing.expectEqual(@as(?*anyopaque, waiter), wport.sig_task);
    _task.blockCurrent(SysBase, SysBase.cpu().this_task, wport.sigMask()); // WaitPort's Wait
    try testing.expectEqual(boot_ctx, exceptionExit(ctx(waiter)));
    PutMsg(SysBase, wport, &msg);
    try testing.expectEqual(TaskState.ready, waiter.state);
    try testing.expectEqual(ctx(waiter), exceptionExit(boot_ctx));
    try testing.expectEqual(&msg, GetMsg(SysBase, wport).?);
    DeleteMsgPort(SysBase, wport); // by its task, which owns the signal
    _ = SetTaskPri(SysBase, waiter, -5);
    try testing.expectEqual(boot_ctx, exceptionExit(ctx(waiter)));
    RemTask(SysBase, waiter);

    DeleteMsgPort(SysBase, reply);
    DeleteMsgPort(SysBase, port);
    try testing.expectEqual(sdk.exec.tasks.system_signals, boot.sig_alloc); // signals freed
    try expectNoLeaks();
}

test "tasks: SetTaskEndMsg - replied once the task is gone, after its memory, one each" {
    try setUp();
    defer deinit();
    const port = CreateMsgPort(SysBase).?;

    // Removed by another task: replied after RemTask has freed it - and two
    // ends are two messages, where two signals would have been one.
    const first = CreateTask(SysBase, "first", -1, &idleCode, 1024).?;
    const second = CreateTask(SysBase, "second", -1, &idleCode, 1024).?;
    var first_ended: Message = .{ .reply_port = port };
    var second_ended: Message = .{ .reply_port = port };
    SetTaskEndMsg(SysBase, first, &first_ended);
    SetTaskEndMsg(SysBase, second, &second_ended);
    try testing.expectEqual(@as(?*Message, &first_ended), first.end_msg);
    RemTask(SysBase, first);
    RemTask(SysBase, second);
    try testing.expectEqual(&first_ended, GetMsg(SysBase, port).?);
    try testing.expectEqual(&second_ended, GetMsg(SysBase, port).?);
    try testing.expectEqual(NodeType.replymsg, first_ended.node.type);

    // Taken back: nothing comes.
    const quiet = CreateTask(SysBase, "quiet", -1, &idleCode, 1024).?;
    var never: Message = .{ .reply_port = port };
    SetTaskEndMsg(SysBase, quiet, &never);
    SetTaskEndMsg(SysBase, quiet, null);
    RemTask(SysBase, quiet);
    try testing.expect(GetMsg(SysBase, port) == null);
    DeleteMsgPort(SysBase, port);
    try expectNoLeaks();
}

test "ports: RemoveMsg takes a given message off a port, and says when it is not there" {
    try setUp();
    defer deinit();

    const port = CreateMsgPort(SysBase).?;
    var first: Message = .{};
    var second: Message = .{};
    var never: Message = .{};
    PutMsg(SysBase, port, &first);
    PutMsg(SysBase, port, &second);
    try testing.expect(RemoveMsg(SysBase, port, &second));
    try testing.expect(!RemoveMsg(SysBase, port, &second));
    try testing.expect(!RemoveMsg(SysBase, port, &never));
    try testing.expectEqual(&first, GetMsg(SysBase, port).?);
    try testing.expect(GetMsg(SysBase, port) == null);
    try testing.expect(!RemoveMsg(SysBase, port, &first));
    DeleteMsgPort(SysBase, port);
    try expectNoLeaks();
}

test "ports: SafePutToPort sends to a port found by name, and to none that has gone" {
    try setUp();
    defer deinit();

    const port = CreateMsgPort(SysBase).?;
    port.node.name = "safe.port";
    AddPort(SysBase, port);
    var first: Message = .{};
    try testing.expect(SafePutToPort(SysBase, &first, "safe.port"));
    try testing.expectEqual(&first, GetMsg(SysBase, port).?);
    try testing.expectEqual(sdk.exec.NodeType.message, first.node.type);
    RemPort(SysBase, port);
    var second: Message = .{};
    try testing.expect(!SafePutToPort(SysBase, &second, "safe.port"));
    try testing.expect(GetMsg(SysBase, port) == null);
    DeleteMsgPort(SysBase, port);
    try expectNoLeaks();
}

test "ports: AddPort, FindPort, RemPort" {
    try setUp();
    defer deinit();

    const port = CreateMsgPort(SysBase).?;
    port.node.name = "test.port";
    AddPort(SysBase, port);
    try testing.expectEqual(port, FindPort(SysBase, "test.port").?);
    try testing.expect(FindPort(SysBase, "other.port") == null);

    try testing.expectEqual(port, FindPort(SysBase, "test.port").?);
    var msg: Message = .{};
    PutMsg(SysBase, port, &msg);
    try testing.expectEqual(&msg, GetMsg(SysBase, port).?);

    RemPort(SysBase, port);
    try testing.expect(FindPort(SysBase, "test.port") == null);
    DeleteMsgPort(SysBase, port);
    try expectNoLeaks();
}

/// `task`'s entry for `sem` in its table of holds: how often, which kind.
fn expectHold(task: *Task, sem: *SignalSemaphore, count: u16, shared: bool) !void {
    return expectHoldIn(&task.holds, sem, count, shared);
}

/// `sem`'s entry in a table of holds: how often, which kind.
fn expectHoldIn(table: []const sdk.exec.SemaphoreHold, sem: *SignalSemaphore, count: u16, shared: bool) !void {
    for (table) |*hold| {
        if (hold.semaphore != sem) continue;
        try testing.expectEqual(count, hold.count);
        try testing.expectEqual(shared, hold.shared);
        return;
    }
    return error.TestExpectedHold;
}

/// How many semaphores `task`'s table names.
fn holdCount(task: *const Task) usize {
    var count: usize = 0;
    for (&task.holds) |*hold| count += @intFromBool(hold.semaphore != null);
    return count;
}

test "semaphores: a task's table stays packed, its entries in use first" {
    try setUp();
    defer deinit();
    const boot = SysBase.cpu().this_task;
    var sems: [4]SignalSemaphore = @splat(.{});
    for (&sems) |*sem| InitSemaphore(SysBase, sem);
    for (&sems) |*sem| ObtainSemaphore(SysBase, sem);

    // The second given back: the last moved into its place, nothing free
    // before an entry in use.
    ReleaseSemaphore(SysBase, &sems[1]);
    try testing.expectEqual(&sems[0], boot.holds[0].semaphore.?);
    try testing.expectEqual(&sems[3], boot.holds[1].semaphore.?);
    try testing.expectEqual(&sems[2], boot.holds[2].semaphore.?);
    try testing.expect(boot.holds[3].semaphore == null);

    // A nested hold found behind the gap that was, and a new one after
    // the last entry in use.
    ObtainSemaphore(SysBase, &sems[2]);
    try expectHold(boot, &sems[2], 2, false);
    ObtainSemaphoreShared(SysBase, &sems[1]);
    try testing.expectEqual(&sems[1], boot.holds[3].semaphore.?);

    // The last entry given back, and then the first.
    ReleaseSemaphore(SysBase, &sems[1]);
    try testing.expect(boot.holds[3].semaphore == null);
    ReleaseSemaphore(SysBase, &sems[0]);
    try testing.expectEqual(&sems[2], boot.holds[0].semaphore.?);
    try testing.expectEqual(&sems[3], boot.holds[1].semaphore.?);
    try testing.expect(boot.holds[2].semaphore == null);

    ReleaseSemaphore(SysBase, &sems[2]);
    ReleaseSemaphore(SysBase, &sems[2]);
    ReleaseSemaphore(SysBase, &sems[3]);
    try testing.expectEqual(@as(usize, 0), holdCount(boot));
    try expectNoLeaks();
}

test "semaphores: each task's table of what it holds, and its end giving them back" {
    try setUp();
    defer deinit();
    FakeTaskHardware.install();
    defer FakeTaskHardware.uninstall();
    const boot = SysBase.cpu().this_task;
    const a = CreateTask(SysBase, "a", -1, &idleCode, 1024).?;
    const b = CreateTask(SysBase, "b", -1, &idleCode, 1024).?;
    var sem: SignalSemaphore = .{};
    var other: SignalSemaphore = .{};
    InitSemaphore(SysBase, &sem);
    InitSemaphore(SysBase, &other);

    // Nested holds in one entry, shared ones marked, gone with the last
    // release.
    ObtainSemaphore(SysBase, &sem);
    try testing.expect(AttemptSemaphore(SysBase, &sem));
    ObtainSemaphoreShared(SysBase, &other);
    try expectHold(boot, &sem, 2, false);
    try expectHold(boot, &other, 1, true);
    ReleaseSemaphore(SysBase, &sem);
    try expectHold(boot, &sem, 1, false);
    ReleaseSemaphore(SysBase, &sem);
    ReleaseSemaphore(SysBase, &other);
    try testing.expectEqual(@as(usize, 0), holdCount(boot));

    // a holds `sem` twice and `other` shared beside this task; b waits
    // for `sem`. a's end hands `sem` to b - a hold in b's table now - and
    // gives back its share of `other`, leaving this task's.
    var ra: SemaphoreRequest = .{ .waiter = a };
    var ra2: SemaphoreRequest = .{ .waiter = a };
    try testing.expect(_locks.enter(SysBase, &sem, &ra));
    try testing.expect(_locks.enter(SysBase, &sem, &ra2));
    ObtainSemaphoreShared(SysBase, &other);
    var ras: SemaphoreRequest = .{ .waiter = a, .shared = true };
    try testing.expect(_locks.enter(SysBase, &other, &ras));
    var rb: SemaphoreRequest = .{ .waiter = b };
    try testing.expect(!_locks.enter(SysBase, &sem, &rb));
    try expectHold(a, &sem, 2, false);
    try expectHold(a, &other, 1, true);
    RemTask(SysBase, a);
    try testing.expectEqual(b, sem.owner.?);
    try testing.expect(rb.granted);
    try expectHold(b, &sem, 1, false);
    try testing.expectEqual(@as(u16, 1), other.nestCount());
    try expectHold(boot, &other, 1, true);
    ReleaseSemaphore(SysBase, &other);
    RemTask(SysBase, b);
    try testing.expectEqual(@as(u32, 0), sem.state);
    try testing.expect(sem.owner == null);
    try testing.expectEqual(@as(u32, 0), other.state);

    // A grant by Procure is a hold too, in the table of Procure's grants,
    // and Vacate gives it back.
    const port = CreateMsgPort(SysBase).?;
    var bid = SemaphoreMessage.init(port, false);
    Procure(SysBase, &sem, &bid);
    try expectHoldIn(&boot.bid_holds, &sem, 1, false);
    try testing.expectEqual(@as(usize, 0), holdCount(boot));
    _ = GetMsg(SysBase, port);
    Vacate(SysBase, &sem, &bid);
    try testing.expect(boot.bid_holds[0].semaphore == null);
    DeleteMsgPort(SysBase, port);

    // Past the table's end a hold is counted as lost; let go, the count
    // goes down again.
    var many: [sdk.exec.max_semaphore_holds + 2]SignalSemaphore = @splat(.{});
    for (&many) |*each| {
        InitSemaphore(SysBase, each);
        ObtainSemaphore(SysBase, each);
    }
    try testing.expectEqual(@as(usize, sdk.exec.max_semaphore_holds), holdCount(boot));
    try testing.expectEqual(@as(u16, 2), boot.holds_lost);
    for (&many) |*each| ReleaseSemaphore(SysBase, each);
    try testing.expectEqual(@as(usize, 0), holdCount(boot));
    try testing.expectEqual(@as(u16, 0), boot.holds_lost);
    try expectNoLeaks();
}

test "semaphores: the state word, without and with the lock" {
    try setUp();
    defer deinit();
    FakeTaskHardware.install();
    defer FakeTaskHardware.uninstall();
    const boot = SysBase.cpu().this_task;
    const a = CreateTask(SysBase, "a", -1, &idleCode, 1024).?;
    const b = CreateTask(SysBase, "b", -1, &idleCode, 1024).?;
    const exclusive = sdk.exec.SEMF_EXCLUSIVE;
    const waiters = sdk.exec.SEMF_WAITERS;
    var sem: SignalSemaphore = .{};
    InitSemaphore(SysBase, &sem);
    try testing.expectEqual(@as(u32, 0), sem.state);

    // Taken and given back with no queue: the word alone, the owner with
    // the exclusive hold of a free one.
    ObtainSemaphore(SysBase, &sem);
    try testing.expectEqual(exclusive | 1, sem.state);
    try testing.expectEqual(boot, sem.owner.?);
    ObtainSemaphoreShared(SysBase, &sem); // the owner's own: nested
    try testing.expectEqual(exclusive | 2, sem.state);
    try testing.expect(_locks.releaseNow(SysBase, &sem));
    try testing.expect(_locks.releaseNow(SysBase, &sem));
    try testing.expectEqual(@as(u32, 0), sem.state);
    try testing.expect(sem.owner == null);
    try testing.expectEqual(@as(usize, 0), holdCount(boot));

    // A release that is not the task's, or of a free one, is not done
    // without the lock: `leave` alerts.
    try testing.expect(!_locks.releaseNow(SysBase, &sem));
    var ra: SemaphoreRequest = .{ .waiter = a };
    try testing.expect(_locks.enter(SysBase, &sem, &ra));
    try testing.expect(!_locks.releaseNow(SysBase, &sem));
    try testing.expect(!AttemptSemaphore(SysBase, &sem));
    try testing.expect(!AttemptSemaphoreShared(SysBase, &sem));

    // Queued behind a: the flag set with the request, and a's last release
    // hands the semaphore to boot in the same change - never 0 between.
    var rboot: SemaphoreRequest = .{ .waiter = boot };
    try testing.expect(!_locks.enter(SysBase, &sem, &rboot));
    try testing.expectEqual(exclusive | waiters | 1, sem.state);
    _locks.leave(SysBase, &sem, a);
    try testing.expect(rboot.granted);
    try testing.expectEqual(exclusive | 1, sem.state);
    try testing.expectEqual(boot, sem.owner.?);
    try expectHold(boot, &sem, 1, false);
    ReleaseSemaphore(SysBase, &sem);
    try testing.expectEqual(@as(u32, 0), sem.state);

    // Shared: counted together, joined while a writer waits, the writer's
    // when the last reader goes.
    ObtainSemaphoreShared(SysBase, &sem);
    var ras: SemaphoreRequest = .{ .waiter = a, .shared = true };
    try testing.expect(_locks.enter(SysBase, &sem, &ras));
    try testing.expectEqual(@as(u32, 2), sem.state);
    var rb: SemaphoreRequest = .{ .waiter = b };
    try testing.expect(!_locks.enter(SysBase, &sem, &rb));
    try testing.expectEqual(waiters | 2, sem.state);
    try testing.expect(AttemptSemaphoreShared(SysBase, &sem)); // a reader still gets in
    try testing.expectEqual(waiters | 3, sem.state);
    try testing.expect(_locks.releaseNow(SysBase, &sem));
    try testing.expect(_locks.releaseNow(SysBase, &sem));
    try testing.expectEqual(waiters | 1, sem.state);
    try testing.expect(!rb.granted);
    _locks.leave(SysBase, &sem, a); // the last reader: b's
    try testing.expect(rb.granted);
    try testing.expectEqual(exclusive | 1, sem.state);
    try testing.expectEqual(b, sem.owner.?);

    // Behind b: a shared waiter and an exclusive one. b's release gives the
    // reader its share and keeps the flag for the writer.
    var ras2: SemaphoreRequest = .{ .waiter = a, .shared = true };
    var rx: SemaphoreRequest = .{ .waiter = boot };
    try testing.expect(!_locks.enter(SysBase, &sem, &ras2));
    try testing.expect(!_locks.enter(SysBase, &sem, &rx));
    _locks.leave(SysBase, &sem, b);
    try testing.expect(ras2.granted and !rx.granted);
    try testing.expectEqual(waiters | 1, sem.state);
    try testing.expect(sem.owner == null);
    _locks.leave(SysBase, &sem, a);
    try testing.expect(rx.granted);
    try testing.expectEqual(exclusive | 1, sem.state);
    ReleaseSemaphore(SysBase, &sem);
    try testing.expectEqual(@as(u32, 0), sem.state);

    // A bid granted, and Vacate'd by another task, in Procure's table only.
    const port = CreateMsgPort(SysBase).?;
    var bid = SemaphoreMessage.init(port, true);
    Procure(SysBase, &sem, &bid);
    _ = GetMsg(SysBase, port);
    try testing.expectEqual(@as(u32, 1), sem.state);
    try expectHoldIn(&boot.bid_holds, &sem, 1, true);
    try testing.expectEqual(@as(usize, 0), holdCount(boot));
    Vacate(SysBase, &sem, &bid);
    try testing.expectEqual(@as(u32, 0), sem.state);
    try testing.expect(boot.bid_holds[0].semaphore == null);
    DeleteMsgPort(SysBase, port);

    RemTask(SysBase, a);
    RemTask(SysBase, b);
    try expectNoLeaks();
}

test "semaphores: a task removed while it waits is taken out of the queue" {
    try setUp();
    defer deinit();
    FakeTaskHardware.install();
    defer FakeTaskHardware.uninstall();
    const a = CreateTask(SysBase, "a", -1, &idleCode, 1024).?;
    const b = CreateTask(SysBase, "b", -1, &idleCode, 1024).?;
    var sem: SignalSemaphore = .{};
    InitSemaphore(SysBase, &sem);
    ObtainSemaphore(SysBase, &sem);

    // Queued as ObtainSemaphore queues it, its request named in the task.
    var ra: SemaphoreRequest = .{ .waiter = a };
    try testing.expect(!_locks.enter(SysBase, &sem, &ra));
    a.waiting = &ra;
    a.waiting_for = &sem;
    RemTask(SysBase, a);
    try testing.expect(sem.wait_queue.isEmpty());
    try testing.expectEqual(sdk.exec.SEMF_EXCLUSIVE | 1, sem.state); // the flag gone with the waiter

    // Granted before it is removed: the grant takes the name off, and the
    // end gives the hold back.
    var rb: SemaphoreRequest = .{ .waiter = b };
    try testing.expect(!_locks.enter(SysBase, &sem, &rb));
    b.waiting = &rb;
    b.waiting_for = &sem;
    ReleaseSemaphore(SysBase, &sem);
    try testing.expect(rb.granted);
    try testing.expect(b.waiting == null and b.waiting_for == null);
    RemTask(SysBase, b);
    try testing.expect(sem.owner == null);
    try testing.expectEqual(@as(u32, 0), sem.state);
    try expectNoLeaks();
}

test "semaphores: exclusive and shared, the list, public ones, Procure and Vacate" {
    // Exclusive, nesting, waiters in order, bad releases.
    {
        try setUp();
        defer deinit();
        FakeTaskHardware.install();
        defer FakeTaskHardware.uninstall();

        const boot = SysBase.cpu().this_task;
        const a = CreateTask(SysBase, "a", -1, &idleCode, 1024).?;
        const b = CreateTask(SysBase, "b", -1, &idleCode, 1024).?;
        var sem: SignalSemaphore = .{};
        InitSemaphore(SysBase, &sem);
        try testing.expectEqual(@as(u32, 0), sem.state);

        ObtainSemaphore(SysBase, &sem); // free: at once
        ObtainSemaphore(SysBase, &sem); // the owner again: nested
        try testing.expect(AttemptSemaphore(SysBase, &sem));
        try testing.expectEqual(boot, sem.owner.?);
        try testing.expectEqual(@as(u16, 3), sem.nestCount());
        ReleaseSemaphore(SysBase, &sem);

        // a, then b ask for it (the part of ObtainSemaphore before its Wait).
        var ra: SemaphoreRequest = .{ .waiter = a };
        var rb: SemaphoreRequest = .{ .waiter = b };
        try testing.expect(!_locks.enter(SysBase, &sem, &ra));
        try testing.expect(!_locks.enter(SysBase, &sem, &rb));
        try testing.expectEqual(sdk.exec.SEMF_EXCLUSIVE | sdk.exec.SEMF_WAITERS | 2, sem.state); // 2 holds, waiters

        ReleaseSemaphore(SysBase, &sem); // still held once
        try testing.expectEqual(boot, sem.owner.?);
        try testing.expectEqual(@as(u32, 0), a.sig_recvd & SIGF_SINGLE);
        ReleaseSemaphore(SysBase, &sem); // straight to a, the first waiter
        try testing.expectEqual(a, sem.owner.?);
        try testing.expectEqual(@as(u16, 1), sem.nestCount());
        try testing.expect(ra.granted);
        try testing.expect(a.sig_recvd & SIGF_SINGLE != 0); // and woken
        try testing.expect(!rb.granted);
        try testing.expect(!AttemptSemaphore(SysBase, &sem));
        _locks.leave(SysBase, &sem, a);
        try testing.expectEqual(b, sem.owner.?);
        _locks.leave(SysBase, &sem, b);
        try testing.expectEqual(@as(u32, 0), sem.state);
        try testing.expect(sem.owner == null);

        // Releasing a free semaphore, or one another task holds, is an alert.
        FakeAlert.install();
        defer FakeAlert.uninstall();
        ReleaseSemaphore(SysBase, &sem);
        try testing.expectEqual(@as(u32, 1), FakeAlert.count);
        try testing.expectEqual(AN_SemCorrupt, FakeAlert.last_num);
        var ra2: SemaphoreRequest = .{ .waiter = a };
        try testing.expect(_locks.enter(SysBase, &sem, &ra2));
        ReleaseSemaphore(SysBase, &sem);
        try testing.expectEqual(@as(u32, 2), FakeAlert.count);
        try testing.expectEqual(a, sem.owner.?); // untouched
        _locks.leave(SysBase, &sem, a);

        RemTask(SysBase, a);
        RemTask(SysBase, b);
        try expectNoLeaks();
    }
    // Shared holders, exclusive waiters, shared hand-over.
    {
        try setUp();
        defer deinit();
        FakeTaskHardware.install();
        defer FakeTaskHardware.uninstall();

        const boot = SysBase.cpu().this_task;
        const a = CreateTask(SysBase, "a", -1, &idleCode, 1024).?;
        const b = CreateTask(SysBase, "b", -1, &idleCode, 1024).?;
        const c = CreateTask(SysBase, "c", -1, &idleCode, 1024).?;
        var sem: SignalSemaphore = .{};
        InitSemaphore(SysBase, &sem);

        ObtainSemaphoreShared(SysBase, &sem);
        try testing.expect(sem.owner == null);
        var ra: SemaphoreRequest = .{ .waiter = a, .shared = true };
        try testing.expect(_locks.enter(SysBase, &sem, &ra)); // shared with boot
        try testing.expect(!AttemptSemaphore(SysBase, &sem)); // not exclusively
        try testing.expect(AttemptSemaphoreShared(SysBase, &sem));
        try testing.expectEqual(@as(u16, 3), sem.nestCount());
        ReleaseSemaphore(SysBase, &sem);

        // An exclusive request waits for every shared holder, and shared
        // requests still get in meanwhile - which is the reader-starves-writer
        // property ObtainSemaphoreShared's contract warns about.
        var rb: SemaphoreRequest = .{ .waiter = b };
        try testing.expect(!_locks.enter(SysBase, &sem, &rb));
        var rc: SemaphoreRequest = .{ .waiter = c, .shared = true };
        try testing.expect(_locks.enter(SysBase, &sem, &rc));
        ReleaseSemaphore(SysBase, &sem);
        _locks.leave(SysBase, &sem, a);
        try testing.expect(!rb.granted);
        _locks.leave(SysBase, &sem, c); // the last shared holder: b gets it
        try testing.expectEqual(b, sem.owner.?);
        try testing.expect(rb.granted);

        // Behind the exclusive owner: all shared waiters get it together, the
        // exclusive waiter between them after they are done.
        var ra2: SemaphoreRequest = .{ .waiter = a, .shared = true };
        var rx: SemaphoreRequest = .{ .waiter = boot };
        var rc2: SemaphoreRequest = .{ .waiter = c, .shared = true };
        try testing.expect(!_locks.enter(SysBase, &sem, &ra2));
        try testing.expect(!_locks.enter(SysBase, &sem, &rx));
        try testing.expect(!_locks.enter(SysBase, &sem, &rc2));
        _locks.leave(SysBase, &sem, b);
        try testing.expect(sem.owner == null);
        try testing.expectEqual(@as(u16, 2), sem.nestCount());
        try testing.expect(ra2.granted and rc2.granted);
        try testing.expect(!rx.granted);
        _locks.leave(SysBase, &sem, a);
        _locks.leave(SysBase, &sem, c);
        try testing.expectEqual(boot, sem.owner.?);
        try testing.expect(rx.granted);

        // The exclusive owner taking it shared just nests.
        ObtainSemaphoreShared(SysBase, &sem);
        try testing.expectEqual(boot, sem.owner.?);
        try testing.expectEqual(@as(u16, 2), sem.nestCount());
        ReleaseSemaphore(SysBase, &sem);
        ReleaseSemaphore(SysBase, &sem);
        try testing.expectEqual(@as(u32, 0), sem.state);

        RemTask(SysBase, a);
        RemTask(SysBase, b);
        RemTask(SysBase, c);
        try expectNoLeaks();
    }
    // ObtainSemaphoreList and public semaphores.
    {
        try setUp();
        defer deinit();
        FakeTaskHardware.install();
        defer FakeTaskHardware.uninstall();

        const boot = SysBase.cpu().this_task;
        const a = CreateTask(SysBase, "a", -1, &idleCode, 1024).?;
        var sems: [3]SignalSemaphore = .{ .{}, .{}, .{} };
        var list: List = .{};
        list.init(.signalsem);
        for (&sems) |*s| {
            InitSemaphore(SysBase, s);
            AddTail(SysBase, &list, &s.link);
        }

        // All free: the whole list at once.
        ObtainSemaphoreList(SysBase, &list);
        for (&sems) |*s| try testing.expectEqual(boot, s.owner.?);
        ReleaseSemaphoreList(SysBase, &list);
        for (&sems) |*s| try testing.expectEqual(@as(u32, 0), s.state);

        // a holds the middle one: the others are taken, that one is queued,
        // and it comes when a releases it.
        var ra: SemaphoreRequest = .{ .waiter = a };
        try testing.expect(_locks.enter(SysBase, &sems[1], &ra));
        // ObtainSemaphoreList's first half: a request queued on every
        // semaphore before any is waited for (locks/obtainsemaphorelist.zig).
        // The waiting half would need task switching the host has not got.
        var queue_it = list.iterator();
        while (queue_it.next()) |node| {
            const sem: *SignalSemaphore = @fieldParentPtr("link", node);
            sem.multiple_link = .{ .waiter = boot };
            _ = _locks.enter(SysBase, sem, &sem.multiple_link);
        }
        try testing.expectEqual(boot, sems[0].owner.?);
        try testing.expectEqual(boot, sems[2].owner.?);
        try testing.expect(!sems[1].multiple_link.granted);
        _locks.leave(SysBase, &sems[1], a);
        try testing.expectEqual(boot, sems[1].owner.?);
        try testing.expect(sems[1].multiple_link.granted);
        ReleaseSemaphoreList(SysBase, &list);

        // Public semaphores.
        var public: SignalSemaphore = .{ .link = .{ .name = "test.sem" } };
        AddSemaphore(SysBase, &public);
        try testing.expectEqual(&public, FindSemaphore(SysBase, "test.sem").?);
        try testing.expectEqual(&public, FindSemaphore(SysBase, "test.sem").?);
        ObtainSemaphoreShared(SysBase, &public);
        try testing.expect(AttemptSemaphoreShared(SysBase, &public));
        ReleaseSemaphore(SysBase, &public);
        ReleaseSemaphore(SysBase, &public);
        try testing.expectEqual(@as(u32, 0), public.state);
        RemSemaphore(SysBase, &public);
        try testing.expect(FindSemaphore(SysBase, "test.sem") == null);

        RemTask(SysBase, a);
        try expectNoLeaks();
    }
    // Procure and Vacate.
    {
        try setUp();
        defer deinit();
        FakeTaskHardware.install();
        defer FakeTaskHardware.uninstall();

        const boot = SysBase.cpu().this_task;
        const b = CreateTask(SysBase, "b", -1, &idleCode, 1024).?;
        var sem: SignalSemaphore = .{};
        InitSemaphore(SysBase, &sem);
        const port = CreateMsgPort(SysBase).?;

        // Free: granted at once, the bid comes back with the semaphore.
        var bid = SemaphoreMessage.init(port, false);
        Procure(SysBase, &sem, &bid);
        try testing.expectEqual(&bid.msg, GetMsg(SysBase, port).?);
        try testing.expectEqual(NodeType.replymsg, bid.msg.node.type);
        try testing.expectEqual(&sem, bid.semaphore.?);
        try testing.expectEqual(boot, sem.owner.?);

        // The owner bidding exclusively again nests: granted at once too.
        // Vacate clears ssm_Semaphore even for a granted bid.
        var again = SemaphoreMessage.init(port, false);
        Procure(SysBase, &sem, &again);
        try testing.expectEqual(&again.msg, GetMsg(SysBase, port).?);
        try testing.expectEqual(@as(u16, 2), sem.nestCount());
        Vacate(SysBase, &sem, &again);
        try testing.expect(again.semaphore == null);
        try testing.expectEqual(@as(u16, 1), sem.nestCount());

        // A shared bid from the exclusive owner is no nesting (as in the ROM):
        // it waits until the exclusive hold is gone. Any non-zero ln_Name
        // means shared.
        var own_shared = SemaphoreMessage.init(port, false);
        own_shared.msg.node.name = @ptrFromInt(2);
        Procure(SysBase, &sem, &own_shared);
        try testing.expect(GetMsg(SysBase, port) == null);
        try testing.expect(own_shared.request.shared);

        // Task a bids shared: it waits behind boot's exclusive hold.
        const a = CreateTask(SysBase, "a", 5, &idleCode, 1024).?;
        try testing.expectEqual(ctx(a), exceptionExit(boot_ctx));
        var shared_bid = SemaphoreMessage.init(port, true);
        Procure(SysBase, &sem, &shared_bid);
        try testing.expect(GetMsg(SysBase, port) == null);
        _ = SetTaskPri(SysBase, a, -1);
        try testing.expectEqual(boot_ctx, exceptionExit(ctx(a)));

        // Then b asks exclusively (the part of ObtainSemaphore before its Wait).
        var rb: SemaphoreRequest = .{ .waiter = b };
        try testing.expect(!_locks.enter(SysBase, &sem, &rb));

        // Vacating boot's exclusive bid hands the semaphore to both shared
        // bids together.
        Vacate(SysBase, &sem, &bid);
        try testing.expect(bid.semaphore == null);
        try testing.expectEqual(&own_shared.msg, GetMsg(SysBase, port).?);
        try testing.expectEqual(&shared_bid.msg, GetMsg(SysBase, port).?);
        try testing.expectEqual(&sem, shared_bid.semaphore.?);
        try testing.expect(sem.owner == null);
        try testing.expectEqual(@as(u16, 2), sem.nestCount());
        Vacate(SysBase, &sem, &own_shared);
        try testing.expectEqual(@as(u16, 1), sem.nestCount());

        // A bid still waiting is withdrawn: back without the semaphore.
        var late = SemaphoreMessage.init(port, false);
        Procure(SysBase, &sem, &late);
        try testing.expect(GetMsg(SysBase, port) == null);
        const queued = sem.state;
        Vacate(SysBase, &sem, &late);
        try testing.expectEqual(&late.msg, GetMsg(SysBase, port).?);
        try testing.expect(late.semaphore == null);
        try testing.expectEqual(queued, sem.state); // b still waits

        // boot vacates a's bid (any task may): b gets it. Vacating it again
        // does nothing.
        Vacate(SysBase, &sem, &shared_bid);
        try testing.expectEqual(b, sem.owner.?);
        try testing.expect(rb.granted);
        Vacate(SysBase, &sem, &shared_bid);
        try testing.expectEqual(b, sem.owner.?);
        _locks.leave(SysBase, &sem, b);
        try testing.expectEqual(@as(u32, 0), sem.state);

        DeleteMsgPort(SysBase, port);
        RemTask(SysBase, a);
        RemTask(SysBase, b);
        try expectNoLeaks();
    }
}

test "memory pools: puddles, the threshold, clearing" {
    // Many small blocks share a puddle, DeletePool frees the lot.
    {
        try setUp();
        defer deinit();

        const before = AvailMem(SysBase, MEMF_ANY);
        const pool = CreatePool(SysBase, MEMF_ANY, 4096, 256).?;
        // Nothing is taken from the system yet beyond the pool itself.
        const empty = AvailMem(SysBase, MEMF_ANY);
        try testing.expect(empty > before - 4096);

        // Forty small nodes, all of them out of one puddle.
        var blocks: [40]*anyopaque = undefined;
        for (&blocks) |*b| b.* = AllocPooled(SysBase, pool, 24).?;
        for (blocks, 0..) |b, i| {
            for (blocks[i + 1 ..]) |other| try testing.expect(b != other);
        }
        const filled = AvailMem(SysBase, MEMF_ANY);
        try testing.expect(empty - filled >= 4096);
        try testing.expect(empty - filled < 8192);

        // A freed block is space the next request can have back.
        FreePooled(SysBase, pool, blocks[10], 24);
        try testing.expectEqual(blocks[10], AllocPooled(SysBase, pool, 24).?);

        // Nothing has to be freed first, and it all comes back - the
        // pool's lock too: no hold is left naming the freed pool.
        DeletePool(SysBase, pool);
        try testing.expectEqual(before, AvailMem(SysBase, MEMF_ANY));
        try testing.expectEqual(@as(usize, 0), holdCount(SysBase.cpu().this_task));

        DeletePool(SysBase, null); // ignored
        try testing.expect(AllocPooled(SysBase, null, 8) == null);
        try expectNoLeaks();
    }
    // The threshold, clearing, and a puddle too small to be one.
    {
        try setUp();
        defer deinit();

        const before = AvailMem(SysBase, MEMF_ANY);
        // A puddle that could not hold its own header is not a puddle.
        try testing.expect(CreatePool(SysBase, MEMF_ANY, 8, 0) == null);
        try testing.expectEqual(before, AvailMem(SysBase, MEMF_ANY));

        const pool = CreatePool(SysBase, MEMF_ANY, 4096, 256).?;
        const empty = AvailMem(SysBase, MEMF_ANY);

        // At or above the threshold the block gets a puddle of its own, which
        // goes straight back to the system when the block is freed.
        const big = AllocPooled(SysBase, pool, 1024).?;
        try testing.expect(AvailMem(SysBase, MEMF_ANY) < empty);
        FreePooled(SysBase, pool, big, 1024);
        try testing.expectEqual(empty, AvailMem(SysBase, MEMF_ANY));

        // Below it the puddle stays with the pool, which is what makes the
        // next request cost nothing.
        const small = AllocPooled(SysBase, pool, 32).?;
        const with_puddle = AvailMem(SysBase, MEMF_ANY);
        FreePooled(SysBase, pool, small, 32);
        try testing.expectEqual(with_puddle, AvailMem(SysBase, MEMF_ANY));
        FreePooled(SysBase, pool, null, 32); // ignored
        FreePooled(SysBase, null, small, 32); // ignored
        DeletePool(SysBase, pool);
        try testing.expectEqual(before, AvailMem(SysBase, MEMF_ANY));

        // MEMF_CLEAR clears every block, not only the first: this one is
        // reused memory that was written to.
        const cleared = CreatePool(SysBase, MEMF_ANY | MEMF_CLEAR, 4096, 0).?;
        const dirty = AllocPooled(SysBase, cleared, 64).?;
        @memset(@as([*]u8, @ptrCast(dirty))[0..64], 0xA5);
        FreePooled(SysBase, cleared, dirty, 64);
        const again: [*]const u8 = @ptrCast(AllocPooled(SysBase, cleared, 64).?);
        for (again[0..64]) |b| try testing.expectEqual(@as(u8, 0), b);
        DeletePool(SysBase, cleared);

        // A pool made and freed again gives back all it took.
        const p = CreatePool(SysBase, MEMF_ANY, 2048, 0).?;
        _ = AllocPooled(SysBase, p, 16).?;
        DeletePool(SysBase, p);
        try testing.expectEqual(before, AvailMem(SysBase, MEMF_ANY));
        try expectNoLeaks();
    }
}

test "AllocVec remembers the size, FreeVec gives it all back" {
    try setUp();
    defer deinit();

    const before = AvailMem(SysBase, MEMF_ANY);
    const v = AllocVec(SysBase, 100, MEMF_CLEAR).?;
    try testing.expectEqual(@as(usize, 0), @intFromPtr(v) % sdk.exec.MEM_BLOCKSIZE);
    const bytes: [*]const u8 = @ptrCast(v);
    for (bytes[0..100]) |b| try testing.expectEqual(@as(u8, 0), b);
    // The size is in the block's MemBlock, below what AllocVec answered,
    // which is what lets FreeVec take only the address.
    const header = sdk.exec.MemBlock.of(v);
    try testing.expectEqual(_memory.alignUp(100, MEM_BLOCKSIZE), header.bytes());
    try testing.expect(header.inUse());
    try testing.expect(AvailMem(SysBase, MEMF_ANY) < before);
    FreeVec(SysBase, v);
    FreeVec(SysBase, null); // ignored
    try testing.expectEqual(before, AvailMem(SysBase, MEMF_ANY));
    try testing.expect(AllocVec(SysBase, 0, MEMF_ANY) == null);

    const w = AllocVec(SysBase, 8, MEMF_ANY).?;
    FreeVec(SysBase, w);
    try testing.expectEqual(before, AvailMem(SysBase, MEMF_ANY));
    try expectNoLeaks();
}

test "exec.Array, the SDK's: grows in AllocVec blocks, keeps its items, gives the block back" {
    try setUp();
    defer deinit();
    const sys = SysBase.iface();

    var numbers: sdk.exec.Array(u32) = .{};
    try testing.expectEqual(@as(usize, 0), numbers.slice().len);
    // Past several doublings, every item where it was put.
    var at: u32 = 0;
    while (at < 100) : (at += 1) try testing.expect(numbers.append(sys, at * 3));
    try testing.expectEqual(@as(u32, 100), numbers.len);
    try testing.expect(numbers.capacity >= 100);
    for (numbers.slice(), 0..) |number, index| try testing.expectEqual(@as(u32, @intCast(index * 3)), number);
    // A slice added at once, after them.
    try testing.expect(numbers.appendSlice(sys, &.{ 7, 8, 9 }));
    try testing.expectEqualSlices(u32, &.{ 297, 7, 8, 9 }, numbers.slice()[99..]);
    // Cleared, the memory stays for the next.
    const kept = numbers.capacity;
    numbers.clear();
    try testing.expectEqual(@as(usize, 0), numbers.slice().len);
    try testing.expectEqual(kept, numbers.capacity);
    numbers.deinit(sys);
    try testing.expectEqual(@as(u32, 0), numbers.capacity);

    // More than there is memory for: refused, the array as it was.
    var bytes: sdk.exec.Array(u8) = .{};
    try testing.expect(bytes.appendSlice(sys, "abc"));
    try testing.expect(!bytes.ensure(sys, 0x0800_0000));
    try testing.expectEqualStrings("abc", bytes.slice());
    bytes.deinit(sys);
    try expectNoLeaks();
}

test "CopyMem, CopyMemQuick and SetMem" {
    try setUp();
    defer deinit();

    var src: [64]u8 align(4) = undefined;
    for (&src, 0..) |*b, i| b.* = @intCast(i + 1);
    var dst: [64]u8 align(4) = @splat(0);

    // Any alignment, any length.
    CopyMem(SysBase, &src[3], &dst[5], 21);
    try testing.expectEqualSlices(u8, src[3..24], dst[5..26]);
    try testing.expectEqual(@as(u8, 0), dst[4]);
    try testing.expectEqual(@as(u8, 0), dst[26]);
    CopyMem(SysBase, &src[0], &dst[0], 0); // nothing
    try testing.expectEqual(@as(u8, 0), dst[0]);

    // Overlapping, both ways.
    var buf: [32]u8 = undefined;
    for (&buf, 0..) |*b, i| b.* = @intCast(i);
    CopyMem(SysBase, &buf[0], &buf[4], 16);
    for (buf[4..20], 0..) |b, i| try testing.expectEqual(@as(u8, @intCast(i)), b);
    for (&buf, 0..) |*b, i| b.* = @intCast(i);
    CopyMem(SysBase, &buf[4], &buf[0], 16);
    for (buf[0..16], 4..) |b, i| try testing.expectEqual(@as(u8, @intCast(i)), b);

    // CopyMemQuick: longwords; unaligned arguments are still copied right.
    @memset(&dst, 0);
    CopyMemQuick(SysBase, &src[0], &dst[8], 32);
    try testing.expectEqualSlices(u8, src[0..32], dst[8..40]);
    try testing.expectEqual(@as(u8, 0), dst[40]);
    CopyMemQuick(SysBase, &src[1], &dst[3], 10);
    try testing.expectEqualSlices(u8, src[1..11], dst[3..13]);

    // SetMem
    @memset(&dst, 0);
    SetMem(SysBase, &dst[2], 0xAB, 7);
    try testing.expectEqual(@as(u8, 0), dst[1]);
    for (dst[2..9]) |b| try testing.expectEqual(@as(u8, 0xAB), b);
    try testing.expectEqual(@as(u8, 0), dst[9]);

    // A copy, a quick copy and a fill, side by side.
    @memset(&dst, 0);
    CopyMem(SysBase, &src, &dst, 5);
    CopyMemQuick(SysBase, &src[8], &dst[8], 8);
    SetMem(SysBase, &dst[20], 7, 3);
    try testing.expectEqualSlices(u8, src[0..5], dst[0..5]);
    try testing.expectEqualSlices(u8, src[8..16], dst[8..16]);
    try testing.expectEqualSlices(u8, &.{ 7, 7, 7 }, dst[20..23]);
}

/// A device with two units that refuses other unit numbers.
const TestDevice = struct {
    var units: [2]Unit = .{ .{}, .{} };
    var closes: u32 = 0;
    /// A device's own error code. Positive, so it cannot be mistaken for
    /// one of the system's IOERR_* values, which are negative.
    const no_such_unit: i32 = 32;

    fn open(dev: *Device, io: *IORequest, unit: u32, flags: u32) callconv(.c) i32 {
        _ = flags;
        if (unit >= units.len) return no_such_unit;
        dev.open_cnt += 1;
        dev.flags &= ~LIBF_DELEXP;
        units[unit].open_cnt += 1;
        io.unit = &units[unit];
        return 0;
    }
    fn close(dev: *Device, io: *IORequest) callconv(.c) ?*anyopaque {
        closes += 1;
        io.unit.?.open_cnt -= 1;
        return testDevClose(dev, io);
    }
    const vectors = [_]*const anyopaque{
        vec(open),
        vec(close),
        vec(exec_base.libExpunge),
        vec(exec_base.libExtFunc),
        vec(testDevBeginIO),
        vec(testDevAbortIO),
    };
};

test "devices: AddDevice, OpenDevice with units, CloseDevice, RemDevice" {
    try setUp();
    defer deinit();
    TestDevice.closes = 0;
    TestDevice.units = .{ .{}, .{} };

    const dev = MakeLibrary(SysBase, &TestDevice.vectors, @sizeOf(Device), null, null).?;
    dev.node.name = "test.device";
    AddDevice(SysBase, dev);
    try testing.expectEqual(NodeType.device, dev.node.type);
    try testing.expect(OpenLibrary(SysBase, "test.device", 0) == null); // not a library

    // Missing device: IOERR_OPENFAIL. A unit the device refuses: the error
    // its Open returned, in io_Error too. io_Device is null either way.
    var io: IORequest = .{};
    try testing.expectEqual(@as(i32, IOERR_OPENFAIL), OpenDevice(SysBase, "nope.device", 0, &io, 0));
    try testing.expect(io.device == null);
    try testing.expectEqual(IOERR_OPENFAIL, io.err);
    try testing.expectEqual(TestDevice.no_such_unit, OpenDevice(SysBase, "test.device", 5, &io, 0));
    try testing.expect(io.device == null);
    try testing.expectEqual(@as(i8, TestDevice.no_such_unit), io.err);
    try testing.expectEqual(@as(u16, 0), dev.open_cnt);

    // Success: io_Device and the unit Open picked; io_Error cleared.
    try testing.expectEqual(@as(i32, 0), OpenDevice(SysBase, "test.device", 1, &io, 0));
    try testing.expectEqual(dev, io.device.?);
    try testing.expectEqual(&TestDevice.units[1], io.unit.?);
    try testing.expectEqual(@as(i8, 0), io.err);
    try testing.expectEqual(@as(u16, 1), dev.open_cnt);
    try testing.expectEqual(@as(u16, 1), TestDevice.units[1].open_cnt);

    // The standard BeginIO knows no commands.
    io.command = CMD_READ;
    io.flags = IOF_QUICK;
    dev.vector(sdk.exec.BeginIOFn, DEV_BEGINIO)(dev, &io);
    try testing.expectEqual(IOERR_NOCMD, io.err);

    // RemDevice while open only marks it; the last CloseDevice expunges.
    try testing.expect(RemDevice(SysBase, dev) == null);
    try testing.expect(dev.flags & LIBF_DELEXP != 0);
    try testing.expect(FindName(SysBase, &SysBase.device_list, "test.device") != null);
    CloseDevice(SysBase, &io);
    try testing.expectEqual(@as(u32, 1), TestDevice.closes);
    try testing.expectEqual(@as(u16, 0), TestDevice.units[1].open_cnt);
    try testing.expect(io.device == null and io.unit == null);
    try testing.expect(FindName(SysBase, &SysBase.device_list, "test.device") == null);
    CloseDevice(SysBase, &io); // closed already: nothing
    try testing.expectEqual(@as(u32, 1), TestDevice.closes);

    // Low memory flushes devices nobody has open, as libraries.
    const idle = MakeLibrary(SysBase, &test_device_vectors, @sizeOf(Device), null, null).?;
    idle.node.name = "idle.device";
    AddDevice(SysBase, idle);
    const data: sdk.exec.MemHandlerData = .{ .request_size = 0, .request_flags = 0, .flags = 0 };
    try testing.expectEqual(sdk.exec.MEM_TRY_AGAIN, _library.flushLibraries(&data, SysBase));
    try testing.expect(FindName(SysBase, &SysBase.device_list, "idle.device") == null);
    try expectNoLeaks();
}

/// A device that does CMD_READ at once (io_Actual = io_Length) and keeps
/// CMD_WRITE on its unit's port to finish later.
const IoTestDevice = struct {
    var unit: Unit = .{};

    fn open(dev: *Device, io: *IORequest, unit_number: u32, flags: u32) callconv(.c) i32 {
        _ = unit_number;
        _ = flags;
        dev.open_cnt += 1;
        io.unit = &unit;
        return 0;
    }
    fn beginIO(dev: *Device, io: *IORequest) callconv(.c) void {
        _ = dev;
        const std_req: *IOStdReq = @fieldParentPtr("req", io);
        switch (io.command) {
            CMD_READ => {
                std_req.actual = std_req.length;
                io.err = 0;
                ReplyIO(SysBase, io);
            },
            CMD_WRITE => {
                io.flags &= ~IOF_QUICK; // not done yet
                PutMsg(SysBase, &unit.msg_port, &io.message);
            },
            sdk.exec.CMD_FLUSH => ReplyIO(SysBase, io), // "done", but io_Error left alone
            else => {
                io.err = IOERR_NOCMD;
                ReplyIO(SysBase, io);
            },
        }
    }
    /// Its AbortIO's error for a request it doesn't have (any more).
    const cannot_abort: i32 = 1;

    /// Takes back a CMD_WRITE still on the unit's port.
    fn abortIO(dev: *Device, io: *IORequest) callconv(.c) i32 {
        _ = dev;
        Disable(SysBase);
        defer Enable(SysBase);
        var it = unit.msg_port.msg_list.iterator();
        while (it.next()) |node| {
            if (node != &io.message.node) continue;
            Remove(SysBase, node);
            io.err = IOERR_ABORTED;
            ReplyIO(SysBase, io);
            return 0;
        }
        return cannot_abort;
    }
    const vectors = [_]*const anyopaque{
        vec(open),
        vec(testDevClose),
        vec(exec_base.libExpunge),
        vec(exec_base.libExtFunc),
        vec(beginIO),
        vec(abortIO),
    };
};

test "device I/O: DoIO, SendIO, WaitIO, ReplyIO" {
    try setUp();
    defer deinit();
    FakeTaskHardware.install();
    defer FakeTaskHardware.uninstall();

    IoTestDevice.unit = .{};
    IoTestDevice.unit.msg_port.flags = PA_IGNORE;
    IoTestDevice.unit.msg_port.msg_list.init(.message);
    const dev = MakeLibrary(SysBase, &IoTestDevice.vectors, @sizeOf(Device), null, null).?;
    dev.node.name = "io.device";
    AddDevice(SysBase, dev);
    const port = CreateMsgPort(SysBase).?;
    var req: IOStdReq = .{ .req = .{ .message = .{ .reply_port = port, .length = @sizeOf(IOStdReq) } } };
    try testing.expectEqual(@as(i32, 0), OpenDevice(SysBase, "io.device", 0, &req.req, 0));

    // DoIO, done inside BeginIO: no reply message, the result is there.
    // As in the ROM, ln_Type is left alone.
    req.req.command = CMD_READ;
    req.length = 12;
    req.req.message.node.type = .replymsg;
    try testing.expectEqual(@as(i32, 0), DoIO(SysBase, &req.req));
    try testing.expectEqual(@as(u64, 12), req.actual);
    try testing.expect(req.req.flags & IOF_QUICK != 0);
    try testing.expectEqual(NodeType.replymsg, req.req.message.node.type);
    try testing.expect(GetMsg(SysBase, port) == null);

    // DoIO returns io_Error, sign-extended.
    req.req.command = 99;
    try testing.expectEqual(@as(i32, IOERR_NOCMD), DoIO(SysBase, &req.req));

    // io_Error starts as IOERR_OPENFAIL: a device that doesn't clear it
    // reports a failure.
    req.req.command = sdk.exec.CMD_FLUSH;
    try testing.expectEqual(@as(i32, IOERR_OPENFAIL), DoIO(SysBase, &req.req));

    // DoIO adds IOF_QUICK and leaves the command's own flags alone.
    req.req.flags = 0x80;
    req.req.command = CMD_READ;
    try testing.expectEqual(@as(i32, 0), DoIO(SysBase, &req.req));
    try testing.expectEqual(@as(u8, 0x80 | IOF_QUICK), req.req.flags);

    // SendIO clears IOF_QUICK alone: even a command the device does at
    // once is replied, and WaitIO takes it off the port; the command's
    // flags stay.
    req.req.command = CMD_READ;
    req.length = 7;
    SendIO(SysBase, &req.req);
    try testing.expectEqual(@as(u8, 0x80), req.req.flags);
    try testing.expectEqual(NodeType.replymsg, req.req.message.node.type);
    try testing.expectEqual(&req.req, CheckIO(SysBase, &req.req).?);
    try testing.expectEqual(@as(i32, 0), WaitIO(SysBase, &req.req));
    try testing.expectEqual(@as(u64, 7), req.actual);
    try testing.expect(GetMsg(SysBase, port) == null);

    // SendIO of one the device finishes later: it waits at the unit.
    _ = SetSignal(SysBase, 0, port.sigMask());
    req.req.command = CMD_WRITE;
    SendIO(SysBase, &req.req);
    try testing.expectEqual(NodeType.message, req.req.message.node.type);
    try testing.expect(CheckIO(SysBase, &req.req) == null); // not done
    try testing.expectEqual(@as(u32, 0), SetSignal(SysBase, 0, 0) & port.sigMask());
    // The device is done: ReplyIO sends it back, and signals the port.
    try testing.expectEqual(&req.req.message, GetMsg(SysBase, &IoTestDevice.unit.msg_port).?);
    req.req.err = 0;
    ReplyIO(SysBase, &req.req);
    try testing.expect(SetSignal(SysBase, 0, 0) & port.sigMask() != 0);
    try testing.expectEqual(&req.req, CheckIO(SysBase, &req.req).?);
    try testing.expectEqual(@as(i32, 0), WaitIO(SysBase, &req.req));
    try testing.expect(GetMsg(SysBase, port) == null);

    // ReplyIO of a request still marked quick replies nothing.
    req.req.flags = IOF_QUICK;
    ReplyIO(SysBase, &req.req);
    try testing.expect(GetMsg(SysBase, port) == null);

    // A read, done at once and then sent and waited for.
    req.req.command = CMD_READ;
    req.length = 3;
    try testing.expectEqual(@as(i32, 0), DoIO(SysBase, &req.req));
    try testing.expectEqual(@as(u64, 3), req.actual);
    SendIO(SysBase, &req.req);
    try testing.expectEqual(&req.req, CheckIO(SysBase, &req.req).?);
    try testing.expectEqual(@as(i32, 0), WaitIO(SysBase, &req.req));
    try testing.expect(GetMsg(SysBase, port) == null);

    // AbortIO: the device takes back a request it still has, which comes
    // back with IOERR_ABORTED. For one it doesn't have: the device's error.
    req.req.command = CMD_WRITE;
    SendIO(SysBase, &req.req);
    try testing.expect(CheckIO(SysBase, &req.req) == null);
    try testing.expectEqual(@as(i32, 0), AbortIO(SysBase, &req.req));
    try testing.expectEqual(&req.req, CheckIO(SysBase, &req.req).?);
    try testing.expectEqual(@as(i32, IOERR_ABORTED), WaitIO(SysBase, &req.req));
    try testing.expect(GetMsg(SysBase, &IoTestDevice.unit.msg_port) == null);
    try testing.expect(GetMsg(SysBase, port) == null);
    try testing.expectEqual(IoTestDevice.cannot_abort, AbortIO(SysBase, &req.req));

    // A request without a reply port: WaitIO can't wait for it.
    var lone: IOStdReq = .{};
    try testing.expectEqual(@as(i32, 0), OpenDevice(SysBase, "io.device", 0, &lone.req, 0));
    lone.req.command = CMD_WRITE;
    SendIO(SysBase, &lone.req);
    try testing.expectEqual(@as(i32, IOERR_NOREPLYPORT), WaitIO(SysBase, &lone.req));
    try testing.expectEqual(&lone.req.message, GetMsg(SysBase, &IoTestDevice.unit.msg_port).?);
    CloseDevice(SysBase, &lone.req);

    CloseDevice(SysBase, &req.req);

    // No device: DoIO and AbortIO return IOERR_OPENFAIL. SendIO sets it and
    // leaves the request marked quick, so WaitIO returns it at once.
    try testing.expectEqual(@as(i32, IOERR_OPENFAIL), DoIO(SysBase, &req.req));
    try testing.expectEqual(@as(i32, IOERR_OPENFAIL), AbortIO(SysBase, &req.req));
    req.req.err = 0;
    SendIO(SysBase, &req.req);
    try testing.expectEqual(IOERR_OPENFAIL, req.req.err);
    try testing.expectEqual(@as(i32, IOERR_OPENFAIL), WaitIO(SysBase, &req.req));
    try testing.expect(GetMsg(SysBase, port) == null);

    _ = RemDevice(SysBase, dev);
    DeleteMsgPort(SysBase, port);
    try expectNoLeaks();
}

test "CreateIORequest, DeleteIORequest" {
    try setUp();
    defer deinit();
    FakeTaskHardware.install();
    defer FakeTaskHardware.uninstall();
    const port = CreateMsgPort(SysBase).?;

    // No port, or a size that can't hold an IORequest or fit mn_Length.
    try testing.expect(CreateIORequest(SysBase, null, @sizeOf(IOStdReq)) == null);
    try testing.expect(CreateIORequest(SysBase, port, @sizeOf(IORequest) - 1) == null);
    try testing.expect(CreateIORequest(SysBase, port, 0x10000) == null);

    // Cleared, "finished" (NT_REPLYMSG), for the port, with its size.
    const io = CreateIORequest(SysBase, port, @sizeOf(IOStdReq)).?;
    try testing.expectEqual(NodeType.replymsg, io.message.node.type);
    try testing.expectEqual(port, io.message.reply_port.?);
    try testing.expectEqual(@as(u16, @sizeOf(IOStdReq)), io.message.length);
    try testing.expect(io.device == null);
    const std_req: *IOStdReq = @fieldParentPtr("req", io);
    try testing.expectEqual(@as(u64, 0), std_req.length);
    try testing.expectEqual(io, CheckIO(SysBase, io).?); // nothing in progress
    DeleteIORequest(SysBase, io);
    DeleteIORequest(SysBase, null);

    // A request exactly the size of an IORequest.
    const via = CreateIORequest(SysBase, port, @sizeOf(IORequest)).?;
    try testing.expectEqual(@as(u16, @sizeOf(IORequest)), via.message.length);
    DeleteIORequest(SysBase, via);

    DeleteMsgPort(SysBase, port);
    try expectNoLeaks();
}

/// A made-up ROM for the resident tests.
const TestRom = struct {
    var plain_inits: u32 = 0;
    var plain_fails = false;
    var device_fails = false;

    fn plainInit(seg_list: ?*anyopaque, sys: *interface.ExecBase) callconv(.c) ?*anyopaque {
        _ = seg_list;
        plain_inits += 1;
        return if (plain_fails) null else sys;
    }
    fn deviceInit(lib: *Library, seg_list: ?*anyopaque, _: *interface.ExecBase) callconv(.c) ?*Library {
        _ = seg_list;
        return if (device_fails) null else lib;
    }
    const device_table = InitTable{
        .data_size = @sizeOf(Device),
        .vectors = &test_device_vectors,
        .vector_count = test_device_vectors.len,
        .init = &deviceInit,
    };
    const library_table = InitTable{
        .data_size = @sizeOf(Library),
        .vectors = &test_vectors,
        .vector_count = test_vectors.len,
    };

    /// ROM tags between other words; two of those look like a match word,
    /// but no match tag points back at them.
    var rom: extern struct {
        junk: [4]u32,
        device: Resident,
        gap: u32,
        library: Resident,
        plain: Resident,
        old_device: Resident,
        tail: [2]u32,
    } = undefined;

    fn build() void {
        rom.junk = .{ 0x1234_5678, RTC_MATCHWORD, 0xDEAD_BEEF, 0 };
        rom.device = .{
            .match_tag = &rom.device,
            .flags = RTF_COLDSTART | RTF_AUTOINIT,
            .version = 2,
            .type = .device,
            .pri = 5,
            .name = "test.device",
            .id_string = "test.device 2.0",
            .init = &device_table,
        };
        rom.gap = RTC_MATCHWORD;
        rom.library = .{
            .match_tag = &rom.library,
            .flags = RTF_AUTOINIT, // no start class: InitResident only
            .version = 1,
            .type = .library,
            .name = "test.library",
            .init = &library_table,
        };
        rom.plain = .{
            .match_tag = &rom.plain,
            .flags = RTF_COLDSTART,
            .version = 1,
            .pri = 10,
            .name = "plain",
            .init = vec(plainInit),
        };
        // An older test.device: the scan keeps version 2.
        rom.old_device = rom.device;
        rom.old_device.match_tag = &rom.old_device;
        rom.old_device.version = 1;
        rom.tail = .{ 0, 0 };
        plain_inits = 0;
        plain_fails = false;
        device_fails = false;
    }
};

test "residents: ROM scan, FindResident, InitCode, InitResident" {
    try setUp();
    defer deinit();

    TestRom.build();
    const start = @intFromPtr(&TestRom.rom);
    try initResidents(SysBase, start, start + @sizeOf(@TypeOf(TestRom.rom)));

    // By priority; of the two test.device tags the newer one counts.
    const table = SysBase.res_modules.?;
    try testing.expectEqual(&TestRom.rom.plain, table[0].?);
    try testing.expectEqual(&TestRom.rom.device, table[1].?);
    try testing.expectEqual(&TestRom.rom.library, table[2].?);
    try testing.expect(table[3] == null);
    try testing.expectEqual(&TestRom.rom.device, FindResident(SysBase, "test.device").?);
    try testing.expect(FindResident(SysBase, "nope") == null);

    // Version 3 and up: none of them.
    try testing.expect(InitCode(SysBase, RTF_COLDSTART, 3) != null);
    try testing.expectEqual(@as(u32, 0), TestRom.plain_inits);

    // A failing resident stops InitCode.
    TestRom.plain_fails = true;
    try testing.expect(InitCode(SysBase, RTF_COLDSTART, 0) == null);
    try testing.expectEqual(@as(u32, 1), TestRom.plain_inits);
    try testing.expect(FindName(SysBase, &SysBase.device_list, "test.device") == null);

    // Cold start: plain runs first, then test.device is made and added.
    // test.library has no start class.
    TestRom.plain_fails = false;
    try testing.expect(InitCode(SysBase, RTF_COLDSTART, 0) != null);
    try testing.expectEqual(@as(u32, 2), TestRom.plain_inits);
    const dev: *Device = @fieldParentPtr("node", FindName(SysBase, &SysBase.device_list, "test.device").?);
    try testing.expectEqual(@as(u16, 2), dev.version);
    try testing.expectEqual(NodeType.device, dev.node.type);
    try testing.expectEqualStrings("test.device 2.0", std.mem.span(dev.id_string.?));
    try testing.expect(OpenLibrary(SysBase, "test.library", 0) == null);

    // InitResident on demand.
    const made = InitResident(SysBase, FindResident(SysBase, "test.library").?, null).?;
    const lib: *Library = @ptrCast(@alignCast(made));
    try testing.expectEqual(lib, OpenLibrary(SysBase, "test.library", 1).?);
    CloseLibrary(SysBase, lib);

    // A wrong match word is refused.
    var bad = TestRom.rom.library;
    bad.match_word = 0;
    try testing.expect(InitResident(SysBase, &bad, null) == null);

    // An RTF_AUTOINIT resident that fails in InitCode: dead-end alert.
    FakeAlert.install();
    defer FakeAlert.uninstall();
    TestRom.device_fails = true;
    try testing.expect(InitCode(SysBase, RTF_COLDSTART | RTF_AUTOINIT, 0) == null);
    try testing.expectEqual(@as(u32, 1), FakeAlert.count);
    try testing.expectEqual(AT_DeadEnd | AG_MakeLib, FakeAlert.last_num);
    try testing.expectEqual(@as(u32, 2), TestRom.plain_inits); // not RTF_AUTOINIT: skipped

    _ = RemDevice(SysBase, dev);
    _ = RemLibrary(SysBase, lib);
    _resident.deinitResidents(SysBase);
    try expectNoLeaks();
}

test "system start: ROM scan, single-task stage; the exec task runs cold start and ends" {
    try setUp();
    defer deinit();
    FakeTaskHardware.install();
    defer FakeTaskHardware.uninstall();

    TestRom.build();
    TestRom.rom.plain.flags = RTF_SINGLETASK;
    const first = SysBase.cpu().this_task;
    const start = @intFromPtr(&TestRom.rom);
    const info: BootInfo = .{ .rom_start = start, .rom_end = start + @sizeOf(@TypeOf(TestRom.rom)) };
    try exec_init.startSystem(SysBase, &info);

    // Single task: plain ran. Task switching stays off; the exec task waits.
    try testing.expectEqual(@as(u32, 1), TestRom.plain_inits);
    try testing.expectEqual(@as(u32, 0), SysBase.multitasking);
    const exec_task = FindTask(SysBase, "exec").?;
    try testing.expectEqual(TaskState.ready, exec_task.state);
    try testing.expectEqual(boot_ctx, exceptionExit(boot_ctx)); // not started
    try testing.expect(FindName(SysBase, &SysBase.device_list, "test.device") == null);

    // Multitasking started: the exec task runs first and starts cold start.
    startMultitasking(SysBase);
    try testing.expectEqual(ctx(exec_task), exceptionExit(boot_ctx));
    exec_init.execTask(SysBase.iface());
    try testing.expect(FindName(SysBase, &SysBase.device_list, "test.device") != null);
    try testing.expectEqual(@as(u32, 1), TestRom.plain_inits); // not cold start

    // It returns and ends (taskEntry's RemTask); the first task goes on.
    RemTask(SysBase, null);
    try testing.expectEqual(boot_ctx, exceptionExit(ctx(exec_task)));
    try testing.expectEqual(first, SysBase.cpu().this_task);
    try testing.expect(FindTask(SysBase, "exec") == null);

    const dev: *Device = @fieldParentPtr("node", FindName(SysBase, &SysBase.device_list, "test.device").?);
    _ = RemDevice(SysBase, dev);
    _resident.deinitResidents(SysBase);
    // The cores' spares multitasking made, and what they keep.
    _spares.stop(SysBase);
    try expectNoLeaks();
}

test "libraries are listed by priority" {
    try setUp();
    defer deinit();
    const low = CreateLibrary(SysBase, &.{ .name = "low.library", .pri = -10, .vectors = &test_vectors }).?;
    const high = CreateLibrary(SysBase, &.{ .name = "high.library", .pri = 10, .vectors = &test_vectors }).?;
    try testing.expectEqual(&high.node, SysBase.lib_list.first().?);
    try testing.expectEqual(&low.node, SysBase.lib_list.last().?);
    _ = RemLibrary(SysBase, low);
    _ = RemLibrary(SysBase, high);
    try expectNoLeaks();
}

/// tc_Switch and tc_Launch for the test below: who ran, how often, and
/// with which SysBase.
const SwitchHooks = struct {
    var switched: ?*Task = null;
    var launched: ?*Task = null;
    var switches: u32 = 0;
    var launches: u32 = 0;
    var sys_base: ?*interface.ExecBase = null;

    fn reset() void {
        switched = null;
        launched = null;
        switches = 0;
        launches = 0;
        sys_base = null;
    }
    fn onSwitch(task: *Task, sys: *interface.ExecBase) callconv(.c) void {
        std.debug.assert(task.sp_reg != null); // called after the save
        switched = task;
        switches += 1;
        sys_base = sys;
    }
    fn onLaunch(task: *Task, sys: *interface.ExecBase) callconv(.c) void {
        launched = task;
        launches += 1;
        sys_base = sys;
    }
};

/// Raw I/O for the test below: what RawPutChar sent, what RawMayGetChar
/// gets.
const TestRawIO = struct {
    var sent: [96]u8 = undefined;
    var sent_len: usize = 0;
    var input: []const u8 = "";
    var inits: u32 = 0;

    fn init() void {
        inits += 1;
    }
    fn put(c: u8) void {
        sent[sent_len] = c;
        sent_len += 1;
    }
    fn get() ?u8 {
        if (input.len == 0) return null;
        defer input = input[1..];
        return input[0];
    }
};

test "RawPutChar, RawMayGetChar and kprintf go to the kernel's raw I/O" {
    try setUp();
    defer deinit();
    raw_io_hardware.* = .{ .init = TestRawIO.init, .put = TestRawIO.put, .get = TestRawIO.get };
    defer raw_io_hardware.* = _rawio.no_raw_io;
    TestRawIO.input = "z";

    const sys = SysBase.iface();
    sys.RawPutChar('\n'); // whatever came before ends its line
    TestRawIO.sent_len = 0;
    sys.RawPutChar('A'); // a line's first character: the time and the writer first
    try testing.expectEqual(@as(i32, 'z'), sys.RawMayGetChar());
    try testing.expectEqual(@as(i32, -1), sys.RawMayGetChar());
    sdk.exec.kprintf(sys, "k%d\n", .{@as(u32, 7)}); // "\n" as "\r\n", no final NUL
    try testing.expectEqualStrings("[   0.000000 kernel] Ak7\r\n", TestRawIO.sent[0..TestRawIO.sent_len]);
    kprintf("\n[%s]", .{"kernel"}); // the kernel's own, without SysBase; a blank line has no prefix
    try testing.expectEqualStrings("[   0.000000 kernel] Ak7\r\n\r\n[   0.000000 kernel] [kernel]", TestRawIO.sent[0..TestRawIO.sent_len]);
    try expectNoLeaks();
}

test "RawPutFmt: each line whole in the log, a line another writer cut closed and taken up again with its own front, a long line in parts with one front, a level's letter once, a mark alone nowhere" {
    try setUp();
    defer deinit();
    const sys = SysBase.iface();
    var buffer: [1024]u8 = undefined;
    kprintf("\n", .{});
    var position = _log.end();

    // A task's line left open, an interrupt's line, the task's rest.
    kprintf("abc", .{});
    SysBase.cpu().int_depth = 1;
    kprintf("from %s\n", .{"int"});
    SysBase.cpu().int_depth = 0;
    const stream = sdk.exec.fmtStream(.{@as(u32, 7)});
    sys.RawPutFmt("def %u\n", &stream);
    var text = buffer[0..sys.ReadLog(&position, &buffer, buffer.len)];
    try testing.expectEqualStrings("[   0.000000 kernel] abc\n[   0.000000 int] from int\n[   0.000000 kernel] def 7\n", text);

    // A line cut by another writer whose rest is its newline alone: done
    // with nothing more.
    kprintf("ghi", .{});
    SysBase.cpu().int_depth = 1;
    kprintf("cut\n", .{});
    SysBase.cpu().int_depth = 0;
    kprintf("\n", .{});
    text = buffer[0..sys.ReadLog(&position, &buffer, buffer.len)];
    try testing.expectEqualStrings("[   0.000000 kernel] ghi\n[   0.000000 int] cut\n", text);

    // Longer than a call holds at once: parts, one front, one letter.
    const long = "x" ** 250;
    klog(sdk.exec.LOG_WARNING, "%s|\n", .{long});
    text = buffer[0..sys.ReadLog(&position, &buffer, buffer.len)];
    try testing.expectEqualStrings("[   0.000000 kernel] W: " ++ long ++ "|\n", text);

    // A mark put alone goes nowhere; the digit after it is a character.
    sys.RawPutChar(sdk.exec.log.LOG_MARK);
    sys.RawPutChar('2');
    sys.RawPutChar('\n');
    text = buffer[0..sys.ReadLog(&position, &buffer, buffer.len)];
    try testing.expectEqualStrings("[   0.000000 kernel] 2\n", text);
    try expectNoLeaks();
}

/// Clocks for the test below: one that runs a millisecond each time it is
/// read, and one that stands still and counts its reads.
const StallClock = struct {
    var now: u64 = 0;
    var reads: u32 = 0;
    fn running() u64 {
        now += 1000;
        return now;
    }
    fn still() u64 {
        reads += 1;
        return 0;
    }
};

test "RawPutFmt: the port's turn taken over from a holder that is not running - after a stall, or at once where it sent last from this core -, given back, and not waited for by a task that holds a spinlock or is in Disable" {
    try setUp();
    defer deinit();
    const sys = SysBase.iface();
    var buffer: [512]u8 = undefined;
    kprintf("\n", .{});
    var position = _log.end();
    const clock_before = _log.clock;
    defer _log.clock = clock_before;

    // A holder on another core that sends nothing: taken over once the
    // port has stood still long enough.
    _log.clock = &StallClock.running;
    _rawio.setStalledHolder(0x5000, 1);
    kprintf("after a stall\n", .{});
    try testing.expectEqual(@as(usize, 0), _rawio.portHolder());
    try testing.expect(StallClock.now > 20_000);
    var text = buffer[0..sys.ReadLog(&position, &buffer, buffer.len)];
    try testing.expect(std.mem.endsWith(u8, text, " kernel] after a stall\n"));

    // One that sent last from this core: taken over at once, the clock
    // that stands still read only to begin with and for the line's front.
    _log.clock = &StallClock.still;
    StallClock.reads = 0;
    _rawio.setStalledHolder(0x5000, 0);
    kprintf("at once\n", .{});
    try testing.expectEqual(@as(usize, 0), _rawio.portHolder());
    try testing.expect(StallClock.reads < 4);

    // A task that holds a spinlock, or is in Disable, waits for nobody:
    // its line goes out at once, and the holder keeps the turn.
    _rawio.setStalledHolder(0x5000, 1);
    SysBase.cpu().hold_count = 1;
    kprintf("holding a lock\n", .{});
    SysBase.cpu().hold_count = 0;
    SysBase.cpu().id_nest_cnt = 0;
    kprintf("in Disable\n", .{});
    SysBase.cpu().id_nest_cnt = -1;
    try testing.expectEqual(@as(usize, 0x5000), _rawio.portHolder());
    try testing.expect(StallClock.reads < 8);
    _rawio.setStalledHolder(0, 0);

    text = buffer[0..sys.ReadLog(&position, &buffer, buffer.len)];
    try testing.expectEqualStrings("[   0.000000 kernel] at once\n[   0.000000 kernel] holding a lock\n[   0.000000 kernel] in Disable\n", text);
    try expectNoLeaks();
}

test "RawIOInit: the raw port is silent until exec's init sets it up" {
    try setUp(); // initExec did RawIOInit, on no hardware
    defer deinit();
    raw_io_hardware.* = .{ .init = TestRawIO.init, .put = TestRawIO.put, .get = TestRawIO.get };
    defer raw_io_hardware.* = _rawio.no_raw_io;
    _rawio.raw_ready = false; // as at boot
    defer _rawio.raw_ready = true;
    TestRawIO.sent_len = 0;
    TestRawIO.inits = 0;
    TestRawIO.input = "q";

    RawPutChar(SysBase, 'x');
    kprintf("lost", .{});
    try testing.expectEqual(@as(i32, -1), RawMayGetChar(SysBase));
    try testing.expectEqual(@as(usize, 0), TestRawIO.sent_len);

    SysBase.iface().RawIOInit();
    try testing.expectEqual(@as(u32, 1), TestRawIO.inits);
    RawPutChar(SysBase, 'y');
    RawPutChar(SysBase, 0); // skipped
    try testing.expectEqual(@as(i32, 'q'), RawMayGetChar(SysBase));
    try testing.expectEqualStrings("y", TestRawIO.sent[0..TestRawIO.sent_len]);
    try expectNoLeaks();
}

/// A resource for the test below: one function, made by InitResident.
const TestResource = struct {
    fn ping(_: *Library) callconv(.c) u32 {
        return 42;
    }
    const vectors = [_]*const anyopaque{vec(ping)};
    const table = InitTable{ .data_size = @sizeOf(Library), .vectors = &vectors, .vector_count = vectors.len, .init = null };
    const tag: Resident = .{ .match_tag = &tag, .flags = RTF_AUTOINIT, .version = 1, .type = .resource, .name = "test.resource", .init = &table };
};

test "resources: AddResource, OpenResource, RemResource; InitResident adds NT_RESOURCE tags" {
    try setUp();
    defer deinit();
    var res: Library = .{ .node = .{ .name = "plain.resource" } };
    AddResource(SysBase, &res);
    try testing.expectEqual(NodeType.resource, res.node.type);
    try testing.expectEqual(@as(?*anyopaque, &res), OpenResource(SysBase, "plain.resource"));
    try testing.expectEqual(@as(?*anyopaque, &res), SysBase.iface().OpenResource("plain.resource"));
    try testing.expect(OpenResource(SysBase, "other.resource") == null);
    RemResource(SysBase, &res);
    try testing.expect(OpenResource(SysBase, "plain.resource") == null);

    const made: *Library = @ptrCast(@alignCast(InitResident(SysBase, &TestResource.tag, null).?));
    try testing.expectEqual(@as(?*anyopaque, made), OpenResource(SysBase, "test.resource"));
    try testing.expectEqual(NodeType.resource, made.node.type);
    // No standard vectors: its first function is in the first slot.
    try testing.expectEqual(@as(u32, 42), made.vector(*const fn (*Library) callconv(.c) u32, lvo(0))(made));
    RemResource(SysBase, made);
    _library.freeLibraryMemory(SysBase, made);
    try expectNoLeaks();
}

/// Records what the cache functions ask of the hardware.
const TestCache = struct {
    const Op = struct { op: u8, addr: usize = 0, size: usize = 0 };
    var ops: [16]Op = undefined;
    var n: usize = 0;

    fn log(op: u8, addr: usize, size: usize) void {
        ops[n] = .{ .op = op, .addr = addr, .size = size };
        n += 1;
    }
    fn writebackAll() void {
        log('W', 0, 0);
    }
    fn invalidateICacheAll() void {
        log('I', 0, 0);
    }
    fn writeback(addr: usize, size: usize) void {
        log('w', addr, size);
    }
    fn writebackLine(addr: usize) void {
        log('l', addr, 0);
    }
    fn invalidate(addr: usize, size: usize) void {
        log('i', addr, size);
    }
    const hardware: CacheHardware = .{
        .writeback_all = writebackAll,
        .invalidate_icache_all = invalidateICacheAll,
        .writeback = writeback,
        .writeback_line = writebackLine,
        .invalidate = invalidate,
    };

    /// The operations since the last call are `want`.
    fn expect(want: []const Op) !void {
        defer n = 0;
        try testing.expectEqual(want.len, n);
        for (want, ops[0..n]) |w, got| try testing.expectEqual(w, got);
    }
};

fn testAddress(addr: usize) *anyopaque {
    return @ptrFromInt(addr);
}

test "caches: CacheClearU, CacheClearE, CachePreDMA, CachePostDMA on the cached ranges" {
    try setUp();
    defer deinit();
    cache_hardware.* = TestCache.hardware;
    defer cache_hardware.* = _cache.no_cache;
    TestCache.n = 0;
    const sys = SysBase.iface();
    const both = sdk.exec.CACRF_ClearI | sdk.exec.CACRF_ClearD;

    sys.CacheClearU();
    try TestCache.expect(&.{ .{ .op = 'W' }, .{ .op = 'I' } });

    // Internal SRAM is not cached.
    sys.CacheClearE(testAddress(0x3FC9_0000), 64, both);
    var len: u32 = 64;
    _ = sys.CachePreDMA(testAddress(0x3FC9_0000), &len, 0);
    sys.CachePostDMA(testAddress(0x3FC9_0000), &len, 0);
    try TestCache.expect(&.{});

    // Whole lines: one range call; the DMA address and length stay.
    len = 0x100;
    try testing.expectEqual(testAddress(0x3C00_1000), sys.CachePreDMA(testAddress(0x3C00_1000), &len, 0));
    try testing.expectEqual(@as(u32, 0x100), len);
    try TestCache.expect(&.{.{ .op = 'w', .addr = 0x3C00_1000, .size = 0x100 }});

    // Lines only partly in the range: on their own, frozen.
    len = 0xC0;
    _ = sys.CachePreDMA(testAddress(0x3C00_1004), &len, 0);
    try TestCache.expect(&.{
        .{ .op = 'l', .addr = 0x3C00_1000 },
        .{ .op = 'l', .addr = 0x3C00_10C0 },
        .{ .op = 'w', .addr = 0x3C00_1040, .size = 0x80 },
    });
    len = 8;
    _ = sys.CachePreDMA(testAddress(0x3C00_1004), &len, 0);
    try TestCache.expect(&.{.{ .op = 'l', .addr = 0x3C00_1000 }});

    // After DMA into memory: invalidated, shared lines written back first
    // with interrupts off; nothing if the device only read.
    const nest = SysBase.cpu().id_nest_cnt;
    len = 0xC0;
    sys.CachePostDMA(testAddress(0x3C00_1004), &len, sdk.exec.DMAF_ReadFromRAM);
    sys.CachePostDMA(testAddress(0x3C00_1004), &len, sdk.exec.DMAF_NoModify);
    try TestCache.expect(&.{});
    sys.CachePostDMA(testAddress(0x3C00_1004), &len, 0);
    try TestCache.expect(&.{
        .{ .op = 'l', .addr = 0x3C00_1000 },
        .{ .op = 'i', .addr = 0x3C00_1000, .size = 0x40 },
        .{ .op = 'l', .addr = 0x3C00_10C0 },
        .{ .op = 'i', .addr = 0x3C00_10C0, .size = 0x40 },
        .{ .op = 'i', .addr = 0x3C00_1040, .size = 0x80 },
    });
    try testing.expectEqual(nest, SysBase.cpu().id_nest_cnt);

    // 4 MB per hardware call; the range ends with the data bus.
    len = 0x60_0000;
    _ = sys.CachePreDMA(testAddress(0x3C00_0000), &len, 0);
    len = 0x40;
    _ = sys.CachePreDMA(testAddress(0x3DFF_FFC0), &len, 0);
    try TestCache.expect(&.{
        .{ .op = 'w', .addr = 0x3C00_0000, .size = 0x40_0000 },
        .{ .op = 'w', .addr = 0x3C40_0000, .size = 0x20_0000 },
        .{ .op = 'w', .addr = 0x3DFF_FFC0, .size = 0x40 },
    });

    // CacheClearE: ClearD writes back and invalidates; ClearI invalidates
    // instruction-bus lines, or the whole ICache for a data-bus range;
    // 0xFFFFFFFF is all addresses.
    sys.CacheClearE(testAddress(0x3C00_2000), 0x40, sdk.exec.CACRF_ClearD);
    sys.CacheClearE(testAddress(0x4200_0010), 8, sdk.exec.CACRF_ClearI);
    sys.CacheClearE(testAddress(0x3C00_2000), 4, sdk.exec.CACRF_ClearI);
    sys.CacheClearE(testAddress(0x3C00_2000), 0xFFFF_FFFF, both);
    try TestCache.expect(&.{
        .{ .op = 'w', .addr = 0x3C00_2000, .size = 0x40 },
        .{ .op = 'i', .addr = 0x3C00_2000, .size = 0x40 },
        .{ .op = 'i', .addr = 0x4200_0000, .size = 0x40 },
        .{ .op = 'I' },
        .{ .op = 'W' },
        .{ .op = 'I' },
    });
}
