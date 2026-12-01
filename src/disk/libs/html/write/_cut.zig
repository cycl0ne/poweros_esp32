// SPDX-License-Identifier: MIT
//! What HTMLText and FormatHTML write into: a buffer the caller gave,
//! filled as far as it goes with a NUL kept room for, and the length of
//! the whole counted past it.

/// Where the text goes, and how much of it there is.
pub const Sink = struct {
    /// `size` bytes, a NUL kept room for; null to only count.
    buffer: ?[*]u8 = null,
    size: usize = 0,
    /// The text's whole length so far.
    total: usize = 0,

    pub fn put(sink: *Sink, bytes: []const u8) void {
        if (sink.buffer) |into| {
            if (sink.size > 0 and sink.total < sink.size - 1) {
                const fits = @min(bytes.len, sink.size - 1 - sink.total);
                @memcpy(into[sink.total..][0..fits], bytes[0..fits]);
            }
        }
        sink.total += bytes.len;
    }

    /// The NUL after what fits; the whole length, or 0 and an empty
    /// buffer where the writing did not end.
    pub fn finish(sink: *Sink, ended: bool) usize {
        const into = sink.buffer orelse return if (ended) sink.total else 0;
        if (sink.size == 0) return if (ended) sink.total else 0;
        if (!ended) {
            into[0] = 0;
            return 0;
        }
        into[@min(sink.total, sink.size - 1)] = 0;
        return sink.total;
    }
};
