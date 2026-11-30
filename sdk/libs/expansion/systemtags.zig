// SPDX-License-Identifier: MIT
//! The system tag list: what a board is and what is soldered on it, as
//! utility tags. A board's ROM carries one, in a ROM tag named "system"
//! whose rt_Init points at it; expansion.library reads it, and a module
//! asks expansion.library rather than knowing any board.
//!
//! **Absent means absent.** A board without a battery has no battery
//! part; a part without a reset line has no PART_PinReset. A new fact is a
//! new tag, which a reader that does not know it passes over, so a module
//! built against an older SDK still reads a newer board, and the other way
//! round.
//!
//! The root list holds the board's own facts and one SYSTAG_Part per part,
//! whose `ti_Data` is that part's tag list. A part's list says what it is
//! (PART_Kind, PART_Chip), how it is reached (PART_Bus, PART_BusUnit,
//! PART_Address) and where its lines are (the PART_Pin* tags, each a
//! `BoardPin` - boardpin.zig). A part may carry tags of the library that
//! drives it as well: a panel carries rtg.library's RTGA_* tags, which go
//! to its display driver as they are.

const TAG_USER = @import("../utility/tagitem.zig").TAG_USER;

// --- the board -----------------------------------------------------------------

pub const SYSTAG_Dummy = TAG_USER + 0x50000;

/// The board's name, as its maker gives it (a C string).
pub const SYSTAG_Name = SYSTAG_Dummy + 1;
/// Bytes of flash the module has.
pub const SYSTAG_FlashSize = SYSTAG_Dummy + 2;
/// Bytes of PSRAM the module has, and how it is wired (PSRAM_*).
pub const SYSTAG_PsramSize = SYSTAG_Dummy + 3;
pub const SYSTAG_PsramMode = SYSTAG_Dummy + 4;
/// Where the machine's console is (CONSOLE_*): what con-handler's AUX:
/// and the debug shell open.
pub const SYSTAG_Console = SYSTAG_Dummy + 5;
/// One part: `ti_Data` is its tag list. Given once per part.
pub const SYSTAG_Part = SYSTAG_Dummy + 6;
/// The screen the machine runs, in pixels: the panel's own size, or the
/// two exchanged for a panel mounted on its side. Left out where the
/// monitor says (a port whose board reads its EDID): the screen is then
/// the board's default mode.
pub const SYSTAG_ScreenWidth = SYSTAG_Dummy + 7;
pub const SYSTAG_ScreenHeight = SYSTAG_Dummy + 8;
/// Where the flash disk starts on the chip, in bytes: flash.device's unit
/// 0 runs from here to the end of the flash. A whole 64 KiB page, above
/// the kernel image; the build sets it (`-Ddisk-offset`).
pub const SYSTAG_DiskOffset = SYSTAG_Dummy + 9;
/// How many pixels an inch of the screen holds, across and down alike: a
/// font asked for in points is this many rows per 72 of them. Absent,
/// 72, and a point is a pixel.
pub const SYSTAG_ScreenDPI = SYSTAG_Dummy + 10;
/// Bytes of internal memory the system log keeps (`ReadLog`). Absent,
/// 16 KiB.
pub const SYSTAG_LogSize = SYSTAG_Dummy + 11;
/// 1: the log goes to the USB console from the boot on - for a board
/// whose raw port (UART0) reaches no host, so that the USB port is the
/// only way to read it. Absent, 0; `C:Log MIRROR` changes it.
pub const SYSTAG_LogMirror = SYSTAG_Dummy + 12;
/// How many cores the kernel runs tasks on: 1 or 2 on the ESP32s, up to 4
/// on a RISC-V 64 machine, which uses as many as its device tree has harts
/// for. 0 says every core the machine has, which is what a board whose
/// machines differ says - a PC names no number, since each one answers for
/// itself. Absent, 1. The build's `-Dcores` has the last word.
pub const SYSTAG_Cores = SYSTAG_Dummy + 13;
/// The PSRAM's bus clock in MHz: as fast as the board's wiring holds it
/// without errors. The ESP32-P4 runs it at 200 or 80; absent, 80.
pub const SYSTAG_PsramSpeed = SYSTAG_Dummy + 14;
/// The millivolts the board wants from the chip's fourth adjustable LDO
/// (VO4) from the start, before any driver uses a pin: a board that runs
/// a bank of I/O pins or their pull-ups from it. The ESP32-P4 only;
/// absent, 0, and the channel is left as the ROM left it.
pub const SYSTAG_Ldo4Voltage = SYSTAG_Dummy + 15;
/// The machine's RAM, where it starts and how many bytes: a machine under
/// SBI or PSCI firmware, whose device tree says more where it has more
/// than one block. The firmware's own part at its start is left out by
/// the kernel, which links above it.
pub const SYSTAG_RamBase = SYSTAG_Dummy + 16;
pub const SYSTAG_RamSize = SYSTAG_Dummy + 17;
/// The rate of RISC-V's `time` counter, in Hz: what the SBI timer counts
/// in. A whole number of MHz. On AArch64 the generic timer's, which the
/// kernel reads from CNTFRQ_EL0 and checks against this.
pub const SYSTAG_Timebase = SYSTAG_Dummy + 18;
/// The console UART, a 16550 (a PL011 on AArch64), as the machine has
/// it: its address; its registers' spacing, as a shift (register n at
/// base + n << shift); 1 when its registers want 32-bit accesses; the
/// clock its divisor divides, in Hz; and its interrupt source on the PLIC
/// (its interrupt ID on the GIC).
pub const SYSTAG_ConsoleBase = SYSTAG_Dummy + 19;
pub const SYSTAG_ConsoleShift = SYSTAG_Dummy + 20;
pub const SYSTAG_ConsoleWide = SYSTAG_Dummy + 21;
pub const SYSTAG_ConsoleClock = SYSTAG_Dummy + 22;
pub const SYSTAG_ConsoleIrq = SYSTAG_Dummy + 23;
/// Which PLIC context is supervisor mode of hart n: first + stride * n.
pub const SYSTAG_PlicFirst = SYSTAG_Dummy + 24;
pub const SYSTAG_PlicStride = SYSTAG_Dummy + 25;
/// The L2 cache controller's Flush64 register (SiFive's ccache), on a
/// machine whose devices do not see the cores' caches: what exec writes
/// a line's address to, to have it written back to RAM and dropped.
/// Absent, the devices see the caches - QEMU's virt - and DMA wants
/// nothing written back.
pub const SYSTAG_CacheFlush = SYSTAG_Dummy + 26;
/// 1: the machine's RAM is one kind - every region is internal and
/// external memory at once, as on a machine under SBI firmware - so there
/// is one figure of free memory to show, not two. Absent, 0: internal
/// memory and PSRAM apart, as on the ESP32s.
pub const SYSTAG_UnifiedMemory = SYSTAG_Dummy + 27;
/// The generic interrupt controller of an AArch64 machine (a GICv2):
/// where its distributor and its CPU interface are.
pub const SYSTAG_GicDist = SYSTAG_Dummy + 28;
pub const SYSTAG_GicCpu = SYSTAG_Dummy + 29;
/// Where the devices' DMA stops reaching: one past the highest address
/// a descriptor may name, on a machine whose RAM goes beyond it. Absent,
/// 4 GiB.
pub const SYSTAG_DmaLimit = SYSTAG_Dummy + 30;
/// One past RAM's last byte at most, on a machine whose RAM the device
/// tree describes: the window the kernel's boot maps as normal memory
/// from SYSTAG_RamBase, before it has read the tree. Absent,
/// SYSTAG_RamBase + SYSTAG_RamSize.
pub const SYSTAG_RamEnd = SYSTAG_Dummy + 31;
/// The cores' clock the board wants, in MHz: a speed its chip has an
/// operating point for, which the kernel sets as it starts - before
/// anything else runs - with the supply the point wants, through the
/// board's own code. The JH7110: 1000, as its firmware leaves it, or
/// 1500. The BCM2712: up to 2400, which its firmware sets with the supply
/// when the kernel asks, as far as config.txt's arm_freq lets it. Absent,
/// 0: the clock is left as the firmware left it.
pub const SYSTAG_CpuSpeed = SYSTAG_Dummy + 32;
/// 1: the machine's devices see the cores' data caches - QEMU's virt,
/// whose devices read and write the machine's RAM through the host's
/// caches - so what a DMA engine or a display reads is what a core wrote,
/// with nothing written back first, and what it writes a core reads.
/// Absent, 0: they go past the caches, and a range a device reads or
/// writes is written back or dropped (CacheClearE, CachePreDMA,
/// CachePostDMA). Read on an AArch64 machine; a RISC-V one names its
/// cache controller instead (SYSTAG_CacheFlush).
pub const SYSTAG_DmaCoherent = SYSTAG_Dummy + 33;
/// How many sources the PLIC has after source 0, as its device tree node
/// says (`riscv,ndev`): QEMU's virt 95, the JH7110 136. Only those are
/// set up and taken. Absent, the most any machine here has.
pub const SYSTAG_PlicSources = SYSTAG_Dummy + 34;
/// How many partitions the machine's firmware can be told to start from:
/// 2 where it has a pair and can be sent to the other one for one start
/// (the Compute Module 5, whose bootloader reads `autoboot.txt` and takes
/// a tryboot flag), 1 or absent where it reads one partition. An install
/// makes that many boot partitions, so that a kernel can be replaced with
/// a way back to the one that worked.
pub const SYSTAG_BootSlots = SYSTAG_Dummy + 35;
/// Where the firmware started this system from: a `*const BootStart`,
/// filled in by the kernel from what the firmware says before anything
/// runs (the Pi's bootloader: the device tree's `/chosen/bootloader`).
/// Absent where the firmware says nothing of it.
pub const SYSTAG_BootStart = SYSTAG_Dummy + 36;

/// What SYSTAG_BootStart points at.
pub const BootStart = extern struct {
    /// The partition the firmware read this system's kernel from,
    /// numbered from 1 as in the disk's table and in `autoboot.txt`; 0
    /// where it did not say.
    partition: u32 = 0,
    /// 1 where that start was a try: the firmware was reset with its
    /// flag for one start on the other partition set (`C:Reboot
    /// TRYBOOT`).
    tried: u32 = 0,
    /// The identifier that partition has in its disk's table, the
    /// sixteen bytes as they stand there, where the firmware named it so
    /// (a UEFI firmware's path to the loader); all zeroes where it did
    /// not. The system is started from the disk that holds a partition
    /// with this identifier (expansion.library's `NoteBootDrive`).
    guid: [16]u8 = @splat(0),
};

/// The machine as its firmware names it: a `*const Machine`, filled in by
/// the kernel from the firmware's own tables before anything runs (a
/// PC's SMBIOS). Absent where the firmware names nothing, and the
/// board's name (SYSTAG_Name) is then what there is - which on a board
/// whose image runs on one kind of machine is the machine.
pub const SYSTAG_Machine = SYSTAG_Dummy + 37;

/// The most a `Machine`'s text holds, its NUL included.
pub const MACHINE_TEXT = 64;

/// What SYSTAG_Machine points at. Each text is a C string as the firmware
/// gives it, cut to fit, and empty where the firmware says nothing or
/// leaves only a placeholder ("To Be Filled By O.E.M.", "Default
/// string"); a number is 0 where it says nothing.
pub const Machine = extern struct {
    /// The bytes of the memory modules fitted, together. First, where a
    /// 64-bit field is on an 8-byte place on every chip.
    memory_bytes: u64 align(4) = 0,
    /// Who made the machine, what it is called and its version, as the
    /// maker gives them ("GMKtec", "NucBox K6").
    maker: [MACHINE_TEXT]u8 = @splat(0),
    model: [MACHINE_TEXT]u8 = @splat(0),
    version: [MACHINE_TEXT]u8 = @splat(0),
    /// The board in it, where the firmware names it apart.
    board_maker: [MACHINE_TEXT]u8 = @splat(0),
    board_model: [MACHINE_TEXT]u8 = @splat(0),
    /// The firmware: whose it is and its version.
    firmware_vendor: [MACHINE_TEXT]u8 = @splat(0),
    firmware_version: [MACHINE_TEXT]u8 = @splat(0),
    /// The day the firmware gives itself: its year, month (1 to 12) and
    /// day (1 to 31), all 0 where it gives none that reads.
    firmware_year: u16 = 0,
    firmware_month: u8 = 0,
    firmware_day: u8 = 0,
    /// What kind of machine its case says it is (MACHINE_*).
    kind: u32 = MACHINE_UNKNOWN,
    /// How many memory modules are fitted, and their speed in millions
    /// of transfers a second (the first that says, as it is set up).
    memory_modules: u32 = 0,
    memory_speed: u32 = 0,
    /// The modules' kind ("DDR5", "LPDDR5"), empty where it is not one
    /// of these.
    memory_kind: [16]u8 = @splat(0),
};

/// A `Machine`'s kinds: a desktop, a laptop or one that folds, a small
/// box (a mini PC or a stick), an all-in-one with its screen, a tablet
/// or one held in the hand, a server, and a machine built into
/// something else.
pub const MACHINE_UNKNOWN: u32 = 0;
pub const MACHINE_DESKTOP: u32 = 1;
pub const MACHINE_LAPTOP: u32 = 2;
pub const MACHINE_MINI: u32 = 3;
pub const MACHINE_ALL_IN_ONE: u32 = 4;
pub const MACHINE_TABLET: u32 = 5;
pub const MACHINE_SERVER: u32 = 6;
pub const MACHINE_EMBEDDED: u32 = 7;

pub const PSRAM_NONE: usize = 0;
pub const PSRAM_QUAD: usize = 1;
pub const PSRAM_OCTAL: usize = 2;

/// UART0, which the boot ROM talks on too.
pub const CONSOLE_UART0: usize = 0;
/// The chip's own USB port, as a serial line (usbserial.device).
pub const CONSOLE_USBJTAG: usize = 1;

// --- a part --------------------------------------------------------------------

pub const PART_Dummy = TAG_USER + 0x50100;

/// What the part is for (PARTKIND_*).
pub const PART_Kind = PART_Dummy + 1;
/// Which chip it is (CHIP_*), and its name as a C string.
pub const PART_Chip = PART_Dummy + 2;
pub const PART_ChipName = PART_Dummy + 3;
/// How it is reached (BUS_*), which unit of that bus, and at which
/// address on it.
pub const PART_Bus = PART_Dummy + 4;
pub const PART_BusUnit = PART_Dummy + 5;
pub const PART_Address = PART_Dummy + 6;
/// How far it is turned against the screen, in degrees (a touch panel
/// mounted on its side).
pub const PART_Turn = PART_Dummy + 7;
/// Non-zero: a stereo output whose speakers take the I2S frame the other
/// way round - its first half, the one I2S calls left, plays on the right
/// speaker and its second on the left.
pub const PART_SidesSwapped = PART_Dummy + 8;
/// A USB socket's roles (USBROLE_* or'd): what the board's wiring lets
/// its controller be on it.
pub const PART_UsbRoles = PART_Dummy + 9;
/// The fastest a USB socket is wired for (USBSPEED_*).
pub const PART_UsbSpeed = PART_Dummy + 10;
/// Where the 5 V a USB host gives what is plugged in comes from
/// (USBVBUS_*). Absent, USBVBUS_NONE.
pub const PART_UsbVbus = PART_Dummy + 11;
/// What the board calls the part, for a person choosing it: a string,
/// "header UART2", "USB-C UART1". ObtainDeviceUnits gives it as the
/// label of the unit the part is.
pub const PART_Label = PART_Dummy + 12;
/// The interrupt the part raises, as exec numbers it (sdk.hardware.intbits),
/// on a machine whose interrupt controller the board wires: a PLIC source.
/// A chip that numbers a part's interrupt once for every board needs none.
pub const PART_Irq = PART_Dummy + 13;
/// A PCI host bridge's configuration space (ECAM: a function's 4 KiB at
/// bus << 20 | device << 15 | function << 12), and the windows the
/// processor reaches its buses' memory through: one below 4 GiB on the
/// bus, and one for prefetchable memory, which may be above. A window's
/// size 0: none. Where a window is at another address on the bus than
/// for the processor, PART_PciMemBus and PART_PciPrefBus say where;
/// absent, it is at the same.
pub const PART_PciConfig = PART_Dummy + 14;
pub const PART_PciMem = PART_Dummy + 15;
pub const PART_PciMemSize = PART_Dummy + 16;
pub const PART_PciPref = PART_Dummy + 17;
pub const PART_PciPrefSize = PART_Dummy + 18;
/// Where the station address the board gives a network port is: six
/// bytes, all zero while there is none. The VisionFive 2's are in its
/// EEPROM, which U-Boot writes into the device tree it passes, and the
/// Raspberry Pi's firmware writes the CM5's radio's into the tree it
/// passes; the kernel copies them from there into the bytes before
/// anything runs.
pub const PART_StationAddress = PART_Dummy + 19;
/// The delays a PHY adds on RGMII, in picoseconds: to the receive clock
/// against its data, and to the send clock. A board whose traces delay
/// the clocks themselves says 0.
pub const PART_RxDelay = PART_Dummy + 20;
pub const PART_TxDelay = PART_Dummy + 21;
/// The link speeds a PHY sends its RGMII clock inverted at (LINKSPEED_*
/// or'd): what the board's wiring needs at each.
pub const PART_TxClockInverted = PART_Dummy + 22;
/// How hard a PHY drives the RGMII clock and data lines it sends the MAC,
/// in microamperes.
pub const PART_RxClockDrive = PART_Dummy + 23;
pub const PART_RxDataDrive = PART_Dummy + 24;
/// A PCI host bridge's window onto its buses' I/O space: where the
/// processor reaches it, its size (0: none), and the first port it is
/// on the bus - absent, port 0.
pub const PART_PciIo = PART_Dummy + 25;
pub const PART_PciIoSize = PART_Dummy + 26;
pub const PART_PciIoBus = PART_Dummy + 27;
/// Where a PCI host bridge's windows (PART_PciMem, PART_PciPref) are on
/// the bus, where that is not where the processor reaches them.
pub const PART_PciMemBus = PART_Dummy + 28;
pub const PART_PciPrefBus = PART_Dummy + 29;
/// A row of like register windows the part is behind one of, not known
/// which until they are looked at - QEMU's virtio-mmio transports:
/// PART_Address the first, PART_Windows how many, PART_WindowSize how
/// far apart.
pub const PART_Windows = PART_Dummy + 30;
pub const PART_WindowSize = PART_Dummy + 31;

// Its lines, each a BoardPin. Which ones a part has depends on its kind.
pub const PART_PinClock = PART_Dummy + 0x20;
pub const PART_PinCommand = PART_Dummy + 0x21;
pub const PART_PinData0 = PART_Dummy + 0x22;
pub const PART_PinData1 = PART_Dummy + 0x23;
pub const PART_PinData2 = PART_Dummy + 0x24;
pub const PART_PinData3 = PART_Dummy + 0x25;
pub const PART_PinDetect = PART_Dummy + 0x26;
pub const PART_PinWriteProtect = PART_Dummy + 0x27;
pub const PART_PinInt = PART_Dummy + 0x28;
pub const PART_PinReset = PART_Dummy + 0x29;
pub const PART_PinSCL = PART_Dummy + 0x2A;
pub const PART_PinSDA = PART_Dummy + 0x2B;
pub const PART_PinMCLK = PART_Dummy + 0x2C;
pub const PART_PinBCLK = PART_Dummy + 0x2D;
pub const PART_PinWS = PART_Dummy + 0x2E;
pub const PART_PinDataOut = PART_Dummy + 0x2F;
pub const PART_PinDataIn = PART_Dummy + 0x30;
/// A line that switches the part on: an amplifier's shutdown, a
/// transceiver's select.
pub const PART_PinEnable = PART_Dummy + 0x31;
/// The one line of a part that has only one: an LED's data, a battery's
/// sense, a fan's speed.
pub const PART_Pin = PART_Dummy + 0x32;
/// A panel's backlight, and the chip select of a part on a shared bus.
pub const PART_PinBacklight = PART_Dummy + 0x33;
pub const PART_PinSelect = PART_Dummy + 0x34;
/// The line that switches a part's supply on.
pub const PART_PinPower = PART_Dummy + 0x35;
/// The line that gives a part pads it shares with another: asserted, the
/// pads are this part's; not asserted, the other's.
pub const PART_PinSwitch = PART_Dummy + 0x36;
/// An Ethernet PHY's RMII lines: two data lines and an enable from the
/// chip, two data lines and carrier sense / data valid to it, and the
/// 50 MHz reference clock both sides run on, which comes in from the
/// PHY. Then the management bus the PHY's registers are read over: its
/// clock and its data line.
pub const PART_PinTxd0 = PART_Dummy + 0x37;
pub const PART_PinTxd1 = PART_Dummy + 0x38;
pub const PART_PinTxEnable = PART_Dummy + 0x39;
pub const PART_PinRxd0 = PART_Dummy + 0x3A;
pub const PART_PinRxd1 = PART_Dummy + 0x3B;
pub const PART_PinCrsDv = PART_Dummy + 0x3C;
pub const PART_PinRefClock = PART_Dummy + 0x3D;
pub const PART_PinMDC = PART_Dummy + 0x3E;
pub const PART_PinMDIO = PART_Dummy + 0x3F;
/// A battery's lines beside its sense (PART_Pin): asserted while
/// external power is there, and while the charger charges.
pub const PART_PinExternal = PART_Dummy + 0x40;
pub const PART_PinCharging = PART_Dummy + 0x41;
/// What a sensed voltage is multiplied by to give the one it was
/// divided down from, in thousandths: 2000 behind a divider that
/// halves it, 3000 behind one that leaves a third.
pub const PART_SenseScale = PART_Dummy + 0x42;
/// A stereo output's two lines, each a side of its own: a PWM DAC's
/// pulses, which the board filters into its jack.
pub const PART_PinLeft = PART_Dummy + 0x43;
pub const PART_PinRight = PART_Dummy + 0x44;
/// A radio's antenna switch: the line that, asserted, gives it the
/// board's own antenna, and the line that gives it the one on the
/// connector. The board leaves one asserted and the other not.
pub const PART_PinAntenna = PART_Dummy + 0x45;
pub const PART_PinAntennaExternal = PART_Dummy + 0x46;
/// Where the power manager a part's reset is in lies (BUS_MEMORY): its
/// registers, where they are not the part's own.
pub const PART_PowerManager = PART_Dummy + 0x47;
/// Where a clock keeps the century, where it keeps it apart from the
/// year: the index of that register among the clock's own. Absent where
/// the clock holds no such register, and the two digits of its year are
/// then all it says.
pub const PART_Century = PART_Dummy + 0x48;
/// A PCI host bridge whose functions the firmware has already placed and
/// whose windows are therefore nobody's to name: every BAR stays where
/// the firmware put it. This is what a machine started by UEFI firmware
/// is - its screen is already being read from the address the firmware
/// gave it, and its windows, its lines and what it hands over are in its
/// tables, which a description of the same bridge brings once they are
/// read (PART_PciRoutes, PART_PciGrant).
pub const PART_PciPlaced = PART_Dummy + 0x49;
/// Where a PCI function's messages go on the bus, what the first of this
/// bridge's vectors must carry to be told from the others, which
/// interrupt source that first vector arrives on, and how many vectors
/// there are. A bridge that takes no messages says none of it.
///
/// A machine whose messages reach the cores' interrupt controllers
/// directly - every x86-64 machine - gives each vector a source of its
/// own, from PART_PciMsiSource up, and what a vector carries is the
/// number its source's interrupt comes in on. One whose bridge gathers
/// them raises one interrupt for all of them and tells them apart by what
/// they carry.
pub const PART_PciMsiAddress = PART_Dummy + 0x4A;
pub const PART_PciMsiData = PART_Dummy + 0x4B;
pub const PART_PciMsiSource = PART_Dummy + 0x4C;
pub const PART_PciMsiCount = PART_Dummy + 0x4D;
/// The machine's power management, where it is reached through two
/// register blocks: PART_Address is the first block, in which what has
/// happened is reported and what may be reported is set, and these are
/// the rest of it - a second such block on a machine that has two, the
/// control block of each, and how many bytes a whole event block is, both
/// its halves together. Absent means the machine has none of it.
pub const PART_PowerEvent2 = PART_Dummy + 0x4E;
pub const PART_PowerControl = PART_Dummy + 0x4F;
pub const PART_PowerControl2 = PART_Dummy + 0x50;
pub const PART_PowerEventBytes = PART_Dummy + 0x51;
/// Where a machine that has not been put into the mode its power
/// management works in is told to enter it, and what is written there.
/// Absent on a machine that is in it already, which is one the firmware
/// put there.
pub const PART_PowerMode = PART_Dummy + 0x52;
pub const PART_PowerModeValue = PART_Dummy + 0x53;
/// Whether the power button is one of this hardware's own features, and
/// so is reported in the event block above. A machine whose button is
/// described some other way says nothing here, and nothing reads that
/// description.
pub const PART_PowerButton = PART_Dummy + 0x54;
/// Where a part takes its data, where that is not among the registers
/// PART_Address names: a FIFO a DMA channel feeds, in another block.
pub const PART_DataAddress = PART_Dummy + 0x55;
/// The request line by which a part asks a DMA controller for its data:
/// the line's number at that controller.
pub const PART_DmaRequest = PART_Dummy + 0x56;
/// A part made of several blocks of registers: a pointer to a table of
/// where the ones beside PART_Address are. The table's shape is the
/// chip's own (`sdk.hardware.bcm2712.HdmiPort` for CHIP_BCM2712_HVS,
/// `sdk.hardware.bcm2711.HdmiPort` for CHIP_BCM2711_HVS).
pub const PART_Blocks = PART_Dummy + 0x57;

/// Memory the part shares with another master that reaches it past the
/// cores' caches - the VideoCore's message queue: a `*SharedMemory`, in
/// which the board says how much and below where, and the kernel where
/// it kept it. The kernel keeps it from exec when it starts and maps it
/// without caches, so that both sides' writes reach the other as they
/// are made. On the AArch64 machines.
pub const PART_SharedMemory = PART_Dummy + 0x58;
/// A UART's flow control lines, beside PART_PinDataOut and
/// PART_PinDataIn, its data: RTS, which the chip holds asserted while it
/// can take more, and CTS, which tells it it may send.
pub const PART_PinRts = PART_Dummy + 0x59;
pub const PART_PinCts = PART_Dummy + 0x5A;
/// Where a clock's alarm keeps the day of the month it comes on, and the
/// month: the index of each register among the clock's own. Absent where
/// the clock has no such register, and its alarm then matches the time
/// of day alone - or the time and the day.
pub const PART_DayAlarm = PART_Dummy + 0x5B;
pub const PART_MonthAlarm = PART_Dummy + 0x5C;
/// How far a temperature sensor reads above what it measures, in
/// thousandths of a degree: taken off each of its readings. Absent where
/// it reads what it measures.
pub const PART_TempOffset = PART_Dummy + 0x5D;
/// A PCI host bridge's first bus: the one its own functions are on,
/// which its walk starts from. Its configuration space (PART_PciConfig)
/// is where bus 0's is all the same, as ECAM numbers the buses. Absent,
/// bus 0.
pub const PART_PciFirstBus = PART_Dummy + 0x5E;
/// What of PCI Express the system may set up itself behind a host bridge
/// whose firmware keeps the rest (PCIGRANT_* or'd): where a bit is not
/// set, the registers it names are the firmware's and stay as it left
/// them. Absent, all of it - a board whose firmware keeps nothing. 0 is
/// also where the firmware has not said yet: a description of the same
/// bridge that arrives later (AddBoardPart) may grant more.
pub const PART_PciGrant = PART_Dummy + 0x5F;
/// Where the INTx lines of a host bridge's functions go, where that is
/// written down rather than wired as the bridge's chip wires it:
/// PART_PciRoutes points at PART_PciRouteCount `PciRoute`s. A function's
/// line is the one the entry for its bus, its device and its line names;
/// a function without one has its line where the bridge above it has
/// it, moved on by the bridge's rotation - and so on up to the host
/// bridge's bus. A line no entry names goes where it went before.
pub const PART_PciRoutes = PART_Dummy + 0x60;
pub const PART_PciRouteCount = PART_Dummy + 0x61;
/// The PCI function a part is (PARTKIND_PCI_FUNCTION): `segment << 16 |
/// bus << 8 | device << 3 | function`, as a function's driver has it from
/// its PCIDevice.
pub const PART_PciAddress = PART_Dummy + 0x62;
/// The sockets a USB controller's root ports are brought out to:
/// PART_UsbSockets points at PART_UsbSocketCount `UsbSocket`s, one for
/// each port the board or the machine's firmware describes, which the
/// writer keeps for as long as the machine runs. In a board's own USB
/// part for its controller (PARTKIND_USB), or in a PCI function's part
/// for a controller on PCI (PARTKIND_PCI_FUNCTION). usb.library's
/// GetUSBSocket answers them for a device plugged in.
pub const PART_UsbSockets = PART_Dummy + 0x63;
pub const PART_UsbSocketCount = PART_Dummy + 0x64;

/// PART_PciGrant's bits. The capability structure: each PCI Express
/// function's own registers there that no other bit names, the largest
/// payload among them. The others: a slot's native hot plug, the power
/// management events a function sends, the errors it reports (AER),
/// the latencies it is told it may take (LTR), and the ports that stop
/// a link that failed (DPC).
pub const PCIGRANT_CAPABILITY: u32 = 1 << 0;
pub const PCIGRANT_HOTPLUG: u32 = 1 << 1;
pub const PCIGRANT_PME: u32 = 1 << 2;
pub const PCIGRANT_AER: u32 = 1 << 3;
pub const PCIGRANT_LTR: u32 = 1 << 4;
pub const PCIGRANT_DPC: u32 = 1 << 5;
pub const PCIGRANT_ALL: u32 = 0x3F;

/// One entry of PART_PciRoutes: where one INTx line of a device on a bus
/// goes, for each of its functions.
pub const PciRoute = extern struct {
    /// The bus, the device on it, and its line: 1 to 4, INTA to INTD.
    bus: u8,
    device: u8,
    pin: u8,
    /// The interrupt it goes to, as exec numbers its sources, and taken
    /// as the machine takes that source: on a PC, from 16 up, as a line
    /// a PCI function shares is - level-triggered, active low.
    interrupt: u32,
};

/// One entry of PART_UsbSockets: the socket one root port of a USB
/// controller is brought out to.
pub const UsbSocket = extern struct {
    /// The controller's own number for the port, from 1: the one its
    /// registers have it by - an xHCI's port register (PORTSC) number.
    port: u8 = 0,
    /// What plugs into it: USBSOCKET_*.
    kind: u8 = USBSOCKET_UNKNOWN,
    /// USBSOCKETF_*.
    flags: u8 = 0,
    /// The side of the machine's case it is on: USBSIDE_*.
    side: u8 = USBSIDE_UNKNOWN,
    /// The number the machine gives it among the sockets beside it, from
    /// 1; 0 for none.
    position: u8 = 0,
    pad: [3]u8 = .{ 0, 0, 0 },
};

// What plugs into a USB socket (UsbSocket.kind).
pub const USBSOCKET_UNKNOWN: u8 = 0;
/// USB-A, of USB 2.
pub const USBSOCKET_A: u8 = 1;
/// USB-A with USB 3's contacts.
pub const USBSOCKET_A3: u8 = 2;
pub const USBSOCKET_C: u8 = 3;
/// USB-B, of USB 2 or of USB 3.
pub const USBSOCKET_B: u8 = 4;
/// A mini or a micro socket.
pub const USBSOCKET_MICRO: u8 = 5;
/// No socket a person plugs into: the port is wired to something inside
/// the machine.
pub const USBSOCKET_INTERNAL: u8 = 6;

// UsbSocket.flags.
/// Something can be plugged into the port.
pub const USBSOCKETF_CONNECTABLE: u8 = 1 << 0;
/// It is on the case, where a person sees it.
pub const USBSOCKETF_VISIBLE: u8 = 1 << 1;

// The side of the case a socket is on (UsbSocket.side).
pub const USBSIDE_UNKNOWN: u8 = 0;
pub const USBSIDE_FRONT: u8 = 1;
pub const USBSIDE_BACK: u8 = 2;
pub const USBSIDE_LEFT: u8 = 3;
pub const USBSIDE_RIGHT: u8 = 4;
pub const USBSIDE_TOP: u8 = 5;
pub const USBSIDE_BOTTOM: u8 = 6;

/// What PART_SharedMemory points at.
pub const SharedMemory = extern struct {
    /// Where the kernel kept it, on a 2 MiB boundary; 0 where it could
    /// not.
    base: usize = 0,
    /// How many bytes the part asks for. The kernel keeps whole blocks
    /// of 2 MiB, the size it maps memory in.
    bytes: usize,
    /// The address it must end below: what the other master reaches (the
    /// VideoCore, the first GiB).
    below: usize,
};

/// A line's role, short, for a listing: "RESET", "SCL", "D0". Null for a
/// tag that is not a line.
pub fn lineName(tag: u32) ?[*:0]const u8 {
    return switch (tag) {
        PART_PinClock => "CLK",
        PART_PinCommand => "CMD",
        PART_PinData0 => "D0",
        PART_PinData1 => "D1",
        PART_PinData2 => "D2",
        PART_PinData3 => "D3",
        PART_PinDetect => "DETECT",
        PART_PinWriteProtect => "WP",
        PART_PinInt => "INT",
        PART_PinReset => "RESET",
        PART_PinSCL => "SCL",
        PART_PinSDA => "SDA",
        PART_PinMCLK => "MCLK",
        PART_PinBCLK => "BCLK",
        PART_PinWS => "WS",
        PART_PinDataOut => "DOUT",
        PART_PinDataIn => "DIN",
        PART_PinEnable => "EN",
        PART_Pin => "PIN",
        PART_PinBacklight => "BL",
        PART_PinSelect => "CS",
        PART_PinPower => "PWR",
        PART_PinSwitch => "SEL",
        PART_PinTxd0 => "TXD0",
        PART_PinTxd1 => "TXD1",
        PART_PinTxEnable => "TX_EN",
        PART_PinRxd0 => "RXD0",
        PART_PinRxd1 => "RXD1",
        PART_PinCrsDv => "CRS_DV",
        PART_PinRefClock => "REF_CLK",
        PART_PinMDC => "MDC",
        PART_PinMDIO => "MDIO",
        PART_PinExternal => "EXT",
        PART_PinCharging => "CHRG",
        PART_PinLeft => "LEFT",
        PART_PinRight => "RIGHT",
        PART_PinAntenna => "ANT",
        PART_PinAntennaExternal => "ANT_EXT",
        PART_PinRts => "RTS",
        PART_PinCts => "CTS",
        else => null,
    };
}

// What a part is for.
pub const PARTKIND_ANY: u32 = 0xFFFF_FFFF;
pub const PARTKIND_I2CBUS: u32 = 1;
pub const PARTKIND_SDSLOT: u32 = 2;
pub const PARTKIND_TOUCH: u32 = 3;
pub const PARTKIND_CODEC: u32 = 4;
pub const PARTKIND_AMPLIFIER: u32 = 5;
pub const PARTKIND_EXPANDER: u32 = 6;
pub const PARTKIND_PANEL: u32 = 7;
pub const PARTKIND_LED: u32 = 8;
pub const PARTKIND_BATTERY: u32 = 9;
pub const PARTKIND_KEYBOARD: u32 = 10;
/// A pointer that moves and has buttons: a mouse, or a window's pointer.
pub const PARTKIND_MOUSE: u32 = 11;
/// A network interface: a MAC, and the link behind it.
pub const PARTKIND_NET: u32 = 12;
/// A CAN bus transceiver and its connector.
pub const PARTKIND_CAN: u32 = 13;
/// An RS-485 transceiver and its connector.
pub const PARTKIND_RS485: u32 = 14;
/// A push button a program can read.
pub const PARTKIND_BUTTON: u32 = 15;
/// A connector that brings a pad out for whatever is plugged into it.
pub const PARTKIND_HEADER: u32 = 16;
/// A USB controller and the socket the board brings it out to: its
/// PART_BusUnit says which of the chip's controllers, PART_UsbRoles,
/// PART_UsbSpeed and PART_UsbVbus how the socket is wired, PART_PinReset
/// a hub on the board held in reset until the bus starts, and
/// PART_PinSwitch the line that gives the socket's pads to it.
pub const PARTKIND_USB: u32 = 17;
/// A UART a program may use: PART_BusUnit says which of the chip's UARTs
/// - serial.device's unit - and PART_Label where the board brings it
/// out. One the system keeps for itself, a console, is not listed.
pub const PARTKIND_UART: u32 = 18;
/// A clock that keeps the date: a chip on its own cell, which keeps it
/// while the board is off - PART_Bus and PART_BusUnit the I2C bus,
/// PART_Address the chip - or the chip's own RTC (BUS_MEMORY,
/// PART_Address its registers). battclock.resource keeps the date in it.
pub const PARTKIND_RTC: u32 = 19;
/// A random number generator in the chip, which sdk.hardware.rng reads:
/// PART_Address where its registers are (BUS_MEMORY).
pub const PARTKIND_RNG: u32 = 20;
/// A PCI or PCI Express host bridge, which pci.library brings up and
/// walks: PART_Chip which bridge, PART_PciConfig its configuration space,
/// PART_PciMem, PART_PciPref and PART_PciIo its windows (and where each
/// is on the bus, if not where the processor has it), PART_BusUnit which
/// of the chip's bridges it is, PART_Irq its interrupt -
/// the first of its INTA to INTD where they are sources of their own -
/// and PART_PinReset the line that holds what is plugged in in reset
/// (PERST#).
pub const PARTKIND_PCI: u32 = 21;
/// A DMA controller in the chip, whose channels dma.resource hands out:
/// PART_Chip which, PART_Address its registers (BUS_MEMORY), PART_Irq the
/// interrupt its channels share.
pub const PARTKIND_DMA: u32 = 22;
/// A temperature sensor, which thermal.resource reads: PART_Chip which,
/// PART_Address its registers (BUS_MEMORY), PART_Label what it measures
/// ("SoC"). The board's sensors are thermal.resource's units in the order
/// the board lists them.
pub const PARTKIND_THERMAL: u32 = 23;
/// A crypto engine in the chip, which crypto.library hands its work to:
/// PART_Chip which, PART_Address its registers (BUS_MEMORY), PART_Irq its
/// interrupt.
pub const PARTKIND_CRYPTO: u32 = 24;
/// A JPEG codec in the chip, which jpeg.resource decodes with: PART_Chip
/// which, PART_Address its registers (BUS_MEMORY), PART_Irq its
/// interrupt.
pub const PARTKIND_JPEG: u32 = 25;
/// A video decoder in the chip, which videodec.resource decodes with:
/// PART_Chip which, PART_Address its registers (BUS_MEMORY), PART_Irq its
/// interrupt.
pub const PARTKIND_VIDEODEC: u32 = 26;
/// A fan, which thermal.resource turns as fast as the board's first
/// sensor's temperature asks: PART_Chip what drives it, PART_Address
/// that chip's registers (BUS_MEMORY), PART_Pin the pin its speed goes
/// out on, PART_Label where it is ("fan").
pub const PARTKIND_FAN: u32 = 27;
/// A 3D core in the chip: PART_Chip which, PART_Address its registers
/// (BUS_MEMORY), PART_Irq its interrupt, PART_PowerManager where its reset
/// is.
pub const PARTKIND_GPU: u32 = 28;
/// The machine's power management - what turns it off and what says its
/// power button was pressed: PART_Chip which hardware it is,
/// PART_Address and the PART_Power* tags where its registers are, and
/// PART_Irq the line it raises. power.resource's.
pub const PARTKIND_POWER: u32 = 29;
/// The machine's firmware, where the system asks it things or reads what
/// it wrote down: one that runs beside the CPUs and answers through a
/// mailbox - the next start's flags, the cores' clocks, power to a block -
/// or one that left a description of the machine in memory (CHIP_ACPI).
/// PART_Chip which firmware, PART_Address its mailbox or its
/// description's root.
pub const PARTKIND_FIRMWARE: u32 = 30;
/// A Bluetooth controller on the board, spoken to in HCI over one of the
/// chip's UARTs: PART_Chip which controller, PART_Bus BUS_UART with
/// PART_Address the UART's registers and PART_Irq its interrupt,
/// PART_PinDataOut, PART_PinDataIn, PART_PinRts and PART_PinCts the
/// UART's lines, PART_PinPower the line that powers the controller, and
/// PART_StationAddress its address where the board's firmware gives it
/// one (six bytes, the least significant first, all 0 for none).
pub const PARTKIND_BLUETOOTH: u32 = 31;
/// The video BIOS images the machine's firmware keeps for its display
/// devices, which a device's driver reads its tables out of: PART_Chip
/// the form they are kept in, PART_Address where (BUS_MEMORY). The
/// memory they are in is the firmware's and stays as long as the
/// machine runs.
pub const PARTKIND_VIDEO_BIOS: u32 = 32;
/// A function on PCI that the machine's description says more of than
/// its configuration space does (BUS_PCI): PART_PciAddress which
/// function, PART_Chip what it is, and what is said of it in its other
/// tags - a USB controller's sockets (PART_UsbSockets). It is found by
/// that address.
pub const PARTKIND_PCI_FUNCTION: u32 = 33;

// Which chip. CHIP_NONE is a part that is no chip of its own: a bus, a
// slot, a pad.
pub const CHIP_ANY: u32 = 0xFFFF_FFFF;
pub const CHIP_NONE: u32 = 0;
pub const CHIP_GT911: u32 = 1;
pub const CHIP_ST7123: u32 = 2;
pub const CHIP_ES8311: u32 = 3;
pub const CHIP_CH422G: u32 = 4;
pub const CHIP_ST77922: u32 = 5;
pub const CHIP_WS2812: u32 = 6;
pub const CHIP_SC8002B: u32 = 7;
/// An RGB panel driven straight by LCD_CAM, with no controller to talk to.
pub const CHIP_RGB_PANEL: u32 = 8;
/// The emulator's virtual display, which gives its window's pointer and
/// keys as well: the display, the keyboard and the mouse parts of the
/// qemu board are all this one.
pub const CHIP_QEMU_DISPLAY: u32 = 9;
/// The emulator's OpenCores Ethernet MAC.
pub const CHIP_OPENETH: u32 = 10;
/// The chip's own 2.4 GHz radio, on a board whose module gives it an
/// antenna (esp32s3wifi.device).
pub const CHIP_ESP32S3_RADIO: u32 = 11;
pub const CHIP_TJA1051: u32 = 12;
pub const CHIP_SP3485: u32 = 13;
/// A battery charger, with the battery's voltage for a program to read.
pub const CHIP_CS8501: u32 = 14;
/// An Ethernet PHY, 10/100 Mbit/s (PARTKIND_NET on BUS_RMII; its
/// PART_Address is its address on the management bus).
pub const CHIP_IP101: u32 = 15;
/// Panel controllers on MIPI-DSI (PARTKIND_PANEL on BUS_MIPI_DSI).
pub const CHIP_ST7701: u32 = 16;
pub const CHIP_EK79007: u32 = 17;
/// A MIPI-DSI to HDMI bridge (PARTKIND_PANEL on BUS_MIPI_DSI): set up over
/// I2C (PART_BusUnit, PART_Address its main page), RGB888 on the link, a
/// monitor behind it.
pub const CHIP_LT8912B: u32 = 18;
/// A class-D amplifier that takes I2S itself (PARTKIND_AMPLIFIER on
/// BUS_I2S): bit clock, word clock and data, no master clock and nothing
/// to set up; PART_PinEnable switches it on.
pub const CHIP_NS4168: u32 = 19;
/// The chip's own Synopsys DWC2 USB OTG controller (PARTKIND_USB on
/// BUS_MEMORY): on the ESP32-S3 the full-speed one, unit 0; on the
/// ESP32-P4 the high-speed one, unit 0, and the full-speed one, unit 1.
pub const CHIP_DWC2: u32 = 20;
/// A one-cell lithium charger whose status reaches only its LED.
pub const CHIP_TP4054: u32 = 21;
/// NXP's PCF8563 clock (PARTKIND_RTC), at 0x51 on I2C; the BM8563 is the
/// same chip to a driver.
pub const CHIP_PCF8563: u32 = 22;
/// The JH7110's TRNG, in its security block (PARTKIND_RNG on
/// BUS_MEMORY), which the kernel starts.
pub const CHIP_JH7110_TRNG: u32 = 23;
/// QEMU's ramfb (PARTKIND_PANEL on BUS_MEMORY): a picture in RAM the
/// emulator shows, set up through its firmware configuration device, whose
/// registers PART_Address names.
pub const CHIP_QEMU_RAMFB: u32 = 24;
/// The JH7110's display controller and its HDMI transmitter
/// (PARTKIND_PANEL on BUS_MEMORY, PART_Address the controller): 1920x1080
/// at 60 Hz, as the board's firmware sets it up.
pub const CHIP_JH7110_DC8200: u32 = 25;
/// A PCI host bridge that is nothing but its configuration space and its
/// windows, as the firmware or the emulator set them up (PARTKIND_PCI on
/// BUS_MEMORY): QEMU's "pci-host-ecam-generic". A slot's INTA to INTD are
/// PART_Irq on, rotated by the slot's number.
pub const CHIP_PCI_ECAM: u32 = 26;
/// One of the JH7110's two PCI Express root ports, PLDA's XpressRICH
/// (PARTKIND_PCI on BUS_MEMORY): PART_BusUnit which one, PART_Address its
/// bridge's registers; its INTA to INTD are gathered on PART_Irq.
pub const CHIP_JH7110_PCIE: u32 = 27;
/// An xHCI USB host controller. Found on PCI (PARTKIND_USB on BUS_PCI):
/// PART_BusUnit says which - xhci.device's unit, the PCI functions
/// counted in the order pci.library has them, after the board's own
/// controllers. Or a board's own that is no PCI function and needs
/// nothing before its xHCI registers (PARTKIND_USB on BUS_MEMORY):
/// PART_Address its registers, PART_Irq its first interrupter's
/// interrupt, PART_BusUnit its xhci.device unit, as for CHIP_DWC3 - the
/// BCM2711's, which the Compute Module 4's firmware gives the USB 2.0
/// port with `otg_mode=1`.
pub const CHIP_XHCI: u32 = 28;
/// Motorcomm's YT8531, a 10/100/1000 Mbit/s Ethernet PHY (PARTKIND_NET on
/// BUS_RGMII): PART_BusUnit the MAC it is wired to, PART_Address its
/// address on that MAC's management bus.
pub const CHIP_YT8531: u32 = 29;
/// The JH7110's HDMI transmitter as the machine's sound (PARTKIND_CODEC on
/// BUS_MEMORY, PART_Address the transmitter): I2STX0's stream, which a
/// channel of the chip's DMA controller (CHIP_JH7110_DMAC) feeds, with the
/// board's 12.288 MHz oscillator as its master clock, in on PART_PinMCLK.
/// Only while the picture (CHIP_JH7110_DC8200) is up.
pub const CHIP_JH7110_HDMI: u32 = 30;
/// The JH7110's DMA controller, Synopsys's DesignWare AXI DMA with four
/// channels (PARTKIND_DMA on BUS_MEMORY), which dma.resource clocks and
/// hands out as its DWDMA channels.
pub const CHIP_JH7110_DMAC: u32 = 31;
/// The JH7110's own temperature sensor (PARTKIND_THERMAL on BUS_MEMORY),
/// beside its cores: one reading, 12 bits, which thermal.resource clocks
/// and turns into degrees.
pub const CHIP_JH7110_TEMP: u32 = 32;
/// QEMU's virtio GPU on a virtio-mmio transport (PARTKIND_PANEL on
/// BUS_MEMORY, the transports PART_Address, PART_Windows and
/// PART_WindowSize): a picture in RAM copied into the emulator's window a
/// rectangle at a time, and a pointer of its own.
pub const CHIP_VIRTIO_GPU: u32 = 33;
/// The JH7110's PWM-DAC as the machine's sound (PARTKIND_CODEC on
/// BUS_MEMORY, PART_Address the DAC): a stereo stream of 16-bit samples,
/// which a channel of the chip's DMA controller (CHIP_JH7110_DMAC) feeds,
/// turned into pulses on PART_PinLeft and PART_PinRight - the VisionFive
/// 2's audio jack.
pub const CHIP_JH7110_PWMDAC: u32 = 34;
/// The JH7110's own RTC (PARTKIND_RTC on BUS_MEMORY, PART_Address its
/// registers): the date in BCD from 2000 to 2099, counted from the
/// board's 32.768 kHz oscillator. A reset stops it and keeps the date; a
/// power cut loses it.
pub const CHIP_JH7110_RTC: u32 = 35;
/// The DMA controller in the JH7110's security block, ARM's PL080 with
/// eight channels (PARTKIND_DMA on BUS_MEMORY), which feeds the crypto
/// engine (CHIP_JH7110_CRYPTO) and which dma.resource hands out as its
/// PL080 channels.
pub const CHIP_JH7110_SDMA: u32 = 36;
/// The JH7110's crypto engine, in its security block (PARTKIND_CRYPTO on
/// BUS_MEMORY): AES with 128-, 192- and 256-bit keys in ECB, CBC, CTR,
/// CCM and GCM, SHA-2 and SM3 with HMAC, and a big-number unit, its data
/// moved by the block's DMA controller (CHIP_JH7110_SDMA).
pub const CHIP_JH7110_CRYPTO: u32 = 37;
/// The JH7110's JPEG codec, Chips&Media's CODAJ12 (PARTKIND_JPEG on
/// BUS_MEMORY): baseline files of 8-bit samples into YCbCr planes, in the
/// video decoder's power domain.
pub const CHIP_JH7110_JPU: u32 = 38;
/// The JH7110's video decoder, Chips&Media's WAVE511 (PARTKIND_VIDEODEC
/// on BUS_MEMORY): H.264 and H.265 into 4:2:0 frames, run by a firmware
/// the host loads, in the video decoder's power domain beside the JPU.
pub const CHIP_JH7110_VDEC: u32 = 39;
/// Synopsys's DesignWare USB 3 controller in host mode, an xHCI that is
/// no PCI function (PARTKIND_USB on BUS_MEMORY): PART_Address its
/// registers - the xHCI's, the controller's own at 0xC100 above - and
/// PART_Irq its first interrupter's interrupt; PART_BusUnit its
/// xhci.device unit, the board's controllers before the PCI functions.
/// The CM5's RP1 has two.
pub const CHIP_DWC3: u32 = 40;
/// One of the BCM2712's PCI Express root ports, Broadcom's STB bridge
/// (PARTKIND_PCI on BUS_MEMORY): PART_BusUnit which one - 1 the CM5 IO
/// board's M.2 slot; 2 is the RP1's, which the kernel keeps and no board
/// names - PART_Address and PART_PciConfig its bridge's registers, which
/// its configuration space is reached through. Its INTA is PART_Irq,
/// INTB to INTD the three interrupts after it.
pub const CHIP_BCM2712_PCIE: u32 = 41;
/// Infineon's (Cypress's, Broadcom's) CYW43455, an 802.11ac radio of one
/// stream at 2.4 and 5 GHz that runs a firmware of its own, on an SDIO
/// bus (PARTKIND_NET on BUS_SDIO): PART_Address the BCM2712's SD host it
/// is on (an SDHCI, its configuration registers 0x400 above), PART_Irq
/// that host's interrupt, PART_PinPower its WL_REG_ON on the BCM2712's
/// own GPIO block, PART_PinClock, PART_PinCommand and PART_PinData0 the
/// host's lines - the data's four in a row from it. Its Bluetooth is a
/// controller of its own on a UART (PARTKIND_BLUETOOTH on BUS_UART): on
/// the Raspberry Pi 4 Model B the BCM2711's mini UART, PART_PinPower its
/// BT_REG_ON on the firmware's expander.
pub const CHIP_CYW43455: u32 = 42;
/// The Raspberry Pi 5's and Compute Module 5's RTC (PARTKIND_RTC on
/// BUS_MEMORY, PART_Address the VideoCore's mailbox, as the board's
/// CHIP_RPI_FIRMWARE has it): a count of seconds
/// since 1970 in the board's power chip, which the VideoCore's firmware
/// reads and sets for the ARM through its mailbox. It counts while the
/// board has power, and through a power cut on a cell at the BAT
/// connector.
pub const CHIP_RPI_RTC: u32 = 43;
/// The BCM2712's display behind its first HDMI port (PARTKIND_PANEL on
/// BUS_MEMORY, PART_Address the hardware video scaler, PART_Irq pixel
/// valve 0's interrupt): the HVS, which reads the picture out of RAM,
/// pixel valve 0, and the HDMI0 controller with its PHY and DDC. Its
/// clocks are the VideoCore firmware's, asked through its mailbox.
pub const CHIP_BCM2712_HVS: u32 = 44;
/// The BCM2712's first HDMI port as the machine's sound (PARTKIND_CODEC
/// on BUS_MEMORY, PART_Address the 40-bit DMA channel that feeds it,
/// PART_Irq that channel's interrupt): IEC 958 subframes into the HDMI0
/// controller's MAI FIFO, sent as HDMI's audio packets. Only while the
/// picture (CHIP_BCM2712_HVS) goes out as HDMI.
pub const CHIP_BCM2712_HDMI_AUDIO: u32 = 45;
/// The BCM2712's own temperature sensor (PARTKIND_THERMAL on BUS_MEMORY,
/// PART_Address its AVS monitor): one reading, 10 bits, which
/// thermal.resource turns into degrees.
pub const CHIP_BCM2712_TEMP: u32 = 46;
/// A fan on one of the RP1's PWM channels (PARTKIND_FAN on BUS_MEMORY,
/// PART_Address the RP1's peripherals, PART_Pin the RP1's GPIO the
/// channel goes out on, a line its driver works itself): the channel
/// clocked from the RP1's crystal, and the fan's speed as the RP1 counts
/// it.
pub const CHIP_RP1_PWM: u32 = 47;
/// Broadcom's BCM54210PE, a 10/100/1000 Mbit/s Ethernet PHY (PARTKIND_NET
/// on BUS_RGMII): PART_Address its address on the MAC's management bus,
/// PART_RxDelay and PART_TxDelay non-zero for the delays it adds itself.
pub const CHIP_BCM54210: u32 = 48;
/// The BCM2712's V3D 7.1 (PARTKIND_GPU): PART_Address its hub's registers,
/// with the core's and its SMS's at their places from them, PART_Irq the
/// core's interrupt, with the hub's the next. Its clock is the VideoCore
/// firmware's, asked through the mailbox the RTC is read through.
pub const CHIP_BCM2712_V3D: u32 = 49;
/// The framebuffer a UEFI firmware has already lit (PARTKIND_PANEL on
/// BUS_MEMORY): PART_Address where the pixels are, RTGA_Width,
/// RTGA_Height, RTGA_Pitch and RTGA_PixelFormat as the firmware set them
/// up. It is no chip of its own - which chip lit it is not said and does
/// not matter - and there is nothing to drive: the picture is copied into
/// the one buffer it reads. A kernel whose firmware lit none writes no
/// such part.
pub const CHIP_UEFI_FB: u32 = 50;
/// The battery-backed clock an x86-64 machine has always had
/// (PARTKIND_RTC on BUS_PORT): PART_Address the first of its two ports,
/// PART_Century the index of the register that holds the century where
/// the firmware's tables name one, PART_DayAlarm and PART_MonthAlarm
/// those of its alarm's day and month where they name them. A cell keeps
/// it while the machine is off.
pub const CHIP_MC146818: u32 = 51;
/// The power management an x86-64 machine's chipset has (PARTKIND_POWER
/// on BUS_PORT): PART_Address its event block and PART_PowerControl its
/// control block, with PART_PowerEvent2 and PART_PowerControl2 the second
/// pair where the machine has one, PART_PowerEventBytes how long a block
/// is, PART_PowerMode where to ask for the mode it works in,
/// PART_PowerButton whether the power button is reported in the event
/// block, and PART_Irq the line it all comes in on. The firmware's tables
/// are where these are written down, and the kernel puts them here.
pub const CHIP_ACPI_PM: u32 = 52;
/// The firmware's table of video BIOS images (PARTKIND_VIDEO_BIOS),
/// signature VFCT: after the table's header, a header of its own whose
/// first image is at the offset it names, and each image behind a header
/// that says which PCI function it is for and how long it is.
pub const CHIP_ACPI_VFCT: u32 = 61;
/// The firmware's description tables (PARTKIND_FIRMWARE on BUS_MEMORY):
/// PART_Address the root the firmware pointed at (signature "RSD PTR "),
/// from which every table is found - the ones it lists, and the two the
/// fixed description points at. They are in the firmware's own memory,
/// which the system keeps and maps where it is, for as long as the
/// machine runs; `sdk.hardware.acpi` walks them.
pub const CHIP_ACPI: u32 = 62;
/// Broadcom's BCM54213PE, a 10/100/1000 Mbit/s Ethernet PHY (PARTKIND_NET
/// on BUS_RGMII), the Compute Module 4's, on the BCM2711's GENET:
/// PART_Address its address on the MAC's management bus, PART_RxDelay and
/// PART_TxDelay non-zero for the delays it adds itself.
pub const CHIP_BCM54213: u32 = 53;
/// The Raspberry Pi's VideoCore firmware (PARTKIND_FIRMWARE on
/// BUS_MEMORY, PART_Address its mailbox - the BCM2835's, whose property
/// channel the firmware answers on, `sdk/hardware/videocore.zig`): the
/// Compute Module 4's start4.elf and the Compute Module 5's. What a
/// program asks it for is how a start goes - the flag for one start from
/// the other boot partition (`SET_REBOOT_FLAGS`) - and the cores' and the
/// V3D's clocks.
pub const CHIP_RPI_FIRMWARE: u32 = 54;
/// The BCM2711's display behind its first HDMI port as the VideoCore
/// firmware lit it (PARTKIND_PANEL on BUS_MEMORY, PART_Address the
/// hardware video scaler, PART_BusUnit the scaler's channel the firmware
/// feeds the port from, PART_Blocks the port's other blocks
/// (`sdk.hardware.bcm2711.HdmiPort`), PART_Irq pixel valve 2's interrupt,
/// RTGA_Width and RTGA_Height the mode it lit): the mode, the pixel valve
/// and the port stay the firmware's, and the scaler reads the display
/// driver's planes - the picture, the overlay and the cursor - in place
/// of the firmware's one.
pub const CHIP_BCM2711_HVS: u32 = 55;
/// The BCM2711's first HDMI port as the machine's sound (PARTKIND_CODEC
/// on BUS_MEMORY, PART_Address the DMA channel that feeds it - one of the
/// chip's 40-bit DMA4 channels - PART_Irq that channel's interrupt,
/// PART_DataAddress the MAI's FIFO as the channel reaches it and
/// PART_DmaRequest the line it asks on): IEC
/// 958 subframes into the HDMI0 controller's MAI FIFO, sent as HDMI's
/// audio packets, in the mode the VideoCore firmware lit (CHIP_BCM2711_HVS
/// or CHIP_UEFI_FB on the same board). Only where the firmware lit it as
/// HDMI, to a monitor that takes sound.
pub const CHIP_BCM2711_HDMI_AUDIO: u32 = 56;
/// The BCM2711's H.265 decoder (PARTKIND_VIDEODEC on BUS_MEMORY,
/// PART_Address its registers, PART_Irq its interrupt): Main and Main 10
/// into frames of 128-byte columns, the parameter sets and slice headers
/// read by the host; its clock is the VideoCore firmware's, asked for
/// through the board's CHIP_RPI_FIRMWARE.
pub const CHIP_BCM2711_HEVC: u32 = 57;
/// The VideoCore's message queue, VCHIQ (PARTKIND_FIRMWARE on
/// BUS_MEMORY, PART_Address its doorbells, PART_Irq the VideoCore's
/// doorbell to the ARM, PART_SharedMemory its memory): memory shared with
/// the firmware, which runs the chip's H.264 and JPEG decoders and its
/// ISP as MMAL components; the kernel keeps the memory, and it is handed
/// to the firmware through the board's CHIP_RPI_FIRMWARE.
pub const CHIP_BCM2711_VCHIQ: u32 = 58;
/// Broadcom's RNG200 true random number generator (PARTKIND_RNG on
/// BUS_MEMORY, PART_Address its registers): noise sampled into a FIFO of
/// 32-bit words, which the kernel starts where the firmware has not.
/// The BCM2711's at 0xFE10_4000 and the BCM2712's at 0x10_7D20_8000 are
/// the same block (the device tree's `brcm,bcm2711-rng200`).
pub const CHIP_BCM2711_RNG200: u32 = 59;
/// The BCM2711's PCI Express root port, Broadcom's STB bridge in the
/// generation before the BCM2712's (PARTKIND_PCI on BUS_MEMORY):
/// PART_Address and PART_PciConfig its bridge's registers, which its
/// configuration space is reached through. Its INTA is PART_Irq, INTB to
/// INTD the three interrupts after it. On the Raspberry Pi 4 Model B the
/// VL805 behind it is the USB-A sockets.
pub const CHIP_BCM2711_PCIE: u32 = 60;
/// The temperature AMD's processors since the family 17h - and Hygon's of
/// the family 18h - report of themselves (PARTKIND_THERMAL on
/// BUS_MEMORY): PART_Address the configuration space of the processor's
/// root complex (bus 0, device 0, function 0), through which the
/// register is reached on the processor's own network; PART_TempOffset
/// where the processor reads above its die. The processor names its
/// family, and the kernel puts it here.
pub const CHIP_AMD_TCTL: u32 = 63;

// How a part is reached.
pub const BUS_NONE: u32 = 0;
pub const BUS_I2C: u32 = 1;
pub const BUS_SPI: u32 = 2;
pub const BUS_I2S: u32 = 3;
pub const BUS_SDIO: u32 = 4;
pub const BUS_RMT: u32 = 5;
pub const BUS_ADC: u32 = 6;
/// LCD_CAM's parallel bus.
pub const BUS_LCD: u32 = 7;
/// Memory-mapped: the emulator's devices.
pub const BUS_MEMORY: u32 = 8;
/// A UART of the chip.
pub const BUS_UART: u32 = 9;
/// The chip's CAN controller (TWAI).
pub const BUS_TWAI: u32 = 10;
/// The chip's Ethernet MAC, to a PHY over RMII.
pub const BUS_RMII: u32 = 11;
/// The chip's MIPI-DSI host, to a panel or a bridge.
pub const BUS_MIPI_DSI: u32 = 12;
/// A function on PCI, reached through pci.library.
pub const BUS_PCI: u32 = 13;
/// One of the chip's Ethernet MACs, to a PHY over RGMII: PART_BusUnit
/// which MAC.
pub const BUS_RGMII: u32 = 14;
/// The I/O port space, a second set of addresses reached with their own
/// instructions, which only the x86 machines have: PART_Address is a
/// port there and not an address in memory.
pub const BUS_PORT: u32 = 15;

// A network link's speeds (PART_TxClockInverted).
pub const LINKSPEED_10: u32 = 1 << 0;
pub const LINKSPEED_100: u32 = 1 << 1;
pub const LINKSPEED_1000: u32 = 1 << 2;

// A USB socket's roles (PART_UsbRoles).
/// The controller may be the host: it gives the bus its frames, and
/// keyboards, sticks and hubs are plugged in.
pub const USBROLE_HOST: u32 = 1 << 0;
/// The controller may be a device another host drives.
pub const USBROLE_DEVICE: u32 = 1 << 1;

// How fast a USB socket is wired (PART_UsbSpeed).
pub const USBSPEED_LOW: u32 = 0;
pub const USBSPEED_FULL: u32 = 1;
pub const USBSPEED_HIGH: u32 = 2;

// Where a USB host's 5 V comes from (PART_UsbVbus).
/// The board gives none: what is plugged in needs a supply of its own,
/// a powered hub or an adapter that feeds 5 V in.
pub const USBVBUS_NONE: u32 = 0;
/// The board gives it whenever it runs; a hub on the board may switch
/// each of its sockets itself.
pub const USBVBUS_ALWAYS: u32 = 1;
/// The board switches it with the part's PART_PinPower.
pub const USBVBUS_PIN: u32 = 2;
