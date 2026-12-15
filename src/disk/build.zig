// SPDX-License-Identifier: MIT
//! The disk's own programs as a Zig package: the commands in C:, the test
//! programs in C:test, the libraries, devices and handlers loaded from
//! LIBS:, DEVS: and HANDLERS:, the classes in SYS:classes, and the scripts
//! in S:. Every one of them is
//! built against the SDK package alone.
//!
//! What it builds is listed here (`programs`, `files`), and each is handed
//! out under its place on the disk - `c/list`, `devs/sdcard.device`,
//! `s/startup-sequence` - as a named lazy path, so the system's build can
//! put them on its disk image without knowing how they are made. Built on
//! its own, the load files land in `zig-out/bin`.

const std = @import("std");
const poweros_sdk = @import("poweros_sdk");

/// What the disk's programs and files are sorted into, by what they are
/// for. A board names the sets its disk holds (`src/boards/<board>/
/// disk.zig`, or `-Dsets=` for one build), and what is in none of them is
/// left off that board's disk: a flash has room for what the board is
/// meant to do, not for everything there is.
///
/// A set is a choice, and is apart from what a chip can run at all
/// (`builtFor`): a driver of hardware a chip lacks is on no disk of that
/// chip's, whatever its board names.
///
/// - `base`: what a shell needs - C:, S:, locale.library, the keymaps.
///   The ROM's fonts draw it.
/// - `fonts`: FONTS: - the families scripts/fetch-fonts.sh fetched, as
///   the system's own files; the outlines of the scripts beyond Latin's
///   and the emoji only on the 64-bit disks, and LOCALE:Emoji with them.
/// - `languages`: what the system speaks besides English - LOCALE:'s
///   languages, countries and catalogs. Without it the system speaks
///   English and writes the United States' formats.
/// - `gui`: the desktop - anvil.library, the classes, the datatypes of
///   pictures and text, the programs with windows.
/// - `net`: bsdsocket.library and what speaks over it, the network
///   drivers, C:net.
/// - `wifi`: the radios' drivers and what joins a network with them.
/// - `bluetooth`: bluetooth.library, the controllers' drivers and their
///   firmware, and what finds and pairs devices.
/// - `media`: sound and film - the codecs, Player, Movie.
/// - `storage`: cards, sticks and SSDs - the partition table, the file
///   systems beside the flash's own, HDToolBox, the install.
/// - `usb`: usb.library, the host controllers and the class drivers, and
///   hid.library, which a keyboard's and a mouse's drivers share.
/// - `3d`: facet.library, its drivers and what draws with it.
/// - `modbus`: modbus.library and the RS-485 line.
/// - `commodities`: commodities.library and SYS:Commodities.
/// - `svg`: svg.datatype, SVG files as pictures - built for every chip,
///   on the disks of the boards that name it, and on the others' cards -,
///   and numeral.library with it, which it writes and reads numbers with
///   (as `3d` has it for obj.datatype).
/// - `dev`: what somebody working on the system wants there - Git.
/// - `tests`: C:test and SYS:Tests, and the example library and gadget
///   they open.
pub const Set = enum { base, fonts, languages, gui, net, wifi, bluetooth, media, storage, usb, @"3d", modbus, commodities, svg, dev, tests };

/// Some of the sets.
pub const Sets = std.EnumSet(Set);

/// The sets `text` names, separated by commas - `base,gui,net` - or all
/// of them for `all`; null when a name in it is no set's.
pub fn parseSets(text: []const u8) ?Sets {
    if (std.mem.eql(u8, text, "all")) return Sets.initFull();
    var sets = Sets.initEmpty();
    var names = std.mem.tokenizeAny(u8, text, ", ");
    while (names.next()) |name| sets.insert(std.meta.stringToEnum(Set, name) orelse return null);
    return sets;
}

/// Something built for the disk: its place there, its root source file,
/// the name its load file is known by, the inner modules it is built
/// with (`inner_modules`, and `unicode_tables`, unicode.library's tables
/// the system's build hands over), and the catalog descriptor its strings are made
/// from - imported as `strings`, or as `strings_as` names it, its catalog
/// named after its place unless `catalog` names it (`sys/` for the
/// system's own modules). A module the disk's host tests take in beside
/// anvil.library, whose strings they import as `strings`, imports its
/// own under a name of its own. The kernels it runs on the AMD graphics
/// block's compute engine, from the source `gpu_code` names, built into a
/// code object it embeds as `gpu_code` (`poweros_sdk.addGPUCode`). And the
/// set it is in (`Set`), which a board's disk has or has not, and the
/// sets it comes with besides (`with`): a library that modules of other
/// sets open is on every disk that holds one of them. No two
/// programs have one name: the load file is installed under it.
pub const Program = struct { disk: []const u8, source: []const u8, name: []const u8, set: Set = .base, with: []const Set = &.{}, imports: []const []const u8 = &.{}, strings: ?[]const u8 = null, strings_as: []const u8 = "strings", catalog: ?[]const u8 = null, gpu_code: ?[]const u8 = null };

/// A translation of a program's strings: its place on the disk, in
/// LOCALE:Catalogs/<language>/, the descriptor and the translation it is
/// made from, and the catalog's name. One that is `wide` goes on the
/// 64-bit machines' disks only: its language is written in a font only
/// they have, or its program is only there.
pub const Catalog = struct { disk: []const u8, descriptor: []const u8, translation: []const u8, name: []const u8, wide: bool = false };

/// A language the system is translated into: its name - its file in
/// LOCALE:Languages and its drawer of LOCALE:Catalogs - and whether it
/// is `wide`, written in a script only the fonts of the 64-bit machines'
/// disks have (Devanagari, kana, Hangul, Han): its catalogs are on those
/// disks alone (`wide_only_files` names its language's and countries'
/// files). Latin, Greek and Cyrillic are in every disk's fonts.
pub const Language = struct { name: []const u8, wide: bool = false };

/// Every language there are translations into.
pub const languages = [_]Language{
    .{ .name = "deutsch" },             .{ .name = "francais" },              .{ .name = "espanol" },                .{ .name = "italiano" },
    .{ .name = "portugues" },           .{ .name = "romana" },                .{ .name = "malti" },                  .{ .name = "nederlands" },
    .{ .name = "dansk" },               .{ .name = "svenska" },               .{ .name = "norsk" },                  .{ .name = "islenska" },
    .{ .name = "suomi" },               .{ .name = "eesti" },                 .{ .name = "polski" },                 .{ .name = "cestina" },
    .{ .name = "slovencina" },          .{ .name = "slovenscina" },           .{ .name = "hrvatski" },               .{ .name = "magyar" },
    .{ .name = "latviesu" },            .{ .name = "lietuviu" },              .{ .name = "turkce" },                 .{ .name = "gaeilge" },
    .{ .name = "ellinika" },            .{ .name = "bulgarski" },             .{ .name = "russkij" },                .{ .name = "ukrainska" },
    .{ .name = "hindi", .wide = true }, .{ .name = "nihongo", .wide = true }, .{ .name = "hangugeo", .wide = true }, .{ .name = "zhongwen", .wide = true },
};

/// Whether the language `name` is one of the wide ones.
pub fn wideLanguage(name: []const u8) bool {
    for (languages) |language| {
        if (std.mem.eql(u8, language.name, name)) return language.wide;
    }
    return false;
}

/// What is translated: the descriptor, the drawer its translations are
/// in - `<language>.ct` each - and the catalog's name under a language's
/// drawer. It has a translation into every language unless `only` names
/// the ones it has, or `except` those it has not. One that is `wide` is
/// a program's that is on the 64-bit machines' disks alone, and so are
/// its catalogs.
pub const Translated = struct {
    descriptor: []const u8,
    translations: []const u8,
    name: []const u8,
    only: ?[]const []const u8 = null,
    except: []const []const u8 = &.{},
    wide: bool = false,

    /// Whether it has a translation into `language`.
    pub fn has(strings: Translated, language: []const u8) bool {
        for (strings.except) |name| {
            if (std.mem.eql(u8, name, language)) return false;
        }
        const named = strings.only orelse return true;
        for (named) |name| {
            if (std.mem.eql(u8, name, language)) return true;
        }
        return false;
    }
};

/// The languages written in scripts the emoji's names were not put
/// into yet, and the ones C:test/Locale's strings were.
const not_emoji = [_][]const u8{ "hindi", "nihongo", "hangugeo", "zhongwen" };
const locale_test_languages = [_][]const u8{ "deutsch", "hindi", "nihongo", "hangugeo", "zhongwen" };

/// The programs' and libraries' strings that are translated.
pub const translated_strings = [_]Translated{
    .{ .descriptor = "c/test/locale/locale.cd", .translations = "c/test/locale/catalogs", .name = "c/test/locale.catalog", .only = &locale_test_languages },
    .{ .descriptor = "programs/notepad/notepad.cd", .translations = "programs/notepad/catalogs", .name = "programs/Notepad.catalog" },
    .{ .descriptor = "programs/sheet/sheet.cd", .translations = "programs/sheet/catalogs", .name = "programs/Sheet.catalog" },
    .{ .descriptor = "programs/player/player.cd", .translations = "programs/player/catalogs", .name = "programs/Player.catalog" },
    .{ .descriptor = "programs/movie/movie.cd", .translations = "programs/movie/catalogs", .name = "programs/Movie.catalog" },
    .{ .descriptor = "programs/paint/paint.cd", .translations = "programs/paint/catalogs", .name = "programs/Paint.catalog" },
    .{ .descriptor = "programs/weather/weather.cd", .translations = "programs/weather/catalogs", .name = "programs/Weather.catalog" },
    .{ .descriptor = "programs/recorder/recorder.cd", .translations = "programs/recorder/catalogs", .name = "programs/Recorder.catalog", .wide = true },
    .{ .descriptor = "system/clock/clock.cd", .translations = "system/clock/catalogs", .name = "System/Clock.catalog" },
    .{ .descriptor = "system/bluetooth/bluetooth.cd", .translations = "system/bluetooth/catalogs", .name = "System/Bluetooth.catalog" },
    .{ .descriptor = "system/acpi/acpi.cd", .translations = "system/acpi/catalogs", .name = "System/ACPI.catalog", .wide = true },
    .{ .descriptor = "system/dashboard/dashboard.cd", .translations = "system/dashboard/catalogs", .name = "System/Dashboard.catalog" },
    .{ .descriptor = "system/displays/displays.cd", .translations = "system/displays/catalogs", .name = "System/Displays.catalog" },
    .{ .descriptor = "commodities/emoji/emoji.cd", .translations = "commodities/emoji/catalogs", .name = "Commodities/Emoji.catalog", .except = &not_emoji },
    .{ .descriptor = "libs/anvil/anvil.cd", .translations = "libs/anvil/catalogs", .name = "sys/anvil.catalog" },
    .{ .descriptor = "libs/http/http.cd", .translations = "libs/http/catalogs", .name = "sys/http.catalog" },
    .{ .descriptor = "libs/regexp/regexp.cd", .translations = "libs/regexp/catalogs", .name = "sys/regexp.catalog" },
    .{ .descriptor = "installer/installer.cd", .translations = "installer/catalogs", .name = "Installer.catalog", .wide = true },
};

/// The catalogs `translated` comes to: one for each of its languages.
pub fn catalogsOf(comptime all: []const Translated) []const Catalog {
    @setEvalBranchQuota(100_000);
    comptime var made: []const Catalog = &.{};
    inline for (languages) |language| {
        inline for (all) |one| {
            if (comptime !one.has(language.name)) continue;
            made = made ++ [_]Catalog{.{
                .disk = "locale/Catalogs/" ++ language.name ++ "/" ++ one.name,
                .descriptor = one.descriptor,
                .translation = one.translations ++ "/" ++ language.name ++ ".ct",
                .name = one.name,
                .wide = language.wide or one.wide,
            }};
        }
    }
    return made;
}

/// The programs' translations.
pub const catalogs = catalogsOf(&translated_strings);

/// Code compiled into each program that imports it, by name, rather than
/// loaded: a library's inner part that its test programs build in as well.
/// The rasterizer core is facet.library's, and is called per triangle and
/// per tile - too often to go through a jump table. vector.library's
/// drawing is the library itself, kept apart so that it is tested on the
/// host and used by host tools as it is; css.library's reading and
/// styling likewise. The SMB client is
/// the protocol and the share files, which smb-handler, C:net/MountShare
/// and SYS:System/Shares each need all or part of. The interface files
/// are changed in place by SYS:System/Network and SYS:System/WiFi. The
/// JPEG decoder is
/// jpeg.datatype's, and mjpeg.vcodec's for Motion JPEG. The
/// film's sound is the process Movie and videocodec.datatype both play one
/// with. The
/// H.264 decoder is h264.vcodec's, the VP8 decoder vp8.vcodec's - and
/// webp.datatype's and webpanim.datatype's, a lossy WebP's - the VP9
/// decoder vp9.vcodec's, the AV1 decoder av1.vcodec's and the H.265
/// decoder hevc.vcodec's, kept apart from the system so that they are
/// tested on the host as they are. The readers of H.264's and H.265's
/// parameter sets and of VP9's and AV1's headers are videoparse.library's,
/// chip.vcodec's for the colours a stream says, and AV1's
/// media.library's for the size a track's frames are coded at. The
/// commodity frame is where the
/// settings and the broker loop of every commodity in SYS:Commodities are
/// written once. The sound sent to a Bluetooth headphone - SBC, AVDTP's
/// signalling and the media packets - and its volume over AVRCP are
/// btaudio.device's, and the sound C:test/BTAudio's, which plays to a
/// device without audio.device. numeral.library's calls are made the
/// same way by every module that writes or reads numbers with it -
/// css's, html's, json.library's, obj.datatype's, svg.datatype's -, on
/// the machine through the library a module's library opened; an inner
/// module may import one listed before it (`imports`).
const inner_modules = [_]struct { name: []const u8, source: []const u8, imports: []const []const u8 = &.{} }{
    .{ .name = "install", .source = "c/install/parts.zig" },
    .{ .name = "raster", .source = "libs/facet/driver/cpu/raster/raster.zig" },
    .{ .name = "vector", .source = "libs/vector/draw/draw.zig" },
    .{ .name = "numeral", .source = "libs/numeral/numbers.zig" },
    .{ .name = "css", .source = "libs/css/style/style.zig", .imports = &.{"numeral"} },
    .{ .name = "html", .source = "libs/html/engine/engine.zig", .imports = &.{"numeral"} },
    .{ .name = "heap", .source = "libs/heap/heap.zig" },
    .{ .name = "v3d", .source = "libs/facet/driver/v3d/v3d.zig" },
    .{ .name = "jpegdecode", .source = "classes/datatypes/jpeg/decode.zig" },
    .{ .name = "filmsound", .source = "libs/videocodec/filmsound.zig" },
    .{ .name = "timestretch", .source = "libs/videocodec/timestretch.zig" },
    .{ .name = "h264core", .source = "libs/codecs/h264/core.zig" },
    .{ .name = "vp8core", .source = "libs/codecs/vp8/core.zig" },
    .{ .name = "vp9core", .source = "libs/codecs/vp9/core.zig" },
    .{ .name = "av1core", .source = "libs/codecs/av1/core.zig" },
    .{ .name = "hevccore", .source = "libs/codecs/hevc/core.zig" },
    .{ .name = "h264sets", .source = "libs/videoparse/h264/sets.zig" },
    .{ .name = "hevcsets", .source = "libs/videoparse/hevc/sets.zig" },
    .{ .name = "vp9header", .source = "libs/videoparse/vp9/header.zig" },
    .{ .name = "av1header", .source = "libs/videoparse/av1/header.zig" },
    .{ .name = "smbclient", .source = "libs/smb/smbclient.zig" },
    .{ .name = "netinterface", .source = "libs/netinterface/netinterface.zig" },
    .{ .name = "commodity", .source = "commodities/_frame/frame.zig" },
    .{ .name = "a2dp", .source = "devs/bluetooth/btaudio/a2dp.zig" },
};

/// Something copied onto the disk as it is.
pub const File = struct { disk: []const u8, source: []const u8 };

/// What a command is for decides which directory it lives in, and the one
/// name serves for both the source tree and the disk: `c` is what the
/// system is used with, `c/test` the programs that exercise a device or a
/// library and print what happened, `c/net` the network's tools.
const commands = [_][]const u8{
    "type",          "dir",         "delete",      "makedir",       "rename",
    "avail",         "assign",      "version",     "addbuffers",    "which",
    "list",          "format",      "protect",     "changetaskpri", "wait",
    "info",          "platform",    "copy",        "rdb",           "i2c",
    "backlight",     "rtg",         "showinfo",    "setmap",        "mount",
    "showconfig",    "date",        "setdate",     "setprefs",      "fixfonts",
    "adddatatypes",  "listfonts",   "log",         "requestfile",   "requestchoice",
    "requestdevice", "diskchange",  "modbus",      "more",          "relabel",
    "loadanvil",     "iconx",       "usb",         "usbinfo",       "battery",
    "setclock",      "top",         "play",        "screendump",    "memdebug",
    "makelink",      "posfs",       "binddrivers", "pciinfo",       "record",
    "audio",         "temperature", "hash",        "break",         "status",
    "cpuclock",      "install",     "update",      "reboot",        "shutdown",
    "bluetooth",     "acpi",        "pubscreen",   "search",        "convert",
    "sql",
};
const tests = [_][]const u8{
    "hello",       "echoargs",    "gfx",         "anim",         "intuition",
    "console",     "keyboard",    "touch",       "input",        "lines",
    "nyan",        "plasma",      "audiotest",   "fonts",        "screens",
    "layout",      "classes",     "gadgets",     "listview",     "diskfont",
    "colorwheel",  "tapedeck",    "pointer",     "crypto",       "bsdsocktest",
    "asl",         "settings",    "iff",         "datatypes",    "shapes",
    "styles",      "motion",      "widgets",     "modbusserver", "cores",
    "scroll",      "listbrowser", "notify",      "icon",         "launch",
    "drag",        "tap",         "app",         "open",         "engine",
    "jpeg",        "keysource",   "usbdevice",   "scsi",         "sound",
    "memowner",    "records",     "exall",       "disktest",     "filetest",
    "speed2d",     "windraw",     "semtest",     "membench",     "glyphs",
    "ribbon",      "taskbench",   "videodec",    "audiodec",     "film",
    "commodities", "filmdt",      "watchdog",    "dttime",       "names",
    "axes",        "bands",       "vchiq",       "expunge",      "dtwrite",
    "btecho",      "btgatt",      "bthiddevice", "idle",         "powerbutton",
    "alarm",       "inspector",   "htmltime",    "htmlview",     "except",
    "regexp",      "numeral",     "remux",       "aacenc",       "videnc",
    "videoenc",    "capture",     "liveenc",     "avsync",       "sqltest",
};
/// C:dbg: the tools that look into the running system - its tasks, where
/// one stands, and the end of one that is stuck.
const dbg_tools = [_][]const u8{ "tasks", "where", "kill" };
const net_tools = [_][]const u8{ "net", "udp", "tcp", "addnetinterface", "remnetinterface", "resolve", "netstatus", "online", "offline", "ping", "timesync", "httpget", "packetcapture", "shellserver", "wireless", "hostname", "ssh", "scp", "filter", "git" };

/// Programs with windows, in SYS:Programs and - the system's own tools -
/// SYS:System, the commodities in SYS:Commodities, and the dock: started
/// by their full name or from a shell there, not on the command path.
const window_programs = [_]Program{
    .{ .disk = "programs/FontView", .source = "programs/fontview/fontview.zig", .name = "fontview", .set = .gui },
    .{ .disk = "programs/MultiView", .source = "programs/multiview/multiview.zig", .name = "multiview", .set = .gui },
    // Its load file is named apart from C:Battery's, as System/Update's
    // is from C:Update's.
    .{ .disk = "programs/Battery", .source = "programs/battery/battery.zig", .name = "batterymonitor", .set = .gui },
    .{ .disk = "programs/Prefs", .source = "programs/prefs/prefs.zig", .name = "prefs", .set = .gui },
    .{ .disk = "programs/Notepad", .source = "programs/notepad/notepad.zig", .name = "notepad", .set = .gui, .strings = "programs/notepad/notepad.cd" },
    .{ .disk = "programs/Sheet", .source = "programs/sheet/sheet.zig", .name = "sheet", .set = .gui, .strings = "programs/sheet/sheet.cd" },
    .{ .disk = "programs/Paint/Paint", .source = "programs/paint/paint.zig", .name = "paint", .set = .gui, .strings = "programs/paint/paint.cd", .catalog = "programs/Paint.catalog" },
    .{ .disk = "programs/Paint/Libs/paintio.library", .source = "libs/paintio/paintio.zig", .name = "paintio.library", .set = .gui },
    .{ .disk = "programs/Paint/Libs/paintfx.library", .source = "libs/paintfx/paintfx.zig", .name = "paintfx.library", .set = .gui },
    .{ .disk = "programs/Terminal", .source = "programs/terminal/terminal.zig", .name = "terminal", .set = .gui },
    .{ .disk = "programs/Weather", .source = "programs/weather/weather.zig", .name = "weather", .set = .gui, .strings = "programs/weather/weather.cd", .catalog = "programs/Weather.catalog" },
    .{ .disk = "programs/Player", .source = "programs/player/player.zig", .name = "player", .set = .media, .strings = "programs/player/player.cd" },
    .{ .disk = "programs/Movie", .source = "programs/movie/movie.zig", .name = "movie", .set = .media, .imports = &.{"filmsound"}, .strings = "programs/movie/movie.cd" },
    .{ .disk = "programs/Recorder", .source = "programs/recorder/recorder.zig", .name = "recorder", .set = .media, .imports = &.{"commodity"}, .strings = "programs/recorder/recorder.cd" },
    .{ .disk = "programs/Volume", .source = "programs/volume/volume.zig", .name = "volume", .set = .media },
    .{ .disk = "programs/Boing", .source = "programs/boing/boing.zig", .name = "boing", .set = .@"3d" },
    .{ .disk = "programs/Cobra", .source = "programs/cobra/cobra.zig", .name = "cobra", .set = .@"3d" },
    // The dock, one program in either place (`builtFor`).
    .{ .disk = "programs/Dock", .source = "programs/dock/dock.zig", .name = "dock", .set = .gui },
    .{ .disk = "WBStartup/Dock", .source = "programs/dock/dock.zig", .name = "dock", .set = .gui },
    .{ .disk = "System/Shell", .source = "system/shell/shell.zig", .name = "shell", .set = .gui },
    .{ .disk = "System/HDToolBox", .source = "system/hdtoolbox/hdtoolbox.zig", .name = "hdtoolbox", .set = .storage },
    .{ .disk = "System/CPULoad", .source = "system/cpuload/cpuload.zig", .name = "cpuload", .set = .gui },
    .{ .disk = "System/NetLoad", .source = "system/netload/netload.zig", .name = "netload", .set = .net },
    .{ .disk = "System/MemMap", .source = "system/memmap/memmap.zig", .name = "memmap", .set = .gui },
    .{ .disk = "System/Clock", .source = "system/clock/clock.zig", .name = "clock", .set = .gui, .strings = "system/clock/clock.cd" },
    .{ .disk = "System/Shares", .source = "system/shares/shares.zig", .name = "shares", .set = .net, .imports = &.{"smbclient"} },
    .{ .disk = "System/WiFi", .source = "system/wifi/wifi.zig", .name = "wifi", .set = .wifi, .imports = &.{"netinterface"} },
    .{ .disk = "System/Bluetooth", .source = "system/bluetooth/bluetooth.zig", .name = "sysbluetooth", .set = .bluetooth, .strings = "system/bluetooth/bluetooth.cd" },
    .{ .disk = "System/Network", .source = "system/network/network.zig", .name = "network", .set = .net, .imports = &.{"netinterface"} },
    .{ .disk = "System/Update", .source = "system/update/update.zig", .name = "sysupdate", .set = .storage },
    .{ .disk = "Installer", .source = "installer/installer.zig", .name = "installer", .set = .storage, .imports = &.{"install"}, .strings = "installer/installer.cd" },
    .{ .disk = "System/SystemScan", .source = "system/systemscan/systemscan.zig", .name = "systemscan", .set = .gui },
    .{ .disk = "System/ACPI", .source = "system/acpi/acpi.zig", .name = "sysacpi", .set = .gui, .strings = "system/acpi/acpi.cd" },
    .{ .disk = "System/Dashboard", .source = "system/dashboard/dashboard.zig", .name = "dashboard", .set = .gui, .strings = "system/dashboard/dashboard.cd" },
    .{ .disk = "System/Displays", .source = "system/displays/displays.zig", .name = "displays", .set = .gui, .strings = "system/displays/displays.cd" },
    .{ .disk = "Commodities/Exchange", .source = "commodities/exchange/exchange.zig", .name = "exchange", .set = .commodities },
    .{ .disk = "Commodities/NoCapsLock", .source = "commodities/nocapslock/nocapslock.zig", .name = "nocapslock", .set = .commodities, .imports = &.{"commodity"} },
    .{ .disk = "Commodities/NumericPad", .source = "commodities/numericpad/numericpad.zig", .name = "numericpad", .set = .commodities, .imports = &.{"commodity"} },
    .{ .disk = "Commodities/MouseBlanker", .source = "commodities/mouseblanker/mouseblanker.zig", .name = "mouseblanker", .set = .commodities, .imports = &.{"commodity"} },
    .{ .disk = "Commodities/AutoPoint", .source = "commodities/autopoint/autopoint.zig", .name = "autopoint", .set = .commodities, .imports = &.{"commodity"} },
    .{ .disk = "Commodities/ClickToFront", .source = "commodities/clicktofront/clicktofront.zig", .name = "clicktofront", .set = .commodities, .imports = &.{"commodity"} },
    .{ .disk = "Commodities/Blanker", .source = "commodities/blanker/blanker.zig", .name = "blanker", .set = .commodities, .imports = &.{"commodity"} },
    .{ .disk = "Commodities/Emoji", .source = "commodities/emoji/emoji.zig", .name = "emoji", .set = .commodities, .imports = &.{"commodity"}, .strings = "commodities/emoji/emoji.cd" },
    .{ .disk = "Commodities/FKey", .source = "commodities/fkey/fkey.zig", .name = "fkey", .set = .commodities, .imports = &.{"commodity"} },
    .{ .disk = "Commodities/MediaKeys", .source = "commodities/mediakeys/mediakeys.zig", .name = "mediakeys", .set = .commodities, .imports = &.{"commodity"} },
};

/// Commands built with an inner module.
const inner_commands = [_]Program{
    .{ .disk = "c/net/mountshare", .source = "c/net/mountshare/mountshare.zig", .name = "mountshare", .set = .net, .imports = &.{"smbclient"} },
};

/// Test programs built with an inner module or code of their own for the
/// graphics block's compute engine.
/// A program in C: its place on the disk, its sources, the name of its
/// load file and its set. Built for the 64-bit machines alone
/// (`poweros_sdk.hasC`), where libc.library is.
pub const CProgram = struct { disk: []const u8, sources: []const []const u8, name: []const u8, set: Set = .tests };

/// The programs in C: the tests of libc.library, which are the first C
/// in the tree.
pub const c_programs = [_]CProgram{
    .{ .disk = "c/test/chello", .sources = &.{"c/test/chello/hello.c"}, .name = "chello" },
    // What the SDK's start gives a program: argv, the stack, exit and
    // atexit, setjmp, ctype, errno, malloc.
    .{ .disk = "c/test/cstart", .sources = &.{"c/test/cstart/cstart.c"}, .name = "cstart" },
    // The library's calls from C, an area each.
    .{ .disk = "c/test/cstring", .sources = &.{"c/test/cstring/cstring.c"}, .name = "cstring" },
    .{ .disk = "c/test/cstdlib", .sources = &.{"c/test/cstdlib/cstdlib.c"}, .name = "cstdlib" },
    .{ .disk = "c/test/cstdio", .sources = &.{"c/test/cstdio/cstdio.c"}, .name = "cstdio" },
    // Every kind of argument through `...` and a va_list.
    .{ .disk = "c/test/cprintf", .sources = &.{"c/test/cprintf/cprintf.c"}, .name = "cprintf" },
    // libc.library 1.1: math.h in its three forms; time.h, sys/time.h and
    // locale.h; signal.h, a way of ending in each run.
    .{ .disk = "c/test/cmath", .sources = &.{"c/test/cmath/cmath.c"}, .name = "cmath" },
    .{ .disk = "c/test/ctime", .sources = &.{"c/test/ctime/ctime.c"}, .name = "ctime" },
    .{ .disk = "c/test/csignal", .sources = &.{"c/test/csignal/csignal.c"}, .name = "csignal" },
    // POSIX's files (libc.library 1.2): descriptors, stat, directories,
    // links, record locks, and POSIX's paths - switched on by a call,
    // and by a program that defines __posix_paths.
    .{ .disk = "c/test/cposix", .sources = &.{"c/test/cposix/cposix.c"}, .name = "cposix" },
    .{ .disk = "c/test/cpaths", .sources = &.{"c/test/cpaths/cpaths.c"}, .name = "cpaths" },
    // Sockets (libc.library 1.3): the loopback interface, and a small
    // HTTP/1.0 client for a server named on its command line.
    .{ .disk = "c/test/chttp", .sources = &.{"c/test/chttp/chttp.c"}, .name = "chttp" },
    // libc.library 1.1: the scanf family, wide characters, and what 1.0
    // left out of string.h, stdio.h and stdlib.h.
    .{ .disk = "c/test/cscanf", .sources = &.{"c/test/cscanf/cscanf.c"}, .name = "cscanf" },
    .{ .disk = "c/test/cwchar", .sources = &.{"c/test/cwchar/cwchar.c"}, .name = "cwchar" },
    .{ .disk = "c/test/cextra", .sources = &.{"c/test/cextra/cextra.c"}, .name = "cextra" },
    // A program in several files; its Makefile builds the same with
    // poweros-cc (sdk/tools/cc).
    .{ .disk = "c/test/cparts", .sources = &.{ "c/test/cparts/main.c", "c/test/cparts/words.c", "c/test/cparts/numbers.c" }, .name = "cparts" },
    // libc.library 1.4: sys/resource.h and memory.h.
    .{ .disk = "c/test/cusage", .sources = &.{"c/test/cusage/cusage.c"}, .name = "cusage" },
    // What a review of libc.library 1.1 to 1.3 found, on a machine.
    .{ .disk = "c/test/creview", .sources = &.{"c/test/creview/creview.c"}, .name = "creview" },
    // sqlite.library 1.1 from C: sqlite3.h through the SDK's stubs.
    .{ .disk = "c/test/csqlite", .sources = &.{"c/test/csqlite/csqlite.c"}, .name = "csqlite" },
};

const inner_tests = [_]Program{
    .{ .disk = "c/test/gpu", .source = "c/test/gpu/gpu.zig", .name = "gpu", .set = .tests, .gpu_code = "c/test/gpu/kernels/fill.zig" },
    .{ .disk = "c/test/raster", .source = "c/test/raster/raster.zig", .name = "raster", .set = .@"3d", .imports = &.{"raster"} },
    .{ .disk = "c/test/cube", .source = "c/test/raster/cube.zig", .name = "cube", .set = .@"3d", .imports = &.{"raster"} },
    .{ .disk = "c/test/facetcube", .source = "c/test/raster/facetcube.zig", .name = "facetcube", .set = .@"3d", .imports = &.{"raster"} },
    .{ .disk = "c/test/facetwindow", .source = "c/test/raster/facetwindow.zig", .name = "facetwindow", .set = .@"3d", .imports = &.{"raster"} },
    .{ .disk = "c/test/facetmany", .source = "c/test/raster/facetmany.zig", .name = "facetmany", .set = .@"3d", .imports = &.{"raster"} },
    .{ .disk = "c/test/facetboth", .source = "c/test/raster/facetboth.zig", .name = "facetboth", .set = .@"3d" },
    .{ .disk = "c/test/facetprobe", .source = "c/test/raster/facetprobe.zig", .name = "facetprobe", .set = .@"3d" },
    .{ .disk = "c/test/v3dtest", .source = "c/test/v3d/v3dtest.zig", .name = "v3dtest", .set = .@"3d", .imports = &.{"v3d"} },
    .{ .disk = "c/test/locale", .source = "c/test/locale/locale.zig", .name = "locale", .set = .tests, .strings = "c/test/locale/locale.cd" },
    .{ .disk = "c/test/btaudio", .source = "c/test/btaudio/btaudio.zig", .name = "btaudio", .set = .tests, .imports = &.{"a2dp"} },
    .{ .disk = "c/test/unibench", .source = "c/test/unibench/unibench.zig", .name = "unibench", .set = .tests, .imports = &.{"unicode_tables"} },
};

/// Modules on the disk: built exactly as a command is. What makes one a
/// module is the ROM tag in it: ramlib finds a library's or a device's
/// after LoadSeg and hands it to InitResident, dos finds a handler's when
/// the device it serves is first used. Each goes where its kind is looked
/// for - LIBS:, DEVS:, HANDLERS: - and a class library in classes/, which
/// the startup-sequence adds to LIBS:.
const modules = [_]Program{
    .{ .disk = "libs/bsdsocket.library", .source = "libs/bsdsocket/bsdsocket.zig", .name = "bsdsocket.library", .set = .net },
    .{ .disk = "libs/crypto.library", .source = "libs/crypto/crypto.zig", .name = "crypto.library", .set = .net },
    .{ .disk = "libs/compression.library", .source = "libs/compression/compression.zig", .name = "compression.library" },
    .{ .disk = "libs/json.library", .source = "libs/json/json.zig", .name = "json.library", .set = .gui, .imports = &.{"numeral"} },
    .{ .disk = "libs/regexp.library", .source = "libs/regexp/regexp.zig", .name = "regexp.library", .set = .gui, .strings = "libs/regexp/regexp.cd", .strings_as = "regexp_strings", .catalog = "sys/regexp.catalog" },
    // With json.library on the desktop's disks, and with css.library,
    // svg.datatype and obj.datatype, which write and read their numbers
    // with it, wherever they are.
    .{ .disk = "libs/numeral.library", .source = "libs/numeral/numeral.zig", .name = "numeral.library", .set = .gui, .with = &.{ .svg, .@"3d" } },
    // The C library, for the programs and libraries in C: on the 64-bit
    // machines alone (`rv64_only`).
    .{ .disk = "libs/libc.library", .source = "libs/libc/libc.zig", .name = "libc.library", .set = .dev },
    .{ .disk = "libs/http.library", .source = "libs/http/http.zig", .name = "http.library", .set = .net, .strings = "libs/http/http.cd", .strings_as = "http_strings", .catalog = "sys/http.catalog" },
    .{ .disk = "libs/rdb.library", .source = "libs/rdb/rdb.zig", .name = "rdb.library", .set = .storage },
    .{ .disk = "libs/usb.library", .source = "libs/usb/usb.zig", .name = "usb.library", .set = .usb },
    .{ .disk = "libs/bluetooth.library", .source = "libs/bluetooth/bluetooth.zig", .name = "bluetooth.library", .set = .bluetooth },
    .{ .disk = "libs/hid.library", .source = "libs/hid/hid.zig", .name = "hid.library", .set = .usb },
    .{ .disk = "libs/pci.library", .source = "libs/pci/pci.zig", .name = "pci.library" },
    .{ .disk = "libs/facet.library", .source = "libs/facet/facet.zig", .name = "facet.library", .set = .@"3d", .imports = &.{"raster"} },
    .{ .disk = "libs/facet/v3d.fdriver", .source = "libs/facet/v3d_fdriver.zig", .name = "v3d.fdriver", .set = .@"3d", .imports = &.{ "v3d", "raster" } },
    .{ .disk = "libs/modbus.library", .source = "libs/modbus/modbus.zig", .name = "modbus.library", .set = .modbus },
    .{ .disk = "libs/audiocodec.library", .source = "libs/audiocodec/audiocodec.zig", .name = "audiocodec.library", .set = .media },
    .{ .disk = "libs/codecs/wav.acodec", .source = "libs/audiocodec/wav.zig", .name = "wav.acodec", .set = .media },
    .{ .disk = "libs/codecs/mp3.acodec", .source = "libs/audiocodec/mp3.zig", .name = "mp3.acodec", .set = .media },
    .{ .disk = "libs/codecs/flac.acodec", .source = "libs/audiocodec/flac.zig", .name = "flac.acodec", .set = .media },
    .{ .disk = "libs/codecs/vorbis.acodec", .source = "libs/audiocodec/vorbis.zig", .name = "vorbis.acodec", .set = .media },
    .{ .disk = "libs/codecs/aac.acodec", .source = "libs/audiocodec/aac.zig", .name = "aac.acodec", .set = .media },
    .{ .disk = "libs/codecs/ac3.acodec", .source = "libs/audiocodec/ac3.zig", .name = "ac3.acodec", .set = .media },
    .{ .disk = "libs/codecs/opus.acodec", .source = "libs/audiocodec/opus.zig", .name = "opus.acodec", .set = .media },
    .{ .disk = "libs/codecs/dts.acodec", .source = "libs/audiocodec/dts.zig", .name = "dts.acodec", .set = .media },
    .{ .disk = "libs/media.library", .source = "libs/media/media.zig", .name = "media.library", .set = .media, .imports = &.{"av1header"} },
    .{ .disk = "libs/videoparse.library", .source = "libs/videoparse/videoparse.zig", .name = "videoparse.library", .set = .media, .imports = &.{ "h264sets", "hevcsets", "vp9header", "av1header" } },
    .{ .disk = "libs/videoencode.library", .source = "libs/videoencode/videoencode.zig", .name = "videoencode.library", .set = .media },
    .{ .disk = "libs/codecs/mp4.container", .source = "libs/media/mp4.zig", .name = "mp4.container", .set = .media },
    .{ .disk = "libs/codecs/mkv.container", .source = "libs/media/mkv.zig", .name = "mkv.container", .set = .media },
    .{ .disk = "libs/codecs/ogg.container", .source = "libs/media/ogg.zig", .name = "ogg.container", .set = .media },
    .{ .disk = "libs/videocodec.library", .source = "libs/videocodec/videocodec.zig", .name = "videocodec.library", .set = .media },
    .{ .disk = "libs/codecs/chip.vcodec", .source = "libs/codecs/chip.zig", .name = "chip.vcodec", .set = .media, .imports = &.{ "h264sets", "hevcsets", "vp9header", "av1header" } },
    .{ .disk = "libs/codecs/mjpeg.vcodec", .source = "libs/codecs/mjpeg.zig", .name = "mjpeg.vcodec", .set = .media, .imports = &.{"jpegdecode"} },
    .{ .disk = "libs/codecs/h264.vcodec", .source = "libs/codecs/h264.zig", .name = "h264.vcodec", .set = .media, .imports = &.{"h264core"} },
    .{ .disk = "libs/codecs/vp8.vcodec", .source = "libs/codecs/vp8.zig", .name = "vp8.vcodec", .set = .media, .imports = &.{"vp8core"} },
    .{ .disk = "libs/codecs/vp9.vcodec", .source = "libs/codecs/vp9.zig", .name = "vp9.vcodec", .set = .media, .imports = &.{"vp9core"} },
    .{ .disk = "libs/codecs/av1.vcodec", .source = "libs/codecs/av1.zig", .name = "av1.vcodec", .set = .media, .imports = &.{"av1core"} },
    .{ .disk = "libs/codecs/hevc.vcodec", .source = "libs/codecs/hevc.zig", .name = "hevc.vcodec", .set = .media, .imports = &.{"hevccore"} },
    .{ .disk = "libs/filter.library", .source = "libs/filter/filter.zig", .name = "filter.library", .set = .net },
    .{ .disk = "libs/update.library", .source = "libs/update/update.zig", .name = "update.library", .set = .storage },
    .{ .disk = "libs/icon.library", .source = "libs/icon/icon.zig", .name = "icon.library", .set = .gui },
    .{ .disk = "libs/anvil.library", .source = "libs/anvil/anvil.zig", .name = "anvil.library", .set = .gui, .strings = "libs/anvil/anvil.cd", .catalog = "sys/anvil.catalog" },
    .{ .disk = "libs/tls.library", .source = "libs/tls/tls.zig", .name = "tls.library", .set = .net },
    .{ .disk = "libs/wpa.library", .source = "libs/wpa/wpa.zig", .name = "wpa.library", .set = .wifi },
    .{ .disk = "libs/diskfont.library", .source = "libs/diskfont/diskfont.zig", .name = "diskfont.library", .set = .gui },
    .{ .disk = "libs/truetype.library", .source = "libs/truetype/truetype.zig", .name = "truetype.library", .set = .gui },
    .{ .disk = "libs/truetypeshaping.library", .source = "libs/truetypeshaping/truetypeshaping.zig", .name = "truetypeshaping.library", .set = .gui },
    .{ .disk = "libs/vector.library", .source = "libs/vector/vector.zig", .name = "vector.library", .set = .gui, .imports = &.{"vector"} },
    // Beside svg.datatype, which styles through it (E26).
    .{ .disk = "libs/css.library", .source = "libs/css/css.zig", .name = "css.library", .set = .svg, .imports = &.{ "css", "heap", "numeral" } },
    .{ .disk = "libs/html.library", .source = "libs/html/html.zig", .name = "html.library", .set = .svg, .imports = &.{ "html", "heap", "numeral" } },
    .{ .disk = "libs/asl.library", .source = "libs/asl/asl.zig", .name = "asl.library", .set = .gui },
    .{ .disk = "libs/iffparse.library", .source = "libs/iffparse/iffparse.zig", .name = "iffparse.library", .set = .gui },
    .{ .disk = "libs/commodities.library", .source = "libs/commodities/commodities.zig", .name = "commodities.library", .set = .commodities },
    .{ .disk = "libs/locale.library", .source = "libs/locale/locale.zig", .name = "locale.library" },
    .{ .disk = "libs/datatypes.library", .source = "libs/datatypes/datatypes.zig", .name = "datatypes.library", .set = .gui },
    .{ .disk = "classes/gadgets/hello.gadget", .source = "classes/gadgets/hello/hello.zig", .name = "hello.gadget", .set = .tests },
    .{ .disk = "classes/gadgets/checkbox.gadget", .source = "classes/gadgets/checkbox/checkbox.zig", .name = "checkbox.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/cycle.gadget", .source = "classes/gadgets/cycle/cycle.zig", .name = "cycle.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/radiobutton.gadget", .source = "classes/gadgets/radiobutton/radiobutton.zig", .name = "radiobutton.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/string.gadget", .source = "classes/gadgets/string/string.zig", .name = "string.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/text.gadget", .source = "classes/gadgets/text/text.zig", .name = "text.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/slider.gadget", .source = "classes/gadgets/slider/slider.zig", .name = "slider.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/scroller.gadget", .source = "classes/gadgets/scroller/scroller.zig", .name = "scroller.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/listview.gadget", .source = "classes/gadgets/listview/listview.zig", .name = "listview.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/palette.gadget", .source = "classes/gadgets/palette/palette.zig", .name = "palette.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/colorwheel.gadget", .source = "classes/gadgets/colorwheel/colorwheel.zig", .name = "colorwheel.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/gradientslider.gadget", .source = "classes/gadgets/gradientslider/gradientslider.zig", .name = "gradientslider.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/tapedeck.gadget", .source = "classes/gadgets/tapedeck/tapedeck.zig", .name = "tapedeck.gadget", .set = .media },
    .{ .disk = "classes/gadgets/fuelgauge.gadget", .source = "classes/gadgets/fuelgauge/fuelgauge.zig", .name = "fuelgauge.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/integer.gadget", .source = "classes/gadgets/integer/integer.zig", .name = "integer.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/chooser.gadget", .source = "classes/gadgets/chooser/chooser.zig", .name = "chooser.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/page.gadget", .source = "classes/gadgets/page/page.zig", .name = "page.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/clicktab.gadget", .source = "classes/gadgets/clicktab/clicktab.zig", .name = "clicktab.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/getfile.gadget", .source = "classes/gadgets/getfile/getfile.zig", .name = "getfile.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/getfont.gadget", .source = "classes/gadgets/getfont/getfont.zig", .name = "getfont.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/getdevice.gadget", .source = "classes/gadgets/getdevice/getdevice.zig", .name = "getdevice.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/spinner.gadget", .source = "classes/gadgets/spinner/spinner.zig", .name = "spinner.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/meter.gadget", .source = "classes/gadgets/meter/meter.zig", .name = "meter.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/arc.gadget", .source = "classes/gadgets/arc/arc.zig", .name = "arc.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/roller.gadget", .source = "classes/gadgets/roller/roller.zig", .name = "roller.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/calendar.gadget", .source = "classes/gadgets/calendar/calendar.zig", .name = "calendar.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/canvas.gadget", .source = "classes/gadgets/canvas/canvas.zig", .name = "canvas.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/qrcode.gadget", .source = "classes/gadgets/qrcode/qrcode.zig", .name = "qrcode.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/barcode.gadget", .source = "classes/gadgets/barcode/barcode.zig", .name = "barcode.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/chart.gadget", .source = "classes/gadgets/chart/chart.zig", .name = "chart.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/keyboard.gadget", .source = "classes/gadgets/keyboard/keyboard.zig", .name = "keyboard.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/textedit.gadget", .source = "classes/gadgets/textedit/textedit.zig", .name = "textedit.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/scrollgroup.gadget", .source = "classes/gadgets/scrollgroup/scrollgroup.zig", .name = "scrollgroup.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/listbrowser.gadget", .source = "classes/gadgets/listbrowser/listbrowser.zig", .name = "listbrowser.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/toolbutton.gadget", .source = "classes/gadgets/toolbutton/toolbutton.zig", .name = "toolbutton.gadget", .set = .gui },
    .{ .disk = "classes/gadgets/ribbon.gadget", .source = "classes/gadgets/ribbon/ribbon.zig", .name = "ribbon.gadget", .set = .gui },
    // The image classes: pictures drawn to any size.
    .{ .disk = "classes/images/command.image", .source = "classes/images/command/command.zig", .name = "command.image", .set = .gui },
    .{ .disk = "classes/images/media.image", .source = "classes/images/media/media.zig", .name = "media.image", .set = .media },
    // The dock's docklets, in their own drawer: the dock lists it.
    .{ .disk = "classes/docklets/clock.docklet", .source = "classes/docklets/clock/clock.zig", .name = "clock.docklet", .set = .gui },
    .{ .disk = "classes/docklets/battery.docklet", .source = "classes/docklets/battery/battery.zig", .name = "battery.docklet", .set = .gui },
    .{ .disk = "classes/docklets/volume.docklet", .source = "classes/docklets/volume/volume.zig", .name = "volume.docklet", .set = .media },
    .{ .disk = "classes/docklets/cpu.docklet", .source = "classes/docklets/cpu/cpu.zig", .name = "cpu.docklet", .set = .gui },
    .{ .disk = "classes/docklets/network.docklet", .source = "classes/docklets/network/network.zig", .name = "network.docklet", .set = .net },
    .{ .disk = "classes/docklets/player.docklet", .source = "classes/docklets/player/player.zig", .name = "player.docklet", .set = .media },
    .{ .disk = "classes/datatypes/picture.datatype", .source = "classes/datatypes/picture/picture.zig", .name = "picture.datatype", .set = .gui },
    .{ .disk = "classes/datatypes/animation.datatype", .source = "classes/datatypes/animation/animation.zig", .name = "animation.datatype", .set = .gui },
    .{ .disk = "classes/datatypes/model.datatype", .source = "classes/datatypes/model/model.zig", .name = "model.datatype", .set = .@"3d" },
    .{ .disk = "classes/datatypes/obj.datatype", .source = "classes/datatypes/obj/obj.zig", .name = "obj.datatype", .set = .@"3d", .imports = &.{"numeral"} },
    .{ .disk = "classes/datatypes/sound.datatype", .source = "classes/datatypes/sound/sound.zig", .name = "sound.datatype", .set = .media, .imports = &.{"timestretch"} },
    .{ .disk = "classes/datatypes/audiocodec.datatype", .source = "classes/datatypes/audiocodec/audiocodec.zig", .name = "audiocodec.datatype", .set = .media },
    .{ .disk = "classes/datatypes/videocodec.datatype", .source = "classes/datatypes/videocodec/videocodec.zig", .name = "videocodec.datatype", .set = .media, .imports = &.{"filmsound"} },
    .{ .disk = "classes/datatypes/8svx.datatype", .source = "classes/datatypes/8svx/8svx.zig", .name = "8svx.datatype", .set = .media },
    .{ .disk = "classes/datatypes/bmp.datatype", .source = "classes/datatypes/bmp/bmp.zig", .name = "bmp.datatype", .set = .gui },
    .{ .disk = "classes/datatypes/ico.datatype", .source = "classes/datatypes/bmp/ico.zig", .name = "ico.datatype", .set = .gui },
    .{ .disk = "classes/datatypes/ilbm.datatype", .source = "classes/datatypes/ilbm/ilbm.zig", .name = "ilbm.datatype", .set = .gui },
    .{ .disk = "classes/datatypes/png.datatype", .source = "classes/datatypes/png/png.zig", .name = "png.datatype", .set = .gui },
    .{ .disk = "classes/datatypes/gif.datatype", .source = "classes/datatypes/gif/gif.zig", .name = "gif.datatype", .set = .gui },
    .{ .disk = "classes/datatypes/gifanim.datatype", .source = "classes/datatypes/gif/gifanim.zig", .name = "gifanim.datatype", .set = .gui },
    .{ .disk = "classes/datatypes/lottie.datatype", .source = "classes/datatypes/lottie/lottie.zig", .name = "lottie.datatype", .set = .gui },
    .{ .disk = "classes/datatypes/svg.datatype", .source = "classes/datatypes/svg/svg.zig", .name = "svg.datatype", .set = .svg, .imports = &.{"numeral"} },
    .{ .disk = "classes/datatypes/jpeg.datatype", .source = "classes/datatypes/jpeg/jpeg.zig", .name = "jpeg.datatype", .set = .gui, .imports = &.{"jpegdecode"} },
    .{ .disk = "classes/datatypes/webp.datatype", .source = "classes/datatypes/webp/webp.zig", .name = "webp.datatype", .set = .gui, .imports = &.{"vp8core"} },
    .{ .disk = "classes/datatypes/webpanim.datatype", .source = "classes/datatypes/webp/webpanim.zig", .name = "webpanim.datatype", .set = .gui, .imports = &.{"vp8core"} },
    .{ .disk = "classes/datatypes/text.datatype", .source = "classes/datatypes/text/text.zig", .name = "text.datatype", .set = .gui },
    .{ .disk = "classes/datatypes/ascii.datatype", .source = "classes/datatypes/ascii/ascii.zig", .name = "ascii.datatype", .set = .gui },
    .{ .disk = "classes/datatypes/markdown.datatype", .source = "classes/datatypes/markdown/markdown.zig", .name = "markdown.datatype", .set = .net, .imports = &.{"html"} },
    .{ .disk = "classes/datatypes/markdown.datatype", .source = "classes/datatypes/markdown2/markdown.zig", .name = "markdown2.datatype", .set = .gui },
    // A page as a browser shows it, on html.library, on the 64-bit disks;
    // the ESP32s' keep 1.4, which draws one as text (decision D).
    .{ .disk = "classes/datatypes/html.datatype", .source = "classes/datatypes/html/html.zig", .name = "html.datatype", .set = .net },
    .{ .disk = "classes/datatypes/html.datatype", .source = "classes/datatypes/html1/html.zig", .name = "html1.datatype", .set = .net },
    .{ .disk = "classes/datatypes/font.datatype", .source = "classes/datatypes/font/font.zig", .name = "font.datatype", .set = .gui },
    .{ .disk = "devs/sdcard.device", .source = "devs/sdcard/sdcard.zig", .name = "sdcard.device", .set = .storage },
    .{ .disk = "devs/rs485.device", .source = "devs/rs485/rs485.zig", .name = "rs485.device", .set = .modbus },
    .{ .disk = "devs/networks/openeth.device", .source = "devs/networks/openeth/openeth.zig", .name = "openeth.device", .set = .net },
    .{ .disk = "devs/networks/intelnet.device", .source = "devs/networks/intelnet/intelnet.zig", .name = "intelnet.device", .set = .net },
    .{ .disk = "devs/networks/realnet.device", .source = "devs/networks/realnet/realnet.zig", .name = "realnet.device", .set = .net },
    .{ .disk = "devs/networks/emac.device", .source = "devs/networks/emac/emac.zig", .name = "emac.device", .set = .net },
    .{ .disk = "devs/networks/slip.device", .source = "devs/networks/slip/slip.zig", .name = "slip.device", .set = .net },
    .{ .disk = "devs/networks/cyw43455.device", .source = "devs/networks/cyw43455/cyw43455.zig", .name = "cyw43455.device", .set = .wifi },
    .{ .disk = "devs/networks/mt7922.device", .source = "devs/networks/mt7922/mt7922.zig", .name = "mt7922.device", .set = .wifi },
    .{ .disk = "devs/telnet.device", .source = "devs/telnet/telnet.zig", .name = "telnet.device", .set = .net },
    .{ .disk = "devs/ssh.device", .source = "devs/ssh/ssh.zig", .name = "ssh.device", .set = .net },
    .{ .disk = "devs/clipboard.device", .source = "devs/clipboard/clipboard.zig", .name = "clipboard.device", .set = .gui },
    .{ .disk = "devs/usbotg.device", .source = "devs/usbotg/usbotg.zig", .name = "usbotg.device", .set = .usb },
    .{ .disk = "devs/xhci.device", .source = "devs/xhci/xhci.zig", .name = "xhci.device", .set = .usb },
    .{ .disk = "devs/nvme.device", .source = "devs/nvme/nvme.zig", .name = "nvme.device", .set = .storage },
    .{ .disk = "devs/usb/hid.device", .source = "devs/usb/hid/hid.zig", .name = "hid.device", .set = .usb },
    .{ .disk = "devs/usb/disk.device", .source = "devs/usb/disk/disk.zig", .name = "disk.device", .set = .usb },
    .{ .disk = "devs/usb/ftdi.device", .source = "devs/usb/serial/ftdi.zig", .name = "ftdi.device", .set = .usb },
    .{ .disk = "devs/usb/acm.device", .source = "devs/usb/serial/acm.zig", .name = "acm.device", .set = .usb },
    .{ .disk = "devs/usb/ecm.device", .source = "devs/usb/ecm/ecm.zig", .name = "ecm.device", .set = .net },
    .{ .disk = "devs/usb/uac.device", .source = "devs/usb/audio/uac.zig", .name = "uac.device", .set = .media },
    .{ .disk = "devs/usb/aic8800.device", .source = "devs/usb/aic8800/aic8800.zig", .name = "aic8800.device", .set = .wifi },
    .{ .disk = "devs/usb/bluetooth.device", .source = "devs/usb/bluetooth/bluetooth.zig", .name = "bluetooth.device", .set = .bluetooth },
    .{ .disk = "devs/bluetooth/cyw43455bt.device", .source = "devs/bluetooth/cyw43455bt/cyw43455bt.zig", .name = "cyw43455bt.device", .set = .bluetooth },
    .{ .disk = "devs/bluetooth/bthid.device", .source = "devs/bluetooth/bthid/bthid.zig", .name = "bthid.device", .set = .bluetooth },
    .{ .disk = "devs/bluetooth/btaudio.device", .source = "devs/bluetooth/btaudio/btaudio.zig", .name = "btaudio.device", .set = .bluetooth, .imports = &.{"a2dp"} },
    .{ .disk = "devs/handlers/fat-handler", .source = "devs/handlers/fat/fat.zig", .name = "fat-handler", .set = .storage },
    .{ .disk = "devs/handlers/posfs-handler", .source = "devs/handlers/posfs/posfs.zig", .name = "posfs-handler", .set = .storage },
    .{ .disk = "devs/handlers/smb-handler", .source = "devs/handlers/smb/smb.zig", .name = "smb-handler", .set = .net, .imports = &.{"smbclient"} },
    .{ .disk = "devs/keymaps/inscript", .source = "devs/keymaps/inscript/inscript.zig", .name = "inscript", .set = .gui },
    .{ .disk = "devs/keymaps/gb", .source = "devs/keymaps/europe/gb.zig", .name = "keymap-gb", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/ie", .source = "devs/keymaps/europe/ie.zig", .name = "keymap-ie", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/fr", .source = "devs/keymaps/europe/fr.zig", .name = "keymap-fr", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/be", .source = "devs/keymaps/europe/be.zig", .name = "keymap-be", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/ch-de", .source = "devs/keymaps/europe/ch_de.zig", .name = "keymap-ch-de", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/ch-fr", .source = "devs/keymaps/europe/ch_fr.zig", .name = "keymap-ch-fr", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/es", .source = "devs/keymaps/europe/es.zig", .name = "keymap-es", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/pt", .source = "devs/keymaps/europe/pt.zig", .name = "keymap-pt", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/it", .source = "devs/keymaps/europe/it.zig", .name = "keymap-it", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/nl", .source = "devs/keymaps/europe/nl.zig", .name = "keymap-nl", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/dk", .source = "devs/keymaps/europe/dk.zig", .name = "keymap-dk", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/no", .source = "devs/keymaps/europe/no.zig", .name = "keymap-no", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/se", .source = "devs/keymaps/europe/se.zig", .name = "keymap-se", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/fi", .source = "devs/keymaps/europe/fi.zig", .name = "keymap-fi", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/is", .source = "devs/keymaps/europe/is.zig", .name = "keymap-is", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/pl", .source = "devs/keymaps/europe/pl.zig", .name = "keymap-pl", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/cz", .source = "devs/keymaps/europe/cz.zig", .name = "keymap-cz", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/sk", .source = "devs/keymaps/europe/sk.zig", .name = "keymap-sk", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/hu", .source = "devs/keymaps/europe/hu.zig", .name = "keymap-hu", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/si", .source = "devs/keymaps/europe/si.zig", .name = "keymap-si", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/hr", .source = "devs/keymaps/europe/hr.zig", .name = "keymap-hr", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/ro", .source = "devs/keymaps/europe/ro.zig", .name = "keymap-ro", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/ee", .source = "devs/keymaps/europe/ee.zig", .name = "keymap-ee", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/lv", .source = "devs/keymaps/europe/lv.zig", .name = "keymap-lv", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/lt", .source = "devs/keymaps/europe/lt.zig", .name = "keymap-lt", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/mt", .source = "devs/keymaps/europe/mt.zig", .name = "keymap-mt", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/tr", .source = "devs/keymaps/europe/tr.zig", .name = "keymap-tr", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/gr", .source = "devs/keymaps/europe/gr.zig", .name = "keymap-gr", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/bg", .source = "devs/keymaps/europe/bg.zig", .name = "keymap-bg", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/ru", .source = "devs/keymaps/europe/ru.zig", .name = "keymap-ru", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/ua", .source = "devs/keymaps/europe/ua.zig", .name = "keymap-ua", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/rs", .source = "devs/keymaps/europe/rs.zig", .name = "keymap-rs", .set = .gui, .imports = &.{"unicode_tables"} },
    .{ .disk = "devs/keymaps/mk", .source = "devs/keymaps/europe/mk.zig", .name = "keymap-mk", .set = .gui, .imports = &.{"unicode_tables"} },
};

/// Drivers of the ESP32-S3's own hardware, built for it alone: RS-485 on
/// its UART, Ethernet in Espressif QEMU's S3 machine. The ESP32-P4's come
/// as drivers of their own.
const s3_only = [_][]const u8{ "rs485.device", "openeth.device" };
/// Drivers of hardware the ESP32-P4, the JH7110 and the RP1 have and
/// neither the ESP32-S3 nor an x86-64 machine does: an Ethernet MAC of
/// the chip's own. An x86-64 machine's Ethernet is a card on PCI.
const mac_only = [_][]const u8{"emac.device"};
/// Drivers of hardware both ESP32s have and a RISC-V 64 machine under SBI
/// does not: the DWC2 USB controller, the SD host. And the dock in
/// SYS:Programs, started by hand: on their small screens it is not
/// wanted from the start. And html.datatype 1.4, which draws a page as
/// text, without html.library: the 64-bit disks have 2, on it; and
/// markdown.datatype 2.2, which draws a document as text.datatype's
/// text: the 64-bit disks have 3, a page on html.datatype.
const esp_only = [_][]const u8{ "usbotg.device", "sdcard.device", "programs/Dock", "html1.datatype", "markdown2.datatype" };
/// What the 64-bit machines - RISC-V 64 under SBI, AArch64 under PSCI,
/// x86-64 under UEFI - have and the ESP32s do not: PCI, the command that
/// lists it, and the USB controllers and SSDs on it; the command that lists
/// and saves a firmware's description tables, and the window that shows
/// them and what the firmware's code describes. The install, which
/// puts a system onto a card or an SSD for a machine whose firmware loads
/// a kernel from a partition - an ESP32's kernel is in its flash - and
/// update.library, C:Update and SYS:System/Update, which bring such a
/// system up to date from a package. And the
/// dock in SYS:WBStartup, started with the desktop, the tests of a chip's
/// video decoder, of the VideoCore firmware's queue and of the cores' idle
/// states, DTS's module with its large tables, and the video codecs
/// in software, and the Recorder, which writes its films with them: the
/// ESP32s have neither the room for them on their flash disks nor the
/// speed, and the 64-bit machines' disks are RAM.
/// chip.vcodec goes with them: it drives video.resource, which no
/// ESP32 has, and carries the parameter-set readers it reads a stream's
/// colours with - 60 KB for a chip that is not there. css.library is
/// built for every chip, as svg.datatype is, which styles through it
/// since 1.9 (the html and css plan's E26), and in its set, `svg`;
/// html.library goes in that set too, but on the 64-bit disks alone
/// (decisions D and E26), and html.datatype 2 with it, which shows a
/// page on it, and markdown.datatype 3, which shows a document as such
/// a page (decision F). truetypeshaping.library splits a text by script,
/// joins its letters and orders its directions by what unicode.library
/// says of each character, which only the 64-bit ROMs have the tables
/// for; diskfont.library and svg.datatype draw a text unshaped without
/// it, and C:test/Axes, which shows what the shaping does, goes with it.
const rv64_only = [_][]const u8{ "libc.library", "sql", "sqltest", "html.library", "truetypeshaping.library", "axes", "html.datatype", "markdown.datatype", "pci.library", "pciinfo", "acpi", "xhci.device", "nvme.device", "intelnet.device", "realnet.device", "mt7922.device", "install", "update", "update.library", "System/Update", "Installer", "System/SystemScan", "System/ACPI", "WBStartup/Dock", "videodec", "vchiq", "idle", "dts.acodec", "chip.vcodec", "h264.vcodec", "hevc.vcodec", "vp8.vcodec", "vp9.vcodec", "av1.vcodec", "dttime", "inspector", "htmltime", "htmlview", "recorder" };
/// What only the chips whose video.resource encodes have - an x86-64
/// machine's graphics device, the BCM2711's VideoCore firmware: the test
/// of the chip's encoder.
const encoder_only = [_][]const u8{"videoenc"};
/// Drivers of what only the Raspberry Pi CM5's BCM2712 has among the
/// AArch64 machines and no other chip does: its V3D 7.1 - the BCM2711's
/// is older.
const bcm2712_only = [_][]const u8{ "v3dtest", "facetboth", "v3d.fdriver" };
/// The Raspberry Pis' radio, a CYW43455 on an SD host of the BCM2712 or
/// the BCM2711: on the two AArch64 chips alone.
const rpi_only = [_][]const u8{"cyw43455.device"};
/// The radio's Bluetooth on the BCM2711's mini UART, the Raspberry Pi 4
/// Model B's: on its chip alone.
const bcm2711_only = [_][]const u8{"cyw43455bt.device"};

/// What draws in three dimensions - facet.library, the programs that
/// drive its rasterizer, the two that fly a scene past the eye, and the
/// classes that read a model out of a file - is not built for the
/// ESP32-S3: its compiler stops in facet.library's shader
/// (`Cannot select: XtensaISD::PCREL_WRAPPER TargetConstantPool`, in
/// `libs.facet.shader.Texels.at`). On the other chips they are the set
/// `3d`.
const no_3d = [_][]const u8{ "facet.library", "raster", "cube", "facetcube", "facetwindow", "facetmany", "facetprobe", "model.datatype", "obj.datatype", "boing", "cobra" };

/// What goes with the programs only the 64-bit machines have
/// (`rv64_only`) - what they are, in SYS:System/Docs, and Lottie's
/// paints: left off the ESP32s' disks with them.
const rv64_only_files = [_][]const u8{
    "System/Docs/Update.md",
    "System/Docs/SystemScan.md",
    "System/Docs/ACPI.md",
    "programs/Docs/Recorder.md",
    "tests/datatypes/Paints.json",
    "tests/css/Sample.css",
    "tests/css/Colours.css",
    "tests/css/Sample.outline",
    "tests/css/Sample.html",
    // html.library's backgrounds, with their sheet and tile.
    "tests/datatypes/Backgrounds.html",
    "tests/datatypes/styles/Backgrounds.css",
    "tests/datatypes/Tile.png",
    // html.library's lines, a part at a time.
    "tests/datatypes/Lines.html",
};

/// What is written in Devanagari, kana, Hangul or Han characters, which
/// only the 64-bit machines' disks have fonts for (FONTS:devanagari,
/// FONTS:cjk-jp): left off the ESP32s' disks.
const wide_only_files = [_][]const u8{
    "locale/Countries/hanguk.country",
    "locale/Countries/india.country",
    "locale/Countries/nihon.country",
    "locale/Countries/taiwan.country",
    "locale/Countries/zhongguo.country",
    "locale/Languages/hangugeo.language",
    "locale/Languages/hindi.language",
    "locale/Languages/nihongo.language",
    "locale/Languages/zhongwen.language",
    "locale/Languages/zhongwen-fanti.language",
};

/// The set a path on the disk is in. A program's own place is in the
/// program's set, and so is what goes with a program: its icon
/// (`<place>.info`), its catalog (`.../<place>.catalog`), what it is in
/// its drawer's `Docs`. A drawer is in the set of what it holds. The
/// rest - the scripts, the locale, the fonts, the settings - is `base`.
pub fn setOfPath(path: []const u8) Set {
    @setEvalBranchQuota(200_000);
    const info = ".info";
    const place = if (std.mem.endsWith(u8, path, info)) path[0 .. path.len - info.len] else path;
    for (programs) |program| {
        if (std.mem.eql(u8, program.disk, place)) return program.set;
    }
    // `<drawer>/Docs/<Program>.md` goes with `<drawer>/<Program>`.
    const docs = "/Docs/";
    if (std.mem.indexOf(u8, place, docs)) |at| {
        const name = std.fs.path.stem(place[at + docs.len ..]);
        for (programs) |program| {
            if (std.mem.startsWith(u8, program.disk, place[0 .. at + 1]) and std.mem.eql(u8, program.disk[at + 1 ..], name)) return program.set;
        }
    }
    for (path_sets) |one| {
        if (std.mem.startsWith(u8, place, one[0])) return one[1];
    }
    return .base;
}

/// Whether `path` is on a disk that holds `sets`: its own set is among
/// them - or one a program comes with (`Program.with`) -, and so is the
/// set of every drawer it lies in. What is kept in a drawer of another
/// set needs that set - a docklet of the network's is a class of the
/// desktop's - and is left off with the drawer.
pub fn onDisk(sets: Sets, path: []const u8) bool {
    if (!sets.contains(setOfPath(path)) and !comesWith(sets, path)) return false;
    var dir = std.fs.path.dirname(path);
    while (dir) |drawer| : (dir = std.fs.path.dirname(drawer)) {
        if (!sets.contains(setOfPath(drawer))) return false;
    }
    return true;
}

/// Whether the program at `path` comes with one of `sets`.
fn comesWith(sets: Sets, path: []const u8) bool {
    @setEvalBranchQuota(200_000);
    for (programs) |program| {
        if (!std.mem.eql(u8, program.disk, path)) continue;
        for (program.with) |set| {
            if (sets.contains(set)) return true;
        }
    }
    return false;
}

/// A catalog's set: its program's, by the catalog's name
/// (`programs/Notepad.catalog`), and the system's own by theirs.
pub fn setOfCatalog(catalog: Catalog) Set {
    const suffix = ".catalog";
    return setOfPath(catalog.name[0 .. catalog.name.len - suffix.len]);
}

/// Paths that are in a set by how they begin, the first that fits: a
/// directory and everything under it, or one file.
const path_sets = [_]struct { []const u8, Set }{
    // sqlite.library, which is built apart from `programs`: with
    // libc.library.
    .{ "libs/sqlite.library", .dev },
    // The models, the descriptor that names obj.datatype.
    .{ "tests/datatypes/Crate.obj", .@"3d" },
    .{ "tests/datatypes/Crate.mtl", .@"3d" },
    .{ "tests/datatypes/Crate.png", .@"3d" },
    .{ "tests/datatypes/Torus.obj", .@"3d" },
    .{ "tests/datatypes/Torus.mtl", .@"3d" },
    .{ "tests/datatypes/Icosahedron.obj", .@"3d" },
    .{ "devs/datatypes/OBJ", .@"3d" },
    // svg.datatype's descriptors and test pictures, plain, packed, of
    // text and of styles: with it.
    .{ "devs/datatypes/SVG", .svg },
    .{ "tests/datatypes/Drawing.svg", .svg },
    .{ "tests/datatypes/Text.svg", .svg },
    .{ "tests/datatypes/Styles.svg", .svg },
    .{ "libs/facet", .@"3d" },
    .{ "tests", .tests },
    .{ "c/test", .tests },
    .{ "c/net", .net },
    .{ "certificates", .net },
    // An interface for a radio, and the rest of them.
    .{ "devs/NetInterfaces/WLAN", .wifi },
    .{ "devs/NetInterfaces", .net },
    .{ "devs/networks/firmware", .wifi },
    .{ "devs/networks/esp32s3wifi.device", .wifi },
    .{ "devs/networks", .net },
    .{ "devs/usb/firmware/aic8800", .wifi },
    .{ "devs/usb/firmware/mediatek", .bluetooth },
    .{ "devs/bluetooth", .bluetooth },
    .{ "devs/usb/firmware", .wifi },
    .{ "devs/usb", .usb },
    .{ "s/network-startup", .net },
    // LOCALE:'s drawers; the drawer itself is the shell's, which assigns it.
    .{ "locale/Catalogs", .languages },
    .{ "locale/Countries", .languages },
    .{ "locale/Languages", .languages },
    .{ "Commodities", .commodities },
    // What the desktop shows and starts.
    .{ "devs/datatypes", .gui },
    .{ "classes", .gui },
    .{ "programs", .gui },
    .{ "System", .gui },
    .{ "WBStartup", .gui },
    .{ "libs/codecs", .media },
    // The system's own catalogs, by their module.
    .{ "sys/anvil", .gui },
    .{ "sys/http", .net },
    .{ "sys/regexp", .gui },
};

/// Whether `program` is built for `chip`. The lists name a program by its
/// name, or by its place on the disk where one program has two.
pub fn builtFor(program: Program, chip: poweros_sdk.Chip) bool {
    const others = switch (chip) {
        .esp32s3 => &(mac_only ++ rv64_only ++ bcm2712_only ++ rpi_only ++ bcm2711_only ++ no_3d ++ encoder_only),
        .esp32p4 => &(s3_only ++ rv64_only ++ bcm2712_only ++ rpi_only ++ bcm2711_only ++ encoder_only),
        .rv64sbi => &(s3_only ++ esp_only ++ bcm2712_only ++ rpi_only ++ bcm2711_only ++ encoder_only),
        .x64uefi => &(s3_only ++ esp_only ++ bcm2712_only ++ rpi_only ++ bcm2711_only ++ mac_only),
        .a64psci => &(s3_only ++ esp_only ++ bcm2711_only ++ encoder_only),
        .a64v80 => &(s3_only ++ esp_only ++ bcm2712_only),
    };
    for (others) |name| {
        if (std.mem.eql(u8, program.name, name) or std.mem.eql(u8, program.disk, name)) return false;
    }
    return true;
}

/// Whether `file` goes on `chip`'s disk. The 64-bit machines' have all
/// of them; the ESP32s' leave out what goes with a program or a font
/// they do not have. Whether a board's disk has it is `setOfPath`'s
/// to say.
pub fn fileFor(file: File, chip: poweros_sdk.Chip) bool {
    const others: []const []const u8 = switch (chip) {
        .esp32s3 => &(rv64_only_files ++ wide_only_files),
        .esp32p4 => &(rv64_only_files ++ wide_only_files),
        .rv64sbi, .x64uefi, .a64psci, .a64v80 => &.{},
    };
    for (others) |path| {
        if (std.mem.eql(u8, file.disk, path)) return false;
    }
    return true;
}

/// The commands in C: and C:net that are in another set than their
/// directory's - `base` for C:, `net` for C:net: each needs a library of
/// that set to do anything.
const command_sets = [_]struct { []const u8, Set }{
    .{ "rdb", .storage },
    .{ "showinfo", .gui },
    .{ "fixfonts", .gui },
    .{ "adddatatypes", .gui },
    .{ "listfonts", .gui },
    .{ "requestfile", .gui },
    .{ "requestchoice", .gui },
    .{ "requestdevice", .gui },
    .{ "modbus", .modbus },
    .{ "loadanvil", .gui },
    .{ "iconx", .gui },
    .{ "usb", .usb },
    .{ "usbinfo", .usb },
    .{ "play", .media },
    .{ "screendump", .gui },
    .{ "pubscreen", .gui },
    .{ "posfs", .storage },
    .{ "binddrivers", .storage },
    .{ "record", .media },
    .{ "convert", .media },
    .{ "hash", .net },
    .{ "install", .storage },
    .{ "update", .storage },
    .{ "wireless", .wifi },
    .{ "bluetooth", .bluetooth },
    .{ "git", .dev },
    // With sqlite.library, which it runs SQL through.
    .{ "sql", .dev },
};

/// The set of the command `name`, which is `usual` unless `command_sets`
/// names it.
fn commandSet(name: []const u8, usual: Set) Set {
    for (command_sets) |one| {
        if (std.mem.eql(u8, one[0], name)) return one[1];
    }
    return usual;
}

pub const programs: []const Program = blk: {
    @setEvalBranchQuota(10_000_000);
    var list: [commands.len + tests.len + inner_tests.len + inner_commands.len + net_tools.len + dbg_tools.len + window_programs.len + modules.len]Program = undefined;
    var n: usize = 0;
    for (commands) |name| {
        list[n] = .{ .disk = "c/" ++ name, .source = "c/" ++ name ++ "/" ++ name ++ ".zig", .name = name, .set = commandSet(name, .base) };
        n += 1;
    }
    for (tests) |name| {
        list[n] = .{ .disk = "c/test/" ++ name, .source = "c/test/" ++ name ++ "/" ++ name ++ ".zig", .name = name, .set = .tests };
        n += 1;
    }
    for (inner_tests) |program| {
        list[n] = program;
        n += 1;
    }
    for (inner_commands) |program| {
        list[n] = program;
        n += 1;
    }
    for (net_tools) |name| {
        list[n] = .{ .disk = "c/net/" ++ name, .source = "c/net/" ++ name ++ "/" ++ name ++ ".zig", .name = name, .set = commandSet(name, .net) };
        n += 1;
    }
    for (dbg_tools) |name| {
        list[n] = .{ .disk = "c/dbg/" ++ name, .source = "c/dbg/" ++ name ++ "/" ++ name ++ ".zig", .name = name, .set = .dev };
        n += 1;
    }
    for (window_programs) |program| {
        list[n] = program;
        n += 1;
    }
    for (modules) |module| {
        list[n] = module;
        n += 1;
    }
    // A load file is `<name>.seg` in zig-out/bin: two programs of one
    // name would be written one over the other there. One program in
    // two places - the dock - is one file.
    for (list, 0..) |one, i| {
        for (list[i + 1 ..]) |other| {
            if (std.mem.eql(u8, one.name, other.name) and !std.mem.eql(u8, one.source, other.source)) {
                @compileError(one.disk ++ " and " ++ other.disk ++ " have the load file name " ++ one.name);
            }
        }
    }
    const done = list;
    break :blk &done;
};

/// The disks of the chips with an Ethernet MAC of their own (the
/// ESP32-P4, the JH7110) have these in place of the shared files of the
/// same name: the Ethernet interface names emac.device.
pub const mac_files = [_]File{
    .{ .disk = "devs/NetInterfaces/ETH0", .source = "devs/NetInterfaces/emac/ETH0" },
};

/// The ESP32-P4's disk has these as well.
pub const p4_files = [_]File{
    // A USB Wi-Fi stick: only the P4's port is fast enough for one.
    .{ .disk = "devs/NetInterfaces/WLAN1", .source = "devs/NetInterfaces/esp32p4/WLAN1" },
    // A photograph the size of the CrowPanel's screen, for C:test/Jpeg to
    // time the codec on.
    .{ .disk = "tests/datatypes/Desktop.jpg", .source = "tests/datatypes/esp32p4/Desktop.jpg" },
};

/// The x86-64 machines' disk has this in place of the shared file of the
/// same name, and two more beside it: their Ethernet is a card on PCI,
/// and the interfaces name the two kinds of card this system drives
/// there, with a second port for the kind that often has two. A machine
/// has what it has, and an interface whose port is not there is not
/// added. And the large photograph, for C:test/Jpeg to time an AMD
/// graphics device's decoder on.
pub const x64_files = [_]File{
    .{ .disk = "devs/NetInterfaces/ETH0", .source = "devs/NetInterfaces/x64/ETH0" },
    .{ .disk = "devs/NetInterfaces/ETH1", .source = "devs/NetInterfaces/x64/ETH1" },
    .{ .disk = "devs/NetInterfaces/ETH2", .source = "devs/NetInterfaces/x64/ETH2" },
    .{ .disk = "tests/datatypes/Desktop.jpg", .source = "tests/datatypes/esp32p4/Desktop.jpg" },
};

/// The AArch64 machines' disk has these in place of the shared files of
/// the same name: the Wi-Fi interface names the CM5's radio, the Ethernet
/// one its RP1's MAC.
pub const a64_files = [_]File{
    .{ .disk = "devs/NetInterfaces/WLAN0", .source = "devs/NetInterfaces/a64/WLAN0" },
    .{ .disk = "devs/NetInterfaces/ETH0", .source = "devs/NetInterfaces/emac/ETH0" },
};

/// The radio's device: built only when the vendor libraries it links are
/// at hand (scripts/fetch-wifi.sh), given to this package as `-Dwifi=`.
pub const wifi_device: Program = .{ .disk = "devs/networks/esp32s3wifi.device", .source = "devs/networks/esp32s3wifi/esp32s3wifi.zig", .name = "esp32s3wifi.device", .set = .wifi };

/// sqlite.library: SQLite's amalgamation compiled in. Built only when the
/// source is at hand - toolchain/sqlite/sqlite3.c, which
/// scripts/fetch-sqlite.sh fetches - given to this package as
/// `-Dsqlite=`, and for the 64-bit machines alone, where libc.library is.
pub const sqlite_library: Program = .{ .disk = "libs/sqlite.library", .source = "libs/sqlite/sqlite.zig", .name = "sqlite.library", .set = .dev };

/// What SQLite is built with in sqlite.library, each for something the
/// library gives it itself or PowerOS has not (docs/sqlite-todo.md):
/// no Unix or Windows layer, its files, clock and randomness the
/// library's VFS on dos.library; mutexes, which the library makes of
/// exec's semaphores; no allocator of its own, the library's exec
/// blocks in its place; no extensions loaded from files; no write-ahead
/// log, whose index is memory shared between processes; nothing mapped.
pub const sqlite_flags = [_][]const u8{
    "-DSQLITE_OS_OTHER=1",
    "-DSQLITE_THREADSAFE=1",
    "-DSQLITE_MUTEX_APPDEF=1",
    "-DSQLITE_ZERO_MALLOC=1",
    "-DSQLITE_OMIT_LOAD_EXTENSION=1",
    "-DSQLITE_OMIT_WAL=1",
    "-DSQLITE_MAX_MMAP_SIZE=0",
};

/// The vendor archives esp32s3wifi.device links, and the chip ROM's scripts.
pub const wifi_archives = [_][]const u8{ "libcore.a", "libnet80211.a", "libpp.a", "libphy.a" };
pub const wifi_rom_scripts = [_][]const u8{ "esp32s3.rom.ld", "esp32s3.rom.libc.ld", "esp32s3.rom.libgcc.ld", "esp32s3.rom.api.ld" };

/// The scripts in S:, DEVS:MountList for Mount to read, the interface
/// files and the settings in ENVARC:.
pub const files = [_]File{
    .{ .disk = "s/startup-sequence", .source = "s/startup-sequence" },
    .{ .disk = "s/shell-startup", .source = "s/shell-startup" },
    .{ .disk = "s/network-startup", .source = "s/network-startup" },
    .{ .disk = "devs/mountlist", .source = "devs/mountlist" },
    .{ .disk = "devs/datatypes/Directory", .source = "devs/datatypes/Directory" },
    .{ .disk = "devs/datatypes/ILBM", .source = "devs/datatypes/ILBM" },
    .{ .disk = "devs/datatypes/BMP", .source = "devs/datatypes/BMP" },
    .{ .disk = "devs/datatypes/ICO", .source = "devs/datatypes/ICO" },
    .{ .disk = "devs/datatypes/PNG", .source = "devs/datatypes/PNG" },
    .{ .disk = "devs/datatypes/GIF", .source = "devs/datatypes/GIF" },
    .{ .disk = "devs/datatypes/GIFAnim", .source = "devs/datatypes/GIFAnim" },
    .{ .disk = "devs/datatypes/Lottie", .source = "devs/datatypes/Lottie" },
    .{ .disk = "devs/datatypes/SVG", .source = "devs/datatypes/SVG" },
    .{ .disk = "devs/datatypes/SVGZ", .source = "devs/datatypes/SVGZ" },
    .{ .disk = "devs/datatypes/JPEG", .source = "devs/datatypes/JPEG" },
    .{ .disk = "devs/datatypes/WebP", .source = "devs/datatypes/WebP" },
    .{ .disk = "devs/datatypes/WebPAnim", .source = "devs/datatypes/WebPAnim" },
    .{ .disk = "devs/datatypes/Markdown", .source = "devs/datatypes/Markdown" },
    .{ .disk = "devs/datatypes/HTML", .source = "devs/datatypes/HTML" },
    .{ .disk = "devs/datatypes/OBJ", .source = "devs/datatypes/OBJ" },
    .{ .disk = "devs/datatypes/Font", .source = "devs/datatypes/Font" },
    .{ .disk = "devs/datatypes/FTXT", .source = "devs/datatypes/FTXT" },
    .{ .disk = "devs/datatypes/8SVX", .source = "devs/datatypes/8SVX" },
    .{ .disk = "devs/datatypes/MP3", .source = "devs/datatypes/MP3" },
    .{ .disk = "devs/datatypes/WAV", .source = "devs/datatypes/WAV" },
    .{ .disk = "devs/datatypes/FLAC", .source = "devs/datatypes/FLAC" },
    .{ .disk = "devs/datatypes/Ogg", .source = "devs/datatypes/Ogg" },
    .{ .disk = "devs/datatypes/AAC", .source = "devs/datatypes/AAC" },
    .{ .disk = "devs/datatypes/M4A", .source = "devs/datatypes/M4A" },
    .{ .disk = "devs/datatypes/AC3", .source = "devs/datatypes/AC3" },
    .{ .disk = "devs/datatypes/DTS", .source = "devs/datatypes/DTS" },
    .{ .disk = "devs/datatypes/MP4", .source = "devs/datatypes/MP4" },
    .{ .disk = "devs/datatypes/MOV", .source = "devs/datatypes/MOV" },
    .{ .disk = "devs/datatypes/MKV", .source = "devs/datatypes/MKV" },
    .{ .disk = "devs/datatypes/WebM", .source = "devs/datatypes/WebM" },
    .{ .disk = "devs/datatypes/MKA", .source = "devs/datatypes/MKA" },
    .{ .disk = "devs/datatypes/M3U", .source = "devs/datatypes/M3U" },
    .{ .disk = "devs/datatypes/PLS", .source = "devs/datatypes/PLS" },
    .{ .disk = "devs/datatypes/ANIM", .source = "devs/datatypes/ANIM" },
    .{ .disk = "devs/datatypes/ASCII", .source = "devs/datatypes/ASCII" },
    .{ .disk = "devs/datatypes/Binary", .source = "devs/datatypes/Binary" },
    .{ .disk = "devs/NetInterfaces/ETH0", .source = "devs/NetInterfaces/ETH0" },
    .{ .disk = "devs/NetInterfaces/WLAN0", .source = "devs/NetInterfaces/WLAN0" },
    .{ .disk = "devs/NetInterfaces/USB0", .source = "devs/NetInterfaces/USB0" },
    // ENVARC: as a fresh disk has it: what each settings file says, and
    // its value to start with.
    .{ .disk = "prefs/env-archive/Sys/timezone", .source = "prefs/env-archive/Sys/timezone" },
    .{ .disk = "prefs/env-archive/Sys/locale.prefs", .source = "prefs/env-archive/Sys/locale.prefs" },
    .{ .disk = "prefs/env-archive/Sys/font.prefs", .source = "prefs/env-archive/Sys/font.prefs" },
    .{ .disk = "prefs/env-archive/Sys/style.prefs", .source = "prefs/env-archive/Sys/style.prefs" },
    .{ .disk = "prefs/env-archive/Sys/intuition.prefs", .source = "prefs/env-archive/Sys/intuition.prefs" },
    .{ .disk = "prefs/env-archive/Sys/palette.prefs", .source = "prefs/env-archive/Sys/palette.prefs" },
    .{ .disk = "prefs/env-archive/Sys/anvil.prefs", .source = "prefs/env-archive/Sys/anvil.prefs" },
    .{ .disk = "prefs/env-archive/Sys/sound.prefs", .source = "prefs/env-archive/Sys/sound.prefs" },
    .{ .disk = "prefs/env-archive/Sys/audio.prefs", .source = "prefs/env-archive/Sys/audio.prefs" },
    .{ .disk = "prefs/env-archive/Sys/dock.prefs", .source = "prefs/env-archive/Sys/dock.prefs" },
    .{ .disk = "prefs/env-archive/Sys/dock.items", .source = "prefs/env-archive/Sys/dock.items" },
    .{ .disk = "prefs/env-archive/Player/Stations.m3u", .source = "prefs/env-archive/Player/Stations.m3u" },
    // LOCALE: - each country's formats and each language's words, which
    // locale.library makes a locale of.
    .{ .disk = "locale/Countries/australia.country", .source = "locale/countries/australia.country" },
    .{ .disk = "locale/Countries/belgie.country", .source = "locale/countries/belgie.country" },
    .{ .disk = "locale/Countries/belgique.country", .source = "locale/countries/belgique.country" },
    .{ .disk = "locale/Countries/bulgaria.country", .source = "locale/countries/bulgaria.country" },
    .{ .disk = "locale/Countries/canada.country", .source = "locale/countries/canada.country" },
    .{ .disk = "locale/Countries/canada_francais.country", .source = "locale/countries/canada_francais.country" },
    .{ .disk = "locale/Countries/cesko.country", .source = "locale/countries/cesko.country" },
    .{ .disk = "locale/Countries/danmark.country", .source = "locale/countries/danmark.country" },
    .{ .disk = "locale/Countries/deutschland.country", .source = "locale/countries/deutschland.country" },
    .{ .disk = "locale/Countries/eesti.country", .source = "locale/countries/eesti.country" },
    .{ .disk = "locale/Countries/eire.country", .source = "locale/countries/eire.country" },
    .{ .disk = "locale/Countries/ellada.country", .source = "locale/countries/ellada.country" },
    .{ .disk = "locale/Countries/espana.country", .source = "locale/countries/espana.country" },
    .{ .disk = "locale/Countries/france.country", .source = "locale/countries/france.country" },
    .{ .disk = "locale/Countries/great_britain.country", .source = "locale/countries/great_britain.country" },
    .{ .disk = "locale/Countries/hanguk.country", .source = "locale/countries/hanguk.country" },
    .{ .disk = "locale/Countries/hrvatska.country", .source = "locale/countries/hrvatska.country" },
    .{ .disk = "locale/Countries/india.country", .source = "locale/countries/india.country" },
    .{ .disk = "locale/Countries/island.country", .source = "locale/countries/island.country" },
    .{ .disk = "locale/Countries/italia.country", .source = "locale/countries/italia.country" },
    .{ .disk = "locale/Countries/kypros.country", .source = "locale/countries/kypros.country" },
    .{ .disk = "locale/Countries/latvija.country", .source = "locale/countries/latvija.country" },
    .{ .disk = "locale/Countries/lietuva.country", .source = "locale/countries/lietuva.country" },
    .{ .disk = "locale/Countries/luxembourg.country", .source = "locale/countries/luxembourg.country" },
    .{ .disk = "locale/Countries/magyarorszag.country", .source = "locale/countries/magyarorszag.country" },
    .{ .disk = "locale/Countries/malta.country", .source = "locale/countries/malta.country" },
    .{ .disk = "locale/Countries/nederland.country", .source = "locale/countries/nederland.country" },
    .{ .disk = "locale/Countries/nihon.country", .source = "locale/countries/nihon.country" },
    .{ .disk = "locale/Countries/norge.country", .source = "locale/countries/norge.country" },
    .{ .disk = "locale/Countries/osterreich.country", .source = "locale/countries/osterreich.country" },
    .{ .disk = "locale/Countries/polska.country", .source = "locale/countries/polska.country" },
    .{ .disk = "locale/Countries/portugal.country", .source = "locale/countries/portugal.country" },
    .{ .disk = "locale/Countries/romania.country", .source = "locale/countries/romania.country" },
    .{ .disk = "locale/Countries/rossija.country", .source = "locale/countries/rossija.country" },
    .{ .disk = "locale/Countries/schweiz.country", .source = "locale/countries/schweiz.country" },
    .{ .disk = "locale/Countries/slovenija.country", .source = "locale/countries/slovenija.country" },
    .{ .disk = "locale/Countries/slovensko.country", .source = "locale/countries/slovensko.country" },
    .{ .disk = "locale/Countries/suisse.country", .source = "locale/countries/suisse.country" },
    .{ .disk = "locale/Countries/suomi.country", .source = "locale/countries/suomi.country" },
    .{ .disk = "locale/Countries/sverige.country", .source = "locale/countries/sverige.country" },
    .{ .disk = "locale/Countries/svizzera.country", .source = "locale/countries/svizzera.country" },
    .{ .disk = "locale/Countries/taiwan.country", .source = "locale/countries/taiwan.country" },
    .{ .disk = "locale/Countries/turkiye.country", .source = "locale/countries/turkiye.country" },
    .{ .disk = "locale/Countries/ukrajina.country", .source = "locale/countries/ukrajina.country" },
    .{ .disk = "locale/Countries/united_kingdom.country", .source = "locale/countries/united_kingdom.country" },
    .{ .disk = "locale/Countries/united_states.country", .source = "locale/countries/united_states.country" },
    .{ .disk = "locale/Countries/zhongguo.country", .source = "locale/countries/zhongguo.country" },
    .{ .disk = "locale/Languages/bulgarski.language", .source = "locale/languages/bulgarski.language" },
    .{ .disk = "locale/Languages/cestina.language", .source = "locale/languages/cestina.language" },
    .{ .disk = "locale/Languages/dansk.language", .source = "locale/languages/dansk.language" },
    .{ .disk = "locale/Languages/deutsch.language", .source = "locale/languages/deutsch.language" },
    .{ .disk = "locale/Languages/eesti.language", .source = "locale/languages/eesti.language" },
    .{ .disk = "locale/Languages/ellinika.language", .source = "locale/languages/ellinika.language" },
    .{ .disk = "locale/Languages/espanol.language", .source = "locale/languages/espanol.language" },
    .{ .disk = "locale/Languages/francais.language", .source = "locale/languages/francais.language" },
    .{ .disk = "locale/Languages/gaeilge.language", .source = "locale/languages/gaeilge.language" },
    .{ .disk = "locale/Languages/hangugeo.language", .source = "locale/languages/hangugeo.language" },
    .{ .disk = "locale/Languages/hindi.language", .source = "locale/languages/hindi.language" },
    .{ .disk = "locale/Languages/hrvatski.language", .source = "locale/languages/hrvatski.language" },
    .{ .disk = "locale/Languages/islenska.language", .source = "locale/languages/islenska.language" },
    .{ .disk = "locale/Languages/italiano.language", .source = "locale/languages/italiano.language" },
    .{ .disk = "locale/Languages/latviesu.language", .source = "locale/languages/latviesu.language" },
    .{ .disk = "locale/Languages/lietuviu.language", .source = "locale/languages/lietuviu.language" },
    .{ .disk = "locale/Languages/magyar.language", .source = "locale/languages/magyar.language" },
    .{ .disk = "locale/Languages/malti.language", .source = "locale/languages/malti.language" },
    .{ .disk = "locale/Languages/nederlands.language", .source = "locale/languages/nederlands.language" },
    .{ .disk = "locale/Languages/nihongo.language", .source = "locale/languages/nihongo.language" },
    .{ .disk = "locale/Languages/norsk.language", .source = "locale/languages/norsk.language" },
    .{ .disk = "locale/Languages/polski.language", .source = "locale/languages/polski.language" },
    .{ .disk = "locale/Languages/portugues.language", .source = "locale/languages/portugues.language" },
    .{ .disk = "locale/Languages/romana.language", .source = "locale/languages/romana.language" },
    .{ .disk = "locale/Languages/russkij.language", .source = "locale/languages/russkij.language" },
    .{ .disk = "locale/Languages/slovencina.language", .source = "locale/languages/slovencina.language" },
    .{ .disk = "locale/Languages/slovenscina.language", .source = "locale/languages/slovenscina.language" },
    .{ .disk = "locale/Languages/suomi.language", .source = "locale/languages/suomi.language" },
    .{ .disk = "locale/Languages/svenska.language", .source = "locale/languages/svenska.language" },
    .{ .disk = "locale/Languages/turkce.language", .source = "locale/languages/turkce.language" },
    .{ .disk = "locale/Languages/ukrainska.language", .source = "locale/languages/ukrainska.language" },
    .{ .disk = "locale/Languages/zhongwen-fanti.language", .source = "locale/languages/zhongwen-fanti.language" },
    .{ .disk = "locale/Languages/zhongwen.language", .source = "locale/languages/zhongwen.language" },
    // The looks the preferences editor offers, a style file each.
    .{ .disk = "prefs/presets/styles/Classic.prefs", .source = "prefs/presets/styles/Classic.prefs" },
    .{ .disk = "prefs/presets/styles/Rounded.prefs", .source = "prefs/presets/styles/Rounded.prefs" },
    .{ .disk = "prefs/presets/styles/Flat.prefs", .source = "prefs/presets/styles/Flat.prefs" },
    .{ .disk = "prefs/presets/styles/Soft.prefs", .source = "prefs/presets/styles/Soft.prefs" },
    .{ .disk = "prefs/presets/styles/Contrast.prefs", .source = "prefs/presets/styles/Contrast.prefs" },
    .{ .disk = "prefs/env-archive/Sys/net/timeserver", .source = "prefs/env-archive/Sys/net/timeserver" },
    .{ .disk = "prefs/env-archive/Sys/net/hosts", .source = "prefs/env-archive/Sys/net/hosts" },
    .{ .disk = "prefs/env-archive/Sys/net/hostname", .source = "prefs/env-archive/Sys/net/hostname" },
    .{ .disk = "prefs/env-archive/Sys/net/nameservers", .source = "prefs/env-archive/Sys/net/nameservers" },
    // SYS:Tests/datatypes - a small file of every format the datatype
    // classes read, so that each can be opened on the machine itself.
    .{ .disk = "tests/datatypes/Colours.png", .source = "tests/datatypes/Colours.png" },
    .{ .disk = "tests/datatypes/Disc.png", .source = "tests/datatypes/Disc.png" },
    .{ .disk = "tests/datatypes/Palette.png", .source = "tests/datatypes/Palette.png" },
    .{ .disk = "tests/datatypes/Grey.png", .source = "tests/datatypes/Grey.png" },
    .{ .disk = "tests/datatypes/Mono.png", .source = "tests/datatypes/Mono.png" },
    .{ .disk = "tests/datatypes/Interlaced.png", .source = "tests/datatypes/Interlaced.png" },
    .{ .disk = "tests/datatypes/Shapes.gif", .source = "tests/datatypes/Shapes.gif" },
    .{ .disk = "tests/datatypes/Weave.gif", .source = "tests/datatypes/Weave.gif" },
    .{ .disk = "tests/datatypes/Bounce.gif", .source = "tests/datatypes/Bounce.gif" },
    .{ .disk = "tests/datatypes/Disc.webp", .source = "tests/datatypes/Disc.webp" },
    .{ .disk = "tests/datatypes/Bounce.webp", .source = "tests/datatypes/Bounce.webp" },
    .{ .disk = "tests/datatypes/Spinner.json", .source = "tests/datatypes/Spinner.json" },
    .{ .disk = "tests/datatypes/Paints.json", .source = "tests/datatypes/Paints.json" },
    // SYS:Tests/css - the sheets and the document C:test/Inspector opens
    // first.
    .{ .disk = "tests/css/Sample.css", .source = "tests/css/Sample.css" },
    .{ .disk = "tests/css/Colours.css", .source = "tests/css/Colours.css" },
    .{ .disk = "tests/css/Sample.outline", .source = "tests/css/Sample.outline" },
    // And a page, which html.library reads.
    .{ .disk = "tests/css/Sample.html", .source = "tests/css/Sample.html" },
    // Every nesting the library takes at its deepest: what the stacks of
    // its calls are sized for.
    .{ .disk = "tests/css/Deep.css", .source = "tests/css/Deep.css" },
    .{ .disk = "tests/css/Deep.outline", .source = "tests/css/Deep.outline" },
    .{ .disk = "tests/datatypes/Drawing.svg", .source = "tests/datatypes/Drawing.svg" },
    .{ .disk = "tests/datatypes/Drawing.svgz", .source = "tests/datatypes/Drawing.svgz" },
    .{ .disk = "tests/datatypes/Text.svg", .source = "tests/datatypes/Text.svg" },
    .{ .disk = "tests/datatypes/Styles.svg", .source = "tests/datatypes/Styles.svg" },
    .{ .disk = "tests/datatypes/Crate.obj", .source = "tests/datatypes/Crate.obj" },
    .{ .disk = "tests/datatypes/Crate.mtl", .source = "tests/datatypes/Crate.mtl" },
    .{ .disk = "tests/datatypes/Crate.png", .source = "tests/datatypes/Crate.png" },
    .{ .disk = "tests/datatypes/Torus.obj", .source = "tests/datatypes/Torus.obj" },
    .{ .disk = "tests/datatypes/Torus.mtl", .source = "tests/datatypes/Torus.mtl" },
    .{ .disk = "tests/datatypes/Icosahedron.obj", .source = "tests/datatypes/Icosahedron.obj" },
    .{ .disk = "tests/datatypes/Garden.jpg", .source = "tests/datatypes/Garden.jpg" },
    .{ .disk = "tests/datatypes/Grey.jpg", .source = "tests/datatypes/Grey.jpg" },
    .{ .disk = "tests/datatypes/Progressive.jpg", .source = "tests/datatypes/Progressive.jpg" },
    .{ .disk = "tests/datatypes/Tiles.bmp", .source = "tests/datatypes/Tiles.bmp" },
    .{ .disk = "tests/datatypes/Runs.bmp", .source = "tests/datatypes/Runs.bmp" },
    .{ .disk = "tests/datatypes/Nibbles.bmp", .source = "tests/datatypes/Nibbles.bmp" },
    .{ .disk = "tests/datatypes/Deep.bmp", .source = "tests/datatypes/Deep.bmp" },
    .{ .disk = "tests/datatypes/Badge.ico", .source = "tests/datatypes/Badge.ico" },
    .{ .disk = "tests/datatypes/Glow.ico", .source = "tests/datatypes/Glow.ico" },
    .{ .disk = "tests/datatypes/Bars.ilbm", .source = "tests/datatypes/Bars.ilbm" },
    .{ .disk = "tests/datatypes/Deep.ilbm", .source = "tests/datatypes/Deep.ilbm" },
    .{ .disk = "tests/datatypes/Ham.ilbm", .source = "tests/datatypes/Ham.ilbm" },
    .{ .disk = "tests/datatypes/Reading.md", .source = "tests/datatypes/Reading.md" },
    .{ .disk = "tests/datatypes/Page.html", .source = "tests/datatypes/Page.html" },
    .{ .disk = "tests/datatypes/Reading.html", .source = "tests/datatypes/Reading.html" },
    .{ .disk = "tests/datatypes/Pictures.html", .source = "tests/datatypes/Pictures.html" },
    .{ .disk = "tests/datatypes/Backgrounds.html", .source = "tests/datatypes/Backgrounds.html" },
    .{ .disk = "tests/datatypes/styles/Backgrounds.css", .source = "tests/datatypes/styles/Backgrounds.css" },
    .{ .disk = "tests/datatypes/Tile.png", .source = "tests/datatypes/Tile.png" },
    .{ .disk = "tests/datatypes/Lines.html", .source = "tests/datatypes/Lines.html" },
    // SYS:Programs/Docs - what each program is and how it is used.
    .{ .disk = "programs/Docs/Battery.md", .source = "programs/battery/README.md" },
    .{ .disk = "programs/Docs/Dock.md", .source = "programs/dock/README.md" },
    .{ .disk = "programs/Docs/FontView.md", .source = "programs/fontview/README.md" },
    .{ .disk = "programs/Docs/Movie.md", .source = "programs/movie/README.md" },
    .{ .disk = "programs/Docs/MultiView.md", .source = "programs/multiview/README.md" },
    .{ .disk = "programs/Docs/Notepad.md", .source = "programs/notepad/README.md" },
    .{ .disk = "programs/Docs/Paint.md", .source = "programs/paint/README.md" },
    .{ .disk = "programs/Docs/Recorder.md", .source = "programs/recorder/README.md" },
    .{ .disk = "programs/Docs/Weather.md", .source = "programs/weather/README.md" },
    .{ .disk = "programs/Docs/Player.md", .source = "programs/player/README.md" },
    .{ .disk = "programs/Docs/Prefs.md", .source = "programs/prefs/README.md" },
    .{ .disk = "programs/Docs/Sheet.md", .source = "programs/sheet/README.md" },
    .{ .disk = "programs/Docs/Terminal.md", .source = "programs/terminal/README.md" },
    .{ .disk = "programs/Docs/Volume.md", .source = "programs/volume/README.md" },
    .{ .disk = "programs/Docs/Boing.md", .source = "programs/boing/README.md" },
    .{ .disk = "programs/Docs/Cobra.md", .source = "programs/cobra/README.md" },
    // SYS:System/Docs - the same for the system's tools.
    .{ .disk = "System/Docs/HDToolBox.md", .source = "system/hdtoolbox/README.md" },
    .{ .disk = "System/Docs/CPULoad.md", .source = "system/cpuload/README.md" },
    .{ .disk = "System/Docs/NetLoad.md", .source = "system/netload/README.md" },
    .{ .disk = "System/Docs/MemMap.md", .source = "system/memmap/README.md" },
    .{ .disk = "System/Docs/Clock.md", .source = "system/clock/README.md" },
    .{ .disk = "System/Docs/Shares.md", .source = "system/shares/README.md" },
    .{ .disk = "System/Docs/WiFi.md", .source = "system/wifi/README.md" },
    .{ .disk = "System/Docs/Bluetooth.md", .source = "system/bluetooth/README.md" },
    .{ .disk = "System/Docs/Network.md", .source = "system/network/README.md" },
    .{ .disk = "System/Docs/Update.md", .source = "system/update/README.md" },
    .{ .disk = "System/Docs/SystemScan.md", .source = "system/systemscan/README.md" },
    .{ .disk = "System/Docs/ACPI.md", .source = "system/acpi/README.md" },
    .{ .disk = "System/Docs/Dashboard.md", .source = "system/dashboard/README.md" },
    .{ .disk = "System/Docs/Displays.md", .source = "system/displays/README.md" },
    // SYS:Commodities/Docs - the same for the commodities.
    .{ .disk = "Commodities/Docs/Exchange.md", .source = "commodities/exchange/README.md" },
    .{ .disk = "Commodities/Docs/NoCapsLock.md", .source = "commodities/nocapslock/README.md" },
    .{ .disk = "Commodities/Docs/NumericPad.md", .source = "commodities/numericpad/README.md" },
    .{ .disk = "Commodities/Docs/MouseBlanker.md", .source = "commodities/mouseblanker/README.md" },
    .{ .disk = "Commodities/Docs/AutoPoint.md", .source = "commodities/autopoint/README.md" },
    .{ .disk = "Commodities/Docs/ClickToFront.md", .source = "commodities/clicktofront/README.md" },
    .{ .disk = "Commodities/Docs/Blanker.md", .source = "commodities/blanker/README.md" },
    .{ .disk = "Commodities/Docs/Emoji.md", .source = "commodities/emoji/README.md" },
    .{ .disk = "Commodities/Docs/FKey.md", .source = "commodities/fkey/README.md" },
    .{ .disk = "Commodities/Docs/MediaKeys.md", .source = "commodities/mediakeys/README.md" },
};

pub fn build(b: *std.Build) void {
    const optimize = b.option(std.builtin.OptimizeMode, "optimize", "Optimization mode (default: ReleaseSafe)") orelse .ReleaseSafe;
    const wifi = b.option([]const u8, "wifi", "The directory with the radio's vendor libraries (scripts/fetch-wifi.sh); without it there is no esp32s3wifi.device");
    const chip = b.option(poweros_sdk.Chip, "chip", "The chip the programs are built for (default: esp32s3)") orelse .esp32s3;
    const sdk = b.dependency("poweros_sdk", .{});
    // The radio's vendor libraries are the S3's.
    if (wifi != null and chip == .esp32s3) {
        const dir = wifi.?;
        var archives: [wifi_archives.len]std.Build.LazyPath = undefined;
        for (wifi_archives, 0..) |name, i| archives[i] = .{ .cwd_relative = b.pathJoin(&.{ dir, name }) };
        var scripts: [wifi_rom_scripts.len]std.Build.LazyPath = undefined;
        for (wifi_rom_scripts, 0..) |name, i| scripts[i] = .{ .cwd_relative = b.pathJoin(&.{ dir, name }) };
        const seg = poweros_sdk.addProgram(b, sdk, .{
            .name = wifi_device.name,
            .root = b.path(wifi_device.source),
            .optimize = optimize,
            .archives = b.allocator.dupe(std.Build.LazyPath, &archives) catch @panic("OOM"),
            .rom_scripts = b.allocator.dupe(std.Build.LazyPath, &scripts) catch @panic("OOM"),
        });
        b.addNamedLazyPath(wifi_device.disk, seg);
        b.getInstallStep().dependOn(&b.addInstallBinFile(seg, "esp32s3wifi.device.seg").step);
    }
    var inner: [inner_modules.len + 1]std.Build.Module.Import = undefined;
    var inner_count: usize = 0;
    for (inner_modules) |module| {
        const made = b.createModule(.{ .root_source_file = b.path(module.source) });
        made.addImport("sdk", sdk.module("sdk"));
        for (module.imports) |name| {
            for (inner[0..inner_count]) |import| {
                if (std.mem.eql(u8, import.name, name)) made.addImport(name, import.module);
            }
        }
        inner[inner_count] = .{ .name = module.name, .module = made };
        inner_count += 1;
    }
    // unicode.library's tables, which the system's build hands over: the
    // keymaps read them as they are compiled, and C:test/UniBench builds
    // them in to measure a call against.
    if (b.option(std.Build.LazyPath, "unicode_tables", "unicode.library's tables (src/rom/libs/unicode/tables/tables.zig), which the keymaps and UniBench build in")) |root| {
        const made = b.createModule(.{ .root_source_file = root });
        made.addImport("sdk", sdk.module("sdk"));
        inner[inner_count] = .{ .name = "unicode_tables", .module = made };
        inner_count += 1;
    }
    for (programs) |program| {
        if (!builtFor(program, chip)) continue;
        var imports: [inner.len + 2]std.Build.Module.Import = undefined;
        var count: usize = 0;
        for (program.imports) |name| {
            for (inner[0..inner_count]) |import| {
                if (!std.mem.eql(u8, import.name, name)) continue;
                imports[count] = import;
                count += 1;
            }
        }
        if (program.strings) |descriptor| {
            const catalog_name = program.catalog orelse b.fmt("{s}.catalog", .{program.disk});
            imports[count] = .{ .name = program.strings_as, .module = poweros_sdk.addStrings(b, sdk, b.path(descriptor), catalog_name) };
            count += 1;
        }
        if (program.gpu_code) |kernels| {
            const code = poweros_sdk.addGPUCode(b, b.path(kernels), program.name);
            imports[count] = .{ .name = "gpu_code", .module = b.createModule(.{ .root_source_file = code }) };
            count += 1;
        }
        const seg = poweros_sdk.addProgram(b, sdk, .{
            .name = program.name,
            .root = b.path(program.source),
            .optimize = optimize,
            .chip = chip,
            .imports = b.allocator.dupe(std.Build.Module.Import, imports[0..count]) catch @panic("OOM"),
        });
        b.addNamedLazyPath(program.disk, seg);
        b.getInstallStep().dependOn(&b.addInstallBinFile(seg, b.fmt("{s}.seg", .{program.name})).step);
    }
    if (b.option(std.Build.LazyPath, "sqlite", "SQLite's amalgamation, sqlite3.c (scripts/fetch-sqlite.sh); without it there is no sqlite.library")) |source| {
        if (poweros_sdk.hasC(chip)) {
            const seg = poweros_sdk.addProgram(b, sdk, .{
                .name = sqlite_library.name,
                .root = b.path(sqlite_library.source),
                .optimize = optimize,
                .chip = chip,
                .c_sources = b.allocator.dupe(std.Build.LazyPath, &.{ source, b.path("libs/sqlite/_va.c") }) catch @panic("OOM"),
                .c_flags = &sqlite_flags,
            });
            b.addNamedLazyPath(sqlite_library.disk, seg);
            b.getInstallStep().dependOn(&b.addInstallBinFile(seg, "sqlite.library.seg").step);
        }
    }
    if (poweros_sdk.hasC(chip)) for (c_programs) |program| {
        const sources = b.allocator.alloc(std.Build.LazyPath, program.sources.len) catch @panic("OOM");
        for (program.sources, sources) |source, *path| path.* = b.path(source);
        const seg = poweros_sdk.addCProgram(b, sdk, .{ .name = program.name, .sources = sources, .optimize = optimize, .chip = chip });
        b.addNamedLazyPath(program.disk, seg);
        b.getInstallStep().dependOn(&b.addInstallBinFile(seg, b.fmt("{s}.seg", .{program.name})).step);
    };
    for (files) |file| b.addNamedLazyPath(file.disk, b.path(file.source));
    for (catalogs) |catalog| {
        b.addNamedLazyPath(catalog.disk, poweros_sdk.addCatalog(b, sdk, b.path(catalog.descriptor), b.path(catalog.translation), catalog.name));
    }
    for (mac_files ++ p4_files ++ a64_files ++ x64_files) |file| b.addNamedLazyPath(file.source, b.path(file.source));
}
