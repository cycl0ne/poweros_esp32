// SPDX-License-Identifier: MIT
//! Two USB audio functions' configuration descriptors as the devices
//! send them, for the tests of uac.device: a headset's speaker and
//! microphone, and a webcam's microphone.

const sdk = @import("sdk");
const d = sdk.usb.descriptors;

/// A headset as its descriptors come, read from a USB headphone set
/// with a C-Media chip (0d8c:000c), full speed. Control interface 0:
/// USB streaming in (1) and a microphone (2); a speaker out (6) fed by
/// feature unit 9 - mute on the master, volume on both sides - fed by
/// mixer 15 of the stream and the microphone's monitor (feature unit 13);
/// USB streaming out (7) fed by selector 8, fed by feature unit 10 -
/// mute, volume and gain control on the master - fed by the microphone.
/// Interface 1 plays 16-bit stereo at 48 or 44.1 kHz on OUT endpoint 1,
/// adaptive; interface 2 records 16-bit mono at 48 or 44.1 kHz on IN
/// endpoint 2, asynchronous, 100-byte packets; interface 3 is its
/// buttons. Its microphone's format descriptor starts at byte 198.
pub const headset = [_]u8{ 9, d.USB_DT_CONFIG, 253, 0, 4, 1, 0, 0xA0, 50 } ++
    [_]u8{ 9, d.USB_DT_INTERFACE, 0, 0, 0, d.USB_CLASS_AUDIO, d.AUDIO_SUBCLASS_CONTROL, 0, 0 } ++
    [_]u8{ 10, d.USB_DT_CS_INTERFACE, d.UAC_HEADER, 0x00, 0x01, 100, 0, 2, 1, 2 } ++
    [_]u8{ 12, d.USB_DT_CS_INTERFACE, d.UAC_INPUT_TERMINAL, 1, 0x01, 0x01, 0, 2, 0x03, 0x00, 0, 0 } ++
    [_]u8{ 12, d.USB_DT_CS_INTERFACE, d.UAC_INPUT_TERMINAL, 2, 0x01, 0x02, 0, 1, 0x01, 0x00, 0, 0 } ++
    [_]u8{ 9, d.USB_DT_CS_INTERFACE, d.UAC_OUTPUT_TERMINAL, 6, 0x01, 0x03, 0, 9, 0 } ++
    [_]u8{ 9, d.USB_DT_CS_INTERFACE, d.UAC_OUTPUT_TERMINAL, 7, 0x01, 0x01, 0, 8, 0 } ++
    [_]u8{ 7, d.USB_DT_CS_INTERFACE, d.UAC_SELECTOR_UNIT, 8, 1, 10, 0 } ++
    [_]u8{ 10, d.USB_DT_CS_INTERFACE, d.UAC_FEATURE_UNIT, 9, 15, 1, 0x01, 0x02, 0x02, 0 } ++
    [_]u8{ 9, d.USB_DT_CS_INTERFACE, d.UAC_FEATURE_UNIT, 10, 2, 1, 0x43, 0x00, 0 } ++
    [_]u8{ 9, d.USB_DT_CS_INTERFACE, d.UAC_FEATURE_UNIT, 13, 2, 1, 0x03, 0x00, 0 } ++
    [_]u8{ 13, d.USB_DT_CS_INTERFACE, d.UAC_MIXER_UNIT, 15, 2, 1, 13, 2, 0x03, 0x00, 0, 0x00, 0 } ++
    [_]u8{ 9, d.USB_DT_INTERFACE, 1, 0, 0, d.USB_CLASS_AUDIO, d.AUDIO_SUBCLASS_STREAMING, 0, 0 } ++
    [_]u8{ 9, d.USB_DT_INTERFACE, 1, 1, 1, d.USB_CLASS_AUDIO, d.AUDIO_SUBCLASS_STREAMING, 0, 0 } ++
    [_]u8{ 7, d.USB_DT_CS_INTERFACE, d.UAC_AS_GENERAL, 1, 1, 0x01, 0x00 } ++
    [_]u8{ 14, d.USB_DT_CS_INTERFACE, d.UAC_FORMAT_TYPE, d.UAC_FORMAT_TYPE_I, 2, 2, 16, 2, 0x80, 0xBB, 0x00, 0x44, 0xAC, 0x00 } ++
    [_]u8{ 9, d.USB_DT_ENDPOINT, 0x01, 0x09, 0xC8, 0x00, 1, 0, 0 } ++
    [_]u8{ 7, d.USB_DT_CS_ENDPOINT, d.UAC_EP_GENERAL, 0x01, 1, 0x01, 0x00 } ++
    [_]u8{ 9, d.USB_DT_INTERFACE, 2, 0, 0, d.USB_CLASS_AUDIO, d.AUDIO_SUBCLASS_STREAMING, 0, 0 } ++
    [_]u8{ 9, d.USB_DT_INTERFACE, 2, 1, 1, d.USB_CLASS_AUDIO, d.AUDIO_SUBCLASS_STREAMING, 0, 0 } ++
    [_]u8{ 7, d.USB_DT_CS_INTERFACE, d.UAC_AS_GENERAL, 7, 1, 0x01, 0x00 } ++
    [_]u8{ 14, d.USB_DT_CS_INTERFACE, d.UAC_FORMAT_TYPE, d.UAC_FORMAT_TYPE_I, 1, 2, 16, 2, 0x80, 0xBB, 0x00, 0x44, 0xAC, 0x00 } ++
    [_]u8{ 9, d.USB_DT_ENDPOINT, 0x82, 0x05, 0x64, 0x00, 1, 0, 0 } ++
    [_]u8{ 7, d.USB_DT_CS_ENDPOINT, d.UAC_EP_GENERAL, 0x01, 0, 0x00, 0x00 } ++
    [_]u8{ 9, d.USB_DT_INTERFACE, 3, 0, 1, d.USB_CLASS_HID, 0, 0, 0 } ++
    [_]u8{ 9, d.USB_DT_HID, 0x00, 0x01, 0, 1, d.USB_DT_REPORT, 50, 0 } ++
    [_]u8{ 7, d.USB_DT_ENDPOINT, 0x83, 0x03, 0x04, 0x00, 32 };

/// A webcam's microphone, read from a Logitech HD Pro Webcam C920
/// (046d:082d), high speed - its video interfaces cut to the first
/// setting with an endpoint. The audio function is interfaces 2 and 3:
/// a microphone (1) through feature unit 5 - mute and volume on the
/// master - to USB streaming out (3); three settings of 16-bit stereo,
/// one rate each - 16, 24 and 32 kHz - on IN endpoint 2, asynchronous,
/// every 8 microframes, packets of 68, 100 and 132 bytes.
pub const webcam = [_]u8{ 9, d.USB_DT_CONFIG, 244, 0, 4, 1, 0, 0x80, 250 } ++
    [_]u8{ 8, d.USB_DT_INTERFACE_ASSOCIATION, 0, 2, 0x0E, 3, 0, 0 } ++
    [_]u8{ 9, d.USB_DT_INTERFACE, 0, 0, 1, 0x0E, 1, 0, 0 } ++
    [_]u8{ 9, d.USB_DT_INTERFACE, 1, 0, 0, 0x0E, 2, 0, 0 } ++
    [_]u8{ 9, d.USB_DT_INTERFACE, 1, 1, 1, 0x0E, 2, 0, 0 } ++
    [_]u8{ 7, d.USB_DT_ENDPOINT, 0x81, 0x05, 0xC0, 0x00, 1 } ++
    [_]u8{ 8, d.USB_DT_INTERFACE_ASSOCIATION, 2, 2, d.USB_CLASS_AUDIO, d.AUDIO_SUBCLASS_STREAMING, 0, 0 } ++
    [_]u8{ 9, d.USB_DT_INTERFACE, 2, 0, 0, d.USB_CLASS_AUDIO, d.AUDIO_SUBCLASS_CONTROL, 0, 0 } ++
    [_]u8{ 9, d.USB_DT_CS_INTERFACE, d.UAC_HEADER, 0x00, 0x01, 38, 0, 1, 3 } ++
    [_]u8{ 12, d.USB_DT_CS_INTERFACE, d.UAC_INPUT_TERMINAL, 1, 0x01, 0x02, 0, 1, 0x03, 0x00, 0, 0 } ++
    [_]u8{ 9, d.USB_DT_CS_INTERFACE, d.UAC_OUTPUT_TERMINAL, 3, 0x01, 0x01, 0, 5, 0 } ++
    [_]u8{ 8, d.USB_DT_CS_INTERFACE, d.UAC_FEATURE_UNIT, 5, 1, 1, 0x03, 0 } ++
    [_]u8{ 9, d.USB_DT_INTERFACE, 3, 0, 0, d.USB_CLASS_AUDIO, d.AUDIO_SUBCLASS_STREAMING, 0, 0 } ++
    [_]u8{ 9, d.USB_DT_INTERFACE, 3, 1, 1, d.USB_CLASS_AUDIO, d.AUDIO_SUBCLASS_STREAMING, 0, 0 } ++
    [_]u8{ 7, d.USB_DT_CS_INTERFACE, d.UAC_AS_GENERAL, 3, 255, 0x01, 0x00 } ++
    [_]u8{ 11, d.USB_DT_CS_INTERFACE, d.UAC_FORMAT_TYPE, d.UAC_FORMAT_TYPE_I, 2, 2, 16, 1, 0x80, 0x3E, 0x00 } ++
    [_]u8{ 9, d.USB_DT_ENDPOINT, 0x82, 0x05, 0x44, 0x00, 4, 0, 0 } ++
    [_]u8{ 7, d.USB_DT_CS_ENDPOINT, d.UAC_EP_GENERAL, 0x01, 0, 0x00, 0x00 } ++
    [_]u8{ 9, d.USB_DT_INTERFACE, 3, 2, 1, d.USB_CLASS_AUDIO, d.AUDIO_SUBCLASS_STREAMING, 0, 0 } ++
    [_]u8{ 7, d.USB_DT_CS_INTERFACE, d.UAC_AS_GENERAL, 3, 255, 0x01, 0x00 } ++
    [_]u8{ 11, d.USB_DT_CS_INTERFACE, d.UAC_FORMAT_TYPE, d.UAC_FORMAT_TYPE_I, 2, 2, 16, 1, 0xC0, 0x5D, 0x00 } ++
    [_]u8{ 9, d.USB_DT_ENDPOINT, 0x82, 0x05, 0x64, 0x00, 4, 0, 0 } ++
    [_]u8{ 7, d.USB_DT_CS_ENDPOINT, d.UAC_EP_GENERAL, 0x01, 0, 0x00, 0x00 } ++
    [_]u8{ 9, d.USB_DT_INTERFACE, 3, 3, 1, d.USB_CLASS_AUDIO, d.AUDIO_SUBCLASS_STREAMING, 0, 0 } ++
    [_]u8{ 7, d.USB_DT_CS_INTERFACE, d.UAC_AS_GENERAL, 3, 255, 0x01, 0x00 } ++
    [_]u8{ 11, d.USB_DT_CS_INTERFACE, d.UAC_FORMAT_TYPE, d.UAC_FORMAT_TYPE_I, 2, 2, 16, 1, 0x00, 0x7D, 0x00 } ++
    [_]u8{ 9, d.USB_DT_ENDPOINT, 0x82, 0x05, 0x84, 0x00, 4, 0, 0 } ++
    [_]u8{ 7, d.USB_DT_CS_ENDPOINT, d.UAC_EP_GENERAL, 0x01, 0, 0x00, 0x00 };
