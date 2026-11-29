# power.resource

power.resource's functions: what the machine can do about its own
power, turning it off and having it come back on at a time, and who
is told when its power button is pressed. A resource: no Open or
Close, its first function in the first slot. The base comes from
OpenResource("power.resource").

Generated from the source by `./zig build autodoc`.

## Index

- [AddPowerNotify](#addpowernotify) - `signals` sent to `task` when the machine's power button is pressed.
- [PowerAbilities](#powerabilities) - What this machine can do about its own power (POWERF_*).
- [PowerOff](#poweroff) - The machine turned off.
- [RemPowerNotify](#rempowernotify) - A request of AddPowerNotify's given back.
- [SetPowerWake](#setpowerwake) - The machine woken at a time once it is off.
- [ShutDown](#shutdown) - The machine shut down: its drives stopped, then turned off.

## AddPowerNotify

`signals` sent to `task` when the machine's power button is pressed.

**SYNOPSIS**

```zig
fn AddPowerNotify(pb: *PowerBase, task: *exec.Task, signals: u32) ?*power.PowerNotify
```

**SINCE**

1.0. LVO -12.

**INPUTS**

- `task` - the task to tell: usually the caller, `FindTask(null)`.
- `signals` - the signal bits to send it, from its own AllocSignal.

**RESULT**

The request, to be given back with RemPowerNotify; null on a machine
whose button says nothing (PowerAbilities without POWERF_BUTTON) and
whose firmware has no code that may describe one, and without memory
for the request.

A machine whose button the firmware's code describes is heard once
that code is started; a request made before then is taken, and told
of a press from then on.

**BEHAVIOR**

From now on `signals` reaches `task` whenever the button is pressed.
The signal says that it was pressed and nothing else; two presses
before the task looks are one.

**It takes the press over.** While anything is asking, the resource
does no more than tell: whether the machine is then turned off, and
what is asked of whoever is in front of it first, is the program's.
The resource's own answer - the drives stopped and the machine turned
off - is for a machine where nobody is asking, and comes back as soon
as the last request is given back.

**CONTEXT**

- Waits: for memory, and the resource's semaphore.
- Interrupts: no.
- Locks: takes the resource's semaphore.
- Process: a Task will do.

**OWNERSHIP**

The request is the resource's. The signals stay the task's: it frees
them after RemPowerNotify, not before. A task that ends without
giving its request back leaves the resource signalling a task that is
gone, so it gives it back first.

**NOTES**

What reaches the task is a request, not a machine already going down:
it has as long as it likes to answer it.

**BUGS**

None known.

**SEE ALSO**

`RemPowerNotify`, `PowerOff`, `PowerAbilities`

**EXAMPLES**

```zig
const bit = sys.AllocSignal(-1);
const notify = pb.AddPowerNotify(sys.FindTask(null).?, @as(u32, 1) << @intCast(bit));
```

## PowerAbilities

What this machine can do about its own power (POWERF_*).

**SYNOPSIS**

```zig
fn PowerAbilities(pb: *PowerBase) u32
```

**SINCE**

1.0; POWERF_WAKE since 1.2. LVO -4.

**INPUTS**

None.

**RESULT**

POWERF_OFF where the machine can turn itself off, POWERF_BUTTON where
it has a power button that says when it is pressed, POWERF_WAKE where
it can be woken at a time once it is off; 0 where it can do none of
them, which is an honest answer and not a failure.

**BEHAVIOR**

The answer was worked out as the resource started, from the board's
description and the firmware's own call, and is added to once the
firmware's code is started: a button that code describes, the off
state it describes, and the clock's alarm waking the machine from it
where the fixed event block reports that alarm. It is never taken
from. Asking costs nothing.

**CONTEXT**

- Waits: no.
- Interrupts: it may be called from one.
- Locks: none.
- Process: any.

**OWNERSHIP**

None.

**NOTES**

A program that offers to turn the machine off asks this first, so
that it offers nothing the machine cannot do. A program that started
before the firmware's code may be answered without a button that
comes with it, and asks again when it offers.

**BUGS**

None known.

**SEE ALSO**

`PowerOff`, `AddPowerNotify`, `SetPowerWake`

**EXAMPLES**

```zig
if (pb.PowerAbilities() & power.POWERF_OFF != 0) pb.PowerOff();
```

## PowerOff

The machine turned off.

**SYNOPSIS**

```zig
fn PowerOff(pb: *PowerBase) void
```

**SINCE**

1.0; the firmware's off state since 1.1. LVO -8.

**INPUTS**

None.

**RESULT**

None. It does not return on a machine that goes off.

**BEHAVIOR**

The machine is turned off, through its firmware, which is what knows
how this machine is to be put into that state: where acpi.resource has
started the firmware's code, into the off state its tables describe
(`\_S5`), the firmware told first, so that what it looks after - an
embedded controller among it - learns that the machine goes off;
where it has not, or the machine went on running, by the firmware's
own call. Where a wake is set (SetPowerWake), the clock's alarm turns
it back on at that time - taken away first, and said, where its time
has come or would come before the machine is off. Nothing is written
out first and nothing is asked: the
caller has already done whatever is to be done - stopping the drives,
so that what a file system holds is written - because once this is
called there is no afterwards.

It returns where the machine did not go off: one that cannot do it at
all (PowerAbilities answers without POWERF_OFF), and one that was
asked and went on running. The caller then still has a working
machine, and says so rather than leaving it looking hung.

**CONTEXT**

- Waits: for the firmware's namespace and as long as its methods take,
  and up to eleven seconds where the machine does not go off into its
  state; the firmware's own call may take as long as it takes.
- Interrupts: no - it is called with interrupts on, from a task.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

Restarting the machine is exec's ColdReboot, not this: the two go
different ways and a restart wants no firmware that can turn a machine
off.

**BUGS**

None known.

**SEE ALSO**

`PowerAbilities`, `SetPowerWake`, exec's `ColdReboot`,
acpi.resource's `EnterAcpiState`

**EXAMPLES**

```zig
pb.PowerOff();
_ = Printf(dl, "this machine does not turn itself off\n", .{});
```

## RemPowerNotify

A request of AddPowerNotify's given back.

**SYNOPSIS**

```zig
fn RemPowerNotify(pb: *PowerBase, notify: ?*power.PowerNotify) void
```

**SINCE**

1.0. LVO -16.

**INPUTS**

- `notify` - what AddPowerNotify answered; null does nothing.

**RESULT**

None.

**BEHAVIOR**

The request leaves the list and is freed. Once this returns no signal
of it is sent; one sent just before may still be pending in the task's
signals. Where it was the last request, the press is the resource's
again: the next one stops the drives and turns the machine off.

**CONTEXT**

- Waits: for the resource's semaphore.
- Interrupts: no.
- Locks: takes the resource's semaphore.
- Process: a Task will do.

**OWNERSHIP**

The request is gone; its signals are the task's again.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`AddPowerNotify`

**EXAMPLES**

```zig
pb.RemPowerNotify(notify);
sys.FreeSignal(bit);
```

## SetPowerWake

The machine woken at a time once it is off.

**SYNOPSIS**

```zig
fn SetPowerWake(pb: *PowerBase, seconds: u32) u32
```

**SINCE**

1.2. LVO -20.

**INPUTS**

- `seconds` - how long from now the machine is to come back on; 0
  takes a wake away.

**RESULT**

POWERERR_OK where the wake is set, or taken away; POWERERR_NO_WAKE
where nothing wakes this machine at a time, or its clock did not take
the alarm, and no wake is left set; POWERERR_TOO_FAR where that is
further ahead than the clock's alarm reaches, and a wake set before
is kept.

**BEHAVIOR**

The clock's alarm is set to that time - on the clock's own count, so
that the wake comes that long from now whatever the system time says
- and the firmware told to wake the machine on it: once PowerOff has
turned the machine off, the alarm turns it back on. The alarm matches
the time of day, and the day of the month and the month where the
clock has registers for them, so it reaches less than a day ahead, a
month or a year. A second wake takes the place of the first; 0 takes
it away, the alarm with it.

A wake whose time has come by the time the machine goes off - less
than two seconds ahead of the clock as PowerOff is called - is taken
away, and the machine goes off without it, which the log says: it
would only come round again a day, a month or a year later. One that
comes while the machine runs is said in the log, and is past.

**CONTEXT**

- Waits: yes, for the resource's semaphore and battclock.resource's,
  and for the clock to carry a second over.
- Interrupts: no.
- Locks: the resource's semaphore, for the call.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

It wakes the machine from the off state its firmware describes, which
is where PowerOff puts it once the firmware's code is started
(`C:Acpi START`): PowerAbilities answers POWERF_WAKE from then on,
where the machine's fixed event block reports the clock's alarm.
Whether the machine then comes back is its chipset's and its
firmware's - one may keep the alarm from waking it from off, or let it
only where its setup says so. `C:Shutdown WAKE` sets a wake.

**BUGS**

Only an x86-64 machine whose firmware's code is started is woken;
every other answers POWERERR_NO_WAKE.

**SEE ALSO**

`PowerOff`, `PowerAbilities`, battclock.resource's `WriteBattAlarm`,
acpi.resource's `SetAcpiWake`

**EXAMPLES**

```zig
if (pb.SetPowerWake(8 * 60 * 60) == power.POWERERR_OK) pb.PowerOff();
```

## ShutDown

The machine shut down: its drives stopped, then turned off.

**SYNOPSIS**

```zig
fn ShutDown(pb: *PowerBase, why: ?[*:0]const u8) void
```

**SINCE**

1.3. LVO -24.

**INPUTS**

- `why` - what makes the machine go off, said in the log as it goes;
  null for nothing to say.

**RESULT**

None. It returns at once where the resource's task does the work;
where it does not, only where the machine did not go off.

**BEHAVIOR**

`why` is said in the log as a warning, and the machine is turned off
the way a press of its power button turns it off where no program has
asked to be told of one: every drive a device feeds is stopped, so
that a file system writes out what it is holding and closes its
medium, and the machine is then turned off as PowerOff turns it off,
a wake that SetPowerWake set kept. A drive that will not stop - a
program still has something open on it - does not hold the machine
up. Who asked to be told of a press is not asked: this is no press,
and the machine is not theirs to keep on.

Where the resource's task runs - on a machine with a power button, or
whose firmware's code may describe one -, the work is the task's, at a
priority above the programs whose drives it stops, and the call
returns at once. Where it does not, the work is the caller's. A
machine that does not go off goes on running, its drives given back.

**CONTEXT**

- Waits: not where the task runs; where it does not, for every drive
  to stop and for as long as PowerOff waits.
- Interrupts: no - from a task.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

`why` is the caller's, read during the call.

**NOTES**

It is a service's to call when the machine must stop -
thermal.resource's, at the critical temperature the firmware gives a
thermal zone - rather than a program's: a program that offers to turn
the machine off stops the drives with its user's say and calls
PowerOff, as C:Shutdown does.

**BUGS**

None known.

**SEE ALSO**

`PowerOff`, `AddPowerNotify`, `SetPowerWake`

**EXAMPLES**

```zig
pb.ShutDown("the processor is at its critical temperature");
```
