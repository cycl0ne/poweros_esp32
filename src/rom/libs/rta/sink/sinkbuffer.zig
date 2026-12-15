// SPDX-License-Identifier: MPL-2.0
//! SinkBuffer: The next buffer to fill.

const sdk = @import("sdk");
const exec = sdk.exec;
const rta = sdk.rta;
const RtaBase = @import("../rta.zig").RtaBase;
const _sink = @import("_sink.zig");

/// The next buffer of a running sink to fill.
///
/// SYNOPSIS:
/// ```zig
/// fn SinkBuffer(rb: *RtaBase, sink: *rta.AudioSink) ?[*]i16
/// ```
///
/// SINCE: 1.0. LVO -72.
///
/// INPUTS:
/// - `sink` - a started sink.
///
/// RESULT:
/// The buffer: `buffer_frames` stereo frames of 16-bit samples, the two
/// halves of each as the mode's `sides` says - one the output has played
/// and not yet come back to. Null when the caller has had every buffer
/// played since, or the sink is not started. A buffer lost was played
/// again, and the sink counts it in `underruns`.
///
/// BEHAVIOR:
/// A caller woken late gets the oldest buffer played that it has not
/// had, while the output is not playing it again; call again until null.
/// Only buffers past that are lost and counted. A driver that keeps only
/// the buffer played last hands that one, and counts the ones before it.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do: the one that started the sink.
///
/// OWNERSHIP:
/// The buffer is the caller's to write until `PlaySinkBuffer`, which is
/// due before the output comes round to it: `buffers - 1` buffers' time
/// for the one played last, less for one handed to a caller woken late.
/// It stays the sink's memory.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `PlaySinkBuffer`, `StartSink`
///
/// EXAMPLES:
/// ```zig
/// while (rb.SinkBuffer(sink)) |frames| {
///     mix(frames[0 .. sink.buffer_frames * 2]);
///     _ = rb.PlaySinkBuffer(sink, frames);
/// }
/// ```
pub fn SinkBuffer(_: *RtaBase, sink: *rta.AudioSink) ?[*]i16 {
    if (!_sink.running(sink)) return null;
    const ops = sink.ops orelse return null;
    const buffer = ops.buffer orelse return null;
    return buffer(sink);
}
