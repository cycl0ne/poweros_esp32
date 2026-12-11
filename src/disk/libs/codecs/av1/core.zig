// SPDX-License-Identifier: MIT
//! The AV1 decoder as the codec module uses it, without anything of the
//! system but videoparse.library's events: the events in, the frames to
//! show out. And the encoder beside it (encode/), which codes with the
//! decoder's tables, CDFs, prediction, transforms and filters: pictures
//! in, key and inter frames' tiles out.

const common = @import("common.zig");
const decoder = @import("decoder.zig");
pub const Decoder = decoder.Decoder;
pub const Shown = decoder.Shown;
pub const Error = common.Error;
pub const Env = common.Env;
pub const Frame = common.Frame;
pub const Cores = common.Cores;
pub const max_slots = decoder.max_slots;

const encoder = @import("encode/encoder.zig");
pub const Encoder = encoder.Encoder;
pub const EncoderOptions = encoder.Options;
pub const EncodeError = encoder.Error;
/// What `Encoder.begin` decided for a picture, and what `Encoder.encode`
/// made of it.
pub const EncoderPlan = encoder.Plan;
pub const EncoderCoded = encoder.Coded;
pub const EncoderKind = encoder.Kind;
pub const EncoderPreset = encoder.Preset;
pub const RateControl = encoder.RateControl;
pub const qindexOfQp = encoder.qindexOfQp;

test {
    _ = @import("decoder.zig");
    _ = @import("recon.zig");
    _ = @import("encode/symbol.zig");
    _ = @import("encode/forward.zig");
    _ = @import("encode/cost.zig");
    _ = @import("encode/coeffs.zig");
    _ = @import("encode/rate.zig");
    _ = @import("encode/motion.zig");
    _ = @import("encode/encoder.zig");
}
