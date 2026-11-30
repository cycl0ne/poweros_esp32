// SPDX-License-Identifier: MPL-2.0
//! The temperature AMD's processors since the family 17h report of
//! themselves - and Hygon's of the family 18h -: their control
//! temperature, which the processor's own management sets its limits
//! and its fan by, on a register of the processor's internal network.
//! That network is reached through the root complex's configuration
//! space: the register's address written at 0x60, the register read at
//! 0x64.
//!
//! **The register** (0x0005_9800 on that network) holds the temperature
//! in eighths of a degree from bit 21. Where bit 19 is set, or both of
//! bits 16 and 17, the processor counts it from 49 degrees below zero,
//! and the 49 degrees are taken off. A processor that reads above its
//! die by a fixed amount has it in its part (PART_TempOffset), taken off
//! too. A reading below zero is taken as zero: what such a processor
//! reads there is not a temperature.
//!
//! The root complex is the PCI function at bus 0, device 0, function 0,
//! which the part's address is the configuration space of: AMD's or
//! Hygon's, and a host bridge. Nothing else in the system writes the
//! address at 0x60: the resource's task, which reads every sensor, is the
//! one user of it.
//!
//! The chip names no hot or critical temperature that can be read: the
//! processor keeps its own, and slows itself and turns itself off by
//! them.

const sdk = @import("sdk");
const mmio = sdk.hardware.mmio;

/// The root complex's vendors, and the class of a host bridge, as its
/// configuration space's first and third words hold them.
const AMD: u16 = 0x1022;
const HYGON: u16 = 0x1D94;
const HOST_BRIDGE: u32 = 0x0600;

/// Where in the configuration space the address on the processor's
/// network is written, and where the register at it is then read.
const NETWORK_INDEX = 0x60;
const NETWORK_DATA = 0x64;

/// The register the temperature is reported in, and its fields.
const REPORTED_TEMPERATURE: u32 = 0x0005_9800;
const TEMPERATURE_SHIFT = 21;
const RANGE_SELECT: u32 = 1 << 19;
const TJ_SELECT: u32 = 3 << 16;
/// How far below zero a temperature with the range selected is counted
/// from, in thousandths of a degree.
const RANGE_BELOW: i32 = 49_000;
/// Thousandths of a degree an eighth is.
const EIGHTH: u32 = 125;

/// No limits to read: the processor keeps its own.
pub const hot: i32 = 0;
pub const critical: i32 = 0;

/// Whether `base` is the configuration space of a root complex whose
/// processor reports its temperature so.
pub fn start(base: usize) bool {
    const id = mmio.reg(base).*;
    const vendor: u16 = @truncate(id);
    if (vendor != AMD and vendor != HYGON) return false;
    return mmio.reg(base + 8).* >> 16 == HOST_BRIDGE;
}

/// The processor's temperature in thousandths of a degree, `offset`
/// taken off.
pub fn read(base: usize, offset: i32) i32 {
    mmio.reg(base + NETWORK_INDEX).* = REPORTED_TEMPERATURE;
    return millicelsiusOf(mmio.reg(base + NETWORK_DATA).*, offset);
}

/// The temperature the register's value `register` says, in thousandths
/// of a degree, `offset` taken off; zero for one below it.
pub fn millicelsiusOf(register: u32, offset: i32) i32 {
    var value: i32 = @intCast((register >> TEMPERATURE_SHIFT) * EIGHTH);
    if (register & RANGE_SELECT != 0 or register & TJ_SELECT == TJ_SELECT) value -= RANGE_BELOW;
    value -= offset;
    return if (value < 0) 0 else value;
}
