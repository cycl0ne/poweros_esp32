// SPDX-License-Identifier: MIT
//! audiocodec.library: sound decoded from what it is coded in into 16-bit
//! samples, on the disk in LIBS:.
//!
//! A program opens a stream (OpenAudioStream) on a file, a file it has
//! open, bytes it holds in memory (SINCE 1.19), or a function of its own
//! that hands the bytes over; the library
//! finds out what the sound is by its first bytes, reads ahead of the
//! decoder in its own buffer, and hands the samples out as the program
//! asks for them (DecodeAudio) - a piece at a time, so a song is never
//! decoded whole. The kinds are WAV (`wav/`), MP3 (`mp3/`: the Layer III
//! decoder, `layer3.zig`, and the stream around it, `_mp3.zig`), FLAC
//! (`flac/`: a frame, `frame.zig`, and the stream, `_flac.zig`), Vorbis
//! in Ogg (`ogg/`: pages and packets; `vorbis/`: the setup, a packet, the
//! inverse MDCT, the stream, and the comments FLAC shares) and AAC
//! (`aac/`). A container - an MP4, a Matroska file - is read through
//! media.library (`stream/_media.zig`), and its track's packets decoded
//! by their codec's code.
//!
//! A stream is its opener's: everything about it is in the stream, and the
//! base, shared by every opener, holds only the libraries it works through.
//! So a stream can be handed to another task, which goes on with it - its
//! file is read through dos, which answers any task.
//!
//! **The kinds are modules** in LIBS:codecs/ (`<kind>.zig`,
//! acodec_module.zig, sdk/libs/audiocodec/acodec.zig): the library finds out
//! what a stream is, opens its kind's module by name and keeps the source,
//! so a kind is replaced without the library and a machine loads only the
//! ones it plays.
//!
//! **Encoding** goes the other way (`encode/`): an encoder takes 16-bit
//! samples and hands out packets, each as media.library writes one, coded
//! by the module whose tag says it encodes the kind - AAC-LC in
//! aac.acodec.
//!
//! **Converting rates** (`resample/`): a resampler takes frames at one
//! rate and makes them at another, a block at a time, through a
//! low-pass filter that keeps the sound from folding back into its band
//! - for an encoder that codes at a rate of its own, and for anything
//! recorded at the rate its way in runs at.
//!
//! The jump table is audiocodec_lvo.zig, the ROM tag, init and expunge
//! audiocodec_init.zig, the base audiocodec_base.zig. Each call is a file
//! under its area: `stream/` (opening, decoding, seeking, closing),
//! `encode/`, `resample/`, `identify/`, `text/`.

const sdk = @import("sdk");
const ExecBase = sdk.interface.exec.ExecBase;
const audiocodec_init = @import("audiocodec_init.zig");

comptime {
    _ = &audiocodec_init.audiocodec_library_tag;
}

/// The ROM tag, for the host tests that make the library from it.
pub const audiocodec_library_tag = audiocodec_init.audiocodec_library_tag;

/// A library is not a command. Whoever runs this file gets nothing done
/// and a return code that says so.
export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    sdk.exec.kprintf(sys, "%s is a library, not a command\n", .{audiocodec_init.LIBRARY_NAME});
    return 20; // RETURN_FAIL, without opening dos.library to say it
}

/// The "$VER:" string, which `Version <file>` looks for.
export const version_tag: [audiocodec_init.LIBRARY_VERSION_STRING.len:0]u8 linksection(".version") = audiocodec_init.LIBRARY_VERSION_STRING.*;
