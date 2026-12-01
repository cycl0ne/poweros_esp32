// SPDX-License-Identifier: MPL-2.0
//! GetGPUConnector: one of the display's connectors, as the device's
//! video BIOS lists it.

const sdk = @import("sdk");
const amdgpu = sdk.resources.amdgpu;
const AMDGPUBase = @import("../amdgpu.zig").AMDGPUBase;

/// One of the display's connectors.
///
/// SYNOPSIS:
/// ```zig
/// fn GetGPUConnector(ab: *AMDGPUBase, index: u32, connector: *GPUConnector) bool
/// ```
///
/// SINCE: 1.5. LVO -44.
///
/// INPUTS:
/// - `index` - which connector, from 0.
/// - `connector` - filled in.
///
/// RESULT:
/// True with `connector` filled in: its kind (GPUCONNECTOR_HDMI,
/// GPUCONNECTOR_DISPLAYPORT, ...) and its number among those of its kind,
/// the PHY that drives it, the I2C line of its monitor's DDC and the pin
/// of its hot-plug line, its and its encoder's object ids, where the
/// two lines' pins are: the register of the DDC's pin pair, and the
/// hot-plug pin's register and bit (since 1.8); whether it is a USB-C
/// socket, its DisplayPort carried in USB-C's alternate mode (since
/// 1.25); and the fastest a lane of it is wired for, in Mbit/s, 0 where
/// the BIOS says nothing (since 1.27). False for an `index`
/// past the last connector, or where the device's video BIOS lists none,
/// with `connector` left alone.
///
/// BEHAVIOR:
/// The list was read once, as the resource started, from the display
/// object table of the device's video BIOS image (GetGPUBios): a path per
/// connector the board wires, in the order the table gives them, those
/// without an encoder left out. The pins are those of the BIOS's table
/// of GPIO pins whose ids the connector's records name; a register is
/// counted in 32-bit words from the start of the device's registers. A
/// USB-C socket is one whose encoder's capabilities record says so,
/// which only a 1.4 table has. The speed is the connector's speed
/// record's on a 1.5 table; on 1.4 it is its encoder's capabilities':
/// 8100 where they enable HBR3, 5400 where they enable HBR2, 2700 where
/// they enable neither. A table of a version the resource does not read
/// lists nothing. At most GPUCONNECTORS_MAX are kept.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: it may be called from one.
/// - Locks: none.
/// - Process: any.
///
/// OWNERSHIP:
/// `connector` is the caller's.
///
/// NOTES:
/// A PHY, a DDC line or a hot-plug pin the table names none of is
/// GPULINE_NONE. The lines are numbered as the BIOS numbers them: the
/// DDC line as the BIOS's I2C id, the hot-plug pin as its GPIO pin id.
/// A pin the table of GPIO pins does not hold is 0. Which of the display
/// engine's lines a pin's register is, is the engine's layout to say: its
/// driver holds the register against the engine's own GPIO registers.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `GetGPUBios`
///
/// EXAMPLES:
/// ```zig
/// var connector: amdgpu.GPUConnector = .{};
/// var index: u32 = 0;
/// while (ab.GetGPUConnector(index, &connector)) : (index += 1) {
///     if (connector.kind == amdgpu.GPUCONNECTOR_HDMI) ... // its PHY drives an HDMI socket
/// }
/// ```
pub fn GetGPUConnector(ab: *AMDGPUBase, index: u32, connector: *amdgpu.GPUConnector) bool {
    if (ab.device == null or index >= ab.connector_count) return false;
    connector.* = ab.connectors[index];
    return true;
}
