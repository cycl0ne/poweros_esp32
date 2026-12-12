// SPDX-License-Identifier: MPL-2.0
//! What a codec is asked and told, by the names the specification gives.
//!
//! **A verb is twenty bits**: either twelve of verb and eight of
//! payload, or four and sixteen. Which it is belongs to the verb, so
//! each one here is a function that builds the whole twenty bits from
//! what it takes, and nothing has to remember which shape a verb has.
//!
//! **Reading is a parameter, mostly.** One verb - get parameter - reads
//! everything a node says about itself, with a parameter number saying
//! which thing; the rest read and write state. A node that does not have
//! a parameter answers zero for it, which is why a codec can be walked
//! without knowing what it is.

/// Get a parameter of a node: twelve bits of verb, the parameter in the
/// low eight.
pub fn parameter(which: u8) u20 {
    return 0xf_0000 | @as(u20, which);
}

/// The parameters a node may have.
pub const param_vendor_id: u8 = 0x00;
pub const param_revision: u8 = 0x02;
/// Which nodes are below this one: the first of them in the high half,
/// how many in the low.
pub const param_node_count: u8 = 0x04;
/// What a function group is for: an audio one answers 1 in its low byte.
pub const param_function_type: u8 = 0x05;
/// What a widget is and what it can do.
pub const param_widget_cap: u8 = 0x09;
/// The rates and sample sizes a converter takes.
pub const param_pcm: u8 = 0x0a;
/// The kinds of stream it takes.
pub const param_stream_formats: u8 = 0x0b;
/// What a pin can do.
pub const param_pin_cap: u8 = 0x0c;
/// What its amplifiers can do, on the way in and on the way out.
pub const param_in_amp_cap: u8 = 0x0d;
pub const param_out_amp_cap: u8 = 0x12;
/// How many nodes this one can take its input from.
pub const param_connections: u8 = 0x0e;
/// Which power states it has.
pub const param_power_states: u8 = 0x0f;

/// An audio function group, as `param_function_type` answers.
pub const function_audio: u8 = 0x01;

/// What a widget is, in the high bits of `param_widget_cap`.
pub const widget_output: u4 = 0x0;
pub const widget_input: u4 = 0x1;
pub const widget_mixer: u4 = 0x2;
pub const widget_selector: u4 = 0x3;
pub const widget_pin: u4 = 0x4;
pub const widget_power: u4 = 0x5;
pub const widget_volume_knob: u4 = 0x6;
pub const widget_beep: u4 = 0x7;

pub fn widgetKind(capability: u32) u4 {
    return @truncate(capability >> 20);
}

/// `param_widget_cap`'s own bits.
pub const widget_stereo: u32 = 1 << 0;
pub const widget_in_amp: u32 = 1 << 1;
pub const widget_out_amp: u32 = 1 << 2;
pub const widget_amp_override: u32 = 1 << 3;
pub const widget_format_override: u32 = 1 << 4;
pub const widget_striped: u32 = 1 << 5;
pub const widget_unsolicited: u32 = 1 << 7;
pub const widget_conn_list: u32 = 1 << 8;
pub const widget_digital: u32 = 1 << 9;
pub const widget_power_control: u32 = 1 << 10;

/// One entry of a node's connection list. The answer holds several
/// entries at once - four of a byte each, or two of a short - and which
/// it is comes from the length the node reported.
pub fn connectionList(from: u8) u20 {
    return 0xf_0200 | @as(u20, from);
}

/// Which one of a node's inputs it takes, for a node that takes one at a
/// time: a selector's choice, and a pin's where it has more than one
/// thing wired to it. A mixer has no choice to make - it sums what comes
/// in - and is opened by its input amplifiers instead.
pub const connection_select_get: u20 = 0xf_0100;
pub fn connectionSelectSet(index: u8) u20 {
    return 0x7_0100 | @as(u20, index);
}

/// `param_connections`: how many entries, and whether they are shorts.
pub const connections_count: u32 = 0x7f;
pub const connections_long: u32 = 1 << 7;

/// A pin's configuration default: what the machine's maker wired it to,
/// which is where what a pin is for comes from.
pub const pin_config_default: u20 = 0xf_1c00;

/// Its fields.
pub fn pinConnectivity(config: u32) u2 {
    return @truncate(config >> 30);
}
pub fn pinDevice(config: u32) u4 {
    return @truncate(config >> 20);
}
pub fn pinColour(config: u32) u4 {
    return @truncate(config >> 12);
}
pub fn pinLocation(config: u32) u6 {
    return @truncate(config >> 24);
}

/// The two halves of `pinLocation`: whether the pin is on the machine's
/// outside, inside it, or on a box of its own, and which side of that it
/// is on.
pub fn locationGross(location: u6) u2 {
    return @truncate(location >> 4);
}
pub fn locationSide(location: u6) u4 {
    return @truncate(location);
}
pub const location_external: u2 = 0;
pub const location_internal: u2 = 1;
pub const location_rear: u4 = 0x1;
pub const location_front: u4 = 0x2;

/// What `pinConnectivity` says: a jack on the outside of the machine,
/// nothing at all, something fixed inside it, or both.
pub const connectivity_jack: u2 = 0;
pub const connectivity_none: u2 = 1;
pub const connectivity_fixed: u2 = 2;
pub const connectivity_both: u2 = 3;

/// What `pinDevice` says a pin is for.
pub const device_line_out: u4 = 0x0;
pub const device_speaker: u4 = 0x1;
pub const device_headphone: u4 = 0x2;
pub const device_cd: u4 = 0x3;
pub const device_spdif_out: u4 = 0x4;
pub const device_digital_out: u4 = 0x5;
pub const device_modem_line: u4 = 0x6;
pub const device_modem_handset: u4 = 0x7;
pub const device_line_in: u4 = 0x8;
pub const device_aux: u4 = 0x9;
pub const device_mic: u4 = 0xa;
pub const device_telephony: u4 = 0xb;
pub const device_spdif_in: u4 = 0xc;
pub const device_digital_in: u4 = 0xd;
pub const device_other: u4 = 0xf;

/// Whether what a pin is for is sound coming into the machine: such a
/// pin is a way in, whatever else it could do, and never a way out.
pub fn deviceIsInput(device: u4) bool {
    return switch (device) {
        device_cd, device_line_in, device_aux, device_mic, device_spdif_in, device_digital_in => true,
        else => false,
    };
}

/// `param_pin_cap`'s bits: what a pin can do at all.
pub const pin_cap_impedance: u32 = 1 << 0;
pub const pin_cap_trigger: u32 = 1 << 1;
pub const pin_cap_presence: u32 = 1 << 2;
pub const pin_cap_headphone: u32 = 1 << 3;
pub const pin_cap_output: u32 = 1 << 4;
pub const pin_cap_input: u32 = 1 << 5;
pub const pin_cap_balanced: u32 = 1 << 6;
pub const pin_cap_hdmi: u32 = 1 << 7;
pub const pin_cap_vref: u32 = 0x0000_ff00;
/// The bias voltages a pin can put on what is plugged into it, inside
/// `pin_cap_vref`: none, half the supply, ground, four fifths, all of it.
/// A microphone with an amplifier of its own in the capsule is powered by
/// it.
pub const pin_cap_vref_hiz: u32 = 1 << 8;
pub const pin_cap_vref_50: u32 = 1 << 9;
pub const pin_cap_vref_ground: u32 = 1 << 10;
pub const pin_cap_vref_80: u32 = 1 << 12;
pub const pin_cap_vref_100: u32 = 1 << 13;
pub const pin_cap_eapd: u32 = 1 << 16;
pub const pin_cap_display_port: u32 = 1 << 24;
pub const pin_cap_high_bit_rate: u32 = 1 << 27;

/// A pin's control: whether it drives what is plugged into it, hears it,
/// and whether its headphone amplifier is on.
pub const pin_control_get: u20 = 0xf_0700;
pub fn pinControlSet(bits: u8) u20 {
    return 0x7_0700 | @as(u20, bits);
}
pub const pin_control_out: u8 = 1 << 6;
pub const pin_control_in: u8 = 1 << 5;
pub const pin_control_headphone: u8 = 1 << 7;
/// Which of the bias voltages of `pin_cap_vref_*` a pin taking sound in
/// puts out, in the control's low three bits.
pub const pin_control_vref_hiz: u8 = 0;
pub const pin_control_vref_50: u8 = 1;
pub const pin_control_vref_ground: u8 = 2;
pub const pin_control_vref_80: u8 = 4;
pub const pin_control_vref_100: u8 = 5;

/// A pin's external amplifier, where it has one to power.
pub const eapd_get: u20 = 0xf_0c00;
pub fn eapdSet(bits: u8) u20 {
    return 0x7_0c00 | @as(u20, bits);
}
pub const eapd_btl: u8 = 1 << 0;
pub const eapd_enable: u8 = 1 << 1;
pub const eapd_left_right_swap: u8 = 1 << 2;

/// Which stream a converter takes its samples from, and which channel of
/// it is its first: the stream in the high four bits, the channel in the
/// low four.
pub const stream_channel_get: u20 = 0xf_0600;
pub fn streamChannelSet(stream: u4, channel: u4) u20 {
    return 0x7_0600 | (@as(u20, stream) << 4) | @as(u20, channel);
}

/// The shape of the samples a converter is given: sixteen bits of
/// payload, the same shape the controller's own stream descriptor takes.
pub const format_get: u20 = 0xa_0000;
pub fn formatSet(format: u16) u20 {
    return 0x2_0000 | @as(u20, format);
}

/// What a converter that leaves the chip as a digital stream does with
/// it. The first bit is the one that matters: a digital converter passes
/// nothing at all until it is set, whatever stream and shape the
/// converter has been given, which is the one thing a digital way out
/// wants that an analog one does not. The rest say what the samples are
/// to be called in the status that goes with them.
pub const digital_get: u20 = 0xf_0d00;
pub fn digitalSet(bits: u8) u20 {
    return 0x7_0d00 | @as(u20, bits);
}
pub const digital_enable: u8 = 1 << 0;
pub const digital_validity: u8 = 1 << 1;
pub const digital_validity_set: u8 = 1 << 2;
pub const digital_copyright: u8 = 1 << 4;
pub const digital_not_audio: u8 = 1 << 5;

/// A node's power state, which has to be the working one before it does
/// anything.
pub const power_get: u20 = 0xf_0500;
pub fn powerSet(state: u8) u20 {
    return 0x7_0500 | @as(u20, state);
}
pub const power_d0: u8 = 0;
pub const power_d3: u8 = 3;

/// An amplifier's gain and whether it is muted. Reading takes which
/// amplifier and which side; writing says which of them it is setting.
pub fn ampGet(output: bool, left: bool, index: u8) u20 {
    const which: u20 = (if (output) @as(u20, 1) << 15 else 0) | (if (left) @as(u20, 1) << 13 else 0);
    return 0xb_0000 | which | @as(u20, index);
}
pub fn ampSet(output: bool, input: bool, left: bool, right: bool, index: u8, mute: bool, gain: u7) u20 {
    var payload: u20 = 0x3_0000;
    if (output) payload |= 1 << 15;
    if (input) payload |= 1 << 14;
    if (left) payload |= 1 << 13;
    if (right) payload |= 1 << 12;
    payload |= @as(u20, index) << 8;
    if (mute) payload |= 1 << 7;
    payload |= gain;
    return payload;
}

/// What an amplifier can do, as `param_out_amp_cap` answers: how many
/// steps it has, how large a step is, and which step is no change.
pub fn ampSteps(capability: u32) u8 {
    return @truncate((capability >> 8) & 0x7f);
}
pub fn ampStepSize(capability: u32) u8 {
    return @truncate((capability >> 16) & 0x7f);
}
pub fn ampOffset(capability: u32) u8 {
    return @truncate(capability & 0x7f);
}
pub const amp_can_mute: u32 = 1 << 31;

/// `param_pcm`: which rates and which sample sizes a converter takes.
pub const pcm_rate_8000: u32 = 1 << 0;
pub const pcm_rate_11025: u32 = 1 << 1;
pub const pcm_rate_16000: u32 = 1 << 2;
pub const pcm_rate_22050: u32 = 1 << 3;
pub const pcm_rate_32000: u32 = 1 << 4;
pub const pcm_rate_44100: u32 = 1 << 5;
pub const pcm_rate_48000: u32 = 1 << 6;
pub const pcm_rate_88200: u32 = 1 << 7;
pub const pcm_rate_96000: u32 = 1 << 8;
pub const pcm_rate_176400: u32 = 1 << 9;
pub const pcm_rate_192000: u32 = 1 << 10;
/// Which of those bits a rate is, so that what a converter says it
/// takes and what something else says it takes can be held against each
/// other. Zero for a rate none of them names.
pub fn rateBit(rate: u32) u32 {
    return switch (rate) {
        8_000 => pcm_rate_8000,
        11_025 => pcm_rate_11025,
        16_000 => pcm_rate_16000,
        22_050 => pcm_rate_22050,
        32_000 => pcm_rate_32000,
        44_100 => pcm_rate_44100,
        48_000 => pcm_rate_48000,
        88_200 => pcm_rate_88200,
        96_000 => pcm_rate_96000,
        176_400 => pcm_rate_176400,
        192_000 => pcm_rate_192000,
        else => 0,
    };
}

pub const pcm_bits_8: u32 = 1 << 16;
pub const pcm_bits_16: u32 = 1 << 17;
pub const pcm_bits_20: u32 = 1 << 18;
pub const pcm_bits_24: u32 = 1 << 19;
pub const pcm_bits_32: u32 = 1 << 20;

/// Whether anything is plugged into a pin. A pin whose capability asks
/// for it is triggered first, which has it look rather than answer what
/// it last saw.
pub const pin_sense_get: u20 = 0xf_0900;
pub const pin_sense_trigger: u20 = 0x7_0900;
pub const pin_sense_present: u32 = 1 << 31;
/// For a display pin: the data about the far end has arrived.
pub const pin_sense_described: u32 = 1 << 30;

/// The data a display pin holds about what is at the far end of the
/// link: how long it is - the payload asks for that buffer's size and
/// not another's - and a byte of it at a time, each answer saying
/// whether there was anything to read.
pub const eld_size: u20 = 0xf_2e08;
pub fn eldByte(at: u8) u20 {
    return 0xf_2f00 | @as(u20, at);
}
pub const eld_byte_valid: u32 = 1 << 31;
pub const eld_byte_data: u32 = 0xff;

/// How many channels a converter sends, less one. A display link is told
/// this as well as the shape of the samples: the link carries the count
/// in its own packets, which is not read out of the format.
pub const channel_count_get: u20 = 0xf_2d00;
pub fn channelCountSet(channels: u8) u20 {
    return 0x7_2d00 | @as(u20, channels - 1);
}

/// Which channels of the stream go to which of a display pin's slots.
pub fn channelSlotSet(slot: u4, channel: u4) u20 {
    return 0x7_3400 | (@as(u20, channel) << 4) | @as(u20, slot);
}

/// A display pin's data island packets: which one is being written, the
/// bytes of it, and whether it is being sent.
pub fn dipIndexSet(index: u8) u20 {
    return 0x7_3000 | @as(u20, index);
}
pub fn dipDataSet(byte: u8) u20 {
    return 0x7_3100 | @as(u20, byte);
}
pub fn dipTransmitSet(bits: u8) u20 {
    return 0x7_3200 | @as(u20, bits);
}
/// The packet is sent with every frame.
pub const dip_transmit_best: u8 = 0xc0;

// --- the display links of one vendor's codec --------------------------------------

/// The vendor whose codec sits in front of its display engine and takes
/// a link's slots, the speakers its packet names and the ramp of its
/// converters through verbs of its own. The standard slot and packet
/// verbs above fall on nothing there: the engine behind the codec builds
/// the packet itself, out of these and the shape of the samples.
pub const vendor_amd: u16 = 0x1002;

/// The device of that vendor's whose codec takes the slots one at a time
/// from revision 3 on - the revision id in the second byte of the root's
/// `param_revision` - and is told how fast to ramp. Every other codec of
/// the vendor takes them in pairs, the first channel of a pair naming
/// both, and has no ramp to set.
pub const amd_single_device: u16 = 0xaa01;
pub const amd_single_revision: u32 = 0x0300;
pub const amd_revision_mask: u32 = 0xff00;

/// Which channel of the stream one of the link's slots carries, and
/// whether it carries one at all: the channel in the high four bits of
/// the payload, the slot switched on in the lowest. A slot that is not
/// switched on carries nothing, whatever the stream holds. The slots'
/// verbs are not in order: the even ones come first, a verb each, and
/// the odd ones fourteen verbs on.
pub fn amdSlotSet(slot: u3, channel: u4) u20 {
    return amdSlot(0x777, slot) | @as(u20, channel) << 4 | amd_slot_on;
}
pub fn amdSlotOff(slot: u3) u20 {
    return amdSlot(0x777, slot);
}
pub fn amdSlotGet(slot: u3) u20 {
    return amdSlot(0xf77, slot);
}
pub const amd_slot_on: u20 = 1 << 0;

fn amdSlot(verb: u12, slot: u3) u20 {
    const step = @as(u12, slot / 2) + @as(u12, slot % 2) * 0xe;
    return @as(u20, verb + step) << 8;
}

/// How the slots are given out: in pairs, or one at a time.
pub const amd_mode_get: u20 = 0xf_8900;
pub fn amdModeSet(mode: u8) u20 {
    return 0x7_8900 | @as(u20, mode);
}
pub const amd_mode_paired: u8 = 0;
pub const amd_mode_single: u8 = 1;

/// Which speakers the link's packet says the channels are for: the
/// allocation number the packet carries, zero being the front left and
/// right.
pub const amd_speakers_get: u20 = 0xf_7100;
pub fn amdSpeakersSet(allocation: u8) u20 {
    return 0x7_7100 | @as(u20, allocation);
}

/// What the packet says about mixing the channels down at the far end:
/// that it may, at no level shift.
pub fn amdDownmixSet(bits: u8) u20 {
    return 0x7_7200 | @as(u20, bits);
}

/// How fast a converter ramps its sound in when a stream starts and out
/// when it stops, so that neither is a click. A converter's own register,
/// not the pin's. Samples of sound take this rate; a stream that is not
/// sound - coded audio passed through - takes none.
pub const amd_ramp_get: u20 = 0xf_7000;
pub fn amdRampSet(rate: u8) u20 {
    return 0x7_7000 | @as(u20, rate);
}
pub const amd_ramp_sound: u8 = 180;

/// What the display engine told a pin of the far end, a field at a time:
/// that codec holds no block of the far end's own. First the speakers it
/// names, as its speaker allocation block's first byte - the same verb a
/// converter answers its ramp to. Then its description of a kind of
/// sound, the kind's number written in bits 3 to 6 and the description
/// read as one word: the channels less one, the rates and the third byte
/// as the far end's own descriptor holds them, and for uncompressed sound
/// the rates two channels take in the top byte.
pub const amd_far_speakers_get: u20 = 0xf_7000;
pub const amd_far_speakers_mask: u32 = 0x7f;
pub fn amdFarSoundSet(kind: u4) u20 {
    return 0x7_7600 | @as(u20, kind) << 3;
}
pub const amd_far_sound_get: u20 = 0xf_7600;
pub const amd_far_channels_mask: u32 = 0x7;
pub const amd_far_rates_shift = 8;
pub const amd_far_stereo_rates_shift = 24;

/// Who the far end is, on a codec of the third revision on: a field
/// chosen and then read - the length of its name, and from the fifth
/// field on the name, a letter a field, at most eighteen.
pub fn amdFarInfoSet(field: u8) u20 {
    return 0x7_8000 | @as(u20, field);
}
pub const amd_far_info_get: u20 = 0xf_8100;
pub const amd_far_name_length: u8 = 2;
pub const amd_far_name: u8 = 5;
pub const amd_far_name_most = 18;
