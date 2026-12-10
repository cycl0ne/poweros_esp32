// SPDX-License-Identifier: MIT
//! The H.264 decoder (ITU-T H.264 / ISO 14496-10) as the codec module
//! uses it, without anything of the system: videoparse.library's events
//! in, pictures out. And the encoder beside it (encode/), which codes
//! with the decoder's tables, prediction, transforms and filter: pictures
//! in, slices out.

const common = @import("common.zig");
pub const Decoder = @import("decoder.zig").Decoder;
pub const Error = @import("bits.zig").Error;
pub const Env = common.Env;
pub const Cores = common.Cores;
pub const Store = common.Store;
pub const params = @import("params.zig");
/// The slots the decoder asks the library for beyond the stream's own
/// (VPA_Slots).
pub const own_slots = @import("dpb.zig").own_slots;

const encoder = @import("encode/encoder.zig");
pub const Encoder = encoder.Encoder;
pub const EncoderOptions = encoder.Options;
pub const EncodeError = encoder.Error;
/// The encoder's bit writer, which a slice header is written with too.
pub const Writer = @import("encode/writer.zig").Writer;

test {
    _ = @import("bits.zig");
    _ = @import("cavlc.zig");
    _ = @import("cabac.zig");
    _ = @import("transform.zig");
    _ = @import("intra.zig");
    _ = @import("inter.zig");
    _ = @import("mb.zig");
    _ = @import("mvpred.zig");
    _ = @import("recon.zig");
    _ = @import("deblock.zig");
    _ = @import("dpb.zig");
    _ = @import("decoder.zig");
    _ = @import("encode/writer.zig");
    _ = @import("encode/cavlc.zig");
    _ = @import("encode/quant.zig");
    _ = @import("encode/cost.zig");
    _ = @import("encode/intra.zig");
    _ = @import("encode/layer.zig");
    _ = @import("encode/encoder.zig");
}
