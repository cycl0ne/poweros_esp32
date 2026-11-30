// SPDX-License-Identifier: MIT
//! acpi.resource: the firmware's description of the machine in its own
//! bytecode - the namespace its DSDT and SSDTs build, with the machine's
//! devices and what the firmware says about each - read at cold start.
//!
//! The namespace is a tree of names of four characters: `\` is its root,
//! `\_SB` the scope of the devices on the system bus, `\_SB.PCI0` one of
//! them and `\_SB.PCI0._HID` what that one is. Until StartAcpi it holds
//! the names it starts with alone: StartAcpi loads the firmware's tables
//! into it and starts what the firmware runs on the machine, and
//! IsAcpiStarted says whether that has been done. FindAcpiNode
//! finds a name by its path and GetAcpiPath says a name's path;
//! NextAcpiDevice goes through the devices there are, all of them or
//! those of one identity. EvaluateAcpi reads what a name holds or runs
//! its method, into an AcpiValue, which FormatAcpiValue writes as text.
//! GetAcpiTableRoot says where the firmware's tables are, for a program
//! to read them by (sdk.hardware.acpi). GetAcpiResources reads what a device
//! uses - its `_CRS`, a template of descriptors - into AcpiResource
//! entries: ranges of memory, ports and bus numbers, interrupts, DMA
//! channels, registers, GPIO and serial bus connections, pins and clocks.
//! AddAcpiNotify asks to be told when the firmware's code notifies a
//! device, and NextAcpiNotify takes what it said; GetAcpiEvents lists the
//! machine's events the firmware's methods run on.
//!
//! The resource is the firmware's run-time half and nothing more. What
//! the namespace says about the machine's hardware reaches the rest of
//! the system as board parts (expansion.library), and what the firmware
//! does for the machine is done behind the system's own services
//! (power.resource, thermal.resource, platform.resource): a driver finds
//! its hardware there, never here.
//!
//! Get its base with OpenResource(ACPINAME); its functions are in
//! sdk/interface/acpi.zig.

/// The resource's name, for OpenResource.
pub const ACPINAME = "acpi.resource";

/// A name in the namespace (FindAcpiNode, NextAcpiDevice): the
/// resource's, good for as long as the system runs.
pub const AcpiNode = opaque {};

pub const AcpiBase = @import("../interface/acpi.zig").AcpiBase;

// --- a device's resources (GetAcpiResources) ---------------------------------------

/// What GetAcpiResources answers: the resources of one template, `count`
/// of them at `items` in the template's order, in one block of the
/// resource's memory with the arrays and names they point at.
/// FreeAcpiResources gives the block back.
pub const AcpiResources = extern struct {
    items: [*]const AcpiResource,
    count: u32,
    /// The block's bytes, the arrays and names included.
    size: u32,
};

/// One resource of a template: what it is (`kind`, ACPI_RES_*), what holds
/// for it (`flags`, ACPI_RESF_*), and in `data` the member its kind names.
/// The numbers are whole, as wide as the field that holds them, whatever
/// width the template wrote them in.
pub const AcpiResource = extern struct {
    /// The fields of the resource's kind. First, where its 64-bit fields
    /// are on 8-byte places on every chip.
    data: AcpiResourceData = .{ .range = .{} },
    /// ACPI_RES_*.
    kind: u8,
    /// The descriptor it was read from: its first byte - the item's name,
    /// with a small item's length (0x47 an I/O port range, 0x22 an
    /// interrupt without flags, 0x86 a fixed 32-bit memory range).
    descriptor: u8,
    /// The descriptor's own revision where it has one; 0 where it has none.
    revision: u8 = 0,
    /// The number `source` gives the resource among its own, where the
    /// template names a `source`.
    source_index: u8 = 0,
    /// ACPI_RESF_*.
    flags: u32 = 0,
    /// The device the resource comes from or goes through, as the
    /// template names it - the GPIO, serial bus, pin or clock controller,
    /// an interrupt controller other than the system's, a bridge - or
    /// null where it names none.
    source: ?[*:0]const u8 = null,
    /// Bytes for the maker's own use, `vendor_length` of them: a
    /// connection's vendor data, all of a vendor's descriptor (ACPI_RES_VENDOR),
    /// or the body of one of a kind not known (ACPI_RES_UNKNOWN).
    vendor: ?[*]const u8 = null,
    vendor_length: u32 = 0,
};

pub const AcpiResourceData = extern union {
    /// ACPI_RES_MEMORY, ACPI_RES_IO, ACPI_RES_BUS, ACPI_RES_SPACE.
    range: AcpiRange,
    /// ACPI_RES_INTERRUPT.
    interrupt: AcpiInterrupt,
    /// ACPI_RES_DMA.
    dma: AcpiDma,
    /// ACPI_RES_REGISTER.
    register: AcpiRegister,
    /// ACPI_RES_GPIO.
    gpio: AcpiGpio,
    /// ACPI_RES_I2C, ACPI_RES_SPI, ACPI_RES_UART, ACPI_RES_CSI2.
    i2c: AcpiI2c,
    spi: AcpiSpi,
    uart: AcpiUart,
    csi2: AcpiCsi2,
    /// ACPI_RES_PIN_FUNCTION, ACPI_RES_PIN_CONFIG, ACPI_RES_PIN_GROUP,
    /// ACPI_RES_PIN_GROUP_FUNCTION, ACPI_RES_PIN_GROUP_CONFIG.
    pins: AcpiPins,
    /// ACPI_RES_CLOCK.
    clock: AcpiClock,
    /// ACPI_RES_CHOICE.
    choice: AcpiChoice,
};

/// Addresses in memory (I/O ports, bus numbers, a vendor's space): where
/// the range may be, and how long it is.
///
/// For a range of an address space's descriptor (a Word, DWord, QWord or
/// extended one), `minimum` and `maximum` are its first and last address
/// where both are fixed (ACPI_RESF_MIN_FIXED and ACPI_RESF_MAX_FIXED), the
/// bounds it may be placed in otherwise. For the others they are the
/// lowest and the highest address the range may start at, the same for a
/// range that does not move.
pub const AcpiRange = extern struct {
    minimum: u64 align(4) = 0,
    maximum: u64 align(4) = 0,
    /// How many addresses.
    length: u64 align(4) = 0,
    /// What the start is a multiple of, for a range that may move.
    alignment: u64 align(4) = 0,
    /// The address bits a bridge decodes, as a mask (an address space's).
    granularity: u64 align(4) = 0,
    /// What is added to an address on the device's side of a bridge to
    /// have it on its parent's.
    translation: u64 align(4) = 0,
    /// The memory's attributes as UEFI numbers them (an extended address
    /// space's).
    attributes: u64 align(4) = 0,
    /// The descriptor's type of address space: 0 memory, 1 I/O ports, 2
    /// bus numbers, 192 to 255 the vendor's.
    space: u8 = 0,
    /// Memory: how it may be cached, ACPI_CACHE_*; 0 also where the
    /// descriptor does not say.
    caching: u8 = 0,
    /// Memory: what it is, ACPI_MEMKIND_*.
    memory_kind: u8 = 0,
    /// I/O ports: which of them a bridge passes, ACPI_IORANGE_*.
    io_ranges: u8 = 0,
    /// The address space descriptor's type-specific flags, all of them as
    /// it has them: a vendor's space's own.
    type_flags: u8 = 0,
};

/// Interrupts: the numbers the template lists - global system
/// interrupts, the ISA bus's 0 to 15 where ACPI_RESF_ISA says so - with
/// their trigger, polarity, sharing and wake in the flags.
pub const AcpiInterrupt = extern struct {
    numbers: [*]const u32,
    count: u32,
};

/// DMA channels.
pub const AcpiDma = extern struct {
    channels: [*]const u32,
    count: u32,
    /// The controller's request line the device is wired to (a fixed
    /// channel's).
    request_line: u32 = 0,
    /// The transfer widths the channel takes, ACPI_DMAW_*.
    widths: u32 = 0,
    /// An ISA channel's timing, ACPI_DMASPEED_*.
    speed: u8 = 0,
};

/// A register: the generic address the firmware gives for one.
pub const AcpiRegister = extern struct {
    address: u64 align(4) = 0,
    /// SPACE_* of sdk.hardware.acpi.
    space: u8 = 0,
    bit_width: u8 = 0,
    bit_offset: u8 = 0,
    /// ACCESS_* of sdk.hardware.acpi.
    access_size: u8 = 0,
};

/// A connection to pins of the GPIO controller `source` names: as an
/// interrupt (trigger, polarity, sharing and wake in the flags) or for
/// input and output.
pub const AcpiGpio = extern struct {
    /// The controller's numbers of the pins.
    pins: [*]const u16,
    count: u32,
    /// The output's drive strength, in hundredths of a milliampere.
    drive_strength: u16 = 0,
    /// The input's debounce time, in hundredths of a millisecond.
    debounce: u16 = 0,
    /// ACPI_GPIO_INTERRUPT or ACPI_GPIO_IO.
    connection: u8 = 0,
    /// How the pins are biased, ACPI_PULL_*; 128 and up the vendor's.
    pull: u8 = 0,
    /// Which way an I/O connection's pins go, ACPI_GPIOIO_*.
    restriction: u8 = 0,
};

/// A device on the I2C bus `source` names.
pub const AcpiI2c = extern struct {
    /// The bus's clock, in hertz.
    speed: u32 = 0,
    /// The device's address: of 7 bits, or of 10 with ACPI_RESF_TEN_BIT.
    address: u16 = 0,
    /// The revision of the bus's part of the descriptor.
    type_revision: u8 = 0,
};

/// A device on the SPI bus `source` names.
pub const AcpiSpi = extern struct {
    /// The bus's clock, in hertz.
    speed: u32 = 0,
    /// The device's chip select line.
    chip_select: u16 = 0,
    /// Bits a word.
    data_bits: u8 = 0,
    /// The clock's phase: data taken on its first edge (0) or its second
    /// (1); its polarity: low (0) or high (1) between transfers.
    phase: u8 = 0,
    polarity: u8 = 0,
    type_revision: u8 = 0,
};

/// A device on the UART `source` names.
pub const AcpiUart = extern struct {
    /// Bits a second.
    baud: u32 = 0,
    /// The receive and transmit FIFOs' sizes, in bytes.
    rx_fifo: u16 = 0,
    tx_fifo: u16 = 0,
    /// Bits a character, 5 to 9.
    data_bits: u8 = 0,
    /// ACPI_STOPBITS_*, ACPI_PARITY_*, ACPI_FLOW_*.
    stop_bits: u8 = 0,
    parity: u8 = 0,
    flow_control: u8 = 0,
    /// The lines in use, ACPI_UARTLINE_*.
    lines: u8 = 0,
    type_revision: u8 = 0,
};

/// A camera's link on the CSI-2 receiver `source` names.
pub const AcpiCsi2 = extern struct {
    /// ACPI_CSI2_CPHY or ACPI_CSI2_DPHY.
    phy: u8 = 0,
    /// The receiver's port the link is on.
    port: u8 = 0,
    type_revision: u8 = 0,
};

/// Pins of the controller `source` names: a function or a configuration
/// they are given (ACPI_RES_PIN_FUNCTION, ACPI_RES_PIN_CONFIG), a group
/// of them the controller names (ACPI_RES_PIN_GROUP), or a function or a
/// configuration given to one of the controller's groups
/// (ACPI_RES_PIN_GROUP_FUNCTION, ACPI_RES_PIN_GROUP_CONFIG).
pub const AcpiPins = extern struct {
    /// The controller's numbers of the pins; none for a group's function
    /// or configuration, which names its group in `label`.
    pins: [*]const u16,
    /// A group's name: its own (ACPI_RES_PIN_GROUP), or that of the group
    /// of `source` a function or a configuration is for.
    label: ?[*:0]const u8 = null,
    count: u32,
    /// A configuration's value, in its type's units (ohms of a pull, a
    /// drive's microamperes, a debounce's microseconds).
    value: u32 = 0,
    /// A function's number, the controller's.
    function: u16 = 0,
    /// A configuration's type, as the specification numbers them (1 a
    /// pull-up, 7 an open drain); a function's pull, ACPI_PULL_*.
    config: u8 = 0,
};

/// A clock the device takes from the controller `source` names, or from
/// one it does not name: its frequency `numerator` / `divisor` in units
/// of `scale`, ACPI_RESF_VARIABLE where it changes.
pub const AcpiClock = extern struct {
    numerator: u32 = 0,
    divisor: u16 = 0,
    /// ACPI_CLOCK_HZ, ACPI_CLOCK_KHZ or ACPI_CLOCK_MHZ.
    scale: u8 = 0,
};

/// The start of one of the sets of resources a device can be given: the
/// resources up to the next ACPI_RES_CHOICE or ACPI_RES_CHOICES_END are
/// the set, rated ACPI_CHOICE_* for how well it works with other devices
/// and for its performance and robustness.
pub const AcpiChoice = extern struct {
    compatibility: u8 = 0,
    performance: u8 = 0,
};

/// What a resource is.
pub const ACPI_RES_MEMORY: u8 = 1;
pub const ACPI_RES_IO: u8 = 2;
pub const ACPI_RES_BUS: u8 = 3;
/// A range in an address space other than memory, I/O ports and bus
/// numbers: a vendor's (`data.range.space`).
pub const ACPI_RES_SPACE: u8 = 4;
pub const ACPI_RES_INTERRUPT: u8 = 5;
pub const ACPI_RES_DMA: u8 = 6;
pub const ACPI_RES_REGISTER: u8 = 7;
pub const ACPI_RES_GPIO: u8 = 8;
pub const ACPI_RES_I2C: u8 = 9;
pub const ACPI_RES_SPI: u8 = 10;
pub const ACPI_RES_UART: u8 = 11;
pub const ACPI_RES_CSI2: u8 = 12;
pub const ACPI_RES_PIN_FUNCTION: u8 = 13;
pub const ACPI_RES_PIN_CONFIG: u8 = 14;
pub const ACPI_RES_PIN_GROUP: u8 = 15;
pub const ACPI_RES_PIN_GROUP_FUNCTION: u8 = 16;
pub const ACPI_RES_PIN_GROUP_CONFIG: u8 = 17;
pub const ACPI_RES_CLOCK: u8 = 18;
/// One of the sets of resources a device can be given starts (a
/// template's start of dependent functions), and the last of them ends.
pub const ACPI_RES_CHOICE: u8 = 19;
pub const ACPI_RES_CHOICES_END: u8 = 20;
/// The maker's own descriptor: its bytes in `vendor`.
pub const ACPI_RES_VENDOR: u8 = 21;
/// A descriptor of a kind this system does not know, or a serial bus of a
/// type it does not know: its bytes after the header in `vendor`.
pub const ACPI_RES_UNKNOWN: u8 = 22;

/// What holds for a resource.
/// The device gives the resource to those below it - a bridge's window,
/// a controller's interrupts or pins - rather than using it itself.
pub const ACPI_RESF_PRODUCER: u32 = 1 << 0;
/// Other devices share it.
pub const ACPI_RESF_SHARED: u32 = 1 << 1;
/// The interrupt can wake the machine.
pub const ACPI_RESF_WAKE: u32 = 1 << 2;
/// The interrupt is edge-triggered; level-triggered without.
pub const ACPI_RESF_EDGE: u32 = 1 << 3;
/// The interrupt is active low, on the falling edge; active high, on the
/// rising edge, without either flag; on both edges with ACPI_RESF_ACTIVE_BOTH.
pub const ACPI_RESF_ACTIVE_LOW: u32 = 1 << 4;
pub const ACPI_RESF_ACTIVE_BOTH: u32 = 1 << 5;
/// The interrupts are the ISA bus's, 0 to 15 (an IRQ descriptor's): the
/// global system interrupts of the same numbers, unless the interrupt
/// controller's table moves them.
pub const ACPI_RESF_ISA: u32 = 1 << 6;
/// The memory can be written; it is read-only without.
pub const ACPI_RESF_WRITABLE: u32 = 1 << 7;
/// The ports are decoded on all 16 address lines; on 10 without (an I/O
/// descriptor's).
pub const ACPI_RESF_DECODE16: u32 = 1 << 8;
/// The bridge passes on what nothing below it claims.
pub const ACPI_RESF_SUBTRACTIVE: u32 = 1 << 9;
/// The range's first address does not move, and its last.
pub const ACPI_RESF_MIN_FIXED: u32 = 1 << 10;
pub const ACPI_RESF_MAX_FIXED: u32 = 1 << 11;
/// The range is of the other kind on the bridge's parent's side: memory
/// there for ports here, ports there for memory here.
pub const ACPI_RESF_TRANSLATE_TYPE: u32 = 1 << 12;
/// Ports turned into memory sparsely, each on a page of its own.
pub const ACPI_RESF_SPARSE: u32 = 1 << 13;
/// The device masters the DMA channel itself.
pub const ACPI_RESF_BUS_MASTER: u32 = 1 << 14;
/// The device starts the transfers on its serial bus; the controller
/// does without.
pub const ACPI_RESF_DEVICE_INITIATED: u32 = 1 << 15;
/// I2C: the device's address has 10 bits.
pub const ACPI_RESF_TEN_BIT: u32 = 1 << 16;
/// SPI: three wires; four without.
pub const ACPI_RESF_THREE_WIRE: u32 = 1 << 17;
/// SPI: the device is selected with its line high; low without.
pub const ACPI_RESF_SELECT_HIGH: u32 = 1 << 18;
/// UART: a character's most significant bit first; its least without.
pub const ACPI_RESF_BIG_ENDIAN: u32 = 1 << 19;
/// A clock whose frequency can change.
pub const ACPI_RESF_VARIABLE: u32 = 1 << 20;

/// How memory may be cached.
pub const ACPI_CACHE_NONE: u8 = 0;
pub const ACPI_CACHE_CACHEABLE: u8 = 1;
pub const ACPI_CACHE_WRITE_COMBINING: u8 = 2;
pub const ACPI_CACHE_PREFETCHABLE: u8 = 3;

/// What memory is: memory, kept by the firmware, ACPI's tables, ACPI's
/// non-volatile store.
pub const ACPI_MEMKIND_MEMORY: u8 = 0;
pub const ACPI_MEMKIND_RESERVED: u8 = 1;
pub const ACPI_MEMKIND_ACPI: u8 = 2;
pub const ACPI_MEMKIND_NVS: u8 = 3;

/// The ports a bridge passes: those outside the ISA's ranges, those in
/// them, all of them.
pub const ACPI_IORANGE_NON_ISA: u8 = 1;
pub const ACPI_IORANGE_ISA: u8 = 2;
pub const ACPI_IORANGE_ALL: u8 = 3;

/// A DMA channel's transfer widths, a bit each.
pub const ACPI_DMAW_8: u32 = 1 << 0;
pub const ACPI_DMAW_16: u32 = 1 << 1;
pub const ACPI_DMAW_32: u32 = 1 << 2;
pub const ACPI_DMAW_64: u32 = 1 << 3;
pub const ACPI_DMAW_128: u32 = 1 << 4;
pub const ACPI_DMAW_256: u32 = 1 << 5;

/// An ISA DMA channel's timing.
pub const ACPI_DMASPEED_COMPATIBLE: u8 = 0;
pub const ACPI_DMASPEED_TYPE_A: u8 = 1;
pub const ACPI_DMASPEED_TYPE_B: u8 = 2;
pub const ACPI_DMASPEED_TYPE_F: u8 = 3;

/// A GPIO connection's kind.
pub const ACPI_GPIO_INTERRUPT: u8 = 0;
pub const ACPI_GPIO_IO: u8 = 1;

/// Which way a GPIO I/O connection's pins go: either, in only, out
/// only, either and left as they are.
pub const ACPI_GPIOIO_ANY: u8 = 0;
pub const ACPI_GPIOIO_INPUT: u8 = 1;
pub const ACPI_GPIOIO_OUTPUT: u8 = 2;
pub const ACPI_GPIOIO_PRESERVE: u8 = 3;

/// How pins are biased: as the controller leaves them, up, down, not at all.
pub const ACPI_PULL_DEFAULT: u8 = 0;
pub const ACPI_PULL_UP: u8 = 1;
pub const ACPI_PULL_DOWN: u8 = 2;
pub const ACPI_PULL_NONE: u8 = 3;

/// A UART's stop bits: none, one, one and a half, two.
pub const ACPI_STOPBITS_NONE: u8 = 0;
pub const ACPI_STOPBITS_ONE: u8 = 1;
pub const ACPI_STOPBITS_ONE_HALF: u8 = 2;
pub const ACPI_STOPBITS_TWO: u8 = 3;

/// A UART's parity.
pub const ACPI_PARITY_NONE: u8 = 0;
pub const ACPI_PARITY_EVEN: u8 = 1;
pub const ACPI_PARITY_ODD: u8 = 2;
pub const ACPI_PARITY_MARK: u8 = 3;
pub const ACPI_PARITY_SPACE: u8 = 4;

/// A UART's flow control: none, by its lines, by XON and XOFF.
pub const ACPI_FLOW_NONE: u8 = 0;
pub const ACPI_FLOW_HARDWARE: u8 = 1;
pub const ACPI_FLOW_XONXOFF: u8 = 2;

/// The lines a UART uses, a bit each.
pub const ACPI_UARTLINE_RTS: u8 = 1 << 7;
pub const ACPI_UARTLINE_CTS: u8 = 1 << 6;
pub const ACPI_UARTLINE_DTR: u8 = 1 << 5;
pub const ACPI_UARTLINE_DSR: u8 = 1 << 4;
pub const ACPI_UARTLINE_RI: u8 = 1 << 3;
pub const ACPI_UARTLINE_DTD: u8 = 1 << 2;

/// A CSI-2 link's physical layer.
pub const ACPI_CSI2_CPHY: u8 = 0;
pub const ACPI_CSI2_DPHY: u8 = 1;

/// A clock input's frequency unit.
pub const ACPI_CLOCK_HZ: u8 = 0;
pub const ACPI_CLOCK_KHZ: u8 = 1;
pub const ACPI_CLOCK_MHZ: u8 = 2;

/// How good a set of resources is (ACPI_RES_CHOICE).
pub const ACPI_CHOICE_GOOD: u8 = 0;
pub const ACPI_CHOICE_ACCEPTABLE: u8 = 1;
pub const ACPI_CHOICE_SUBOPTIMAL: u8 = 2;

// --- what a call says went wrong ------------------------------------------------

/// What StartAcpi, EnterAcpiState and SetAcpiWake answer, and why
/// GetAcpiResources and EvaluateAcpi answered null, in their `err`.
pub const ACPIERR_OK: u32 = 0;
/// No template: the device has no `_CRS`, or the name holds, or its
/// method answers, something other than a buffer.
pub const ACPIERR_NO_TEMPLATE: u32 = 1;
/// The method ended with an error, which the log says.
pub const ACPIERR_FAILED: u32 = 2;
/// The bytes are no template: a descriptor cut short or of a length its
/// kind does not have, or the end missing; the log says where.
pub const ACPIERR_BROKEN: u32 = 3;
pub const ACPIERR_NO_MEMORY: u32 = 4;
/// No name at the path.
pub const ACPIERR_NOT_FOUND: u32 = 5;
/// An argument a method cannot be given: of no kind of data, or more of
/// them than a method takes.
pub const ACPIERR_BAD_ARGS: u32 = 6;
/// The machine has no firmware tables of bytecode to start from.
pub const ACPIERR_NO_TABLES: u32 = 7;
/// The machine would not enter the mode in which its events are the
/// system's: nothing of the firmware's was run.
pub const ACPIERR_NO_MODE: u32 = 8;
/// The firmware's code has not been started (StartAcpi), so none of it
/// can be asked: nothing was run.
pub const ACPIERR_NOT_STARTED: u32 = 9;
/// The firmware describes no such state - no `\_Sx`, or one that holds
/// no package of integers -, the machine has no control block to enter
/// it through, or it is a state EnterAcpiState does not enter: nothing
/// was changed.
pub const ACPIERR_NO_STATE: u32 = 10;
/// The machine was put into the state, asked twice, and went on running.
pub const ACPIERR_NOT_ENTERED: u32 = 11;
/// A wake the machine does not have - its fixed event block does not
/// report the clock's alarm -, or one SetAcpiWake does not know: nothing
/// was changed.
pub const ACPIERR_NO_WAKE: u32 = 12;

// --- what a name holds (EvaluateAcpi) ----------------------------------------------

/// What a name holds or a method answers, as EvaluateAcpi answers it -
/// one block, freed with FreeAcpiValue, that holds every value, text and
/// byte a package or a string points at - and what a method is given as
/// its arguments.
pub const AcpiValue = extern struct {
    /// An integer's value. For ACPI_VALUE_OTHER, what kind of object it
    /// is (ACPI_TYPE_*).
    integer: u64 align(4) = 0,
    /// What the value points at, by its kind.
    to: AcpiValueData = .{ .none = null },
    /// How many bytes a string (without its NUL) or a buffer has; how
    /// many values a package.
    count: u32 = 0,
    /// ACPI_VALUE_*.
    kind: u8 = ACPI_VALUE_NONE,
};

pub const AcpiValueData = extern union {
    none: ?*const anyopaque,
    /// ACPI_VALUE_STRING: the text, NUL-terminated.
    text: [*:0]const u8,
    /// ACPI_VALUE_BUFFER: the bytes.
    bytes: [*]const u8,
    /// ACPI_VALUE_PACKAGE: the values, in order.
    elements: [*]const AcpiValue,
    /// ACPI_VALUE_REFERENCE and ACPI_VALUE_OTHER: the name.
    node: *AcpiNode,
};

/// A value's kinds. NONE: a method that answered nothing, or an element
/// of a package nothing was put in. REFERENCE: a name referred to - an
/// element of a package that names one, what RefOf answers. OTHER: what
/// is no data - a device, a mutex, a region -, the name that holds it.
pub const ACPI_VALUE_NONE: u8 = 0;
pub const ACPI_VALUE_INTEGER: u8 = 1;
pub const ACPI_VALUE_STRING: u8 = 2;
pub const ACPI_VALUE_BUFFER: u8 = 3;
pub const ACPI_VALUE_PACKAGE: u8 = 4;
pub const ACPI_VALUE_REFERENCE: u8 = 5;
pub const ACPI_VALUE_OTHER: u8 = 6;

/// What kind of object an ACPI_VALUE_OTHER is, as the bytecode's
/// ObjectType numbers them.
pub const ACPI_TYPE_FIELD_UNIT: u32 = 5;
pub const ACPI_TYPE_DEVICE: u32 = 6;
pub const ACPI_TYPE_EVENT: u32 = 7;
pub const ACPI_TYPE_METHOD: u32 = 8;
pub const ACPI_TYPE_MUTEX: u32 = 9;
pub const ACPI_TYPE_REGION: u32 = 10;
pub const ACPI_TYPE_POWER: u32 = 11;
pub const ACPI_TYPE_PROCESSOR: u32 = 12;
pub const ACPI_TYPE_THERMAL: u32 = 13;
pub const ACPI_TYPE_BUFFER_FIELD: u32 = 14;
pub const ACPI_TYPE_DDB_HANDLE: u32 = 15;
pub const ACPI_TYPE_DEBUG: u32 = 16;

/// What a device's `_STA` answers, a bit each: it is there; it decodes
/// its resources; it is to be shown to the user; it works; a battery is
/// in it. A device without a `_STA` is all of the first four.
pub const ACPI_STA_PRESENT: u32 = 1 << 0;
pub const ACPI_STA_ENABLED: u32 = 1 << 1;
pub const ACPI_STA_SHOWN: u32 = 1 << 2;
pub const ACPI_STA_FUNCTIONING: u32 = 1 << 3;
pub const ACPI_STA_BATTERY: u32 = 1 << 4;

// --- a value as text (FormatAcpiValue) ----------------------------------------------

/// How FormatAcpiValue writes a value, a bit each. An integer is written
/// in hexadecimal, in capitals as RawDoFmt writes it ("0x1F"), unless
/// DECIMAL alone is given ("31"); with HEX and DECIMAL both, in
/// hexadecimal and then in decimal ("0x1F (31)").
pub const ACPI_FORMATF_HEX: u32 = 1 << 0;
pub const ACPI_FORMATF_DECIMAL: u32 = 1 << 1;
/// A string in double quotes.
pub const ACPI_FORMATF_QUOTED: u32 = 1 << 2;
/// An integer read as `_HID` and `_CID` give an identity: one that is a
/// compressed EISA identity as the seven characters it stands for
/// ("PNP0A08"), whatever else is asked.
pub const ACPI_FORMATF_IDENTITY: u32 = 1 << 3;

// --- the firmware's notifications (AddAcpiNotify) ----------------------------------

/// A request to be told of the firmware's notifications: the resource's,
/// from AddAcpiNotify until RemAcpiNotify.
pub const AcpiNotify = opaque {};

/// A notification the firmware's code sent, as NextAcpiNotify answers it.
pub const AcpiNotice = extern struct {
    /// The device, processor or thermal zone it is about.
    node: ?*AcpiNode = null,
    /// What it says: ACPI_NOTIFY_* below ACPI_NOTIFY_DEVICE_SPECIFIC;
    /// from there on what the node's kind makes of it - a button's 0x80
    /// is a press, a thermal zone's a change of its temperature, a
    /// battery's a change of its state.
    value: u32 = 0,
    /// How many notifications were sent before this one, since the last
    /// the request took, that are no longer kept - whatever they were
    /// about: the request fell that far behind.
    missed: u32 = 0,
};

/// The values every kind of node has.
pub const ACPI_NOTIFY_BUS_CHECK: u32 = 0x00;
pub const ACPI_NOTIFY_DEVICE_CHECK: u32 = 0x01;
pub const ACPI_NOTIFY_DEVICE_WAKE: u32 = 0x02;
pub const ACPI_NOTIFY_EJECT_REQUEST: u32 = 0x03;
pub const ACPI_NOTIFY_DEVICE_CHECK_LIGHT: u32 = 0x04;
pub const ACPI_NOTIFY_FREQUENCY_MISMATCH: u32 = 0x05;
pub const ACPI_NOTIFY_BUS_MODE_MISMATCH: u32 = 0x06;
pub const ACPI_NOTIFY_POWER_FAULT: u32 = 0x07;
pub const ACPI_NOTIFY_CAPABILITIES_CHECK: u32 = 0x08;
pub const ACPI_NOTIFY_LOCATION_CHECK: u32 = 0x09;
pub const ACPI_NOTIFY_LOCALITY_UPDATE: u32 = 0x0B;
pub const ACPI_NOTIFY_SHUTDOWN_REQUEST: u32 = 0x0C;
pub const ACPI_NOTIFY_AFFINITY_UPDATE: u32 = 0x0D;
pub const ACPI_NOTIFY_MEMORY_UPDATE: u32 = 0x0E;
pub const ACPI_NOTIFY_DISCONNECT_RECOVER: u32 = 0x0F;
/// The first value whose meaning is the node's kind's own.
pub const ACPI_NOTIFY_DEVICE_SPECIFIC: u32 = 0x80;
/// Not the firmware's but the resource's own, above every value the
/// firmware sends: StartAcpi is done, and what the namespace describes is
/// there to be looked for. About the root.
pub const ACPI_NOTIFY_STARTED: u32 = 0x100;

// --- the machine's events (GetAcpiEvents) ------------------------------------------

/// An event the machine raises its event interrupt for, as GetAcpiEvents
/// answers it.
pub const AcpiEvent = extern struct {
    /// ACPI_EVENT_GENERAL or ACPI_EVENT_FIXED.
    kind: u8 = 0,
    /// ACPI_EVENTF_*.
    flags: u8 = 0,
    /// A general event's number; a fixed one's ACPI_FIXED_*.
    number: u16 = 0,
    /// How many times it was raised since StartAcpi.
    raised: u32 = 0,
};

/// One of the general events, numbered across the machine's two blocks,
/// or one of the fixed hardware's own.
pub const ACPI_EVENT_GENERAL: u8 = 1;
pub const ACPI_EVENT_FIXED: u8 = 2;

/// What holds for an event, a bit each. It is raised for as long as its
/// cause lasts (its method a `_Lxx`), once as it begins (`_Exx`) without.
pub const ACPI_EVENTF_LEVEL: u8 = 1 << 0;
/// The firmware has a method for it, which runs each time it is raised.
pub const ACPI_EVENTF_METHOD: u8 = 1 << 1;
/// A device's `_PRW` names it - a device there or not, but no button
/// and not the lid, whose events the running machine has as well: it
/// wakes the machine from a sleep state, and is off while the machine
/// runs.
pub const ACPI_EVENTF_WAKE: u8 = 1 << 2;
/// It is on: raising it interrupts the system.
pub const ACPI_EVENTF_ENABLED: u8 = 1 << 3;
/// The embedded controller's: it says it has something to tell, and what
/// the event runs is each method the controller's answers name (`_Qxx`).
pub const ACPI_EVENTF_CONTROLLER: u8 = 1 << 4;

/// The fixed events the resource answers, by their bit in the fixed
/// event block: the firmware giving the shared lock back, the sleep
/// button where it is fixed hardware, the clock's alarm. The power button
/// is power.resource's.
pub const ACPI_FIXED_GLOBAL_LOCK: u16 = 5;
pub const ACPI_FIXED_SLEEP_BUTTON: u16 = 9;
pub const ACPI_FIXED_RTC: u16 = 10;

// --- the sleep states (EnterAcpiState) ----------------------------------------------

/// S5, off: the machine without power but for what wakes it, nothing of
/// what it ran kept.
pub const ACPI_STATE_OFF: u32 = 5;

/// What wakes the machine from a sleep state (SetAcpiWake), a bit each:
/// the clock's alarm, the fixed event block's event for it.
pub const ACPI_WAKEF_ALARM: u32 = 1 << 0;
