// SPDX-License-Identifier: MIT
//! What the replacing calls share: text written into a caller's buffer
//! of a given size - as much as fits before a NUL, cut before a UTF-8
//! character rather than inside it - with every byte counted, fitted or
//! not, so that a call answers the length the whole takes and a caller
//! can ask with no buffer first.

pub const Output = struct {
    into: ?[*]u8,
    size: usize,
    /// The bytes written so far, the ones past the buffer counted too.
    len: usize = 0,
    /// The first byte that did not fit.
    spilled: u8 = 0,

    pub fn putByte(out: *Output, byte: u8) void {
        if (out.into) |into| {
            if (out.len + 1 < out.size) {
                into[out.len] = byte;
            } else if (out.len + 1 == out.size) out.spilled = byte;
        }
        out.len += 1;
    }

    pub fn put(out: *Output, bytes: []const u8) void {
        for (bytes) |byte| out.putByte(byte);
    }

    /// The NUL after what fitted; the length the whole takes.
    pub fn finish(out: *Output) usize {
        const into = out.into orelse return out.len;
        if (out.size == 0) return out.len;
        const fitted = @min(out.len, out.size - 1);
        const cut = if (out.len > fitted) cutBefore(into, fitted, out.spilled) else fitted;
        into[cut] = 0;
        return out.len;
    }
};

/// Where to end `bytes[0..end]` when `next` came after it: before the
/// character `next` continues, if it is the rest of one.
fn cutBefore(bytes: [*]const u8, end: usize, next: u8) usize {
    if (next & 0xC0 != 0x80) return end;
    var at = end;
    var back: usize = 0;
    while (at > 0 and back < 3) {
        at -= 1;
        back += 1;
        const byte = bytes[at];
        if (byte & 0xC0 == 0x80) continue;
        const len: usize = if (byte >= 0xF0) 4 else if (byte >= 0xE0) 3 else if (byte >= 0xC0) 2 else 1;
        return if (len > end - at) at else end;
    }
    return end;
}

/// `value`, a place in a text `length` bytes long, kept inside it.
pub fn placeIn(value: usize, length: usize) usize {
    return @min(value, length);
}
