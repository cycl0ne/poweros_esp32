// SPDX-License-Identifier: MIT
//! What an interface file says: its keywords read into a Config, with
//! the place of anything wrong in it.
//!
//! ```
//! /* DEVS:NetInterfaces/ETH0 */
//! Device    = networks/openeth.device
//! Unit      = 0
//! Configure = DHCP
//! ```
//!
//! | Keyword | What it sets |
//! |---------|--------------|
//! | `Device`, `Unit` | the network device in DEVS: and its unit |
//! | `Configure` | `DHCP`, or `FIXED` (the default) with the three below |
//! | `Address`, `NetMask`, `Gateway` | the address, its net, the default route |
//! | `NameServer` | a name server to ask, IPv4 or IPv6; up to four of each, one per line |
//! | `Domain` | where a name without dots is looked for |
//! | `MTU` | less than the link takes |
//! | `ReadRequests`, `WriteRequests` | how many requests the stack keeps with the device |
//! | `TCPSendSpace`, `TCPRecvSpace` | the ring sizes of every TCP connection |
//! | `Network` | the Wi-Fi network to join, for a Wi-Fi device |
//! | `Band` | the bands its access point may be on: `2.4`, `5`, `6`, a list of them such as `5,6`, or `ALL` (the default); `GHz` may follow each |
//! | `IPv6` | `AUTO` (the default: a link-local address, and addresses from the routers' prefixes), `FIXED` (the link-local one and `Address6` only) or `OFF` |
//! | `InterfaceID` | how IPv6 addresses end: `STABLE` (the default, RFC 7217, with the secret in `ENVARC:Sys/net/ipv6-secret`) or `EUI64` (the link's address) |
//! | `Address6`, `Prefix6`, `Gateway6` | an IPv6 address, its prefix length (64), and a router for the IPv6 default route |
//! | `PrivacyAddresses` | `YES`: beside each address from a router's prefix a temporary one, renewed daily, that connections going out are made from (RFC 8981); `NO` (the default) |
//! | `SerialDevice`, `SerialUnit`, `Baud` | the serial line under a SLIP device: a device with serial.device's API ("serial.device"), its unit (1) and speed (115200) |
//! | `Start` | `BOOT` (the default): `AddNetInterface ALL` brings it up; `DEVICE`: its device does, when its hardware first comes (a USB adapter plugged in), and `ALL` leaves it |
//!
//! Every keyword not in the table is an error, reported with its line and
//! column: a misspelt one would otherwise leave the interface without what
//! it was meant to say.

const sdk = @import("sdk");
const bsd = sdk.bsdsocket;
const wireless = sdk.devices.wireless;
const Scanner = sdk.dos.keywords.Scanner;

pub const Keyword = enum { device, unit, configure, address, netmask, gateway, nameserver, domain, mtu, read_requests, write_requests, tcp_send_space, tcp_recv_space, network, band, ipv6, interface_id, address6, prefix6, gateway6, privacy_addresses, serial_device, serial_unit, baud, start };

const names = [_]struct { name: []const u8, keyword: Keyword }{
    .{ .name = "DEVICE", .keyword = .device },
    .{ .name = "UNIT", .keyword = .unit },
    .{ .name = "CONFIGURE", .keyword = .configure },
    .{ .name = "ADDRESS", .keyword = .address },
    .{ .name = "NETMASK", .keyword = .netmask },
    .{ .name = "GATEWAY", .keyword = .gateway },
    .{ .name = "NAMESERVER", .keyword = .nameserver },
    .{ .name = "DOMAIN", .keyword = .domain },
    .{ .name = "MTU", .keyword = .mtu },
    .{ .name = "READREQUESTS", .keyword = .read_requests },
    .{ .name = "WRITEREQUESTS", .keyword = .write_requests },
    .{ .name = "TCPSENDSPACE", .keyword = .tcp_send_space },
    .{ .name = "TCPRECVSPACE", .keyword = .tcp_recv_space },
    .{ .name = "NETWORK", .keyword = .network },
    .{ .name = "BAND", .keyword = .band },
    .{ .name = "IPV6", .keyword = .ipv6 },
    .{ .name = "INTERFACEID", .keyword = .interface_id },
    .{ .name = "ADDRESS6", .keyword = .address6 },
    .{ .name = "PREFIX6", .keyword = .prefix6 },
    .{ .name = "GATEWAY6", .keyword = .gateway6 },
    .{ .name = "PRIVACYADDRESSES", .keyword = .privacy_addresses },
    .{ .name = "SERIALDEVICE", .keyword = .serial_device },
    .{ .name = "SERIALUNIT", .keyword = .serial_unit },
    .{ .name = "BAUD", .keyword = .baud },
    .{ .name = "START", .keyword = .start },
};

/// IPv6 text as the file gave it, and where, for the program to read -
/// and to say where it was wrong.
pub const Text6 = struct {
    text: [bsd.INET6_ADDRSTRLEN:0]u8 = @splat(0),
    line: u32 = 0,
    column: u32 = 0,

    pub fn given(text6: *const Text6) bool {
        return text6.text[0] != 0;
    }
};

pub const Config = struct {
    device: [64:0]u8 = @splat(0),
    unit: u32 = 0,
    dhcp: bool = false,
    /// Addresses in network order; 0 when not given.
    address: u32 = 0,
    netmask: u32 = 0,
    gateway: u32 = 0,
    nameservers: [bsd.NAMESERVERS_MAX]u32 = @splat(0),
    nameserver_count: usize = 0,
    /// IPv6 name servers, as text for the program to read.
    nameservers6: [bsd.NAMESERVERS_MAX]Text6 = @splat(.{}),
    nameserver6_count: usize = 0,
    domain: [64:0]u8 = @splat(0),
    mtu: u32 = 0,
    reads: u32 = 0,
    writes: u32 = 0,
    tcp_send_space: u32 = 0,
    tcp_recv_space: u32 = 0,
    network: [33:0]u8 = @splat(0),
    /// The bands its access point may be on (S2BANDF_*); 0 for any.
    bands: u32 = 0,
    /// IFIPV6_*, IFID_*, and the IPv6 address, its prefix length (0 when
    /// not given) and router.
    ipv6: u32 = bsd.IFIPV6_AUTO,
    interface_id: u32 = bsd.IFID_STABLE,
    address6: Text6 = .{},
    prefix6: u32 = 0,
    gateway6: Text6 = .{},
    /// Temporary addresses beside those from routers' prefixes.
    privacy_addresses: bool = false,
    /// The serial line under a SLIP device: empty, and 0, for its own
    /// choice.
    serial_device: [64:0]u8 = @splat(0),
    serial_unit: ?u32 = null,
    baud: u32 = 0,
    /// Brought up by its device rather than by `ALL`.
    by_device: bool = false,
};

/// What is wrong, and where.
pub const Problem = struct {
    kind: enum { none, unknown, equal, number, text, address, configure, missing, ipv6, interface_id, yes_no, start, band } = .none,
    /// The token it is about, and where it began.
    token: [sdk.dos.keywords.max_token:0]u8 = @splat(0),
    line: u32 = 0,
    column: u32 = 0,
};

fn upper(char: u8) u8 {
    return if (char >= 'a' and char <= 'z') char - 32 else char;
}

fn keywordOf(token: []const u8) ?Keyword {
    for (names) |entry| {
        if (entry.name.len != token.len) continue;
        var same = true;
        for (entry.name, token) |want, got| {
            if (want != upper(got)) same = false;
        }
        if (same) return entry.keyword;
    }
    return null;
}

/// A dotted address in network order, or null.
pub fn parseAddress(text: []const u8) ?u32 {
    var octets: [4]u8 = @splat(0);
    var part: usize = 0;
    var value: u32 = 0;
    var digits: u32 = 0;
    for (text) |char| {
        if (char >= '0' and char <= '9') {
            value = value * 10 + (char - '0');
            digits += 1;
            if (value > 255 or digits > 3) return null;
        } else if (char == '.') {
            if (digits == 0 or part == 3) return null;
            octets[part] = @intCast(value);
            part += 1;
            value = 0;
            digits = 0;
        } else return null;
    }
    if (digits == 0 or part != 3) return null;
    octets[3] = @intCast(value);
    return @bitCast(octets);
}

fn problem(scanner: *const Scanner, kind: @FieldType(Problem, "kind")) Problem {
    var found: Problem = .{ .kind = kind, .line = scanner.token_line, .column = scanner.token_column };
    @memcpy(found.token[0..scanner.len], scanner.token[0..scanner.len]);
    return found;
}

fn copyText(into: []u8, scanner: *const Scanner) void {
    const length = @min(scanner.len, into.len - 1);
    @memcpy(into[0..length], scanner.token[0..length]);
    into[length] = 0;
}

/// Every keyword in the file read into `config`: the first problem found,
/// or `.none`.
pub fn read(scanner: *Scanner, config: *Config) Problem {
    while (scanner.next()) {
        const keyword = keywordOf(scanner.token[0..scanner.len]) orelse return problem(scanner, .unknown);
        if (!scanner.next() or scanner.len != 1 or scanner.token[0] != '=') return problem(scanner, .equal);
        if (!scanner.next()) return problem(scanner, .text);
        const value = scanner.token[0..scanner.len];
        const number: u32 = @bitCast(scanner.number);
        switch (keyword) {
            .device => copyText(&config.device, scanner),
            .serial_device => copyText(&config.serial_device, scanner),
            .domain => copyText(&config.domain, scanner),
            .network => copyText(&config.network, scanner),
            .band => config.bands = parseBands(value) orelse return problem(scanner, .band),
            .ipv6 => config.ipv6 = if (keywordIs(value, "AUTO")) bsd.IFIPV6_AUTO else if (keywordIs(value, "FIXED")) bsd.IFIPV6_FIXED else if (keywordIs(value, "OFF")) bsd.IFIPV6_OFF else return problem(scanner, .ipv6),
            .interface_id => config.interface_id = if (keywordIs(value, "STABLE")) bsd.IFID_STABLE else if (keywordIs(value, "EUI64")) bsd.IFID_EUI64 else return problem(scanner, .interface_id),
            .privacy_addresses => config.privacy_addresses = if (keywordIs(value, "YES")) true else if (keywordIs(value, "NO")) false else return problem(scanner, .yes_no),
            .start => config.by_device = if (keywordIs(value, "DEVICE")) true else if (keywordIs(value, "BOOT")) false else return problem(scanner, .start),
            .address6, .gateway6 => {
                const into = if (keyword == .address6) &config.address6 else &config.gateway6;
                if (scanner.len >= into.text.len) return problem(scanner, .address);
                copyText(&into.text, scanner);
                into.line = scanner.token_line;
                into.column = scanner.token_column;
            },
            .prefix6 => {
                if (scanner.kind != .number or scanner.number < 1 or scanner.number > 128) return problem(scanner, .number);
                config.prefix6 = number;
            },
            .configure => {
                if (keywordIs(value, "DHCP")) {
                    config.dhcp = true;
                } else if (keywordIs(value, "FIXED")) {
                    config.dhcp = false;
                } else return problem(scanner, .configure);
            },
            .address, .netmask, .gateway, .nameserver => {
                // A name server with a colon in it is IPv6.
                const colon = for (value) |char| {
                    if (char == ':') break true;
                } else false;
                if (keyword == .nameserver and colon) {
                    if (scanner.len >= bsd.INET6_ADDRSTRLEN or config.nameserver6_count == config.nameservers6.len) return problem(scanner, .address);
                    const into = &config.nameservers6[config.nameserver6_count];
                    copyText(&into.text, scanner);
                    into.line = scanner.token_line;
                    into.column = scanner.token_column;
                    config.nameserver6_count += 1;
                    continue;
                }
                const address = parseAddress(value) orelse return problem(scanner, .address);
                switch (keyword) {
                    .address => config.address = address,
                    .netmask => config.netmask = address,
                    .gateway => config.gateway = address,
                    else => if (config.nameserver_count < config.nameservers.len) {
                        config.nameservers[config.nameserver_count] = address;
                        config.nameserver_count += 1;
                    },
                }
            },
            .unit, .mtu, .read_requests, .write_requests, .tcp_send_space, .tcp_recv_space, .serial_unit, .baud => {
                if (scanner.kind != .number or scanner.number < 0) return problem(scanner, .number);
                switch (keyword) {
                    .unit => config.unit = number,
                    .serial_unit => config.serial_unit = number,
                    .baud => config.baud = number,
                    .mtu => config.mtu = number,
                    .read_requests => config.reads = number,
                    .write_requests => config.writes = number,
                    .tcp_send_space => config.tcp_send_space = number,
                    else => config.tcp_recv_space = number,
                }
            },
        }
    }
    if (config.device[0] == 0) return .{ .kind = .missing, .token = tokenOf("Device") };
    if (!config.dhcp and config.address == 0) return .{ .kind = .missing, .token = tokenOf("Address") };
    if (config.ipv6 == bsd.IFIPV6_FIXED and !config.address6.given()) return .{ .kind = .missing, .token = tokenOf("Address6") };
    return .{};
}

/// The bands `Band` names (S2BANDF_*): `2.4`, `5` and `6`, each with
/// `GHz` after it or not, one or several with a comma between, or `ALL` -
/// 0, any band. Null for anything else.
pub fn parseBands(text: []const u8) ?u32 {
    if (keywordIs(text, "ALL")) return 0;
    var bands: u32 = 0;
    var start: usize = 0;
    for (0..text.len + 1) |at| {
        if (at < text.len and text[at] != ',') continue;
        const item = text[start..at];
        if (keywordIs(item, "2.4") or keywordIs(item, "2.4GHZ")) {
            bands |= wireless.S2BANDF_2GHZ;
        } else if (keywordIs(item, "5") or keywordIs(item, "5GHZ")) {
            bands |= wireless.S2BANDF_5GHZ;
        } else if (keywordIs(item, "6") or keywordIs(item, "6GHZ")) {
            bands |= wireless.S2BANDF_6GHZ;
        } else return null;
        start = at + 1;
    }
    return bands;
}

fn keywordIs(value: []const u8, want: []const u8) bool {
    if (value.len != want.len) return false;
    for (value, want) |got, expected| {
        if (upper(got) != expected) return false;
    }
    return true;
}

fn tokenOf(comptime text: []const u8) [sdk.dos.keywords.max_token:0]u8 {
    var token: [sdk.dos.keywords.max_token:0]u8 = @splat(0);
    @memcpy(token[0..text.len], text);
    return token;
}

// --- tests (host) ------------------------------------------------------------------

const std = @import("std");
const testing = std.testing;

fn readText(text: []const u8, config: *Config) Problem {
    var scanner = Scanner.ofText(text);
    return read(&scanner, config);
}

test "a file with every keyword" {
    var config: Config = .{};
    const found = readText(
        \\/* the board's wired network */
        \\Device = "networks/w5500.device"; Unit = 1
        \\configure = fixed
        \\Address = 192.168.1.20
        \\NetMask = 255.255.255.0
        \\Gateway = 192.168.1.1
        \\NameServer = 192.168.1.1
        \\NameServer = 9.9.9.9
        \\Domain = home.lan
        \\MTU = 1400
        \\ReadRequests = 8
        \\WriteRequests = 0x4
        \\TCPSendSpace = 16384
        \\TCPRecvSpace = 16384
    , &config);
    try testing.expectEqual(.none, found.kind);
    try testing.expectEqualStrings("networks/w5500.device", std.mem.sliceTo(&config.device, 0));
    try testing.expectEqual(@as(u32, 1), config.unit);
    try testing.expect(!config.dhcp);
    try testing.expectEqual(parseAddress("192.168.1.20").?, config.address);
    try testing.expectEqual(@as(usize, 2), config.nameserver_count);
    try testing.expectEqualStrings("home.lan", std.mem.sliceTo(&config.domain, 0));
    try testing.expectEqual(@as(u32, 4), config.writes);
    try testing.expectEqual(@as(u32, 16384), config.tcp_recv_space);
}

test "the IPv6 keywords" {
    var config: Config = .{};
    try testing.expectEqual(.none, readText(
        \\Device = x.device
        \\Configure = DHCP
        \\IPv6 = fixed
        \\InterfaceID = EUI64
        \\Address6 = 2001:db8::20
        \\Prefix6 = 48
        \\Gateway6 = fe80::1
    , &config).kind);
    try testing.expectEqual(bsd.IFIPV6_FIXED, config.ipv6);
    try testing.expectEqual(bsd.IFID_EUI64, config.interface_id);
    try testing.expectEqualStrings("2001:db8::20", std.mem.sliceTo(&config.address6.text, 0));
    try testing.expectEqual(@as(u32, 5), config.address6.line);
    try testing.expectEqual(@as(u32, 48), config.prefix6);
    try testing.expectEqualStrings("fe80::1", std.mem.sliceTo(&config.gateway6.text, 0));
    config = .{};
    try testing.expectEqual(.none, readText("Device = x\nConfigure = DHCP\nNameServer = 9.9.9.9\nNameServer = 2620:fe::fe\n", &config).kind);
    try testing.expectEqual(@as(usize, 1), config.nameserver_count);
    try testing.expectEqual(@as(usize, 1), config.nameserver6_count);
    try testing.expectEqualStrings("2620:fe::fe", std.mem.sliceTo(&config.nameservers6[0].text, 0));
    config = .{};
    try testing.expectEqual(.none, readText("Device = x\nConfigure = DHCP\n", &config).kind);
    try testing.expectEqual(bsd.IFIPV6_AUTO, config.ipv6);
    try testing.expectEqual(bsd.IFID_STABLE, config.interface_id);
    config = .{};
    try testing.expectEqual(.ipv6, readText("Device = x\nConfigure = DHCP\nIPv6 = sometimes\n", &config).kind);
    config = .{};
    try testing.expectEqual(.interface_id, readText("Device = x\nConfigure = DHCP\nInterfaceID = random\n", &config).kind);
    config = .{};
    const missing = readText("Device = x\nConfigure = DHCP\nIPv6 = FIXED\n", &config);
    try testing.expectEqual(.missing, missing.kind);
    try testing.expectEqualStrings("Address6", std.mem.sliceTo(&missing.token, 0));
    config = .{};
    try testing.expectEqual(.number, readText("Device = x\nConfigure = DHCP\nPrefix6 = 129\n", &config).kind);
    config = .{};
    try testing.expectEqual(.none, readText("Device = x\nConfigure = DHCP\nPrivacyAddresses = yes\n", &config).kind);
    try testing.expect(config.privacy_addresses);
    config = .{};
    try testing.expectEqual(.none, readText("Device = x\nConfigure = DHCP\n", &config).kind);
    try testing.expect(!config.privacy_addresses);
    config = .{};
    try testing.expectEqual(.yes_no, readText("Device = x\nConfigure = DHCP\nPrivacyAddresses = maybe\n", &config).kind);
}

test "a SLIP line's keywords" {
    var config: Config = .{};
    try testing.expectEqual(.none, readText(
        \\Device = networks/slip.device
        \\Address = 192.168.7.2
        \\SerialDevice = usbserial.device
        \\SerialUnit = 0
        \\Baud = 57600
    , &config).kind);
    try testing.expectEqualStrings("usbserial.device", std.mem.sliceTo(&config.serial_device, 0));
    try testing.expectEqual(@as(?u32, 0), config.serial_unit);
    try testing.expectEqual(@as(u32, 57600), config.baud);
    config = .{};
    try testing.expectEqual(.none, readText("Device = x\nConfigure = DHCP\n", &config).kind);
    try testing.expectEqual(@as(?u32, null), config.serial_unit);
    config = .{};
    try testing.expectEqual(.number, readText("Device = x\nConfigure = DHCP\nBaud = fast\n", &config).kind);
}

test "who brings it up" {
    var config: Config = .{};
    try testing.expectEqual(.none, readText("Device = usb/ecm.device\nConfigure = DHCP\nStart = device\n", &config).kind);
    try testing.expect(config.by_device);
    config = .{};
    try testing.expectEqual(.none, readText("Device = x\nConfigure = DHCP\nStart = BOOT\n", &config).kind);
    try testing.expect(!config.by_device);
    config = .{};
    try testing.expectEqual(.none, readText("Device = x\nConfigure = DHCP\n", &config).kind);
    try testing.expect(!config.by_device);
    config = .{};
    try testing.expectEqual(.start, readText("Device = x\nConfigure = DHCP\nStart = later\n", &config).kind);
}

test "DHCP needs no address" {
    var config: Config = .{};
    try testing.expectEqual(.none, readText("Device = networks/openeth.device\nConfigure = DHCP\n", &config).kind);
    try testing.expect(config.dhcp);
}

test "what is wrong is said, with its place" {
    var config: Config = .{};
    const misspelt = readText("Device = x.device\nAdress = 10.0.0.1\n", &config);
    try testing.expectEqual(.unknown, misspelt.kind);
    try testing.expectEqualStrings("Adress", std.mem.sliceTo(&misspelt.token, 0));
    try testing.expectEqual(@as(u32, 2), misspelt.line);
    try testing.expectEqual(@as(u32, 1), misspelt.column);
    config = .{};
    try testing.expectEqual(.address, readText("Device = x\nAddress = 10.0.0\n", &config).kind);
    config = .{};
    try testing.expectEqual(.number, readText("Device = x\nUnit = one\n", &config).kind);
    config = .{};
    try testing.expectEqual(.equal, readText("Device x\n", &config).kind);
    config = .{};
    try testing.expectEqual(.configure, readText("Device = x\nConfigure = maybe\n", &config).kind);
    config = .{};
    const missing = readText("Device = x\n", &config);
    try testing.expectEqual(.missing, missing.kind);
    try testing.expectEqualStrings("Address", std.mem.sliceTo(&missing.token, 0));
}

test "the bands a Wi-Fi network is joined on" {
    var config: Config = .{};
    try testing.expectEqual(.none, readText("Device = x.device\nConfigure = DHCP\nNetwork = \"Home\"\nBand = 5\n", &config).kind);
    try testing.expectEqual(wireless.S2BANDF_5GHZ, config.bands);
    config = .{};
    try testing.expectEqual(.none, readText("Device = x.device\nConfigure = DHCP\nBand = 2.4GHz\n", &config).kind);
    try testing.expectEqual(wireless.S2BANDF_2GHZ, config.bands);
    try testing.expectEqual(wireless.S2BANDF_2GHZ | wireless.S2BANDF_5GHZ, parseBands("2.4,5").?);
    try testing.expectEqual(wireless.S2BANDF_5GHZ | wireless.S2BANDF_6GHZ, parseBands("5,6GHz").?);
    try testing.expectEqual(wireless.S2BANDF_6GHZ, parseBands("6").?);
    try testing.expectEqual(@as(?u32, 0), parseBands("all"));
    for ([_][]const u8{ "", "7", "2.4,", ",5", "2,4", "5 GHz", "6,60" }) |bad| {
        try testing.expectEqual(@as(?u32, null), parseBands(bad));
    }
    config = .{};
    const wrong = readText("Device = x.device\nConfigure = DHCP\nBand = 7\n", &config);
    try testing.expectEqual(.band, wrong.kind);
    try testing.expectEqual(@as(u32, 3), wrong.line);
}

test "addresses as text" {
    try testing.expectEqual(bsd.htonl(0x0A00_020F), parseAddress("10.0.2.15").?);
    for ([_][]const u8{ "10.0.2", "10.0.2.256", "1..2.3", "a.b.c.d", "1.2.3.4.5", "" }) |bad| {
        try testing.expectEqual(@as(?u32, null), parseAddress(bad));
    }
}
