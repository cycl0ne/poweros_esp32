// SPDX-License-Identifier: MIT
//! platform.resource: what machine this is. `struct ExecBase` is opaque,
//! and the facts a board has to report (the chip, its clocks, where the
//! code and the stacks are, whether there is PSRAM) are the kernel's, not
//! exec's. So they come through a resource, as other machine-level things
//! do - the same shape watchdog.resource and dma.resource already have.
//!
//! Get its base with OpenResource(PLATFORMNAME); its functions are in
//! sdk/interface/platform.zig.

/// The resource's name, for OpenResource.
pub const PLATFORMNAME = "platform.resource";

/// struct PlatformInfo: what GetPlatformInfo fills in. Clear it, pass its
/// size, and trust the bytes it says it wrote - a program on the disk may
/// be older or newer than the ROM that answers it, so fields are only ever
/// added at the end, and the count that comes back says how far the answer
/// reaches. That is `de_TableSize`'s trick, which DosEnvec already uses.
pub const PlatformInfo = extern struct {
    /// The chip, as its maker names it ("ESP32-S3").
    chip: ?[*:0]const u8 = null,
    /// The core inside it, as CpuName has it ("Xtensa LX7").
    core: ?[*:0]const u8 = null,
    /// What it was built with ("zig 0.16.0-xtensa, ReleaseSafe").
    built: ?[*:0]const u8 = null,
    /// PRID: the processor id register, which tells the cores apart.
    prid: u32 = 0,
    /// VECBASE: where the exception vectors are.
    vecbase: usize = 0,

    /// The clock the CPU is configured for, and the one the system
    /// measured against the crystal and actually runs by.
    cpu_hz: u32 = 0,
    measured_cpu_hz: u32 = 0,
    /// The crystal the rest is derived from.
    xtal_hz: u32 = 0,
    /// Whether the PLL was calibrated at boot; without it the configured
    /// clock is a guess and the measured one is what counts.
    pll_calibrated: u32 = 0,
    /// The kernel tick, and the interrupt it runs on. Not timer.device's
    /// units and not Delay's 1/50 s.
    tick_hz: u32 = 0,
    tick_irq: u32 = 0,

    /// The code in internal RAM: the vectors, the exception entry and the
    /// boot code.
    iram_lower: usize = 0,
    iram_upper: usize = 0,
    /// The data and bss, which stay in internal RAM.
    dram_lower: usize = 0,
    dram_upper: usize = 0,
    /// The code in flash, mapped for the instruction bus.
    flash_text_lower: usize = 0,
    flash_text_upper: usize = 0,
    /// The boot stack, which the first task runs on.
    stack_lower: usize = 0,
    stack_upper: usize = 0,

    /// PSRAM: where it is, how many bytes (0: none), and its vendor id.
    psram_base: usize = 0,
    psram_size: usize = 0,
    psram_vendor: u32 = 0,
};

/// CpuFeature's features: instructions a core may bring beyond what every
/// program for its chip is built to. Each is a number, never a mask, and
/// the numbers mean the same on every chip.
///
/// The AES round instructions, both directions.
pub const CPUF_AES: u32 = 0;
/// A carry-less product of two 64-bit words, all 128 bits of it.
pub const CPUF_CLMUL: u32 = 1;
/// The SHA-1 instructions.
pub const CPUF_SHA1: u32 = 2;
/// The SHA-224 and SHA-256 instructions.
pub const CPUF_SHA256: u32 = 3;
/// The SHA-384 and SHA-512 instructions.
pub const CPUF_SHA512: u32 = 4;
/// CRC-32 with the polynomial 0x04C11DB7, Ethernet's and zlib's.
pub const CPUF_CRC32: u32 = 5;
/// CRC-32C, with the polynomial 0x1EDC6F41 (Castagnoli).
pub const CPUF_CRC32C: u32 = 6;
/// One past the last feature there is.
pub const CPUF_COUNT: u32 = 7;

/// The most a CpuName is long, its NUL included.
pub const CPU_NAME_SIZE = 64;

/// struct CoreInfo: what GetCoreInfo fills in, of one core. Clear it,
/// pass its size, and trust the bytes it says it wrote, as with
/// PlatformInfo: fields are only ever added at the end.
pub const CoreInfo = extern struct {
    /// The core as the machine numbers it: its local interrupt
    /// controller's id on x86-64, its MPIDR affinity on AArch64, its hart
    /// id on RISC-V, its own number on an ESP32.
    id: u64 align(4) = 0,
    /// What this core has: bit `1 << CPUF_x` for each feature a task
    /// running on it may use. CpuFeature is what every core has.
    features: u32 = 0,
    /// The core by its own name, a C string: CpuName is core 0's.
    name: [CPU_NAME_SIZE]u8 = @splat(0),
};

/// Cores that share a name: how many, and the name, a C string.
pub const CoreKind = extern struct {
    count: u32 = 0,
    name: [CPU_NAME_SIZE]u8 = @splat(0),
};

/// A machine's cores counted by kind, for a line that says "4 ARM
/// Cortex-A76 + 4 ARM Cortex-A55": cores of one name are one kind, in
/// the order their first was met. `of` asks the resource about every
/// core; `add` takes one core's name.
pub const CoreKinds = struct {
    kinds: [max_kinds]CoreKind = @splat(.{}),
    /// How many of `kinds` are in use.
    used: u32 = 0,
    /// The cores of further kinds, once `kinds` was full.
    others: u32 = 0,

    pub const max_kinds = 4;

    /// The kinds of the `cores` cores the system runs on (exec's
    /// CoreCount).
    pub fn of(pr: *PlatformBase, cores: u32) CoreKinds {
        var counted: CoreKinds = .{};
        var core: u32 = 0;
        while (core < cores) : (core += 1) {
            var info: CoreInfo = .{};
            if (pr.GetCoreInfo(core, &info, @sizeOf(CoreInfo)) < @offsetOf(CoreInfo, "name") + CPU_NAME_SIZE) continue;
            counted.add(&info.name);
        }
        return counted;
    }

    /// One more core of the name `name`.
    pub fn add(counted: *CoreKinds, name: *const [CPU_NAME_SIZE]u8) void {
        for (counted.kinds[0..counted.used]) |*kind| {
            if (!sameName(&kind.name, name)) continue;
            kind.count += 1;
            return;
        }
        if (counted.used == max_kinds) {
            counted.others += 1;
            return;
        }
        counted.kinds[counted.used] = .{ .count = 1, .name = name.* };
        counted.used += 1;
    }

    /// Whether two names are the same up to their NULs.
    fn sameName(one: *const [CPU_NAME_SIZE]u8, other: *const [CPU_NAME_SIZE]u8) bool {
        for (one, other) |left, right| {
            if (left != right) return false;
            if (left == 0) return true;
        }
        return true;
    }
};

/// SetMemoryType's kinds: every access reaching the machine on its own;
/// writes gathered into bursts, reads as uncached (write-combining); or
/// cached, as memory is.
pub const MEMTYPE_UNCACHED: u32 = 0;
pub const MEMTYPE_GATHERED: u32 = 1;
pub const MEMTYPE_CACHED: u32 = 2;

/// A state a core rests in when it has nothing to run, as the machine's
/// firmware describes it (SetIdleStates), and what the core made of it
/// so far (GetIdleStates).
pub const IdleState = extern struct {
    /// IDLE_MWAIT: the hint the core waits with; IDLE_PORT: the port
    /// that is read. First, where its 64-bit fields are on 8-byte places
    /// on every chip.
    address: u64 align(4) = 0,
    /// How long the core rested in it, in microseconds (GetIdleStates).
    time_us: u64 align(4) = 0,
    /// How the core enters it: IDLE_HALT, IDLE_MWAIT or IDLE_PORT.
    entry: u32 = IDLE_HALT,
    /// Its depth as the firmware numbers it: 1 for the lightest, then 2
    /// and 3.
    depth: u32 = 1,
    /// How long a core takes to come back from it, in microseconds.
    latency_us: u32 = 0,
    /// What a core draws in it, in milliwatts; 0 where it is not said.
    power_mw: u32 = 0,
    /// How many times the core entered it (GetIdleStates).
    entered: u32 = 0,
};

/// How a core enters an idle state: it halts until an interrupt; it
/// waits with a hint until an interrupt (an x86-64 core's `mwait`); it
/// reads a port, which the machine answers by resting the core until an
/// interrupt.
pub const IDLE_HALT: u32 = 0;
pub const IDLE_MWAIT: u32 = 1;
pub const IDLE_PORT: u32 = 2;

/// The most idle states a core keeps.
pub const IDLE_STATES_MAX = 4;

/// What a core can run at, what it is asked to run at and how fast it
/// ran (GetCoreSpeed). The levels are the core's own scale, 0 to 255: a
/// level stands for `nominal_mhz` times the level over `nominal`.
pub const CoreSpeed = extern struct {
    /// The cycles the core ran while it was not resting, at its own speed
    /// and at the reference rate, and the machine's counter as they were
    /// read: two readings make the speed it ran at - the counter's rate
    /// times the first's difference over the second's - and the share of
    /// the time it was awake, the second's over the counter's. First,
    /// where its 64-bit fields are on 8-byte places on every chip.
    actual: u64 align(4) = 0,
    reference: u64 align(4) = 0,
    counter: u64 align(4) = 0,
    /// SPEEDF_*: what of the rest is there.
    flags: u32 = 0,
    /// Its highest level, the speed it reaches; its nominal, which it
    /// keeps under any load while it is cool enough; the lowest below
    /// which running slower no longer saves energy in proportion; and its
    /// lowest.
    highest: u32 = 0,
    nominal: u32 = 0,
    lowest_nonlinear: u32 = 0,
    lowest: u32 = 0,
    /// Its rank among the machine's cores where they rank themselves -
    /// the higher, the faster it runs alone -, `highest` where they do
    /// not.
    rank: u32 = 0,
    /// The four levels in MHz, 0 until the machine's firmware has said
    /// what they stand for (SetSpeedScale).
    highest_mhz: u32 = 0,
    nominal_mhz: u32 = 0,
    lowest_nonlinear_mhz: u32 = 0,
    lowest_mhz: u32 = 0,
    /// What the core is asked: the least and the most it may run at, the
    /// level it is to keep - 0 where it chooses between the two itself -
    /// and how it chooses (PREFER_*).
    minimum: u32 = 0,
    maximum: u32 = 0,
    desired: u32 = 0,
    preference: u32 = 0,
};

/// What a CoreSpeed holds: the counters; the levels and the request; and
/// that the system sets the core's speed, which SetCoreSpeed then changes.
pub const SPEEDF_COUNTERS: u32 = 1 << 0;
pub const SPEEDF_LEVELS: u32 = 1 << 1;
pub const SPEEDF_SET: u32 = 1 << 2;

/// Points on the scale of a core's preference between speed and energy,
/// 0 to 255: its fastest, balanced, and its most sparing.
pub const PREFER_PERFORMANCE: u32 = 0x00;
pub const PREFER_BALANCED: u32 = 0x80;
pub const PREFER_QUIET: u32 = 0xFF;

/// The machine's energy counter (ReadEnergy): a count that wraps, and how
/// many of it make a joule.
pub const Energy = extern struct {
    count: u32 = 0,
    per_joule: u32 = 0,
};

/// The resource's base, with its functions.
pub const PlatformBase = @import("../interface/platform.zig").PlatformBase;
