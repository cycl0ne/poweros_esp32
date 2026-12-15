// SPDX-License-Identifier: MPL-2.0
//! The controller's interrupt served: every stream that raised it has
//! what it raised cleared, and a buffer that ended is told to whoever
//! plays or records on it.
//!
//! **Round until nothing is raised.** A controller sends its message when
//! its interrupt goes from nothing raised to something raised, and not
//! again while anything stays raised. A stream that raises its bit after
//! the status was read, while another's is being cleared - a way in and a
//! way out ending within a few microseconds of each other - would keep it
//! raised for good, and no message would come again: every stream of the
//! controller stopped, the sound held where it was and a recording waiting
//! for ever. QEMU sends a message at every change while anything is
//! raised, so there it never happens; a machine's controller does not. So
//! the status is read again after what it said was served, until nothing
//! is raised - at most `passes` times, as Linux's azx_interrupt goes round
//! - and a stream nobody plays or records has what it raised cleared too,
//! as snd_hdac_bus_handle_stream_irq clears every one: a stream stopped as
//! its last end came, or one a firmware left running.
//!
//! The controller's own causes - an answer in the command rings, a codec
//! that woke - are nothing this driver asks for, and are cleared all the
//! same, so that none of them holds the interrupt raised.

const regs = @import("regs.zig");

/// How many times the status is read before the server lets go.
pub const passes = 10;

/// The bits of a stream's status that raise its interrupt bit: a buffer
/// ended, the FIFO ran dry or over, the list could not be read.
pub const stream_raised: u8 = regs.sdsts_bcis | regs.sdsts_fifoe | regs.sdsts_dese;

/// The controller at `at` served: `ends.ended(which)` for each stream
/// descriptor `which` whose buffer ended. True where anything was raised
/// - the answer a server on a shared line gives. Called from the
/// interrupt: nothing here waits.
pub fn serve(at: usize, ends: anytype) bool {
    var answered = false;
    var pass: u32 = 0;
    while (pass < passes) : (pass += 1) {
        const raised = regs.read32(at, regs.intsts);
        // Nothing, or a controller that is not there to read.
        if (raised == 0 or raised == 0xFFFF_FFFF) break;
        answered = true;
        if (raised & regs.intsts_cis != 0) {
            regs.write8(at, regs.rirbsts, regs.rirbsts_rintfl | regs.rirbsts_oirs);
            regs.write16(at, regs.statests, regs.read16(at, regs.statests));
        }
        var left = raised & regs.intsts_streams;
        if (left == 0) break;
        while (left != 0) {
            const which: u32 = @ctz(left);
            left &= left - 1;
            if (clear(regs.streamAt(at, which)) & regs.sdsts_bcis != 0) ends.ended(which);
        }
    }
    return answered;
}

/// What the stream descriptor at `descriptor` raised, cleared by writing
/// it back; its status as it was.
pub fn clear(descriptor: usize) u8 {
    const raised = regs.read8(descriptor, regs.sdsts) & stream_raised;
    if (raised != 0) regs.write8(descriptor, regs.sdsts, raised);
    return raised;
}
