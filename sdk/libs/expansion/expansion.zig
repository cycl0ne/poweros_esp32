// SPDX-License-Identifier: MIT
//! expansion.library: the board this machine is, and the parts soldered on
//! it.
//!
//! The board is described, not discovered: a GPIO pad cannot say what it
//! is wired to. So each board's ROM carries a description - the system tag
//! list (systemtags.zig), in a ROM tag of its own - and this library reads
//! it at start and hands each part out as a BoardPart. A module asks for
//! its part by kind and chip and reads the rest from the part's tags; it
//! carries no board facts of its own, so the same module serves every
//! board that has its part.
//!
//! A machine whose firmware describes more of it than its board's list
//! can - the devices its code names, once that code runs - has a reader
//! that adds each as a part while the system runs (AddBoardPart), and
//! takes it away where it goes (RemBoardPart). The parts it adds are
//! found after the board's, and a driver whose part can come later asks
//! to be told when one of its kind comes or goes (AddPartNotify).
//!
//! It also keeps the disks' partitions until dos.library is up: a disk's
//! driver starts before dos, so it makes a device node per partition with
//! MakeDosNode and hands it over with AddBootNode, and dos's init takes
//! them in with EnterBootNodes.

pub const boardpin = @import("boardpin.zig");
pub const systemtags = @import("systemtags.zig");
/// The command sets a device says it speaks (`DEVIF_*`).
pub const devices = @import("devices.zig");
/// A disk's partitions as boot nodes, for the block devices in the ROM.
pub const bootdisk = @import("bootdisk.zig");

pub const BoardPart = @import("boardpart.zig").BoardPart;
pub const BoardPin = boardpin.BoardPin;

/// A task told when a part of a kind comes or goes (AddPartNotify): the
/// library's, given back with RemPartNotify.
pub const PartNotify = opaque {};

/// The name to open it by.
pub const EXPANSIONNAME = "expansion.library";
/// The ROM tag the system tag list is in.
pub const SYSTEM_RESIDENT = "system";
