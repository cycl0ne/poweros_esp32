// SPDX-License-Identifier: MIT
//! power.resource: the machine's own power - what can be done about it,
//! turning it off, and who is told when its power button is pressed.
//!
//! What a machine can do is not the same everywhere, so it says so:
//! PowerAbilities answers POWERF_OFF where the machine can turn itself
//! off and POWERF_BUTTON where it has a power button that reports being
//! pressed. A machine that can do neither still has the resource, and
//! answers that it can do neither.
//!
//! **The button.** Pressing it is a request, not a switch: the machine
//! goes on running until something turns it off. Where no program has
//! asked to hear about it, the resource does the plain thing itself - the
//! drives are stopped so that what they hold is written out, and the
//! machine is turned off - which is what a press means on a machine
//! nobody is watching. A program that asks with AddPowerNotify takes that
//! over: the resource then only tells it, and turning the machine off is
//! that program's to do, after asking whoever is sitting in front of it.
//!
//! **A button the firmware's code describes** - on a machine whose button
//! is not its chipset's fixed one - is heard once that code is started
//! (`C:Acpi START`): PowerAbilities answers POWERF_BUTTON from then on,
//! and a request made before is told of a press from then on too.
//! Turning the machine off goes into the off state that code describes
//! where it is started, and by the firmware's own call where it is not.
//!
//! **Back on at a time.** SetPowerWake has a machine PowerOff turns off
//! come back on by itself: the clock's alarm is set (battclock.resource)
//! and the firmware told to wake the machine on it, which takes the
//! firmware's code started and a fixed event block that reports that
//! alarm (POWERF_WAKE). The alarm reaches as far ahead as its registers
//! match - the time of day, the day of the month, the month -: a day, a
//! month or a year.
//!
//! **When the machine must stop** - a service finds it at a critical
//! temperature - ShutDown does what a press does where nobody listens,
//! whoever does: the drives stopped, then the machine off.
//!
//! Get its base with OpenResource(POWERNAME); its functions are in
//! sdk/interface/power.zig.

/// The resource's name, for OpenResource.
pub const POWERNAME = "power.resource";

/// The machine can turn itself off (PowerOff).
pub const POWERF_OFF: u32 = 1 << 0;
/// The machine has a power button, and says when it is pressed.
pub const POWERF_BUTTON: u32 = 1 << 1;
/// The machine can be woken at a time once it is off (SetPowerWake).
pub const POWERF_WAKE: u32 = 1 << 2;

/// What SetPowerWake answers: the wake set, or taken away;
pub const POWERERR_OK: u32 = 0;
/// nothing wakes this machine at a time - PowerAbilities answers without
/// POWERF_WAKE -, or its clock did not take the alarm: no wake is left
/// set;
pub const POWERERR_NO_WAKE: u32 = 1;
/// further ahead than the clock's alarm reaches - less than a day where
/// it matches the time of day alone, before the same day and time of the
/// next month where it matches the day as well, before those of the next
/// year where it matches the month too: a wake set before is kept.
pub const POWERERR_TOO_FAR: u32 = 2;

/// A program told when the button is pressed (AddPowerNotify): the
/// resource's, given back with RemPowerNotify.
pub const PowerNotify = opaque {};

pub const PowerBase = @import("../interface/power.zig").PowerBase;
