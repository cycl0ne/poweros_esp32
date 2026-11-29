// SPDX-License-Identifier: MPL-2.0
//! platform.resource: what machine this is, for anything that is not the
//! kernel. `struct ExecBase` is opaque, so a command can't read these
//! facts from `SysBase`, and what a board has to report is the kernel's
//! knowledge anyway: the chip, the clock it measured against the crystal
//! at boot, where the code in IRAM ends and the code in flash begins,
//! whether the PSRAM came up. It is a resource, as watchdog.resource and
//! dma.resource are: OpenResource gets the base, there is no Open, Close
//! or open count, and the functions start in the first slot of the jump
//! table (sdk/fd/platform_lib.fd).
//!
//! It owns no hardware, and what the clocks and the memory are is taken
//! when it is asked for. That matters, because the tag is RTF_SINGLETASK
//! and runs before `timer.init` has measured anything. What the core is
//! does not change: each core says it once, as it starts, in words the
//! chip's own code keeps a core - an x86-64 core's identification
//! leaves, an AArch64 core's ID registers, a RISC-V hart's ids from the
//! firmware and its ISA string from the device tree. `identify.zig`
//! makes a name of them and the instructions a task may use (CpuName,
//! CpuFeature). A task runs on whichever core is free, so CpuFeature is
//! what every core has, folded when it is first asked after a core has
//! started and kept in the base. What it changes, it changes on request:
//! SetMemoryType, a range of memory made uncached, write-combining or
//! cached in the kernel's map, for a driver of a device that keeps memory
//! of its own; and SetIdleStates, the states a core rests in while it has
//! nothing to run, which acpi.resource hands over from the firmware's
//! tables and the chip's idle task chooses from (GetIdleStates says how
//! each was used); and SetSpeedScale, which takes a core's speed into the
//! system's hands with the frequencies the firmware gives its levels,
//! after which SetCoreSpeed asks it for others and GetCoreSpeed says what
//! it has, is asked and ran at. ReadEnergy is the package's energy
//! counter. A core's speed registers are its own, so those calls ask the
//! core, one task at a time (`speed_lock`).
//!
//! GetPlatformInfo takes the size of the caller's structure and answers
//! with how many bytes it wrote. A program on the flash disk outlives the
//! ROM it was built against, so fields are only ever added to the end of
//! PlatformInfo and a caller checks the count before trusting one near it -
//! DosEnvec's `de_TableSize` trick.

const std = @import("std");
const builtin = @import("builtin");
const sdk = @import("sdk");
const exec = sdk.exec;
const ExecBase = sdk.interface.exec.ExecBase;
const arch = @import("../../../arch/arch.zig");
const cpu = arch.cpu;
const clock = arch.clock;
const timer = arch.timer;
const psram = arch.psram;
const layout = arch.layout;
const vec = exec.vec;
const types = sdk.resources.platform;
const PlatformInfo = types.PlatformInfo;
const CoreInfo = types.CoreInfo;
const identify = @import("identify.zig");

pub const RESOURCE_NAME = types.PLATFORMNAME;
const RESOURCE_VERSION = 1;
const RESOURCE_REVISION = 8;
const BUILD_DATE = "29.11.2026";
const RESOURCE_VERSION_STRING =
    "\x00$VER: " ++ RESOURCE_NAME ++ " " ++
    std.fmt.comptimePrint("{d}.{d}", .{ RESOURCE_VERSION, RESOURCE_REVISION }) ++
    " (" ++ BUILD_DATE ++ ")\r\n";

/// The board's chip, by name: a constant of the chip the kernel is built
/// for.
const CHIP_NAME = switch (sdk.hardware.chip) {
    .esp32s3 => "ESP32-S3",
    .esp32p4 => "ESP32-P4",
    .rv64sbi => "RISC-V 64 under SBI",
    .a64psci => "AArch64 under PSCI",
    .a64v80 => "AArch64 of ARMv8.0",
    .x64uefi => "x86-64 under UEFI",
};
/// What the kernel was built with, as `Version` and `Platform` print it.
const BUILT_WITH = "zig " ++ builtin.zig_version_string ++ ", " ++ @tagName(builtin.mode);

/// Its functions, as the SDK has them (sdk/fd/platform_lib.fd).
pub const interface = sdk.interface.platform;
pub const LVO = interface.LVO;

// Every function in LVO is an lvo* function here, with the SDK's signature
// (after the base), in its slot.
comptime {
    for (@typeInfo(LVO).@"struct".decls) |d| {
        const f = @field(@This(), "lvo" ++ d.name);
        if (!exec.libraries.sameSignature(@TypeOf(&f), @field(interface.Fn, d.name))) {
            @compileError("platform.resource's lvo" ++ d.name ++ " doesn't match the SDK's Fn." ++ d.name);
        }
        if (vectors[@divExact(-@field(LVO, d.name), exec.slot_size) - 1] != vec(f)) {
            @compileError("platform.resource's lvo" ++ d.name ++ " isn't in the slot of LVO." ++ d.name);
        }
    }
}

/// The base. It keeps SysBase and what the core is, which init asked
/// once; every other answer is read from the hardware and the kernel's
/// own variables when it is asked for.
const PlatformBase = extern struct {
    lib: exec.Library,
    /// SysBase, to call exec through its jump table.
    sys_base: *ExecBase,
    /// The first core's name, a C string.
    cpu_name: identify.Name,
    /// The features every core has, bit CPUF_x for each, and above them
    /// how many cores that was folded over: `everyCore`.
    folded: u32,
    /// Held around a call that asks a core for its speed registers: one
    /// question out at a time.
    speed_lock: exec.SignalSemaphore,
};

fn platformBase(lib: *exec.Library) *PlatformBase {
    return @fieldParentPtr("lib", lib);
}

/// The clock the system runs and times by. `timer.init` picks it: the
/// configured one while the measurement agrees with it within 5%, else the
/// measured one. It is 0 until then, and the configured one is the best
/// answer there is.
fn cpuClock() u32 {
    return if (timer.cpu_hz != 0) timer.cpu_hz else clock.cpu_hz;
}

/// Core `core`'s name, from what it said of itself as it started.
fn coreName(core: u32, name: *identify.Name) void {
    switch (comptime sdk.hardware.chip) {
        // Cores of one kind, with nothing to ask them.
        .esp32s3 => identify.fixed(name, "Xtensa LX7"),
        .esp32p4 => identify.fixed(name, "RISC-V RV32IMAFC"),
        .rv64sbi => identify.riscvName(name, cpu.vendors[core], cpu.architectures[core]),
        .a64psci, .a64v80 => identify.armName(name, cpu.midrs[core]),
        .x64uefi => identify.x86Name(name, &cpu.identities[core].brand, &cpu.identities[core].vendor),
    }
}

/// The features a task may use on core `core`: bit CPUF_x for each.
fn coreFeatures(core: u32) u32 {
    return switch (comptime sdk.hardware.chip) {
        // The chips' engines for AES and SHA are peripherals,
        // crypto.library's to drive: no instructions.
        .esp32s3, .esp32p4 => 0,
        .rv64sbi => identify.riscvFeatures(cpu.isaOf(core)),
        .a64psci, .a64v80 => identify.armFeatures(cpu.isar0s[core]),
        .x64uefi => identify.x86Features(cpu.identities[core].leaf1_ecx, cpu.identities[core].leaf7_ebx),
    };
}

/// Core `core` as the machine numbers it.
fn coreNumber(core: u32) u64 {
    return switch (comptime sdk.hardware.chip) {
        .esp32s3, .esp32p4 => core,
        .rv64sbi => cpu.hartids[core],
        .a64psci, .a64v80 => cpu.mpidrs[core],
        .x64uefi => cpu.lapic_ids[core],
    };
}

/// The features every core the system runs on has, which is what a task
/// may use wherever it runs. Folded again when a core has started since:
/// the resource is made before the other cores are let go. The count and
/// the set are one word, so no reader sees one without the other: the
/// set in the low `count_shift` bits, the count above. A count too large
/// for its bits is never kept, and the set is folded at each call.
fn everyCore(pb: *PlatformBase) u32 {
    const cores = pb.sys_base.CoreCount();
    const kept = @atomicLoad(u32, &pb.folded, .acquire);
    if (kept >> count_shift == cores) return kept & set_mask;
    var fold: identify.Fold = .{};
    for (0..cores) |core| fold.add(coreFeatures(@intCast(core)));
    if (cores <= ~@as(u32, 0) >> count_shift) @atomicStore(u32, &pb.folded, cores << count_shift | fold.set, .release);
    return fold.set;
}

/// Where `folded` keeps its count, above every feature's bit.
const count_shift = 20;
const set_mask: u32 = (1 << count_shift) - 1;
comptime {
    if (types.CPUF_COUNT > count_shift) @compileError("more features than folded has bits for");
}

fn lvoGetPlatformInfo(pb: *PlatformBase, info: *PlatformInfo, size: u32) callconv(.c) u32 {
    const whole: PlatformInfo = .{
        .chip = CHIP_NAME,
        .core = @ptrCast(&pb.cpu_name),
        .built = BUILT_WITH,
        .prid = cpu.prid(),
        .vecbase = cpu.vecbase(),

        .cpu_hz = clock.cpu_hz,
        .measured_cpu_hz = timer.measured_cpu_hz,
        .xtal_hz = clock.xtal_hz,
        .pll_calibrated = @intFromBool(clock.pll_calibrated),
        .tick_hz = timer.tick_hz,
        .tick_irq = timer.tick_irq,

        .iram_lower = layout.iramStart(),
        .iram_upper = layout.iramEnd(),
        .dram_lower = layout.dramStart(),
        .dram_upper = layout.bssEnd(),
        .flash_text_lower = layout.flashTextStart(),
        .flash_text_upper = layout.flashTextEnd(),
        .stack_lower = layout.stackBottom(),
        .stack_upper = layout.stackTop(),

        .psram_base = if (psram.size != 0) psram.base else 0,
        .psram_size = psram.size,
        .psram_vendor = psram.vendor,
    };
    // As much of it as the caller has room for, and never a partial field:
    // a caller built against another SDK gets whole fields and a count.
    const fits = @min(size, @sizeOf(PlatformInfo));
    if (fits == 0) return 0;
    const from: [*]const u8 = @ptrCast(&whole);
    const into: [*]u8 = @ptrCast(info);
    @memcpy(into[0..fits], from[0..fits]);
    return fits;
}

fn lvoPlatformName(_: *PlatformBase) callconv(.c) [*:0]const u8 {
    return CHIP_NAME;
}

fn lvoCpuClock(_: *PlatformBase) callconv(.c) u32 {
    return cpuClock();
}

fn lvoTickRate(_: *PlatformBase) callconv(.c) u32 {
    return timer.tick_hz;
}

/// The kernel's map and the cores' hold, on the one chip whose map kinds
/// are changed at run time.
const x64 = struct {
    const mmu = @import("../../../arch/x64uefi/mmu.zig");
    const rendezvous = @import("../../../arch/x64uefi/rendezvous.zig");
    const core = @import("../../../arch/x64uefi/cpu.zig");
    const rest = @import("../../../arch/x64uefi/rest.zig");
    const speed = @import("../../../arch/x64uefi/speed.zig");
};

/// A range of memory made uncached, write-combining or cached to the
/// cores.
///
/// SYNOPSIS:
/// ```zig
/// fn SetMemoryType(pb: *PlatformBase, start: usize, length: usize,
///     kind: u32) bool
/// ```
///
/// SINCE: 1.2. LVO -20.
///
/// INPUTS:
/// - `start` - where the range starts, as the CPU addresses it.
/// - `length` - how many bytes.
/// - `kind` - MEMTYPE_UNCACHED, every access reaching the machine on its
///   own; MEMTYPE_GATHERED, writes gathered into bursts and reads as
///   uncached; MEMTYPE_CACHED, as memory is.
///
/// RESULT:
/// True once every core reaches the range as `kind`. False, and nothing
/// changed, where `kind` is none of the three, the range is not mapped in
/// blocks the kernel's map can mark - it lies across two gibibytes, or in
/// the bottom 2 MiB or the kernel's code, or every gibibyte the map keeps
/// for splitting is split already - and on a chip whose memory kinds are
/// fixed, which every chip but x86-64 is.
///
/// BEHAVIOR:
/// The range is taken out to whole 2 MiB blocks, so what shares a block
/// with it changes too. The other cores are held while the map changes and
/// each reloads its map as it is let go. A range that was cached and is
/// not any more has its lines written back and dropped from every core's
/// caches, so nothing of it is written over the memory later.
///
/// CONTEXT:
/// - Waits: no; the other cores are held for a few microseconds.
/// - Interrupts: no - this core's are masked meanwhile.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The range is the caller's to know: the kernel takes the kind it is
/// asked for and checks nothing about what the memory holds. Nothing is
/// allocated.
///
/// NOTES:
/// For a device that keeps its own memory outside the cores' coherent
/// view: gathered for the CPU writing it, cached for the CPU reading it -
/// the caller then drops the lines around the device's use itself, since
/// CachePreDMA and CachePostDMA do nothing on a machine whose devices
/// otherwise see memory as the cores do. Memory the system hands out is
/// cached already and stays so.
///
/// BUGS:
/// A gibibyte once split stays split, and there are four tables to split
/// with: the screen takes one.
///
/// SEE ALSO:
/// `GetPlatformInfo`
///
/// EXAMPLES:
/// ```zig
/// if (!pb.SetMemoryType(piece, 2 * 1024 * 1024, platform.MEMTYPE_GATHERED)) {
///     // stays uncached
/// }
/// ```
pub fn SetMemoryType(_: *PlatformBase, start: usize, length: usize, kind: u32) bool {
    if (comptime sdk.hardware.chip != .x64uefi) return false;
    const wanted: x64.mmu.Kind = switch (kind) {
        types.MEMTYPE_UNCACHED => .uncached,
        types.MEMTYPE_GATHERED => .gathered,
        types.MEMTYPE_CACHED => .cached,
        else => return false,
    };
    if (length == 0 or start +% length < start) return false;
    const range: x64.mmu.Range = .{ .start = start, .end = start + length };
    const state = x64.core.disableInterrupts();
    x64.rendezvous.holdOther();
    const was_cached = x64.mmu.mark(range, wanted);
    x64.rendezvous.releaseOther();
    x64.core.restoreInterrupts(state);
    const cached_before = was_cached orelse return false;
    if (cached_before and wanted != .cached) x64.mmu.dropLines(range);
    return true;
}

fn lvoSetMemoryType(pb: *PlatformBase, start: usize, length: usize, kind: u32) callconv(.c) bool {
    return SetMemoryType(pb, start, length, kind);
}

/// The core the system runs on, by its own name.
///
/// SYNOPSIS:
/// ```zig
/// fn CpuName(pb: *PlatformBase) [*:0]const u8
/// ```
///
/// SINCE: 1.3. LVO -24.
///
/// INPUTS:
/// None.
///
/// RESULT:
/// A C string of at most CPU_NAME_SIZE bytes, its NUL included. Never
/// null and never empty.
///
/// BEHAVIOR:
/// The name is what the core says of itself where it can be asked: an
/// x86-64 core's brand string with the spaces around it dropped
/// ("AMD Ryzen 7 7840HS w/ Radeon 780M Graphics"), its vendor's string
/// where it has none; an AArch64 core's maker and part ("ARM
/// Cortex-A76"), or the two numbers in hexadecimal for a part not known
/// ("AArch64 41:d4f"); a RISC-V 64 core's own name for one whose ids are
/// known ("SiFive U74"), "RISC-V RV64GC" for any other. An ESP32's core
/// is its chip's: "Xtensa LX7", "RISC-V RV32IMAFC". It is the first
/// core's, the one the machine started on, read as that core started,
/// and is GetPlatformInfo's `core`. On a machine whose cores are not all
/// alike the others have names of their own, which GetCoreInfo gives.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The string is the resource's and stays where it is for as long as the
/// machine runs: read it, keep the pointer, never write to it.
///
/// NOTES:
/// For a person to read. A program that picks its code by what the core
/// can do asks CpuFeature; a name says nothing a program can rely on.
/// PlatformName is the chip or the kind of machine, this the core in it.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CpuFeature`, `GetCoreInfo`, `PlatformName`, `GetPlatformInfo`
///
/// EXAMPLES:
/// ```zig
/// _ = Printf(dl, "%s at %d MHz\n", .{ pr.CpuName(), pr.CpuClock() / 1_000_000 });
/// ```
pub fn CpuName(pb: *PlatformBase) [*:0]const u8 {
    return @ptrCast(&pb.cpu_name);
}

fn lvoCpuName(pb: *PlatformBase) callconv(.c) [*:0]const u8 {
    return CpuName(pb);
}

/// Whether a task may use one of the instruction sets a core can bring
/// beyond its chip's base.
///
/// SYNOPSIS:
/// ```zig
/// fn CpuFeature(pb: *PlatformBase, feature: u32) bool
/// ```
///
/// SINCE: 1.3. LVO -28.
///
/// INPUTS:
/// - `feature` - one of CPUF_AES, the AES rounds in both directions;
///   CPUF_CLMUL, the carry-less product of two 64-bit words; CPUF_SHA1;
///   CPUF_SHA256, with SHA-224; CPUF_SHA512, with SHA-384; CPUF_CRC32,
///   the polynomial 0x04C11DB7; CPUF_CRC32C, the polynomial 0x1EDC6F41.
///
/// RESULT:
/// True where every core the system runs on has the instructions and
/// the system keeps the registers they work in across a task switch: a
/// task may then run them as it runs any other, whichever core it is on.
/// False where either is missing, and for a number that names no
/// feature.
///
/// BEHAVIOR:
/// Each core says what it has as it starts: an x86-64 core's
/// identification leaves 1 and 7, an AArch64 core's ID_AA64ISAR0_EL1, a
/// RISC-V hart's ISA string in the device tree (Zkne with Zknd, Zbc or
/// Zbkc, Zknh, or Zkn and Zk for all of them). The answer is the
/// features all of them have, worked out the first time it is asked
/// once the cores are up and kept; the call itself then tests a bit. A feature means the same
/// operation on every chip, in that chip's own instructions; the
/// instructions are the caller's to write.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing changes hands.
///
/// NOTES:
/// Only what is beyond the base is asked: what every program for a chip
/// is built to - SSE4.2's vectors on x86-64, the vector registers on
/// AArch64 - is there without asking. An ESP32's AES and SHA engines are
/// peripherals, not instructions, and crypto.library drives them: every
/// feature is false there. On x86-64 CPUF_SHA512 is false whatever the
/// core has, since those instructions work in registers no task keeps,
/// and CPUF_CRC32 is false because the core's instruction is CRC-32C.
/// Every core is up before the first program is loaded from a disk, and
/// from then on the answer never changes: ask once and keep it. A
/// feature only some cores have is false; a task that keeps to one core
/// (exec's SetTaskAffinity) finds what that core has in GetCoreInfo's
/// `features`.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `GetCoreInfo`, `CpuName`, `GetPlatformInfo`
///
/// EXAMPLES:
/// ```zig
/// const found = sys.OpenResource(platform.PLATFORMNAME) orelse return;
/// const pr: *PlatformBase = @ptrCast(@alignCast(found));
/// const fast = pr.CpuFeature(platform.CPUF_AES) and pr.CpuFeature(platform.CPUF_CLMUL);
/// ```
pub fn CpuFeature(pb: *PlatformBase, feature: u32) bool {
    return identify.has(everyCore(pb), feature);
}

fn lvoCpuFeature(pb: *PlatformBase, feature: u32) callconv(.c) bool {
    return CpuFeature(pb, feature);
}

/// One core of the machine: its name, what it has, and its number.
///
/// SYNOPSIS:
/// ```zig
/// fn GetCoreInfo(pb: *PlatformBase, core: u32, info: *CoreInfo,
///     size: u32) u32
/// ```
///
/// SINCE: 1.5. LVO -32.
///
/// INPUTS:
/// - `core` - the core, 0 to one less than exec's CoreCount.
/// - `info` - where the answer goes.
/// - `size` - how many bytes are there: @sizeOf(CoreInfo).
///
/// RESULT:
/// How many bytes were written: the lesser of `size` and the structure
/// as the resource knows it. 0, and nothing written, for a core the
/// system does not run on and for a `size` of 0.
///
/// BEHAVIOR:
/// `id` is the core as the machine numbers it - an x86-64 core's local
/// interrupt controller id, an AArch64 core's MPIDR affinity, a RISC-V
/// core's hart id, an ESP32 core's own number. `features` has bit
/// `1 << CPUF_x` set for each feature a task running on this core may
/// use; CpuFeature is the bits every core has. `name` is the core's own,
/// as CpuName gives core 0's. All of it is what the core said of itself
/// as it started.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// `info` is the caller's; the name is copied into it.
///
/// NOTES:
/// A program built against another SDK than the resource gets whole
/// bytes up to the smaller structure: check the count before trusting a
/// field near the end. `CoreKinds.of` (sdk/resources/platform.zig)
/// counts a machine's cores by name, for a line that says "4 ARM
/// Cortex-A76 + 4 ARM Cortex-A55".
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CpuFeature`, `CpuName`, `GetPlatformInfo`, exec's `CoreCount` and
/// `SetTaskAffinity`
///
/// EXAMPLES:
/// ```zig
/// var core: u32 = 0;
/// while (core < sys.CoreCount()) : (core += 1) {
///     var info: platform.CoreInfo = .{};
///     if (pr.GetCoreInfo(core, &info, @sizeOf(platform.CoreInfo)) == 0) break;
///     _ = Printf(dl, "%d: %s\n", .{ core, @as([*:0]const u8, @ptrCast(&info.name)) });
/// }
/// ```
pub fn GetCoreInfo(pb: *PlatformBase, core: u32, info: *CoreInfo, size: u32) u32 {
    if (core >= pb.sys_base.CoreCount()) return 0;
    var whole: CoreInfo = .{ .id = coreNumber(core), .features = coreFeatures(core) };
    coreName(core, &whole.name);
    const fits = @min(size, @sizeOf(CoreInfo));
    if (fits == 0) return 0;
    const from: [*]const u8 = @ptrCast(&whole);
    const into: [*]u8 = @ptrCast(info);
    @memcpy(into[0..fits], from[0..fits]);
    return fits;
}

fn lvoGetCoreInfo(pb: *PlatformBase, core: u32, info: *CoreInfo, size: u32) callconv(.c) u32 {
    return GetCoreInfo(pb, core, info, size);
}

/// A core's idle states handed to the chip: what its idle task chooses
/// from when the core has nothing to run.
///
/// SYNOPSIS:
/// ```zig
/// fn SetIdleStates(pb: *PlatformBase, core: u32,
///     states: [*]const IdleState, count: u32) bool
/// ```
///
/// SINCE: 1.6. LVO -36.
///
/// INPUTS:
/// - `core` - 0 to one less than exec's CoreCount.
/// - `states` - `count` states, the lightest first, as the machine's
///   firmware describes them: how each is entered (IDLE_HALT, IDLE_MWAIT
///   with its hint, IDLE_PORT with its port), its depth as the firmware
///   numbers it, its latency and its power. `time_us` and `entered` are
///   not read.
/// - `count` - how many.
///
/// RESULT:
/// True where the core keeps at least one of them; false, and the core's
/// states as they were, where it keeps none, `core` is not one the system
/// runs on, or the chip takes no such states, which every chip but x86-64
/// is.
///
/// BEHAVIOR:
/// The core keeps the states it can enter, in the order of their
/// latencies, `IDLE_STATES_MAX` at most. A wait with a hint wants the
/// core's `mwait`, sub-states of the state the hint names, and interrupts
/// that end the wait while they are masked; a state of the first depth is
/// the halt where those are missing. A state deeper than the first wants
/// the core's timer and its counter to run on in it, and one of the third
/// depth a core whose caches stay coherent in it. A list whose lightest
/// state is deeper than the first depth gets the halt in front of it.
///
/// From then on each sleep of the core's idle task takes the deepest state
/// the core is expected to stay in for twice its latency or more: the
/// shorter of the time to the core's next tick or alarm and the average of
/// its recent sleeps. The core's counts of each state start again from 0.
/// Until it is handed any, a core halts.
///
/// CONTEXT:
/// - Waits: no; the other cores are held for a few microseconds.
/// - Interrupts: no - this core's are masked meanwhile.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// `states` is the caller's and is copied.
///
/// NOTES:
/// acpi.resource hands each core the states of its processor's `_CST`
/// once the machine is started (StartAcpi). A program that hands a core
/// fewer of the states it has (GetIdleStates) limits how deep it rests,
/// which is how a state's worth is measured.
///
/// BUGS:
/// The tick wakes every core 100 times a second, so no sleep lasts longer
/// than a tick.
///
/// SEE ALSO:
/// `GetIdleStates`, `GetCoreInfo`
///
/// EXAMPLES:
/// ```zig
/// const lightest = [_]platform.IdleState{.{ .entry = platform.IDLE_HALT, .depth = 1 }};
/// _ = pb.SetIdleStates(core, &lightest, lightest.len); // the halt alone
/// ```
pub fn SetIdleStates(_: *PlatformBase, core: u32, states: [*]const types.IdleState, count: u32) bool {
    if (comptime sdk.hardware.chip != .x64uefi) return false;
    return x64.rest.set(core, states[0..count]);
}

fn lvoSetIdleStates(pb: *PlatformBase, core: u32, states: [*]const types.IdleState, count: u32) callconv(.c) bool {
    return SetIdleStates(pb, core, states, count);
}

/// A core's idle states, with how often and how long the core rested in
/// each.
///
/// SYNOPSIS:
/// ```zig
/// fn GetIdleStates(pb: *PlatformBase, core: u32, states: [*]IdleState,
///     count: u32) u32
/// ```
///
/// SINCE: 1.6. LVO -40.
///
/// INPUTS:
/// - `core` - 0 to one less than exec's CoreCount.
/// - `states` - room for `count` states.
/// - `count` - how many fit; 0 to learn how many there are.
///
/// RESULT:
/// How many states the core has - one, the halt, where it was handed
/// none -, which may be more than `count`: the first `count` are written,
/// the lightest first, each as the core keeps it, with `entered` the
/// times it was entered and `time_us` how long the core rested in it
/// since the states were handed over. 0 for a core the system does not
/// run on, or a chip that keeps no such states.
///
/// BEHAVIOR:
/// The counts go on while they are read, so one state's may be a sleep
/// ahead of another's.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// `states` is the caller's.
///
/// NOTES:
/// A rest is counted from the moment the core was put to rest until the
/// interrupt that ended it; the time a sleep's latency takes is in it.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `SetIdleStates`, `GetCoreInfo`
///
/// EXAMPLES:
/// ```zig
/// var states: [platform.IDLE_STATES_MAX]platform.IdleState = undefined;
/// const has = pb.GetIdleStates(0, &states, states.len);
/// for (states[0..@min(has, states.len)]) |state| {
///     // state.depth, state.entered, state.time_us
/// }
/// ```
pub fn GetIdleStates(_: *PlatformBase, core: u32, states: [*]types.IdleState, count: u32) u32 {
    if (comptime sdk.hardware.chip != .x64uefi) return 0;
    return x64.rest.get(core, states[0..count]);
}

fn lvoGetIdleStates(pb: *PlatformBase, core: u32, states: [*]types.IdleState, count: u32) callconv(.c) u32 {
    return GetIdleStates(pb, core, states, count);
}

/// A core's scale handed to the chip, and its speed taken into the
/// system's hands.
///
/// SYNOPSIS:
/// ```zig
/// fn SetSpeedScale(pb: *PlatformBase, core: u32, lowest_mhz: u32,
///     nominal_mhz: u32) bool
/// ```
///
/// SINCE: 1.7. LVO -44.
///
/// INPUTS:
/// - `core` - 0 to one less than exec's CoreCount.
/// - `lowest_mhz` - the least the core runs at, as the machine's firmware
///   says.
/// - `nominal_mhz` - what the core's nominal level stands for, as the
///   firmware says.
///
/// RESULT:
/// True where the system sets the core's speed from now on; false, and
/// the core as it was, where the core has no control of its speed the
/// chip knows, the two frequencies do not fit its levels, the core did not
/// answer, or `core` is not one the system runs on - and on every chip
/// but x86-64.
///
/// BEHAVIOR:
/// The core's levels are its own, 0 to 255 (GetCoreSpeed): a level stands
/// for `nominal_mhz` times the level over the nominal level, rounded up.
/// A scale is refused whose highest level would stand for less than
/// `lowest_mhz`, or whose lowest level that saves energy in proportion
/// would stand for less than `lowest_mhz` or more than `nominal_mhz`.
///
/// Handed its scale, the core has its control switched on - which only
/// the machine's reset switches off again - and is asked to run anywhere
/// from the least its firmware asked for, or where it asked for none the
/// lowest level that saves energy in proportion, to its highest, choosing
/// for itself between them, preferring speed (PREFER_PERFORMANCE): a core
/// at rest rests in its idle states whatever it prefers, so the
/// preference costs nothing there, and the short work that wakes a core -
/// a signal, a task's end - is done sooner. Handed it again, it is asked
/// the same again.
///
/// On x86-64 this is AMD's collaborative performance control in the
/// core's model registers, where CPUID says the core has it. The
/// registers are the core's own, so the core is asked by its cross-core
/// interrupt.
///
/// CONTEXT:
/// - Waits: yes - for another task's call on a core's speed; then it
///   spins for the core's answer, 100 ms at the most.
/// - Interrupts: no.
/// - Locks: the resource's lock for the cores' speeds.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing is allocated.
///
/// NOTES:
/// acpi.resource hands each core the frequencies of its processor's
/// `_CPC` once the machine is started (StartAcpi). Where the cores' highest
/// levels differ from core to core, the chip ranks its cores by them and
/// the highest level of every core is the chip's own (GetCoreSpeed's
/// `highest`; the rank is `rank`).
///
/// BUGS:
/// On a chip of two kinds of cores each core's highest level is its own,
/// also on the faster kind.
///
/// SEE ALSO:
/// `GetCoreSpeed`, `SetCoreSpeed`, `SetIdleStates`, acpi.resource's
/// `StartAcpi`
///
/// EXAMPLES:
/// ```zig
/// // Core 0, as its firmware describes it: 400 MHz at the least, its
/// // nominal level 3801.
/// if (!pr.SetSpeedScale(0, 400, 3801)) return;
/// ```
pub fn SetSpeedScale(pb: *PlatformBase, core: u32, lowest_mhz: u32, nominal_mhz: u32) bool {
    if (comptime sdk.hardware.chip != .x64uefi) return false;
    const sys = pb.sys_base;
    const running = sys.CoreCount();
    if (core >= running) return false;
    sys.ObtainSemaphore(&pb.speed_lock);
    defer sys.ReleaseSemaphore(&pb.speed_lock);
    return x64.speed.scale(core, running, lowest_mhz, nominal_mhz);
}

fn lvoSetSpeedScale(pb: *PlatformBase, core: u32, lowest_mhz: u32, nominal_mhz: u32) callconv(.c) bool {
    return SetSpeedScale(pb, core, lowest_mhz, nominal_mhz);
}

/// A core's speed: its levels, what it is asked, and its counters, read
/// on the core.
///
/// SYNOPSIS:
/// ```zig
/// fn GetCoreSpeed(pb: *PlatformBase, core: u32, speed: *CoreSpeed,
///     size: u32) u32
/// ```
///
/// SINCE: 1.7. LVO -48.
///
/// INPUTS:
/// - `core` - 0 to one less than exec's CoreCount.
/// - `speed` - where the answer goes.
/// - `size` - how many bytes are there: @sizeOf(CoreSpeed).
///
/// RESULT:
/// How many bytes were written: the lesser of `size` and the structure
/// as the resource knows it. 0, and nothing written, for a core the
/// system does not run on, one that did not answer, and a `size` of 0.
///
/// BEHAVIOR:
/// `flags` says what is there. SPEEDF_COUNTERS: `actual` and `reference`,
/// the cycles the core ran while it was not resting, at its own speed and
/// at the reference rate, and `counter`, the machine's counter as they
/// were read. SPEEDF_LEVELS: the core's levels and rank, and what it is
/// asked - the least, the most, the desired level and the preference - as
/// its registers hold it; the levels in MHz once it was handed its scale.
/// SPEEDF_SET: the system sets the core's speed (SetSpeedScale), which
/// SetCoreSpeed changes. A core that has none of it - on every chip but
/// x86-64 - is answered with `flags` 0.
///
/// CONTEXT:
/// - Waits: yes - for another task's call on a core's speed; then it
///   spins for the core's answer, 100 ms at the most.
/// - Interrupts: no.
/// - Locks: the resource's lock for the cores' speeds.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// `speed` is the caller's.
///
/// NOTES:
/// Two readings make the core's speed between them: the machine's
/// counter's rate (CpuClock), which is the reference rate, times the
/// difference of `actual` over that of `reference` is how fast it ran
/// while it was awake, and the difference of `reference` over that of
/// `counter` the share of the time it was. A program built
/// against another SDK than the resource checks the count before trusting
/// a field near the end.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `SetSpeedScale`, `SetCoreSpeed`, `ReadEnergy`, `GetPlatformInfo`
///
/// EXAMPLES:
/// ```zig
/// var before: platform.CoreSpeed = .{};
/// var after: platform.CoreSpeed = .{};
/// _ = pr.GetCoreSpeed(0, &before, @sizeOf(platform.CoreSpeed));
/// dl.Delay(50); // dos.library's: a second
/// if (pr.GetCoreSpeed(0, &after, @sizeOf(platform.CoreSpeed)) == 0) return;
/// if (after.flags & platform.SPEEDF_COUNTERS == 0) return;
/// const hz: u64 = pr.CpuClock();
/// const mhz = hz * (after.actual - before.actual) / @max(after.reference - before.reference, 1) / 1_000_000;
/// ```
pub fn GetCoreSpeed(pb: *PlatformBase, core: u32, speed: *types.CoreSpeed, size: u32) u32 {
    if (size == 0) return 0;
    const sys = pb.sys_base;
    const running = sys.CoreCount();
    if (core >= running) return 0;
    var whole: types.CoreSpeed = .{};
    if (comptime sdk.hardware.chip == .x64uefi) {
        sys.ObtainSemaphore(&pb.speed_lock);
        defer sys.ReleaseSemaphore(&pb.speed_lock);
        if (!x64.speed.get(core, running, &whole)) return 0;
    }
    const fits = @min(size, @sizeOf(types.CoreSpeed));
    const from: [*]const u8 = @ptrCast(&whole);
    const into: [*]u8 = @ptrCast(speed);
    @memcpy(into[0..fits], from[0..fits]);
    return fits;
}

fn lvoGetCoreSpeed(pb: *PlatformBase, core: u32, speed: *types.CoreSpeed, size: u32) callconv(.c) u32 {
    return GetCoreSpeed(pb, core, speed, size);
}

/// A core asked to run between two of its levels, choosing between them
/// by a preference.
///
/// SYNOPSIS:
/// ```zig
/// fn SetCoreSpeed(pb: *PlatformBase, core: u32, minimum: u32,
///     maximum: u32, preference: u32) bool
/// ```
///
/// SINCE: 1.7. LVO -52.
///
/// INPUTS:
/// - `core` - 0 to one less than exec's CoreCount.
/// - `minimum`, `maximum` - levels of the core's own scale
///   (GetCoreSpeed), held to its lowest and its highest, and the least to
///   no more than the most.
/// - `preference` - 0 to 255: PREFER_PERFORMANCE its fastest,
///   PREFER_BALANCED, PREFER_QUIET its most sparing; more than 255 is
///   taken as 255.
///
/// RESULT:
/// True where the core was asked; false, and nothing changed, where the
/// system does not set its speed - it was not handed its scale, or has no
/// such control - or it did not answer.
///
/// BEHAVIOR:
/// The core chooses its speed between the two itself, by its load and the
/// preference: the nearer 0, the sooner and the higher it runs fast; the
/// nearer 255, the more it keeps to low speeds. It is asked for no level
/// of its own to keep.
///
/// CONTEXT:
/// - Waits: yes - for another task's call on a core's speed; then it
///   spins for the core's answer, 100 ms at the most.
/// - Interrupts: no.
/// - Locks: the resource's lock for the cores' speeds.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing is allocated.
///
/// NOTES:
/// `C:CpuClock PREFER` asks every core the same.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `GetCoreSpeed`, `SetSpeedScale`
///
/// EXAMPLES:
/// ```zig
/// var speed: platform.CoreSpeed = .{};
/// if (pr.GetCoreSpeed(core, &speed, @sizeOf(platform.CoreSpeed)) == 0) return;
/// _ = pr.SetCoreSpeed(core, speed.minimum, speed.maximum, platform.PREFER_QUIET);
/// ```
pub fn SetCoreSpeed(pb: *PlatformBase, core: u32, minimum: u32, maximum: u32, preference: u32) bool {
    if (comptime sdk.hardware.chip != .x64uefi) return false;
    const sys = pb.sys_base;
    const running = sys.CoreCount();
    if (core >= running) return false;
    sys.ObtainSemaphore(&pb.speed_lock);
    defer sys.ReleaseSemaphore(&pb.speed_lock);
    return x64.speed.request(core, running, minimum, maximum, preference);
}

fn lvoSetCoreSpeed(pb: *PlatformBase, core: u32, minimum: u32, maximum: u32, preference: u32) callconv(.c) bool {
    return SetCoreSpeed(pb, core, minimum, maximum, preference);
}

/// The machine's energy counter.
///
/// SYNOPSIS:
/// ```zig
/// fn ReadEnergy(pb: *PlatformBase, energy: *Energy) bool
/// ```
///
/// SINCE: 1.7. LVO -56.
///
/// INPUTS:
/// - `energy` - where the counter goes.
///
/// RESULT:
/// True where the machine has an energy counter the chip knows; false,
/// and nothing written, where it has none - and on every chip but x86-64
/// with AMD's or Hygon's cores.
///
/// BEHAVIOR:
/// `count` is the energy the processor's package has used, in units of
/// which `per_joule` make a joule, since a moment the machine chose. It
/// wraps at 2^32 units, which on AMD's chips is 65536 joules - some 18
/// minutes at 60 W.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// `energy` is the caller's.
///
/// NOTES:
/// Two readings make the joules used between them, the difference of the
/// counts taken with wrapping over `per_joule`, and over the time between
/// the package's power.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `GetCoreSpeed`, `GetIdleStates`
///
/// EXAMPLES:
/// ```zig
/// var before: platform.Energy = .{};
/// var after: platform.Energy = .{};
/// if (!pr.ReadEnergy(&before)) return;
/// dl.Delay(50); // dos.library's: a second
/// _ = pr.ReadEnergy(&after);
/// const millijoules = @as(u64, after.count -% before.count) * 1000 / after.per_joule;
/// ```
pub fn ReadEnergy(_: *PlatformBase, energy: *types.Energy) bool {
    if (comptime sdk.hardware.chip != .x64uefi) return false;
    return x64.speed.energy(energy);
}

fn lvoReadEnergy(pb: *PlatformBase, energy: *types.Energy) callconv(.c) bool {
    return ReadEnergy(pb, energy);
}

/// exec has copied the tag's name, version and ID string into the base.
fn init(lib: *exec.Library, seg_list: ?*anyopaque, sys_base: *ExecBase) callconv(.c) ?*exec.Library {
    _ = seg_list;
    const pb = platformBase(lib);
    lib.revision = RESOURCE_REVISION;
    pb.sys_base = sys_base;
    coreName(0, &pb.cpu_name);
    pb.folded = 0;
    sys_base.InitSemaphore(&pb.speed_lock);
    return lib;
}

const vectors = [_]*const anyopaque{
    vec(lvoGetPlatformInfo),
    vec(lvoPlatformName),
    vec(lvoCpuClock),
    vec(lvoTickRate),
    vec(lvoSetMemoryType),
    vec(lvoCpuName),
    vec(lvoCpuFeature),
    vec(lvoGetCoreInfo),
    vec(lvoSetIdleStates),
    vec(lvoGetIdleStates),
    vec(lvoSetSpeedScale),
    vec(lvoGetCoreSpeed),
    vec(lvoSetCoreSpeed),
    vec(lvoReadEnergy),
};

const init_table = exec.InitTable{
    .data_size = @sizeOf(PlatformBase),
    .vectors = &vectors,
    .vector_count = vectors.len,
    .init = &init,
};

/// Before multitasking, as watchdog.resource is: it owns nothing and reads
/// everything late, so there is nothing for it to be too early for, and
/// anything that starts after it can ask what machine it is on.
export const platform_resource_tag: exec.Resident linksection(".resident") = .{
    .match_tag = &platform_resource_tag,
    .flags = exec.RTF_SINGLETASK | exec.RTF_AUTOINIT,
    .version = RESOURCE_VERSION,
    .type = .resource,
    .pri = 99,
    .name = RESOURCE_NAME,
    .id_string = RESOURCE_VERSION_STRING[1..], // past the NUL: a C string
    .init = &init_table,
};
