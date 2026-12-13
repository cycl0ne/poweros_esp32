# USB

A USB controller is a bus: the sockets it drives are its own, and
keyboards, mice, sticks and hubs are plugged into them and pulled out while
the system runs. `usb.library`, in `LIBS:`, runs a bus: it finds what is
plugged in, gives each device an address and a configuration, drives
the hubs itself, and hands every other interface to a class driver in
`DEVS:usb/`. A class driver is the device the rest of the system already
speaks to: a USB keyboard is keyboard.device's keyboard, so nothing
above it knows where the keys came from.

This guide is the bus first, then looking at what is on it, driving a
device from a program, writing a class driver, the drivers there are -
keyboards and mice, sticks, serial and Ethernet adapters, Wi-Fi sticks -
and writing a controller.

## The pieces

```
 above them             keyboard.device,   fat-handler      con-handler       bsdsocket.library  audio.device
                        mouse.device       on DU<n>:        on AUX2:, AUX3:   on usb0            (rta.library)
                        (hid.library)
                             ^                  ^                ^                 ^                  ^
 class drivers,         usb/hid.device     usb/disk.device  usb/ftdi.device   usb/ecm.device     usb/uac.device
 DEVS:usb/                                                  usb/acm.device    usb/aic8800.device
                             |  USBClassBind, USBClassUnbind (DEVIF_USBCLASS)
 the bus                usb.library: a process per bus, hubs, pipes
                             |  DEVIF_USBHC: UHCMD_CONTROLXFER, ...
 the controller         usbotg.device (the chip's      xhci.device (xHCI on PCI),
                        DWC2), a unit per socket       a unit per controller
                             |  OwnUSBPort,                 |  ClaimPCIDevice
                             |  ReleaseUSBPort              |
 the port, PCI          usbport.resource (ROM):        pci.library: the
                        who holds the chip's ports     machine's PCI functions
                             |                              |
 the board              PARTKIND_USB in its system tag list, PARTKIND_PCI
```

| Piece | Where | What it is |
|---|---|---|
| `usbport.resource` | ROM | who holds each of the chip's USB ports, and which controller it is given to |
| `usbotg.device` | `DEVS:` | the chip's USB OTG controller as a host controller: transfers to devices on its bus, its root port answered as a hub; on the ESP32s' disks |
| `xhci.device` | `DEVS:` | xHCI controllers on PCI as host controllers - the VisionFive 2's VL805, the Raspberry Pi 4 Model B's, QEMU's qemu-xhci - a unit per controller, its USB 2 and USB 3 root ports answered as one hub; on the RISC-V 64 disk |
| `pci.library` | `LIBS:` | the machine's PCI functions, among which xhci.device finds its controllers ([pci](../autodocs/pci.md)); on the RISC-V 64 disk |
| `usb.library` | `LIBS:` | the bus: devices, hubs, descriptors, pipes, binding, notification |
| `usb/hid.device` | `DEVS:usb/` | keyboards, mice, tablets and media keys, into keyboard.device and mouse.device |
| `hid.library` | `LIBS:` | what hid.device reads with: a report descriptor read, each report made into keyboard.device's and mouse.device's events ([hid](../autodocs/hid.md)) |
| `usb/disk.device` | `DEVS:usb/` | sticks, card readers and disks (mass storage, SCSI over Bulk-Only or USB Attached SCSI) as block devices, a drive `DU<n>:` each |
| `usb/ftdi.device` | `DEVS:usb/` | FTDI's serial chips as serial lines, with serial.device's API |
| `usb/acm.device` | `DEVS:usb/` | the communications class's serial lines (CDC-ACM), with serial.device's API |
| `usb/ecm.device` | `DEVS:usb/` | Ethernet adapters of the communications class (CDC-ECM) as a network device |
| `usb/aic8800.device` | `DEVS:usb/` | AIC8800 Wi-Fi sticks as a wireless network device, their firmware loaded from `DEVS:usb/firmware/aic8800/` |
| `usb/uac.device` | `DEVS:usb/` | speakers, headsets, microphones and sound adapters of the audio class as sound outputs and ways in, a sink or a source of rta.library each, on a controller with isochronous transfers |
| `C:USB` | | starts and stops a bus |
| `C:USBInfo` | | lists what is on the buses, the current each device draws, who holds the ports, and the socket of the machine's each device is plugged into where the machine describes its sockets |

## A bus

A bus is a controller. The board's own come first: the `PARTKIND_USB`
parts of its system tag list with `USBROLE_HOST`, numbered from 0 in the
order the board lists them - a controller built into a chip, which nothing
could find by itself. Every number past those is an xHCI controller on
PCI, as many as the machine has: a machine whose controllers are all
functions on a bus lists no part at all, and how many buses it has is its
own answer rather than a number written down anywhere. `USBERR_NOBUS` is
what the number after the last one gives, so a walk starts at 0 and ends
there. Opening the library starts nothing; `StartUSB` starts a bus,
`StopUSB` stops it.

```sh
USB START          ; bus 0
USB STOP BUS 0
USB AUTO           ; every bus whose socket can only be a host
USB                ; which buses run
```

`S:Startup-Sequence` runs `USB AUTO` before the desktop comes up, so on a
board whose keyboard and mouse are USB - the ESP32-P4-PC, whose four
USB-A sockets are behind a hub, and the VisionFive 2 - they work from the
first picture on. A
socket that is also the console's - the ESP32-S3 boards', whose one USB
port is the serial console and the JTAG as the chip starts - is left to
`USB START` by hand.

**A machine started from a USB stick** has its buses running before
there is a `DEVS:` to read: the kernel of a machine whose firmware is
UEFI carries usb.library, xhci.device and usb/disk.device, and where the
disk the firmware started from is not found at cold start, `usbstart`
starts every bus so that the stick is ([the install
guide](install.md#the-medium-a-machine-is-first-reached-with)). The class
drivers the kernel carries are in usb.library's table from the start,
ahead of a file of the same name; those in `DEVS:usb/` join it once the
drawer can be read. `StartUSB` on a bus that runs - which is what
`USB AUTO` then does - has the bus offer every interface no driver took
to the drivers there are by then, so a keyboard that was plugged in as
the machine started gets its driver when `S:Startup-Sequence` reaches
that line.

**The ESP32-S3's port.** The chip has one USB port, GPIO19 and GPIO20,
and two controllers that can have it: USB-Serial-JTAG - the console and
the JTAG, whose it is as the chip starts - and the OTG controller.
`usbport.resource` keeps who holds it. usbserial.device bids for it at
the lowest priority; a bus that starts bids above it, the console lets
go between two of its writes, and the resource switches the port to the
OTG controller and sets its pads for a host. `USB STOP` gives it back.
While the bus has the port, the console and the JTAG are off the cable:
`USB START` typed on the USB console ends that session, and the bus is
reached through the board's other console or the screen. A board whose
socket's lines are shared with something else has them switched to the
port as the bus starts (`PART_PinSwitch`: the 7B's CAN transceiver).

```
1.System:> USBInfo PORTS
port 0: usbserial.device
1.System:> USB START
1.System:> USBInfo PORTS
port 0: usbotg.device
```

On the ESP32-P4 each controller has a port of its own - USB-Serial-JTAG
port 0, the full-speed OTG controller port 1, the high-speed one port 2 -
and nothing is switched; the resource only keeps who holds which.

A controller on PCI has no port to share. xhci.device bids for none: its
root ports are its own, and its bus is one of the xHCI functions
pci.library found, in the order they lie on PCI - the first number past
the board's own controllers is the first function, and so on for as many
as the machine has. A PC's sockets come in groups with a controller each,
some at the front, some at the back, more behind the chip's own bridges,
so this is the usual way a machine has several buses.

A started bus has a process of its own. It sets up the root hub, then
each device as it comes: the port debounced and reset, the device asked
at address 0 for its first eight bytes, given an address, asked for its
descriptors and its strings, and set to a configuration: the first of
its configurations with an interface some driver in `DEVS:usb/` takes,
or its first if none has. A hub is the library's own; every other
interface is offered to the class drivers. A device that goes takes everything that
hangs off it with it: each driver is told, the device leaves the list,
and its address is free again.

| Board | The socket | As a host |
|---|---|---|
| ESP32-P4-PC | four USB-A behind an FE1.1s hub, on the P4's high-speed controller | started at boot; the hub gives each socket its 5 V |
| CrowPanel | USB-C, wired as a device | - |
| 7B, ES3C35P | the console's USB-C | by hand (`USB START`), the console giving up the port; not yet tried on the boards |
| QEMU | the emulator's DWC2, with what `-Dusb` plugs in | started at boot |
| VisionFive 2 | four USB-A on the VL805, an xHCI controller on PCI Express port 0, their USB 2 lines through the VL805's own hub, their USB 3 lines on its USB 3 root ports | started at boot; the hub, keyboards and mice work; a USB 3 device at SuperSpeed: not yet tried on the board |
| Raspberry Pi 4 Model B | four USB-A on the VL805, behind the BCM2711's PCI Express port, the same way; the VideoCore's firmware loads the VL805's code into it as xhci.device starts the unit | started at boot; not yet tried on the board |
| QEMU's RISC-V virt | qemu-xhci, with `-device qemu-xhci` on QEMU's command line | started at boot when the controller is there |

**Speeds.** The ESP32-S3's port and the P4's full-speed controller run
at full speed, 12 Mbit/s, a low-speed device on them at 1.5 Mbit/s. The
P4's high-speed controller runs at high speed, 480 Mbit/s, where what is
plugged in has it. Behind a high-speed hub - the ESP32-P4-PC's - a full-
or low-speed device, most keyboards and mice, is reached through the
hub's transaction translator: the controller sends it split
transactions, a packet at a time, and the hub talks to it at its own
speed. An xHCI controller's root ports are one hub, its USB 2 ports
first, then its USB 3 ports; a socket has one of each. A USB 3 device
trains its link on the USB 3 port and runs at SuperSpeed, 5 Gbit/s - a
SuperSpeedPlus one at SuperSpeed too - and anything else is on the USB 2
port, at high, full or low speed. A USB 3 hub is two hubs: its
SuperSpeed half, on a USB 3 port, has the USB 3 devices behind it, its
USB 2 half, on the USB 2 port, the rest. A SuperSpeed link that failed
(SS.Inactive, compliance mode) is warm reset, and what is on it comes in
as if plugged in. Endpoint 0 of a SuperSpeed device takes 512 bytes, and
an endpoint bursts as its companion descriptor says - an isochronous one
up to its bytes an interval, in as many bursts as its Mult says; a
high-speed interrupt or isochronous endpoint has its more transactions
a microframe. A SuperSpeed bulk endpoint may have streams, queues of
its own each with a transfer out at once, the device choosing which it
moves next (`OpenUSBStreamPipe`).

**A SuperSpeed link rests** in U1 and U2 while it has nothing to move,
where the device's BOS offers them. usb.library works out how long the
way back from each takes, over every link between the controller and
the device, and tells the device with SET_SEL - xhci.device takes the
longest into the slot's Max Exit Latency, and a controller that cannot
allow for it refuses the SET_SEL, which leaves the link in U0. The
port then takes the link down after it has been idle three times that
long (its U1 and U2 timeouts; U1's at most 127 µs, else the port leaves
it to the device), and the device is let take it down itself
(U1_ENABLE, U2_ENABLE). A state the device refuses has its port's
timeout back at 0. A hub's own link stays in U0, and so does a
device's whose configuration has an isochronous endpoint: its data
cannot wait for the link to come back. What was set at a port is taken
back as its device goes.

Behind a high-speed hub, xhci.device tells the controller which
hub and port a full- or low-speed device hangs off, and the controller
does the split transactions itself.
`USBInfo` shows each device's speed.

## What is on it

`USBInfo` lists every device: its bus and address, the hub and port it
is plugged into, its speed, vendor and product, the most current it
draws in mA, its name, and who drives each of its interfaces.

```
bus addr hub port speed  id         class    mA  device
  0    1   0    0 full   0000:0000  hub       -  xHCI root hub
                                    interface 0: usb.library
  0    2   1    1 high   0627:0001  -       100  QEMU USB Keyboard, QEMU
                                    interface 0: usb/hid.device
  0    3   1    2 high   0627:0001  -       100  QEMU USB Tablet, QEMU
                                    interface 0: usb/hid.device
  0    4   1    3 full   0409:55AA  hub       0  QEMU USB Hub, QEMU
                                    interface 0: usb.library
  0    5   4    1 full   0627:0001  -       100  QEMU USB Keyboard, QEMU
                                    interface 0: usb/hid.device
```

`USBInfo FULL` adds, for each device, the USB version it speaks and its
own version, its serial number, its place below the root hub and its
speed, the current it draws of what its port gives, whether it powers
itself or runs on the bus, and whether it can wake the machine; then
its interfaces and endpoints, and the states a SuperSpeed device's link
rests in. `DEVICE` takes one device by its address:

```
1.System:> USBInfo DEVICE 5 FULL
bus addr hub port speed  id         class    mA  device
  0    5   4    1 full   0627:0001  -       100  QEMU USB Keyboard, QEMU
                                    interface 0: usb/hid.device
      USB 2.0, version 0.00, serial 68284-0000:00:01.0-3.1
      at 0-3.1, up to 12 Mbit/s
      draws up to 100 mA of the 500 mA its port gives, from the bus; it can wake the machine
      interface 0.0  class hid (3/1/1), 1 endpoints
        endpoint 0x81  in  interrupt, 8 bytes, every 10
```

Its place, `0-3.1`, is bus 0, the root hub's port 3, and port 1 of the
hub plugged in there. What a device draws is what its configuration
says it draws at most. What its port gives is what the USB rules give
it: 500 mA below SuperSpeed and 900 mA at it on a root hub's port or on
one of a hub that powers itself, 100 mA and 150 mA on one of a hub that
runs on the bus. A device that draws more than its port gives says so
in the list. How much a board's sockets can really give, the stack does
not know.

Where the machine describes its sockets - a board in the part of each
controller of its own, a PC's firmware in its tables for each xHCI
controller - `USBInfo` says under a device which socket of the machine's
it is plugged into: the kind, the number the machine gives it among
those beside it, and the side of the case where the machine says; or
the port inside the machine, for one wired to something within it. A
device behind a hub is in the socket its hub is in. On the NucBox K6:

```
  0    2   1    1 high   3151:5007  -       496  AM INFINITY 8K MOUSE,
                                    in the USB-A socket 1 on the case
                                    interface 0: usb/hid.device
                                    interface 1: usb/hid.device
  0    3   1    5 high   0E8D:C616  ?       100  Wireless_Device, MediaTek Inc.
                                    on port 5, inside the machine
                                    interface 0: usb/bluetooth.device
```

A program asks the same of the library: `GetUSBSocket(device, &socket)`
fills a `UsbSocket` (`sdk/libs/expansion/systemtags.zig`) - `kind`
(`USBSOCKET_A`, `USBSOCKET_A3`, `USBSOCKET_C`, `USBSOCKET_B`,
`USBSOCKET_MICRO`, `USBSOCKET_INTERNAL`), `flags` (`USBSOCKETF_CONNECTABLE`,
`USBSOCKETF_VISIBLE`), `side` (`USBSIDE_*`) and `position` - and answers
false where nothing describes the socket. A PC's tables are read once
the firmware's code is started (`C:Acpi START`); a device plugged in
before that is answered from then on.

A program reads the same from the library's list, a `USBDevice` per
device, between `ObtainUSBDeviceList` and `ReleaseUSBDeviceList`. The
list is held shared: copy what is wanted and let go before printing, or
a device plugged in meanwhile waits.

```zig
const ub: *UsbBase = @ptrCast(sys.OpenLibrary(usb.USBNAME, 1) orelse return);
defer sys.CloseLibrary(ub.lib());
const list = ub.ObtainUSBDeviceList();
var it = list.iterator();
while (it.next()) |node| {
    const device: *usb.USBDevice = @fieldParentPtr("node", node);
    // device.address, device.descriptor.vendor_id, device.product ...
}
ub.ReleaseUSBDeviceList();
```

`AddUSBNotify(task, signals)` sends the signals whenever a device comes,
goes or is bound; the program reads the list again.

input.device hears of the same: usb.library writes an `IECLASS_USB`
event for every device that comes, once its interfaces were offered to
the class drivers (a hub before what is plugged into it), and for every
one that goes, once it is off the list - `subclass`
`IESUBCLASS_USB_ATTACHED` or `IESUBCLASS_USB_DETACHED`, `code` the bus
and address (`bus << 8 | address`), `x` and `y` the vendor and product
id. A device that could not be set up comes too: it is on the list,
`USBDF_FAILED`. intuition tells every window that asks for
`IDCMP_USBCHANGE`, the subclass in its `code` (`WMHI_USBCHANGE` for a
windowclass window), so a window showing devices needs no task of its
own to hear of them. `C:test/Input` prints the events as they pass.

A device's descriptors are kept as they came, in its `config`.
`FindUSBInterface` finds an interface by class, subclass and protocol,
`FindUSBEndpoint` an interface's endpoint by direction and type, and
`NextUSBDescriptor` any descriptor - a class's own, a HID descriptor
after its interface. Their fields wider than a byte are `align(1)`: a
descriptor sits wherever the device put it.

## Driving a device from a program

A device no class driver took - a microcontroller with a protocol of its
own, a test - is driven by a program. `ClaimUSBInterface` takes an
interface for it, as a driver would; `ReleaseUSBInterface` gives it
back.

A **pipe** is a request already filled in for one endpoint:
`OpenUSBPipe(device, endpoint_address, reply_port)` gives an `IOUsbHC`
whose command, address, speed, endpoint, packet size, interval and hub
are set, and what the endpoint moves besides a packet at a time:
`burst` (wire packets a burst less one - a SuperSpeed endpoint's from
its companion descriptor, a high-speed interrupt or isochronous one's
more transactions a microframe from wMaxPacketSize), `mult` (a
SuperSpeed isochronous endpoint's bursts an interval less one),
`interval_bytes` (a periodic endpoint's bytes an interval) and
`binterval` (a periodic endpoint's bInterval as it stands, which at
high speed and SuperSpeed can be shorter than the millisecond
`interval` rounds it up to; usb.library 1.16). The program
sets the data and sends it, as often as it likes; the endpoint's data
toggle stays in the pipe.

```zig
if (!ub.ClaimUSBInterface(device, 0, "MyTool")) return fail("interface 0 is taken");
defer ub.ReleaseUSBInterface(device, 0);
const interface = ub.FindUSBInterface(device, null, d.USB_CLASS_VENDOR_SPEC, -1, -1) orelse return;
const in = ub.FindUSBEndpoint(device, interface, d.USB_DIR_IN, d.USB_ENDPOINT_XFER_BULK) orelse return;
const pipe = ub.OpenUSBPipe(device, in.endpoint_address, port) orelse return;
defer ub.CloseUSBPipe(pipe);

var buffer: [64]u8 = undefined;
pipe.io.std.data = &buffer;
pipe.io.std.length = buffer.len;
if (sys.DoIO(&pipe.io.std.req) == 0) use(buffer[0..@intCast(pipe.io.std.actual)]);
```

A SuperSpeed bulk endpoint whose companion descriptor offers streams
takes its transfers on them: `OpenUSBStreamPipe(device,
endpoint_address, stream, reply_port)` gives the pipe of one stream,
from 1 to the endpoint's streams (2^MaxStreams, at most 16), and null
below SuperSpeed or for an endpoint without them. Each stream is a
queue of its own: a transfer on one waits only for those before it on
the same, so a pipe per stream can each have one out, and the device
says which it moves next. Every transfer on such an endpoint goes on a
stream: a plain pipe on it has the controller add the endpoint afresh
without them, and what was on its streams ends with `UHIOERR_HOSTERROR`.
xhci.device has 16 an endpoint where the controller has room for them;
a controller without streams answers the first transfer
`UHIOERR_HOSTERROR`.

- A **bulk** read waits until the device sends; a short packet ends it.
  `nak_timeout` (milliseconds) gives up on a device that never does.
- An **interrupt** read is asked for every `interval` milliseconds until
  the device has something; it holds none of the controller's channels
  while it waits. After 100 ms with nothing, usbotg.device asks only
  every 8 ms until the device answers, so an idle keyboard or mouse
  costs little, and the first report after a pause is at most 8 ms
  late. Read one packet at a time: a device sends a report a packet.
  A high-speed or SuperSpeed endpoint may ask to be read more often -
  every microframe for a mouse that reports 8000 times a second -
  and xhci.device (1.14) asks it as its `binterval` says; asked only
  once a millisecond, such a mouse drops off the bus.
- An **isochronous** transfer is a run of packets, one each
  `interval`, at most `UHC_ISO_PACKETS` of them, nothing resent:
  `std.length` bytes cut into packets of `iso_packet` (the endpoint's
  packet size unless set otherwise), or with `iso_list` and `iso_count` a
  `UsbIsoPacket` each, its own length, the packets one after the other
  in the data. A packet is an interval's: where `interval_bytes` is more
  than the packet size, it may be up to that many, and xhci.device sends
  it as the interval's bursts; usbotg.device moves a packet of the
  endpoint's size an interval and refuses a bigger one
  (`IOERR_BADLENGTH`). A stream keeps two or more on the controller, a pipe
  each on the endpoint: each starts in the interval after the one
  before ends, so one sent before the last has played leaves no gap.
  The endpoint is in a setting of its own, chosen with `SET_INTERFACE`
  first. xhci.device has them, OUT and IN; usbotg.device answers
  `IOERR_NOCMD`. A high-speed endpoint asking more often than once a
  millisecond gets no pipe.
- **What became of each packet** comes back with the transfer, which
  ends with `io_Error` 0 however many were lost: `std.actual` the bytes
  that went or came, `iso_lost` the packets that did not, and in a list
  each packet's `actual` and `status` - `UHIOERR_MISSED` for one whose
  time had passed before the controller had it. `iso_frame` is the frame
  the transfer started in; `iso_gap` the frames the endpoint went
  without since the transfer before it, which a stream that ran dry
  shows - 0 for one that followed on, and for the first after AbortIO.
  `UHF_ISO_FRAME` in `flags` starts a transfer in the frame `iso_frame`
  names, up to `UHC_ISO_AHEAD` frames on (`USBHCInfo.frame` from
  `UHCMD_QUERYDEVICE` is the frame now); one that cannot be had is
  answered `UHIOERR_MISSED`.
- **Bus time** is the controller's: it adds an endpoint only while the
  bus's frames have room for it, and a transfer to one it cannot fit
  ends with `UHIOERR_BANDWIDTH`.
- A **stall** ends a transfer with `UHIOERR_STALL`; `ClearUSBStall`
  clears the endpoint's halt and its toggle.
- A device that goes ends its transfers with `UHIOERR_DETACHED`.

`DoUSBControl(device, &setup, data, &actual)` makes a control transfer
on endpoint 0 and waits for it; any task may make one at any time.

## Writing a class driver

A class driver is a device in `DEVS:usb/` that speaks `DEVIF_USBCLASS`
(sdk/devices/usbclass.zig): two calls after BeginIO and AbortIO,
`USBClassBind` and `USBClassUnbind` (sdk/fd/usbclass_lib.fd), and a ROM
tag that says what it drives. usb.library reads that tag from the file
without loading it, when the first bus starts; a driver is loaded only
when something it drives is plugged in, and closed again when it drives
nothing.

**The tag** is a `ResidentUSBClass`: a `ResidentDevice` with
`RTF_DEVICEINFO`, whose `speaks` lists `DEVIF_USBCLASS`, and a table of
what it drives, ended by an empty entry.

```zig
const speaks = [_]u32{ devices.DEVIF_USBCLASS, 0 };
const matches = [_]usbclass.USBMatch{
    .{ .fields = usbclass.USBMATCH_CLASS | usbclass.USBMATCH_SUBCLASS | usbclass.USBMATCH_PROTOCOL,
       .interface_class = d.USB_CLASS_HID, .interface_subclass = d.HID_SUBCLASS_BOOT,
       .interface_protocol = d.HID_PROTOCOL_KEYBOARD },
    .{},
};
export const my_device_tag: usbclass.ResidentUSBClass linksection(".resident") = .{
    .device = .{
        .resident = .{ .match_tag = @ptrCast(&my_device_tag), .flags = exec.RTF_AUTOINIT | exec.RTF_DEVICEINFO,
            .version = 1, .type = .device, .name = "my.device", .id_string = ..., .init = &init_table },
        .speaks = &speaks,
        .units = 0,
    },
    .matches = &matches,
};
```

An entry names a vendor and product, or a class, subclass and protocol,
or any mix (`USBMATCH_*`). An interface is offered to the drivers whose
entries match it, the most specific first - a vendor and product above
any class - and among equals the higher `priority`. A driver for one
chip of a class, an FTDI serial adapter, is offered its chip before the
class's driver is.

**The calls.** usb.library opens the driver on `USBCLASS_UNIT_BIND` - the
driver itself, none of its units - and calls through its jump table:

- `USBClassBind(binding)`: take the interface, or decline it. It runs on
  the bus's process, which sets up nothing else meanwhile: check the
  interface, make the control transfers it needs (`DoUSBControl`), open
  the pipes, fill a unit, send the first read, and return. A read's
  reply goes to the driver's own task, which is where the waiting is
  done. `binding.unit` says which unit it filled, `binding.driver_data`
  is the driver's.
- `USBClassUnbind(binding)`: the device went, or the bus stops. Every
  request outstanding on it is taken back, its pipes closed, its unit
  left empty. A request's reply comes to the driver's task, so it is the
  task that takes them back: the call asks the task and waits for it.

`usb/hid.device` is the example: one task for every keyboard and mouse
it drives. Each interface's report descriptor goes to hid.library
(`OpenHID`), which opens its sources on keyboard.device and
mouse.device (`KBDF_SOURCE`, `KBD_ADDEVENT`), and each report read goes
on to it (`HIDInput`), to be turned into key-downs and key-ups, or into
moves, buttons and the wheel. A keyboard or a mouse is read by its own
report descriptor - where its report keeps the keys, or the buttons,
X, Y and the wheel, and its report ID - since many send another report
than the boot one (a mouse 16-bit moves, a keyboard a bit for every
key, or its keys in a report of their own, a receiver a keyboard and a
mouse in one) and do not switch when asked; only one whose descriptor
says nothing the library can use is put in the boot protocol
(`HIDF_BOOT`). A keyboard that describes its keys more than once - a
receiver six at a time in one report, and a bit for each in two
others - is read in each of those reports, up to four, and a key is
down while any of them holds it. A keyboard's Caps Lock light comes
back from the library as an output report (`HIDA_OutputHook`), which
the driver sends with SET_REPORT.

A device's name in exec is its name after the last `/`: a driver in
`DEVS:usb/` must not be called as a device in the ROM is -
`usb/serial.device` would open the ROM's serial.device.

## Keyboards and mice

keyboard.device and mouse.device are in every board's ROM, and take
what they report from **sources**: an open with `KBDF_SOURCE` or
`MOUSEF_SOURCE` hands them events with `KBD_ADDEVENT` or
`MOUSE_ADDEVENT`. A key held by two keyboards is down once; a keyboard
that goes lets go of what it held. Repeat, the qualifiers and dead keys
stay keyboard.device's and input.device's, whichever keyboard the keys
came from. A USB mouse says how far it went; intuition adds that up into
where the pointer is. A tablet says where it is on a surface of its own -
QEMU's `usb-tablet`, which follows the host's pointer over the
emulator's window: hid.library hands mouse.device that place as a
fraction of the surface (`IESUBCLASS_TABLET`, 0 to `IETABLET_MAX`), and
intuition puts the pointer as far across the front screen. hid.device
takes the boot subclass's keyboards and mice, and any other HID interface
whose report descriptor describes a keyboard, a mouse or a consumer
control - a keyboard's media keys, often an interface of their own, or a
remote control's - or several, told apart by their reports' IDs; a mouse
with an absolute X and Y is a tablet. The media keys - play/pause, play,
pause, stop, previous, next, rewind, fast forward, mute and the volume
down and up - are rawkeys like the others (`sdk/devices/keyboard.zig`),
which no keymap gives a character. `C:test/KeySource` is a source from
the shell, and
`KBD_READSOURCES` says how many keyboards there are - the keyboard on
the screen comes up only while there is none.

## Sticks and card readers

`usb/disk.device` drives mass storage that speaks SCSI over Bulk-Only
Transport - nearly every stick and card reader - or over USB Attached
SCSI (UAS), as many USB 3 disks and enclosures do. Its units are drives:
each logical unit of what is plugged in takes the lowest unit free, so
a stick is `DU0:`, a second one `DU1:`, and a card reader's two slots
are two drives. A stick pulled out frees its unit, and the next one
plugged in is `DU0:` again.

**The drives are made by the device.** The first time a medium comes
into unit n, the device makes its drives, as MountList entries would,
and starts their handlers, which read the stick and put its volumes on
the list; the desktop shows them. What the first stick holds says which
drives:

- **A RigidDiskBlock** ([disks guide](rdb.md)): a drive per partition
  not marked `PBFF_NOMOUNT`, named as the table says, with the handler
  its DosType asks for. The unit gets no drive of its own. A partition
  whose file system cannot go on a stick - the flash file system, or
  `MSH`/`POS\1` inside a partition - is passed over.
- **A GPT**, as a PC partitions a stick: a drive per partition of the
  RigidDiskBlock in its PowerOS container, as above, and one for each
  other GPT partition that holds a FAT32, exFAT or posfs volume and is
  not marked to be left alone (attribute bit 63) - the first `DU<n>`,
  every later one `DU<n>P<entry>`, `DU0P3:`. The unit gets no drive of
  its own.
- **No table**: `DU<n>` over the whole stick, with the handler its
  first block asks for. A posfs volume (`POS\0`) or a partition table
  with a posfs partition (`POS\1`) gives posfs-handler
  ([posfs guide](posfs.md)); anything else fat-handler, DosType
  `MSH\0`, which reads the stick's partition table and the boot sector
  of its first FAT partition. A stick with no partition table needs a
  MountList entry of the unit with DosType `MSD\0`, mounted before it
  is plugged in.

A name already on the list gets a dot added, as often as it takes: a
stick whose table names a partition `DH0`, plugged in beside the flash
disk's `DH0:`, gives `DH0.:`. A unit that a device node already opens -
a MountList entry mounted by hand - gets no drive of its own making:
that entry is the unit's drive, and its handler is started as the
device's own would be.

The drives stay from then on, with the handlers they got: a stick going
takes only its volumes, and the next one in the unit is read through the
same drives - a stick with another table needs a restart to be mounted
as that table says. Nothing in the MountList is needed, and nothing USB
is loaded at boot where no stick is plugged in.

**UAS** is taken where the interface has a setting for it, Bulk-Only
otherwise. Its four pipes - command, status, data in, data out - are
found by their pipe usage descriptors. At SuperSpeed a command's status
and data go on a stream of their own, set out before the command; below,
the disk says on the status pipe when it is ready for the data (Read
Ready, Write Ready). The sense of a command that fails comes with its
status, and the REQUEST SENSE after it is answered from that. A disk
over UAS is one drive, its first logical unit, with one command out at
a time. A status that does not fit the command, or does not come, resets
the logical unit (a task management request) and clears every pipe's
halt.

**A card reader's slots** are looked at once a second (TEST UNIT
READY): a card put in comes in as a stick does, one taken out goes.
A stick pulled out in the middle of a transfer ends that transfer at
once; the handler then asks about the volume, as for a card pulled out
of the board's slot.

**What is written reaches the stick itself** when the handler asks: a
stick may hold writes in memory of its own and put them down later, in
an order of its own. `CMD_UPDATE` goes to the stick as SYNCHRONIZE
CACHE for the whole medium, and once it is answered everything written
before it is on the stick; fat-handler sends it when a file is closed.
A stick that does not know the command holds nothing to put down, and
is not asked again until another medium comes into the unit.
`TDCMD_ERASE` and `CMD_CLEAR` are answered at once: a stick erases for
itself, and the device holds nothing.

Beside the block commands the units answer `HD_SCSICMD`
(sdk/devices/scsidisk.zig): a SCSI command block sent to the unit as it
is, with its data and, on request, the sense of a command that fails.
`C:test/SCSI` asks a unit what it is and whether a medium is in:

```
1.System:> C:test/SCSI 0
usb/disk.device unit 0: QEMU QEMU HARDDISK, disk
ready
```

A stick moves at most about a megabyte a second at full speed. On the
ESP32-P4-PC, at high speed, a SanDisk stick read a 300 MB file at about
22 MB/s (`Copy` to `NIL:`).

## Serial adapters

`usb/ftdi.device` drives FTDI's serial chips - the FT232R and FT232BM,
the FT2232, FT232H and FT230X - matched by vendor and product, since
they say nothing of a class. `usb/acm.device` drives the communications
class's serial lines (CDC-ACM): a microcontroller board's USB port, a
modem, an ESP32-S3's own USB-Serial-JTAG port. Both have serial.device's
API (sdk/devices/serial.zig) through the same unit code as the ROM's
serial ports (sdk/devices/serialunit.zig): the rate and the frame with
SDCMD_SETPARAMS, breaks, the modem lines in SDCMD_QUERY, reads that end
at a termination character.

**Units are lines, not adapters.** An adapter plugged in takes the
lowest free unit (four in each driver); pulled out, it leaves the unit
without a line - a read waits, a write fails with `SerErr_NoDSR` - until
the next one comes. A program may open a unit before anything is
plugged in, as it may a serial port with nothing on its cable.

`DEVS:MountList` has `AUX2:` on usb/ftdi.device unit 0 and `AUX3:` on
usb/acm.device unit 0, both con-handler at 115200 baud, 8N1: a shell on
the far end of an FTDI cable is

```
1.System:> Mount AUX2:
1.System:> Run NewShell AUX2:
```

DTR and RTS are both on while an adapter is bound - on together, so a
board that resets on DTR alone, as an ESP32 does, is not reset. An FTDI
chip sends what came in every 4 ms at the latest; a CDC-ACM device when
it likes, usually at once. The line's errors and breaks the adapter
reports come as the ROM's ports' do: `io_Status` and SDCMD_QUERY.

## Ethernet adapters

`usb/ecm.device` drives Ethernet adapters of the communications class's
Ethernet Control Model (CDC-ECM) - adapters that speak it, a phone's or
a Linux board's USB network, QEMU's `usb-net` - as a network device
(sdk/devices/network.zig). Its units are links: an adapter plugged in
takes the lowest free unit (two), and the unit runs with the adapter's
Ethernet address. Pulled out, the unit loses its carrier and goes off
line - what was waiting is answered - until the next one comes, whose
address it then takes.

**The interface is made by the device.** The first time an adapter
comes into unit n, the device's own DOS process runs `C:net/AddNetInterface
USB<n>`, which brings up `DEVS:NetInterfaces/USB<n>` as `usb<n>` - DHCP,
in the file `USB0` has. The file says `Start = DEVICE`, so the boot's
`AddNetInterface ALL` leaves it out, and nothing of the device is loaded
where no adapter is ever plugged in. The interface stays from then on:
down while the unit has no adapter, up with the next, whose address the
stack then takes - IPv6 makes its link-local address again from it - and
DHCP asks again:

```
1.System:> NetStatus INTERFACES
Name     Address         Netmask         State               MTU ...
usb0     10.0.3.15       255.255.255.0   up dhcp bound      1500 ...
         40:54:00:12:34:57 on usb/ecm.device unit 0, 12 Mbit/s, gateway 10.0.3.2
```

Many adapters speak a vendor's own protocol, or Microsoft's RNDIS,
beside or instead of ECM. One that has an ECM configuration as well is
set to it, as usb.library sets a device to the first configuration a
driver takes; QEMU's `usb-net` has RNDIS first and ECM second. At full
speed an adapter moves at most about a megabyte a second.

## Wi-Fi sticks

`usb/aic8800.device` drives the AICSemi AIC8800 sticks (A69C:8800): a
stick plugged in is its boot ROM, which the device gives its firmware -
read from `DEVS:usb/firmware/aic8800/`, which `scripts/fetch-aic8800.sh`
fetches and the build puts on the ESP32-P4's disk - and starts. The stick
then leaves the bus and comes back as the Wi-Fi itself (A69C:8801), which
the device brings up to a station and runs as unit 0, a wireless network
device with the requests of `sdk/devices/wireless.zig`. The boot ROM wants
a high-speed port: the ESP32-P4's; on a slower one the stick is left as it
is, and said so in the log.

The interface is the device's to bring up, as `usb/ecm.device`'s:
`DEVS:NetInterfaces/WLAN1` (`Start = DEVICE`) the first time a stick
comes up, as `wlan1`. A `Network` line there has that network joined,
with its passphrase from `ENVARC:Sys/net/networks/<network>`;
`C:net/Wireless DEVICE usb/aic8800.device` scans and joins by hand. The
network stays wanted: a stick pulled out and plugged in again joins it
again.

```
1.System:> C:net/Wireless DEVICE usb/aic8800.device SCAN
Network                          Access point       Chan Signal Security
HomeNet                          02:11:22:33:44:55   36  -62   WPA2
```

How it is built - the firmware's load, its messages, the frames, the
join - is `docs/aic8800.md`.

## Speakers, headsets and microphones

`usb/uac.device` drives the audio class: a streaming interface with a
setting it can play through - an isochronous OUT endpoint, linear PCM,
one or two channels of 16, 24 or 32 bits, at 48 kHz - becomes a sink of
rta.library, named as the device names its product, which audio.device
plays through as it does a board's codec (`C:test/AudioTest OUTPUTS` lists
it, `OUTPUT` picks it; the [sound guide](audio.md)). One with a
setting to record from - an isochronous IN endpoint of the same PCM -
becomes a source that audio.device records from: a headset's
microphone, a webcam's, one on its own (below). Every interface on a bus
without isochronous transfers is declined: a packet sent or asked for
as the interface is offered comes back `IOERR_NOCMD` on usbotg.device.
The binding's unit is 0 for a speaker, 1 for a microphone.

Started, the interface is put in its setting and its rate set where
the endpoint has that control. Three transfers of ten milliseconds go
round, each refilled as it comes back. What became of each is the
controller's to say: the frames the endpoint went without before a
transfer (`iso_gap`, the ring ran dry) are the time the speaker played
nothing, counted in `underruns` in whole buffers, the rest carried to
the next gap - all but the frames before the first transfer after a
start; a packet lost (`iso_lost`) took its own transfer's time and
counts nothing. Pulled out while it plays, its
sink is deleted, and audio.device goes on through the next output on
the list.

The volume audio.device plays the speaker at goes to its feature unit -
the first the stream reaches from its terminal, through a mixer or a
selector on the way: every channel with a volume is set in 1/256 dB within the range the
unit gives as it is bound (`GET_MIN`, `GET_MAX`), the mute is put on for
none at all, and what the range does not reach is left to the mix. A
device on its own clock - an asynchronous endpoint naming a feedback
endpoint - has a transfer of a buffer's packets kept on that endpoint
while it plays, an isochronous IN one; the rate its last whole packet
tells (10.14 samples a frame in three bytes, 16.16 in four) is noted,
and at the stop the average and its distance from 48 kHz go to the
debug output, in parts a million.

A microphone's modes are the rates its settings offer between 8 and 96
kHz, 48 kHz first; the source runs at the one it is started in, and its
priority of 35 puts it before the board's own ways in and a machine's
microphones and line in (30 and below). Its feature unit
is found from the terminal its stream goes out by, back along each
unit's first source - past a selector, to the unit after the
microphone - and at each start unmuted and set to 0 dB within its range
(`GET_MIN`, `GET_MAX`); an automatic gain control is left as the device
has it. Started, the interface is put in the mode's setting - the pipes
set for that setting's packet size, which may differ from one setting
to the next on the same endpoint - its rate set where the endpoint has
the control, and four transfers of ten milliseconds' packets go round,
each packet with room for the endpoint's largest. Packets come as long as the
device's clock had frames ready, and the frames are counted as they
come: an asynchronous endpoint (the device's own clock) and an adaptive
or a synchronous one are read the same way. A packet lost (its
`status`), or frames the endpoint went without before a transfer
(`iso_gap`), become as many frames of silence, so the recording keeps
its time, and count in the source's `overruns`. Pulled out while it
records, its source is deleted and the recording ends; uac.device waits
for the source to be given back before it lets the device go.

## Writing a controller

A host controller is a device that speaks `DEVIF_USBHC`
(sdk/devices/usbhc.zig). A request is one transfer to one endpoint of
one device, an `IOUsbHC` that carries everything the controller needs:
the device's address and speed, the endpoint, its packet size and
interval, the hub a low- or full-speed device hangs off, the setup
packet of a control transfer, the data and its toggle. The controller
keeps no table of devices.

A controller whose hardware does keep one works it out from the bus's
own requests. An xHCI controller wants a device slot for each device,
made before the device has an address and told where in the tree it is,
and xhci.device follows the bus:

- A hub's port reset - the root hub's, or one sent to a hub on the bus -
  says where the next device is, and whatever was on that port before
  is let go.
- The first request to address 0 after it is for that device: a slot is
  enabled and set up with the device's address held back (Address Device
  with BSR), so the device answers its first descriptor at address 0.
  The route and the root port come from the hub's slot, the speed and
  the transaction translator from the request.
- The `SET_ADDRESS` that follows is the controller's to send: the slot is
  addressed for real, and the bus's address bound to it.
- `SET_CONFIGURATION` has the configuration's endpoints added first, every
  interface's first setting, from the configuration as it was last read
  whole; an endpoint of another setting is added when a transfer names
  it.
- A hub's descriptor, once read, makes its slot a hub - its ports and its
  TT think time - before anything behind it is reset.
- A device its hub's port shows gone has its slot let go, and every slot
  below it.

- `UHCMD_CONTROLXFER`, `UHCMD_BULKXFER`, `UHCMD_INTXFER`, and on
  xhci.device `UHCMD_ISOXFER`, OUT only: a TD a packet - an Isoch TRB,
  Start Isoch ASAP - and up to four requests on the endpoint's ring at
  once, each request's packets in a slice of the endpoint's buffer.
  Only a request's last TRB interrupts, and its event answers it and
  any before it the controller reported missed. Nothing halts;
  AbortIO of one on the ring stops the endpoint and answers every one
  on it. usbotg.device answers `IOERR_NOCMD`.
- An interrupt endpoint is asked once per interval: one with nothing
  to say is asked again when its interval has passed, and a request's
  next transfer after an answer waits out the interval too, so a device
  that always answers is not asked as fast as its driver sends. One
  that has had nothing for a while may be asked less often: usbotg.device
  asks every 8 ms after 100 ms of nothing.
- Its root port is a hub: control transfers to the root hub's address -
  0 until SET_ADDRESS gives it one - are answered with a hub's
  descriptors and the port's status, and an interrupt transfer on its
  endpoint 1 waits for the port to change.
- A low- or full-speed device behind a high-speed hub comes with
  `hub_address` and `hub_port` set: the transaction translator its
  transfers go to as split transactions. They are 0 for a device the
  port reaches at its own speed.
- Errors are `UHIOERR_*`: a stall, a timeout, a device gone.

A controller built into a chip is found by its board part:
`PARTKIND_USB`, its chip - `StartUSB` opens usbotg.device for `CHIP_DWC2`
and xhci.device for `CHIP_XHCI` - which of the chip's controllers
(`PART_BusUnit`), and how the socket is wired -
its roles (`PART_UsbRoles`), its speed (`PART_UsbSpeed`), where its
5 V comes from (`PART_UsbVbus`), a hub's reset line (`PART_PinReset`),
a switch that gives it its pads (`PART_PinSwitch`), and the sockets its
ports are brought out to (`PART_UsbSockets`, `PART_UsbSocketCount`: a
`UsbSocket` per port, by the controller's own number for it), which
`GetUSBSocket` answers.

A controller on PCI is described by nothing at all. For a bus number past
the board's parts `StartUSB` opens xhci.device with that number less the
parts' count as its unit, and the device's own scan of PCI says how many
functions there are: the unit past the last one is `USBERR_CONTROLLER`,
which `StartUSB` gives back as `USBERR_NOBUS`. So the one place that
knows how many buses a machine has is the machine. Its sockets may be
described all the same, by the machine's firmware: acpi.resource writes
the ports' sockets of each xHCI function its tables describe into a part
of that function (`PARTKIND_PCI_FUNCTION`, `PART_PciAddress`), in the
same tags. A bus asks its controller once it has opened it
(`UHCMD_QUERYDEVICE`): `USBHCInfo.function` is the PCI function it is,
and `port_numbers` its own number for each root hub port - an xHCI's
root hub has its USB 2 ports first and its USB 3 ports after them, each
numbered by its port register - by which the sockets are found.

A controller that shares a port starts by bidding for it with `OwnUSBPort`
(`sdk/resources/usbport.zig`): a `USBPortHandle` with its priority
(`USBPORTPRI_HOST`), its name, the task and signals it is told by, its
controller (`USBCTL_OTG`, the unit) and its role. A port held by someone
of lower priority is wanted from that holder, which lets go when it can;
the bidder waits for its signals - usbotg.device a second at most - and
reads `state`: `USBPORT_HELD` once the port is switched to it. A
controller that stops lets go with `ReleaseUSBPort(USBPORTF_REMOVE)`
before it powers down, and the port goes to the next bidder.

A controller on PCI starts with its function instead. xhci.device's
first `OpenDevice` of a unit claims the function (`ClaimPCIDevice`),
resets the controller, sets its rings up, hooks its interrupt - a
message-signalled one (MSI or MSI-X) where pci.library gives it one, its
INTx line otherwise - and runs it; the last `CloseDevice` answers every
transfer and halts it. Everything the controller reads or writes is DMA
memory below 4 GiB, in whole cache lines. For a controller that sees the
processors' caches (pci.library's `dma_coherent`: the VL805, QEMU's), a
fence each way orders it: what the driver wrote before the controller is
told, what the controller wrote after the driver hears of it. For one
that does not (the BCM2711's and the BCM2712's), it is written back
before the controller is told and dropped from the caches before it is
read.

A VL805 runs code of its own, which it reads from an EEPROM beside it
where the board has one. On the Raspberry Pi 4 Model B the VideoCore's
firmware has the code instead: before the controller is reset,
xhci.device reads the version of the code the function runs (its
configuration space at 0x50, 0 for none) and, where it runs none, asks
the firmware through its mailbox to load it (NOTIFY_XHCI_RESET with the
function's address) and waits up to a second for the version, and a
millisecond more while the code starts - a controller register read
sooner goes unanswered, and the bridge makes that an error the
processor stops at - then asks the function again before it touches
the controller. PERST# takes the code away, so this is done at each
start of the unit, `UHCMD_USBRESET`'s too. pci.library reads the link
at each configuration access on the Broadcom bridges, so a VL805 that
has dropped off its link reads all ones, and the unit says the
controller does not answer instead of stopping the machine.

## In QEMU

`-Dusb` plugs QEMU's devices into the ESP32-S3 emulator's controller:

```sh
./zig build qemu-display -Dusb=usb-kbd,usb-mouse
./zig build qemu -Dusb=usb-hub,usb-kbd,id=kb1,usb-mouse
```

A device not put on the root port itself goes behind a hub QEMU adds.
In the monitor (Ctrl-A C on the serial console), `device_del kb1` pulls
the keyboard out, `device_add usb-kbd,id=kb2` plugs one in, `info usb`
lists them. QEMU's keyboards and mice are full speed, and its controller
has no device mode.

`usb-serial` is an FTDI FT232. Without a `chardev=` it gets a pty of its
own, whose name QEMU prints as it starts (`char device redirected to
/dev/pts/5`); a terminal on it (`screen /dev/pts/5 115200`) is the far
end of `AUX2:`. QEMU attaches the device only once the pty is open.

`usb-net` is a CDC Ethernet adapter. Without a `netdev=` it gets a user
network of its own, 10.0.3.0/24 - DHCP hands out 10.0.3.15, the gateway
is 10.0.3.2 - beside the machine's Ethernet on 10.0.2.0/24. In the
monitor, `netdev_add user,id=n1,net=10.0.3.0/24` and `device_add
usb-net,netdev=n1,id=un1` plug one in, `device_del un1` pulls it out.
The virt machines' display steps (`virt-display`, `virt64-display` and
their `ramfb` steps) plug a `usb-net` into the xHCI controller
themselves, on the user network at 10.0.2.0/24: it is those machines'
network. Every virt step plugs in QEMU's USB speaker, `speaker` in the
monitor, on the backend `-Daudio` names ([sound guide](audio.md)).

`-Dusb-disk=<image>` plugs in a stick whose blocks are a raw image file.
The volume is in a partition table's first FAT partition, as a stick is
sold, so `mkfs.fat` on a bare image is not enough: `truncate -s 64M
stick.img`, `echo 'start=2048, type=c' | sfdisk stick.img` and `mkfs.fat
-F 32 --offset 2048 stick.img` make one. `qemu` leaves the file as it was,
`qemu-disk` writes to it. The stick is `usbstick` in the monitor:
`device_del usbstick` pulls it out, and another goes in with
`drive_add 0 if=none,id=s2,format=raw,file=<image>` and
`device_add usb-storage,drive=s2,id=stick2`.

`./zig build virt` starts QEMU's RISC-V virt machine with an xHCI
controller and QEMU's USB speaker on it; the machine's `USB AUTO` starts
the bus at boot. A QEMU started by hand with `-device qemu-xhci` has the
controller as well, and `-device usb-kbd`, `-device usb-mouse` or a
`usb-storage` device go on its bus. QEMU puts a `usb-storage` on a USB 3 port, and the stick runs at
SuperSpeed; `-device qemu-xhci,p3=0` gives the controller USB 2 ports
only, and it comes in at high speed. `-device usb-uas,id=uas -device
scsi-hd,bus=uas.0,drive=d` is a disk over UAS, on streams at SuperSpeed
and with Read Ready and Write Ready at high speed. One plugged in from
the monitor (`device_add usb-uas,id=uas2`, then its `scsi-hd`) is
attached only once the disk is on it: `qom-set uas2 attached true`. `-device usb-audio,audiodev=snd,id=spk` with an audiodev (`-audiodev
pa,id=snd`, or `wav,id=snd,path=out.wav,out.frequency=48000,out.channels=2,out.format=s16`
for a file) is a speaker for `usb/uac.device`; `device_del spk` pulls it
out while it plays. QEMU's own mixing engine plays 0 dB at 240/255 of
full scale. Its speaker has no feedback endpoint and never loses a
packet, so those two are a real device's to show (QEMU 11.1.2). QEMU
has no USB microphone: a way in is a real device's to show too.
