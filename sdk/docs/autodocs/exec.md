# exec.library

exec.library's jump table: libraries, lists, task switching and
interrupts, memory, tasks and signals, messages and ports, semaphores,
devices and I/O, and resident modules. New functions only ever go at
the end, so a slot never moves.

Generated from the source by `./zig build autodoc`.

## Index

- [AbortIO](#abortio) - Asks a device to stop a request it is working on.
- [AcquireLock](#acquirelock) - Takes a spinlock, trying again for as long as another core holds it.
- [AddDevice](#adddevice) - Puts a device on the device list, where `OpenDevice` finds it.
- [AddHead](#addhead) - Puts a node at the head of a list.
- [AddIntServer](#addintserver) - Adds a server to an interrupt number's chain.
- [AddLibrary](#addlibrary) - Puts a library on the system library list, where `OpenLibrary` finds it.
- [AddMemHandler](#addmemhandler) - Adds a handler that is asked to free memory when an allocation fails.
- [AddMemList](#addmemlist) - Hands a block of memory to the system, for anyone to allocate from.
- [AddPort](#addport) - Makes a port public, so that anything can find it by name.
- [AddResource](#addresource) - Puts a resource on the resource list, where `OpenResource` finds it.
- [AddSemaphore](#addsemaphore) - Makes a semaphore public, so that anything can find it by name.
- [AddTail](#addtail) - Puts a node at the tail of a list.
- [AddTask](#addtask) - Starts a task the caller has laid out, and makes it ready to run.
- [AddTaskEndHook](#addtaskendhook) - Have a hook run when a task ends.
- [Alert](#alert) - Reports that the system has a problem, and for a dead end stops.
- [AlertAt](#alertat) - Reports a problem found at a place the caller names, with what went wrong in words, and for a dead end stops.
- [AllocMem](#allocmem) - Allocates memory from the system, from the first region that suits.
- [AllocPooled](#allocpooled) - Takes a block of memory from a pool.
- [AllocSignal](#allocsignal) - Takes a signal bit for the calling task's own use.
- [AllocVec](#allocvec) - Allocates memory that remembers how big it is.
- [Allocate](#allocate) - Takes a block from one memory region, with no locking of any kind.
- [AttemptLock](#attemptlock) - Takes a spinlock if it is free, and answers at once if it is not.
- [AttemptSemaphore](#attemptsemaphore) - Takes a semaphore exclusively if that can be done without waiting.
- [AttemptSemaphoreShared](#attemptsemaphoreshared) - Takes a semaphore shared if that can be done without waiting.
- [AvailMem](#availmem) - How much memory of a kind there is.
- [BeginSystemMemory](#beginsystemmemory) - Makes what the calling task allocates the system's, until the matching `EndSystemMemory`.
- [CacheClearE](#cachecleare) - Clears the caches over one range of addresses.
- [CacheClearU](#cacheclearu) - Makes code written through the data bus runnable.
- [CachePostDMA](#cachepostdma) - Finishes with memory a DMA engine has used, so the CPU reads what was written.
- [CachePreDMA](#cachepredma) - Prepares memory for a DMA engine to read or write, and says where that engine should look.
- [Cause](#cause) - Queues a software interrupt, to run when no hardware interrupt is being handled.
- [CheckIO](#checkio) - Asks whether a device is done with a request, without waiting.
- [CloseDevice](#closedevice) - Closes a request's device.
- [CloseLibrary](#closelibrary) - Closes a library opened with `OpenLibrary`, through its Close vector.
- [CodeAddress](#codeaddress) - Says where memory written as data can be executed from.
- [ColdReboot](#coldreboot) - Resets the machine.
- [CopyMem](#copymem) - Copies bytes, whatever their alignment and however they overlap.
- [CopyMemQuick](#copymemquick) - Copies whole words between word-aligned addresses.
- [CoreCount](#corecount) - Tells how many cores the machine runs on.
- [CoreTask](#coretask) - The task core `core` is running now.
- [CreateIORequest](#createiorequest) - Allocates a cleared I/O request for a reply port.
- [CreateLibrary](#createlibrary) - Makes a library from one description and adds it, name and all.
- [CreateMemHeader](#creatememheader) - Lays a MemHeader over a block of memory, without adding it to the system.
- [CreateMsgPort](#createmsgport) - Makes a private port that signals the calling task.
- [CreatePool](#createpool) - Makes a pool to take many small blocks from.
- [CreateTask](#createtask) - Allocates a task with a stack of its own, and starts it.
- [Deallocate](#deallocate) - Gives a block back to the region it came from, merging it with its free neighbours.
- [Debug](#debug) - Stops the machine and gives the console to the ROM debugger.
- [DeleteIORequest](#deleteiorequest) - Frees a request from `CreateIORequest`.
- [DeleteMsgPort](#deletemsgport) - Frees a port from `CreateMsgPort`, and its signal bit.
- [DeletePool](#deletepool) - Frees everything a pool holds, and the pool with it.
- [DetachLibrary](#detachlibrary) - Takes a library or device off exec's list.
- [Disable](#disable) - Masks every interrupt until the matching `Enable`.
- [DoIO](#doio) - Does one I/O request and waits for it to finish.
- [Enable](#enable) - Unmasks interrupts again, and takes any task switch that came due.
- [EndSystemMemory](#endsystemmemory) - Ends a `BeginSystemMemory`.
- [Enqueue](#enqueue) - Puts a node on a list in priority order.
- [FindName](#findname) - Finds the first node of a list with a given name.
- [FindPort](#findport) - Finds a public port by name.
- [FindResident](#findresident) - Finds a resident module by name.
- [FindSemaphore](#findsemaphore) - Finds a public semaphore by name.
- [FindTask](#findtask) - Finds a task by name, or answers the calling task.
- [FindTaskById](#findtaskbyid) - Finds a task by its number.
- [FlushMemory](#flushmemory) - Frees all the memory that can be freed.
- [FreeMem](#freemem) - Gives memory back to the system.
- [FreePooled](#freepooled) - Gives a block from `AllocPooled` back to its pool.
- [FreeSignal](#freesignal) - Gives a signal bit back.
- [FreeVec](#freevec) - Gives back memory from `AllocVec` or `AllocMem`, whose size it knows.
- [GetMsg](#getmsg) - Takes the oldest message off a port, without waiting.
- [GetTaskSpot](#gettaskspot) - Where a task stands: its instruction, its stack pointer and the calls it came through.
- [GetTimeBase](#gettimebase) - Tells how many times a second the machine's counter counts.
- [HoldOtherCores](#holdothercores) - Holds the other cores still until `ReleaseOtherCores`.
- [InitCode](#initcode) - Starts every resident module of a start class, highest priority first.
- [InitLock](#initlock) - Makes a spinlock ready: free, named, with its place in the lock order.
- [InitResident](#initresident) - Starts one resident module.
- [InitSemaphore](#initsemaphore) - Prepares a semaphore for use.
- [Insert](#insert) - Puts a node on a list after a given node.
- [IntVector](#intvector) - Hands back one interrupt number's vector.
- [KillTask](#killtask) - Ends a task from outside it, whatever it is doing.
- [LockCoreTasks](#lockcoretasks) - Core `core`'s tasks, with that core's lock taken.
- [LockExecList](#lockexeclist) - Hands back one of exec's own lists, its lock taken.
- [LogControl](#logcontrol) - Changes one of the system log's settings, or asks what it is.
- [MakeLibrary](#makelibrary) - Builds a library in memory and runs its init routine, without putting it on the library list.
- [MemDebug](#memdebug) - Switches memory debugging, or checks what it guards.
- [NewList](#newlist) - Makes a list empty and ready to use.
- [NewStackRun](#newstackrun) - Runs a function on a stack of its own, and comes back.
- [ObtainSemaphore](#obtainsemaphore) - Takes a semaphore exclusively, waiting until it is free.
- [ObtainSemaphoreList](#obtainsemaphorelist) - Takes every semaphore on a list, exclusively, all or nothing.
- [ObtainSemaphoreShared](#obtainsemaphoreshared) - Takes a semaphore shared, alongside other shared holders.
- [OpenDevice](#opendevice) - Opens a unit of a device, for a request to use.
- [OpenLibrary](#openlibrary) - Opens a library by name at a version, through its own Open vector.
- [OpenResource](#openresource) - Finds a resource by name.
- [PostWork](#postwork) - Runs a job beside the task that posts it, and replies it when done.
- [Procure](#procure) - Bids for a semaphore with a message, instead of waiting for it.
- [PutMsg](#putmsg) - Sends a message to a port, and does whatever that port asks for on arrival.
- [RamLib](#ramlib) - The module loader's base, as `SetRamLib` left it.
- [RawDoFmt](#rawdofmt) - Formats text, handing each character to a function of the caller's.
- [RawIOInit](#rawioinit) - Sets exec's own console up, before anything can be printed.
- [RawMayGetChar](#rawmaygetchar) - Takes a character from exec's own console if one is waiting.
- [RawPutChar](#rawputchar) - Sends one character to exec's own console.
- [RawPutFmt](#rawputfmt) - Formats text as RawDoFmt does and writes it to exec's own console and the system log, each line whole.
- [ReadCoreTimes](#readcoretimes) - Reads how a core has spent its time since it started.
- [ReadLog](#readlog) - Reads the system log from a byte's running number on.
- [ReleaseLock](#releaselock) - Gives a spinlock back.
- [ReleaseOtherCores](#releaseothercores) - Lets go of the cores `HoldOtherCores` held.
- [ReleaseSemaphore](#releasesemaphore) - Gives back one obtain, and hands the semaphore on when it was the last.
- [ReleaseSemaphoreList](#releasesemaphorelist) - Gives back every semaphore on a list.
- [RemDevice](#remdevice) - Asks a device to go away, through its own Expunge vector.
- [RemHead](#remhead) - Takes the first node off a list and answers it.
- [RemIntServer](#remintserver) - Takes a server off an interrupt number's chain.
- [RemLibrary](#remlibrary) - Asks a library to go away, through its own Expunge vector.
- [RemMemHandler](#remmemhandler) - Takes a low-memory handler off the list.
- [RemPort](#remport) - Takes a port off the public list.
- [RemResource](#remresource) - Takes a resource off the resource list.
- [RemSemaphore](#remsemaphore) - Takes a semaphore off the public list.
- [RemTail](#remtail) - Takes the last node off a list and answers it.
- [RemTask](#remtask) - Ends a task, and frees what `CreateTask` allocated for it.
- [RemTaskEndHook](#remtaskendhook) - Take a hook off the task it waits on, so it does not run.
- [Remove](#remove) - Takes a node off whatever list it is on.
- [RemoveMsg](#removemsg) - Takes `msg` off `port` if it is still on it.
- [ReplyIO](#replyio) - For a device: finishes a request and sends it back.
- [ReplyMsg](#replymsg) - Sends a message back to whoever sent it.
- [ResModules](#resmodules) - Hands back the table of resident modules.
- [ResetWaitable](#resetwaitable) - Makes a waitable unsignalled again, for the next time it is waited on.
- [SafePutToPort](#safeputtoport) - Puts a message to the public port of a name, if there is one.
- [SendIO](#sendio) - Starts an I/O request and returns at once.
- [SetExcept](#setexcept) - Chooses which of the calling task's signals raise its exception code.
- [SetFunction](#setfunction) - Replaces one entry of a library's jump table and answers the old one.
- [SetIntVector](#setintvector) - Installs the one handler of an interrupt number.
- [SetLogSignal](#setlogsignal) - Asks for signals when something is added to the system log, or stops them.
- [SetMem](#setmem) - Fills memory with one byte value.
- [SetMemOwner](#setmemowner) - Gives a block to another task, or to the system.
- [SetRamLib](#setramlib) - Tells exec where the module loader's base is.
- [SetSignal](#setsignal) - Reads or changes the calling task's signals without waiting.
- [SetTaskAffinity](#settaskaffinity) - Sets the core a task keeps to.
- [SetTaskEndMsg](#settaskendmsg) - Has `msg` replied to its reply port once `task` is gone.
- [SetTaskPri](#settaskpri) - Changes a task's priority, and reschedules if that changed who should run.
- [SetTrapCode](#settrapcode) - Sets the running task's trap code, which takes its CPU exceptions.
- [ShareWork](#sharework) - Does a job in parts, at once on several cores.
- [Signal](#signal) - Sends signals to a task, waking it if it was waiting for one of them.
- [SignalWaitable](#signalwaitable) - Signals a waitable: it stays signalled until it is reset, and every task waiting on it in WaitForAny is woken.
- [SpinUs](#spinus) - Waits a number of microseconds without giving the CPU away.
- [StackRun](#stackrun) - Runs a function on a stack the caller gives, and comes back.
- [UnlockCoreTasks](#unlockcoretasks) - Gives back the lock `LockCoreTasks` took on core `core`.
- [UnlockExecList](#unlockexeclist) - Gives back the lock `LockExecList` took on list `which`.
- [UptimeUs](#uptimeus) - Tells how long the machine has been up, in microseconds.
- [Vacate](#vacate) - Withdraws a bid, or gives back the semaphore it won.
- [Wait](#wait) - Sleeps until one of a set of signals arrives.
- [WaitForAny](#waitforany) - Waits until one of several waitables is signalled, or a time has gone by.
- [WaitIO](#waitio) - Waits until a device is done with a request, and takes it back.
- [WaitPort](#waitport) - Waits until a port has a message, and answers the first one without taking it.

## AbortIO

Asks a device to stop a request it is working on.

**SYNOPSIS**

```zig
fn AbortIO(_: *ExecBase, io: *IORequest) i32
```

**SINCE**

1.0. LVO -348.

**INPUTS**

- `io` - a request from `SendIO`.

**RESULT**

0 if the device took the request back, or its own error if it could not.
`IOERR_OPENFAIL` if the device is not open.

**BEHAVIOR**

It **asks**. A device that can abort replies the request with
`IOERR_ABORTED`; one that cannot - a transfer already under way in
hardware - answers an error and the request finishes normally.

Either way **the request must still be collected with `WaitIO`**: this
does not take it back, it only asks for it to end sooner. That is the
step most easily forgotten, and skipping it leaves a request outstanding
on a port whose owner has moved on.

**CONTEXT**

- Waits: no.
- Interrupts: no; the device's AbortIO may do anything.
- Locks: no spinlock may be held: the device's AbortIO takes what it needs.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands here. `WaitIO` is what gives the request back.

**BUGS**

None known.

**SEE ALSO**

`SendIO`, `WaitIO`, `CloseDevice`

**EXAMPLES**

```zig
_ = sys.AbortIO(@ptrCast(io));
_ = sys.WaitIO(@ptrCast(io)); // still owed
```

## AcquireLock

Takes a spinlock, trying again for as long as another core holds it.

**SYNOPSIS**

```zig
fn AcquireLock(base: *ExecBase, lock: *Lock) void
```

**SINCE**

1.3. LVO -496.

**INPUTS**

- `lock` - a lock made with `InitLock`.

**RESULT**

Nothing: the lock is the caller's when it returns.

**BEHAVIOR**

Task switching on this core stops first - on this core only: the other
core goes on - and a `LOCKF_INTERRUPT` lock is taken inside `Disable`
as well, which masks this core's interrupts and holds off the other
core's; both last until `ReleaseLock`. Then the lock is taken, or
tried again once it is seen free: a core waiting for it reads it, and
only a lock that reads free is tried (since exec 1.52) - a try takes
the lock's cache line from the core that holds it, and many cores
trying at once made each hand-over slow. A lock this very core holds
already - taken by the code an interrupt interrupted, or by a task
that waited while holding it - would never come free: that is a dead
end (`AN_LockDeadlock`), not a spin.

The lock rules are checked as it is taken: in an interrupt only a
`LOCKF_INTERRUPT` lock, and only after every lock the core holds in
the lock order. A broken rule is a recoverable alert naming the locks
(`AN_LockRule`), and the lock is taken all the same.

**CONTEXT**

- Waits: never - it spins, and only while another core holds the lock.
- Interrupts: a `LOCKF_INTERRUPT` lock only.
- Locks: takes `lock`. Every lock the core holds must come before it in the
  lock order.
- Process: a Task will do.

**OWNERSHIP**

The lock is the caller's until `ReleaseLock`. It is held for a few
hundred cycles at most, and nothing that may wait is called meanwhile:
no `Wait`, `DoIO`, `ObtainSemaphore`, no file - nor `AllocMem`, whose
low-memory handlers expunge libraries.

**NOTES**

A plain lock free to take costs a compare-and-set in one stretch with
the core's interrupts masked; a `LOCKF_INTERRUPT` lock a `Disable` as
well.

**BUGS**

None known.

**SEE ALSO**

`InitLock`, `AttemptLock`, `ReleaseLock`, `Disable`

**EXAMPLES**

```zig
sys.AcquireLock(&unit.lock);
unit.queue_head = next;
sys.ReleaseLock(&unit.lock);
```

## AddDevice

Puts a device on the device list, where `OpenDevice` finds it.

**SYNOPSIS**

```zig
fn AddDevice(base: *ExecBase, dev: *Device) void
```

**SINCE**

1.0. LVO -312.

**INPUTS**

- `dev` - a built device, with its name, version and priority set.

**RESULT**

Nothing.

**BEHAVIOR**

As `AddLibrary`, on the device list instead: the node's type becomes a
device, it is enqueued by priority, and its jump table is summed.

The two lists are separate, so a name may be on both - a library and a
device of the same name are two different things and neither hides the
other.

**CONTEXT**

- Waits: no.
- Interrupts: no. It takes exec's library list, a semaphore.
- Locks: takes exec's library list, a semaphore; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The system holds the pointer until the device
expunges.

**NOTES**

The jump table is marked changed and summed before the device goes on
the list, so a device that asked for a checksum has one from the first
moment anyone can open it.

**BUGS**

None known.

**SEE ALSO**

`RemDevice`, `OpenDevice`, `AddLibrary`

**EXAMPLES**

```zig
sys.AddDevice(dev);
```

## AddHead

Puts a node at the head of a list.

**SYNOPSIS**

```zig
fn AddHead(base: *ExecBase, list: *List, node: *Node) void
```

**SINCE**

1.0. LVO -64.

**INPUTS**

- `list` - the list to add to.
- `node` - the node to add. Not already on a list.

**RESULT**

Nothing.

**BEHAVIOR**

`Insert` with no predecessor. The node's priority is not looked at, so a
list kept in priority order must be added to with `Enqueue` instead.

**CONTEXT**

- Waits: no.
- Interrupts: safe in itself; the caller's locking is what decides.
- Locks: none taken here; the caller holds whatever guards the list.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The list now holds the node.

**BUGS**

None known.

**SEE ALSO**

`AddTail`, `RemHead`, `Insert`

**EXAMPLES**

```zig
sys.AddHead(&list, &node);
```

## AddIntServer

Adds a server to an interrupt number's chain.

**SYNOPSIS**

```zig
fn AddIntServer(base: *ExecBase, int_number: u32,
    interrupt: *Interrupt) void
```

**SINCE**

1.0. LVO -132.

**INPUTS**

- `int_number` - a source from `sdk.hardware.intbits`.
- `interrupt` - an `Interrupt` whose `code` is an `IntServerFn` and
  whose `pri` decides its place in the chain.

**RESULT**

Nothing.

**BEHAVIOR**

Servers are kept in priority order and run in that order when the number
fires, **until one answers non-zero**, which means "this was mine and it
is dealt with" and ends the chain. A server that did not cause the
interrupt must answer 0 and let the next one look.

That is also why a server's source may share a CPU line: every chain on
the line runs, and each server decides for itself whether its hardware
raised it. A server that answers non-zero without checking will swallow
another peripheral's interrupt.

**CONTEXT**

- Waits: no. **The server itself must not wait**, allocate, or call
  anything that reaches a handler process.
- Interrupts: safe. It takes Disable.
- Locks: takes Disable, which guards the chains.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The `Interrupt` stays the caller's and must
outlive its place on the chain.

**NOTES**

Work that cannot be done in an interrupt is passed on from one: `Signal`
a task, or `Cause` a software interrupt, and do it there.

**BUGS**

None known.

**SEE ALSO**

`RemIntServer`, `SetIntVector`, `Cause`, `Signal`

**EXAMPLES**

```zig
var server: exec.Interrupt = .{
    .node = .{ .pri = 0, .name = "my device" },
    .code = @ptrCast(&myServer),
    .data = self,
};
sys.AddIntServer(intbits.INTB_GPIO, &server);
```

## AddLibrary

Puts a library on the system library list, where `OpenLibrary` finds it.

**SYNOPSIS**

```zig
fn AddLibrary(base: *ExecBase, lib: *Library) void
```

**SINCE**

1.0. LVO -24.

**INPUTS**

- `lib` - a built library, from `MakeLibrary` or laid out by hand. Its
  `node.name`, `version` and `node.pri` are read here and must already
  be set.

**RESULT**

Nothing.

**BEHAVIOR**

The node's type becomes `.library` and it is enqueued by priority, so a
higher-priority library of the same name is the one `OpenLibrary`
finds. The jump table's checksum is taken now, since adding the library
is the last legitimate change before anyone can call it.

**CONTEXT**

- Waits: no.
- Interrupts: no. It takes exec's library list, a semaphore.
- Locks: takes exec's library list, a semaphore; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The system now holds the pointer, and the library
must stay where it is until it expunges.

**NOTES**

A device goes on the device list instead, with `AddDevice`; the two
lists are separate and a name may appear on both.

The jump table is marked changed and summed before the library goes on
the list, so a library that asked for a checksum has one from the first
moment anyone can open it.

**BUGS**

None known.

**SEE ALSO**

`MakeLibrary`, `RemLibrary`, `CreateLibrary`, `AddDevice`

**EXAMPLES**

```zig
lib.node.name = "my.library";
lib.version = 1;
sys.AddLibrary(lib);
```

## AddMemHandler

Adds a handler that is asked to free memory when an allocation fails.

**SYNOPSIS**

```zig
fn AddMemHandler(base: *ExecBase, handler: *Interrupt) void
```

**SINCE**

1.0. LVO -120.

**INPUTS**

- `handler` - an `Interrupt` whose `code` is a `MemHandlerFn` and whose
  `pri` decides when it is asked. It is called with a `MemHandlerData`
  saying how much was wanted and with what requirements, and answers
  `MEM_DID_NOTHING`, `MEM_TRY_AGAIN` or `MEM_ALL_DONE`.

**RESULT**

Nothing.

**BEHAVIOR**

Handlers are enqueued by priority and asked highest first, and the
allocation is retried after each one that did something.
`MEM_TRY_AGAIN` asks the same handler again with `MEMHF_RECYCLE` set, so
one that frees a little at a time can be driven until the allocation
succeeds - which is how exec's own expunges one library per call rather
than emptying the machine on the first failed allocation.
`FlushMemory` asks too, with `MEMHF_FLUSH` set and no allocation
waiting: a handler that sees it may free all it can in one call.

**CONTEXT**

- Waits: for the memory handlers' semaphore while another task runs
  them. **The handler itself must not wait**: it runs inside an
  `AllocMem`, whose caller may hold anything - a library's lock in its
  Open vector, say. It tries what it needs and passes over what is
  busy.
- Interrupts: no. It takes a semaphore.
- Locks: takes the memory handlers' semaphore; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The `Interrupt` stays the caller's and must
outlive its place on the list.

**NOTES**

A handler is reached from inside an allocation, so anything it calls
must be safe to call there - which rules out allocating, and rules out
anything that reaches a handler process.

**BUGS**

None known.

**SEE ALSO**

`RemMemHandler`, `AllocMem`, `FlushMemory`

**EXAMPLES**

```zig
var handler: exec.Interrupt = .{
    .node = .{ .pri = 0, .name = "my flusher" },
    .code = @ptrCast(&myFlusher),
};
sys.AddMemHandler(&handler);
```

## AddMemList

Hands a block of memory to the system, for anyone to allocate from.

**SYNOPSIS**

```zig
fn AddMemList(base: *ExecBase, size: usize, attributes: u32, pri: i8,
    region: *anyopaque, name: ?[*:0]const u8) ?*MemHeader
```

**SINCE**

1.0. LVO -96.

**INPUTS**

As `CreateMemHeader`, which this calls: `size` bytes at `region`,
`attributes` saying what the memory is, `pri` its place on the list, and
`name` for a listing.

**RESULT**

The header, now on the system memory list, or null if the block was too
small.

**BEHAVIOR**

The region is enqueued by priority, and from that moment any `AllocMem`
whose requirements it satisfies may take memory from it. Since 1.51 its
free space is kept by size, in an index exec puts behind the MemHeader
- some 1.5 KiB for 128 KiB, under 4 KiB for 8 GiB - and its mh_First
is null: a region of a caller's own is `CreateMemHeader`'s.

**CONTEXT**

- Waits: no.
- Interrupts: no. It takes exec's memory lock, around the list.
- Locks: takes exec's memory lock, around the change. A program walks the
  memory list under the same lock, with `LockExecList`.
- Process: a Task will do.

**OWNERSHIP**

The system holds it from here. There is no call that takes a region
back: memory given to exec stays given, because anything already
allocated from it would be left pointing into nothing.

**NOTES**

The machine's own regions are added at boot from `src/arch/esp32s3/ram.zig`,
with internal memory at the higher priority so that `MEMF_ANY` spends
external memory first and leaves what interrupts and DMA need.

**BUGS**

None known.

**SEE ALSO**

`CreateMemHeader`, `AllocMem`, `AvailMem`

**EXAMPLES**

```zig
_ = sys.AddMemList(size, exec.MEMF_EXTERNAL, -10, base, "external memory");
```

## AddPort

Makes a port public, so that anything can find it by name.

**SYNOPSIS**

```zig
fn AddPort(base: *ExecBase, port: *MsgPort) void
```

**SINCE**

1.0. LVO -220.

**INPUTS**

- `port` - the port, with its name and priority set and its action and
  signal already arranged.

**RESULT**

Nothing.

**BEHAVIOR**

The message list is initialised here, so a port need not have been
through `CreateMsgPort` - a port in a structure the caller allocated is
added the same way.

It is enqueued by priority, so a higher-priority port of the same name
is the one `FindPort` answers.

**CONTEXT**

- Waits: no.
- Interrupts: no. It takes exec's port lock, around the list.
- Locks: takes exec's port lock, around the change. A program walks the port
  list under the same lock, with `LockExecList`.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The port stays the caller's, and must not be freed
until it has been removed - anything may be sending to it.

**NOTES**

The port's message list is made empty here, so a port declared rather
than created needs nothing else before it is added.

**BUGS**

None known.

**SEE ALSO**

`RemPort`, `FindPort`, `CreateMsgPort`

**EXAMPLES**

```zig
port.node.name = "my.port";
sys.AddPort(port);
```

## AddResource

Puts a resource on the resource list, where `OpenResource` finds it.

**SYNOPSIS**

```zig
fn AddResource(base: *ExecBase, resource: *anyopaque) void
```

**SINCE**

1.0. LVO -388.

**INPUTS**

- `resource` - anything beginning with a Node whose name and priority
  are set. In practice a library base, so that callers reach it through
  a jump table.

**RESULT**

Nothing.

**BEHAVIOR**

The node's type becomes a resource and it is enqueued by priority.

`InitResident` does this for a ROM tag whose type is a resource, so a
resource in the image is added without anyone calling this.

**CONTEXT**

- Waits: no.
- Interrupts: no. It takes exec's library list, a semaphore.
- Locks: takes exec's library list, a semaphore; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The resource must outlive its place on the list,
which in practice means for ever.

**BUGS**

None known.

**SEE ALSO**

`OpenResource`, `RemResource`, `InitResident`

**EXAMPLES**

```zig
sys.AddResource(base);
```

## AddSemaphore

Makes a semaphore public, so that anything can find it by name.

**SYNOPSIS**

```zig
fn AddSemaphore(base: *ExecBase, sem: *SignalSemaphore) void
```

**SINCE**

1.0. LVO -268.

**INPUTS**

- `sem` - the semaphore, with its name and priority set. It is
  **initialised here**, so it must not already be held.

**RESULT**

Nothing.

**BEHAVIOR**

It is enqueued by priority, so a higher-priority semaphore of the same
name is the one `FindSemaphore` answers.

**CONTEXT**

- Waits: no.
- Interrupts: no. It takes exec's semaphore lock, around the list.
- Locks: takes exec's semaphore lock, around the change. A program walks the
  semaphore list under the same lock, with `LockExecList`.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The semaphore stays the caller's and must outlive
every holder.

**BUGS**

None known.

**SEE ALSO**

`RemSemaphore`, `FindSemaphore`, `InitSemaphore`

**EXAMPLES**

```zig
sem.link.name = "my.lock";
sys.AddSemaphore(&sem);
```

## AddTail

Puts a node at the tail of a list.

**SYNOPSIS**

```zig
fn AddTail(base: *ExecBase, list: *List, node: *Node) void
```

**SINCE**

1.0. LVO -68.

**INPUTS**

- `list` - the list to add to.
- `node` - the node to add. Not already on a list.

**RESULT**

Nothing.

**BEHAVIOR**

`Insert` behind the last node. With `RemHead` it makes a queue that
keeps its order, which is what a message port is.

**CONTEXT**

- Waits: no.
- Interrupts: safe in itself; the caller's locking is what decides.
- Locks: none taken here; the caller holds whatever guards the list.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The list now holds the node.

**BUGS**

None known.

**SEE ALSO**

`AddHead`, `RemHead`, `Enqueue`

**EXAMPLES**

```zig
sys.AddTail(&list, &node);
```

## AddTask

Starts a task the caller has laid out, and makes it ready to run.

**SYNOPSIS**

```zig
fn AddTask(base: *ExecBase, task: *Task, init_pc: TaskFn,
    final_pc: ?TaskFn) *Task
```

**SINCE**

1.0. LVO -160.

**INPUTS**

- `task` - a `Task` the caller has filled in from the struct's defaults
  (`.{}`): its name and priority, and its stack in `sp_lower`/
  `sp_upper`. The memory must outlive the task.
- `init_pc` - where it starts. It is handed the SDK's `ExecBase`, which
  is how a task reaches the system without a global.
- `final_pc` - run when `init_pc` returns, or null. The task is removed
  afterwards either way, so this is the last chance to clean up.

**RESULT**

The task, so that `CreateTask` can hand it straight on.

**BEHAVIOR**

The node's type becomes a task unless it is already a process, which is
how dos's processes stay processes through the call that starts them.

The new task is enqueued as ready, and **if its priority is higher than
the running task's it runs at once** - before this call returns, since
the `Enable` at the end of it is a point at which a switch is taken.
Its time (`timeRun`) counts from 0.

**It gets its number** (`Task.id`), the next since the system started:
what the memory it allocates is marked with - unless `SetMemOwner`
gave it one already, before it started, which it keeps. A task its
creator allocated with one block - `CreateTask`'s, dos's processes - has
that block (`mem_block`) marked as its own from here, not the
creator's.

**The bottom four words of its stack become its guard** (from
`sp_lower`): a pattern the dispatcher looks at each time it switches
away from the task. Written over - the stack ran past its end - is a
dead-end alert, `AN_StackProbe`, in that task, before what the overflow
wrote over is used by anyone else. Those words are not the task's to
use. While memory debugging is on (`MemDebug`), a task whose stack
is 4 KiB or more gets a wide guard instead, 64 words (TF_WIDEGUARD), so
that a frame larger than four words still lands in it.

**CONTEXT**

- Waits: no, but it may switch, so the caller may lose the processor
  here.
- Interrupts: no. It takes the task lists' lock.
- Locks: takes the task lists' lock. Tasks that must not start before
  one another are made to wait for a signal before they start their
  work.
- Process: a Task will do.

**OWNERSHIP**

The `Task` and its stack stay the caller's to free, and must not be
freed while the task can still run. `CreateTask` is the call that owns
them instead.

**NOTES**

The stack has to be big enough for the register windows the ABI spills
into it and for the interrupts served on it, which is why `CreateTask`
gives 16 KiB on the 32-bit chips and 32 KiB on the 64-bit ones when it
is asked for no size, and never less than 1 KiB, rather than something
nominal.

**BUGS**

None known.

**SEE ALSO**

`CreateTask`, `RemTask`, `FindTask`, `SetTaskPri`

**EXAMPLES**

```zig
task.node.name = "my task";
task.node.pri = 0;
task.sp_lower = @intFromPtr(stack);
task.sp_upper = task.sp_lower + stack_size;
_ = sys.AddTask(task, &myTask, null);
```

## AddTaskEndHook

Have a hook run when a task ends.

**SYNOPSIS**

```zig
fn AddTaskEndHook(base: *ExecBase, task: ?*Task, hook: *TaskEndHook) void
```

**SINCE**

1.1. LVO -480.

**INPUTS**

- `task` - the task whose end it waits for, or **null for the caller**.
- `hook` - `code` set, `data` as the caller likes, on no task's list.

**RESULT**

Nothing.

**BEHAVIOR**

The hook goes on the task's own list, in its TCB (`Task.end_hooks`),
after the ones put on before it. When the task ends - its code returns,
it calls `RemTask(null)`, or another task removes it - `RemTask` takes
each hook off in that order and runs it, before the task is taken away.
A hook runs once; `hook.task` is null again before it runs.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: takes the task lists' lock, which the hooks are kept under.
- Process: a Task will do.

**OWNERSHIP**

The hook stays the caller's memory, and must stay valid until it has
run or been taken off with `RemTaskEndHook`.

**NOTES**

- What it is for: a library that hands a task something - an
  animation, a timer, a socket - lets it go when the task ends without
  giving it back, so nothing is left calling into code that is gone.
- The hook runs on the task that called `RemTask`, with nothing held:
  it may take semaphores and free memory, and should not wait long,
  since the task's end waits for it.

**BUGS**

None known.

**SEE ALSO**

`RemTaskEndHook`, `RemTask`

**EXAMPLES**

```zig
fn ended(sys: *ExecBase, task: *Task, hook: *TaskEndHook) callconv(.c) void {
    const owner: *Owner = @ptrCast(@alignCast(hook.data.?));
    owner.letGo(sys, task);
}

owner.hook = .{ .code = &ended, .data = owner };
sys.AddTaskEndHook(null, &owner.hook);
```

## Alert

Reports that the system has a problem, and for a dead end stops.

**SYNOPSIS**

```zig
fn Alert(_: *ExecBase, alert_num: u32) void
```

**SINCE**

1.0. LVO -152.

**INPUTS**

- `alert_num` - what went wrong, with `AT_DeadEnd` set if the machine
  cannot carry on and `AT_Recovery` if it can.

**RESULT**

Nothing, and for `AT_DeadEnd` it does not return at all.

**BEHAVIOR**

The alert goes to whatever the kernel installed to show it, with the
**caller's own return address** as the second number - which is what
makes the display worth reading, since it names where the trouble was
found. The wrapper takes that address itself rather than calling
`Alert`, which would name the wrapper.

**CONTEXT**

- Waits: no, and it must not: the machine it would wait for is the one
  being reported.
- Interrupts: safe, and it is reached from one - a CPU exception ends
  here when no trap code takes it.
- Locks: none taken. It cannot take any, since what is broken may be the
  scheduler.
- Process: a Task will do. It must work with no task at all, since it is
  reached before there are any.

**OWNERSHIP**

Nothing is allocated, on purpose: allocating to report a failure fails
when the failure is memory.

**NOTES**

The path that reports a broken machine does not go through the jump
table, and must not: a patched vector is one of the things that may be
what is broken.

The alert goes to exec's raw port, which needs no display and no
library: a library that shows the alert has to be working for the
alert to appear, and what is being reported may be the reason it is
not.

This names *its* caller as the place the trouble was found, which is
right for kernel code calling it directly. The jump-table wrapper takes
its own return address instead, so that a caller coming through the
table is named rather than the wrapper.

**BUGS**

None known.

**SEE ALSO**

`AlertAt`, `SetTrapCode`, `ColdReboot`

**EXAMPLES**

```zig
sys.Alert(exec.AT_DeadEnd | exec.AN_KernelPanic);
```

## AlertAt

Reports a problem found at a place the caller names, with what went wrong in words, and for a dead end stops.

**SYNOPSIS**

```zig
fn AlertAt(_: *ExecBase, alert_num: u32, where: usize, text: ?[*:0]const u8) void
```

**SINCE**

1.0. LVO -464.

**INPUTS**

- `alert_num` - what went wrong, with `AT_DeadEnd` set if the machine
  cannot carry on.
- `where` - the Guru's second number: the address the trouble is about.
  A return address or an exact program counter will do.
- `text` - a line saying what went wrong, or null for none.

**RESULT**

Nothing, and for `AT_DeadEnd` it does not return at all.

**BEHAVIOR**

`Alert` with two things added: the caller chooses the address instead
of being named itself, and the text is shown with the alert. The display
names the code `where` lies in - the ROM, or a file loaded from disk and
the offset into it.

A panic handler is the caller it is for: the address is the failed
check's, handed to the handler, and the text is the check's message.

**CONTEXT**

- Waits: no, and it must not.
- Interrupts: safe.
- Locks: none taken, none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. `text` is only read, while the alert is shown.

**NOTES**

The text is cut at 96 characters on the display. A caller without a
base finds exec through `AbsExecBase`.

**BUGS**

None known.

**SEE ALSO**

`Alert`, `SetTrapCode`

**EXAMPLES**

```zig
sys.AlertAt(exec.AT_DeadEnd | exec.AN_ProgramPanic, ret_addr, "integer overflow");
```

## AllocMem

Allocates memory from the system, from the first region that suits.

**SYNOPSIS**

```zig
fn AllocMem(base: *ExecBase, byte_size: usize,
    requirements: u32) ?*anyopaque
```

**SINCE**

1.0. LVO -108.

**INPUTS**

- `byte_size` - bytes wanted. Rounded up to `MEM_BLOCKSIZE`.
- `requirements` - what the memory must be, and how to take it:
  - `MEMF_ANY` - anywhere. On this machine that is external memory
    first, since internal memory is at the higher priority and kept for
    what needs it.
  - `MEMF_INTERNAL` - internal SRAM. What an interrupt reads, and what
    survives the caches being suspended.
  - `MEMF_EXTERNAL` - PSRAM. Where the big buffers go.
  - `MEMF_DMA` - reachable by a DMA descriptor's twenty address bits,
    and needing no cache maintenance.
  - `MEMF_PRIVATE` - the block is the owner's alone; without it, shared.
    A private block its owner has not freed is freed when the owner
    ends.
  - `MEMF_CLEAR` - zero the block before answering.
  - `MEMF_REVERSE` - take it from the top of the highest free chunk
    that is large enough. It looks through every chunk that is: for
    a block kept long, out of the way, not for many.
  - `MEMF_SYSTEM` - the block is the system's, not the calling task's.
  - `MEMF_NO_EXPUNGE` - fail rather than ask the low-memory handlers.

**RESULT**

The block, `MEM_BLOCKSIZE`-aligned, or null: 0 bytes, or nothing fits
even after the handlers have run.

**BEHAVIOR**

Regions are tried in priority order and the first that has every
attribute bit asked for and room for the block wins.

**The block carries a MemBlock in front** (`sdk.exec.MemBlock`), one
`MEM_BLOCKSIZE` taken from the region with it: the owner, the size and
MEMF_PRIVATE. The owner is the system for `MEMF_SYSTEM`, for exec's own
tasks and for a task inside `BeginSystemMemory`; otherwise the calling
task's number (`Task.id`) - also when the call is made from library
code, which runs on its caller. FreeMem checks the size against it.

**When nothing fits**, and `MEMF_NO_EXPUNGE` was not asked for, the
low-memory handlers are called highest priority first, and the
allocation is retried after each one that says it did something. One
handler is exec's own, which expunges libraries and devices nobody has
open - one per call, so only as much goes as the allocation needed.

**A region finds a free chunk by its size** (since 1.51): a list for
each size class and a bitmap of the lists that have one, so a block
takes as long however many a region holds; exec's memory lock is held
for that. The handlers run outside it, under the memory handlers'
semaphore, so that what they free goes straight back.

**A small block comes from the core's spares** (since 1.51): blocks of
that size given back on the core, kept to hand out again without the
memory lock - up to 4 KiB asked for on a 64-bit chip (1 KiB in 1.51),
248 bytes on a 32-bit one, of the first region on the list, when no
attribute, MEMF_PRIVATE or MEMF_REVERSE is asked for and neither
memory debugging nor the trace is on. The spares are given back to the region before
the low-memory handlers are asked.

**CONTEXT**

- Waits: only when memory runs short, for the memory handlers'
  semaphore while another task runs them. A handler waits for nothing:
  exec's own only tries the locks it needs.
- Interrupts: no. It takes exec's memory lock, and an interrupt must
  not allocate.
- Locks: takes exec's memory lock, and the memory handlers' semaphore when
  memory runs short; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The caller's until `FreeMem` with the same size, and marked as its
task's, or the system's, until then. Nothing frees it when the task
ends: a block left over shows under the task's number in
`Avail OWNERS` and `s3> memowners`.

**While memory debugging is on** (`MemDebug`), the block also gets a
wall of `MEM_WALLSIZE` behind it, which records the size asked for and
which `FreeMem` checks; it holds `MEM_PATTERN_NEW` unless `MEMF_CLEAR`
asked for zeros; and the free memory it is cut from is checked for
`MEM_PATTERN_FREED`, a write to it after its free going to the system
log.

**NOTES**

The size a region actually gives up is the request rounded up, the
MemBlock and any wall, which is why `memtrace`'s outstanding figure and
the fall in what `AvailMem` reports are the same number. MEMF_PRIVATE is
recorded, not enforced: nothing checks who reads or writes the block.

**BUGS**

None known.

**SEE ALSO**

`FreeMem`, `AllocVec`, `AvailMem`, `AddMemHandler`, `FlushMemory`,
`BeginSystemMemory`

**EXAMPLES**

```zig
const buf = sys.AllocMem(1024, exec.MEMF_INTERNAL | exec.MEMF_CLEAR)
    orelse return;
defer sys.FreeMem(buf, 1024);
```

## AllocPooled

Takes a block of memory from a pool.

**SYNOPSIS**

```zig
fn AllocPooled(base: *ExecBase, pool_handle: ?*anyopaque,
    byte_size: usize) ?*anyopaque
```

**SINCE**

1.0. LVO -456.

**INPUTS**

- `pool_handle` - what CreatePool answered, or null.
- `byte_size` - how many bytes.

**RESULT**

The memory, or null: no pool, no bytes asked for, or the system had
none left to make a puddle from.

**BEHAVIOR**

A request below the pool's threshold is cut from a puddle that has
room, or from a new one. At or above it the request gets a puddle to
itself, which goes back to the system when the block is freed. The
memory is cleared only if the pool was made with MEMF_CLEAR.

**CONTEXT**

- Waits: for the pool's lock while another task uses the pool.
- Interrupts: no; it may allocate.
- Locks: takes the pool's own lock, so one pool may be used from more
  than one task; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The caller's until `FreePooled`, or until `DeletePool` takes the lot.

**NOTES**

The size has to be remembered by the caller, since the block carries no
header saying it. Where that is inconvenient, `AllocVec` is the call
that remembers instead - at the cost of a block per allocation.

**BUGS**

None known.

**SEE ALSO**

`FreePooled`, `DeletePool`, `AllocVec`

## AllocSignal

Takes a signal bit for the calling task's own use.

**SYNOPSIS**

```zig
fn AllocSignal(base: *ExecBase, signal_num: i8) i8
```

**SINCE**

1.0. LVO -188.

**INPUTS**

- `signal_num` - the bit wanted, 0 to 31; or **-1 for any free one**,
  which is what nearly every caller passes.

**RESULT**

The bit number, 0 to 31, or **-1** if it was taken or out of range. Not
a mask: `1 << bit` is the mask.

**BEHAVIOR**

Any free bit is searched from 31 down, so the low 16 the system uses are
reached last. The bit is cleared as it is handed out, so a stale signal
from a previous owner is not delivered to the new one.

**CONTEXT**

- Waits: no.
- Interrupts: no - it is the running task's bits.
- Locks: none needed. Only the task itself can allocate its own signals.
- Process: a Task will do.

**OWNERSHIP**

The bit is the task's until `FreeSignal`. It belongs to **that task
alone**: a signal bit allocated by one task means nothing in another,
which is why a port carries its bit with it.

**NOTES**

There are 16 to hand out and no more. A task that allocates one per
request rather than one per port runs out, and -1 is easy to miss
because it looks like a bit number until it is shifted.

**BUGS**

None known.

**SEE ALSO**

`FreeSignal`, `Wait`, `CreateMsgPort`

**EXAMPLES**

```zig
const bit = sys.AllocSignal(-1);
if (bit < 0) return;
defer sys.FreeSignal(bit);
const mask = @as(u32, 1) << @intCast(bit);
```

## AllocVec

Allocates memory that remembers how big it is.

**SYNOPSIS**

```zig
fn AllocVec(base: *ExecBase, byte_size: usize,
    requirements: u32) ?*anyopaque
```

**SINCE**

1.0. LVO -292.

**INPUTS**

- `byte_size` - bytes wanted.
- `requirements` - exactly as `AllocMem` takes them.

**RESULT**

The block, or null: 0 bytes, or there was no memory.

**BEHAVIOR**

It is `AllocMem`: the block's MemBlock holds its size, rounded up to
`MEM_BLOCKSIZE`, in the word right below the address answered, and its
owner, as every block's does.

**CONTEXT**

- Waits: only when memory runs short, as `AllocMem` does.
- Interrupts: no. `AllocMem` takes exec's memory lock.
- Locks: none taken but `AllocMem`'s; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The caller's until `FreeVec` - or `FreeMem` with the size asked for,
which is the same thing.

**NOTES**

It costs `MEM_BLOCKSIZE` more than the bytes asked for, as `AllocMem`
does, which is why the alternative for many small blocks that die
together is a pool, whose blocks carry no MemBlock of their own.

**BUGS**

None known.

**SEE ALSO**

`FreeVec`, `AllocMem`, `AllocPooled`

**EXAMPLES**

```zig
const buf = sys.AllocVec(1024, exec.MEMF_ANY | exec.MEMF_CLEAR)
    orelse return;
defer sys.FreeVec(buf);
```

## Allocate

Takes a block from one memory region, with no locking of any kind.

**SYNOPSIS**

```zig
fn Allocate(_: *ExecBase, mh: *MemHeader, byte_size: usize) ?*anyopaque
```

**SINCE**

1.0. LVO -100.

**INPUTS**

- `mh` - the region to take from. The caller's own; one on the system
  list is AllocMem's - since 1.51 it keeps its free space in an index,
  its chain (`mh_First`) empty, and Allocate finds nothing there.
- `byte_size` - bytes wanted. Rounded up to `MEM_BLOCKSIZE`, so the
  block that is actually spent may be larger than what was asked for.

**RESULT**

The block, `MEM_BLOCKSIZE`-aligned, or null: 0 bytes, or no free chunk
is big enough. The memory is **not** cleared.

**BEHAVIOR**

First fit: the first free chunk that is big enough, and the block comes
off its start. What is left over stays a chunk in the chain.

It takes no lock, on purpose. Keeping others away from `mh` is the
caller's job, which is what lets a pool use the same code on a puddle
under the pool's lock - and what makes it the wrong call to reach for on
a system region, whose lock is exec's own.

**CONTEXT**

- Waits: no.
- Interrupts: only on a region the interrupt owns outright. On anything
  a task may be allocating from, no.
- Locks: none taken; keeping others away from the region is the caller's own
  lock's job.
- Process: a Task will do.

**OWNERSHIP**

The caller's until `Deallocate` on the same region, with the same size.

**NOTES**

`byte_size` must be handed back to `Deallocate` unchanged: the block
carries no header saying how big it is, which is the whole reason a
pooled block costs no more than its own bytes.

The block comes off the chunk's start, and what is left of the chunk
stays where it was on the chain, so the chain stays in address order
without being walked again.

**BUGS**

None known.

**SEE ALSO**

`Deallocate`, `AllocMem`, `AllocPooled`

**EXAMPLES**

```zig
const block = sys.Allocate(mh, 256) orelse return;
defer sys.Deallocate(mh, block, 256);
```

## AttemptLock

Takes a spinlock if it is free, and answers at once if it is not.

**SYNOPSIS**

```zig
fn AttemptLock(base: *ExecBase, lock: *Lock) bool
```

**SINCE**

1.3. LVO -500.

**INPUTS**

- `lock` - a lock made with `InitLock`.

**RESULT**

True when the lock is now the caller's, to be given back with
`ReleaseLock`; false when it is held - by another core, or by this one.

**BEHAVIOR**

As `AcquireLock` without the waiting: task switching (and with
`LOCKF_INTERRUPT` the core's interrupts) stops only while the lock is
held, and is back as it was when the answer is false. Nothing is
waited for, so the lock order is not checked: a lock tried out of
order cannot leave two cores waiting for each other.

**CONTEXT**

- Waits: no.
- Interrupts: a `LOCKF_INTERRUPT` lock only.
- Locks: takes `lock` if it is free; the lock order is not checked, since a
  try never waits.
- Process: a Task will do.

**OWNERSHIP**

On true, the lock is the caller's until `ReleaseLock`, on the same
terms as `AcquireLock`'s.

**NOTES**

What a caller that already holds a later lock uses to take an earlier
one: it backs off on false rather than break the order.

**BUGS**

None known.

**SEE ALSO**

`AcquireLock`, `ReleaseLock`, `InitLock`

**EXAMPLES**

```zig
if (sys.AttemptLock(&unit.lock)) {
    defer sys.ReleaseLock(&unit.lock);
    unit.counter += 1;
}
```

## AttemptSemaphore

Takes a semaphore exclusively if that can be done without waiting.

**SYNOPSIS**

```zig
fn AttemptSemaphore(base: *ExecBase, sem: *SignalSemaphore) bool
```

**SINCE**

1.0. LVO -252.

**INPUTS**

- `sem` - an initialised semaphore.

**RESULT**

True if it is now the caller's - and then it must be released - or false
if someone else holds it, in which case nothing was taken.

**BEHAVIOR**

It succeeds if the semaphore is free or this task already holds it, so
it nests like `ObtainSemaphore`.

**CONTEXT**

- Waits: **no, and that is the point of it.** This is how a lock is
  taken from somewhere that must not block - an interrupt's task, or
  code holding another lock.
- Interrupts: no. It is a task's: the hold is counted in its table.
- Locks: none - one compare-and-swap on the semaphore, with this core's
  interrupts masked for a moment.
- Process: a Task will do.

**OWNERSHIP**

On true, the caller holds it until `ReleaseSemaphore`. On false it owes
nothing.

**NOTES**

Releasing after a false is the mistake this call invites, and it raises
`AN_SemCorrupt` rather than passing quietly.

**BUGS**

None known.

**SEE ALSO**

`ObtainSemaphore`, `AttemptSemaphoreShared`, `ReleaseSemaphore`

**EXAMPLES**

```zig
if (!sys.AttemptSemaphore(&self.lock)) return false;
defer sys.ReleaseSemaphore(&self.lock);
```

## AttemptSemaphoreShared

Takes a semaphore shared if that can be done without waiting.

**SYNOPSIS**

```zig
fn AttemptSemaphoreShared(base: *ExecBase, sem: *SignalSemaphore) bool
```

**SINCE**

1.0. LVO -280.

**INPUTS**

- `sem` - an initialised semaphore.

**RESULT**

True if it is now the caller's to read, false if someone holds it
exclusively.

**BEHAVIOR**

It succeeds if the semaphore is free, held shared, or held by this task.

**CONTEXT**

- Waits: no.
- Interrupts: no. It is a task's: the hold is counted in its table.
- Locks: none - one compare-and-swap on the semaphore, with this core's
  interrupts masked for a moment.
- Process: a Task will do.

**OWNERSHIP**

On true, until `ReleaseSemaphore`. On false, nothing.

**BUGS**

None known.

**SEE ALSO**

`ObtainSemaphoreShared`, `AttemptSemaphore`

**EXAMPLES**

```zig
if (!sys.AttemptSemaphoreShared(&self.lock)) return null;
defer sys.ReleaseSemaphore(&self.lock);
```

## AvailMem

How much memory of a kind there is.

**SYNOPSIS**

```zig
fn AvailMem(base: *ExecBase, requirements: u32) usize
```

**SINCE**

1.0. LVO -116.

**INPUTS**

- `requirements` - which regions to count, by the same attribute bits
  `AllocMem` takes, and which question to ask:
  - nothing further - the free bytes.
  - `MEMF_LARGEST` - the biggest allocation that could succeed: the
    largest single free chunk, less the MemBlock a block carries - and
    its wall while memory debugging is on.
  - `MEMF_TOTAL` - the regions' whole size, free or not. It wins over
    `MEMF_LARGEST`.

**RESULT**

The number of bytes. 0 if no region has the attributes asked for.

**BEHAVIOR**

Free and largest differ by fragmentation, and the gap between them is
the only measure of it the system offers. The free bytes are the
regions' own count, MemBlocks of blocks to come included, so a block of
N bytes takes N rounded up and `MEM_BLOCKSIZE` from it - and, since
1.51, the blocks the cores keep to hand out again (`MEMOWNER_SPARE`),
counted with the first region. The largest is found in the region's
index: the last of its lists that has a chunk.

**CONTEXT**

- Waits: no.
- Interrupts: no. It takes exec's memory lock, around the walk.
- Locks: takes exec's memory lock.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

The answer is out of date as soon as it is given, on a machine where
another task - on either core - may allocate the moment it is. It is worth
having as a measurement and not as a decision: allocate and test the
result instead.

**BUGS**

None known.

**SEE ALSO**

`AllocMem`, `AddMemList`

**EXAMPLES**

```zig
const free = sys.AvailMem(exec.MEMF_INTERNAL);
const biggest = sys.AvailMem(exec.MEMF_INTERNAL | exec.MEMF_LARGEST);
```

## BeginSystemMemory

Makes what the calling task allocates the system's, until the matching `EndSystemMemory`.

**SYNOPSIS**

```zig
fn BeginSystemMemory(base: *ExecBase) void
```

**SINCE**

1.11. LVO -548.

**INPUTS**

None.

**RESULT**

Nothing.

**BEHAVIOR**

Every block the task allocates from here is marked as the system's
(`MEMOWNER_SYSTEM`), as if each call had asked for `MEMF_SYSTEM`: the
blocks of `AllocMem` and `AllocVec`, a pool made, and whatever library
code the task calls allocates on its behalf. Pairs nest: the task's
count (`Task.system_memory_nest`) goes up by one here and down by one in
`EndSystemMemory`, and allocations are the system's while it is above 0.

It is for code that makes something the system keeps without knowing
what the code it calls allocates: a loader reading a module's segments
and running its init, which `InitResident` does inside such a pair
itself.

**CONTEXT**

- Waits: no.
- Interrupts: no: it is the calling task's.
- Locks: none taken, none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands; blocks allocated meanwhile are the system's.

**NOTES**

Only the calling task's allocations change. A task started meanwhile
owns its own block and counts from 0.

**BUGS**

None known.

**SEE ALSO**

`EndSystemMemory`, `AllocMem`, `InitResident`

**EXAMPLES**

```zig
sys.BeginSystemMemory();
defer sys.EndSystemMemory();
const seg_list = dos_lib.LoadSeg("LIBS:mine.library") orelse return null;
```

## CacheClearE

Clears the caches over one range of addresses.

**SYNOPSIS**

```zig
fn CacheClearE(base: *ExecBase, address: *anyopaque, length: u32,
    caches: u32) void
```

**SINCE**

1.0. LVO -408.

**INPUTS**

- `address` - the start of the range.
- `length` - its size in bytes, or `0xFFFFFFFF` for every address,
  which is then the same as `CacheClearU`.
- `caches` - `CACRF_ClearD`, `CACRF_ClearI`, or both.

**RESULT**

Nothing.

**BEHAVIOR**

`CACRF_ClearD` writes the range's dirty data lines back and invalidates
them.

`CACRF_ClearI` invalidates the range's instruction lines. For a range
given as a **data-bus** address the whole instruction cache is
invalidated instead, because where that memory is executed from is not
known here.

Where each core drives the cache controller itself (the JH7110), a
long range is shared between the cores, a run of whole lines each
(`ShareWork`). Where the caller may not wait for them - an interrupt,
Disable, a spinlock - or they are busy, it does the range alone.

**CONTEXT**

- Waits: only for the other cores' parts of a long range, and never
  where a task may not wait.
- Interrupts: safe - the range is then done alone - though a partly
  covered line is handled with interrupts off.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

With `CACRF_ClearI` on a RISC-V chip each core also fences its
instruction fetch: the one that calls this at once, every other one at
its next exception exit, before it resumes a task.

On the JH7110 writing a line back drops it as well, so the range is
gone over once, not written back and then invalidated.

**BUGS**

None known.

**SEE ALSO**

`CacheClearU`, `CachePreDMA`, `CachePostDMA`

**EXAMPLES**

```zig
sys.CacheClearE(buf, len, exec.CACRF_ClearD);
```

## CacheClearU

Makes code written through the data bus runnable.

**SYNOPSIS**

```zig
fn CacheClearU(_: *ExecBase) void
```

**SINCE**

1.0. LVO -404.

**INPUTS**

None.

**RESULT**

Nothing.

**BEHAVIOR**

The whole data cache is written back and the whole instruction cache
invalidated, so instructions stored as data are actually in memory and
the processor will fetch them again rather than serve stale ones.

The data cache is **not** invalidated. Doing so would drop live data -
task stacks live in PSRAM - and a data line only goes stale through DMA,
which `CachePostDMA` covers.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

On a RISC-V chip each core also fences its instruction fetch: the one
that calls this at once, every other one at its next exception exit,
before it resumes a task.

This is what a loader calls after relocating a program and before
running it. `CodeAddress` is the other half: this makes the code real,
that says where it can be executed from.

**BUGS**

None known.

**SEE ALSO**

`CacheClearE`, `CodeAddress`

**EXAMPLES**

```zig
sys.CacheClearU();
```

## CachePostDMA

Finishes with memory a DMA engine has used, so the CPU reads what was written.

**SYNOPSIS**

```zig
fn CachePostDMA(base: *ExecBase, address: *anyopaque, length: *u32,
    flags: u32) void
```

**SINCE**

1.0. LVO -416.

**INPUTS**

- `address` - the buffer, as given to `CachePreDMA`.
- `length` - in and out, the same way.
- `flags` - the same flags the transfer was prepared with.

**RESULT**

Nothing.

**BEHAVIOR**

The range is invalidated, so the next read comes from memory and not
from a line the cache held from before the transfer. Without this a
device's data is written and then read straight past. A long range is
shared between the cores as `CacheClearE` shares it.

**Nothing is done for `DMAF_ReadFromRAM` or `DMAF_NoModify`**: the
engine only read, so nothing in memory changed and there is nothing
stale to drop.

**CONTEXT**

- Waits: only for the other cores' parts of a long range, and never
  where a task may not wait.
- Interrupts: safe - the range is then done alone.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The buffer is the caller's to read again.

**BUGS**

None known.

**SEE ALSO**

`CachePreDMA`, `CacheClearE`

**EXAMPLES**

```zig
sys.CachePostDMA(buf.ptr, &len, 0);
```

## CachePreDMA

Prepares memory for a DMA engine to read or write, and says where that engine should look.

**SYNOPSIS**

```zig
fn CachePreDMA(base: *ExecBase, address: *anyopaque, length: *u32,
    flags: u32) *anyopaque
```

**SINCE**

1.0. LVO -412.

**INPUTS**

- `address` - the buffer. Should be 64-byte aligned.
- `length` - in and out: how many bytes, and how many this call has
  prepared. **It is never shortened here** - the range is not split -
  but a caller should still use what comes back rather than what it
  passed.
- `flags` - `DMAF_ReadFromRAM` when the engine will read, and
  `DMAF_Continue` for a later part of the same transfer.

**RESULT**

The address the DMA engine should use. On this machine it is the same
address, since the engine reaches PSRAM through the same numbers, and a
caller that relies on that rather than on the answer will be wrong on a
machine where it is not.

**BEHAVIOR**

Dirty lines over the range are written back, so what is in memory is
what the CPU last wrote. A long range is shared between the cores as
`CacheClearE` shares it.

**CONTEXT**

- Waits: only for the other cores' parts of a long range, and never
  where a task may not wait.
- Interrupts: safe - the range is then done alone.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The buffer must not be touched by the CPU while
the transfer runs.

**BUGS**

None known.

**SEE ALSO**

`CachePostDMA`, `CacheClearE`

**EXAMPLES**

```zig
var len: u32 = @intCast(buf.len);
const dma_addr = sys.CachePreDMA(buf.ptr, &len, exec.DMAF_ReadFromRAM);
```

## Cause

Queues a software interrupt, to run when no hardware interrupt is being handled.

**SYNOPSIS**

```zig
fn Cause(base: *ExecBase, interrupt: *Interrupt) void
```

**SINCE**

1.0. LVO -148.

**INPUTS**

- `interrupt` - an `Interrupt` whose `code` is a `SoftIntFn`, called
  with its `data` alone. Its `pri` is rounded down to one of -32, -16,
  0, 16, 32, which are the five queues.

**RESULT**

Nothing.

**BEHAVIOR**

It runs as soon as no hardware interrupt is being handled, highest
priority first, and still before any task - so it is where an interrupt
puts work that is too long for an interrupt but too urgent for a task.

**Causing one that is already queued does nothing**, which is what makes
it safe to call on every interrupt without counting: the flag is the
node's type, cleared the moment it is taken off the queue, so it may be
caused again from inside its own run.

**CONTEXT**

- Waits: no. **The software interrupt itself must not wait** either: it
  runs on no task's time and has no task to be suspended.
- Interrupts: safe, and this is its main caller.
- Locks: takes Disable.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The `Interrupt` must outlive its time on the
queue, so it cannot be freed between causing it and its running.

**NOTES**

It may allocate nothing and reach no handler, exactly as a hardware
interrupt may not. What it usefully can do is `Signal` a task, which is
how a device's interrupt reaches the process waiting on it.

**BUGS**

None known.

**SEE ALSO**

`Signal`, `AddIntServer`

**EXAMPLES**

```zig
sys.Cause(&self.soft_int);
```

## CheckIO

Asks whether a device is done with a request, without waiting.

**SYNOPSIS**

```zig
fn CheckIO(_: *ExecBase, io: *IORequest) ?*IORequest
```

**SINCE**

1.0. LVO -344.

**INPUTS**

- `io` - a request from `SendIO`.

**RESULT**

The request if the device is done with it, null if it is still working.

**BEHAVIOR**

**A non-null answer does not make the request the caller's again.** It
is still on the reply port, and `WaitIO` is what takes it off - which
after a successful check returns at once. Reusing a request on the
strength of this alone leaves it on a port it is no longer on terms
with.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads two fields.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands. `WaitIO` is still owed.

**BUGS**

None known.

**SEE ALSO**

`WaitIO`, `SendIO`, `AbortIO`

**EXAMPLES**

```zig
if (sys.CheckIO(@ptrCast(io)) != null) {
    _ = sys.WaitIO(@ptrCast(io)); // returns at once, and collects it
}
```

## CloseDevice

Closes a request's device.

**SYNOPSIS**

```zig
fn CloseDevice(base: *ExecBase, io: *IORequest) void
```

**SINCE**

1.0. LVO -324.

**INPUTS**

- `io` - a request that was opened. One whose open failed, or that was
  closed already, does nothing.

**RESULT**

Nothing.

**BEHAVIOR**

The device and unit fields are cleared, so closing twice is safe and a
closed request cannot be sent by mistake - `DoIO` on one answers
`IOERR_OPENFAIL` rather than calling into a device that is not open.

**Every request started must be finished first.** A device asked to
close while it still holds a request has no way to give it back.

As `CloseLibrary`: the Close vector runs inside the device's own lock,
and a device whose last close leaves it marked to go is expunged by
exec there and then - the segments it was loaded in going to the
module loader, which unloads them (SINCE 1.25).

**CONTEXT**

- Waits: for the device's lock while another task holds it, and a
  device's own Close may.
- Interrupts: no. It takes semaphores.
- Locks: takes the device's own lock, and exec's library list at an expunge,
  both semaphores; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The open count is given up. The request itself is still the caller's and
is freed with `DeleteIORequest`.

**BUGS**

None known.

**SEE ALSO**

`OpenDevice`, `AbortIO`, `DeleteIORequest`

**EXAMPLES**

```zig
defer sys.CloseDevice(io);
```

## CloseLibrary

Closes a library opened with `OpenLibrary`, through its Close vector.

**SYNOPSIS**

```zig
fn CloseLibrary(base: *ExecBase, library: ?*Library) void
```

**SINCE**

1.0. LVO -36.

**INPUTS**

- `library` - what `OpenLibrary` answered, or null, which does nothing. The
  null case is so that a cleanup path need not test what it is closing.

**RESULT**

Nothing.

**BEHAVIOR**

The Close vector runs inside the library's own lock, as its Open does.
The standard Close (`libClose`) drops `open_cnt`. When that has reached
zero and `LIBF_DELEXP` is set, exec expunges the library there and
then, still holding its lock - so a library marked for expunging while
it was open goes on its last close. A Close vector does not expunge its
library itself.

The segments a library that went was loaded in - what its Expunge, or
an opener's base's Close, handed back - go to the module loader, which
unloads them (ramlib.library's UnLoadModule; SINCE 1.25 - they were
dropped).

A library whose Open hands each opener a base of its own (bsdsocket's
does) gets that base back here. It is on no list - its node has no
predecessor - so its Close runs with nothing of exec's held: it frees
the base, and keeps the library it came from under that library's own
lock, `RemLibrary` doing a delayed expunge.

**CONTEXT**

- Waits: for the library's lock while another task holds it, and for
  exec's library list at an expunge.
- Interrupts: no. It takes semaphores.
- Locks: takes the library's own lock, and exec's library list at an
  expunge, both semaphores; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The caller's open count is given up and the base must not be called
again. The library may be gone the moment this returns.

**BUGS**

None known.

**SEE ALSO**

`OpenLibrary`, `RemLibrary`

**EXAMPLES**

```zig
const ub = sys.OpenLibrary("utility.library", 1) orelse return;
defer sys.CloseLibrary(ub);
```

## CodeAddress

Says where memory written as data can be executed from.

**SYNOPSIS**

```zig
fn CodeAddress(_: *ExecBase, address: *anyopaque, length: u32) ?*anyopaque
```

**SINCE**

1.0. LVO -424.

**INPUTS**

- `address` - the memory, as a data-bus address - what `AllocMem`
  answered.
- `length` - how many bytes of it hold code.

**RESULT**

The same memory as the processor can fetch it, or null when the whole
range is not reachable on the instruction bus.

**BEHAVIOR**

The same PSRAM is reachable through two windows, one for data and one
for instructions, and only the second can be executed from. So a loader
writes the code through the address it allocated and **runs it through
this one**.

The range must lie wholly inside the executable window, which is the
eight megabytes PSRAM's page table covers.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It is arithmetic on two constants.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The answer is another view of the caller's own
memory, not a copy, and it is freed by freeing the original.

**NOTES**

`CacheClearU` must be called after writing the code and before running
it, or the processor may fetch what was there before.

**BUGS**

None known.

**SEE ALSO**

`CacheClearU`, `AllocMem`

**EXAMPLES**

```zig
const code = sys.AllocMem(size, exec.MEMF_EXTERNAL) orelse return;
// ... relocate into `code` ...
sys.CacheClearU();
const entry = sys.CodeAddress(code, size) orelse return;
```

## ColdReboot

Resets the machine.

**SYNOPSIS**

```zig
fn ColdReboot(base: *ExecBase) noreturn
```

**SINCE**

1.0. LVO -400.

**INPUTS**

None.

**RESULT**

It does not return.

**BEHAVIOR**

Interrupts go off and the chip's software system reset is set. Nothing
is shut down first: **no file system is flushed**, no device is told, no
task is asked to finish. Anything that has to survive must be on the
medium before this is called.

**CONTEXT**

- Waits: no.
- Interrupts: safe - it turns them off itself.
- Locks: none needed. Nothing that follows cares.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated, and nothing is given back either.

**BUGS**

None known.

**SEE ALSO**

`Alert`

**EXAMPLES**

```zig
sys.ColdReboot();
```

## CopyMem

Copies bytes, whatever their alignment and however they overlap.

**SYNOPSIS**

```zig
fn CopyMem(_: *ExecBase, source: *const anyopaque, dest: *anyopaque,
    size: usize) void
```

**SINCE**

1.0. LVO -300.

**INPUTS**

- `source` - where the bytes come from. Any alignment.
- `dest` - where they go. Any alignment.
- `size` - how many. 0 does nothing.

**RESULT**

Nothing.

**BEHAVIOR**

**Overlapping areas come out right**, in either direction: the copy runs
whichever way keeps it from overwriting what it has yet to read. That is
worth stating because it is the one thing a caller cannot test for
cheaply and the one that fails intermittently when it is wrong.

Whole words where the length allows: bytes up to a word boundary,
then words, shifted into place where the two areas are not as far from
a boundary as each other - each load and store aligned, on a CPU that
has no fast misaligned ones.

A program's memcpy and memmove - what its `@memcpy` and struct copies
become - are this call (sdk/libs/exec/libc.zig), so a program copies
with the loop the kernel was built with for the board.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It touches nothing but the two blocks.
- Locks: none taken, none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`CopyMemQuick`, `SetMem`

**EXAMPLES**

```zig
sys.CopyMem(src, dst, len);
```

## CopyMemQuick

Copies whole words between word-aligned addresses.

**SYNOPSIS**

```zig
fn CopyMemQuick(base: *ExecBase, source: *const anyopaque,
    dest: *anyopaque, size: usize) void
```

**SINCE**

1.0. LVO -304.

**INPUTS**

- `source`, `dest` - 4-aligned.
- `size` - a multiple of 4.

**RESULT**

Nothing.

**BEHAVIOR**

The loop is `CopyMem`'s, so arguments that do not meet the conditions
are **copied as `CopyMem` copies them** rather than giving a wrong
answer: always safe, and as fast as `CopyMem` at any alignment. Overlap
is handled, as there.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none taken, none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`CopyMem`, `SetMem`

**EXAMPLES**

```zig
sys.CopyMemQuick(src, dst, words * 4);
```

## CoreCount

Tells how many cores the machine runs on.

**SYNOPSIS**

```zig
fn CoreCount(base: *ExecBase) u32
```

**SINCE**

1.33. LVO -592.

**INPUTS**

None.

**RESULT**

How many cores the system runs on: their numbers are 0 to one less
than this. Never 0 - a machine runs on at least the core it started
on - and 1 on a machine with one core.

**BEHAVIOR**

It is the number the kernel started the machine on, which the kernel
learned from the machine itself: the firmware's own tables on a
machine that has them, the device tree on one that is described by
one, the chip's own count on a chip whose cores are fixed. So a
program that asks it is right on every machine without knowing any of
them.

The number every other call about a core answers for is this one:
`ReadCoreTimes`, `CoreTask` and `LockCoreTasks` all answer for 0 to
one less than it and refuse anything above. A program that wants one
figure per core asks this first and makes room for that many, rather
than counting until one of them refuses - which stops at a number of
its own choosing, and shows a machine with sixteen cores as having
four.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

Nothing.

**NOTES**

It does not change while the machine runs: the cores are started as
the system comes up and none is taken away afterwards.

How busy each of them is comes from `ReadCoreTimes`; which task each
is running from `CoreTask`.

**BUGS**

None known.

**SEE ALSO**

`ReadCoreTimes`, `CoreTask`, `LockCoreTasks`, `SetTaskAffinity`,
`ShareWork`

**EXAMPLES**

```zig
const cores = sys.CoreCount();
const room = sys.AllocVec(cores * @sizeOf(sdk.exec.CoreTimes), exec.MEMF_CLEAR) orelse return;
const times: [*]sdk.exec.CoreTimes = @ptrCast(@alignCast(room));
for (0..cores) |core| _ = sys.ReadCoreTimes(@intCast(core), &times[core]);
```

## CoreTask

The task core `core` is running now.

**SYNOPSIS**

```zig
fn CoreTask(base: *ExecBase, core: u32) ?*Task
```

**SINCE**

1.4. LVO -520.

**INPUTS**

- `core` - the core: 0 is the one the system starts on.

**RESULT**

The task running there - its idle task when it has nothing else - or
null for a core that is not running, which is every core from the
first null on.

**BEHAVIOR**

A running task is on neither of its core's lists: it is the core's
own. This is how a listing of every task finds the ones running -
asking from core 0 up until the answer is null - and the caller's own
core answers what `FindTask(null)` does.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none taken, and the answer holds only while that core's lists
  are locked: the cores switch on their own. Ask inside
  `LockCoreTasks(core)`, and copy what is wanted of the task before the
  `UnlockCoreTasks` - the task may end once it is let go.
- Process: a Task will do.

**OWNERSHIP**

The task is its own; nothing is handed over.

**NOTES**

A task's `core` says which core it keeps to (`SetTaskAffinity`); this
says where it runs.

**BUGS**

None known.

**SEE ALSO**

`FindTask`, `SetTaskAffinity`, `LockCoreTasks`

**EXAMPLES**

```zig
var core: u32 = 0;
while (sys.LockCoreTasks(core) != null) : (core += 1) {
    const pri = if (sys.CoreTask(core)) |task| task.node.pri else null;
    sys.UnlockCoreTasks(core);
    const running = pri orelse break;
    // ... print core and running ...
}
```

## CreateIORequest

Allocates a cleared I/O request for a reply port.

**SYNOPSIS**

```zig
fn CreateIORequest(base: *ExecBase, reply_port: ?*MsgPort,
    size: u32) ?*IORequest
```

**SINCE**

1.0. LVO -364.

**INPUTS**

- `reply_port` - where replies go. Null answers null, so a failed
  `CreateMsgPort` may be passed straight in.
- `size` - bytes to allocate: `@sizeOf(IORequest)` at least, and **the
  size the device expects** - `IOStdReq`, `IOExtSer`, whatever its own
  header is. Too small for an `IORequest`, or past what the length field
  holds, answers null.

**RESULT**

The request, cleared, with its reply port and length set, or null.

**BEHAVIOR**

It is marked as replied - "finished" - so `CheckIO` on a fresh request
says it is idle rather than outstanding.

The size is kept in the request, which is what lets `DeleteIORequest`
free it without being told again.

**CONTEXT**

- Waits: no.
- Interrupts: no. It allocates.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The caller's until `DeleteIORequest`, and its device must be closed
first.

**NOTES**

Getting the size wrong is the mistake that does not show up here.
A device handed a request smaller than its own type writes past the end
of the allocation, and what breaks is whatever was next in memory.

**BUGS**

None known.

**SEE ALSO**

`DeleteIORequest`, `CreateMsgPort`, `OpenDevice`

**EXAMPLES**

```zig
const port = sys.CreateMsgPort() orelse return;
defer sys.DeleteMsgPort(port);
const io = sys.CreateIORequest(port, @sizeOf(IOStdReq)) orelse return;
defer sys.DeleteIORequest(io);
```

## CreateLibrary

Makes a library from one description and adds it, name and all.

**SYNOPSIS**

```zig
fn CreateLibrary(base: *ExecBase, desc: *const LibraryInit) ?*Library
```

**SINCE**

1.0. LVO -44.

**INPUTS**

- `desc` - what the library is to be. `data_size` must be at least
  `@sizeOf(Library)`; `vectors` is the library's whole jump table, the
  four standard vectors first; `name` is required and `id_string` is
  not; `init` is run before the library is added, and null to refuse.

**RESULT**

The library base, already on the library list, or null: `data_size` was
too small, there was no memory, or `init` refused - in which case the
memory is freed before returning.

**BEHAVIOR**

It is `MakeLibrary` and `AddLibrary` with one difference that matters:
the name and the ID string are **copied into the library's own
memory**, past the module's data. So the library is a single block, and
its Expunge frees the name with it - which is what lets a library be
created by code that then goes away, and what `MakeLibrary` alone
cannot offer.

The init routine runs while the library is still off the list, so
nothing can open it half-built; it is added only if the init agrees.

**CONTEXT**

- Waits: no, unless `init` does.
- Interrupts: no. It allocates, and `AddLibrary` takes exec's library
  list.
- Locks: none needed.
- Process: a Task will do, unless `init` needs more.

**OWNERSHIP**

The system holds it from here. It goes with `RemLibrary`, or on the last
`CloseLibrary` after something marked it.

**NOTES**

A resource is made the same way and put on the resource list with
`AddResource` instead, which is why no shape of vector table is
required.

**BUGS**

None known.

**SEE ALSO**

`MakeLibrary`, `AddLibrary`, `AddResource`

**EXAMPLES**

```zig
const lib = sys.CreateLibrary(&.{
    .name = "my.library",
    .version = 1,
    .data_size = @sizeOf(MyBase),
    .vectors = &my_vectors,
    .init = &myInit,
}) orelse return;
```

## CreateMemHeader

Lays a MemHeader over a block of memory, without adding it to the system.

**SYNOPSIS**

```zig
fn CreateMemHeader(_: *ExecBase, size: usize, attributes: u32, pri: i8,
    region: *anyopaque, name: ?[*:0]const u8) ?*MemHeader
```

**SINCE**

1.0. LVO -92.

**INPUTS**

- `size` - bytes at `region`, header included.
- `attributes` - what this memory *is*: `MEMF_INTERNAL`, `MEMF_EXTERNAL`,
  `MEMF_DMA`. The allocation options (`MEMF_CLEAR` and the rest) are not
  region attributes and are ignored here.
- `pri` - where the region goes on the memory list. `AllocMem` tries
  higher priorities first, so the memory that should be spent last is
  given the lower number.
- `region` - the block. Aligned up to the header's alignment inside, so an
  unaligned base costs a few bytes rather than failing.
- `name` - what a listing calls it, or null. Not copied: it must outlive
  the region, which for a region named by the kernel is the ROM image.

**RESULT**

The header, which sits at the start of the block, or null when the
block is too small for a header and one chunk.

**BEHAVIOR**

The free space is one chunk covering everything from behind the header,
rounded up to `MEM_BLOCKSIZE`, to the top rounded down - so a region
never hands out a block that straddles its own end.

The region is not on the memory list, so `AllocMem` cannot reach it.
`AddMemList` is both steps; this one exists for memory that is to be cut
up privately, which is what a pool's puddle is.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It touches only the caller's block.
- Locks: none needed. Nothing else knows about this memory yet.
- Process: a Task will do.

**OWNERSHIP**

The header lives in the caller's block, so the two cannot be separated:
freeing the block frees the region.

**NOTES**

This is how exec's own regions are made at boot, and how a pool lays a
header over a puddle - exec's allocator over a smaller arena rather than
a second allocator.

**BUGS**

None known.

**SEE ALSO**

`AddMemList`, `Allocate`, `CreatePool`

**EXAMPLES**

```zig
const mh = sys.CreateMemHeader(block_size, exec.MEMF_INTERNAL,
    0, block, "scratch") orelse return;
```

## CreateMsgPort

Makes a private port that signals the calling task.

**SYNOPSIS**

```zig
fn CreateMsgPort(base: *ExecBase) ?*MsgPort
```

**SINCE**

1.0. LVO -232.

**INPUTS**

None.

**RESULT**

The port, or null if there was no memory or no free signal bit.

**BEHAVIOR**

It allocates the port, takes a signal bit and sets the port to signal
**the calling task** with it - which is why the task that creates a port
is the only one that can usefully wait on it.

The port is private: it has no name and is not on the public list, so
nothing can find it. It is reached by being handed the pointer, which is
what every reply port is.

**CONTEXT**

- Waits: no.
- Interrupts: no. It allocates and takes a signal.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The caller's until `DeleteMsgPort`, which must be called **by the same
task**, since the signal bit is that task's.

**BUGS**

None known.

**SEE ALSO**

`DeleteMsgPort`, `AddPort`, `AllocSignal`, `CreateIORequest`

**EXAMPLES**

```zig
const port = sys.CreateMsgPort() orelse return;
defer sys.DeleteMsgPort(port);
```

## CreatePool

Makes a pool to take many small blocks from.

**SYNOPSIS**

```zig
fn CreatePool(base: *ExecBase, requirements: u32, puddle_size: usize,
    thresh_size: usize) ?*anyopaque
```

**SINCE**

1.0. LVO -448.

**INPUTS**

- `requirements` - MEMF_* as AllocMem takes them, for every puddle the
  pool goes on to take. MEMF_CLEAR here means every block handed out is
  cleared, not only the first.
- `puddle_size` - what the pool asks the system for at a time. A
  puddle's own header comes out of this, so it must be bigger than one.
- `thresh_size` - a request this big or bigger gets memory of its own
  rather than a share of a puddle. Larger than a puddle can hold is
  taken as the largest it can hold, and 0 means no threshold at all -
  only a request too big for a puddle gets its own.

**RESULT**

The pool, or null: there was no memory, or `puddle_size` was too small
to hold a puddle's header.

**BEHAVIOR**

Nothing is taken from the system yet. The first `AllocPooled` takes the
first puddle.

**CONTEXT**

- Waits: only when memory runs short, as `AllocMem` does.
- Interrupts: no; it allocates.
- Locks: none taken but `AllocMem`'s; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The caller's until `DeletePool`, which frees the pool and everything
still in it. The pool and every puddle it takes are marked as the
caller's task's - or the system's, with MEMF_SYSTEM - whichever task's
AllocPooled takes a puddle; the blocks inside a puddle carry no
MemBlock of their own.

**NOTES**

A pool is worth having where the blocks are small and die together. A
pooled block carries no header, so a 24-byte node costs 24 bytes rather
than a whole block more for a size word in front of it.

**BUGS**

None known.

**SEE ALSO**

`DeletePool`, `AllocPooled`, `FreePooled`

**EXAMPLES**

```zig
const pool = sys.CreatePool(exec.MEMF_ANY, 4096, 1024) orelse return;
defer sys.DeletePool(pool);
```

## CreateTask

Allocates a task with a stack of its own, and starts it.

**SYNOPSIS**

```zig
fn CreateTask(base: *ExecBase, name: [*:0]const u8, pri: i8,
    init_pc: TaskFn, stack_size: usize) ?*Task
```

**SINCE**

1.0. LVO -196.

**INPUTS**

- `name` - what the task is called. **Copied** into the task's own
  memory, so the caller's string need not outlive the call.
- `pri` - its priority.
- `init_pc` - where it starts, handed the SDK's `ExecBase`.
- `stack_size` - bytes of stack, or 0 for the default: 16 KiB on the
  32-bit chips, 32 KiB on the 64-bit ones. Rounded up to at least a
  task's smallest.

**RESULT**

The task, already running or ready, or null if there was no memory.

**BEHAVIOR**

The `Task`, its name and its stack are one allocation, so `RemTask`
frees the whole of it in one call - which is what makes this the pair to
use when nothing else owns the task's memory.

As with `AddTask`, a task of higher priority than the caller's runs
before this returns.

**CONTEXT**

- Waits: only when memory runs short, as `AllocMem` does; and it may
  switch.
- Interrupts: no. It allocates.
- Locks: none taken but `AllocMem`'s; no spinlock may be held.
- Process: a Task will do. This makes a Task and not a Process - dos's
  `CreateNewProc` is what makes one of those, and only a Process may
  reach a file system.

**OWNERSHIP**

The task owns its memory and `RemTask` frees it. The caller must not
free anything, and must not use the pointer after the task has ended.

**NOTES**

The pointer is worth only as much as the task's life. A task that ends
on its own leaves the caller holding freed memory, so either the caller
outlives the task or the two arrange something between them.

**BUGS**

None known.

**SEE ALSO**

`AddTask`, `RemTask`, `SetTaskPri`

**EXAMPLES**

```zig
const task = sys.CreateTask("my task", 0, &myTask, 0) orelse return;
```

## Deallocate

Gives a block back to the region it came from, merging it with its free neighbours.

**SYNOPSIS**

```zig
fn Deallocate(_: *ExecBase, mh: *MemHeader, memory_block: ?*anyopaque,
    byte_size: usize) void
```

**SINCE**

1.0. LVO -104.

**INPUTS**

- `mh` - the region the block came from. The wrong region is fatal; so
  is one on the system list, whose free space is FreeMem's (its index,
  since 1.51), and which Allocate hands nothing out of.
- `memory_block` - what `Allocate` answered, or null, which does
  nothing.
- `byte_size` - the size that was allocated. 0 does nothing.

**RESULT**

Nothing.

**BEHAVIOR**

The block is rounded out to `MEM_BLOCKSIZE`, put into the
address-ordered free chain and merged with a free chunk on either side,
so a region that is emptied ends up with one chunk again rather than a
chain of the pieces it was cut into.

Two things are fatal rather than ignored, because both mean memory is
already being handed to two owners and carrying on would hide that until
somewhere else:

**Outside the region.** The block is not between the region's bounds.

**Freed twice.** The block overlaps free memory - a chunk below it
reaches into it, or the chunk above starts before its end.

**CONTEXT**

- Waits: no.
- Interrupts: only on a region the interrupt owns outright.
- Locks: none taken. The region's lock is the caller's, as with `Allocate`.
- Process: a Task will do.

**OWNERSHIP**

The memory is the region's again and must not be touched.

**NOTES**

A block outside the region, or one that overlaps free memory, stops the
machine: either is a caller that has lost track of its memory, and
carrying on would hand the same bytes out twice.

**BUGS**

None known.

**SEE ALSO**

`Allocate`, `FreeMem`

**EXAMPLES**

```zig
sys.Deallocate(mh, block, 256);
```

## Debug

Stops the machine and gives the console to the ROM debugger.

**SYNOPSIS**

```zig
fn Debug(base: *ExecBase, flags: u32) void
```

**SINCE**

1.0. LVO -476.

**INPUTS**

- `flags` - none are defined; 0.

**RESULT**

Nothing. It comes back when the debugger is told to go on, with the
machine as it was found - the interrupt level included.

**BEHAVIOR**

Interrupts are masked for as long as the debugger has the machine, so
nothing else runs: no task switch, no timer, no driver. It allocates
nothing, opens nothing and calls through no jump table, because a
debugger that needs a working system is no use when the system is
what stopped working.

It talks on both raw ports at once - UART0 and the chip's own USB
port - and takes a character from whichever has one, because which
cable is plugged in is not something a stopped machine can ask.

Once it has the machine it moves to a stack of its own, so a caller's
stack that ran past its end, or has little room left, carries none of
its work; one that does not look sound is said so. Among its commands
are exec's lists - the tasks, libraries, devices, resources, public
ports and semaphores, and which task holds which semaphore - read the
way `s3>` reads them but with none of their locks taken, since the code
it stopped may hold one, and every node checked before it is followed.

**CONTEXT**

- Waits: never. It spins on the ports.
- Interrupts: it may be called from one, and from a trap.
- Locks: none needed; nothing else runs while it has the machine.
- Process: any task, or none at all.

**NOTES**

A dead-end alert offers the debugger for a few seconds before it
halts, and a breakpoint, a watchpoint or a step set in it comes back
to it: the other ways in.

**SEE ALSO**

`Alert`, `AlertAt`, `ReadLog`

**EXAMPLES**

```zig
if (something_impossible) sys.Debug(0);
```

## DeleteIORequest

Frees a request from `CreateIORequest`.

**SYNOPSIS**

```zig
fn DeleteIORequest(base: *ExecBase, io: ?*IORequest) void
```

**SINCE**

1.0. LVO -368.

**INPUTS**

- `io` - one from `CreateIORequest`, or null, which does nothing.

**RESULT**

Nothing.

**BEHAVIOR**

The size is read from the request itself, so the caller need not
remember it.

**Its device must be closed first**, and nothing may still be
outstanding on it: a device holding a freed request writes into memory
that is now someone else's.

**CONTEXT**

- Waits: no.
- Interrupts: no. It frees memory.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The memory is the system's again.

**BUGS**

None known.

**SEE ALSO**

`CreateIORequest`, `CloseDevice`

**EXAMPLES**

```zig
defer sys.DeleteIORequest(io);
```

## DeleteMsgPort

Frees a port from `CreateMsgPort`, and its signal bit.

**SYNOPSIS**

```zig
fn DeleteMsgPort(base: *ExecBase, port: ?*MsgPort) void
```

**SINCE**

1.0. LVO -236.

**INPUTS**

- `port` - one from `CreateMsgPort`, or null, which does nothing.

**RESULT**

Nothing.

**BEHAVIOR**

The signal bit goes back and the memory with it.

**A public port must be removed with `RemPort` first**, and any messages
still queued replied, since neither is done here - freeing a port with
messages on it loses them, and their senders wait for ever.

**CONTEXT**

- Waits: no.
- Interrupts: no. It frees memory and a signal.
- Locks: none needed.
- Process: a Task will do, and it must be **the task that created it**.

**OWNERSHIP**

The memory is the system's again.

**BUGS**

None known.

**SEE ALSO**

`CreateMsgPort`, `RemPort`, `FreeSignal`

**EXAMPLES**

```zig
defer sys.DeleteMsgPort(port);
```

## DeletePool

Frees everything a pool holds, and the pool with it.

**SYNOPSIS**

```zig
fn DeletePool(base: *ExecBase, pool_handle: ?*anyopaque) void
```

**SINCE**

1.0. LVO -452.

**INPUTS**

- `pool_handle` - what CreatePool answered, or null, which does nothing.

**RESULT**

Nothing.

**BEHAVIOR**

Every puddle goes back to the system. Nothing needs to have been freed
first, and no block in the pool may be touched afterwards.

**CONTEXT**

- Waits: for the pool's lock while another task is in the pool.
- Interrupts: no; it frees memory.
- Locks: takes the pool's own lock, and lets it go before the pool is
  freed; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Every puddle goes back to the system, and nothing the pool handed out
may be touched again.

**BUGS**

None known.

**SEE ALSO**

`CreatePool`, `FreePooled`

## DetachLibrary

Takes a library or device off exec's list.

**SYNOPSIS**

```zig
fn DetachLibrary(base: *ExecBase, library: *Library) void
```

**SINCE**

1.6. LVO -532.

**INPUTS**

- `library` - the library or device going: its own base, from inside
  its Expunge vector.

**RESULT**

Nothing.

**BEHAVIOR**

It is the step an Expunge vector takes once it has decided to go, before
it frees its memory. exec runs that vector with nothing of its own held
(library/_library.zig), so the vector may close what it opened; the
list is changed here, under exec's library list.

One not on a list - never added, or detached already - is left alone,
so an init that failed before `AddLibrary` may share the Expunge's code.
A detached node's links are cleared, which is what says so.

exec reads from the library being off its list afterwards that it went.

**CONTEXT**

- Waits: for exec's library list while another task holds it.
- Interrupts: no. It takes a semaphore.
- Locks: takes exec's library list, a semaphore; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The library is no longer the system's: nobody can find or open it, and
its memory is the Expunge's to free.

**NOTES**

Only from the library's own Expunge vector, which exec has called. A
library taken off its list any other way is still expected to be
there by everyone who has it open.

**BUGS**

None known.

**SEE ALSO**

`RemLibrary`, `RemDevice`, `AddLibrary`

**EXAMPLES**

```zig
fn expunge(lib: *Library) callconv(.c) ?*anyopaque {
    if (lib.open_cnt != 0) {
        lib.flags |= LIBF_DELEXP;
        return null;
    }
    const base: *MyBase = @fieldParentPtr("lib", lib);
    const sys = base.sys_base;
    sys.DetachLibrary(lib);
    sys.FreeMem(@ptrFromInt(@intFromPtr(lib) - lib.neg_size), @as(usize, lib.neg_size) + lib.pos_size);
    return null;
}
```

## Disable

Masks every interrupt until the matching `Enable`.

**SYNOPSIS**

```zig
fn Disable(base: *ExecBase) void
```

**SINCE**

1.0. LVO -140.

**INPUTS**

None.

**RESULT**

Nothing.

**BEHAVIOR**

It nests, and the state from before the **outermost** Disable is what
the outermost Enable puts back - so a Disable/Enable pair inside an
interrupt leaves interrupts masked, which is what they already were.

It guards what interrupts themselves touch: the interrupt vectors, the
server chains and the software interrupt queues. What only tasks touch
has locks of its own - exec's lists each theirs - and Disable is
heavier than any of them because it stops the machine responding to
its hardware.

**The task lists are not among them.** Each core's ready and wait
lists, the state and signals of the tasks on them, and its running
task are under that core's own lock, which `LockCoreTasks` takes and
the calls that move a task take for themselves: a `Signal` waits for
no interrupt handler, and a core choosing what to run next waits for
no Disable.

**Every core.** The outermost Disable takes the system's interrupt
lock, which the dispatch of an interrupt number and of the software
interrupts takes as well. So while a task is inside Disable no
interrupt runs on any core and no task on another core gets into
Disable: a core that wants the lock waits for it with its own
interrupts masked.

**CONTEXT**

- Waits: no. Never `Wait` while holding it: what it guards is not
  guarded across the wait.
- Interrupts: safe, and the nesting is what makes it so.
- Locks: none. Disable and a spinlock are separate: neither implies the
  other. Task switching is not stopped by Disable itself, except that a
  switch cannot be delivered while interrupts are masked.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The caller owes an `Enable`.

**NOTES**

Hold it for as short a span as will do. Every interrupt the machine has
is late by however long it is held - on both cores - and on this board
that includes the panel's refill, which has 460 microseconds to do 230
microseconds of work before the picture tears.

The count starts at -1, so one Disable brings it to 0, which is the
point at which the state to be put back is saved.

**BUGS**

None known.

**SEE ALSO**

`Enable`, `AcquireLock`, `Cause`

**EXAMPLES**

```zig
sys.Disable();
defer sys.Enable();
```

## DoIO

Does one I/O request and waits for it to finish.

**SYNOPSIS**

```zig
fn DoIO(base: *ExecBase, io: *IORequest) i32
```

**SINCE**

1.0. LVO -328.

**INPUTS**

- `io` - a request on an open device, with its command and arguments
  filled in.

**RESULT**

The request's error: 0 for success, a negative `IOERR_*` or a device's
own code otherwise. `IOERR_OPENFAIL` if the device is not open.

**BEHAVIOR**

It asks for a quick answer by setting `IOF_QUICK`, and the device
decides. The other flags are the command's and are left as they are:

**Finished inside BeginIO.** The flag is still set, no message was sent,
and the error is read straight out of the request. Nothing waits and
nothing is queued - which is what lets a short transfer cost no more
than a function call.

**Finished later.** The device cleared the flag and kept the request,
and this waits with `WaitIO`.

The error starts as `IOERR_OPENFAIL`, so a device that answers without
setting it reports failure rather than a false success.

**CONTEXT**

- Waits: **usually** - only a request the device finished inside BeginIO
  comes back without waiting, and which those are is the device's to
  say, not the caller's to rely on.
- Interrupts: no. It may wait.
- Locks: no spinlock may be held: it may wait, and a device's work may reach
  a handler.
- Process: a Task will do, unless the device wants more.

**OWNERSHIP**

The request is the device's until this returns, and the caller's again
afterwards. Its buffers must stay put and untouched for that time.

**NOTES**

The request needs a reply port for the slow path. A request with none
that the device does not finish quickly cannot be waited for.

A request used again still carries the flags it was last given: set
them for each command that takes any.

The error starts as `IOERR_OPENFAIL`, so a device that answers without
setting it reports a failure rather than a false success.

**BUGS**

None known.

**SEE ALSO**

`SendIO`, `WaitIO`, `CheckIO`, `AbortIO`

**EXAMPLES**

```zig
io.command = CMD_WRITE;
io.data = buf.ptr;
io.length = buf.len;
if (sys.DoIO(@ptrCast(io)) != 0) return error.WriteFailed;
```

## Enable

Unmasks interrupts again, and takes any task switch that came due.

**SYNOPSIS**

```zig
fn Enable(base: *ExecBase) void
```

**SINCE**

1.0. LVO -144.

**INPUTS**

None.

**RESULT**

Nothing.

**BEHAVIOR**

Only the outermost Enable unmasks, and it restores the state from before
the outermost Disable rather than simply enabling - so this never turns
interrupts on in a context that had them off. It lets the system's
interrupt lock go first, so the other cores' interrupts and Disables
come in again - unless what holds it is the handler this runs inside,
which keeps it until its chain is done, or the task lost it across a
wait, in which case there is nothing to let go.

A switch asked for while interrupts were masked - by a `Signal` or an
`AddTask` from inside one - is taken here, so like `ReleaseLock` this is
a point at which the caller may lose the processor.

**CONTEXT**

- Waits: no, but it may switch.
- Interrupts: safe. Inside one, the nesting means it does not unmask.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`Disable`, `ReleaseLock`

**EXAMPLES**

```zig
sys.Disable();
defer sys.Enable();
```

## EndSystemMemory

Ends a `BeginSystemMemory`.

**SYNOPSIS**

```zig
fn EndSystemMemory(base: *ExecBase) void
```

**SINCE**

1.11. LVO -552.

**INPUTS**

None.

**RESULT**

Nothing.

**BEHAVIOR**

The calling task's count (`Task.system_memory_nest`) goes down by one;
at 0 what it allocates is its own again. Without a `BeginSystemMemory`
to end it does nothing.

**CONTEXT**

- Waits: no.
- Interrupts: no: it is the calling task's.
- Locks: none taken, none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands: blocks allocated inside the pair stay the
system's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`BeginSystemMemory`

**EXAMPLES**

```zig
sys.BeginSystemMemory();
defer sys.EndSystemMemory();
```

## Enqueue

Puts a node on a list in priority order.

**SYNOPSIS**

```zig
fn Enqueue(base: *ExecBase, list: *List, node: *Node) void
```

**SINCE**

1.0. LVO -84.

**INPUTS**

- `list` - a list already in priority order. On a list that is not, the
  result is not ordered either: this places one node, it does not sort.
- `node` - the node to add, its `pri` already set. Not already on a list.

**RESULT**

Nothing.

**BEHAVIOR**

It walks from the head and goes in behind every node of the same or
higher priority - so equal priorities keep the order they were added in,
first in nearer the head. That fairness is what makes a ready queue of
equal-priority tasks round-robin rather than starving the later ones.

Highest priority at the head is why `FindName` answering the first match
answers the best one.

**CONTEXT**

- Waits: no.
- Interrupts: safe in itself; the caller's locking is what decides.
- Locks: none taken here; the caller holds whatever guards the list.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The list now holds the node.

**NOTES**

It walks the list, so it is the one list call whose cost grows with the
list's length.

It goes in behind every node of the same or higher priority, so equal
priorities keep the order they arrived in - which is what makes a ready
queue of equal tasks round-robin.

**BUGS**

None known.

**SEE ALSO**

`AddTail`, `FindName`, `AddLibrary`, `AddIntServer`

**EXAMPLES**

```zig
node.pri = 10;
sys.Enqueue(&list, &node);
```

## FindName

Finds the first node of a list with a given name.

**SYNOPSIS**

```zig
fn FindName(_: *ExecBase, list: *List, name: [*:0]const u8) ?*Node
```

**SINCE**

1.0. LVO -48.

**INPUTS**

- `list` - the list to walk. Any exec list; the system's own are reached,
  locked, with `LockExecList`.
- `name` - what to match. Compared exactly, case included.

**RESULT**

The node, or null if no node of that name is on the list. A node with no
name is skipped rather than matched against.

**BEHAVIOR**

It walks from the head and answers the first match, so where two nodes
share a name the one nearer the head wins - which on a list kept by
priority is the higher-priority one. That is how a library or a device
is replaced by adding a better one in front of it.

To find the second match, carry on from the node this answered rather
than calling again.

**CONTEXT**

- Waits: no.
- Interrupts: safe in itself. On a system list, only if the caller can
  be sure nothing is changing it, which from an interrupt it cannot.
- Locks: none taken here; the caller holds whatever guards the list - for
  exec's own, `LockExecList` takes it.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The node belongs to whatever put it on the list,
and is only worth the pointer for as long as the lock is held.

**NOTES**

Case matters. A name that is typed by a user is matched somewhere else,
with utility.library's `Stricmp`, before it reaches this.

**BUGS**

None known.

**SEE ALSO**

`Enqueue`, `LockExecList`, `FindPort`, `FindSemaphore`

**EXAMPLES**

```zig
const devices = sys.LockExecList(EXECLIST_DEVICES).?;
const found = sys.FindName(devices, "timer.device") != null;
sys.UnlockExecList(EXECLIST_DEVICES);
```

## FindPort

Finds a public port by name.

**SYNOPSIS**

```zig
fn FindPort(base: *ExecBase, name: [*:0]const u8) ?*MsgPort
```

**SINCE**

1.0. LVO -228.

**INPUTS**

- `name` - the port's name, matched exactly, case included.

**RESULT**

The port, or null if there is none of that name.

**BEHAVIOR**

**The port may go away as soon as the search is over**: this call
looks under exec's port lock and lets it go, and the owner may take
the port off and delete it before anything is sent to it. A message
for a port known by its name goes with `SafePutToPort`, which finds
and sends under one hold of the lock; this answers whether a port is
there, and a port a caller keeps a use of by an agreement with its
owner.

**CONTEXT**

- Waits: no.
- Interrupts: no. It takes exec's port lock for the search.
- Locks: takes exec's port lock for the search. The port may be removed the
  moment it is let go.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`SafePutToPort`, `AddPort`, `PutMsg`, `FindName`

**EXAMPLES**

```zig
// The server that made "my.port" keeps it there while it runs.
const port = sys.FindPort("my.port") orelse return;
sys.PutMsg(port, &msg);
```

## FindResident

Finds a resident module by name.

**SYNOPSIS**

```zig
fn FindResident(base: *ExecBase, name: [*:0]const u8) ?*const Resident
```

**SINCE**

1.0. LVO -352.

**INPUTS**

- `name` - the tag's name, matched exactly.

**RESULT**

The tag, or null if there is none of that name.

**BEHAVIOR**

Where two tags share a name the boot scan kept only the higher version,
so this answers that one and there is no second to find.

**CONTEXT**

- Waits: no.
- Interrupts: safe. **The list does not change after the boot scan**,
  which is why this needs no lock at all.
- Locks: none needed, for the same reason.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The tag is in the ROM image and outlives
everything.

**NOTES**

This is how dos finds a handler: a device node names its handler, and
the first use looks the tag up here rather than loading anything.

**BUGS**

None known.

**SEE ALSO**

`InitResident`, `InitCode`, `ResModules`

**EXAMPLES**

```zig
const tag = sys.FindResident("con-handler") orelse return;
```

## FindSemaphore

Finds a public semaphore by name.

**SYNOPSIS**

```zig
fn FindSemaphore(base: *ExecBase, name: [*:0]const u8) ?*SignalSemaphore
```

**SINCE**

1.0. LVO -264.

**INPUTS**

- `name` - the semaphore's name, matched exactly.

**RESULT**

The semaphore, or null if there is none of that name.

**BEHAVIOR**

As with `FindPort`, the semaphore may go away as soon as the search is
over: what keeps it there until the caller has obtained it is the
protocol of the program that made it - one that removes it only once
it holds it itself, and nobody waits for it any more.

**CONTEXT**

- Waits: no.
- Interrupts: no. It takes exec's semaphore lock for the search.
- Locks: takes exec's semaphore lock for the search. The semaphore may be
  removed the moment it is let go: the protocol of the program that made it
  is what keeps it there until the caller has obtained it.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated, and nothing is obtained.

**BUGS**

None known.

**SEE ALSO**

`AddSemaphore`, `ObtainSemaphore`, `FindPort`

**EXAMPLES**

```zig
// The program that made "my.lock" keeps it there while it runs.
const sem = sys.FindSemaphore("my.lock") orelse return;
sys.ObtainSemaphore(sem);
defer sys.ReleaseSemaphore(sem);
```

## FindTask

Finds a task by name, or answers the calling task.

**SYNOPSIS**

```zig
fn FindTask(base: *ExecBase, name: ?[*:0]const u8) ?*Task
```

**SINCE**

1.0. LVO -168.

**INPUTS**

- `name` - the task's name, matched exactly; or **null, which answers
  the running task** without searching anything.

**RESULT**

The task, or null if no task of that name exists.

**BEHAVIOR**

The running task is checked first, then the ready and waiting lists -
which is what makes the null case free and the named case a search of
every task there is. A named search looks at what runs on every other
core, and at each core's lists in turn.

A task one core takes over from another is on neither core's lists for
a moment. A search that finds nothing while such a move was under way
searches again, so a task that exists is always found, whichever core
it is moving to.

**CONTEXT**

- Waits: no.
- Interrupts: the null case only, and even then the answer is whichever
  task was interrupted. A named search takes the task lists' lock.
- Locks: takes the task lists' lock, since a search walks them.
- Process: a Task will do. `FindTask(null)` is also how code finds out
  whether it is a task or a process, from the node's type.

**OWNERSHIP**

Nothing is allocated. The pointer is only good while the task exists,
and nothing here stops it ending the moment the lock is let go - which
is why a task is usually found in order to `Signal` it immediately.

**NOTES**

Two tasks may share a name, and then which one is answered is not worth
relying on. dos gives each shell process a number in its name for that
reason, and finds its own with `FindCliProc` rather than by name.

**BUGS**

None known.

**SEE ALSO**

`AddTask`, `Signal`, `FindPort`

**EXAMPLES**

```zig
const me = sys.FindTask(null).?;
if (sys.FindTask("timer.device")) |t| sys.Signal(t, 1 << sig);
```

## FindTaskById

Finds a task by its number.

**SYNOPSIS**

```zig
fn FindTaskById(base: *ExecBase, id: u32) ?*Task
```

**SINCE**

1.46. LVO -620.

**INPUTS**

- `id` - a task's number (`Task.id`), as `C:dbg/Tasks`, `s3> tasks`
  and the memory listings show it.

**RESULT**

The task, running, ready or waiting, on whichever core; null when no
task has that number.

**BEHAVIOR**

The caller's own task is looked at first, then each core in turn under
that core's lists: the task it runs, its ready tasks and its waiting
ones. The caller's interrupts are masked while it holds a core's lists.
A number is given to one task only and never again, so a task found is
the one meant, not a later one that took its place.

**CONTEXT**

- Waits: no.
- Interrupts: never.
- Locks: takes each core's lists in turn; the caller holds none.
- Process: a Task will do.

**OWNERSHIP**

The task is its own: it may end as soon as the call returns, as one
FindTask answers may.

**NOTES**

The cores' lists are taken one after another, not at once, and a task
moving to another core is on neither core's lists for a moment: when
the walk finds nothing and a move was under way at its start or begun
since, it is made again. So a task that is there is found, and null
means there was none.

**BUGS**

None known.

**SEE ALSO**

`FindTask`, `GetTaskSpot`, `KillTask`

**EXAMPLES**

```zig
if (sys.FindTaskById(12)) |task| {
    // task.name()
}
```

## FlushMemory

Frees all the memory that can be freed.

**SYNOPSIS**

```zig
fn FlushMemory(base: *ExecBase, hook: ?*FlushHook) usize
```

**SINCE**

1.43. LVO -608.

**INPUTS**

- `hook` - told of each library and device nobody has open: with
  `FLUSH_EXPUNGING` and its name before its Expunge runs, then with
  `FLUSH_GONE` or `FLUSH_KEPT` and no name - the name may have gone
  with the module. Null for nothing told.

**RESULT**

How many more bytes are free than before (`AvailMem(MEMF_ANY)` after
less before; 0 when other tasks took more meanwhile).

**BEHAVIOR**

Every low-memory handler is asked, highest priority first, with
`MEMHF_FLUSH` set: no allocation is waiting, so a handler frees all it
can rather than one thing at a time. One that answers `MEM_TRY_AGAIN`
is asked again with `MEMHF_RECYCLE` until it answers otherwise. exec's
own handler tries each library and device nobody has open, pinned or
is expunging once - one that refuses stays, one whose lock is held by
someone is passed over - and diskfont.library's lets go of the fonts
nobody uses.

**CONTEXT**

- Waits: for the memory handlers' semaphore while another task runs
  them, and for whatever an Expunge waits for - a device's task to
  end.
- Interrupts: no.
- Locks: takes the memory handlers' semaphore; the hook runs holding
  it and the module's own lock. No spinlock may be held.
- Process: a Task will do; the hook runs on it.

**OWNERSHIP**

Nothing is allocated. The hook is the caller's and is only called
during the call.

**NOTES**

The hook is told before a module's Expunge runs, so a module whose
Expunge never comes back is the last one it was told of. It may print:
it holds no lock its output needs, unless what it prints through is
the module being expunged. It must not wait for a task that needs
memory there is none of: the handlers' semaphore is held.

**BUGS**

exec's handler remembers up to 16 modules that refused or were busy
in one call; past that, the rest are left where they are.

**SEE ALSO**

`AddMemHandler`, `AvailMem`, `AllocMem`, `RemLibrary`

**EXAMPLES**

```zig
const freed = sys.FlushMemory(null);
```

## FreeMem

Gives memory back to the system.

**SYNOPSIS**

```zig
fn FreeMem(base: *ExecBase, memory_block: ?*anyopaque,
    byte_size: usize) void
```

**SINCE**

1.0. LVO -112.

**INPUTS**

- `memory_block` - what `AllocMem` answered, or null, which does
  nothing so that a cleanup path need not test it.
- `byte_size` - **the size that was allocated**, not the size that was
  used. 0 does nothing.

**RESULT**

Nothing.

**BEHAVIOR**

The region holding that address is found on the memory list, the
block's MemBlock is checked, and the block goes back to the region with
its MemBlock, joined with the free space on either side at once (since
1.51). A block in no region at all is fatal: it is either an address
that was never allocated or one already freed and handed to someone
else, and both are worth stopping for.

**A small block is kept by the core** it is given back on (since 1.51):
up to 4 KiB on a 64-bit chip (1 KiB in 1.51), 248 bytes on a 32-bit
one, of the first region on the list, not private and not walled,
while neither memory debugging nor the trace is on. It stays in use
to the region, its owner `MEMOWNER_SPARE`, until AllocMem hands it
out again - free memory to `AvailMem` meanwhile. Freed once more, it is refused as not in use.

**A block with a wall** - allocated while memory debugging was on - has
it checked first: one written past its end is freed all the same, and
told with a line on the system log and a recoverable alert,
`AN_MemWall`. While memory debugging is on, the freed memory is filled
with `MEM_PATTERN_FREED`.

**A block that is not in use, or a size that is not the block's, is
refused**: the block is left as it is, a line naming it goes to the
system log - for a size, with both sizes and the owner - and a
recoverable alert is raised: `AN_FreeTwice` for a block freed already
(or whose MemBlock was written over), `AN_BadFreeSize` for the size. Freeing either size could
give away memory still in use; leaving the block costs only its bytes.

**CONTEXT**

- Waits: no, unless the block is refused: the alert is shown on the
  display, and waits there for an answer or a few seconds.
- Interrupts: no. It takes exec's memory lock, around the search and
  the free.
- Locks: takes exec's memory lock, and lets go of it before an alert.
- Process: a Task will do.

**OWNERSHIP**

The memory is the system's again and must not be touched.

**NOTES**

The size is the one asked of AllocMem, or anything that rounds up to
the same multiple of `MEM_BLOCKSIZE`. Part of a block cannot be given
back.

A block in no region stops the machine: it is a caller freeing memory
the system never gave out.

**BUGS**

None known.

**SEE ALSO**

`AllocMem`, `FreeVec`, `Deallocate`

**EXAMPLES**

```zig
defer sys.FreeMem(buf, 1024);
```

## FreePooled

Gives a block from `AllocPooled` back to its pool.

**SYNOPSIS**

```zig
fn FreePooled(base: *ExecBase, pool_handle: ?*anyopaque,
    memory_block: ?*anyopaque, byte_size: usize) void
```

**SINCE**

1.0. LVO -460.

**INPUTS**

- `pool_handle` - the pool it came from, or null, which does nothing.
- `memory_block` - the block, or null, which does nothing.
- `byte_size` - **what was asked for**. A pooled block carries no
  header saying how big it is, which is the point of a pool, so this
  number is how the pool knows.

**RESULT**

Nothing.

**BEHAVIOR**

The space goes back to its puddle and is merged with what is free
either side of it, so the next request can have it. An ordinary puddle
stays with the pool even when nothing is left in it; `DeletePool` is
how memory goes back to the system.

**CONTEXT**

- Waits: for the pool's lock while another task uses the pool.
- Interrupts: no.
- Locks: takes the pool's own lock; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The space is the pool's again and must not be touched.

**NOTES**

A block in none of the pool's puddles stops the machine: it is a caller
freeing into the wrong pool, and by the time it is noticed the heap is
already wrong - the same answer `FreeMem` gives to a block freed twice.

The size is the caller's word and nothing checks it: a pooled block
keeps no record of its size, which is what makes a pool cost nothing
per block. A size that runs into free space stops the machine as a
double free does; one that is too small leaves the rest of the block
taken until `DeletePool`, and one that is too big frees whatever lies
after the block.

**BUGS**

None known.

**SEE ALSO**

`AllocPooled`, `DeletePool`

## FreeSignal

Gives a signal bit back.

**SYNOPSIS**

```zig
fn FreeSignal(base: *ExecBase, signal_num: i8) void
```

**SINCE**

1.0. LVO -192.

**INPUTS**

- `signal_num` - a bit from `AllocSignal`. Out of range does nothing, so
  a failed allocation's -1 may be passed on without testing.

**RESULT**

Nothing.

**BEHAVIOR**

The bit is free to be allocated again. Whether it is currently *set* is
not looked at, so anything still signalling it will set a bit its next
owner did not expect - which is why what signals it is taken down first.

**CONTEXT**

- Waits: no.
- Interrupts: no - it is the running task's bits.
- Locks: none needed.
- Process: a Task will do, and it must be **the task that allocated
  it**.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`AllocSignal`, `DeleteMsgPort`

**EXAMPLES**

```zig
defer sys.FreeSignal(bit);
```

## FreeVec

Gives back memory from `AllocVec` or `AllocMem`, whose size it knows.

**SYNOPSIS**

```zig
fn FreeVec(base: *ExecBase, memory_block: ?*anyopaque) void
```

**SINCE**

1.0. LVO -296.

**INPUTS**

- `memory_block` - what `AllocVec` or `AllocMem` answered, or null,
  which does nothing.

**RESULT**

Nothing.

**BEHAVIOR**

The size is read from the block's MemBlock and `FreeMem` is called with
it, which gives the block back, MemBlock included - or refuses a block
that is not in use, as it refuses any.

**CONTEXT**

- Waits: no, unless `FreeMem` refuses the block and alerts.
- Interrupts: no. `FreeMem` takes exec's memory lock.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The memory is the system's again.

**NOTES**

Only on a block from `AllocVec` or `AllocMem`: anything else has no
MemBlock in front, and `FreeMem` refuses it unless what is there
happens to look like one.

**BUGS**

None known.

**SEE ALSO**

`AllocVec`, `FreeMem`

**EXAMPLES**

```zig
defer sys.FreeVec(buf);
```

## GetMsg

Takes the oldest message off a port, without waiting.

**SYNOPSIS**

```zig
fn GetMsg(base: *ExecBase, port: *MsgPort) ?*Message
```

**SINCE**

1.0. LVO -208.

**INPUTS**

- `port` - the caller's own port.

**RESULT**

The message, or null if the queue is empty.

**BEHAVIOR**

It never waits, which is what makes the drain loop right: a signal may
stand for any number of messages, so what follows a wakeup is `while
(GetMsg())` and not one `GetMsg` per signal.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It takes exec's port lock, which masks the core's
  interrupts - which is how a port with `PA_SOFTINT` is drained.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The message is the receiver's until it replies. If it has a reply port
it must be replied, or the sender waits for ever.

**NOTES**

The list is taken from under the port lock, because an interrupt may be
putting a message on it.

**BUGS**

None known.

**SEE ALSO**

`PutMsg`, `ReplyMsg`, `WaitPort`

**EXAMPLES**

```zig
_ = sys.Wait(mask);
while (sys.GetMsg(port)) |msg| {
    // ... deal with it ...
    sys.ReplyMsg(msg);
}
```

## GetTaskSpot

Where a task stands: its instruction, its stack pointer and the calls it came through.

**SYNOPSIS**

```zig
fn GetTaskSpot(base: *ExecBase, task: *Task, spot: *TaskSpot) bool
```

**SINCE**

1.46. LVO -612.

**INPUTS**

- `task` - the task to look at; not the caller. It may have ended
  since the caller found it.
- `spot` - filled in: `pc`, `sp`, `link`, the return addresses in
  `calls` and how many in `depth`, the ROM's ones in `in_rom`, and the
  core it ran on in `core`.

**RESULT**

True with `spot` filled in; false, `spot` empty, for the caller itself
and for a task that has ended or is being taken away. True with only
`core` set and `pc` 0 for a task running on a core that holds its
interrupts off: it is not read.

**BEHAVIOR**

A task that is not running - waiting, ready, held by a failure - is
read from the context its last switch saved: `pc` is where it goes on
once it runs again, which for a task that waits is inside `Wait`, and
`calls` say who waits. A task running on another core is read there,
at that core's next exception exit, as the exception saved it, and
runs on as if nothing had asked; `core` names that core. The caller
spins for that answer, an interrupt of that core away, and looks again
when the task left that core first. A core that does not answer within
100 ms holds its interrupts off - the task runs inside Disable, or
spins for a lock with its interrupts masked - and the request is taken
back: the spot names the core, and nothing of the task.

The task is looked for on the lists of the core it names before
anything of it is read, so one that has ended since the caller found
it - its memory given back, perhaps another's - answers false.

The calls are found up the task's frame pointers, from the frame `pc`
is in, and none is read outside the task's stack; `link` is the
return address the CPU keeps in a register, which a function that has
made no frame of its own returns to. The ROM's addresses are marked in
`in_rom` - bit 0 `pc`, bit 1 `link`, bit 2 + i `calls[i]` - and any
other is in a file loaded from disk: dos's `FindLoadedCode` names it.

**CONTEXT**

- Waits: no; it spins for a running task until its core has read it,
  100 ms at most.
- Interrupts: never.
- Locks: takes the task's core's lists for the moment of the reading;
  the caller holds none (`LockCoreTasks` included).
- Process: a Task will do.

**OWNERSHIP**

`spot` is the caller's; the addresses in it are the task's code, named
for as long as that code stays loaded.

**NOTES**

What it answers is a moment: the task may be elsewhere by the time the
caller reads it. Asked several times, a task that loops shows the same
few places, and one that waits the same one each time.

**BUGS**

On the ESP32-S3 a task's frames are in its register windows until it
switches, so `calls` stays empty there: `pc` and `link` are all it
gets. Code built without frame pointers ends the chain early.

**SEE ALSO**

`KillTask`, `CoreTask`, `LockCoreTasks`, dos's `FindLoadedCode`

**EXAMPLES**

```zig
var spot = exec.TaskSpot{};
if (sys.GetTaskSpot(task, &spot)) {
    // spot.pc, then spot.calls[0..spot.depth], innermost first
}
```

## GetTimeBase

Tells how many times a second the machine's counter counts.

**SYNOPSIS**

```zig
fn GetTimeBase(base: *ExecBase) u64
```

**SINCE**

1.41. LVO -596.

**INPUTS**

None.

**RESULT**

The counter's rate in Hertz. Never 0.

**BEHAVIOR**

Every machine has one counter that runs from its start at a fixed
rate, which `sdk.hardware.systimer` reads: the core's timestamp
counter on an x86-64 machine, the time register on a RISC-V one, the
generic timer's count on an AArch64 one (`systimer.read`), unit 0 of
SYSTIMER on the ESP32s (`systimer.readUnit0`). This is that counter's
rate: a count divided by it is seconds since the machine came up.

The rate is the kernel's to know. On the ESP32s it is the chip's own
and never other. On the 64-bit machines the kernel learns it as it
starts - from the board's list, from the timer itself, or by timing
the counter against another clock where the core does not say - and
keeps it. A module that reads the counter itself asks here, once, and
counts with the answer; one that wants the time asks `UptimeUs`.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

Nothing.

**NOTES**

It does not change while the machine runs.

timer.device's `ReadEClock` answers a count and its rate in one, for
whoever has the device open; this needs nothing opened and is there
before timer.device is.

**BUGS**

None known.

**SEE ALSO**

`CoreCount`, timer.device's `ReadEClock`

**EXAMPLES**

```zig
// Microseconds since the machine came up, in a driver on the disk of
// a 64-bit machine.
const rate = sys.GetTimeBase();
const micros = sdk.hardware.systimer.read() / (rate / 1_000_000);
```

## HoldOtherCores

Holds the other cores still until `ReleaseOtherCores`.

**SYNOPSIS**

```zig
fn HoldOtherCores(base: *ExecBase) void
```

**SINCE**

1.4. LVO -508.

**INPUTS**

None.

**RESULT**

Nothing: when it returns, every other core is parked.

**BEHAVIOR**

Each other core is asked with its cross-core interrupt and parks in
internal RAM with its interrupts masked, calling nothing, so that none
of its instructions and none of its stack reach the caches or PSRAM;
this returns once all of them say so. What the caller does next may
suspend the caches - a flash write - or must see the machine still - the
ROM debugger. A core spinning with its interrupts masked parks from its
spin. Two cores holding at once: one wins, the other parks for it first.

With one core running, nothing is done.

**CONTEXT**

- Waits: no - it spins until the others are parked.
- Interrupts: masked by the caller (Disable): an interrupt in between
  would run code the held cores' state may not allow.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The other cores are the caller's until `ReleaseOtherCores`: as short as
a flash page or sector, since they do nothing meanwhile.

**NOTES**

flash.device holds them around every erase and program.

**BUGS**

None known.

**SEE ALSO**

`ReleaseOtherCores`, `Disable`

**EXAMPLES**

```zig
sys.Disable();
sys.HoldOtherCores();
const ok = spiflash.eraseSector(sector);
sys.ReleaseOtherCores();
sys.Enable();
```

## InitCode

Starts every resident module of a start class, highest priority first.

**SYNOPSIS**

```zig
fn InitCode(base: *ExecBase, start_class: u32, version: u32) ?*anyopaque
```

**SINCE**

1.0. LVO -356.

**INPUTS**

- `start_class` - the flag bits a tag must **all** have:
  `RTF_SINGLETASK` before multitasking, `RTF_COLDSTART` for the ordinary
  boot, `RTF_AFTERDOS` once dos.library is up.
- `min_version` - the lowest version to start, or 0 for any.

**RESULT**

SysBase if every one of them started, or null if one failed - and the
rest are then not started at all.

**BEHAVIOR**

Priority order is the machine's boot order, and it is the only thing
sequencing the modules: a driver at a lower priority than the library it
registers with can rely on that library being there.

**A module that fails stops the boot.** For an `RTF_AUTOINIT` tag that
is a dead-end alert (`AG_MakeLib`, the tag's name as its text) rather
than a return, since a library that could not be built leaves
everything above it with nothing to open.

**CONTEXT**

- Waits: whatever the modules do. Cold start runs on the exec task once
  multitasking has started, so a module may wait, allocate and open
  other modules.
- Interrupts: no.
- Locks: **none held.** A module's init runs as its task's code, and takes
  what it needs itself.
- Process: a Task. There is no Process until dos.library is up, which is
  itself a cold-start module.

**OWNERSHIP**

Each module owns what it made.

**BUGS**

None known.

**SEE ALSO**

`InitResident`, `FindResident`

**EXAMPLES**

```zig
_ = sys.InitCode(exec.RTF_AFTERDOS, 0);
```

## InitLock

Makes a spinlock ready: free, named, with its place in the lock order.

**SYNOPSIS**

```zig
fn InitLock(base: *ExecBase, lock: *Lock, name: ?[*:0]const u8, order: u32, flags: u32) void
```

**SINCE**

1.3. LVO -492.

**INPUTS**

- `lock` - the lock, anywhere in memory.
- `name` - what it guards, for the alerts that name it; null for none.
  Kept, not copied.
- `order` - its place in the lock order: from `LOCKORDER_DRIVER` for a
  program's or a driver's own lock, below `LOCKORDER_SYSTEM`, which is
  exec's. It is taken only while every lock the core holds is earlier.
- `flags` - `LOCKF_INTERRUPT` when an interrupt takes it too.

**RESULT**

Nothing.

**BEHAVIOR**

Whatever the lock held before is forgotten: a lock is made ready once,
before anyone takes it.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The lock and its name stay the caller's. A lock is on no list and
needs no taking apart: it may be freed whenever nobody holds it.

**NOTES**

The rules a lock is taken by are in sdk/libs/exec/locks.zig: held for a
few hundred cycles, nothing that may wait called while it is held,
taken in the lock order.

**BUGS**

None known.

**SEE ALSO**

`AcquireLock`, `AttemptLock`, `ReleaseLock`, `InitSemaphore`

**EXAMPLES**

```zig
sys.InitLock(&unit.lock, "mydev unit", sdk.exec.LOCKORDER_DRIVER, sdk.exec.LOCKF_INTERRUPT);
```

## InitResident

Starts one resident module.

**SYNOPSIS**

```zig
fn InitResident(base: *ExecBase, tag: *const Resident,
    seg_list: ?*anyopaque) ?*anyopaque
```

**SINCE**

1.0. LVO -360.

**INPUTS**

- `tag` - the ROM tag, from `FindResident` or found in a loaded image.
- `seg_list` - the module's segments, for a module that was loaded, or
  null for one in the ROM. It is handed to the init routine and kept by
  the library, so that expunging it can give the code back.

**RESULT**

The library, device or resource base for an `RTF_AUTOINIT` tag; whatever
the init routine answered otherwise, or SysBase if it had none. Null if
the tag is not one, or the module refused.

**BEHAVIOR**

**With `RTF_AUTOINIT`**: exec builds the module from the InitTable, puts
the tag's name, type, version and ID string into the base, runs the
table's init routine, and then adds it to the library, device or
resource list according to the tag's type. A refused init has its memory
freed before returning.

**Without it**: the tag's init routine is called with `seg_list` and
SysBase, and does whatever it likes - starting a process, for instance,
which is what a dos handler's tag does.

exec's own tag is refused: exec is built once, by the bootstrap, before
there is anything to build it with.

The init routine runs inside `BeginSystemMemory`: what a module
allocates while it is made - its base, its tables, the state it keeps -
is the system's, not the task's that happened to ask for it.

**CONTEXT**

- Waits: whatever the module does.
- Interrupts: no. It allocates.
- Locks: none taken, none needed.
- Process: a Task will do, unless the module wants more.

**OWNERSHIP**

The module owns itself from here and goes on its expunge.

**NOTES**

This is the call that makes a module loaded from a disk no different
from one in the ROM: ramlib loads the file, finds the tag in it and
calls this, and what comes out is on the same list as everything else.

**BUGS**

None known.

**SEE ALSO**

`InitCode`, `FindResident`, `MakeLibrary`

**EXAMPLES**

```zig
const base = sys.InitResident(tag, seg_list) orelse return;
```

## InitSemaphore

Prepares a semaphore for use.

**SYNOPSIS**

```zig
fn InitSemaphore(_: *ExecBase, sem: *SignalSemaphore) void
```

**SINCE**

1.0. LVO -240.

**INPUTS**

- `sem` - the semaphore to prepare. Whatever state it was in is
  forgotten, so this must not be done to one that anything holds.

**RESULT**

Nothing.

**BEHAVIOR**

It must be done before the first obtain. A zeroed semaphore is not an
initialised one: the count that says "free" is -1 rather than 0, and its
queue is a list that must be made empty before anything is added to it.

**CONTEXT**

- Waits: no.
- Interrupts: safe in itself, though nothing else about a semaphore is.
- Locks: none needed. Nothing can be holding a semaphore that does not exist
  yet.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The semaphore lives in the caller's memory, which
must outlive every holder.

**NOTES**

`AddSemaphore` does this itself, so a public semaphore is not
initialised twice.

A free semaphore has a queue count of -1: the count is one less than
the obtains outstanding, held or queued, so the first takes it to 0.

**BUGS**

None known.

**SEE ALSO**

`ObtainSemaphore`, `AddSemaphore`

**EXAMPLES**

```zig
sys.InitSemaphore(&self.lock);
```

## Insert

Puts a node on a list after a given node.

**SYNOPSIS**

```zig
fn Insert(_: *ExecBase, list: *List, node: *Node, pred: ?*Node) void
```

**SINCE**

1.0. LVO -60.

**INPUTS**

- `list` - the list to insert into.
- `node` - the node to insert. Not already on a list.
- `pred` - the node to go behind, which must be on `list`; null puts it
  at the head.

**RESULT**

Nothing.

**BEHAVIOR**

Four pointer writes and no test for the ends, because the list header is
the sentinel at both: inserting at the head and inserting in the middle
are the same four writes.

**CONTEXT**

- Waits: no.
- Interrupts: safe in itself; the caller's locking is what decides.
- Locks: none taken here; the caller holds whatever guards the list, on any
  list another task may be walking.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The list now holds the node, which must outlive
its place on it.

**NOTES**

Four pointer writes and no test for the ends: with no predecessor the
list header's head sentinel stands in for one, so the head insert and
the middle insert are the same writes.

**BUGS**

None known.

**SEE ALSO**

`AddHead`, `AddTail`, `Enqueue`, `Remove`

**EXAMPLES**

```zig
sys.Insert(&list, &node, after);
```

## IntVector

Hands back one interrupt number's vector.

**SYNOPSIS**

```zig
fn IntVector(base: *ExecBase, int_number: u32) ?*sdk.exec.IntVector
```

**SINCE**

1.0. LVO -432.

**INPUTS**

- `int_number` - a source from `sdk.hardware.intbits`.

**RESULT**

The vector - its handler, its server chain and how many times the source
has fired - or null if the number is out of range.

**BEHAVIOR**

The live vector, as `LockExecList` hands back a live list. **Hold
Disable** while reading it: this is state an interrupt itself changes,
and Disable is the lock it is kept under.

The count is raised whether or not anything is listening, so a source
that fires while its driver is not being woken still shows here - which
is what makes it worth reading when a device seems dead.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: Disable is what guards the vectors.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`SetIntVector`, `AddIntServer`, `LockExecList`

**EXAMPLES**

```zig
sys.Disable();
const count = if (sys.IntVector(n)) |v| v.count else 0;
sys.Enable();
```

## KillTask

Ends a task from outside it, whatever it is doing.

**SYNOPSIS**

```zig
fn KillTask(base: *ExecBase, task: *Task) bool
```

**SINCE**

1.46. LVO -616.

**INPUTS**

- `task` - the task to end; not the caller, and not one of exec's own.

**RESULT**

True when the task goes; false for the caller itself, one of exec's own
tasks (the system's number, `MEMOWNER_SYSTEM`), and one that has ended.

**BEHAVIOR**

The task is taken from wherever it is - waiting, ready, held by the
Software Failure requester, or running on another core, which stops it
first - and started again at its end on its own stack: what it was
doing is dropped, its frames with it. It leaves the semaphore queue it
waited in and lets go of the semaphores it holds, its end hooks run,
its private memory is freed, and its Task and name stay where they
are, since a port or a request may still name it. A task killed
before whose end failed again is removed as it is.

**CONTEXT**

- Waits: yes, for a task running on another core to leave it.
- Interrupts: never.
- Locks: takes the task's core's lists; the caller holds none.
- Process: a Task will do.

**OWNERSHIP**

What the task allocated and did not free stays allocated, marked with
its number: `s3> memowners` shows it as an ended task's.

**NOTES**

Nothing the task meant to do on its way out happens: a file it had
open stays open, a request it had sent may still come back to its
port. It is the way out of a task that is stuck, not a way to stop
one that can be asked (Ctrl-C, `Signal`).

**BUGS**

None known.

**SEE ALSO**

`GetTaskSpot`, `RemTask`, `Signal`

**EXAMPLES**

```zig
if (!sys.KillTask(task)) {
    // the caller, exec's own, or ended already
}
```

## LockCoreTasks

Core `core`'s tasks, with that core's lock taken.

**SYNOPSIS**

```zig
fn LockCoreTasks(base: *ExecBase, core: u32) ?*CoreTasks
```

**SINCE**

1.31. LVO -584.

**INPUTS**

- `core` - the core, counted from 0.

**RESULT**

That core's `CoreTasks` - its `ready` list, by priority, and its
`wait` list - with the core's lock held, or null past the last core
the machine runs, and then nothing is held.

**BEHAVIOR**

Each core has its own ready and waiting tasks: a task is on the lists
of the core that owns it, and a core with nothing ready takes work
from another's. So there is no one list of the machine's tasks, and a
program that wants them all walks the cores from 0 until this answers
null, locking and unlocking each in turn.

The lock is a spinlock, held with the caller's interrupts masked: what
is done under it must be short and must not wait. Only one core's
lists are held at a time - the next core's are taken after this one's
are given back.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: takes the core's task lists; no waiting and no allocation
  while they are held.
- Process: a Task will do.

**OWNERSHIP**

The lists and their nodes are exec's. No node may be read after
`UnlockCoreTasks`: a task may end as soon as the lock is let go.

**NOTES**

`ThisTask` is on neither list while it runs: a core's running task is
read with `CoreTask`.

**BUGS**

None known.

**SEE ALSO**

`UnlockCoreTasks`, `CoreTask`, `LockExecList`

**EXAMPLES**

```zig
var core: u32 = 0;
while (sys.LockCoreTasks(core)) |tasks| : (core += 1) {
    defer sys.UnlockCoreTasks(core);
    var it = tasks.ready.iterator();
    while (it.next()) |node| count += 1;
}
```

## LockExecList

Hands back one of exec's own lists, its lock taken.

**SYNOPSIS**

```zig
fn LockExecList(base: *ExecBase, which: u32) ?*List
```

**SINCE**

1.6. LVO -428.

**INPUTS**

- `which` - `EXECLIST_MEMORY`, `_LIBRARIES`, `_DEVICES`, `_RESOURCES`,
  `_PORTS`, `_SEMAPHORES` or `_MEM_HANDLERS`.

**RESULT**

The list, or null - with nothing taken - for a number exec has no list
for, which is how a program built against a later version degrades
rather than faults.

**BEHAVIOR**

It is the live list, held still by the lock exec keeps it under:

- the libraries, devices and resources: exec's library list, a
  semaphore, held shared - other walkers walk beside, nothing is added,
  taken off or expunged until `UnlockExecList`;
- the memory handlers: their semaphore, held shared;
- the memory regions, the public ports and the public semaphores: a
  spinlock each (exec's memory, port and semaphore locks). This core
  switches no task while it is held, and the port lock masks its
  interrupts.

There are no task numbers to ask for: a task is on the ready or wait
list of the core that owns it, and `LockCoreTasks` hands those two
back with that core's lock taken.

**The caller's side of the bargain**: write nothing, and keep no node
past `UnlockExecList` - copy out the fields wanted and give the list back
before doing anything with them. Under a spinlock or Disable nothing may
wait: no printing, no allocating, no file. That is why every listing in
this tree copies a node's fields out under the lock and prints them
after.

**CONTEXT**

- Waits: for the library list or the memory handlers' semaphore while
  another task changes them. The others spin or mask.
- Interrupts: no.
- Locks: takes the list's own lock (BEHAVIOR). No spinlock may be held for
  the lists under a semaphore; one held must come before the spinlock in the
  lock order for the others.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The lock is held until `UnlockExecList(which)`.
Everything on the list belongs to whoever put it there.

**NOTES**

`C:ShowInfo` is what this was added for.

**BUGS**

None known.

**SEE ALSO**

`UnlockExecList`, `FindName`, `IntVector`, `ResModules`,
`LockCoreTasks`

**EXAMPLES**

```zig
const list = sys.LockExecList(EXECLIST_LIBRARIES) orelse return;
var it = list.iterator();
while (it.next()) |node| {
    // ... copy out what is wanted ...
}
sys.UnlockExecList(EXECLIST_LIBRARIES);
// ... print it now ...
```

## LogControl

Changes one of the system log's settings, or asks what it is.

**SYNOPSIS**

```zig
fn LogControl(base: *ExecBase, what: u32, value: isize) isize
```

**SINCE**

1.2. LVO -488.

**INPUTS**

- `what` - the setting:
  - `LOGCTRL_LEVEL` - the level kept, `LOG_ERROR` to `LOG_DEBUG`. A
    line below it is not written at all.
  - `LOGCTRL_MIRROR` - 1 when the log is copied to the USB console, 0
    when not.
  - `LOGCTRL_USBPORT` - 1 when the USB port has a driver that copies
    the log to it, which exec then no longer writes to: what
    usbserial.device says as it starts.
- `value` - what it is set to; `LOGCTRL_ASK` changes nothing.

**RESULT**

What the setting was before; -1, and nothing changed, for a setting
that does not exist or a value it cannot take.

**BEHAVIOR**

A level takes effect with the next line. The mirror is written by the
raw port itself, character by character, until the USB port has a
driver; from then on usbserial.device copies the log, and turning the
mirror on there starts with the lines that come after it.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

The startup script sets the level from `ENV:Sys/loglevel`, with
`C:Log LEVEL`. The mirror starts as the board says: on where the USB
port is the only way to the machine.

**BUGS**

None known.

**SEE ALSO**

`ReadLog`, `SetLogSignal`, `RawPutChar`, sdk.exec.klog

**EXAMPLES**

```zig
// Debug lines from now on, and the level before back afterwards.
const before = sys.LogControl(sdk.exec.LOGCTRL_LEVEL, sdk.exec.LOG_DEBUG);
defer _ = sys.LogControl(sdk.exec.LOGCTRL_LEVEL, before);
```

## MakeLibrary

Builds a library in memory and runs its init routine, without putting it on the library list.

**SYNOPSIS**

```zig
fn MakeLibrary( base: *ExecBase, vectors: []const *const anyopaque,
    data_size: usize, init: ?InitFn, seg_list: ?*anyopaque, ) ?*Library
```

**SINCE**

1.0. LVO -20.

**INPUTS**

- `vectors` - the jump table, in slot order: Open, Close, Expunge,
  ExtFunc, then the library's own functions. Every library brings its
  own table; a resource has no standard vectors and starts at its own
  first function, which is why no shape is required beyond "at least
  one".
- `count` - how many entries `vectors` has. At least 1.
- `data_size` - bytes of base, `@sizeOf(Library)` at least. The Library
  header is at the front and the module's own state follows it.
- `init_fn` - run on the built library, or null for none. It is handed
  the library, `seg_list` and the SDK's `ExecBase`, and answers the
  library or null to refuse.
- `seg_list` - passed to `init_fn` untouched. Null for a module in the
  ROM; a loaded module's segments otherwise.

**RESULT**

The library base, or null: `count` was 0, `data_size` was smaller than a
Library header, the table or the base would not fit a `u16`, there was
no memory, or `init_fn` refused - in which case the memory is freed
before returning.

**BEHAVIOR**

The block is cleared, the vectors are written below the base and the
header's `neg_size` and `pos_size` are filled in. The base is 8-aligned
whatever the vector count, because a module's data may hold 64-bit
fields; the table is rounded up to that and the spare word sits at its
far end, below the last vector.

The library is not on any list when this returns, so nothing can open
it yet. `AddLibrary` is the second step, and `CreateLibrary` is both in
one.

The block is the system's (`MEMF_SYSTEM`), whichever task makes the
library: a library outlives the program that first opened it.

**CONTEXT**

- Waits: no.
- Interrupts: no. It allocates, and `init_fn` may do anything.
- Locks: none taken, none needed.
- Process: a Task will do, unless `init_fn` needs more.

**OWNERSHIP**

The caller's until it is added and expunged, or freed by hand. The name
and ID string are *not* copied: whatever the init routine puts in
`node.name` must outlive the library, which for a ROM module is the ROM
image. `CreateLibrary` is the call that copies them.

**NOTES**

`count` and `vectors` are two arguments here and one slice inside,
because a jump table cannot carry a Zig slice.

**BUGS**

None known.

**SEE ALSO**

`AddLibrary`, `CreateLibrary`, `RemLibrary`

**EXAMPLES**

```zig
const vectors = [_]*const anyopaque{
    exec.vec(myOpen), exec.vec(myClose), exec.vec(myExpunge),
    exec.vec(myExtFunc), exec.vec(myFunc),
};
const lib = sys.MakeLibrary(&vectors, vectors.len,
    @sizeOf(MyBase), &myInit, null) orelse return;
sys.AddLibrary(lib);
```

## MemDebug

Switches memory debugging, or checks what it guards.

**SYNOPSIS**

```zig
fn MemDebug(base: *ExecBase, action: u32, info: ?*MemDebugInfo,
    found: ?[*]MemDamage, found_max: u32) u32
```

**SINCE**

1.12. LVO -560.

**INPUTS**

- `action` - what to do:
  - `MEMDEBUG_ASK` - nothing; only `info` is filled.
  - `MEMDEBUG_ON` - on: every block allocated from here gets a wall,
    and all free memory is filled with `MEM_PATTERN_FREED`.
  - `MEMDEBUG_OFF` - off: new blocks get no wall. The counts stay.
  - `MEMDEBUG_CHECK` - every wall and, while the mode is on, all free
    memory looked at now.
- `info` - filled after the action with whether the mode is on and its
  counts, or null.
- `found` - where MEMDEBUG_CHECK puts what it finds wrong, or null.
- `found_max` - how many fit in `found`.

**RESULT**

For MEMDEBUG_CHECK, how many things are wrong, also those that did not
fit in `found`; 0 for the other actions.

**BEHAVIOR**

While the mode is on, AllocMem puts a wall of `MEM_WALLSIZE` bytes
behind each block (`MEMBF_WALLED`), holding the size asked for and
`MEM_PATTERN_WALL` from there on, and fills the block with
`MEM_PATTERN_NEW` unless MEMF_CLEAR asked for zeros. FreeMem checks the
wall: one written over is told on the log, with the block, how far it
was written and its owner, by the recoverable alert `AN_MemWall`, and
counted (`MemDebugInfo.walls`); the block is freed all the same. Freed
memory is filled with `MEM_PATTERN_FREED`, and AllocMem checks that
the memory it hands out still holds it: what is not, was written after
its free, and is told on the log and counted
(`MemDebugInfo.freed_writes`).

A task started while the mode is on with a stack of 4 KiB or more gets
a wide stack guard (`TF_WIDEGUARD`), as does a stack `NewStackRun`
allocates.

MEMDEBUG_ON clears the counts, also when the mode is on already, and
makes the pattern in the free memory whole again. A block keeps its
wall when the mode is switched off, and FreeMem checks it then too;
blocks allocated before the mode was on have none.

MEMDEBUG_CHECK fills `found` with the first `found_max` things wrong,
in the order of exec's memory list, each with its kind
(`MemDamage.kind`): a walled block written past its end
(`MEMDAMAGE_WALL`, with the block's owner), free memory written after
its free (`MEMDAMAGE_FREED`), and a region whose blocks no longer
chain, where the walk of it stopped (`MEMDAMAGE_CHAIN`). The counts are
not changed by it.

**CONTEXT**

- Waits: no.
- Interrupts: no. It takes exec's memory lock.
- Locks: takes exec's memory lock for MEMDEBUG_ON and MEMDEBUG_CHECK;
  no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

`info` and `found` stay the caller's; they are written while exec's
memory lock is held, so they must not be memory the call itself could
be allocating or freeing.

**NOTES**

MEMDEBUG_ON and MEMDEBUG_CHECK go through all memory with exec's
memory lock held - some megabytes - so every other core's AllocMem and
FreeMem waits meanwhile. The mode is for hunting a bug: walls and
patterns cost memory and time on every allocation.

The kernel built with `-Dmemdebug=true` switches the mode on as exec
starts, before anything but exec's own first tasks has allocated; the
serial console's `s3> memdebug` and `C:MemDebug` call this.

**BUGS**

A write that jumps over the wall is not seen by it. One that lands in
the next block's MemBlock breaks the region's chain, which
MEMDEBUG_CHECK tells; one inside the next block is not found.

**SEE ALSO**

`AllocMem`, `FreeMem`, `AddTask`, `NewStackRun`

**EXAMPLES**

```zig
_ = sys.MemDebug(exec.MEMDEBUG_ON, null, null, 0);
runTheSuspect();
var found: [8]exec.MemDamage = undefined;
const wrong = sys.MemDebug(exec.MEMDEBUG_CHECK, null, &found, found.len);
```

## NewList

Makes a list empty and ready to use.

**SYNOPSIS**

```zig
fn NewList(_: *ExecBase, list: *List) void
```

**SINCE**

1.0. LVO -88.

**INPUTS**

- `list` - the header to prepare. Whatever was on it is forgotten rather
  than freed.

**RESULT**

Nothing.

**BEHAVIOR**

The two sentinels are pointed at each other, which is what an empty list
is. The list's type is left alone, so a header whose type was set when
it was declared keeps it.

A list must go through this before anything is added to it. A zeroed
header is not an empty list - its sentinels are null rather than
pointing at each other, and the first `AddTail` writes through one.

**CONTEXT**

- Waits: no.
- Interrupts: safe in itself; the caller's locking is what decides.
- Locks: none needed. Nothing can be walking a list that does not exist yet.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated, and nothing on the old list is freed.

**BUGS**

None known.

**SEE ALSO**

`AddTail`, `Enqueue`

**EXAMPLES**

```zig
var list: exec.List = undefined;
sys.NewList(&list);
```

## NewStackRun

Runs a function on a stack of its own, and comes back.

**SYNOPSIS**

```zig
fn NewStackRun(base: *ExecBase, code: sdk.exec.StackFn, arg: ?*anyopaque,
    stack_size: u32) i32
```

**SINCE**

1.0. LVO -420.

**INPUTS**

- `code` - what to run. It is handed `arg` and answers an `i32`.
- `arg` - passed through untouched.
- `stack_size` - bytes of stack to allocate, at least a task's smallest.

**RESULT**

What `code` answered, or -1 if there was no memory for the stack.

**BEHAVIOR**

The running task's `sp_lower` and `sp_upper` follow the new stack while
the code runs and are put back afterwards, so anything that checks how
much stack is left sees the right one.

It is a call, not a task: the same task runs `code`, on different
memory, and control comes back when it returns.

**The new stack is guarded** as a task's is (`AddTask`) - a wide guard
while memory debugging is on and the stack is 4 KiB or more: the
dispatcher checks its bottom words while `code` runs, and this call
checks them once more before it gives the stack back. A stack `code` ran past the
end of is a dead-end alert, `AN_StackProbe`, rather than memory quietly
written over below it. The dispatcher's check is on only while `code`
itself runs: in the instructions that move the stack pointer to the new
stack and back the task's bounds already say one stack while it is on
the other, and a switch there is no overrun.

**CONTEXT**

- Waits: only if `code` does.
- Interrupts: no. It allocates.
- Locks: none needed.
- Process: whatever `code` needs. It stays the same task, so a Process
  is still a Process inside it.

**OWNERSHIP**

The stack is allocated and freed here, private (MEMF_PRIVATE): a task
that ends while `code` runs - removed, or killed - has it freed with
the rest of its private memory. `code` must leave nothing pointing into
it: the memory is gone when this returns.

**NOTES**

This is how a command gets a big stack without being a task of its own -
dos's `RunCommand` is the caller that matters. It is StackRun on a
block made for the call; code that runs often on a big stack keeps a
block and calls StackRun, which allocates nothing.

A stack cannot simply be swapped under compiled code here, because the
register windows have to be spilled and the caller's save area moved
with the stack pointer. That is done in `src/arch/esp32s3/stack.S` around one
call, which is why this is a call and not a pair of "set the stack" and
"put it back" functions.

**BUGS**

None known.

**SEE ALSO**

`StackRun`, `CreateTask`, `AddTask`

**EXAMPLES**

```zig
const rc = sys.NewStackRun(&runIt, ctx, 16 * 1024);
```

## ObtainSemaphore

Takes a semaphore exclusively, waiting until it is free.

**SYNOPSIS**

```zig
fn ObtainSemaphore(base: *ExecBase, sem: *SignalSemaphore) void
```

**SINCE**

1.0. LVO -244.

**INPUTS**

- `sem` - an initialised semaphore.

**RESULT**

Nothing. It returns when the semaphore is the caller's.

**BEHAVIOR**

The owner may obtain it again and again; **every obtain needs its
release**, which is what makes it safe for one of a module's functions
to call another that also takes the lock.

A waiter is queued in order and handed the semaphore directly when it
comes free, so it cannot be overtaken.

**CONTEXT**

- Waits: yes, whenever another task holds it.
- Interrupts: no. It waits.
- Locks: none when it can be had at once - one compare-and-swap on the
  semaphore, with this core's interrupts masked for a moment. To queue
  for it, exec's semaphore lock, given back before it waits; no
  spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The caller holds it until `ReleaseSemaphore`. An error path that returns
without releasing locks the semaphore for good, which is why every use
in this tree is `defer`red.

**NOTES**

A task already holding it shared must not then ask for it exclusively:
that waits for a release that only it can do. Two locks must be taken in
the same order by everyone, for the same reason.

**BUGS**

None known.

**SEE ALSO**

`ReleaseSemaphore`, `AttemptSemaphore`,
`ObtainSemaphoreShared`, `Procure`

**EXAMPLES**

```zig
sys.ObtainSemaphore(&self.lock);
defer sys.ReleaseSemaphore(&self.lock);
```

## ObtainSemaphoreList

Takes every semaphore on a list, exclusively, all or nothing.

**SYNOPSIS**

```zig
fn ObtainSemaphoreList(base: *ExecBase, list: *List) void
```

**SINCE**

1.0. LVO -256.

**INPUTS**

- `list` - a list of semaphores, linked through their own node.

**RESULT**

Nothing. It returns when all of them are the caller's.

**BEHAVIOR**

**Every request is queued before any is waited for**, which is the whole
reason this call exists: two tasks each taking the same semaphores one
at a time can end up each holding half and waiting for the other, and
queueing them all at once cannot.

Only one task at a time may do this over the same semaphores, because
each semaphore has one request built into it for the purpose. Two tasks
doing it at once want another semaphore between them to arbitrate.

**CONTEXT**

- Waits: yes, until the last one is granted.
- Interrupts: no. It waits.
- Locks: takes exec's semaphore lock while it looks; no spinlock may be
  held: it waits.
- Process: a Task will do.

**OWNERSHIP**

The caller holds them all until `ReleaseSemaphoreList`.

**NOTES**

A semaphore created while a list is held has to be accounted for: it
joins a list that will be released as a list, so it must inherit the
hold rather than start free. Getting that wrong shows up as an alert
from the release rather than at the creation.

**BUGS**

None known.

**SEE ALSO**

`ReleaseSemaphoreList`, `ObtainSemaphore`

**EXAMPLES**

```zig
sys.ObtainSemaphoreList(&li.lock_list);
defer sys.ReleaseSemaphoreList(&li.lock_list);
```

## ObtainSemaphoreShared

Takes a semaphore shared, alongside other shared holders.

**SYNOPSIS**

```zig
fn ObtainSemaphoreShared(base: *ExecBase, sem: *SignalSemaphore) void
```

**SINCE**

1.0. LVO -276.

**INPUTS**

- `sem` - an initialised semaphore.

**RESULT**

Nothing. It returns when the semaphore is the caller's to read.

**BEHAVIOR**

Several tasks may hold it shared at once, and none may hold it
exclusively while they do - which is what makes it the lock for
something read often and written rarely.

**A shared request is granted while the semaphore is held shared, even
with exclusive waiters queued ahead of it.** So a steady stream of
readers can keep a writer waiting indefinitely, and that is a property
of the lock rather than a bug in it.

The exclusive owner asking for it shared simply nests.

**CONTEXT**

- Waits: yes, whenever someone holds it exclusively.
- Interrupts: no. It waits.
- Locks: none when it can be had at once - one compare-and-swap on the
  semaphore. To queue for it, exec's semaphore lock, given back before
  it waits; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The caller holds it until `ReleaseSemaphore` - the same release for
both kinds.

**NOTES**

A shared holder must not then ask for it exclusively. That waits for
every shared holder to let go, itself included, so it never returns.

**BUGS**

None known.

**SEE ALSO**

`ObtainSemaphore`, `AttemptSemaphoreShared`, `ReleaseSemaphore`

**EXAMPLES**

```zig
sys.ObtainSemaphoreShared(&self.lock);
defer sys.ReleaseSemaphore(&self.lock);
```

## OpenDevice

Opens a unit of a device, for a request to use.

**SYNOPSIS**

```zig
fn OpenDevice(base: *ExecBase, name: [*:0]const u8, unit: u32,
    io: *IORequest, flags: u32) i32
```

**SINCE**

1.0. LVO -320.

**INPUTS**

- `name` - the device's name, matched exactly.
- `unit` - which unit. What a unit number means is the device's own.
- `io` - the request that will be used with this device. **It must be
  big enough for what the device expects**: serial.device wants an
  `IOExtSer`, and a plain `IORequest` there is memory the device will
  write past.
- `flags` - device-specific open flags. Not the request's own flags: a
  serial device's shared-access bit goes in the request, not here.

**RESULT**

0 if it opened. Otherwise the device's error, which is also left in the
request's error byte; `IOERR_OPENFAIL` when there is no device of that
name.

**BEHAVIOR**

The request's device field is set before the Open vector runs and
cleared again if it refuses, so a failed open leaves a request that is
safe to pass to `CloseDevice` and to `DoIO` - both of which check it.

The device's Open picks the unit and writes it into the request. From
then on the request carries both, which is why a request is what is
opened rather than a handle being answered.

As `OpenLibrary`: the device is found and pinned under exec's library
list, which is let go, and its Open runs inside the device's own lock.
An Open that starts the device's task and waits for it is free to: that
task may open what it needs.

**CONTEXT**

- Waits: for exec's library list and the device's lock while others
  hold them, and a device's own Open may. With ramlib.library in front
  of it, the replacement loads the device from DEVS:.
- Interrupts: no. It takes semaphores.
- Locks: takes exec's library list and the device's own lock, both
  semaphores; no spinlock may be held.
- Process: a Task will do for exec's own. ramlib's replacement needs a
  Process, and sends the work to its own when a Task calls it.

**OWNERSHIP**

The caller holds an open count and must `CloseDevice` the request.
Several requests may be opened on one unit, and each is closed.

**NOTES**

exec searches the device list and nothing else. What loads a device from
DEVS: is ramlib.library, which replaces this slot.

**BUGS**

None known.

**SEE ALSO**

`CloseDevice`, `DoIO`, `CreateIORequest`, `OpenLibrary`

**EXAMPLES**

```zig
const io = sys.CreateIORequest(port, @sizeOf(IOExtSer)) orelse return;
defer sys.DeleteIORequest(io);
if (sys.OpenDevice("serial.device", 0, io, 0) != 0) return;
defer sys.CloseDevice(io);
```

## OpenLibrary

Opens a library by name at a version, through its own Open vector.

**SYNOPSIS**

```zig
fn OpenLibrary(base: *ExecBase, name: [*:0]const u8,
    version: u32) ?*Library
```

**SINCE**

1.0. LVO -32.

**INPUTS**

- `name` - the library's name, as it is on its node. Matched exactly,
  case included.
- `version` - the lowest version that will do. 0 takes whatever is there.

**RESULT**

The library base to call through, or null: there is no library of that
name, it is older than `version`, or its Open vector refused.

**BEHAVIOR**

The version check is here rather than in the library, so every library
gets it without writing it. It is also the only thing standing between a
caller and a slot that does not exist: a jump table only grows at the
end, so a library that is new enough has every slot an older one had.
A caller that asks for 0 and then calls a function only a later version
has has ignored the mechanism built for it.

The Open vector is what counts the opener. The standard one
(`libOpen`) raises `open_cnt` and clears `LIBF_DELEXP`, so a library
marked for expunging is reprieved by being opened again.

The library is found under exec's library list and *pinned* there, so
that nothing expunges it before its Open has run; the list is let go,
and the Open vector runs inside the library's own lock. Two opens of
one library never run at once, on either core; opens of different
libraries do. The vector holds nothing of exec's, so it may start a task
and wait for it, and that task may open other libraries. A library
being expunged is passed over, as if it were not there.

**CONTEXT**

- Waits: for the library list and the library's lock, while another
  task holds them; and with ramlib.library in front of it, the
  replacement loads the module from LIBS:, which reaches a handler.
- Interrupts: no. It takes semaphores, and the Open vector may do
  anything.
- Locks: takes exec's library list and the library's own lock, both
  semaphores; no spinlock may be held.
- Process: a Task will do for exec's own. ramlib's replacement needs a
  Process to load from a disk, and sends the work to its own when a bare
  Task calls it.

**OWNERSHIP**

The caller now holds an open count and must `CloseLibrary` it. Until
then the library cannot expunge.

**NOTES**

exec's own search is the library list and nothing else. What loads a
module from LIBS: is ramlib.library, which replaces this slot with
`SetFunction` - which is the whole reason a module's own calls go
through the jump table.

**BUGS**

None known.

**SEE ALSO**

`CloseLibrary`, `OpenDevice`, `SetRamLib`

**EXAMPLES**

```zig
const ub = sys.OpenLibrary("utility.library", 1) orelse return;
defer sys.CloseLibrary(ub);
```

## OpenResource

Finds a resource by name.

**SYNOPSIS**

```zig
fn OpenResource(base: *ExecBase, res_name: [*:0]const u8) ?*anyopaque
```

**SINCE**

1.0. LVO -396.

**INPUTS**

- `res_name` - the resource's name, matched exactly.

**RESULT**

The resource, or null if there is none of that name - which for a
resource that only exists on some boards is the ordinary answer and not
an error.

**BEHAVIOR**

It is called "open" for the shape of the thing, but **nothing is
counted and there is no close**. The pointer is good for as long as the
machine is running.

A resource in the ROM is there from the start. With ramlib.library in
front of this call, one that is not there is looked for as
`DEVS:<res_name>` - or where a `:` in the name says - and made from its
file, which stays loaded; the asker's current directory is not looked
in. Every ask for a resource that is not there looks on the disk again.

**CONTEXT**

- Waits: for exec's library list, while another task holds it; and
  with ramlib.library in front of it, the replacement loads a resource
  that is not there from DEVS:, which reaches a handler.
- Interrupts: no. It takes exec's library list, a semaphore.
- Locks: takes exec's library list, a semaphore; no spinlock may be held.
- Process: a Task will do for exec's own. ramlib's replacement needs a
  Process to load from a disk, and sends the work to its own when a bare
  Task calls it.

**OWNERSHIP**

Nothing is allocated and nothing is owed.

**NOTES**

A resource is how a program reaches a fact of the machine it cannot
import: platform.resource holds the chip's, expander.resource a pin
that is not the chip's own. What is soldered on the board comes from
expansion.library.

exec's own search is the resource list and nothing else. What loads a
resource from DEVS: is ramlib.library, which replaces this slot with
`SetFunction`.

**BUGS**

None known.

**SEE ALSO**

`AddResource`, `OpenLibrary`, `OpenDevice`

**EXAMPLES**

```zig
const pb = sys.OpenResource("platform.resource") orelse return;
```

## PostWork

Runs a job beside the task that posts it, and replies it when done.

**SYNOPSIS**

```zig
fn PostWork(base: *ExecBase, job: *WorkJob) void
```

**SINCE**

1.27. LVO -580.

**INPUTS**

- `job` - the job: its message, whose `reply_port` it is replied to;
  its code, `work`; and its `data`.

**RESULT**

Nothing. The job comes back on its reply port once its code has run.

**BEHAVIOR**

exec keeps a worker task on each core, pinned to it - the ones
ShareWork hands its parts to. The job is queued at the poster's
priority, and an idle worker woken for it, another core's before the
poster's own. The worker calls `job.work(job)` at that priority and
replies the job; meanwhile the poster goes on, and waits for the reply
when it wants it, with whatever else it waits for.

While every worker is busy the jobs wait their turn, the highest
priority first, and in the order posted among the same; a worker done
with a part or a job takes the next. A worker running posted jobs is not
handed parts by ShareWork, which does without it.

On a machine with one core - or before multitasking - the poster runs
the job itself, and it is replied before PostWork returns.

A job runs on a worker, not on its poster: its code may not use dos, nor
obtain a semaphore its poster may hold, and should not wait at all - a
job that waits keeps a core's worker from the queue. It may allocate and
free memory, signal, put messages, post jobs and share work. Its stack
is the worker's: 32 KiB on a 64-bit machine, 16 KiB on a 32-bit one.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: any spinlock of a program's or a driver's may be held.
- Process: a Task will do.

**OWNERSHIP**

The job stays the caller's memory, lent to exec until it is replied: it
is not changed, freed or posted again before then. PostWork sets its
message's node - type and priority.

**NOTES**

Posting a job and having it back costs a few signals between the cores,
some microseconds: a job worth posting takes longer than that.

**BUGS**

None known.

**SEE ALSO**

`ShareWork`, `ReplyMsg`, `WaitPort`

**EXAMPLES**

```zig
fn sumRun(job: *exec.WorkJob) callconv(.c) void {
    const run: *Run = @ptrCast(@alignCast(job.data.?));
    run.sum = checksum(run.bytes);
}
var job = exec.WorkJob{ .message = .{ .reply_port = port }, .work = &sumRun, .data = &run };
sys.PostWork(&job);
serveNextPacket();
_ = sys.WaitPort(port);
_ = sys.GetMsg(port);
```

## Procure

Bids for a semaphore with a message, instead of waiting for it.

**SYNOPSIS**

```zig
fn Procure(base: *ExecBase, sem: *SignalSemaphore,
    bid: *SemaphoreMessage) void
```

**SINCE**

1.0. LVO -284.

**INPUTS**

- `sem` - an initialised semaphore.
- `bid` - a `SemaphoreMessage` with a reply port. Its name says whether
  the bid is shared.

**RESULT**

Nothing is answered here. **The bid comes back to its reply port** when
the semaphore is granted - at once if it is free - with its semaphore
field set to say which one was won.

**BEHAVIOR**

This is how a task waits for a lock *and* for other things at the same
time: the bid arrives as a message, so it can be waited for beside a
port, a timer and Ctrl-C in one `Wait`.

A bid is granted at once only if the semaphore is free or its holder is
what the bid asks for. So, unlike `ObtainSemaphoreShared`, **a shared
bid from the exclusive owner waits** until that hold is released.

The lock belongs to the task that called this, whatever task later
receives the reply.

**CONTEXT**

- Waits: no. Not waiting is the whole point.
- Interrupts: no. It takes exec's semaphore lock, and may reply a
  message.
- Locks: takes exec's semaphore lock for a moment.
- Process: a Task will do.

**OWNERSHIP**

The bid is the semaphore's until it is replied, and must not be touched
or freed before then. It is given back with `Vacate`, never with
`ReleaseSemaphore`.

**NOTES**

A bid is granted at once only if the semaphore is free or its holder is
what the bid asks for: this task for an exclusive bid, the shared
holders for a shared one. That is why a shared bid from the exclusive
owner waits where `ObtainSemaphoreShared` would simply nest.

**BUGS**

None known.

**SEE ALSO**

`Vacate`, `ObtainSemaphore`, `Wait`

**EXAMPLES**

```zig
var bid: exec.SemaphoreMessage = .init(reply_port, false);
sys.Procure(&sem, &bid);
_ = sys.Wait(port_mask | exec.SIGBREAKF_CTRL_C);
```

## PutMsg

Sends a message to a port, and does whatever that port asks for on arrival.

**SYNOPSIS**

```zig
fn PutMsg(base: *ExecBase, port: *MsgPort, msg: *Message) void
```

**SINCE**

1.0. LVO -204.

**INPUTS**

- `port` - where it goes. It must still exist: a public port known by
  its name is sent to with `SafePutToPort` instead.
- `msg` - the message. Its `reply_port` should be set if a reply is
  wanted, and its length if the receiver reads one.

**RESULT**

Nothing.

**BEHAVIOR**

The message goes on the end of the port's queue, so messages are taken
in the order they were sent. Then the port's action: signal its task,
`Cause` its software interrupt, or nothing at all.

**The message now belongs to the receiver.** The sender must not read or
write it, and must not free it, until it comes back.

**CONTEXT**

- Waits: no. Sending is never blocking - a port's queue has no limit,
  and flow control is something the two ends arrange between them.
- Interrupts: safe. It takes exec's port lock, which masks the core's
  interrupts, and it is how an interrupt hands work to a task.
- Locks: takes exec's port lock, an interrupt lock; may be called holding
  any lock that comes before it in the lock order.
- Process: a Task will do.

**OWNERSHIP**

The message passes to the receiver and comes back on `ReplyMsg`. It must
stay allocated for all of that time, which is why a message on a
sender's stack is only safe if the sender waits for the reply.

**BUGS**

None known.

**SEE ALSO**

`GetMsg`, `ReplyMsg`, `WaitPort`, `FindPort`

**EXAMPLES**

```zig
if (sys.FindPort("some.port")) |port| sys.PutMsg(port, &msg);
```

## RamLib

The module loader's base, as `SetRamLib` left it.

**SYNOPSIS**

```zig
fn RamLib(base: *ExecBase) ?*anyopaque
```

**SINCE**

1.0. LVO -444.

**INPUTS**

None.

**RESULT**

What `SetRamLib` was given, or null if it was never called - which means
nothing loads modules from a disk on this machine.

**BEHAVIOR**

The replaced `OpenLibrary` calls this to find its own state, which is
the whole purpose of the pair.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It is one load.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`SetRamLib`

**EXAMPLES**

```zig
const rb: *RamLibBase = @ptrCast(@alignCast(sys.RamLib() orelse return));
```

## RawDoFmt

Formats text, handing each character to a function of the caller's.

**SYNOPSIS**

```zig
fn RawDoFmt(_: *ExecBase, format_string: [*:0]const u8,
    data_stream: ?*const anyopaque, put_ch_proc: ?PutChProc,
    put_ch_data: ?*anyopaque) ?*const anyopaque
```

**SINCE**

1.0. LVO -372.

**INPUTS**

- `format_string` - `%[-][0][width][.limit][l]{d,D,u,U,x,X,s,c}`.
  `%d %u %x %c` take 32 bits and `%l...` 64; `%s` takes a pointer to a
  NUL-terminated string. An unknown conversion prints its own character,
  so `%%` prints one per cent.
- `data_stream` - the values, packed and read with unaligned loads. Null
  gives 0 and null for every value rather than faulting.
- `put_ch_proc` - called with each character and `put_ch_data`, and with
  a final NUL. **Null instead stores the characters into `put_ch_data`
  as a buffer**, which is how a string is formatted without a function.
- `put_ch_data` - passed to `put_ch_proc` untouched, or the buffer.

**RESULT**

The data stream past the values that were used, so a second format can
carry on where the first stopped.

**BEHAVIOR**

Hex is upper case with no leading zeros, and 0 prints as "0". With zero
fill the sign comes before the zeros, so `%03d` of -5 is "-05". A
`.limit` cuts the text, and a null `%s` prints nothing at all - not even
padding. A `%s`'s width and `.limit` count the cells its UTF-8 takes on
a console - two for a wide character, none for a mark written on the
character before - so `%-12s` lines up `Grüße`, `日本` and `Hello`; a
cut never ends inside a character and leaves out a wide one that only
half fits. `%c` takes a code point and writes it in UTF-8 - `€` is three
bytes - U+FFFD for a value that is none. A format ending in a lone `%` ends there rather than reading
past the NUL.

**CONTEXT**

- Waits: no, though `put_ch_proc` may.
- Interrupts: safe in itself; it depends entirely on what
  `put_ch_proc` does.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. With a null `put_ch_proc` the buffer is the
caller's and **nothing checks its size**.

**NOTES**

These are not Zig's format strings. `sdk.exec.checkFormat` rejects a
mismatch at compile time, which is what stops `%d` being handed a
64-bit value.

**BUGS**

None known.

**SEE ALSO**

`RawPutChar`, `RawIOInit`

**EXAMPLES**

```zig
_ = sys.RawDoFmt("%-14s %08x %ld\n", &args, &putCh, ctx);
```

## RawIOInit

Sets exec's own console up, before anything can be printed.

**SYNOPSIS**

```zig
fn RawIOInit(_: *ExecBase) void
```

**SINCE**

1.0. LVO -384.

**INPUTS**

None.

**RESULT**

Nothing.

**BEHAVIOR**

exec's init does this **first**, before anything else it does, because
nothing printed before it goes anywhere - so a fault earlier than this
is silent, and that is worth keeping to as short a span as possible.

Whatever the boot ROM was still sending is let out before the port is
retimed, so its output and the kernel's do not run together.

**CONTEXT**

- Waits: no, but it waits for the port to drain.
- Interrupts: safe.
- Locks: none needed.
- Process: a Task will do. It runs before there are any.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

Calling it again re-times the port, which is how a machine whose clock
has changed keeps a readable console.

**BUGS**

None known.

**SEE ALSO**

`RawPutChar`, `RawDoFmt`

**EXAMPLES**

```zig
sys.RawIOInit();
```

## RawMayGetChar

Takes a character from exec's own console if one is waiting.

**SYNOPSIS**

```zig
fn RawMayGetChar(_: *ExecBase) i32
```

**SINCE**

1.0. LVO -380.

**INPUTS**

None.

**RESULT**

The character, or **-1** if none is waiting. It never waits, which is
what "may" means here.

**BEHAVIOR**

The port is polled and has no buffer of its own, so a character that
arrives while nobody is asking is lost. That is acceptable for what this
is - a debug console typed at by a person - and is why serial.device,
which buffers on an interrupt, is what a program uses.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none needed.
- Process: a Task will do. It works with no task at all.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`RawPutChar`, `RawIOInit`

**EXAMPLES**

```zig
const c = sys.RawMayGetChar();
if (c >= 0) { ... }
```

## RawPutChar

Sends one character to exec's own console.

**SYNOPSIS**

```zig
fn RawPutChar(_: *ExecBase, character: u8) void
```

**SINCE**

1.0. LVO -376.

**INPUTS**

- `ch` - the character. A NUL is dropped, so the terminating NUL that
  `RawDoFmt` sends costs nothing.

**RESULT**

Nothing.

**BEHAVIOR**

A newline goes out as carriage return and newline, so a terminal need
not be in any particular mode to be readable.

The character is written at once, and kept in the system log: where
it starts a line, with the time and the writer in front, and where the
caller's line is open, as the next character of it - another writer's
line closes it first. A line it starts is information: a line's level
comes with a RawPutFmt call that writes the line, and a `LOG_MARK` put
alone goes nowhere.

It is **polled**: the call returns when the character has been handed to
the hardware, which at the port's speed is slow enough to matter in a
tight loop. Nothing before `RawIOInit` goes anywhere.

**CONTEXT**

- Waits: no, but it spins on the transmitter.
- Interrupts: safe, and that is why kernel output uses it: it needs no
  task, no device and no memory.
- Locks: none needed.
- Process: a Task will do. It works with no task at all.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

This is the kernel's output, not a program's. A program writes to its
own output stream, which reaches a console or a file; this always goes
to UART0 whatever else the machine is doing, which is what makes it
worth having when the rest has stopped.

**BUGS**

None known.

**SEE ALSO**

`RawPutFmt`, `RawDoFmt`, `RawMayGetChar`, `RawIOInit`

**EXAMPLES**

```zig
sys.RawPutChar('!');
```

## RawPutFmt

Formats text as RawDoFmt does and writes it to exec's own console and the system log, each line whole.

**SYNOPSIS**

```zig
fn RawPutFmt(_: *ExecBase, format_string: [*:0]const u8, data_stream: ?*const anyopaque) void
```

**SINCE**

1.48. LVO -624.

**INPUTS**

- `format_string` - a RawDoFmt format.
- `data_stream` - the values, packed as RawDoFmt reads them
  (`sdk.exec.fmtStream`); null gives 0 and null for each.

**RESULT**

Nothing.

**BEHAVIOR**

The text is held until a line of it is complete, then kept in the log
in one piece, the time since the boot and the writer in front of it -
`[  12.345678 exec] ` -, so two writers' lines never mix there,
whichever cores they run on. A task sends its lines to the port in its
turn, which it waits for while another task's line goes out, so the
port shows them in the log's order; an interrupt's go out at once.
A line longer than the call holds at once goes out in parts, in the
same turn. A newline goes out as carriage return and newline.

A line that starts with `LOG_MARK` and a level's digit is at that
level (`klog`): one below the level the log keeps goes nowhere, and
one that is not information has its level's letter after the front
(`W: `). What the call leaves open - text after its last newline -
goes out at once, and the writer's next call goes on with that line;
another writer's line closes it first.

**CONTEXT**

- Waits: no, but it spins on the transmitter, and a task spins for its
  turn while another task's line goes out - taking the turn over from
  one that is not running: one that sent last from the caller's core,
  or has sent nothing for 20 ms. A task that holds a spinlock or is
  between Disable and Enable waits for no turn.
- Interrupts: safe; an interrupt's line does not wait for a turn, and
  may go out in the middle of a task's on the port, though never in
  the log - as does the line of a task that waits for none.
- Locks: none needed. It may be called holding any lock.
- Process: a Task will do. It works with no task at all.

**OWNERSHIP**

Nothing is allocated. `format_string` and `data_stream` are the
caller's, read during the call.

**NOTES**

This is the kernel's output, not a program's: it always goes to the
raw port and the log, whatever else the machine is doing.
`sdk.exec.kprintf` and `klog` call it with their values.

**BUGS**

None known.

**SEE ALSO**

`RawDoFmt`, `RawPutChar`, `ReadLog`, `LogControl`

**EXAMPLES**

```zig
const stream = sdk.exec.fmtStream(.{ @as(u32, 3), "sd0" });
sys.RawPutFmt("%u blocks on %s\n", &stream);
```

## ReadCoreTimes

Reads how a core has spent its time since it started.

**SYNOPSIS**

```zig
fn ReadCoreTimes(base: *ExecBase, core: u32, times: *CoreTimes) bool
```

**SINCE**

1.5. LVO -524.

**INPUTS**

- `core` - the core: 0 is the one the system starts on.
- `times` - filled in: the cycles of the core's clock spent running
  tasks, in its idle task, and in interrupts and exceptions.

**RESULT**

True; false for a core that is not running, which is every core from
the first false on. `times` is then left as it was.

**BEHAVIOR**

Each core adds up its own time at the outermost entry and exit of
every exception, from its cycle counter: what ran between an exit and
the next entry was its idle task or another task, and what ran
between them was the exception. Every switch from one task to another
happens at an exception's exit, so nothing is missed and nothing is
guessed - a task that runs a moment after each tick is counted as
fully as one that runs all the time.

The figures run up for as long as the core runs. A program reads them
twice and divides the differences: tasks over the sum is how busy the
core was with tasks in between, interrupts over the sum how busy with
interrupts. The cycles are the core's own and only their ratios mean
anything.

The calling core's figures are as of this moment; another core's as
of its last exception, which is at most one of its ticks ago.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: takes the core's own task lists' lock, which keeps its task
  where it is; the figures themselves are the core's own, counted at
  its exceptions and read here as they stand.
- Process: a Task will do.

**OWNERSHIP**

`times` is the caller's.

**NOTES**

The cycles are 64 bits wide, and run for longer than any machine
stays on.

Each task's share of the time in tasks is its own `timeRun()`,
counted at the same moments; a listing reads it under the owning
core's lock (`LockCoreTasks`, `CoreTask` for the running ones), and
`C:Top` does.

**BUGS**

None known.

**SEE ALSO**

`CoreTask`, `SetTaskAffinity`, `LockCoreTasks`

**EXAMPLES**

```zig
var before: sdk.exec.CoreTimes = .{};
_ = sys.ReadCoreTimes(0, &before);
// ... a second later:
var after: sdk.exec.CoreTimes = .{};
_ = sys.ReadCoreTimes(0, &after);
const tasks = after.tasks - before.tasks;
const all = tasks + (after.idle - before.idle) + (after.interrupts - before.interrupts);
const busy_percent = if (all == 0) 0 else tasks * 100 / all;
```

## ReadLog

Reads the system log from a byte's running number on.

**SYNOPSIS**

```zig
fn ReadLog(base: *ExecBase, position: *u64, buffer: [*]u8, size: u32) u32
```

**SINCE**

1.0. LVO -468.

**INPUTS**

- `position` - the running number of the first byte wanted: 0 for the
  oldest the ring still holds. Moved past the last byte copied.
- `buffer` - where the bytes go.
- `size` - how many bytes `buffer` holds.

**RESULT**

How many bytes were copied; 0 when there is nothing after `position`.

**BEHAVIOR**

The log is everything written to the raw port - kprintf, RawPutChar -
since the boot, each line with its time and writer in front. exec keeps
the last 16 KiB of it. Every byte has a running number that never
wraps, so a reader keeps the number it has read up to and calls again
for what came after.

A reader that fell further behind than the ring holds gets the oldest
byte still kept: the new position less the count is where the copy
started, and that less the position asked for is how much was lost.

Any number of readers read beside each other; reading takes nothing
away.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none needed. It holds this core's interrupts off, and the other
  core's writes out, while it copies.
- Process: a Task will do.

**OWNERSHIP**

The bytes are copied into the caller's buffer; nothing is allocated.

**NOTES**

The bytes are text but not NUL-terminated. A read may end in the middle
of a line.

**BUGS**

None known.

**SEE ALSO**

`SetLogSignal`, `RawPutChar`

**EXAMPLES**

```zig
var position: u64 = 0;
var buffer: [512]u8 = undefined;
while (true) {
    const count = sys.ReadLog(&position, &buffer, buffer.len);
    if (count == 0) break;
    _ = dl.Write(dl.Output(), &buffer, count);
}
```

## ReleaseLock

Gives a spinlock back.

**SYNOPSIS**

```zig
fn ReleaseLock(base: *ExecBase, lock: *Lock) void
```

**SINCE**

1.3. LVO -504.

**INPUTS**

- `lock` - a lock the caller took with `AcquireLock` or `AttemptLock`.

**RESULT**

Nothing.

**BEHAVIOR**

Everything written while the lock was held is visible before the lock
is free. Then task switching on this core goes again once it holds no
lock - and with `LOCKF_INTERRUPT` the `Enable` matching the taking's
`Disable` is made: a Disable around it stays. Locks may be given back
in any order.

A lock this core does not hold is left as it is: a recoverable alert
(`AN_LockRule`).

**CONTEXT**

- Waits: no.
- Interrupts: a `LOCKF_INTERRUPT` lock only.
- Locks: gives `lock` back.
- Process: a Task will do.

**OWNERSHIP**

The lock is free again, for any core.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`AcquireLock`, `AttemptLock`, `InitLock`

**EXAMPLES**

```zig
sys.AcquireLock(&unit.lock);
defer sys.ReleaseLock(&unit.lock);
```

## ReleaseOtherCores

Lets go of the cores `HoldOtherCores` held.

**SYNOPSIS**

```zig
fn ReleaseOtherCores(base: *ExecBase) void
```

**SINCE**

1.4. LVO -512.

**INPUTS**

None.

**RESULT**

Nothing: when it returns, every other core has left its loop.

**BEHAVIOR**

Each held core goes back to what it was doing - an interrupt it was in,
or a spin it parked from. With one core running, nothing is done.

**CONTEXT**

- Waits: no.
- Interrupts: masked by the caller, as for `HoldOtherCores`.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`HoldOtherCores`

**EXAMPLES**

```zig
sys.HoldOtherCores();
defer sys.ReleaseOtherCores();
```

## ReleaseSemaphore

Gives back one obtain, and hands the semaphore on when it was the last.

**SYNOPSIS**

```zig
fn ReleaseSemaphore(base: *ExecBase, sem: *SignalSemaphore) void
```

**SINCE**

1.0. LVO -248.

**INPUTS**

- `sem` - a semaphore this task holds.

**RESULT**

Nothing.

**BEHAVIOR**

The last release gives it to the next waiter: **an exclusive waiter
alone, or every shared waiter at the head of the queue together.** The
semaphore is never let go for whoever asks next, so the order of the
queue is the order it is granted in.

Releasing one this task does not hold raises `AN_SemCorrupt`. It is an
alert rather than an ignored mistake because the alternative is a
semaphore whose count no longer means anything, which fails later and
somewhere else.

**CONTEXT**

- Waits: no, but handing the semaphore on signals a task, which may
  switch.
- Interrupts: no. It may take exec's semaphore lock, and may signal.
- Locks: none when it hands nothing on - one compare-and-swap on the
  semaphore, with this core's interrupts masked for a moment. The last
  release with tasks waiting takes exec's semaphore lock to hand it
  on.
- Process: a Task will do, and it must be **the task that obtained
  it**.

**OWNERSHIP**

One obtain is given back. Whatever the semaphore guarded must not be
touched after the last release.

**BUGS**

None known.

**SEE ALSO**

`ObtainSemaphore`, `ReleaseSemaphoreList`, `Vacate`

**EXAMPLES**

```zig
defer sys.ReleaseSemaphore(&self.lock);
```

## ReleaseSemaphoreList

Gives back every semaphore on a list.

**SYNOPSIS**

```zig
fn ReleaseSemaphoreList(base: *ExecBase, list: *List) void
```

**SINCE**

1.0. LVO -260.

**INPUTS**

- `list` - the list that was obtained. It must hold **the same
  semaphores**: one that joined it since is released too, and one that
  left is not.

**RESULT**

Nothing.

**BEHAVIOR**

Each is released in turn, and each may hand itself to its next waiter.
A semaphore on the list that this task does not hold raises
`AN_SemCorrupt`, which is how a list that changed under the holder makes
itself known.

**CONTEXT**

- Waits: no, but it may signal and so may switch.
- Interrupts: no. It takes exec's semaphore lock.
- Locks: takes exec's semaphore lock for a moment.
- Process: a Task will do, and it must be the task that obtained them.

**OWNERSHIP**

Every hold is given back.

**BUGS**

None known.

**SEE ALSO**

`ObtainSemaphoreList`, `ReleaseSemaphore`

**EXAMPLES**

```zig
defer sys.ReleaseSemaphoreList(&li.lock_list);
```

## RemDevice

Asks a device to go away, through its own Expunge vector.

**SYNOPSIS**

```zig
fn RemDevice(base: *ExecBase, dev: *Device) ?*anyopaque
```

**SINCE**

1.0. LVO -316.

**INPUTS**

- `dev` - a device on the device list.

**RESULT**

What the Expunge vector answered: null, or the seglist of a loaded
module the caller should unload.

**BEHAVIOR**

As `RemLibrary`: it asks rather than tells, inside the device's own
lock. A device with anything open marks itself and goes on its last
`CloseDevice`; one nobody has open is marked going and its vector runs
with nothing held. A device in the ROM keeps itself, which is read from
it still being on the list.

**CONTEXT**

- Waits: for the device's lock and exec's library list while others
  hold them; and the vector may close what it opened.
- Interrupts: no. It takes semaphores.
- Locks: takes the device's own lock and exec's library list, both
  semaphores; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

If the device went, its memory is gone. A non-null result is a seglist
the caller now owns.

**BUGS**

None known.

**SEE ALSO**

`AddDevice`, `CloseDevice`, `RemLibrary`

**EXAMPLES**

```zig
_ = sys.RemDevice(dev);
```

## RemHead

Takes the first node off a list and answers it.

**SYNOPSIS**

```zig
fn RemHead(base: *ExecBase, list: *List) ?*Node
```

**SINCE**

1.0. LVO -76.

**INPUTS**

- `list` - the list to take from.

**RESULT**

The node that was at the head, or null if the list was empty.

**BEHAVIOR**

The test for empty is what makes this different from `Remove` on the
first node, and is why a queue is drained with this rather than by
asking whether the list is empty first - the question and the answer are
one call, so nothing can change between them.

**CONTEXT**

- Waits: no.
- Interrupts: safe in itself; the caller's locking is what decides.
- Locks: none taken here; the caller holds whatever guards the list.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The node is the caller's again.

**BUGS**

None known.

**SEE ALSO**

`RemTail`, `AddTail`, `GetMsg`

**EXAMPLES**

```zig
while (sys.RemHead(&list)) |node| {
    // ... this one is ours now ...
}
```

## RemIntServer

Takes a server off an interrupt number's chain.

**SYNOPSIS**

```zig
fn RemIntServer(base: *ExecBase, int_number: u32,
    interrupt: *Interrupt) void
```

**SINCE**

1.0. LVO -136.

**INPUTS**

- `int_number` - the number the server is on.
- `interrupt` - the server to remove.

**RESULT**

Nothing.

**BEHAVIOR**

Removing the last user of a number releases its CPU line, which is what
keeps the twelve from being spent on devices that are no longer open.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It takes Disable.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The `Interrupt` is the caller's again. It is safe
to free once this returns: Disable is held across the removal, so no
interrupt can be part-way through the chain.

**BUGS**

None known.

**SEE ALSO**

`AddIntServer`, `SetIntVector`

**EXAMPLES**

```zig
sys.RemIntServer(intbits.INTB_GPIO, &server);
```

## RemLibrary

Asks a library to go away, through its own Expunge vector.

**SYNOPSIS**

```zig
fn RemLibrary(base: *ExecBase, lib: *Library) ?*anyopaque
```

**SINCE**

1.0. LVO -28.

**INPUTS**

- `lib` - a library on the library list.

**RESULT**

What the Expunge vector answered: null, or the seglist of a loaded
module the caller should now unload. A module in the ROM always answers
null, since it has no segments.

**BEHAVIOR**

It asks rather than tells, and the library decides. The standard
Expunge (`libExpunge`) takes the library off the list (`DetachLibrary`)
and frees it when nobody has it open, and otherwise only sets
`LIBF_DELEXP` so that it goes on its last `CloseLibrary`. A library in
the ROM keeps itself by answering without doing anything, and exec reads
that from the library still being on its list when the vector returns.

So a caller cannot conclude from the result that the library went. What
it went by is whether it is still on the list.

It takes the library's own lock, so no Open or Close of it is running.
One that is open has its vector run inside the lock, and is only
marked. One nobody has open is marked going (`LIBF_GOING`) under exec's
library list - from then on no Open finds it - and its vector runs with
nothing held, since it may close what it opened. A library an Open is
on its way to is left alone.

**CONTEXT**

- Waits: for the library's lock and exec's library list while others
  hold them; and the vector may close other libraries.
- Interrupts: no. It takes semaphores.
- Locks: takes the library's own lock and exec's library list, both
  semaphores; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

If the library went, its memory is gone and the base must not be touched
again. A non-null result is a seglist the caller now owns.

**NOTES**

This is also how memory is reclaimed under pressure:
`flushLibraries` (library/_library.zig) is a low-memory handler that
walks the library and device lists calling this on everything nobody
has open.

**BUGS**

None known.

**SEE ALSO**

`AddLibrary`, `CloseLibrary`, `RemDevice`

**EXAMPLES**

```zig
if (sys.RemLibrary(lib)) |seg_list| {
    dos.UnLoadSeg(seg_list);
}
```

## RemMemHandler

Takes a low-memory handler off the list.

**SYNOPSIS**

```zig
fn RemMemHandler(base: *ExecBase, handler: *Interrupt) void
```

**SINCE**

1.0. LVO -124.

**INPUTS**

- `handler` - one that was added with `AddMemHandler`.

**RESULT**

Nothing.

**BEHAVIOR**

It comes off the list and is not asked again.

**CONTEXT**

- Waits: no.
- Interrupts: no. It takes the memory handlers' semaphore, so a handler
  running is finished first.
- Locks: takes the memory handlers' semaphore; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The `Interrupt` is the caller's again and may be
freed.

**BUGS**

None known.

**SEE ALSO**

`AddMemHandler`

**EXAMPLES**

```zig
sys.RemMemHandler(&handler);
```

## RemPort

Takes a port off the public list.

**SYNOPSIS**

```zig
fn RemPort(base: *ExecBase, port: *MsgPort) void
```

**SINCE**

1.0. LVO -224.

**INPUTS**

- `port` - a port that was added with `AddPort`.

**RESULT**

Nothing.

**BEHAVIOR**

Nothing new can find it. Messages already on its queue are still there
and are still the caller's to deal with - removing a port does not empty
it, and anything already replied to will still arrive.

**CONTEXT**

- Waits: no.
- Interrupts: no. It takes exec's port lock, around the list.
- Locks: takes exec's port lock, around the change. A program walks the port
  list under the same lock, with `LockExecList`.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. Draining the queue before freeing the port is the
caller's.

**BUGS**

None known.

**SEE ALSO**

`AddPort`, `DeleteMsgPort`

**EXAMPLES**

```zig
sys.RemPort(port);
while (sys.GetMsg(port)) |msg| sys.ReplyMsg(msg);
```

## RemResource

Takes a resource off the resource list.

**SYNOPSIS**

```zig
fn RemResource(base: *ExecBase, resource: *anyopaque) void
```

**SINCE**

1.0. LVO -392.

**INPUTS**

- `resource` - one that was added.

**RESULT**

Nothing.

**BEHAVIOR**

Nothing new can find it. **Whoever already has the pointer still has
it**, and since a resource is never closed there is no count to say who
that is - so removing one is only safe when the caller knows by other
means that nobody is using it.

**CONTEXT**

- Waits: no.
- Interrupts: no. It takes exec's library list, a semaphore.
- Locks: takes exec's library list, a semaphore; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`AddResource`, `OpenResource`

**EXAMPLES**

```zig
sys.RemResource(base);
```

## RemSemaphore

Takes a semaphore off the public list.

**SYNOPSIS**

```zig
fn RemSemaphore(base: *ExecBase, sem: *SignalSemaphore) void
```

**SINCE**

1.0. LVO -272.

**INPUTS**

- `sem` - a semaphore that was added with `AddSemaphore`.

**RESULT**

Nothing.

**BEHAVIOR**

Nothing new can find it. Whoever already holds it still does, and
whoever is queued is still queued - so this is not a way to take a lock
away from its holder.

**CONTEXT**

- Waits: no.
- Interrupts: no. It takes exec's semaphore lock, around the list.
- Locks: takes exec's semaphore lock, around the change. A program walks the
  semaphore list under the same lock, with `LockExecList`.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. Making sure nobody holds or wants it before
freeing it is the caller's.

**BUGS**

None known.

**SEE ALSO**

`AddSemaphore`, `FindSemaphore`

**EXAMPLES**

```zig
sys.RemSemaphore(&sem);
```

## RemTail

Takes the last node off a list and answers it.

**SYNOPSIS**

```zig
fn RemTail(base: *ExecBase, list: *List) ?*Node
```

**SINCE**

1.0. LVO -80.

**INPUTS**

- `list` - the list to take from.

**RESULT**

The node that was at the tail, or null if the list was empty.

**BEHAVIOR**

With `AddTail` it makes a stack, as with `RemHead` it makes a queue.

**CONTEXT**

- Waits: no.
- Interrupts: safe in itself; the caller's locking is what decides.
- Locks: none taken here; the caller holds whatever guards the list.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The node is the caller's again.

**BUGS**

None known.

**SEE ALSO**

`RemHead`, `AddTail`

**EXAMPLES**

```zig
const last = sys.RemTail(&list) orelse return;
```

## RemTask

Ends a task, and frees what `CreateTask` allocated for it.

**SYNOPSIS**

```zig
fn RemTask(base: *ExecBase, task: ?*Task) void
```

**SINCE**

1.0. LVO -164.

**INPUTS**

- `task` - the task to end, or **null for the calling task**.

**RESULT**

Nothing, and for null it does not return at all.

**BEHAVIOR**

**First, the semaphores it still holds are let go**, each as often as it
holds it, so whoever is queued behind it gets it - whatever state the
data under the lock was left in. A task removed while it waits for one
is taken out of the queue.

**Then its end hooks** (`AddTaskEndHook`) run, in the order they were
put on, on the task calling this and with nothing held - what libraries
held for the task is let go while the task is still there. intuition
closes the windows the task left open this way.

**Then its private memory** - every block with its number and
MEMF_PRIVATE - is freed. A task removing itself keeps a private block
its stack is in until it has gone.

Each of the three is a line on the log when there was anything to give
back: a task that ends holding a lock, a window or a private block has
a bug, and the line names the task.

**Removing yourself** cannot free your own stack, because you are still
running on it. The task is marked and the processor given up, and the
scheduler frees the memory once nothing is running on it any more.

**Removing another task** takes it off whichever list it is on and frees
its memory there and then. One running on the other core is stopped
first: that core switches it out at its next switch point - outside
Disable and any spinlock - and the caller waits for that, in `Wait`, before
the end hooks run.

Either way, only what `CreateTask` allocated is freed. A task the caller
laid out by hand has its own memory back and nothing has been done to
it. A killed task (Kill on the Software Failure requester, `s3> kill`)
keeps its Task and name where they were, its stack given back: a port
or a request may still name it.

**CONTEXT**

- Waits: for a task running on the other core, until that core has
  switched it out (its `SIGF_SINGLE`); in end hooks that wait. For null
  it never returns, which is not the same thing.
- Interrupts: no. It takes the task lists' lock, may free memory, and runs the
  task's end hooks.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Memory from `CreateTask` goes back to the system, its semaphores to
whoever waits for them, its private memory to the system, and what a
library held for the task through an end hook goes back to that
library. Shared memory the task allocated, its ports and its signals
are not freed - something else may still use them - so a task that is
removed from outside leaks those. That is why a task is normally asked
to end itself.

**NOTES**

It does not warn the task or give it a chance to clean up. `Signal` with
`SIGBREAKF_CTRL_C` is how a task is asked rather than told.

**BUGS**

None known.

**SEE ALSO**

`AddTask`, `CreateTask`, `Signal`, `AddTaskEndHook`

**EXAMPLES**

```zig
sys.RemTask(null); // does not return
```

## RemTaskEndHook

Take a hook off the task it waits on, so it does not run.

**SYNOPSIS**

```zig
fn RemTaskEndHook(base: *ExecBase, hook: *TaskEndHook) void
```

**SINCE**

1.1. LVO -484.

**INPUTS**

- `hook` - a hook put on with `AddTaskEndHook`, or one that has run or
  was never put on.

**RESULT**

Nothing.

**BEHAVIOR**

A hook on a task's list is taken off it and will not run; its `task` is
null again. A hook on no list - one that has run, or never was put on -
is left as it is, so a library may call this whatever has happened.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: takes the task lists' lock, which the hooks are kept under.
- Process: a Task will do.

**OWNERSHIP**

The hook is the caller's again, to free or put on another task.

**NOTES**

What a library calls when a task gives back what it held: nothing is
left for the task's end to do.

**BUGS**

None known.

**SEE ALSO**

`AddTaskEndHook`, `RemTask`

**EXAMPLES**

```zig
sys.RemTaskEndHook(&owner.hook);
sys.FreeVec(owner);
```

## Remove

Takes a node off whatever list it is on.

**SYNOPSIS**

```zig
fn Remove(_: *ExecBase, node: *Node) void
```

**SINCE**

1.0. LVO -72.

**INPUTS**

- `node` - a node that is **on** a list. It is not checked, and removing
  one that is not writes through whatever its links happen to hold.

**RESULT**

Nothing.

**BEHAVIOR**

The list is not named because the node's own links are enough to find
its neighbours. Two pointer writes, and the node's own links are left as
they were - so a node just removed still points into the list and must
not be removed twice.

**CONTEXT**

- Waits: no.
- Interrupts: safe in itself; the caller's locking is what decides.
- Locks: none taken here; the caller holds whatever guards the list.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The node is the caller's again and may now be
freed.

**NOTES**

Removing while walking a list works, because the iterator reads the
successor before handing a node over.

**BUGS**

None known.

**SEE ALSO**

`RemHead`, `RemTail`, `Insert`

**EXAMPLES**

```zig
sys.Remove(&node);
```

## RemoveMsg

Takes `msg` off `port` if it is still on it.

**SYNOPSIS**

```zig
fn RemoveMsg(base: *ExecBase, port: *MsgPort, msg: *Message) bool
```

**SINCE**

1.6. LVO -540.

**INPUTS**

- `port` - the port the message was put to.
- `msg` - the message.

**RESULT**

True when it was on the port and is off it now; false when it was not
there - taken by `GetMsg` already, or never put.

**BEHAVIOR**

The port's queue is walked and changed under exec's port lock, which is
what `PutMsg`, `GetMsg` and `ReplyMsg` change it under. So it holds
against a message put on the same port from the other core or from an
interrupt meanwhile, which a list walked under any other lock does not.

What a device's AbortIO needs: a request still queued on its unit's port
is taken back here, and one that is not is somewhere else - in the
device's own lists, or being worked on.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It takes exec's port lock, which masks the core's
  interrupts.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

A message taken off is the caller's to reply or to put again.

**NOTES**

The walk is as long as the queue.

**BUGS**

None known.

**SEE ALSO**

`GetMsg`, `PutMsg`, `AbortIO`

**EXAMPLES**

```zig
if (sys.RemoveMsg(&unit.msg_port, &io.message)) {
    io.err = IOERR_ABORTED;
    sys.ReplyIO(io);
}
```

## ReplyIO

For a device: finishes a request and sends it back.

**SYNOPSIS**

```zig
fn ReplyIO(base: *ExecBase, io: *IORequest) void
```

**SINCE**

1.0. LVO -340.

**INPUTS**

- `io` - the request the device has finished, its error already set.

**RESULT**

Nothing.

**BEHAVIOR**

A request still marked `IOF_QUICK` was finished inside BeginIO and needs
no reply - the caller is reading the error directly - so nothing is
sent. Any other goes back to its reply port.

That single test is what lets a device write one ending for both paths.

**CONTEXT**

- Waits: no.
- Interrupts: **safe, and that is what it is for.** A device's interrupt
  finishes the request the task started.
- Locks: none needed.
- Process: a Task will do; an interrupt will do.

**OWNERSHIP**

The request goes back to whoever sent it and the device must not touch
it again.

**NOTES**

This is a device's call, not a caller's. A request must not be finished
twice, which is what a device's own done flag is for.

**BUGS**

None known.

**SEE ALSO**

`DoIO`, `SendIO`, `ReplyMsg`

**EXAMPLES**

```zig
io.err = 0;
sys.ReplyIO(io);
```

## ReplyMsg

Sends a message back to whoever sent it.

**SYNOPSIS**

```zig
fn ReplyMsg(base: *ExecBase, msg: *Message) void
```

**SINCE**

1.0. LVO -212.

**INPUTS**

- `msg` - a message the caller took with `GetMsg`.

**RESULT**

Nothing.

**BEHAVIOR**

It goes on the sender's reply port and that port's action is done, so
replying wakes the sender exactly as sending woke the receiver.

**A message with no reply port** is marked as free and nothing else
happens. That is how a sender says "this one is one-way, do not answer
it" - and how the receiver tells one from the other without being told.

The message's type says which way round it is, so a sender can check
that what came back is a reply.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It takes exec's port lock, which masks the core's
  interrupts.
- Locks: takes exec's port lock. The reply port belongs to the sender, which
  is waiting for this and so cannot have gone away.
- Process: a Task will do.

**OWNERSHIP**

The message goes back to the sender and must not be touched again. For a
one-way message with no reply port, it is the receiver's to free.

**BUGS**

None known.

**SEE ALSO**

`GetMsg`, `PutMsg`, `ReplyIO`

**EXAMPLES**

```zig
sys.ReplyMsg(msg);
```

## ResModules

Hands back the table of resident modules.

**SYNOPSIS**

```zig
fn ResModules(base: *ExecBase) ?[*]const ?*const Resident
```

**SINCE**

1.0. LVO -436.

**INPUTS**

None.

**RESULT**

The tags in priority order, **null-terminated**, or null if the scan
never ran - which is the case in a host test, where exec is built
without a boot image.

**BEHAVIOR**

Priority order is boot order, so reading this is reading the order the
machine started its modules in.

**No lock is needed**: the table is built once by the boot scan and
never changes afterwards. It is the one piece of exec's state that can
be walked freely.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The table is exec's and the tags are in the ROM
image.

**BUGS**

None known.

**SEE ALSO**

`FindResident`, `InitCode`, `LockExecList`

**EXAMPLES**

```zig
const table = sys.ResModules() orelse return;
var i: usize = 0;
while (table[i]) |tag| : (i += 1) { ... }
```

## ResetWaitable

Makes a waitable unsignalled again, for the next time it is waited on.

**SYNOPSIS**

```zig
fn ResetWaitable(base: *ExecBase, waitable: *Waitable) void
```

**SINCE**

1.14. LVO -568.

**INPUTS**

- `waitable` - the waitable.

**RESULT**

Nothing.

**BEHAVIOR**

Only the state changes: a task waiting on it goes on waiting. A
waitable is reset before the thing it stands for is started - the job
handed out, the frame asked for - so that a signal from it cannot come
before the reset and be lost.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none.
- Process: a Task or an interrupt.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`SignalWaitable`, `WaitForAny`

**EXAMPLES**

```zig
sys.ResetWaitable(&job.done);
startJob(&job);
_ = sys.WaitForAny(&.{&job.done}, 1, exec.WAIT_FOREVER);
```

## SafePutToPort

Puts a message to the public port of a name, if there is one.

**SYNOPSIS**

```zig
fn SafePutToPort(base: *ExecBase, message: *Message, name: [*:0]const u8) bool
```

**SINCE**

1.7. LVO -544.

**INPUTS**

- `message` - what is sent, its `reply_port` set if an answer is wanted.
- `name` - the port's name, matched exactly.

**RESULT**

True when the port was there and has the message; false when no port
of that name is on the list, and the message is still the caller's.

**BEHAVIOR**

The port is looked for and the message put on it as `PutMsg` puts one -
the port's action done - without exec's port lock being let go in
between. `RemPort` takes the same lock, so a port found here is still
on the list when the message reaches it: its owner, who takes it off
and then answers what is on it before it deletes the port, answers
this message too. `FindPort` followed by `PutMsg` leaves a moment in
which the owner may take the port off and delete it, and the message
would go to memory that is no longer a port.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It takes exec's port lock, which masks the core's
  interrupts.
- Locks: takes exec's port lock for the search and the put.
- Process: a Task will do.

**OWNERSHIP**

On true the message is the port's owner's until it is replied; on false
it is still the caller's.

**NOTES**

The search is as long as the list of public ports.

**BUGS**

None known.

**SEE ALSO**

`FindPort`, `PutMsg`, `AddPort`, `RemPort`

**EXAMPLES**

```zig
if (!sys.SafePutToPort(&request.msg, "counter.port")) return dos.RETURN_WARN;
_ = sys.WaitPort(reply_port);
_ = sys.GetMsg(reply_port);
```

## SendIO

Starts an I/O request and returns at once.

**SYNOPSIS**

```zig
fn SendIO(_: *ExecBase, io: *IORequest) void
```

**SINCE**

1.0. LVO -332.

**INPUTS**

- `io` - a request on an open device, with a reply port.

**RESULT**

Nothing. What happened is learned from `WaitIO` or `CheckIO`.

**BEHAVIOR**

`IOF_QUICK` is **cleared**, so the device always replies and the request
always comes back to its port - even one the device could have finished
at once. That is what makes the request waitable beside everything else
the task is waiting for. The other flags are the command's - a device's
own, such as audio.device's `ADIOF_PERVOL` - and reach the device as
the caller set them.

With no device open the request is left marked quick with
`IOERR_OPENFAIL`, so the `WaitIO` that follows answers that immediately
instead of waiting for a reply that will never come.

**CONTEXT**

- Waits: no. That is the point of it.
- Interrupts: no.
- Locks: no spinlock may be held: the device's BeginIO may do anything.
- Process: a Task will do.

**OWNERSHIP**

The request and its buffers belong to the device from here until it is
collected. Neither may be touched or freed in between - a request on the
stack of a function that returns is the mistake this invites.

**NOTES**

Every `SendIO` owes a `WaitIO` or an `AbortIO` then a `WaitIO`. A
request left outstanding cannot be freed and its device cannot be
closed.

With no device open the request is left marked quick with
`IOERR_OPENFAIL`, so the `WaitIO` that follows answers at once instead
of waiting for a reply that can never come.

A request aborted after a `Wait` that something else ended is replied
to its port, and `WaitIO` then finds it done without waiting: the
port's signal, set by that reply, stays set. A task that sends again
clears it first (`SetSignal(0, port_mask)`), or its next `Wait`
answers at once.

**BUGS**

None known.

**SEE ALSO**

`WaitIO`, `CheckIO`, `AbortIO`, `DoIO`

**EXAMPLES**

```zig
_ = sys.SetSignal(0, port_mask);
sys.SendIO(@ptrCast(io));
const got = sys.Wait(port_mask | exec.SIGBREAKF_CTRL_C);
if (got & exec.SIGBREAKF_CTRL_C != 0) _ = sys.AbortIO(@ptrCast(io));
_ = sys.WaitIO(@ptrCast(io));
```

## SetExcept

Chooses which of the calling task's signals raise its exception code.

**SYNOPSIS**

```zig
fn SetExcept(base: *ExecBase, new_signals: u32, signal_set: u32) u32
```

**SINCE**

1.0. LVO -200.

**INPUTS**

- `new_signals` - the values to write, for the bits in `signal_set`.
- `signal_set` - which bits to change.

**RESULT**

The exception set as it was before the change.

**BEHAVIOR**

A signal in the exception set runs the task's exception code rather than
waking it in the ordinary way - so it interrupts the task wherever it
is, instead of waiting for it to come round to a `Wait`.

The task's exception code must already be set when this is called: if
one of the chosen signals is **already** present, the exception runs
straight away.

**CONTEXT**

- Waits: no.
- Interrupts: no - it is the running task's.
- Locks: takes the task lists' lock. With a spinlock held the exception
  is postponed to the `ReleaseLock`.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

The exception code runs on the task's own stack, in the middle of
whatever it was doing, so it is under an interrupt's constraints rather
than a task's: it must not wait, and what it touches must be safe to
touch at any point in the task's own code.

**BUGS**

None known.

**SEE ALSO**

`Signal`, `Wait`, `SetTrapCode`

**EXAMPLES**

```zig
const old = sys.SetExcept(exec.SIGBREAKF_CTRL_C, exec.SIGBREAKF_CTRL_C);
```

## SetFunction

Replaces one entry of a library's jump table and answers the old one.

**SYNOPSIS**

```zig
fn SetFunction(base: *ExecBase, lib: *Library, offset: isize,
    new: *const anyopaque) *const anyopaque
```

**SINCE**

1.0. LVO -40.

**INPUTS**

- `lib` - the library to patch.
- `offset` - the slot's LVO. Negative, and a whole number of slots, and
  within the table: `-offset <= lib.neg_size`.
- `new` - the function to put there. It is called with the library's own
  base as its first argument, exactly as the one it replaces was, so it
  must have that signature.

**RESULT**

The function that was in the slot. A patch keeps it and calls it to pass
the work on, which is how a replacement adds behaviour rather than
replacing it.

**BEHAVIOR**

The table's checksum is taken again, so a patched library does not look
corrupted afterwards.

This is the one place an LVO arrives at run time rather than as a
constant, so it is the one place the range is worth checking: writing
outside the table would put a function pointer into somebody else's
memory and be found later, somewhere else. The check costs nothing,
because it runs when a module patches a vector and not when anything
calls one.

**CONTEXT**

- Waits: no.
- Interrupts: no. It takes exec's library list, a semaphore.
- Locks: takes exec's library list, a semaphore, so two patches never cross;
  no spinlock may be held. A caller already inside the old function goes on
  in it.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The old function pointer is the caller's to keep
and to put back.

**NOTES**

A task may be executing the old function while it is replaced, so a
patch cannot assume the old one is idle, and code that is patched out
cannot be freed on the strength of having been patched out.

This is the mechanism the whole tree's first rule exists for: every call
to a function that has an LVO goes through the jump table, so that
anything can be stood in front of. A module that calls its own
implementation directly has a private door that no patch can see.

**BUGS**

None known.

**SEE ALSO**

`SetRamLib`, `MakeLibrary`

**EXAMPLES**

```zig
const old = sys.SetFunction(&sys.lib, exec.LVO.OpenLibrary,
    exec.vec(myOpenLibrary));
```

## SetIntVector

Installs the one handler of an interrupt number.

**SYNOPSIS**

```zig
fn SetIntVector(base: *ExecBase, int_number: u32,
    interrupt: ?*Interrupt) ?*Interrupt
```

**SINCE**

1.0. LVO -128.

**INPUTS**

- `int_number` - a source from `sdk.hardware.intbits`. Out of range is
  fatal.
- `interrupt` - an `Interrupt` whose `code` is an `IntHandlerFn`, called
  with its `data` and the number; or null, which removes the handler.

**RESULT**

The handler that was there, or null if there was none.

**BEHAVIOR**

A number with a handler gets a CPU line of its own, because a handler is
not required to say whether its hardware raised the interrupt. So
installing one may take the last free line, and finding none is fatal -
there is no useful way to carry on with an interrupt that cannot be
delivered.

Adding the first handler or server routes the number; removing the last
releases it; gaining or losing a handler routes it again, because that
is what changes whether it may share.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It takes Disable, which an interrupt may.
- Locks: takes Disable, which guards the vectors, since they are what
  interrupts themselves touch.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The `Interrupt` stays the caller's and must
outlive its place in the vector - and must stay reachable with the
caches in whatever state an interrupt finds them.

**NOTES**

A handler's state belongs in internal memory. `MEMF_ANY` takes PSRAM
first on this machine, and an interrupt reading its own state out of
memory that two DMA channels are working is measurably slower - 262 late
refills in 62 idle seconds, against 0 for the same code in internal
memory.

**BUGS**

None known.

**SEE ALSO**

`AddIntServer`, `RemIntServer`, `IntVector`, `Cause`

**EXAMPLES**

```zig
const old = sys.SetIntVector(intbits.INTB_UART0, &my_handler);
```

## SetLogSignal

Asks for signals when something is added to the system log, or stops them.

**SYNOPSIS**

```zig
fn SetLogSignal(base: *ExecBase, task: ?*Task, signal_mask: u32) bool
```

**SINCE**

1.0. LVO -472.

**INPUTS**

- `task` - the task to signal; null for the caller.
- `signal_mask` - the signals it is sent; 0 to send none any more.

**RESULT**

True when the task follows the log as asked (or, for 0, no longer
does); false when there is no room for another follower.

**BEHAVIOR**

A follower is signalled at most every ten ticks, and only when
something was added since the last time - not for every line - so it
reads with `ReadLog` what came in a batch. A task that asks again gets
the new mask in place of the old one.

Six tasks may follow the log at once; usbserial.device is one of them,
for the USB console's copy.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none needed. It holds interrupts off while it changes the
  followers.
- Process: a Task will do.

**OWNERSHIP**

exec keeps the task's address until it is set to 0 again: a task must
stop following before it ends.

**NOTES**

The signals are the task's own, allocated with `AllocSignal`.

**BUGS**

None known.

**SEE ALSO**

`ReadLog`, `AllocSignal`, `Wait`

**EXAMPLES**

```zig
const bit = sys.AllocSignal(-1);
_ = sys.SetLogSignal(null, @as(u32, 1) << @intCast(bit));
// ... Wait, ReadLog ...
_ = sys.SetLogSignal(null, 0);
sys.FreeSignal(bit);
```

## SetMem

Fills memory with one byte value.

**SYNOPSIS**

```zig
fn SetMem(_: *ExecBase, dest: *anyopaque, value: u8, size: usize) void
```

**SINCE**

1.0. LVO -308.

**INPUTS**

- `dest` - where to fill. Any alignment.
- `value` - the byte to write everywhere.
- `size` - how many bytes. 0 does nothing.

**RESULT**

Nothing.

**BEHAVIOR**

Bytes up to a word boundary, then whole words, then the bytes left.

A program's memset - what its `@memset` becomes - is this call
(sdk/libs/exec/libc.zig).

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none taken, none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

`MEMF_CLEAR` on an allocation does this for the zero case without a
second pass over the memory.

**BUGS**

None known.

**SEE ALSO**

`CopyMem`, `AllocMem`

**EXAMPLES**

```zig
sys.SetMem(buf, 0, len);
```

## SetMemOwner

Gives a block to another task, or to the system.

**SYNOPSIS**

```zig
fn SetMemOwner(base: *ExecBase, memory_block: ?*anyopaque,
    task: ?*Task) bool
```

**SINCE**

1.11. LVO -556.

**INPUTS**

- `memory_block` - what `AllocMem` or `AllocVec` answered.
- `task` - the new owner, or null for the system. A task not started
  yet will do: it is given its number here (`Task.id`), and `AddTask`
  keeps it.

**RESULT**

True when the block is marked; false for null and for a block that is
not one in use - in no region, freed already, or its MemBlock written
over.

**BEHAVIOR**

The block's MemBlock is changed to name the new owner; its size and
MEMF_PRIVATE stay. Nothing else changes: the block stays where it is,
and whoever frees it frees it as before. A private block is freed when
its new owner ends, if nothing has freed it by then (`RemTask`).

It is for memory one task makes for another: a parent laying out what
its child starts with - dos copies a new process's variables and path
so - or a block whose holder moves to another task. The tools that show
who holds what (`Avail OWNERS`, `MemMap`) then show it under the task
that holds it, and not under the one that allocated it, which may have
ended long before.

**CONTEXT**

- Waits: no.
- Interrupts: no. It takes exec's memory lock.
- Locks: takes Disable when it numbers a task, then exec's memory lock;
  no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands but the mark: the caller must hold the block, so
that nothing frees it meanwhile.

**NOTES**

MEMOWNER_SYSTEM is what exec's own tasks have as their number, so a
block given to one of them is the system's.

**BUGS**

None known.

**SEE ALSO**

`AllocMem`, `AddTask`, `BeginSystemMemory`

**EXAMPLES**

```zig
// What the child starts with is the child's, though made here.
_ = sys.SetMemOwner(startup, &child.task);
_ = sys.AddTask(&child.task, &childCode, null);
```

## SetRamLib

Tells exec where the module loader's base is.

**SYNOPSIS**

```zig
fn SetRamLib(base: *ExecBase, loader: ?*anyopaque) void
```

**SINCE**

1.0. LVO -440.

**INPUTS**

- `loader` - the loader's own base, or null to say there is none.

**RESULT**

Nothing.

**BEHAVIOR**

exec stores the word. It is one pointer that a module has nowhere else
to put - and the loader's base, through which exec hands it the
segments of a module that went (`UnLoadModule`, SINCE 1.25): at a last
close, at an opener's base's close, in the low-memory flush. So it is a
library's base with that call in its jump table, ramlib.library's.

The reason it has nowhere else is worth stating, since it is the only
thing this call is for. ramlib.library replaces exec's `OpenLibrary` and
`OpenDevice` with `SetFunction`, and a replaced vector is handed exec's
base, not the replacement's - so it has no way to reach its own state.
It cannot keep that state in its own image either, since a ROM image is
read only. So exec holds the word.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It is one store.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated, and exec takes no responsibility for what the
pointer names.

**BUGS**

None known.

**SEE ALSO**

`RamLib`, `SetFunction`, `OpenLibrary`

**EXAMPLES**

```zig
sys.SetRamLib(base);
```

## SetSignal

Reads or changes the calling task's signals without waiting.

**SYNOPSIS**

```zig
fn SetSignal(base: *ExecBase, new_signals: u32, signal_mask: u32) u32
```

**SINCE**

1.0. LVO -184.

**INPUTS**

- `new_signals` - the values to write, for the bits in `signal_mask`.
- `signal_mask` - which bits to change. 0 changes nothing.

**RESULT**

The whole received set as it was **before** the change.

**BEHAVIOR**

`SetSignal(0, 0)` changes nothing and answers the current signals, which
is how a program checks for Ctrl-C without waiting and without taking
the signal away from anyone.

`SetSignal(0, mask)` clears those bits and says what they were, which is
how one is consumed.

**CONTEXT**

- Waits: no. It is the call for when waiting is what you do not want.
- Interrupts: no - it reads the running task, and an interrupt has none
  of its own.
- Locks: takes the task lists' lock.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`Wait`, `Signal`

**EXAMPLES**

```zig
if (sys.SetSignal(0, 0) & exec.SIGBREAKF_CTRL_C != 0) {
    // asked to stop; the signal is still set for whoever else looks
}
```

## SetTaskAffinity

Sets the core a task keeps to.

**SYNOPSIS**

```zig
fn SetTaskAffinity(base: *ExecBase, task: ?*Task, core: u32) u32
```

**SINCE**

1.4. LVO -516.

**INPUTS**

- `task` - the task; null for the caller.
- `core` - the core's own number, counted from 0, to keep it there;
  `ANY_CORE` for whichever core is free.

**RESULT**

The core it kept to before, as `core`.

**BEHAVIOR**

The core is the task's `core` field. Every dispatcher reads it each
time it picks a task, so the change holds from the next pick on: a
ready task is offered to the core it belongs on now, and a running one
on a core it may no longer use is switched out at that core's next
switch point and taken up by the right one.

The idle tasks keep to a core each, and so does the code that must -
the Wi-Fi vendor code to core 0.

A task kept to a core that is not running never runs, and so does one
kept to a core the machine does not have: `CoreTask` answers null past
the last core there is, which is how many there are.

**CONTEXT**

- Waits: no, but the caller may switch - to the other core, when it
  pinned itself away from this one.
- Interrupts: no. It takes the task lists' lock.
- Locks: takes the task lists' lock. With a spinlock held the move
  waits for the `ReleaseLock`, as every switch does.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

A task that is to keep to a core from its first instruction has that
core in the `Task` handed to `AddTask`; dos's `NP_Affinity` does it for
a process.

**BUGS**

None known.

**SEE ALSO**

`SetTaskPri`, `CreateTask`, `AddTask`

**EXAMPLES**

```zig
// A task made already, moved to core 0.
_ = sys.SetTaskAffinity(task, 0);

// One that keeps to a core from its first instruction: it is in the
// Task before AddTask.
radio.task = .{ .node = .{ .name = "radio", .pri = 5 }, .core = 0, .sp_lower = lower, .sp_upper = upper };
_ = sys.AddTask(&radio.task, &radioCode, null);

// Back to whichever core is free.
_ = sys.SetTaskAffinity(task, sdk.exec.ANY_CORE);
```

## SetTaskEndMsg

Has `msg` replied to its reply port once `task` is gone.

**SYNOPSIS**

```zig
fn SetTaskEndMsg(base: *ExecBase, task: ?*Task, msg: ?*Message) void
```

**SINCE**

1.6. LVO -536.

**INPUTS**

- `task` - the task; null for the caller.
- `msg` - the message, its reply port set; null takes one set before
  back.

**RESULT**

Nothing.

**BEHAVIOR**

The message comes back once the task has ended - returned, or
`RemTask` - and the core it ran on has switched away from it, so nothing
runs on its stack any more; after its memory, if exec allocated it, has
been given back. That is the moment the code it ran may be unloaded and
the memory it ran in freed, which is what this is for: a server whose
sessions run its code, a device whose unit task does, waits for the
message before it lets that code go.

A message rather than a signal, so that one task waiting for many
counts every one: signals of the same bit run together, messages queue.

It is replied from the core's next exception exit after the switch, as
an interrupt would reply it - so the reply port signals its task or
ignores; a port that causes a software interrupt is not served. The
core brings that exit at once with its own cross-core interrupt (SINCE
1.26): the reply comes some 14 us after the task ended on the VF2.

**CONTEXT**

- Waits: no.
- Interrupts: no. It takes the task lists' lock.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The message is exec's from now until it comes back; its reply port must
still be there then.

**NOTES**

**Set it before the task can end**: in the `Task` handed to `AddTask`
(`end_msg`), with dos's `NP_EndMsg` for a process, or from the task
itself. A task that ended already is gone, and nothing comes back.

**BUGS**

None known.

**SEE ALSO**

`RemTask`, `AddTaskEndHook`, `AddTask`, `ReplyMsg`

**EXAMPLES**

```zig
var ended: Message = .{ .reply_port = port };
sys.SetTaskEndMsg(worker, &ended);
// ... once its code may go:
_ = sys.WaitPort(port);
_ = sys.GetMsg(port);
```

## SetTaskPri

Changes a task's priority, and reschedules if that changed who should run.

**SYNOPSIS**

```zig
fn SetTaskPri(base: *ExecBase, task: *Task, pri: i8) i8
```

**SINCE**

1.0. LVO -172.

**INPUTS**

- `task` - the task to change. Its own, or another's.
- `pri` - the new priority, -128 to 127. Higher runs first.

**RESULT**

The priority it had.

**BEHAVIOR**

A ready task is requeued, so it takes its new place among its equals -
and since `Enqueue` puts it behind the ones already there, raising a
task to a priority it already had moves it to the back of that group.

A switch is asked for when the change made one right: the task lowered
itself below a ready task, or another task was raised above the running
one. It is taken at the `Enable` here, or postponed by a spinlock held.

**CONTEXT**

- Waits: no, but it may switch.
- Interrupts: no. It takes the task lists' lock.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

Priority is not a share of the processor. A higher-priority task that is
ready runs, and the ones below it do not run at all until it waits - so
a busy task at a high priority starves everything under it rather than
being favoured over it.

**BUGS**

None known.

**SEE ALSO**

`AddTask`, `FindTask`, `Wait`

**EXAMPLES**

```zig
const old = sys.SetTaskPri(sys.FindTask(null).?, 5);
defer _ = sys.SetTaskPri(sys.FindTask(null).?, old);
```

## SetTrapCode

Sets the running task's trap code, which takes its CPU exceptions.

**SYNOPSIS**

```zig
fn SetTrapCode(base: *ExecBase, code: ?TrapFn, data: ?*anyopaque) ?TrapFn
```

**SINCE**

1.0. LVO -156.

**INPUTS**

- `code` - called with a `TrapInfo` and `data` when this task takes a
  CPU exception; null to have none. It answers non-zero if it dealt with
  the exception.
- `data` - passed to `code` untouched.

**RESULT**

The trap code that was there, to be put back.

**BEHAVIOR**

It is the **running** task's that is set, so a task can only do this to
itself.

When an exception arrives the trap code runs, and answering non-zero
means "handled": execution then carries on at `info.pc`, which the trap
code may have changed to step over the instruction that faulted. Any
other answer, or no trap code at all, ends in a dead-end alert.

**CONTEXT**

- Waits: no. **The trap code itself must not wait**: it runs in the
  exception, not on the task's own time.
- Interrupts: no - it reads the running task, and an interrupt has none
  of its own.
- Locks: none needed. The field belongs to the one task that can write it.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. `data` stays the caller's and must outlive the
trap code's time installed.

**BUGS**

None known.

**SEE ALSO**

`Alert`, `AddTask`

**EXAMPLES**

```zig
const old = sys.SetTrapCode(&myTrap, self);
defer _ = sys.SetTrapCode(old, null);
```

## ShareWork

Does a job in parts, at once on several cores.

**SYNOPSIS**

```zig
fn ShareWork(base: *ExecBase, work: WorkFn, data: ?*anyopaque, parts: u32) u32
```

**SINCE**

1.15. LVO -576.

**INPUTS**

- `work` - the job's code, called once for each part with `data`, the
  part's number and how many parts there are.
- `data` - what `work` is given.
- `parts` - how many parts the job is worth at most.

**RESULT**

How many parts the job was cut into, each done once: 1 when the caller
did the whole job itself, as one part.

**BEHAVIOR**

exec keeps a worker task on each core, pinned to it. The job is cut
into as many parts as `parts` asks for and there are idle workers on
the other cores: each does one, at the caller's priority, and the caller
does part 0. A part whose worker has not begun it by the time part 0 is
done the caller then does as well (SINCE 1.47): a worker begins only
once the tasks of a higher priority on its core wait, and the call
would wait as long. The call returns when every part is done. A worker
running jobs posted with PostWork is passed over (SINCE 1.27): a job is
not cut short.

The parts run at the same time, so `work` must cut the job so that no
two write the same memory - nor the same cache line, on a machine whose
caches are not kept in step for it. A part runs on whichever task does
it, a worker's or the caller's: a semaphore the caller holds is not a
worker's, and a part that obtains one there would wait for good.

The caller does the whole job itself, as `work(data, 0, 1)`, when
`parts` is 1 or less, the machine has one core, another job is under
way, every other core's worker runs posted jobs, or the caller may not
wait: in an interrupt, inside `Disable`,
holding a spinlock, before multitasking, or as a core's idle task. A
job shared from within a part is done by that part alone.

**CONTEXT**

- Waits: for the workers, where it shares; never where it may not.
- Interrupts: yes - the job is then done in the interrupt, alone.
- Locks: any; with a spinlock held the job is done alone.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. `data` stays the caller's; it is only used until
the call returns.

**NOTES**

Handing a part out costs a few signals between the cores, some
microseconds: a job worth sharing takes much longer than that.

**BUGS**

A part its worker has begun is waited for, however long a task of a
higher priority that becomes ready on the worker's core then keeps it
from going on.

**SEE ALSO**

`PostWork`, `SetTaskAffinity`, `CacheClearE`

**EXAMPLES**

```zig
fn clearRows(data: ?*anyopaque, part: u32, parts: u32) callconv(.c) void {
    const picture: *Picture = @ptrCast(@alignCast(data.?));
    const first = picture.height * part / parts;
    const end = picture.height * (part + 1) / parts;
    @memset(picture.rows(first, end), 0);
}
_ = sys.ShareWork(&clearRows, &picture, 4);
```

## Signal

Sends signals to a task, waking it if it was waiting for one of them.

**SYNOPSIS**

```zig
fn Signal(base: *ExecBase, task: *Task, signals: u32) void
```

**SINCE**

1.0. LVO -176.

**INPUTS**

- `task` - who to signal. It must still exist, which is the caller's to
  be sure of.
- `signals` - a mask of bits to set. Several at once is fine.

**RESULT**

Nothing.

**BEHAVIOR**

The bits are set in the task's received set. If it was waiting for any
of them it becomes ready, and **runs at once if its priority is higher
than the caller's** - so this call may cost the caller the processor.
With two cores it goes where it runs soonest: to the other core when it
outranks what runs there and that is less than what runs here, which
that core learns from its cross-core interrupt.

A bit that is in the task's exception set raises its exception instead,
which also wakes a waiting task.

Signalling a task that is not waiting simply leaves the bits set, and
its next `Wait` for them returns immediately. Nothing is lost by
signalling early; what is lost is the second of two signals on a bit
that was already set.

**CONTEXT**

- Waits: no, but it may switch.
- Interrupts: **safe, and this is the main way out of one.** An
  interrupt cannot wait, allocate or reach a handler; what it can do is
  signal the task that can.
- Locks: takes the task lists' lock. With a spinlock held the switch is
  postponed to the `ReleaseLock`.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

Signalling a task that has ended writes through a freed pointer. Where
the task may end on its own, what is signalled is a port it owns and the
arrangement to take it down is made between the two.

**BUGS**

None known.

**SEE ALSO**

`Wait`, `AllocSignal`, `SetExcept`, `PutMsg`

**EXAMPLES**

```zig
sys.Signal(waiting_task, @as(u32, 1) << @intCast(bit));
```

## SignalWaitable

Signals a waitable: it stays signalled until it is reset, and every task waiting on it in WaitForAny is woken.

**SYNOPSIS**

```zig
fn SignalWaitable(base: *ExecBase, waitable: *Waitable) void
```

**SINCE**

1.14. LVO -564.

**INPUTS**

- `waitable` - the waitable.

**RESULT**

Nothing.

**BEHAVIOR**

A waitable signalled while nobody waits stays signalled, so a task
that comes to wait for it later returns at once: there is no moment
between looking and waiting in which the signal could be lost.
Signalling one that is signalled already changes nothing.

**CONTEXT**

- Waits: no.
- Interrupts: yes. This is how a driver's interrupt says that what a
  task waits for has happened.
- Locks: takes Disable.
- Process: a Task or an interrupt.

**OWNERSHIP**

Nothing is allocated. The waitable stays its owner's.

**BUGS**

None known.

**SEE ALSO**

`ResetWaitable`, `WaitForAny`, `Signal`

**EXAMPLES**

```zig
// In the interrupt that ends a job:
sys.SignalWaitable(&job.done);
```

## SpinUs

Waits a number of microseconds without giving the CPU away.

**SYNOPSIS**

```zig
fn SpinUs(base: *ExecBase, us: u64) void
```

**SINCE**

1.42. LVO -604.

**INPUTS**

- `us` - how long, in microseconds. 0 returns at once.

**RESULT**

None. It returns when at least that long has passed.

**BEHAVIOR**

The machine's counter is read until it has moved on by that many
microseconds: the caller's core does nothing else meanwhile, and no
other task gets it. It is the wait for where no other is possible -
with a spinlock held, in an interrupt, before timer.device is there -
and for the few microseconds a part's datasheet asks between two
writes, which are over before a task switch would be.

Anything longer belongs to timer.device, in a task: a millisecond
spun is a millisecond no task of that core runs, and with interrupts
off it is one no interrupt is taken.

**CONTEXT**

- Waits: no - it spins.
- Interrupts: yes.
- Locks: none; a spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing.

**NOTES**

An interrupt taken meanwhile is served, and its time counts: the wait
is never shorter than asked and may be longer.

On the ESP32-S3 this call's code is in the flash: code that runs
with the flash's cache off spins on the counter itself
(`sdk.hardware.systimer`).

**BUGS**

None known.

**SEE ALSO**

`UptimeUs`, `GetTimeBase`

**EXAMPLES**

```zig
// Reset held for ten microseconds, as the part asks.
setReset(part, true);
sys.SpinUs(10);
setReset(part, false);
```

## StackRun

Runs a function on a stack the caller gives, and comes back.

**SYNOPSIS**

```zig
fn StackRun(base: *ExecBase, code: sdk.exec.StackFn, arg: ?*anyopaque,
    stack: *anyopaque, stack_size: u32) i32
```

**SINCE**

1.49. LVO -628.

**INPUTS**

- `code` - what to run. It is handed `arg` and answers an `i32`.
- `arg` - passed through untouched.
- `stack` - the block that is the stack, by its lowest byte.
- `stack_size` - the block's bytes. The part from its first 16-byte
  boundary to its last is the stack, and must be at least a task's
  smallest (1 KiB).

**RESULT**

What `code` answered, or -1 if the block is too small for a stack -
and then `code` was not run.

**BEHAVIOR**

As NewStackRun, on the caller's block rather than on one made for the
call: the running task's `sp_lower` and `sp_upper` follow the block
while the code runs and are put back afterwards, so anything that
checks how much stack is left sees the right one. It is a call, not a
task: the same task runs `code`, on different memory, and control
comes back when it returns.

**The block is guarded** as NewStackRun's stack is: its bottom words
are written with the guard - a wide one while memory debugging is on
and the block is 4 KiB or more - the dispatcher checks them while
`code` runs, and this call checks them once more when it returns. A
block `code` ran past the end of is a dead-end alert, `AN_StackProbe`,
rather than memory quietly written over below it.

**On the block already** - the task's bounds are the block's, as they
are while `code` calls back in here with the same block - `code` runs
where it is, on the stack it is on: nothing moves, and the frames
below are not written over from the top of the block again.

Nothing is allocated: the call costs the switch and the guard's words,
little enough for each call of a path that runs often.

**CONTEXT**

- Waits: only if `code` does.
- Interrupts: no. It runs on a task's stack.
- Locks: none needed.
- Process: whatever `code` needs. It stays the same task, so a Process
  is still a Process inside it.

**OWNERSHIP**

The block stays the caller's, and holds nothing of worth once the call
has returned. It must not be freed while a call runs on it, nor be
handed to two tasks at once: each runs from its top.

**NOTES**

What a library keeps for its calls that go deep, so that a caller with
a small stack - a command, with 32 KiB on the 64-bit boards - can make
them: css.library's cascade has a stack of its own for its styling.
NewStackRun is this call on a block made for it and freed after it.

**BUGS**

None known.

**SEE ALSO**

`NewStackRun`, `CreateTask`, `AddTask`

**EXAMPLES**

```zig
const stack = sys.AllocMem(64 * 1024, exec.MEMF_ANY) orelse return error.OutOfMemory;
defer sys.FreeMem(stack, 64 * 1024);
const rc = sys.StackRun(&styleIt, ctx, stack, 64 * 1024);
```

## UnlockCoreTasks

Gives back the lock `LockCoreTasks` took on core `core`.

**SYNOPSIS**

```zig
fn UnlockCoreTasks(base: *ExecBase, core: u32) void
```

**SINCE**

1.31. LVO -588.

**INPUTS**

- `core` - the core `LockCoreTasks` was given.

**RESULT**

Nothing.

**BEHAVIOR**

The core's lists are let go, the caller's interrupts are put back as
they were, and a switch that came due meanwhile is taken - so this is
a point at which the caller may lose the processor. A core past the
last one the machine runs does nothing, as `LockCoreTasks` took
nothing for it.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: gives back what `LockCoreTasks` took.
- Process: a Task will do.

**OWNERSHIP**

No node of the lists may be read after this.

**NOTES**

One `UnlockCoreTasks` for every `LockCoreTasks` that answered a core,
with the same number.

**BUGS**

None known.

**SEE ALSO**

`LockCoreTasks`

**EXAMPLES**

```zig
const tasks = sys.LockCoreTasks(0) orelse return;
const first = tasks.ready.first();
sys.UnlockCoreTasks(0);
```

## UnlockExecList

Gives back the lock `LockExecList` took on list `which`.

**SYNOPSIS**

```zig
fn UnlockExecList(base: *ExecBase, which: u32) void
```

**SINCE**

1.6. LVO -528.

**INPUTS**

- `which` - the number `LockExecList` was given.

**RESULT**

Nothing.

**BEHAVIOR**

The lock is the list's own (`LockExecList` lists them): its semaphore is
released, or its spinlock let go, and a switch that came due meanwhile
taken. A number exec has no list for
does nothing, as `LockExecList` took nothing for it.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: gives back the lock `LockExecList` took.
- Process: a Task will do.

**OWNERSHIP**

No node of the list may be read after this.

**NOTES**

One `UnlockExecList` for every `LockExecList` that answered a list,
with the same number.

**BUGS**

None known.

**SEE ALSO**

`LockExecList`

**EXAMPLES**

```zig
const list = sys.LockExecList(EXECLIST_PORTS) orelse return;
const count = countNodes(list);
sys.UnlockExecList(EXECLIST_PORTS);
```

## UptimeUs

Tells how long the machine has been up, in microseconds.

**SYNOPSIS**

```zig
fn UptimeUs(base: *ExecBase) u64
```

**SINCE**

1.42. LVO -600.

**INPUTS**

None.

**RESULT**

Microseconds since the machine came up. It only ever grows, and does
not wrap while a machine can run.

**BEHAVIOR**

The machine's counter is read and divided by its rate, which the
kernel knows (`GetTimeBase`). It is the clock a driver times a wait
by: read once for a deadline, and again in the loop that waits for
the hardware.

It is not the time of day - timer.device keeps that, and its
`GetSysTime` answers it - and it does not stop while the machine
sleeps a core.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none; a spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing.

**NOTES**

On the ESP32-S3 this call's code is in the flash, like every call of
exec's: code that runs with the flash's cache off reads the counter
itself (`sdk.hardware.systimer`).

**BUGS**

None known.

**SEE ALSO**

`SpinUs`, `GetTimeBase`, timer.device's `ReadEClock` and `GetSysTime`

**EXAMPLES**

```zig
// Wait for the part to say it is ready, a tenth of a second at most.
const until = sys.UptimeUs() + 100_000;
while (!ready(part)) {
    if (sys.UptimeUs() > until) return false;
}
```

## Vacate

Withdraws a bid, or gives back the semaphore it won.

**SYNOPSIS**

```zig
fn Vacate(base: *ExecBase, sem: *SignalSemaphore,
    bid: *SemaphoreMessage) void
```

**SINCE**

1.0. LVO -288.

**INPUTS**

- `sem` - the semaphore the bid was made on.
- `bid` - the bid.

**RESULT**

Nothing. The bid's semaphore field is cleared either way.

**BEHAVIOR**

**One call for both cases**, which is what lets a caller give up without
having to know whether the bid was granted while it was deciding - the
race that would otherwise have no safe answer.

Still waiting: it is taken off the queue and replied with no semaphore,
so the waiter hears that it lost rather than waiting for ever.

Already granted: the semaphore is released. The bid was replied when it
was granted and is not replied again.

A bid never made, or vacated twice, does nothing.

**CONTEXT**

- Waits: no, but releasing may signal and so may switch.
- Interrupts: no. It takes exec's semaphore lock.
- Locks: takes exec's semaphore lock for a moment.
- Process: a Task will do. **Any task may vacate a bid**, though the
  lock belongs to whoever procured it.

**OWNERSHIP**

The bid is the caller's again and may be freed.

**NOTES**

A bid that was never procured, or vacated a second time, changes
nothing - which is what the waiter field is read for before anything
else is touched.

**BUGS**

None known.

**SEE ALSO**

`Procure`, `ReleaseSemaphore`

**EXAMPLES**

```zig
sys.Vacate(&sem, &bid);
```

## Wait

Sleeps until one of a set of signals arrives.

**SYNOPSIS**

```zig
fn Wait(base: *ExecBase, signal_set: u32) u32
```

**SINCE**

1.0. LVO -180.

**INPUTS**

- `signal_set` - the bits to wait for. Any one of them wakes the task.
  A set of 0 waits for ever.

**RESULT**

Which of `signal_set` arrived - possibly more than one - and those bits
are **cleared** as they are answered. Bits outside the set are left
alone for a later Wait.

**BEHAVIOR**

It returns at once if one of the bits is already set, so a task that
checks its port before waiting never sleeps through a message that
arrived while it was working.

The task's exception code runs here when an exception signal has
arrived, before the wait is considered.

**CONTEXT**

- Waits: **yes - this is the call that does.** Everything that waits in
  this system waits here in the end.
- Interrupts: no, and it is fatal to try. An interrupt has no task to
  suspend, so there would be nothing to wake.
- Locks: no spinlock may be held: Wait with one held is a dead end, since
  the core's count of locks held is the core's and not the task's.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

Wait for everything that can wake you in one call, not in several one
after another: a task waiting on its port alone will not hear Ctrl-C,
and one waiting on Ctrl-C alone will not hear its port. `SIGBREAKF_CTRL_C`
belongs in nearly every set.

**BUGS**

None known.

**SEE ALSO**

`Signal`, `SetSignal`, `WaitPort`, `WaitIO`

**EXAMPLES**

```zig
const got = sys.Wait(port_mask | exec.SIGBREAKF_CTRL_C);
if (got & exec.SIGBREAKF_CTRL_C != 0) return;
while (sys.GetMsg(port)) |msg| { ... }
```

## WaitForAny

Waits until one of several waitables is signalled, or a time has gone by.

**SYNOPSIS**

```zig
fn WaitForAny(base: *ExecBase, waitables: [*]const *Waitable, count: u32, timeout_us: u64) i32
```

**SINCE**

1.14. LVO -572.

**INPUTS**

- `waitables` - the waitables, one pointer each.
- `count` - how many: 1 to `WAIT_MAX`.
- `timeout_us` - how long to wait at most, in microseconds. 0 only
  looks, and `WAIT_FOREVER` waits with no limit.

**RESULT**

The place in `waitables` of the first that is signalled, or
`WAIT_TIMEOUT` when the time ran out first - and at once for a `count`
of 0 or more than `WAIT_MAX`.

**BEHAVIOR**

One already signalled answers at once, without waiting: a waitable
stays signalled until it is reset, so one signalled before the call is
not missed. Nothing is reset here; that is the caller's, when it
wants to wait for the same thing again.

The limit is kept to its own time, never short of it: the task is
woken once it has passed, by core 0's timer, which the kernel sets for
the soonest limit of all waiters when that comes before the system's
next tick, and otherwise by the tick before it. A wait of 200 us lasts
200 us and the time an interrupt takes to wake the task. While it
waits the task holds the processor no more than in `Wait`, and the
task waits on `SIGF_SINGLE`, which exec uses for its own waits.

**CONTEXT**

- Waits: yes, unless one is signalled or `timeout_us` is 0.
- Interrupts: no.
- Locks: no spinlock may be held: it may wait.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The waitables stay their owners', and none may
go while the call waits on it.

**NOTES**

A short limit costs an interrupt at its time on core 0, and a wait on
another core whose limit comes before core 0's next tick a cross-core
interrupt to set core 0's timer on most machines; a limit answered
early by a waitable may leave one interrupt that finds nothing due.
Before 1.54 the tick alone kept the time, so a limit was met up to a
tick late: a wait of 200 us took up to 10 ms.

**BUGS**

None known.

**SEE ALSO**

`SignalWaitable`, `ResetWaitable`, `Wait`

**EXAMPLES**

```zig
const which = sys.WaitForAny(&.{ &frame, &job.done }, 2, 50_000);
if (which == exec.WAIT_TIMEOUT) {
    // neither within 50 ms
}
```

## WaitIO

Waits until a device is done with a request, and takes it back.

**SYNOPSIS**

```zig
fn WaitIO(base: *ExecBase, io: *IORequest) i32
```

**SINCE**

1.0. LVO -336.

**INPUTS**

- `io` - a request from `SendIO`, or one already finished.

**RESULT**

The request's error. `IOERR_NOREPLYPORT` if it was not finished and has
no port to wait on.

**BEHAVIOR**

A request still marked `IOF_QUICK` was finished inside BeginIO, so there
is nothing to wait for and the error is read straight out.

Otherwise it waits on the reply port until the request is replied, and
**takes it off the port**, which is what makes the request the caller's
again. A reply arriving between the check and the wait leaves the signal
set, so the wait returns at once rather than missing it.

**CONTEXT**

- Waits: yes, unless the request is already finished.
- Interrupts: no.
- Locks: no spinlock may be held: it waits.
- Process: a Task will do.

**OWNERSHIP**

The request and its buffers are the caller's again and may be reused or
freed.

**NOTES**

It waits on the port's signal alone, so a task that must also hear
Ctrl-C waits with `Wait` on the whole mask first and calls this only to
collect - which is the shape in `SendIO`'s example.

Other requests on the same port are left alone, so one port serves many
requests.

The node type is read through a volatile pointer because it is written
by the device - from an interrupt, in the usual case - and nothing in
the loop would otherwise make the compiler read it again.

**BUGS**

None known.

**SEE ALSO**

`SendIO`, `CheckIO`, `AbortIO`, `Wait`

**EXAMPLES**

```zig
const err = sys.WaitIO(@ptrCast(io));
```

## WaitPort

Waits until a port has a message, and answers the first one without taking it.

**SYNOPSIS**

```zig
fn WaitPort(base: *ExecBase, port: *MsgPort) *Message
```

**SINCE**

1.0. LVO -216.

**INPUTS**

- `port` - the caller's own port, which must signal the calling task
  (`PA_SIGNAL`, and its `sig_task` the caller).

**RESULT**

The first message on the queue. **It is still on the queue** - `GetMsg`
is what takes it - so this is the call for finding out that something
arrived rather than for receiving it.

**BEHAVIOR**

It returns at once if a message is already there.

**CONTEXT**

- Waits: yes, on the port's signal.
- Interrupts: no. It waits.
- Locks: no spinlock may be held: it waits.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. Nothing has been received yet either.

**NOTES**

It waits on the port's signal alone, so a task that also has to hear
Ctrl-C or a second port cannot use it - `Wait` with the whole mask is
what such a task calls instead. That is why most loops in this tree use
`Wait` and not this.

The list is looked at under the port lock, because an interrupt may be putting
a message on it; the wait itself is on the port's signal, so a message
that arrives in between leaves the signal set and the wait returns at
once.

**BUGS**

None known.

**SEE ALSO**

`GetMsg`, `Wait`, `CreateMsgPort`

**EXAMPLES**

```zig
_ = sys.WaitPort(port);
while (sys.GetMsg(port)) |msg| { ... }
```
