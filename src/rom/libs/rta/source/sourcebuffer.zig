// SPDX-License-Identifier: MPL-2.0
//! SourceBuffer: The next buffer a way in has filled.

const sdk = @import("sdk");
const exec = sdk.exec;
const rta = sdk.rta;
const RtaBase = @import("../rta.zig").RtaBase;
const _source = @import("_source.zig");

/// The next buffer a running source has filled.
///
/// SYNOPSIS:
/// ```zig
/// fn SourceBuffer(rb: *RtaBase, source: *rta.AudioSource) ?[*]const i16
/// ```
///
/// SINCE: 1.3. LVO -152.
///
/// INPUTS:
/// - `source` - a started source.
///
/// RESULT:
/// The buffer: `buffer_frames` stereo frames of 16-bit samples, the two
/// halves of each as the mode's `sides` says - one the part has filled
/// whole. Null when the caller has had every buffer filled since, or the
/// source is not started. A buffer lost is counted in `overruns`.
///
/// BEHAVIOR:
/// A caller woken late gets the oldest buffer filled that it has not
/// had, while that is whole and the part is not writing it again; call
/// again until null. Only buffers past that are lost and counted. A
/// driver that keeps only the buffer filled last hands that one, and
/// counts the ones before it.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do: the one that started the source.
///
/// OWNERSHIP:
/// The buffer is the source's memory, the caller's to read until the ring
/// comes round to it: `buffers - 1` buffers' time for the one filled
/// last, less for one handed to a caller woken late.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `StartSource`, `SinkBuffer`
///
/// EXAMPLES:
/// ```zig
/// while (rb.SourceBuffer(source)) |frames| {
///     keep(frames[0 .. source.buffer_frames * 2]);
/// }
/// ```
pub fn SourceBuffer(_: *RtaBase, source: *rta.AudioSource) ?[*]const i16 {
    if (!_source.running(source)) return null;
    const ops = source.ops orelse return null;
    const buffer = ops.buffer orelse return null;
    return buffer(source);
}
