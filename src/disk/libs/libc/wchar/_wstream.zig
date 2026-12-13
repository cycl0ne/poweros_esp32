// SPDX-License-Identifier: MIT
//! What the calls that read and write wide characters on a stream share.
//!
//! **A wide character on a stream is its UTF-8.** There is no second
//! kind of stream: `fputwc` writes the bytes `fputc` would be handed one
//! by one, `fgetwc` reads bytes until they are a character, and what is
//! pushed back is the character's bytes, on the stream's one stack of
//! them. So the two kinds of call may be mixed on a stream, which C
//! does not promise and a program here may rely on.
//!
//! **A stream's orientation** is two of its flags, kept here and known
//! to no call of `stdio/`: a call of this file's sets "wide" on a stream
//! that has none, `fwide` sets either. The calls that read and write
//! bytes set nothing, so `fwide` answers 0 for a stream only they have
//! touched. `freopen` and `fopen` begin a stream without one.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("../stdio/_stream.zig");
const _errno = @import("../context/_errno.zig");
const _wide = @import("_wide.zig");

const Stream = _stream.Stream;

/// The stream is wide-oriented.
pub const F_WIDE: u32 = 1 << 31;
/// The stream is byte-oriented: `fwide` was told so.
pub const F_BYTES: u32 = 1 << 30;

/// A stream without an orientation made a wide one.
pub fn orient(stream: *Stream) void {
    if (stream.flags & (F_WIDE | F_BYTES) == 0) stream.flags |= F_WIDE;
}

/// What a read came to.
pub const Got = union(enum) {
    character: libc.wchar_t,
    /// The stream's end, its end mark set.
    end,
    /// An error of the file's, or bytes that are no character: the
    /// error mark is set and errno says which.
    failed,
};

/// The stream's next character.
pub fn get(base: *LibCBase, stream: *Stream) Got {
    orient(stream);
    var state: libc.mbstate_t = .{};
    var before: usize = 0;
    while (true) : (before += 1) {
        const byte = _stream.readByte(base, stream);
        if (byte < 0) {
            if (stream.flags & _stream.F_EOF == 0) return .failed;
            if (before == 0) return .end;
            // The file ends inside a character.
            _stream.fail(base, stream, libc.EILSEQ);
            return .failed;
        }
        switch (_wide.feed(&state, @intCast(byte))) {
            .character => |character| return .{ .character = character },
            .more => {},
            .invalid => {
                // A byte that broke a character may begin the next one:
                // it is read again. There is room for it - the bytes
                // before it came from the same stack, or it was empty.
                if (before != 0) {
                    stream.pushed[stream.pushed_count] = @intCast(byte);
                    stream.pushed_count += 1;
                }
                _stream.fail(base, stream, libc.EILSEQ);
                return .failed;
            },
        }
    }
}

/// `fgetwc`'s answer for a read.
pub fn getOrWeof(base: *LibCBase, stream: *Stream) libc.wint_t {
    return switch (get(base, stream)) {
        .character => |character| character,
        .end, .failed => libc.WEOF,
    };
}

/// A character written as its UTF-8: the character, or WEOF with the
/// error mark and errno - EILSEQ for a number that is no character.
pub fn put(base: *LibCBase, stream: *Stream, character: libc.wchar_t) libc.wint_t {
    orient(stream);
    var bytes: [4]u8 = undefined;
    const length = _wide.encode(character, &bytes);
    if (length == 0) {
        _stream.fail(base, stream, libc.EILSEQ);
        return libc.WEOF;
    }
    if (_stream.write(base, stream, &bytes, length) != length) return libc.WEOF;
    return character;
}

/// A character pushed back as its bytes: the character, or WEOF.
pub fn unget(base: *LibCBase, stream: *Stream, character: libc.wint_t) libc.wint_t {
    if (character == libc.WEOF) return libc.WEOF;
    if (stream.flags & _stream.F_READ == 0 or stream.handle == null) {
        _errno.set(base, libc.EBADF);
        return libc.WEOF;
    }
    var bytes: [4]u8 = undefined;
    const length = _wide.encode(character, &bytes);
    if (length == 0) {
        _errno.set(base, libc.EILSEQ);
        return libc.WEOF;
    }
    if (stream.pushed_count + length > _stream.push_max) return libc.WEOF;
    orient(stream);
    // The byte read next is pushed last.
    var left = length;
    while (left > 0) {
        left -= 1;
        stream.pushed[stream.pushed_count] = bytes[left];
        stream.pushed_count += 1;
    }
    stream.flags &= ~_stream.F_EOF;
    return character;
}
