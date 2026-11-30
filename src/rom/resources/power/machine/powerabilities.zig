// SPDX-License-Identifier: MPL-2.0
//! PowerAbilities: what this machine can do about its own power.

const sdk = @import("sdk");
const PowerBase = @import("../power_base.zig").PowerBase;

/// What this machine can do about its own power (POWERF_*).
///
/// SYNOPSIS:
/// ```zig
/// fn PowerAbilities(pb: *PowerBase) u32
/// ```
///
/// SINCE: 1.0; POWERF_WAKE since 1.2. LVO -4.
///
/// INPUTS:
/// None.
///
/// RESULT:
/// POWERF_OFF where the machine can turn itself off, POWERF_BUTTON where
/// it has a power button that says when it is pressed, POWERF_WAKE where
/// it can be woken at a time once it is off; 0 where it can do none of
/// them, which is an honest answer and not a failure.
///
/// BEHAVIOR:
/// The answer was worked out as the resource started, from the board's
/// description and the firmware's own call, and is added to once the
/// firmware's code is started: a button that code describes, the off
/// state it describes, and the clock's alarm waking the machine from it
/// where the fixed event block reports that alarm. It is never taken
/// from. Asking costs nothing.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: it may be called from one.
/// - Locks: none.
/// - Process: any.
///
/// OWNERSHIP:
/// None.
///
/// NOTES:
/// A program that offers to turn the machine off asks this first, so
/// that it offers nothing the machine cannot do. A program that started
/// before the firmware's code may be answered without a button that
/// comes with it, and asks again when it offers.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `PowerOff`, `AddPowerNotify`, `SetPowerWake`
///
/// EXAMPLES:
/// ```zig
/// if (pb.PowerAbilities() & power.POWERF_OFF != 0) pb.PowerOff();
/// ```
pub fn PowerAbilities(pb: *PowerBase) u32 {
    return pb.abilities;
}
