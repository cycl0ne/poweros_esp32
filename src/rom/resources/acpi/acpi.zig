// SPDX-License-Identifier: MPL-2.0
//! acpi.resource: the firmware's description of the machine in its own
//! bytecode, read - the namespace the DSDT and the SSDTs build, made at
//! cold start and kept for as long as the system runs.
//!
//! **What it is made of.** `tables/` finds the tables in the order they
//! are loaded; `aml/` reads the bytecode - the reader of its encodings
//! (`_aml.zig`), every opcode's shape, so that a term can be stepped over
//! whole (`opcodes.zig`), and the loader, which makes each name a table
//! defines (`load.zig`); `namespace/` is the tree of names, their paths
//! and the rules a name is looked up by, with the three calls a program
//! makes (`findacpinode.zig`, `nextacpidevice.zig`, `nextacpizone.zig`);
//! `object/` what a name holds. `interpreter/` runs the bytecode - the
//! code at a table's own level as the table loads, and a method when it
//! is called: terms and their operands on stacks of its own, not on the
//! caller's, the conversions, the references, the mutexes and events, the
//! notifications queued, more tables loaded; `region/` reads and writes
//! the fields of the address spaces' regions, unit by unit, and tells the
//! firmware which spaces can be reached (`_REG`). `template/` reads what
//! a device uses - the template of descriptors its `_CRS` answers - into
//! entries of one block (`decode.zig`), with the two calls that make and
//! free it. `start/` loads the tables and starts the machine as the
//! firmware asks (`_start.zig`, the order; `startacpi.zig`, the call);
//! `evaluate/` answers what a name holds or its method answers, as one
//! block of values, and takes a method's arguments the same way.
//! `events/` serves the machine's events - the server on the line the
//! hardware raises, and the task that runs each event's method - with the
//! call that lists them; `ec/` is the embedded controller - its space a
//! transaction a byte through its two ports, and its queries, asked as
//! its event is raised; `notify/` tells whoever asked of the
//! notifications the methods send; `sleep/` puts the machine into a sleep
//! state its firmware describes - off -, and has the clock's alarm wake
//! it from one.
//!
//! **Where it runs.** `machine/` is what the interpreter asks of what it
//! runs in - memory, the log, the lock, the clock and its waits, the
//! firmware's tables, one access to an address space - as a table of
//! calls the base points at. The resource's table is exec's; tools/
//! acpicheck gives the same code its own and loads a folder of saved
//! tables on the host, so what is proved there is the resource's code -
//! the start among it, which the tool runs after loading the tables
//! itself.
//!
//! **When it runs.** Cold start makes the namespace with the names it
//! starts with and finds the firmware's tables, touching nothing of the
//! machine; StartAcpi, which `C:Acpi START` calls, loads them and starts
//! the machine, its events served from then on by the resource's task.
//!
//! The jump table is acpi_lvo.zig, the ROM tag and init acpi_init.zig,
//! the base acpi_base.zig. This file is the module's root: the names the
//! kernel and the tool reach it by. It imports the SDK alone, so that the
//! tool can build it; the tests that need the ROM's exec are in
//! tests.zig.

const acpi_base = @import("acpi_base.zig");
const acpi_init = @import("acpi_init.zig");

// The tag is an export in .resident, found there by its address; this
// keeps it in whatever is built from acpi.resource.
comptime {
    _ = &acpi_init.acpi_resource_tag;
}

/// The resource's base.
pub const AcpiBase = acpi_base.AcpiBase;
pub const Loaded = acpi_base.Loaded;
/// What the resource is on exec's list as.
pub const RESOURCE_NAME = acpi_init.RESOURCE_NAME;
/// The ROM tag.
pub const acpi_resource_tag = acpi_init.acpi_resource_tag;

/// The interpreter's parts, for tools/acpicheck.
pub const machine = @import("machine/_machine.zig");
pub const namespace = @import("namespace/_namespace.zig");
pub const object = @import("object/_object.zig");
pub const load = @import("aml/load.zig");
pub const interpreter = @import("interpreter/_interpreter.zig");
pub const resolve = @import("interpreter/resolve.zig");
pub const notice = @import("interpreter/notice.zig");
pub const region = @import("region/_region.zig");
pub const FindAcpiNode = @import("namespace/findacpinode.zig").FindAcpiNode;
pub const NextAcpiDevice = @import("namespace/nextacpidevice.zig").NextAcpiDevice;
pub const GetAcpiResources = @import("template/getacpiresources.zig").GetAcpiResources;
pub const FreeAcpiResources = @import("template/freeacpiresources.zig").FreeAcpiResources;
pub const start = @import("start/_start.zig");
pub const events = @import("events/_events.zig");
pub const StartAcpi = @import("start/startacpi.zig").StartAcpi;
pub const EvaluateAcpi = @import("evaluate/evaluateacpi.zig").EvaluateAcpi;
pub const FreeAcpiValue = @import("evaluate/freeacpivalue.zig").FreeAcpiValue;
pub const GetAcpiPath = @import("namespace/getacpipath.zig").GetAcpiPath;
pub const AddAcpiNotify = @import("notify/addacpinotify.zig").AddAcpiNotify;
pub const NextAcpiNotify = @import("notify/nextacpinotify.zig").NextAcpiNotify;
pub const RemAcpiNotify = @import("notify/remacpinotify.zig").RemAcpiNotify;
pub const GetAcpiEvents = @import("events/getacpievents.zig").GetAcpiEvents;
pub const EnterAcpiState = @import("sleep/enteracpistate.zig").EnterAcpiState;
pub const SetAcpiWake = @import("sleep/setacpiwake.zig").SetAcpiWake;
pub const NextAcpiZone = @import("namespace/nextacpizone.zig").NextAcpiZone;
