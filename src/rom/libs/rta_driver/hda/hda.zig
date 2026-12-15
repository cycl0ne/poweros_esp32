// SPDX-License-Identifier: MPL-2.0
//! The machine's high definition audio controllers as sound outputs and
//! inputs: a unit for each controller, a sink for each output its codec
//! turns out to have and a source for each way in.
//!
//! **A controller is found, not described.** It is a function on PCI of
//! class 04 03 00 - an audio device with this programming interface - so
//! pci.library's walk is what says how many a machine has and where they
//! are, and no board writes any of it down. A machine often has two: the
//! chip's own codec, behind the jacks and the speakers, and the one on
//! the display side of the same chip, which is the sound that goes out
//! over a display link. They are the same controller twice, so they are
//! the same driver twice.
//!
//! **A codec is read.** The controller is a known register block, but
//! what is behind it is a graph the codec describes when asked: function
//! groups, converters that turn a stream into samples on a pin, pins
//! that leave the chip, and the mixers and selectors between them. So
//! nothing about a particular codec is written here. What a pin is for -
//! a green jack, a black one, a built-in speaker, a display link - is in
//! the pin's own configuration default, which is also where its name
//! comes from.
//!
//! **A sink is one way out.** Every pin a codec can reach from a
//! converter becomes a sink of its own, named and ordered by what the
//! pin is for: the speakers of a machine before a jack, a jack before a
//! display link, so a machine plays through what the person in front of
//! it expects without being asked. A jack that can tell is asked whether
//! anything is plugged into it as its sink is made, and one with nothing
//! in it goes after the display links.
//!
//! **A display link is an output while something is at its far end.** A
//! machine has a socket for every link its display engine has, and most
//! of them are empty; and the one a monitor is on carries sound only
//! once the display driver has switched its sound on, which may be after
//! the sinks are made. So a task of the driver's looks at every link
//! every two seconds (`watch`): a link with nothing at its end has its
//! sink taken off rta's list - one played through moves the machine on
//! to the next output - and one that has something again is given its
//! sink back, under the same name and so the same number, which is what
//! a preference names it by. Each is made at the start as the rest are,
//! so a machine that plays at once finds the monitor's, and is passed
//! over while nothing is there yet. Each sink takes a stream descriptor
//! of the controller when it is started and gives it back when it is
//! stopped, so two of them play at once on a controller that has two
//! descriptors free.
//!
//! **The ring is the controller's own.** A started sink is a buffer
//! descriptor list the controller walks round for ever, with an
//! interrupt at the end of every buffer: the interrupt signals the task
//! that started the sink, and the task fills the buffers played since it
//! was last here, the oldest first, one a call until there is none.
//! Nothing is ever started again. Which buffers those are, the interrupts
//! counted say and the controller's position has the last word on
//! (`position.zig`): two buffer ends before the interrupt is served are
//! one interrupt - in QEMU whenever its audio timer comes late - and a
//! count left behind by three would have the task fill the buffer being
//! played, a sliver of the sound of a ring ago at the start of every
//! buffer. A task woken late loses nothing while the ring still holds
//! what it has not had; only buffers it is later than that for are
//! played again, and counted.
//!
//! **Every interrupt is served until none is left.** A machine's
//! controller sends its interrupt as a message (MSI), once, as its
//! interrupt goes from nothing raised to something raised; a stream that
//! ends a buffer while the server clears another keeps it raised, and no
//! message comes again - every stream stops for good, a recording waits
//! for ever and so does every write. The server (`interrupt.zig`) reads
//! the controller's status again after each round and clears every
//! stream it names, as Linux does, until it reads nothing. The
//! controller is reset clean at the start whatever a firmware left
//! running, and a stream whose run bit does not read back is said at
//! once (`controller.zig`, `stream.zig`).
//!
//! **A source is a way in, and an input stream.** Every pin the codec
//! has wired as a microphone, a line in or an aux input, with the input
//! converter that reaches it (`input.zig`), becomes a source - named for
//! the pin, `Mic`, `Front mic`, `Internal mic`, `Line in`, and ordered so
//! that a microphone plugged into a jack is recorded before one built
//! into the machine and both before a line in, a jack with nothing in it
//! after them all. A jack that can tell is looked at by the same watch as
//! the display links, every two seconds (`listen`): a plug put in or
//! pulled out moves its source on rta's list (SetSourcePri) and says
//! which it is (SetSourcePlugged), so a microphone plugged in after the
//! start is the one the next recording takes. A recording already
//! running goes on from the source it started on. A started source takes an input stream descriptor of
//! the controller and runs on a ring of its own, eight buffers of 256
//! frames, 16-bit stereo, at any rate its converter takes: the
//! controller writes the converter's samples into it and raises the same
//! interrupt at the end of each buffer, which signals the task that
//! started the source; the count is held to the position as a sink's
//! is. The buffers are handed out in turn, the oldest first, each once a
//! buffer after it has finished too - a buffer's time later than it could
//! be, which is room for a controller that raises its interrupt as the
//! last bytes are still on their way to memory - and while the
//! controller has not come round to write it again: a task late by up to
//! six buffers loses nothing. Input streams carry tags of their own,
//! after the outputs', so that no tag is two streams' on the link. A
//! source and the sinks run side by side: the descriptors of the two
//! kinds are separate, and so are their converters.
//!
//! **It comes up with the cold start**, as the other sound drivers do:
//! it opens rta.library, hands in a driver of the sink kind, and makes
//! its sinks. pci.library is in the ROM of a board that has this and
//! comes up ahead of it, so the functions are found and their registers
//! placed by the time this looks for them.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const ExecBase = sdk.interface.exec.ExecBase;
const rta = sdk.rta;
const timer = sdk.devices.timer;
const pci = sdk.pci;
const PCIBase = sdk.interface.pci.PCIBase;
const RtaBase = sdk.interface.rta.RtaBase;
const TagItem = sdk.utility.TagItem;
const regs = @import("regs.zig");
const controller = @import("controller.zig");
const Controller = controller.Controller;
const codec_file = @import("codec.zig");
const stream_file = @import("stream.zig");
const display = @import("display.zig");
const position = @import("position.zig");
const input_file = @import("input.zig");
const interrupt = @import("interrupt.zig");
const verbs = @import("verbs.zig");
const err = rta.errors;

const MODULE_NAME = "rta-hda";
const DRIVER_NAME = "hda";
const VERSION = 1;
/// 12: the buffer to fill held to the controller's position - two
/// buffer ends before the interrupt is served are one interrupt (in QEMU
/// whenever its audio timer comes late), and the count, three short of
/// the ring of four, named the buffer being played, which the task filled
/// as the controller read it: a sliver of the sound of a ring ago at the
/// start of every buffer, 340 a second, until the stream started again.
/// Each take reads the stream's link position and moves the count to it,
/// a position in the last of a buffer by the FIFO's size taken as the
/// link lagging the fetch (as snd-hda-intel's position check), one that
/// does not move not believed; ends the count did not see are buffers
/// missed. The same for a way in's ring.
/// 13: the interrupt served until nothing is raised - the status read
/// again after each round, ten at most, every stream's raised bits
/// cleared as snd-hda-intel does: a way in and a way out ending together
/// left one raised, and a controller that sends its message only as the
/// interrupt rises sent none again - every stream stopped, a recording
/// never ended (the NUC); the controller reset clean - streams and rings
/// stopped before, what they raised cleared after, no codec may wake it;
/// a stream whose run bit does not read back is said at once, one that
/// will not stop is reset; buffers handed in turn, oldest first, until
/// none - a task late by up to a ring less two buffers loses nothing;
/// which codecs answered before the reset cleared before it, as
/// snd_hdac_bus_reset_link does, so a codec gone since is not read as
/// there; a ring whose position is not followed keeps one more buffer
/// back; a stream that does not start has its way out or in switched
/// off again.
const REVISION = 13;
const BUILD_DATE = "15.12.2026";
const VERSION_STRING =
    "\x00$VER: " ++ MODULE_NAME ++ " " ++
    std.fmt.comptimePrint("{d}.{d}", .{ VERSION, REVISION }) ++
    " (" ++ BUILD_DATE ++ ")\r\n";

/// The class of a function this drives: a multimedia device, of the
/// audio kind, with the high definition audio programming interface.
/// The interface byte is part of it - an AC97 function is the same class
/// and subclass with another interface, and is not this.
const class_hda: u32 = 0x04_03_00;

/// How many controllers are driven. A machine has one or two; the
/// ceiling is here so that the state is one allocation, and a machine
/// that has more says so in the log rather than losing one quietly.
const max_controllers = 4;

/// The ring a started sink runs on: buffers of this many stereo frames
/// each, which the controller plays round for ever. Four buffers of 256
/// frames at 48000 Hz is twenty milliseconds of sound in hand, and the
/// task that fills them is woken every five: long enough that a machine
/// doing something else as well keeps up, and short enough that a
/// program hears its own sound begin when it asked for it.
const buffer_frames: u32 = 256;
const buffer_samples: u32 = buffer_frames * 2;
const buffer_bytes: u32 = buffer_samples * 2;
const buffers: u32 = 4;
const ring_bytes: u32 = buffer_bytes * buffers;

/// The ring a started source runs on: buffers as a sink's, eight of
/// them. The one handed out is a buffer behind the controller, so the
/// caller has six buffers' time - 32 milliseconds at 48000 Hz - to take
/// it before the controller comes round to it again.
const in_buffers: u32 = 8;
const in_ring_bytes: u32 = buffer_bytes * in_buffers;

/// How many sources are made at most, over every controller and codec.
const max_sources = 8;

/// How many sinks are made at most, over every controller and every
/// codec: a machine has a handful of ways out and this is past all of
/// them.
const max_sinks = 16;

/// How many modes a sink offers: the two rates sound is played at.
const max_modes = 2;

/// The bytes of a name a sink is made with, with its NUL.
const name_len = 32;

/// One controller: the function it is, its registers and rings, and
/// which codecs answered on it.
const Card = struct {
    function: *pci.PCIDevice,
    hw: Controller,
    /// A bit per serial data in line, as the controller reported after
    /// its reset.
    codecs: u16 = 0,
    /// What each codec that answered turned out to have. One controller
    /// has one codec on all but the oddest machines; the link numbers
    /// fifteen.
    read: [max_codecs]codec_file.Codec = @splat(.{}),
    read_count: u32 = 0,
    /// Which of its output stream descriptors are taken, a bit each. A
    /// bit is claimed with one read-modify-write, so that two sinks
    /// started at once cannot both take the same descriptor.
    busy: u32 = 0,
    /// Its interrupt, which every stream of it shares: one server on the
    /// controller, not one per sink. A controller's streams raise one
    /// interrupt between them, and a function has one message to send
    /// however many sinks are made of it.
    int: exec.Interrupt = .{},
    signalling: Signalling = .none,
    /// Which sink is playing on which of its stream descriptors, for the
    /// server to find from the bit that was raised. Written before a
    /// stream is started and cleared after it is stopped.
    playing: [max_descriptors]?*Instance = @splat(null),
    /// Which of its input stream descriptors are taken, a bit each, as
    /// `busy` for the outputs.
    busy_in: u32 = 0,
    /// Which source records on which input stream descriptor, as
    /// `playing` for the sinks.
    recording: [max_descriptors]?*SourceInstance = @splat(null),
};

/// How a controller's interrupt reaches the driver.
const Signalling = enum {
    /// A message of its own, which is what a machine's own controllers
    /// mostly have.
    vector,
    /// Its INTx line, shared with whatever else is on it.
    intx,
    /// Neither, which is a controller nothing can be played through: the
    /// ring is run by the interrupt.
    none,
};

/// How many stream descriptors of a controller are reached. The
/// interrupt registers hold a bit per descriptor and a machine's
/// controller has four of each kind; this is past them, and a descriptor
/// beyond it is left alone rather than counted wrong.
const max_descriptors = 16;

/// How many codecs on one controller are read.
const max_codecs = 4;

/// The driver's own state, allocated once at cold start and kept for
/// good: the driver is on rta's list from then on.
const State = struct {
    sys: *ExecBase,
    pb: *PCIBase,
    /// rta.library, opened where there is a sink to hand it.
    rb: ?*RtaBase = null,
    driver: rta.sinks.RtaDriver = .{},
    /// What the waits while a controller is set up are measured by.
    timer_io: timer.TimeRequest = .{},
    timer_port: exec.MsgPort = .{},
    timer_open: bool = false,
    cards: [max_controllers]?*Card = @splat(null),
    card_count: u32 = 0,
    /// The sinks made, so that a start can see whether another of them
    /// is already playing through the converter it wants. A sink taken
    /// off leaves its place empty for the next one made.
    made: [max_sinks]?*Instance = @splat(null),
    made_count: u32 = 0,
    /// The display links, which the watch looks at (`watch`).
    links: [max_sinks]Link = undefined,
    link_count: u32 = 0,
    /// How many of the sources are on a jack the watch looks at
    /// (`listen`).
    jacks: u32 = 0,
    /// The task that looks at the links and the jacks, on a stack of its
    /// own.
    watch_task: exec.Task = .{},
    watch_stack: ?*anyopaque = null,
    /// Which way out the sink now being made is for. A sink of this
    /// driver is made by this driver, from an output it has just found
    /// and holds the only pointer to; a create from anywhere else has no
    /// output to be made for and is refused.
    making: ?Making = null,
    /// The sources made, so that a start can see whether another of them
    /// is already recording through the converter it wants.
    heard: [max_sources]?*SourceInstance = @splat(null),
    heard_count: u32 = 0,
    /// Which way in the source now being made is for, as `making`.
    making_input: ?MakingInput = null,
};

/// A display link the watch looks at: the way out it is, the name its
/// sink has whenever it has one, and that sink - null while nothing is
/// at the link's far end.
const Link = struct {
    card: *Card,
    codec: *codec_file.Codec,
    output: *const codec_file.Output,
    name: [name_len]u8 = @splat(0),
    sink: ?*rta.AudioSink = null,
};

/// How often the watch looks at the links, in microseconds.
const watch_every_us = 2_000_000;
/// The watch's stack: it reads a pin, and makes or takes off a sink. As
/// every task's, 16 KiB on the 32-bit chips, 32 KiB on the 64-bit ones.
const watch_stack_size = 4096 * @sizeOf(usize);

/// What the sink now being made is a way out of.
const Making = struct {
    card: *Card,
    codec: *codec_file.Codec,
    output: *const codec_file.Output,
};

/// What the source now being made is a way in of.
const MakingInput = struct {
    card: *Card,
    codec: *codec_file.Codec,
    input: *const input_file.Input,
};

fn stateOf(driver: *rta.sinks.RtaDriver) *State {
    return @fieldParentPtr("driver", driver);
}

/// A sink's own instance, which rta.library allocates beside the sink in
/// internal memory: the interrupt reads it.
const Instance = struct {
    sys: *ExecBase,
    state: *State,
    card: *Card,
    codec: *codec_file.Codec,
    output: *const codec_file.Output,
    modes: [max_modes]rta.AudioMode = @splat(.{}),
    /// The stream it plays on, which is one only while it is started:
    /// `held` says whether a descriptor is taken, `up` whether it runs.
    out: stream_file.Stream,
    held: bool = false,
    up: bool = false,
    /// The ring, as allocated and as the controller reads it: the first
    /// is what is freed, the second is where the buffers start inside it.
    memory: ?*anyopaque = null,
    ring: usize = 0,
    /// The gain the sink was given last, which a start sets the
    /// amplifier to again.
    gain: u32 = rta.sinks.AUDIOGAIN_UNITY,
    /// The task the interrupt signals and with what; the interrupts the
    /// server has counted, and where the ring stands by them and the
    /// controller's position - the buffers finished, the count at the
    /// last take, the ends that came without an interrupt of their own.
    task: ?*exec.Task = null,
    signal_mask: u32 = 0,
    ended: u32 = 0,
    track: position.Ring = position.Ring.init(buffers, buffer_bytes, 0, .out),
};

fn instanceOf(sink: *rta.AudioSink) *Instance {
    return @ptrCast(@alignCast(sink.instance.?));
}

const ops = rta.AudioSinkOps{
    .destroy = &destroy,
    .start = &start,
    .stop = &stop,
    .buffer = &buffer,
    .play = &play,
    .control = &controlSink,
};

const driver_ops = rta.sinks.RtaDriverOps{ .create_sink = &createSink, .create_source = &createSource };

/// **The hardware first.** A machine need have no audio controller of
/// this kind at all, and one that has none wants no driver of this on
/// rta's list: there would be nothing for it to make a sink out of. So
/// the functions are looked for before anything is handed in, and a
/// machine with none has this module cost it an allocation and a walk of
/// a list it has already made.
fn init(seg_list: ?*anyopaque, sys: *ExecBase) callconv(.c) ?*anyopaque {
    _ = seg_list;
    const pci_lib = sys.OpenLibrary(pci.PCINAME, 1) orelse {
        step(sys, "no pci.library: nothing to find a controller on");
        return @ptrCast(sys);
    };
    const memory = sys.AllocVec(@sizeOf(State), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse {
        step(sys, "no memory for the driver");
        sys.CloseLibrary(pci_lib);
        return @ptrCast(sys);
    };
    const state: *State = @ptrCast(@alignCast(memory));
    state.* = .{ .sys = sys, .pb = @ptrCast(pci_lib) };
    openTimer(state);
    findAll(state);
    if (state.card_count == 0) {
        step(sys, "no audio controller of this kind on the machine");
        giveBack(state);
        sys.FreeVec(memory);
        sys.CloseLibrary(pci_lib);
        return @ptrCast(sys);
    }
    const library = sys.OpenLibrary(rta.RTANAME, rta.RTA_VERSION) orelse {
        step(sys, "no rta.library: nothing to hand a sink to");
        giveBack(state);
        sys.FreeVec(memory);
        sys.CloseLibrary(pci_lib);
        return @ptrCast(sys);
    };
    const rb: *RtaBase = @ptrCast(library);
    state.rb = rb;
    state.driver = .{
        .node = .{ .name = DRIVER_NAME, .pri = 0 },
        .version = VERSION,
        .revision = REVISION,
        .id_string = VERSION_STRING[1..],
        .type = rta.sinks.RTADT_SINK | rta.sinks.RTADT_SOURCE,
        .flags = rta.sinks.RTADF_INTERNAL_INSTANCE,
        .ops = &driver_ops,
        .instance_size = @max(@sizeOf(Instance), @sizeOf(SourceInstance)),
    };
    if (!rb.AddRtaDriver(&state.driver)) {
        step(sys, "rta.library would not take the driver");
        giveBack(state);
        sys.FreeVec(memory);
        sys.CloseLibrary(library);
        sys.CloseLibrary(pci_lib);
        return @ptrCast(sys);
    }
    makeSinks(state, rb);
    makeSources(state, rb);
    releaseTimer(state);
    startWatch(state);
    // The libraries stay open and the state stays allocated: the
    // controllers are this module's from here on, and the driver is on
    // rta's list for good.
    return @ptrCast(sys);
}

/// Everything a run that found nothing took: the timer, and the
/// allocations of any controller that was set up before another failed.
fn giveBack(state: *State) void {
    const sys = state.sys;
    for (state.cards[0..state.card_count]) |maybe| {
        const card = maybe orelse continue;
        unhook(state, card);
        state.pb.ReleasePCIDevice(card.function);
        sys.FreeMem(card, @sizeOf(Card));
    }
    state.card_count = 0;
    releaseTimer(state);
}

/// The timer given back once the cold start is over, and the controllers
/// left to count turns instead.
///
/// A request belongs to the task that opened it - its reply is signalled
/// to that task - and the task that starts a sink is not the one the
/// machine came up on. Everything the timer measures happens here: a
/// controller's reset, and the verbs a codec is read with. The one wait
/// after this is a stream descriptor's reset, which the specification
/// gives a few hundred nanoseconds.
fn releaseTimer(state: *State) void {
    const sys = state.sys;
    if (!state.timer_open) return;
    for (state.cards[0..state.card_count]) |maybe| {
        if (maybe) |card| card.hw.io = null;
    }
    sys.CloseDevice(&state.timer_io.node);
    sys.FreeSignal(@intCast(state.timer_port.sig_bit));
    state.timer_open = false;
}

/// timer.device's microsecond unit, which the waits while a controller
/// is reset are measured by. A machine without one is driven all the
/// same: the waits count their turns instead.
fn openTimer(state: *State) void {
    const sys = state.sys;
    state.timer_port = .{ .flags = exec.PA_SIGNAL, .sig_task = sys.FindTask(null) };
    state.timer_port.msg_list.init(.message);
    const signal = sys.AllocSignal(-1);
    if (signal < 0) return;
    state.timer_port.sig_bit = @intCast(signal);
    state.timer_io.node.message.reply_port = &state.timer_port;
    state.timer_io.node.message.length = @sizeOf(timer.TimeRequest);
    if (sys.OpenDevice(sdk.interface.timer.NAME, timer.UNIT_MICROHZ, &state.timer_io.node, 0) != 0) {
        sys.FreeSignal(signal);
        return;
    }
    state.timer_open = true;
}

/// Every audio function of this kind on the machine, taken in the order
/// pci.library found them.
fn findAll(state: *State) void {
    const sys = state.sys;
    const pb = state.pb;
    var function = pb.FindPCIClass(null, class_hda, pci.PCI_CLASS_SUB_MASK);
    while (function) |each| : (function = pb.FindPCIClass(each, class_hda, pci.PCI_CLASS_SUB_MASK)) {
        if (state.card_count == max_controllers) {
            sdk.exec.kprintf(sys, "%s: more than %d controllers; the rest are left alone\n", .{
                MODULE_NAME, @as(u32, max_controllers),
            });
            return;
        }
        if (pb.ClaimPCIDevice(each, MODULE_NAME)) |held| {
            sdk.exec.kprintf(sys, "%s: the controller at %x is %s's\n", .{
                MODULE_NAME, @as(u32, each.device_id), held,
            });
            continue;
        }
        if (make(state, each)) |card| {
            state.cards[state.card_count] = card;
            state.card_count += 1;
        } else {
            pb.ReleasePCIDevice(each);
        }
    }
}

/// One controller set up: its registers placed, its rings allocated, out
/// of reset, and what answered on it said in the log. Null where it
/// cannot be driven, and nothing of it left allocated.
fn make(state: *State, function: *pci.PCIDevice) ?*Card {
    const sys = state.sys;
    const at = place(state, function) orelse return null;
    const memory = sys.AllocMem(@sizeOf(Card), exec.MEMF_CLEAR | exec.MEMF_SYSTEM | exec.MEMF_INTERNAL) orelse return null;
    const card: *Card = @ptrCast(@alignCast(memory));
    card.* = .{
        .function = function,
        .hw = .{
            .sys = sys,
            .io = if (state.timer_open) &state.timer_io else null,
            .at = at,
            .coherent = coherent(state, function),
        },
    };
    sys.InitSemaphore(&card.hw.lock);
    const answered = controller.reset(&card.hw) orelse {
        sdk.exec.kprintf(sys, "%s: the controller at %x does not come out of reset\n", .{
            MODULE_NAME, @as(u32, function.device_id),
        });
        sys.FreeMem(memory, @sizeOf(Card));
        return null;
    };
    card.codecs = answered;
    if (!hook(state, card)) {
        sdk.exec.kprintf(sys, "%s: the controller at %x has no interrupt to be driven by\n", .{
            MODULE_NAME, @as(u32, function.device_id),
        });
        sys.FreeMem(memory, @sizeOf(Card));
        return null;
    }
    report(state, card);
    return card;
}

/// The controller's interrupt hooked, once, for every sink made of it: a
/// message of its own where the function and the host bridge have one,
/// its INTx line otherwise. False where it has neither - then there is
/// nothing to run a ring with and no sink is made of the controller at
/// all, rather than one that is silent when it is started.
fn hook(state: *State, card: *Card) bool {
    const pb = state.pb;
    const function = card.function;
    card.int = .{
        .node = .{ .type = .interrupt, .pri = 0, .name = MODULE_NAME },
        .data = card,
        .code = &server,
    };
    if (pb.AllocPCIVectors(function, 1) >= 1 and pb.AddPCIVectorServer(function, 0, &card.int)) {
        card.signalling = .vector;
        return true;
    }
    pb.FreePCIVectors(function);
    if (pb.AddPCIIntServer(function, &card.int)) {
        const command = pb.ReadPCIConfig(function, pci.PCI_COMMAND, 2);
        pb.WritePCIConfig(function, pci.PCI_COMMAND, 2, command & ~@as(u32, pci.PCI_COMMAND_INTX_DISABLE));
        card.signalling = .intx;
        return true;
    }
    card.signalling = .none;
    return false;
}

/// The controller's interrupt let go of, which happens only where a
/// controller is given back.
fn unhook(state: *State, card: *Card) void {
    switch (card.signalling) {
        .vector => {
            state.pb.RemPCIVectorServer(card.function, 0, &card.int);
            state.pb.FreePCIVectors(card.function);
        },
        .intx => state.pb.RemPCIIntServer(card.function, &card.int),
        .none => {},
    }
    card.signalling = .none;
}

/// What a controller is, as the log has it: which function, what it says
/// it can do, and which codecs answered.
fn report(state: *State, card: *Card) void {
    const sys = state.sys;
    sdk.exec.kprintf(sys, "%s: %04lx:%04lx at %ld.%ld.%ld: version %d.%d, %d out, %d in\n", .{
        MODULE_NAME,
        @as(i64, card.function.vendor_id),
        @as(i64, card.function.device_id),
        @as(i64, card.function.bus),
        @as(i64, card.function.device),
        @as(i64, card.function.function),
        @as(u32, regs.read8(card.hw.at, regs.vmaj)),
        @as(u32, regs.read8(card.hw.at, regs.vmin)),
        card.hw.out_streams,
        card.hw.in_streams,
    });
    readCodecs(state, card);
}

/// Each codec that answered, read for what it has. One with no audio
/// function group in it is left out: there is nothing to play through.
fn readCodecs(state: *State, card: *Card) void {
    var address: u4 = 0;
    while (true) : (address += 1) {
        if (card.codecs & (@as(u16, 1) << address) != 0 and card.read_count < max_codecs) {
            const into = &card.read[card.read_count];
            if (codec_file.read(&card.hw, into, address)) {
                card.read_count += 1;
                reportCodec(state, into);
            } else {
                sdk.exec.klog(state.sys, exec.LOG_DEBUG, "%s: codec %d has no audio in it\n", .{
                    MODULE_NAME, @as(u32, address),
                });
            }
        }
        if (address == 15) break;
    }
}

/// What one codec turned out to be, and the way out of each of its pins.
fn reportCodec(state: *State, codec: *const codec_file.Codec) void {
    const sys = state.sys;
    sdk.exec.kprintf(sys, "%s: codec %d: %04lx:%04lx, %d output(s), %d input(s)\n", .{
        MODULE_NAME,
        @as(u32, codec.address),
        @as(i64, codec.vendor),
        @as(i64, codec.device),
        codec.output_count,
        codec.input_count,
    });
    for (codec.outputs[0..codec.output_count]) |*output| {
        sdk.exec.kprintf(sys, "%s:   %s: converter %d through pin %d%s, %s\n", .{
            MODULE_NAME,
            codec_file.nameOf(output),
            @as(u32, output.converter),
            @as(u32, output.pin),
            @as([*:0]const u8, if (output.eapd) " with an amplifier to power" else ""),
            rates(output.pcm),
        });
    }
    for (codec.inputs[0..codec.input_count]) |*input| {
        var offered: [input_file.rates.len]u32 = undefined;
        const count = input_file.ratesOf(input.pcm, &offered);
        var lowest: u32 = 0;
        var highest: u32 = 0;
        for (offered[0..count]) |rate| {
            if (lowest == 0 or rate < lowest) lowest = rate;
            if (rate > highest) highest = rate;
        }
        sdk.exec.kprintf(sys, "%s:   %s: pin %d into converter %d through %d node(s), %d rate(s) from %d to %d Hz\n", .{
            MODULE_NAME,
            input_file.nameOf(input),
            @as(u32, input.pin),
            @as(u32, input.converter),
            @as(u32, input.path_len),
            count,
            lowest,
            highest,
        });
    }
}

/// The rates an output takes, as a line: the ones a sink is made of.
fn rates(pcm: u32) [*:0]const u8 {
    const has48 = pcm & verbs.pcm_rate_48000 != 0;
    const has44 = pcm & verbs.pcm_rate_44100 != 0;
    if (has48 and has44) return "44100 and 48000 Hz";
    if (has48) return "48000 Hz";
    if (has44) return "44100 Hz";
    if (pcm == 0) return "no rate it would say";
    return "some other rate";
}

/// A line for a boot that stops in here, or one where the machine turns
/// out to have nothing this drives. Debug lines, so a kernel built to
/// keep them has them and every other boot is quiet.
fn step(sys: *ExecBase, comptime text: [:0]const u8) void {
    sdk.exec.klog(sys, exec.LOG_DEBUG, MODULE_NAME ++ ": " ++ text ++ "\n", .{});
}

/// The controller's register block, from the first BAR, with the
/// function told to answer in memory and to master the bus - it reads
/// and writes the rings itself.
fn place(state: *State, function: *pci.PCIDevice) ?usize {
    const pb = state.pb;
    var command = pb.ReadPCIConfig(function, pci.PCI_COMMAND, 2);
    command |= pci.PCI_COMMAND_MEMORY | pci.PCI_COMMAND_MASTER;
    pb.WritePCIConfig(function, pci.PCI_COMMAND, 2, command);
    const bar = function.bars[0];
    if (bar.address == 0 or bar.flags & pci.PCIBAR_IO != 0) {
        sdk.exec.kprintf(state.sys, "%s: the controller at %x has no register block in memory\n", .{
            MODULE_NAME, @as(u32, function.device_id),
        });
        return null;
    }
    return @intCast(bar.address);
}

/// Whether what the controller reads and writes sees the processors'
/// caches, so that nothing is written back or thrown away around the
/// rings.
fn coherent(state: *State, function: *pci.PCIDevice) bool {
    const lib: *exec.Library = @ptrCast(@alignCast(state.pb));
    return lib.revision >= 1 and function.dma_coherent;
}

/// A sink for every way out of every codec of every controller, named
/// for what its pin is and ordered so that a machine plays through the
/// one in front of the person using it.
///
/// Two ways out of a kind - two line outs, two display links - would be
/// one name twice, and rta works a sink's number out from its name, so
/// the second of a kind and every one after it gets a number after the
/// name: what remembers which output a machine played through then means
/// one of them and not either. A display link is kept as well, with its
/// name, for the watch to take its sink off and give it back by.
fn makeSinks(state: *State, rb: *RtaBase) void {
    const sys = state.sys;
    var seen: [max_sinks]?[*:0]const u8 = @splat(null);
    var seen_count: u32 = 0;
    for (state.cards[0..state.card_count]) |maybe| {
        const card = maybe orelse continue;
        for (card.read[0..card.read_count]) |*codec| {
            for (codec.outputs[0..codec.output_count]) |*output| {
                if (seen_count == max_sinks) {
                    sdk.exec.kprintf(sys, "%s: more ways out than sinks; the rest are left alone\n", .{MODULE_NAME});
                    return;
                }
                const called = codec_file.nameOf(output);
                var number: u32 = 1;
                for (seen[0..seen_count]) |each| {
                    if (each == called) number += 1;
                }
                seen[seen_count] = called;
                seen_count += 1;
                var text: [name_len]u8 = undefined;
                const name = numbered(&text, called, number);
                const rank: i32 = codec_file.rankOf(output, codec_file.jackEmpty(&card.hw, codec, output));
                const made = makeSink(state, rb, .{ .card = card, .codec = codec, .output = output }, name, rank);
                if (!output.display) continue;
                const link = &state.links[state.link_count];
                link.* = .{ .card = card, .codec = codec, .output = output, .sink = made };
                var at: usize = 0;
                while (name[at] != 0 and at + 1 < name_len) : (at += 1) link.name[at] = name[at];
                state.link_count += 1;
            }
        }
    }
}

/// One sink made for the way out `making` names, under `name` at
/// `rank`, and kept among those made; null, said in the log, where rta
/// would not make it or every place is taken.
fn makeSink(state: *State, rb: *RtaBase, making: Making, name: [*:0]const u8, rank: i32) ?*rta.AudioSink {
    const sys = state.sys;
    // The first place a sink taken off left, or the next one.
    var slot: ?*?*Instance = null;
    for (state.made[0..state.made_count]) |*each| {
        if (@atomicLoad(?*Instance, each, .acquire) == null) {
            slot = each;
            break;
        }
    }
    if (slot == null and state.made_count < max_sinks) {
        slot = &state.made[state.made_count];
        state.made_count += 1;
    }
    const into = slot orelse {
        sdk.exec.kprintf(sys, "%s: no place for %s's sink\n", .{ MODULE_NAME, name });
        return null;
    };
    const sink_tags = [_]TagItem{
        .{ .tag = rta.tags.RTAA_Name, .data = @intFromPtr(name) },
        .{ .tag = rta.tags.RTAA_Priority, .data = @bitCast(@as(isize, rank)) },
        .{},
    };
    state.making = making;
    const made = rb.CreateSinkTagList(DRIVER_NAME, &sink_tags);
    state.making = null;
    const sink = made orelse {
        sdk.exec.kprintf(sys, "%s: no sink for %s: %s\n", .{
            MODULE_NAME, name, rb.RtaErrorText(rb.RtaLastError()),
        });
        return null;
    };
    @atomicStore(?*Instance, into, instanceOf(sink), .release);
    sdk.exec.kprintf(sys, "%s: %s is a sink at priority %d\n", .{
        MODULE_NAME, sink.node.name orelse name, rank,
    });
    return sink;
}

/// The watch started, where there is a display link or a jack to look
/// at; on a stack of its own, for good. Without the memory the links
/// keep the sinks they were made with, and the sources their places.
fn startWatch(state: *State) void {
    if (state.link_count == 0 and state.jacks == 0) return;
    const sys = state.sys;
    const stack = sys.AllocMem(watch_stack_size, exec.MEMF_ANY | exec.MEMF_CLEAR | exec.MEMF_SYSTEM) orelse return;
    state.watch_stack = stack;
    state.watch_task = .{
        .node = .{ .type = .task, .pri = 0, .name = MODULE_NAME ++ " watch" },
        .sp_lower = @intFromPtr(stack),
        .sp_upper = @intFromPtr(stack) + watch_stack_size,
    };
    _ = sys.AddTask(&state.watch_task, &watchTask, null);
}

/// The watch: every `watch_every_us`, each link looked at (`watch`) and
/// each jack of a way in (`listen`), on a timer of its own - a request is
/// answered to the task that opened it.
fn watchTask(sys: *ExecBase) callconv(.c) void {
    const state: *State = @alignCast(@fieldParentPtr("watch_task", sys.FindTask(null).?));
    const rb = state.rb orelse return;
    const port = sys.CreateMsgPort() orelse return;
    var wait = timer.TimeRequest{};
    wait.node.message.reply_port = port;
    wait.node.message.length = @sizeOf(timer.TimeRequest);
    if (sys.OpenDevice(sdk.interface.timer.NAME, timer.UNIT_MICROHZ, &wait.node, 0) != 0) {
        sdk.exec.kprintf(sys, "%s: no timer to watch the display links and jacks by\n", .{MODULE_NAME});
        sys.DeleteMsgPort(port);
        return;
    }
    while (true) {
        wait.node.command = timer.TR_ADDREQUEST;
        wait.time = timer.TimeVal.fromMicros(watch_every_us);
        _ = sys.DoIO(&wait.node);
        for (state.links[0..state.link_count]) |*link| watch(state, rb, link);
        for (state.heard[0..state.heard_count]) |*each| {
            const instance = @atomicLoad(?*SourceInstance, each, .acquire) orelse continue;
            if (instance.watched) listen(state, rb, instance);
        }
    }
}

/// One way in's jack looked at: where a plug has gone in or come out
/// since the last look, its source is moved on rta's list to the rank
/// that gives it - a microphone plugged in rises above the one built
/// into the machine, and falls below it again pulled out - and said to
/// be plugged in or not. A recording from it goes on as it was: what
/// records takes the first source on the list when it starts, and keeps
/// it until it stops.
fn listen(state: *State, rb: *RtaBase, instance: *SourceInstance) void {
    const input = instance.input;
    const plugged = codec_file.jackSense(&instance.card.hw, instance.codec, input.pin) orelse return;
    const empty = !plugged;
    if (empty == instance.empty) return;
    instance.empty = empty;
    const source = instance.source orelse return;
    const rank = input_file.moveSource(rb, source, input, empty);
    sdk.exec.kprintf(state.sys, "%s: %s: %s, now at priority %d\n", .{
        MODULE_NAME,
        source.node.name orelse "?",
        @as([*:0]const u8, if (plugged) "something plugged in" else "nothing in it any more"),
        @as(i32, rank),
    });
}

/// One link looked at: its sink taken off rta's list when nothing is at
/// its far end any more, and made again under its name when something
/// is. A sink something plays through goes once that is stopped, and
/// the player moves on to the next output.
fn watch(state: *State, rb: *RtaBase, link: *Link) void {
    const there = display.present(&link.card.hw, link.codec, link.output);
    const name: [*:0]const u8 = @ptrCast(&link.name);
    if (there and link.sink == null) {
        sdk.exec.kprintf(state.sys, "%s: %s: something at its far end\n", .{ MODULE_NAME, name });
        link.sink = makeSink(state, rb, .{ .card = link.card, .codec = link.codec, .output = link.output }, name, codec_file.rankOf(link.output, false));
    } else if (!there and link.sink != null) {
        sdk.exec.kprintf(state.sys, "%s: %s: nothing at its far end, its sink taken off\n", .{ MODULE_NAME, name });
        const sink = link.sink.?;
        link.sink = null;
        rb.DeleteSink(sink);
    }
}

/// `called` with a number after it where it is not the first of its
/// kind, written into the caller's buffer.
fn numbered(text: *[name_len]u8, called: [*:0]const u8, number: u32) [*:0]const u8 {
    if (number <= 1) return called;
    var at: usize = 0;
    while (called[at] != 0 and at + 4 < name_len) : (at += 1) text[at] = called[at];
    text[at] = ' ';
    at += 1;
    if (number >= 10) {
        text[at] = '0' + @as(u8, @intCast(number / 10 % 10));
        at += 1;
    }
    text[at] = '0' + @as(u8, @intCast(number % 10));
    text[at + 1] = 0;
    return @ptrCast(text);
}

/// The sink filled in for the way out it is being made for: its ops, the
/// rates it can run at, and the ring's geometry. Nothing of the hardware
/// is touched until it is started.
fn createSink(made_by: *rta.sinks.RtaDriver, sink: *rta.AudioSink, tag_list: ?[*]const TagItem) callconv(.c) i32 {
    _ = tag_list;
    const state = stateOf(made_by);
    const making = state.making orelse return err.RTAERR_BAD_TAGS;
    const instance = instanceOf(sink);
    instance.* = .{
        .sys = state.sys,
        .state = state,
        .card = making.card,
        .codec = making.codec,
        .output = making.output,
        .out = .{ .hw = &making.card.hw, .count = buffers, .bytes = buffer_bytes },
    };
    if (addModes(instance, sink) == 0) return err.RTAERR_BAD_MODE;
    sink.ops = &ops;
    sink.buffer_frames = buffer_frames;
    sink.buffers = buffers;
    return err.RTAERR_OK;
}

/// The rates the output takes, of the two that sound is played at, as
/// the sink's modes - 48000 first, which is what it runs at when no mode
/// is asked for. None where the converter takes neither of them, or
/// takes no 16-bit samples: then there is nothing to offer and no sink
/// is made of it.
fn addModes(instance: *Instance, sink: *rta.AudioSink) u32 {
    const pcm = instance.output.pcm;
    if (pcm & verbs.pcm_bits_16 == 0) return 0;
    var count: u32 = 0;
    if (pcm & verbs.pcm_rate_48000 != 0) {
        instance.modes[count] = modeOf(48_000, count == 0);
        count += 1;
    }
    if (pcm & verbs.pcm_rate_44100 != 0) {
        instance.modes[count] = modeOf(44_100, count == 0);
        count += 1;
    }
    for (instance.modes[0..count]) |*each| instance.sys.AddTail(&sink.modes, &each.node);
    return count;
}

fn modeOf(rate: u32, first: bool) rta.AudioMode {
    return .{
        .node = .{ .name = if (rate == 48_000) "48000 Hz stereo" else "44100 Hz stereo" },
        .id = rate,
        .rate = rate,
        .bits = 16,
        .channels = 2,
        .sides = rta.AUDIOSIDES_LEFT_FIRST,
        .flags = if (first) rta.sinks.AUDIOMF_DEFAULT else 0,
    };
}

/// The sink gone: whatever it still holds given back, and it taken off
/// the driver's own list, its place left for the next one made. The
/// instance itself is rta's memory and goes with the sink.
fn destroy(sink: *rta.AudioSink) callconv(.c) void {
    const instance = instanceOf(sink);
    streamDown(instance);
    const state = instance.state;
    for (state.made[0..state.made_count]) |*each| {
        if (@atomicLoad(?*Instance, each, .acquire) == instance) @atomicStore(?*Instance, each, null, .release);
    }
}

fn start(sink: *rta.AudioSink, asked: *const rta.AudioMode, task: *exec.Task, signal_mask: u32) callconv(.c) i32 {
    const instance = instanceOf(sink);
    if (instance.up) return err.RTAERR_IN_USE;
    const shape = stream_file.format(asked.rate, asked.bits, asked.channels) orelse return err.RTAERR_BAD_MODE;
    if (busyConverter(instance)) return err.RTAERR_IN_USE;
    instance.signal_mask = signal_mask;
    instance.task = task;
    const code = streamUp(instance, asked, shape);
    if (code != err.RTAERR_OK) streamDown(instance);
    return code;
}

fn stop(sink: *rta.AudioSink) callconv(.c) void {
    streamDown(instanceOf(sink));
}

/// Whether another sink of this driver is already playing through this
/// one's converter. Two ways out of a codec often share one - a jack and
/// the speakers behind the same mixer - and a converter takes one stream
/// at a time, so the second to be started is told the output is in use
/// rather than quietly taking the first one's sound away.
fn busyConverter(instance: *Instance) bool {
    const state = instance.state;
    for (&state.made) |*each| {
        const other = @atomicLoad(?*Instance, each, .acquire) orelse continue;
        if (other == instance or !other.up) continue;
        if (other.codec == instance.codec and other.output.converter == instance.output.converter) return true;
    }
    return false;
}

/// The stream started, in the order the parts want it: the ring's
/// memory, a stream descriptor of the controller, the codec's way out
/// switched on with the converter told what to play, and the descriptor
/// set going. It starts on silence, which is what the cleared memory is;
/// the controller's interrupt was hooked when the controller was found.
fn streamUp(instance: *Instance, asked: *const rta.AudioMode, shape: u16) i32 {
    const sys = instance.sys;
    const card = instance.card;
    // A display link is asked what is at the far end of it before
    // anything is taken for it: a socket with nothing in it is not an
    // output, and the machine is better off moving to the next one.
    if (instance.output.display) {
        const far = display.look(&card.hw, instance.codec, instance.output);
        if (!far.present) return err.RTAERR_NO_OUTPUT;
        if (far.described) {
            sdk.exec.klog(sys, exec.LOG_DEBUG, "%s: the link holds \"%s\", %d channel(s)\n", .{
                MODULE_NAME, @as([*:0]const u8, @ptrCast(&far.name)), @as(u32, far.channels),
            });
            const wanted = verbs.rateBit(asked.rate);
            if (far.rates != 0 and wanted != 0 and far.rates & wanted == 0) return err.RTAERR_BAD_MODE;
        }
    }
    // The buffers and the list that describes them in one block the
    // controller reaches, with room to put the buffers on the boundary
    // the controller wants them on; the list follows them on another,
    // the buffers being a whole number of boundaries long.
    const size = ring_bytes + @sizeOf(stream_file.Entry) * buffers + stream_file.alignment;
    const memory = sys.AllocVec(size, exec.MEMF_DMA | exec.MEMF_CLEAR) orelse return err.RTAERR_NO_MEMORY;
    instance.memory = memory;
    const ring = std.mem.alignForward(usize, @intFromPtr(memory), stream_file.alignment);
    instance.ring = ring;

    const which = takeStream(card) orelse {
        sdk.exec.kprintf(sys, "%s: every stream of the controller is taken\n", .{MODULE_NAME});
        return err.RTAERR_NO_OUTPUT;
    };
    instance.held = true;
    instance.out = .{
        .hw = &card.hw,
        .descriptor = card.hw.in_streams + which,
        .tag = @intCast(which + 1),
        .buffers = ring,
        .count = buffers,
        .bytes = buffer_bytes,
        .list = @ptrFromInt(ring + ring_bytes),
    };
    instance.ended = 0;
    instance.track = position.Ring.init(buffers, buffer_bytes, 0, .out);
    stream_file.describe(&instance.out);
    card.hw.toDevice(ring, ring_bytes);
    // The controller's server finds this sink by the descriptor that was
    // raised, so it is there to be found before the stream can raise it.
    @atomicStore(?*Instance, &card.playing[instance.out.descriptor], instance, .release);

    codec_file.routeOn(&card.hw, instance.codec, instance.output);
    codec_file.feed(&card.hw, instance.codec, instance.output, instance.out.tag, shape);
    // A link is told how many channels are coming and which slot each
    // goes in, and sends the packet that says so at the far end.
    if (instance.output.display) {
        display.prepare(&card.hw, instance.codec, instance.output, @intCast(asked.channels));
    }
    _ = codec_file.gainTo(&card.hw, instance.codec, instance.output, instance.gain);
    // Running before it is started: an interrupt that arrives between
    // the two has to find a sink that will answer for it, or an INTx
    // line stays raised with nobody to clear it.
    instance.up = true;
    if (stream_file.up(&instance.out, shape)) |failed| {
        instance.up = false;
        sdk.exec.kprintf(sys, "%s: stream %d %s\n", .{ MODULE_NAME, instance.out.descriptor, failedText(failed) });
        return err.RTAERR_NO_OUTPUT;
    }
    // The FIFO's size, which the controller says once the stream has its
    // shape: how far its position may lag a buffer it has finished.
    instance.track = position.Ring.init(buffers, buffer_bytes, stream_file.fifo(&instance.out), .out);
    // What the converter and the pin were left holding, read back from
    // the codec rather than assumed: the shape of the samples, which
    // stream and channel they are taken from, whether a converter that
    // leaves the chip digitally is passing anything, and what the pin is
    // driving. A way out that is silent with a stream running is one of
    // these answering something other than what it was told.
    tellRoute(instance);
    return err.RTAERR_OK;
}

/// Why a stream did not start, as the log says it.
fn failedText(failed: stream_file.Failed) [*:0]const u8 {
    return switch (failed) {
        .unreachable_ring => "has its ring where the controller cannot reach it",
        .reset => "does not come out of reset",
        .run => "does not start: its run bit does not read back",
    };
}

/// A line of what the codec answers for the way out a stream was just
/// started on. Debug: it is read every time a stream starts.
fn tellRoute(instance: *Instance) void {
    const sys = instance.sys;
    const card = instance.card;
    const codec = instance.codec;
    const output = instance.output;
    const shape = controller.verb(&card.hw, codec.address, output.converter, verbs.format_get) orelse 0;
    const stream = controller.verb(&card.hw, codec.address, output.converter, verbs.stream_channel_get) orelse 0;
    const digital = controller.verb(&card.hw, codec.address, output.converter, verbs.digital_get) orelse 0;
    const pin = controller.verb(&card.hw, codec.address, output.pin, verbs.pin_control_get) orelse 0;
    sdk.exec.klog(sys, exec.LOG_DEBUG, "%s: converter %d holds shape %x, stream %x, digital %x; pin %d drives %x\n", .{
        MODULE_NAME,
        @as(u32, output.converter),
        shape,
        stream,
        digital,
        @as(u32, output.pin),
        pin,
    });
}

/// Everything the stream took given back: the descriptor stopped, the
/// way out switched off, the interrupt out, the descriptor and the
/// memory freed. Safe to call on a start that failed half way.
fn streamDown(instance: *Instance) void {
    const sys = instance.sys;
    const card = instance.card;
    if (instance.held) stream_file.down(&instance.out);
    // The way out was switched on as soon as the descriptor was held, so
    // a start that failed after it - a stream that did not come out of
    // its reset or would not run - has it switched off too.
    if (instance.held) codec_file.routeOff(&card.hw, instance.codec, instance.output);
    instance.up = false;
    if (instance.held) {
        @atomicStore(?*Instance, &card.playing[instance.out.descriptor], null, .release);
        giveStream(card, instance.out.descriptor - card.hw.in_streams);
    }
    instance.held = false;
    if (instance.memory) |memory| sys.FreeVec(memory);
    instance.memory = null;
    instance.ring = 0;
    instance.task = null;
}

/// An output stream of the controller claimed, by its number among the
/// outputs. Null where they are all taken.
fn takeStream(card: *Card) ?u32 {
    var which: u32 = 0;
    while (which < card.hw.out_streams) : (which += 1) {
        // A stream's tag is its number and one, and a tag is four bits
        // with zero meaning none, so the fifteenth output stream of a
        // controller that had one could not be told apart on the link;
        // and its descriptor has to be one the server reaches.
        if (which >= 15 or card.hw.in_streams + which >= max_descriptors) return null;
        const bit = @as(u32, 1) << @intCast(which);
        if (@atomicRmw(u32, &card.busy, .Or, bit, .acq_rel) & bit == 0) return which;
    }
    return null;
}

fn giveStream(card: *Card, which: u32) void {
    _ = @atomicRmw(u32, &card.busy, .And, ~(@as(u32, 1) << @intCast(which)), .acq_rel);
}

/// The controller's interrupt, which all of its streams share: which of
/// them raised it is a bit in the controller's own register, and the
/// sink playing on that one is signalled - a buffer has been played, so
/// its task has one to fill - or the source recording on it - a buffer
/// has been filled, so its task has one to take. What a stream raised is
/// cleared, and the status read again until nothing is (`interrupt.zig`):
/// a stream that raises its bit while another's is cleared would hold the
/// controller's message back for good. Whether anything was raised is
/// also the answer to whether the interrupt was this controller's at
/// all, which an INTx line shared with other functions needs.
fn server(is_data: ?*anyopaque, int_number: u32) callconv(.c) i32 {
    _ = int_number;
    const card: *Card = @ptrCast(@alignCast(is_data.?));
    return @intFromBool(interrupt.serve(card.hw.at, Ends{ .card = card }));
}

/// A buffer's end on one of a controller's streams told to the source
/// recording on it, or the sink playing on it: counted, and its task
/// signalled.
const Ends = struct {
    card: *Card,

    pub fn ended(e: Ends, which: u32) void {
        if (which >= max_descriptors) return;
        if (@atomicLoad(?*SourceInstance, &e.card.recording[which], .acquire)) |source| {
            _ = @atomicRmw(u32, &source.filled, .Add, 1, .release);
            if (source.task) |task| source.sys.Signal(task, source.signal_mask);
            return;
        }
        const instance = @atomicLoad(?*Instance, &e.card.playing[which], .acquire) orelse return;
        _ = @atomicRmw(u32, &instance.ended, .Add, 1, .release);
        if (instance.task) |task| instance.sys.Signal(task, instance.signal_mask);
    }
};

/// The oldest buffer the controller has played that has not been handed
/// out to fill, while it is not being played - or fetched - again. Null
/// when there is none. Buffers the controller came round to before they
/// were handed are counted as played again. The position is read before
/// the count, so that an end the position shows has had the longest to
/// be counted.
fn buffer(sink: *rta.AudioSink) callconv(.c) ?[*]i16 {
    const instance = instanceOf(sink);
    if (!instance.up) return null;
    const link = regs.read32(instance.out.at(), regs.sdlpib);
    const count = @atomicLoad(u32, &instance.ended, .acquire);
    const took = instance.track.take(count, link) orelse return null;
    sink.underruns +%= took.missed;
    const frames: [*]i16 = @ptrFromInt(instance.ring);
    return frames + took.which * buffer_samples;
}

/// A filled buffer written back out of the caches, where the controller
/// reads it.
fn play(sink: *rta.AudioSink, frames: [*]i16) callconv(.c) i32 {
    const instance = instanceOf(sink);
    instance.card.hw.toDevice(@intFromPtr(frames), buffer_bytes);
    return err.RTAERR_OK;
}

/// AUDIOCTRL_VOLUME: the gain set at the output's own amplifier, as far
/// as its steps reach, and the answer is the gain the buffers are still
/// to be given. An output whose gain is not the codec's to set says so,
/// and its buffers carry all of it.
fn controlSink(sink: *rta.AudioSink, what: u32, value: isize) callconv(.c) isize {
    if (what != rta.sinks.AUDIOCTRL_VOLUME) return err.RTAERR_NOT_SUPPORTED;
    if (value < 0) return err.RTAERR_BAD_ARG;
    const instance = instanceOf(sink);
    const most: isize = 4 * rta.sinks.AUDIOGAIN_UNITY;
    const gain: u32 = @intCast(@min(value, most));
    const level = codec_file.gainTo(&instance.card.hw, instance.codec, instance.output, gain) orelse {
        return err.RTAERR_NOT_SUPPORTED;
    };
    instance.gain = gain;
    return @intCast(level.rest);
}

// --- the ways in ------------------------------------------------------------------

/// A source for every way in of every codec of every controller, named
/// for what its pin is and ordered so that the machine records from the
/// one in front of the person using it. A second of a kind gets a number
/// after its name, as a sink does. A jack that can tell is asked whether
/// anything is plugged into it as its source is made.
fn makeSources(state: *State, rb: *RtaBase) void {
    const sys = state.sys;
    var seen: [max_sources]?[*:0]const u8 = @splat(null);
    var seen_count: u32 = 0;
    for (state.cards[0..state.card_count]) |maybe| {
        const card = maybe orelse continue;
        for (card.read[0..card.read_count]) |*codec| {
            for (codec.inputs[0..codec.input_count]) |*input| {
                if (seen_count == max_sources) {
                    sdk.exec.kprintf(sys, "%s: more ways in than sources; the rest are left alone\n", .{MODULE_NAME});
                    return;
                }
                const called = input_file.nameOf(input);
                var number: u32 = 1;
                for (seen[0..seen_count]) |each| {
                    if (each == called) number += 1;
                }
                seen[seen_count] = called;
                seen_count += 1;
                var text: [name_len]u8 = undefined;
                const name = numbered(&text, called, number);
                const empty = codec_file.pinEmpty(&card.hw, codec, input.pin, input.connectivity);
                const watched = codec_file.canSense(&card.hw, codec, input.pin, input.connectivity);
                makeSource(state, rb, .{ .card = card, .codec = codec, .input = input }, name, watched, empty);
            }
        }
    }
}

/// One source made for the way in `making` names, under `name`, at the
/// rank what is plugged into it gives it (`empty`, where its jack can
/// tell - `watched`, which has the watch look at it from then on), and
/// kept among those made; said in the log where rta would not make it.
fn makeSource(state: *State, rb: *RtaBase, making: MakingInput, name: [*:0]const u8, watched: bool, empty: bool) void {
    const sys = state.sys;
    const rank: i32 = input_file.rankOf(making.input, empty);
    const source_tags = [_]TagItem{
        .{ .tag = rta.tags.RTAA_Name, .data = @intFromPtr(name) },
        .{ .tag = rta.tags.RTAA_Priority, .data = @bitCast(@as(isize, rank)) },
        .{},
    };
    state.making_input = making;
    const made = rb.CreateSourceTagList(DRIVER_NAME, &source_tags);
    state.making_input = null;
    const source = made orelse {
        sdk.exec.kprintf(sys, "%s: no source for %s: %s\n", .{
            MODULE_NAME, name, rb.RtaErrorText(rb.RtaLastError()),
        });
        return;
    };
    const instance = sourceInstanceOf(source);
    instance.watched = watched;
    instance.empty = empty;
    if (watched) {
        if (empty) _ = rb.SetSourcePlugged(source, false);
        state.jacks += 1;
    }
    @atomicStore(?*SourceInstance, &state.heard[state.heard_count], instance, .release);
    state.heard_count += 1;
    sdk.exec.kprintf(sys, "%s: %s is a source at priority %d\n", .{
        MODULE_NAME, source.node.name orelse name, rank,
    });
}

/// A source's own instance, which rta.library allocates beside the
/// source in internal memory: the interrupt reads it.
const SourceInstance = struct {
    sys: *ExecBase,
    state: *State,
    card: *Card,
    codec: *codec_file.Codec,
    input: *const input_file.Input,
    modes: [input_file.rates.len]rta.AudioMode = @splat(.{}),
    /// The input stream it records on, one only while it is started:
    /// `held` says whether a descriptor is taken, `up` whether it runs.
    in: stream_file.Stream,
    held: bool = false,
    up: bool = false,
    /// The ring, as allocated and as the controller writes it.
    memory: ?*anyopaque = null,
    ring: usize = 0,
    /// The task the interrupt signals and with what; the interrupts the
    /// server has counted, and where the ring stands by them and the
    /// controller's position, as a sink's - more than one buffer filled
    /// between two takes is a buffer lost.
    task: ?*exec.Task = null,
    signal_mask: u32 = 0,
    filled: u32 = 0,
    track: position.Ring = position.Ring.init(in_buffers, buffer_bytes, 0, .in),
    /// The source this is the instance of, for the watch to move.
    source: ?*rta.AudioSource = null,
    /// Whether its jack can tell what is plugged in, which the watch then
    /// looks at, and what it saw last.
    watched: bool = false,
    empty: bool = false,
};

fn sourceInstanceOf(source: *rta.AudioSource) *SourceInstance {
    return @ptrCast(@alignCast(source.instance.?));
}

const source_ops = rta.AudioSourceOps{
    .destroy = &destroySource,
    .start = &startSource,
    .stop = &stopSource,
    .buffer = &sourceBuffer,
};

/// A mode's name for each of `input_file.rates`, in the same order.
const source_mode_names = names: {
    var names: [input_file.rates.len][*:0]const u8 = undefined;
    for (input_file.rates, 0..) |rate, n| names[n] = std.fmt.comptimePrint("{d} Hz stereo", .{rate});
    break :names names;
};

/// The source filled in for the way in it is being made for: its ops,
/// the rates its converter takes as its modes, and the ring's geometry.
/// Nothing of the hardware is touched until it is started.
fn createSource(made_by: *rta.sinks.RtaDriver, source: *rta.AudioSource, tag_list: ?[*]const TagItem) callconv(.c) i32 {
    _ = tag_list;
    const state = stateOf(made_by);
    const making = state.making_input orelse return err.RTAERR_BAD_TAGS;
    const instance = sourceInstanceOf(source);
    instance.* = .{
        .sys = state.sys,
        .state = state,
        .card = making.card,
        .codec = making.codec,
        .input = making.input,
        .in = .{ .hw = &making.card.hw, .count = in_buffers, .bytes = buffer_bytes },
        .source = source,
    };
    if (addSourceModes(instance, source) == 0) return err.RTAERR_BAD_MODE;
    source.ops = &source_ops;
    source.buffer_frames = buffer_frames;
    // A buffer fewer than the ring has: the one handed out is a buffer
    // behind the controller.
    source.buffers = in_buffers - 1;
    return err.RTAERR_OK;
}

/// Every rate of `input_file.rates` the converter takes, as the source's
/// modes, 48000 first where it takes it: the one a source starts in
/// when no mode is asked for. None where it takes no 16-bit samples.
fn addSourceModes(instance: *SourceInstance, source: *rta.AudioSource) u32 {
    var offered: [input_file.rates.len]u32 = undefined;
    const count = input_file.ratesOf(instance.input.pcm, &offered);
    for (offered[0..count], 0..) |rate, n| {
        var name: [*:0]const u8 = source_mode_names[0];
        for (input_file.rates, source_mode_names) |each, called| {
            if (each == rate) name = called;
        }
        instance.modes[n] = .{
            .node = .{ .name = name },
            .id = rate,
            .rate = rate,
            .bits = 16,
            .channels = 2,
            .sides = rta.AUDIOSIDES_LEFT_FIRST,
            .flags = if (n == 0) rta.sinks.AUDIOMF_DEFAULT else 0,
        };
        instance.sys.AddTail(&source.modes, &instance.modes[n].node);
    }
    return count;
}

/// The source gone: whatever it still holds given back, and its place
/// among those made emptied. The instance is rta's memory and goes with
/// the source.
fn destroySource(source: *rta.AudioSource) callconv(.c) void {
    const instance = sourceInstanceOf(source);
    inputDown(instance);
    const state = instance.state;
    for (state.heard[0..state.heard_count]) |*each| {
        if (@atomicLoad(?*SourceInstance, each, .acquire) == instance) @atomicStore(?*SourceInstance, each, null, .release);
    }
}

fn startSource(source: *rta.AudioSource, asked: *const rta.AudioMode, task: *exec.Task, signal_mask: u32) callconv(.c) i32 {
    const instance = sourceInstanceOf(source);
    if (instance.up) return err.RTAERR_IN_USE;
    const shape = stream_file.format(asked.rate, 16, 2) orelse return err.RTAERR_BAD_MODE;
    if (busyInput(instance)) return err.RTAERR_IN_USE;
    instance.task = task;
    instance.signal_mask = signal_mask;
    const code = inputUp(instance, shape);
    if (code != err.RTAERR_OK) inputDown(instance);
    return code;
}

fn stopSource(source: *rta.AudioSource) callconv(.c) void {
    inputDown(sourceInstanceOf(source));
}

/// Whether another source of this driver is already recording through
/// this one's converter: two ways in often share one, and a converter
/// sends one stream at a time.
fn busyInput(instance: *SourceInstance) bool {
    const state = instance.state;
    for (&state.heard) |*each| {
        const other = @atomicLoad(?*SourceInstance, each, .acquire) orelse continue;
        if (other == instance or !other.up) continue;
        if (other.codec == instance.codec and other.input.converter == instance.input.converter) return true;
    }
    return false;
}

/// The input stream started: the ring's memory, an input stream
/// descriptor of the controller, the way in switched on with its
/// converter told which stream to send on, and the descriptor set going.
fn inputUp(instance: *SourceInstance, shape: u16) i32 {
    const sys = instance.sys;
    const card = instance.card;
    const input = instance.input;
    // The buffers and the list after them, on the boundary the controller
    // wants both on, as a sink's.
    const size = in_ring_bytes + @sizeOf(stream_file.Entry) * in_buffers + stream_file.alignment;
    const memory = sys.AllocVec(size, exec.MEMF_DMA | exec.MEMF_CLEAR) orelse return err.RTAERR_NO_MEMORY;
    instance.memory = memory;
    const ring = (@intFromPtr(memory) + stream_file.alignment - 1) & ~(stream_file.alignment - 1);
    instance.ring = ring;

    const which = takeInputStream(card) orelse {
        sdk.exec.kprintf(sys, "%s: every input stream of the controller is taken\n", .{MODULE_NAME});
        return err.RTAERR_NO_INPUT;
    };
    instance.held = true;
    instance.in = .{
        .hw = &card.hw,
        .descriptor = which,
        .tag = stream_file.inputTag(card.hw.out_streams, which).?,
        .buffers = ring,
        .count = in_buffers,
        .bytes = buffer_bytes,
        .list = @ptrFromInt(ring + in_ring_bytes),
    };
    instance.filled = 0;
    instance.track = position.Ring.init(in_buffers, buffer_bytes, 0, .in);
    stream_file.describe(&instance.in);
    // Written back before the controller writes into it, so that no line
    // the caches still hold of the memory lands on what it wrote.
    card.hw.toDevice(ring, in_ring_bytes);
    @atomicStore(?*SourceInstance, &card.recording[which], instance, .release);

    // Whether anything is in the jack, said in the log: a recording of an
    // empty jack is silence, and this is where it says why.
    _ = codec_file.pinEmpty(&card.hw, instance.codec, input.pin, input.connectivity);
    input_file.routeOn(&card.hw, instance.codec, input);
    input_file.take(&card.hw, instance.codec, input, instance.in.tag, shape);
    // Running before it is started, as a sink's: an interrupt between the
    // two finds a source that answers for it.
    instance.up = true;
    if (stream_file.up(&instance.in, shape)) |failed| {
        instance.up = false;
        sdk.exec.kprintf(sys, "%s: input stream %d %s\n", .{ MODULE_NAME, which, failedText(failed) });
        return err.RTAERR_NO_INPUT;
    }
    instance.track = position.Ring.init(in_buffers, buffer_bytes, stream_file.fifo(&instance.in), .in);
    tellInput(instance);
    return err.RTAERR_OK;
}

/// A line of what the codec answers for the way in a stream was just
/// started on: the shape and the stream the converter holds, and what the
/// pin was left taking. Debug: it is read every time a source starts.
fn tellInput(instance: *SourceInstance) void {
    const card = instance.card;
    const codec = instance.codec;
    const input = instance.input;
    const shape = controller.verb(&card.hw, codec.address, input.converter, verbs.format_get) orelse 0;
    const stream = controller.verb(&card.hw, codec.address, input.converter, verbs.stream_channel_get) orelse 0;
    const pin = controller.verb(&card.hw, codec.address, input.pin, verbs.pin_control_get) orelse 0;
    sdk.exec.klog(instance.sys, exec.LOG_DEBUG, "%s: converter %d holds shape %x, stream %x, on descriptor %d; pin %d takes %x\n", .{
        MODULE_NAME,
        @as(u32, input.converter),
        shape,
        stream,
        instance.in.descriptor,
        @as(u32, input.pin),
        pin,
    });
}

/// Everything the input stream took given back: the descriptor stopped,
/// the way in switched off, the descriptor and the memory freed. Safe to
/// call on a start that failed half way.
fn inputDown(instance: *SourceInstance) void {
    const sys = instance.sys;
    const card = instance.card;
    if (instance.held) stream_file.down(&instance.in);
    // Switched on as soon as the descriptor was held, as a sink's way out.
    if (instance.held) input_file.routeOff(&card.hw, instance.codec, instance.input);
    instance.up = false;
    if (instance.held) {
        @atomicStore(?*SourceInstance, &card.recording[instance.in.descriptor], null, .release);
        giveInputStream(card, instance.in.descriptor);
    }
    instance.held = false;
    if (instance.memory) |memory| sys.FreeVec(memory);
    instance.memory = null;
    instance.ring = 0;
    instance.task = null;
}

/// An input stream of the controller claimed, by its number, which is
/// also its descriptor's. Null where they are all taken, or where its tag
/// would be past what a tag can say.
fn takeInputStream(card: *Card) ?u32 {
    var which: u32 = 0;
    while (which < card.hw.in_streams) : (which += 1) {
        if (which >= max_descriptors or stream_file.inputTag(card.hw.out_streams, which) == null) return null;
        const bit = @as(u32, 1) << @intCast(which);
        if (@atomicRmw(u32, &card.busy_in, .Or, bit, .acq_rel) & bit == 0) return which;
    }
    return null;
}

fn giveInputStream(card: *Card, which: u32) void {
    _ = @atomicRmw(u32, &card.busy_in, .And, ~(@as(u32, 1) << @intCast(which)), .acq_rel);
}

/// The oldest buffer the controller has filled that has not been handed
/// out, read past the processors' caches: whole a buffer's time before,
/// however early the controller raised the interrupt for the one after it
/// - the one filled last is held back -, and not yet being written again.
/// Null when there is none. Buffers the controller came round to before
/// they were handed are counted as lost. Which buffer was filled last,
/// the position has the last word on, as a sink's has (`position.zig`).
fn sourceBuffer(source: *rta.AudioSource) callconv(.c) ?[*]const i16 {
    const instance = sourceInstanceOf(source);
    if (!instance.up) return null;
    const link = regs.read32(instance.in.at(), regs.sdlpib);
    const count = @atomicLoad(u32, &instance.filled, .acquire);
    const took = instance.track.take(count, link) orelse return null;
    source.overruns +%= took.missed;
    const at = instance.ring + took.which * buffer_bytes;
    instance.card.hw.fromDevice(at, buffer_bytes);
    return @ptrFromInt(at);
}

/// No library and no vectors: the tag's init is the whole of it.
export const rta_hda_tag: exec.Resident linksection(".resident") = .{
    .match_tag = &rta_hda_tag,
    .flags = exec.RTF_COLDSTART,
    .version = VERSION,
    .pri = 31,
    .type = .rta_driver,
    .name = MODULE_NAME,
    .id_string = VERSION_STRING[1..], // past the NUL: a C string
    .init = @ptrCast(@constCast(&init)),
};
