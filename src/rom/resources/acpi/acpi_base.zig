// SPDX-License-Identifier: MPL-2.0
//! acpi.resource's base: what the interpreter runs in, the namespace it
//! built from the firmware's tables, what loading them found, what
//! starting the machine took from the fixed description, and the
//! machine's events with the task that serves them, and the parts the
//! start handed over.

const sdk = @import("sdk");
const exec = sdk.exec;
const ExecBase = sdk.interface.exec.ExecBase;
const Machine = @import("machine/_machine.zig").Machine;
const Node = @import("namespace/_namespace.zig").Node;
const Bridge = @import("start/bridges.zig").Bridge;
const Function = @import("start/sockets.zig").Function;

/// What loading the tables found, table by table and summed: the names
/// made; terms at a table's own level, outside any method, which run as
/// they are met, and those of them that ended with an error; names a
/// table defines that one before it already has, of which the first is
/// kept; scopes a table opens, and names a definition refers to, that no
/// table has made, whose terms are left out; opcodes the interpreter does
/// not know, after which the rest of their term list is left out; and
/// terms that end past their package or their table.
pub const Loaded = extern struct {
    names: u32 = 0,
    code: u32 = 0,
    failed: u32 = 0,
    again: u32 = 0,
    missing: u32 = 0,
    unknown: u32 = 0,
    broken: u32 = 0,

    pub fn add(sum: *Loaded, more: Loaded) void {
        sum.names += more.names;
        sum.code += more.code;
        sum.failed += more.failed;
        sum.again += more.again;
        sum.missing += more.missing;
        sum.unknown += more.unknown;
        sum.broken += more.broken;
    }
};

pub const AcpiBase = extern struct {
    lib: exec.Library,
    sys_base: *ExecBase,
    /// What the interpreter asks for memory and for the log.
    machine: *const Machine,
    /// The resource's memory, many small blocks the namespace is made of.
    pool: ?*anyopaque = null,
    /// The namespace's root, `\`: null until it is made.
    root: ?*Node = null,
    /// How wide an integer is: 64 bits, or 32 under a DSDT of a revision
    /// below 2.
    integer_bits: u8 = 64,
    /// How many tables have been loaded, and what loading them found.
    tables: u16 = 0,
    loaded: Loaded = .{},
    /// Held by whoever reads the namespace.
    lock: exec.SignalSemaphore = .{},
    /// Never signalled: what Sleep waits for, for as long as it asks.
    never: exec.Waitable = .{},
    /// The firmware's root table, where the tables a DataTableRegion and
    /// LoadTable name are looked for; 0 where there is none.
    firmware: usize = 0,
    /// Where PCI's configuration space is mapped, the first segment's:
    /// what the board's bridge part names; 0 where there is none.
    pci_config: usize = 0,
    /// The address spaces whose regions have been told they can be
    /// reached (their `_REG` run), a bit for each space.
    connected: [4]u64 = .{ 0, 0, 0, 0 },
    /// The notifications the bytecode sent, the latest kept.
    notices: Notices = .{},
    /// Who asked to be told of them (AddAcpiNotify), the latest first.
    asked: ?*Asked = null,
    /// The tables Load copied in, which the namespace's methods run from.
    copies: ?*anyopaque = null,
    /// Held by StartAcpi from its first step to its last, so that a
    /// second waits for the first and finds it done.
    starting: exec.SignalSemaphore = .{},
    /// Whether StartAcpi has loaded the tables and started the machine.
    started: bool = false,
    /// Where the 32 bits of the lock the firmware shares with the system
    /// are (its control structure's, `\_GL`'s other half); 0 where it has
    /// none.
    firmware_lock: usize = 0,
    /// The fixed hardware's two control blocks, where the firmware is
    /// told the lock is free again; an address of 0 where there is none.
    control: [2]Register = .{ .{}, .{} },
    /// The RAM the system hands out, which a region's access never
    /// reaches: exec's regions as cold start found them.
    ram: [MOST_RAM]Range = @splat(.{}),
    ram_count: u32 = 0,
    /// The machine's events: where they are reported, what each runs, and
    /// what the server and the task share (events/_events.zig).
    events: Events = .{},
    /// Signalled by the server where the firmware gives the shared lock
    /// back, for the evaluation that waits for it.
    lock_given: exec.Waitable = .{},
    /// The task that runs the events' methods, the server that wakes it,
    /// and what starting it takes (events/task.zig).
    event_task: EventTask = .{},
    /// The embedded controller (ec/_ec.zig).
    controller: Controller = .{},
    /// The host bridges handed over as parts, the latest first: each
    /// one's tag list and routes (start/bridges.zig).
    bridges: ?*Bridge = null,
    /// The USB controllers handed over as their PCI functions' parts, the
    /// latest first: each one's tag list and sockets (start/sockets.zig).
    functions: ?*Function = null,
};

/// The embedded controller: its device, held - null where the start
/// found only the ECDT's path and nothing there -, its two ports, the
/// general event it raises (NO_EVENT for none) and whether each of its
/// transactions takes the global lock; whether it can be reached; the
/// queries it answered and the transactions it did not answer in time;
/// and the answers it gave that name no method, a bit each, so that
/// each is said once.
pub const Controller = extern struct {
    node: ?*Node = null,
    data: u16 = 0,
    command: u16 = 0,
    event: u32 = NO_EVENT,
    global_lock: bool = false,
    reachable: bool = false,
    queries: u32 = 0,
    unanswered: u32 = 0,
    unknown: [8]u32 = @splat(0),
};

/// A controller that names no general event.
pub const NO_EVENT: u32 = 0xFFFF_FFFF;

/// A register of the fixed hardware, as the fixed description gives it:
/// its space (SPACE_* of sdk.hardware.acpi), its address there and how
/// many bytes wide it is.
pub const Register = extern struct {
    address: u64 = 0,
    space: u8 = 0,
    width: u8 = 0,
};

/// A stretch of addresses, `end` past the last.
pub const Range = extern struct {
    start: usize = 0,
    end: usize = 0,
};

/// The most of exec's memory regions kept; a machine with more has the
/// rest reachable.
pub const MOST_RAM = 16;

/// The notifications the bytecode's Notify sent, the last MOST_NOTICES of
/// them: each the device it is about, held, and the value, notification
/// `n` at `n % MOST_NOTICES`.
pub const Notices = extern struct {
    nodes: [MOST_NOTICES]?*Node = [_]?*Node{null} ** MOST_NOTICES,
    values: [MOST_NOTICES]u32 = [_]u32{0} ** MOST_NOTICES,
    /// How many have been sent: the next one's number.
    sent: u32 = 0,
};

pub const MOST_NOTICES = 32;

/// A request to be told of notifications (AddAcpiNotify): what it is
/// for, held - null for all of them -, who is signalled, and the number
/// of the next notification it takes.
pub const Asked = extern struct {
    next: ?*Asked = null,
    node: ?*Node = null,
    task: *exec.Task,
    signals: u32,
    taken: u32 = 0,
};

/// One half of an event block: its status register and its enable
/// register, `width` bytes each; an address of 0 where the machine has no
/// such block.
pub const EventRegisters = extern struct {
    status: Register = .{},
    enable: Register = .{},
};

/// A block of general events: its status registers, a byte each, at
/// `address` and its enable registers after them, `registers` of each,
/// the first event in it numbered `base`.
pub const GeneralBlock = extern struct {
    address: u64 = 0,
    space: u8 = 0,
    registers: u8 = 0,
    base: u16 = 0,
};

/// A general event: its method (`_Lxx` or `_Exx`), null where it has
/// none, ACPI_EVENTF_* and how many times it was raised.
pub const Gpe = extern struct {
    method: ?*Node = null,
    raised: u32 = 0,
    flags: u8 = 0,
};

/// The machine's events (events/_events.zig).
pub const Events = extern struct {
    /// The fixed event blocks' two halves, the first block's and the
    /// second's.
    fixed: [2]EventRegisters = .{ .{}, .{} },
    /// The fixed events the server answers and the start turned on, each
    /// as its bit in the block (1 << ACPI_FIXED_*); how many times the
    /// lock was given back, the sleep button pressed and the clock's
    /// alarm raised; the ones the task has not said yet.
    fixed_served: u16 = 0,
    fixed_enabled: u16 = 0,
    fixed_raised: [3]u32 = .{ 0, 0, 0 },
    fixed_pending: u32 = 0,
    /// The two blocks of general events.
    general: [2]GeneralBlock = .{ .{}, .{} },
    /// The general events of both blocks, eight to a status register, the
    /// first block's first: `count` of them, null before the start; and a
    /// byte for each status register in three rows - the level ones, the
    /// ones turned on, the ones the server masked and the task has not
    /// run yet - `registers` long each.
    count: u32 = 0,
    table: ?[*]Gpe = null,
    registers: u32 = 0,
    levels: ?[*]u8 = null,
    wanted: ?[*]u8 = null,
    pending: ?[*]u8 = null,
    /// The line the hardware raises for all of them, as the board's power
    /// part names it - 0 for none -, and whether the server is on it.
    line: u32 = 0,
    serving: bool = false,
};

/// The events' task and server (events/task.zig): the task, its stack
/// and the signal the server wakes it with; who started it and the
/// signal it answers with, until it is up.
pub const EventTask = extern struct {
    task: exec.Task = .{},
    stack: ?*anyopaque = null,
    signal: u32 = 0,
    server: exec.Interrupt = .{},
    starter: ?*exec.Task = null,
    start_signal: u32 = 0,
};
