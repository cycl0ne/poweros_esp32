// SPDX-License-Identifier: MIT
//! MultiView: a window round any data type object. Built against the SDK
//! only.
//!
//!   MultiView [FILE] [CLIP/K/N] [SCALE/S] [PUBSCREEN/K]
//!
//! It opens the named file through datatypes.library, which decides from
//! the file's own contents what class reads it, and puts the object that
//! comes back in a window with a scroll bar on the right and one below,
//! under a line with its address.
//! Without a name it asks for one with a file requester. `CLIP` takes
//! the contents of a clipboard unit instead of a file, `SCALE` shows a
//! picture at the size of the window rather than its own, and
//! `PUBSCREEN` names a screen other than the default. A file dragged from
//! the desktop and let go on the window is shown in place of the one
//! there, in a window where the last one was. Space pauses what the
//! object holds, or goes on with it, when the object says it can be
//! (`STM_PAUSE` among its trigger methods).
//!
//! **A link is followed.** A press on a link in a page - the object
//! says which (`DTA_Link`, which every class with links answers since
//! datatypes.library 1.6; `TDTA_Link` of a text.datatype before it) -
//! shows where it leads in place of the page, in a window where the last one was and as large: another
//! file, read from the drawer the page is in, or a page on the web; a
//! link to a place on the page scrolls there (`DTM_GOTO`), and one to a
//! place on another page shows that page there. Backspace goes back the
//! way the links came, to where each page was left. A link that leads
//! nowhere - no such file, no such page, no such place, or a kind of
//! address this program does not go to - says so in a requester, with
//! why. FILE may itself be
//! an address on the web, `http://` or `https://`. A page on the web is
//! fetched whole through http.library and shown from memory, and the
//! network is opened for the first one and not before (fetch.zig); where
//! a link leads is the SDK's `http.address`, as html.library reads it.
//!
//! **An address is typed** (since 1.12). Above the object is a line with
//! where it came from: a page's address on the web, a file's whole name.
//! What is typed there is gone to with Return as a link is - the page
//! left is remembered, Backspace comes back -: an address on the web, a
//! file, `#` and a place on the page shown. An address with no scheme
//! whose first part names a host - `example.com/a` - and that is no file
//! is on the web, by `https://`. Ctrl-L puts the cursor there. Without
//! string.gadget the window has no such line.
//!
//! **A form is sent** (since 1.11). A form a page sends with GET is a
//! link with its entries in its query, and is followed as one is. One
//! sent with POST says so (`DTA_LinkMethod`, with `DTA_LinkBody`,
//! `DTA_LinkBodyLength` and `DTA_LinkType`: datatypes.library 1.7) and
//! goes to its address on the web through http.library, its body and
//! its type with it; the page that answers is shown as a page fetched
//! is, Backspace going back as it does after a link. A form sent to a
//! file goes nowhere, and says so.
//!
//! **A page fetches what it names through MultiView** (since 1.10): an
//! object is told where its bytes came from (`DTA_SourceAddress`: a
//! file's whole name, a page's address after its redirects) and how to
//! fetch what they name (`DTA_FetchHook`) - a page's style sheets and
//! pictures, read from beside a file or fetched from the web over the
//! same connections as the pages. Once a window's object is to go, what
//! it still asks for is not fetched, so it goes without waiting for the
//! rest of its pictures.
//!
//! **MultiView knows no formats.** Everything it shows it shows by
//! opening the object and adding it to a window; a new kind of file is a
//! new class and a new descriptor, and this program does not change. A
//! page fetched from the web is called what the end of its address says
//! - `README.md` - and when that names no kind of file, its class knows
//! it by what it holds.
//!
//! The bars are the window object's (`WINDOWA_VertScroller`,
//! `WINDOWA_HorizScroller`), made with the program's tags: their
//! `ICA_TARGET` is a model whose one connection is to the object, and an
//! `ICA_MAP` turns `SCROLLER_Top` into `DTA_TopVert` and `DTA_TopHoriz`,
//! so dragging one moves the view without the program hearing anything.
//! What the program does is read back how much there is and how much of
//! it is seen - once the window is open, and each time the object says it
//! has laid itself out - and tell the bars.

const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const utility = sdk.utility;
const intuition = sdk.intuition;
const wn = intuition.windows;
const gc = intuition.gadgetclass;
const st = sdk.gadgets.string;
const lg = intuition.layoutgclass;
const wc = intuition.windowclass;
const icc = intuition.icclass;
const classusr = intuition.classusr;
const sr = sdk.gadgets.scroller;
const asl = sdk.asl;
const datatypes = sdk.datatypes;
const dtc = datatypes.datatypesclass;
const pic = datatypes.pictureclass;
const tdc = datatypes.textclass;
const links = sdk.http.address;
const fetch = @import("fetch.zig");
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const IntuitionBase = sdk.interface.intuition.IntuitionBase;
const DataTypesBase = sdk.interface.datatypes.DataTypesBase;
const AslBase = sdk.interface.asl.AslBase;
const UtilityBase = sdk.interface.utility.UtilityBase;
const Object = intuition.Object;
const TagItem = utility.TagItem;
const Printf = dos.stdio.Printf;

pub const COMMAND_NAME = "MultiView";
const VERSION = "1.12";
/// What the program calls itself to a server on the web.
const USER_AGENT = "PowerOS-" ++ COMMAND_NAME ++ "/" ++ VERSION;
const VERSION_STRING = "\x00$VER: " ++ COMMAND_NAME ++ " " ++ VERSION ++ " (06.12.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;
/// What the screen's bar says while one of its windows is active.
const SCREEN_TITLE = COMMAND_NAME ++ " " ++ VERSION;

const template = "FILE,CLIP/K/N,SCALE/S,PUBSCREEN/K";
const arg_file = 0;
const arg_clip = 1;
const arg_scale = 2;
const arg_pubscreen = 3;

const MSG_NOLIBRARY = "No %s\n";
const MSG_NOSCREEN = "No screen - no display\n";
const MSG_NOMEMORY = "No memory for the window\n";
const MSG_NOWINDOW = "No window\n";
const MSG_NOOBJECT = "%s: %s\n";
/// A link, or a file let go on the window, that leads nowhere: where,
/// and why.
const MSG_NOWHERE = "%s:\n%s";
const MSG_OK = "OK";
const WHY_KIND = "MultiView does not go to this kind of address";
const WHY_UNREADABLE = "the address is too long, or not written as one";
const WHY_NO_PLACE = "there is no place of that name on the page";
const WHY_POST_FILE = "MultiView sends a form only to an address on the web";

const ID_VERT = 1;
const ID_HORIZ = 2;
/// The object's, so that a press let go on it is told from the bars'.
const ID_OBJECT = 3;
/// The line an address is typed in.
const ID_ADDRESS = 4;

/// The key that goes back.
const KEY_BACK = 8;
/// Ctrl-L: the cursor into the address.
const KEY_ADDRESS = 12;
/// The raw keys that end a line typed in as one that is to be gone to.
const raw_return: u32 = 0x44;
const raw_enter: u32 = 0x43;

// --- what is connected to what ------------------------------------------------
//
// The object and the two bars are joined through a model, and not by
// this program. A bar moving tells the model where its view now starts;
// the model tells the object, which scrolls. The object finishing a
// layout tells the model how much there is and how much of it is seen;
// the model tells the bars, which take their size and place from it.
// Each connection carries only the attributes it names, so the vertical
// bar never hears the horizontal one's numbers.
//
// None of that passes through this program, which is the point: it goes
// on inside the objects, in one task, without a message. What the
// program is told is that a layout has finished, which is the one thing
// only it can answer - by drawing the object again.

/// What a bar tells the model as it moves. Its GA_ID goes no further:
/// the object would take it for its own.
const vert_map = [_]TagItem{
    .{ .tag = sr.SCROLLER_Top, .data = dtc.DTA_TopVert },
    .{ .tag = gc.GA_ID, .data = utility.TAG_IGNORE },
    .{},
};
const horiz_map = [_]TagItem{
    .{ .tag = sr.SCROLLER_Top, .data = dtc.DTA_TopHoriz },
    .{ .tag = gc.GA_ID, .data = utility.TAG_IGNORE },
    .{},
};

/// What the model tells the object: where a view starts, and nothing
/// else - the totals are the object's own to work out.
const to_object_map = [_]TagItem{
    .{ .tag = dtc.DTA_TopVert, .data = dtc.DTA_TopVert },
    .{ .tag = dtc.DTA_TopHoriz, .data = dtc.DTA_TopHoriz },
    .{},
};

/// The object in a layout, which fills the part of the window inside
/// the border, under the line its address is typed in where there is
/// one (`field`: the layout's from here on, and disposed of where no
/// layout is made).
///
/// The bars are not in it: they live in the borders, and are the window
/// object's.
fn build(ib: *IntuitionBase, field: ?*Object, object: *Object) ?*Object {
    const line = field orelse return ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(object) },
        .{},
    });
    // A little room round the line, none round the object.
    const row = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = lg.LAYOUTA_Margin, .data = 2 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(line) },
        .{},
    }) orelse {
        ib.DisposeObject(line);
        return null;
    };
    return ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(row) },
        .{ .tag = lg.CHILDA_WeightHeight, .data = 0 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(object) },
        .{},
    }) orelse {
        ib.DisposeObject(row); // and the line in it
        return null;
    };
}

/// The line the address of what is shown is typed in, showing it: a
/// page's address on the web, a file's whole name. Null without
/// string.gadget.
fn addressField(shown: *const Shown) ?*Object {
    if (!shown.typed) return null;
    const now = &shown.session.now;
    var whole: links.Location = .{};
    const text: [*:0]const u8 = if (now.web or now.len == 0) now.name() else if (wholeName(shown.dl, now.name(), &whole)) whole.name() else now.name();
    return shown.ib.NewObjectTagList(null, st.STRING_CLASS, &[_]TagItem{
        .{ .tag = gc.GA_ID, .data = ID_ADDRESS },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{ .tag = gc.STRINGA_MaxChars, .data = links.location_most + 1 },
        .{ .tag = gc.STRINGA_TextVal, .data = @intFromPtr(text) },
        .{},
    });
}

/// The two bars, the window object's; either is null when it could not
/// be made, and the window does without it.
const Bars = struct { vert: ?*Object, horiz: ?*Object };

/// One of the window's numbers.
fn windowAttr(ib: *IntuitionBase, window: *intuition.Window, attr: utility.Tag) i32 {
    var value: usize = 0;
    const wanted = [_]TagItem{ .{ .tag = attr, .data = @intFromPtr(&value) }, .{} };
    ib.GetWindowAttrs(window, &wanted);
    return @truncate(@as(isize, @bitCast(value)));
}

/// The model the bars are joined to the object through, its one
/// connection made: to the object, carrying where a view starts. A bar
/// dragged moves the object through it, in the task that is handling the
/// press, without this program hearing anything. Made before the window
/// object, whose bars are made with it as their target.
///
/// The other direction is not wired this way. What the object works out
/// when it is laid out is worked out on a process of its own, and that
/// process must draw nothing: the window it was told about may not be
/// there any more by the time it finishes. A bar set from there would
/// draw itself, through that window, and take its layer to do it. So the
/// object tells this program instead, and this program - which owns the
/// window and knows it is still open - puts the numbers into the bars.
fn connect(ib: *IntuitionBase, object: *Object) ?*Object {
    // Its own target is this program, so that what the object says about
    // a finished layout arrives as an IDCMP message.
    const model = ib.NewObjectTagList(null, classusr.MODELCLASS, &[_]TagItem{
        .{ .tag = icc.ICA_TARGET, .data = icc.ICTARGET_IDCMP },
        .{},
    }) orelse return null;
    const ic = ib.NewObjectTagList(null, classusr.ICCLASS, &[_]TagItem{
        .{ .tag = icc.ICA_TARGET, .data = @intFromPtr(object) },
        .{ .tag = icc.ICA_MAP, .data = @intFromPtr(&to_object_map) },
        .{},
    }) orelse {
        ib.DisposeObject(model);
        return null;
    };
    var joining = classusr.OpMember{ .method_id = classusr.OM_ADDMEMBER, .object = ic };
    _ = ib.SendMessage(model, @ptrCast(&joining));
    return model;
}

/// One of the object's numbers.
fn ask(ib: *IntuitionBase, object: *Object, attr: utility.Tag) i32 {
    var storage: usize = 0;
    if (ib.GetAttr(attr, object, &storage) == 0) return 0;
    return @truncate(@as(isize, @bitCast(storage)));
}

/// The bars told how much there is and how much of it is seen, which is
/// what the object worked out when it was laid out.
fn followObject(ib: *IntuitionBase, shown: Bars, object: *Object, window: *intuition.Window) void {
    const pairs = [_]struct { bar: ?*Object, total: utility.Tag, visible: utility.Tag, top: utility.Tag }{
        .{ .bar = shown.vert, .total = dtc.DTA_TotalVert, .visible = dtc.DTA_VisibleVert, .top = dtc.DTA_TopVert },
        .{ .bar = shown.horiz, .total = dtc.DTA_TotalHoriz, .visible = dtc.DTA_VisibleHoriz, .top = dtc.DTA_TopHoriz },
    };
    for (pairs) |pair| {
        const bar = pair.bar orelse continue;
        _ = ib.SetGadgetAttrsTagList(bar, window, &[_]TagItem{
            .{ .tag = sr.SCROLLER_Total, .data = @bitCast(@as(isize, ask(ib, object, pair.total))) },
            .{ .tag = sr.SCROLLER_Visible, .data = @bitCast(@as(isize, ask(ib, object, pair.visible))) },
            .{ .tag = sr.SCROLLER_Top, .data = @bitCast(@as(isize, ask(ib, object, pair.top))) },
            .{},
        });
    }
}

/// The file to show: what the argument said, or what a requester was
/// asked for. The name is written into `into`.
fn fileWanted(al: *AslBase, given: ?[*:0]const u8, into: *[264]u8) ?[*:0]const u8 {
    if (given) |name| return name;
    const request = al.AllocAslRequest(asl.ASL_FileRequest, &[_]TagItem{
        .{ .tag = asl.ASLFR_TitleText, .data = @intFromPtr("Show which file?") },
        .{ .tag = asl.ASLFR_InitialDrawer, .data = @intFromPtr("SYS:") },
        .{},
    }) orelse return null;
    defer al.FreeAslRequest(request);
    if (!al.AslRequest(request, null)) return null;
    const file: *asl.FileRequester = @ptrCast(@alignCast(request));
    const drawer = file.drawer orelse return null;
    const name = file.file orelse return null;
    var at: usize = 0;
    while (drawer[at] != 0 and at + 2 < into.len) : (at += 1) into[at] = drawer[at];
    if (at != 0 and into[at - 1] != ':' and into[at - 1] != '/') {
        into[at] = '/';
        at += 1;
    }
    var i: usize = 0;
    while (name[i] != 0 and at + 1 < into.len) : (i += 1) {
        into[at] = name[i];
        at += 1;
    }
    into[at] = 0;
    return @ptrCast(into);
}

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const dos_lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(dos_lib);
    const dl: *DosBase = @ptrCast(dos_lib);

    var argv: [4]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_FAIL;
    };
    defer dl.FreeArgs(rda);

    const int_lib = sys.OpenLibrary(intuition.INTUITIONNAME, 0) orelse {
        _ = Printf(dl, MSG_NOLIBRARY, .{intuition.INTUITIONNAME});
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(int_lib);
    const ib: *IntuitionBase = @ptrCast(int_lib);

    const dt_lib = sys.OpenLibrary(datatypes.DATATYPESNAME, 0) orelse {
        _ = Printf(dl, MSG_NOLIBRARY, .{datatypes.DATATYPESNAME});
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(dt_lib);
    const dt: *DataTypesBase = @ptrCast(dt_lib);

    const asl_lib = sys.OpenLibrary(asl.ASLNAME, 0) orelse {
        _ = Printf(dl, MSG_NOLIBRARY, .{asl.ASLNAME});
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(asl_lib);
    const al: *AslBase = @ptrCast(asl_lib);

    const utility_lib = sys.OpenLibrary(utility.UTILITYNAME, 0) orelse {
        _ = Printf(dl, MSG_NOLIBRARY, .{utility.UTILITYNAME});
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(utility_lib);
    const ub: *UtilityBase = @ptrCast(utility_lib);

    // The line an address is typed in; without it, none.
    const string_lib = sys.OpenLibrary(st.STRING_LIBRARY, 0);
    defer if (string_lib) |lib| sys.CloseLibrary(lib);

    const screen_name: ?[*:0]const u8 = @ptrFromInt(argv[arg_pubscreen]);
    const screen = ib.LockPubScreen(screen_name) orelse {
        _ = Printf(dl, MSG_NOSCREEN, .{});
        return dos.RETURN_FAIL;
    };
    defer ib.UnlockPubScreen(null, screen);

    // The pages shown and the way back through them, which are larger
    // than a stack is to be asked for.
    const session: *Session = @ptrCast(@alignCast(sys.AllocVec(@sizeOf(Session), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse {
        _ = Printf(dl, MSG_NOMEMORY, .{});
        return dos.RETURN_FAIL;
    }));
    defer sys.FreeVec(session);
    // Cleared, it is a session with nothing shown yet and no network.
    session.web.begin(sys, USER_AGENT);
    defer session.web.close();
    session.sys = sys;
    session.dl = dl;
    session.task = sys.FindTask(null);
    session.hook = .{ .fetch = fetchNamed, .release = releaseNamed, .data = session };
    session.fetchFor(true);

    const shown = Shown{ .sys = sys, .dl = dl, .ib = ib, .dt = dt, .ub = ub, .screen = screen, .scale = argv[arg_scale] != 0, .session = session, .typed = string_lib != null };

    // The clipboard, or a file or a page on the web - named, or asked
    // for.
    var unit_name: [8]u8 = @splat(0);
    var chosen: [264]u8 = @splat(0);
    var object: *Object = undefined;
    if (argv[arg_clip] != 0) {
        const unit: *const i32 = @ptrFromInt(argv[arg_clip]);
        const name = writeNumber(&unit_name, @max(unit.*, 0));
        object = makeObject(dl, dt, session, name, dtc.DTST_CLIPBOARD, shown.scale) orelse {
            var why: [128]u8 = @splat(0);
            _ = Printf(dl, MSG_NOOBJECT, .{ name, faultText(dl, &why) });
            return dos.RETURN_FAIL;
        };
    } else {
        const name = fileWanted(al, @ptrFromInt(argv[arg_file]), &chosen) orelse return dos.RETURN_WARN;
        var length: usize = 0;
        while (name[length] != 0) length += 1;
        if (!session.next.take(name[0..length])) {
            _ = Printf(dl, MSG_NOOBJECT, .{ name, "the name is too long" });
            return dos.RETURN_FAIL;
        }
        object = shown.load(&session.next) orelse {
            if (session.next.web) {
                _ = Printf(dl, MSG_NOOBJECT, .{ name, @as([*:0]const u8, @ptrCast(&session.web.why)) });
            } else {
                var why: [128]u8 = @splat(0);
                _ = Printf(dl, MSG_NOOBJECT, .{ name, faultText(dl, &why) });
            }
            return dos.RETURN_FAIL;
        };
        session.now = session.next;
    }
    var place: ?Place = null;
    while (true) {
        switch (shown.show(object, &place)) {
            .done => |code| return code,
            .next => |next| object = next,
        }
    }
}

/// A file or a clipboard unit opened as a data type object; null with
/// IoErr saying why.
fn makeObject(dl: *DosBase, dt: *DataTypesBase, session: *Session, name: [*:0]const u8, source: u32, scale: bool) ?*Object {
    // A file says where it is from its volume on, which is what the
    // names in it are read against wherever MultiView was started.
    const whole = if (source == dtc.DTST_FILE) wholeName(dl, name, &session.address) else false;
    // The window is titled with the file's own name, not the path it
    // was reached by: a drawer name that fills the title bar tells a
    // person nothing they did not just type. A class whose contents name
    // themselves - a page's title - says so instead.
    return dt.NewDTObjectA(@ptrCast(name), &[_]TagItem{
        .{ .tag = dtc.DTA_SourceType, .data = source },
        .{ .tag = if (whole) dtc.DTA_SourceAddress else utility.TAG_IGNORE, .data = @intFromPtr(session.address.name()) },
        .{ .tag = dtc.DTA_FetchHook, .data = @intFromPtr(&session.hook) },
        .{ .tag = dtc.DTA_Title, .data = @intFromPtr(dl.FilePart(name)) },
        .{ .tag = gc.GA_ID, .data = ID_OBJECT },
        // The object lays itself out on a process of its own, so the
        // numbers the bars need are not right until it says so. It says
        // so as an IDCMP message, which is the only way a program hears
        // from a gadget it did not ask anything of.
        .{ .tag = icc.ICA_TARGET, .data = icc.ICTARGET_IDCMP },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{ .tag = if (scale) pic.PDTA_Scale else utility.TAG_IGNORE, .data = 1 },
        // An animation plays as soon as it is shown; anything else
        // passes this by.
        .{ .tag = dtc.DTA_Immediate, .data = 1 },
        .{},
    });
}

/// Bytes fetched from the web opened as a data type object, titled with
/// their address until they name themselves. `file` is what they would
/// be called as a file, the end of their address: when it says what they
/// are - `README.md` - it decides, and otherwise what they hold does.
fn memoryObject(dt: *DataTypesBase, session: *Session, bytes: []const u8, file: ?[*:0]const u8, address: [*:0]const u8, scale: bool) ?*Object {
    return dt.NewDTObjectA(@ptrCast(file), &[_]TagItem{
        .{ .tag = dtc.DTA_SourceType, .data = dtc.DTST_MEMORY },
        .{ .tag = dtc.DTA_Handle, .data = @intFromPtr(bytes.ptr) },
        .{ .tag = dtc.DTA_SourceSize, .data = bytes.len },
        .{ .tag = dtc.DTA_SourceAddress, .data = @intFromPtr(address) },
        .{ .tag = dtc.DTA_FetchHook, .data = @intFromPtr(&session.hook) },
        .{ .tag = dtc.DTA_Title, .data = @intFromPtr(address) },
        .{ .tag = gc.GA_ID, .data = ID_OBJECT },
        .{ .tag = icc.ICA_TARGET, .data = icc.ICTARGET_IDCMP },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{ .tag = if (scale) pic.PDTA_Scale else utility.TAG_IGNORE, .data = 1 },
        .{ .tag = dtc.DTA_Immediate, .data = 1 },
        .{},
    });
}

/// Where the window was, for the next one, and how large when the next
/// is a link's page, which takes the size it was read at.
const Place = struct { left: i32, top: i32, width: i32 = 0, height: i32 = 0 };

/// What showing an object came to: the program done, with its return
/// code, or another object to show in its place.
const Outcome = union(enum) { done: i32, next: *Object };

/// How many pages back are kept.
const back_most = 16;
/// The longest name of a place on a page that is gone to.
const place_most = 255;

/// A page left by a link: where it came from, and how far down it was.
const Visit = struct { where: links.Location, top: i32 };

/// What is done once a page shown is laid out.
const Arrival = enum { none, place, top };

/// The pages a window shows, and the way back through them.
const Session = struct {
    /// The page shown, and the next one, while it is being opened.
    now: links.Location = .{},
    next: links.Location = .{},
    /// The pages left, the last the most recent.
    back: [back_most]Visit = undefined,
    back_count: usize = 0,
    /// Where on the page being shown it is to be: a place's name, or a
    /// top it was left at.
    arrival: Arrival = .none,
    arrive_place: [place_most + 1]u8 = @splat(0),
    arrive_top: i32 = 0,
    web: fetch.Web,
    /// How an object fetches what it names (`DTA_FetchHook`), and
    /// whether it still may: only while its window is there to show it.
    hook: dtc.FetchHook,
    fetching: bool = true,
    /// A file's whole name, as an object is told where it came from.
    address: links.Location = .{},
    sys: *ExecBase,
    dl: *DosBase,
    /// MultiView's own task: the one whose sockets `web` uses.
    task: ?*exec.Task,

    /// What objects ask for fetched, or no longer.
    fn fetchFor(session: *Session, on: bool) void {
        @atomicStore(bool, &session.fetching, on, .release);
    }

    /// The page shown remembered, `top` down, before another is gone to;
    /// the oldest forgotten when there are as many as are kept.
    fn remember(session: *Session, top: i32) void {
        if (session.back_count == back_most) {
            for (0..back_most - 1) |k| session.back[k] = session.back[k + 1];
            session.back_count -= 1;
        }
        session.back[session.back_count] = .{ .where = session.now, .top = top };
        session.back_count += 1;
    }

    /// The place on the next page to be gone to once it is laid out.
    fn arriveAt(session: *Session, place: []const u8) void {
        if (place.len == 0 or place.len > place_most) {
            session.arrival = .none;
            return;
        }
        @memcpy(session.arrive_place[0..place.len], place);
        session.arrive_place[place.len] = 0;
        session.arrival = .place;
    }
};

/// What every window is shown with.
const Shown = struct {
    sys: *ExecBase,
    dl: *DosBase,
    ib: *IntuitionBase,
    dt: *DataTypesBase,
    ub: *UtilityBase,
    screen: *intuition.Screen,
    scale: bool,
    session: *Session,
    /// Whether the window has a line to type an address in: string.gadget
    /// was opened.
    typed: bool,

    /// `object` in a window - where the last one was, when there was one
    /// - until the window is closed, or a link pressed or a file dropped
    /// on it leads to something to be shown instead. The object is the
    /// window's from here on.
    fn show(shown: *const Shown, object: *Object, place: *?Place) Outcome {
        const ib = shown.ib;
        const dl = shown.dl;
        const dt = shown.dt;
        // From here on the object is the layout's child, and a layout
        // disposes of what is in it: this program disposes of the object
        // itself only while it is still in no layout.
        const field = addressField(shown);
        const layout = build(ib, field, object) orelse {
            dt.DisposeDTObject(object);
            _ = Printf(dl, MSG_NOMEMORY, .{});
            return .{ .done = dos.RETURN_FAIL };
        };

        var title_storage: usize = 0;
        _ = ib.GetAttr(dtc.DTA_Title, object, &title_storage);
        const named: [*:0]const u8 = if (title_storage != 0) @ptrFromInt(title_storage) else "MultiView";
        // A picture too large to hold whole is kept smaller, and the title
        // says so: a picture silently shown at half its size would have a
        // person measuring the wrong thing.
        var titled: [320]u8 = @splat(0);
        const title = withShrink(ib, object, named, &titled);

        // Made before the window object, whose bars are made with it as
        // their target; disposed of after it, so no bar is ever left
        // pointing at nothing.
        const model = connect(ib, object) orelse {
            ib.DisposeObject(layout); // and the object in it
            _ = Printf(dl, MSG_NOMEMORY, .{});
            return .{ .done = dos.RETURN_FAIL };
        };
        defer ib.DisposeObject(model); // and the connection in it
        const vert_bar = [_]TagItem{
            .{ .tag = gc.GA_ID, .data = ID_VERT },
            .{ .tag = icc.ICA_TARGET, .data = @intFromPtr(model) },
            .{ .tag = icc.ICA_MAP, .data = @intFromPtr(&vert_map) },
            .{},
        };
        const horiz_bar = [_]TagItem{
            .{ .tag = gc.GA_ID, .data = ID_HORIZ },
            .{ .tag = icc.ICA_TARGET, .data = @intFromPtr(model) },
            .{ .tag = icc.ICA_MAP, .data = @intFromPtr(&horiz_map) },
            .{},
        };

        const at = place.*;
        const sized = if (at) |p| p.width > 0 and p.height > 0 else false;
        const window_object = ib.NewObjectTagList(null, classusr.WINDOWCLASS, &[_]TagItem{
            .{ .tag = wn.WA_Title, .data = @intFromPtr(title) },
            .{ .tag = wn.WA_ScreenTitle, .data = @intFromPtr(SCREEN_TITLE) },
            .{ .tag = wn.WA_PubScreen, .data = @intFromPtr(shown.screen) },
            .{ .tag = if (at != null) wn.WA_Left else utility.TAG_IGNORE, .data = if (at) |p| @bitCast(@as(isize, p.left)) else 0 },
            .{ .tag = if (at != null) wn.WA_Top else utility.TAG_IGNORE, .data = if (at) |p| @bitCast(@as(isize, p.top)) else 0 },
            .{ .tag = if (sized) wn.WA_Width else utility.TAG_IGNORE, .data = if (at) |p| @bitCast(@as(isize, p.width)) else 0 },
            .{ .tag = if (sized) wn.WA_Height else utility.TAG_IGNORE, .data = if (at) |p| @bitCast(@as(isize, p.height)) else 0 },
            // A larger object than the last is moved in from the edge
            // rather than not shown.
            .{ .tag = wn.WA_AutoAdjust, .data = 1 },
            .{ .tag = wn.WA_CloseGadget, .data = 1 },
            .{ .tag = wn.WA_DragBar, .data = 1 },
            .{ .tag = wn.WA_DepthGadget, .data = 1 },
            .{ .tag = wn.WA_SizeGadget, .data = 1 },
            .{ .tag = wn.WA_Activate, .data = 1 },
            .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_IDCMPUPDATE | wn.IDCMP_NEWSIZE },
            .{ .tag = wc.WINDOWA_Layout, .data = @intFromPtr(layout) },
            .{ .tag = wc.WINDOWA_VertScroller, .data = @intFromPtr(&vert_bar) },
            .{ .tag = wc.WINDOWA_HorizScroller, .data = @intFromPtr(&horiz_bar) },
            .{},
        }) orelse {
            ib.DisposeObject(layout); // and the object in it
            _ = Printf(dl, MSG_NOMEMORY, .{});
            return .{ .done = dos.RETURN_FAIL };
        };
        // The window, and with it the layout, the bars and the object: a
        // layout disposes of what is in it, and a data type object gives
        // its kind back when it goes, so this is the whole of it.
        defer ib.DisposeObject(window_object);
        // What the object asks for is fetched while its window is there,
        // and no longer once it is to go: it goes without waiting for
        // every picture it still wants. The next object, made meanwhile,
        // has fetched what it wants to be made; it fetches the rest once
        // it is shown.
        shown.session.fetchFor(true);
        defer shown.session.fetchFor(false);

        var open = wc.WmOpen{};
        if (ib.SendMessage(window_object, @ptrCast(&open)) == 0) {
            _ = Printf(dl, MSG_NOWINDOW, .{});
            return .{ .done = dos.RETURN_FAIL };
        }
        var window_ptr: usize = 0;
        _ = ib.GetAttr(wc.WINDOWA_Window, window_object, &window_ptr);
        const window: *intuition.Window = @ptrFromInt(window_ptr);
        var vert: usize = 0;
        var horiz: usize = 0;
        _ = ib.GetAttr(wc.WINDOWA_VertScroller, window_object, &vert);
        _ = ib.GetAttr(wc.WINDOWA_HorizScroller, window_object, &horiz);
        const made = Bars{ .vert = @ptrFromInt(vert), .horiz = @ptrFromInt(horiz) };
        // Where the window was, for the next one, while it is still open:
        // and as large, for a page a link led to.
        var keep_size = false;
        defer place.* = .{
            .left = windowAttr(ib, window, wn.WA_Left),
            .top = windowAttr(ib, window, wn.WA_Top),
            .width = if (keep_size) windowAttr(ib, window, wn.WA_Width) else 0,
            .height = if (keep_size) windowAttr(ib, window, wn.WA_Height) else 0,
        };
        // Files let go on the window, while the desktop runs; taken off
        // its list before the window closes.
        var target: sdk.anvil.DropTarget = .{};
        target.add(shown.sys, window);
        defer target.remove();
        // What the object already knows, put into the bars. From here on
        // each IDCMPUPDATE puts in what its new layout worked out.
        followObject(ib, made, object, window);

        var code: u32 = 0;
        var handle = wc.WmHandleInput{ .code = &code };
        while (true) {
            const got = ib.WaitIMsg(window, target.signal() | exec.SIGBREAKF_CTRL_C);
            if (got & exec.SIGBREAKF_CTRL_C != 0) return .{ .done = dos.RETURN_WARN };
            if (got & target.signal() != 0) {
                if (shown.dropped(&target, window, object)) |next| return .{ .next = next };
            }
            // Everything waiting is taken first and answered once.
            //
            // A resize on its own is nothing to this program: the object
            // lays itself out again because intuition told it to. What is
            // this program's is what the object reports when that has
            // finished - the numbers go into the bars and the object is
            // drawn again - and doing that once for a batch says as much as
            // doing it for every message in it, which, since each drawing
            // takes about as long as a step of a drag does, is what kept
            // the program behind the pointer instead of level with it.
            var draw = false;
            while (true) {
                const word = ib.SendMessage(window_object, @ptrCast(&handle));
                if (word == wc.WMHI_LASTMSG) break;
                switch (word & wc.WMHI_CLASSMASK) {
                    wc.WMHI_CLOSEWINDOW => return .{ .done = dos.RETURN_OK },
                    // The object finished laying itself out on a process of
                    // its own: its numbers are right only now, and what is
                    // on the screen was drawn from the layout before it.
                    wc.WMHI_IDCMPUPDATE => draw = true,
                    // A press let go on the object: on a link, it is
                    // followed.
                    wc.WMHI_GADGETUP => switch (word & wc.WMHI_GADGETMASK) {
                        ID_OBJECT => if (shown.follow(object, window)) |next| {
                            keep_size = true;
                            return .{ .next = next };
                        },
                        // Return in the address: where it says gone to.
                        ID_ADDRESS => if (field != null and (code == raw_return or code == raw_enter)) {
                            if (shown.goTo(field.?, object, window)) |next| {
                                keep_size = true;
                                return .{ .next = next };
                            }
                        },
                        else => {},
                    },
                    wc.WMHI_VANILLAKEY => switch (word & wc.WMHI_KEYMASK) {
                        27 => return .{ .done = dos.RETURN_OK },
                        ' ' => pause(dt, object, window),
                        KEY_ADDRESS => if (field) |line| {
                            _ = ib.ActivateGadget(line, window, null);
                        },
                        KEY_BACK => if (shown.goBack(object, window, made)) |next| {
                            keep_size = true;
                            return .{ .next = next };
                        },
                        else => {},
                    },
                    else => {},
                }
            }
            if (draw) {
                // A page that is to be shown somewhere down is put there
                // once it has been laid out for the window: not before,
                // as where anything is is not known until then.
                if (shown.session.arrival != .none and laidOut(ib, object)) shown.arrive(object, window);
                followObject(ib, made, object, window);
                dt.RefreshDTObjectA(object, window, null, null);
            }
        }
    }

    /// The page at `where` opened: a file, or a page fetched from the
    /// web, after which `where` names where it came from. Null when it
    /// could not be.
    fn load(shown: *const Shown, where: *links.Location) ?*Object {
        if (!where.web) return makeObject(shown.dl, shown.dt, shown.session, where.name(), dtc.DTST_FILE, shown.scale);
        const bytes = shown.session.web.fetch(shown.dl, where) orelse return null;
        defer shown.sys.FreeVec(bytes.ptr);
        var called: [dos.path_max + 1]u8 = undefined;
        const file = links.fileOf(shown.ub, where.slice(), &called);
        return memoryObject(shown.dt, shown.session, bytes, if (file.len > 0) file.ptr else null, where.name(), shown.scale);
    }

    /// The page at `where` opened while the window waits, with the busy
    /// pointer up; said why in a requester when it could not be.
    fn loadWaiting(shown: *const Shown, window: *intuition.Window, where: *links.Location) ?*Object {
        shown.ib.SetWindowPointerA(window, &[_]TagItem{ .{ .tag = wn.WA_BusyPointer, .data = 1 }, .{} });
        const made = shown.load(where);
        if (made == null) {
            var why: [128]u8 = @splat(0);
            const said: [*:0]const u8 = if (where.web) @ptrCast(&shown.session.web.why) else faultText(shown.dl, &why);
            shown.ib.SetWindowPointerA(window, null);
            shown.tell(window, where.slice(), said);
        }
        return made;
    }

    /// Where a link, or a file let go on the window, would have led, and
    /// why it does not, in a requester on the window; it waits for OK.
    fn tell(shown: *const Shown, window: *intuition.Window, where: []const u8, why: [*:0]const u8) void {
        comptime exec.checkFormat(MSG_NOWHERE, struct { [*:0]const u8, [*:0]const u8 });
        var short: [shown_most + 1]u8 = undefined;
        const easy = intuition.requesters.EasyStruct{ .title = COMMAND_NAME, .text_format = MSG_NOWHERE, .gadget_format = MSG_OK };
        const args = [_]usize{ @intFromPtr(shortened(where, &short)), @intFromPtr(why) };
        _ = shown.ib.EasyRequestArgs(window, &easy, null, &args);
    }

    /// The link the press was let go on followed: a place on this page
    /// scrolled to, or the page it leads to opened, to be shown in place
    /// of this one.
    fn follow(shown: *const Shown, object: *Object, window: *intuition.Window) ?*Object {
        const session = shown.session;
        const link = pressedLink(shown.ib, object) orelse return null;
        if (postedForm(shown, object)) |form| {
            defer shown.sys.FreeVec(form.body.ptr);
            return shown.post(window, link, &form, ask(shown.ib, object, dtc.DTA_TopVert));
        }
        return shown.lead(object, window, link, &session.now);
    }

    /// What the address line says gone to, as a link is: an address on
    /// the web, a file, a place on this page. Read as it is, not against
    /// the page shown; one with no scheme whose first part names a host
    /// and that is no file is on the web, by `https://`.
    fn goTo(shown: *const Shown, field: *Object, object: *Object, window: *intuition.Window) ?*Object {
        var at: usize = 0;
        _ = shown.ib.GetAttr(gc.STRINGA_TextVal, field, &at);
        const given: [*:0]const u8 = if (at != 0) @ptrFromInt(at) else "";
        var end: usize = 0;
        while (given[end] != 0) end += 1;
        var start: usize = 0;
        while (start < end and given[start] == ' ') start += 1;
        while (end > start and given[end - 1] == ' ') end -= 1;
        if (end == start) return null;
        const text = given[start..end];
        // Copied, with `https://` before a host's name: the line's own
        // text is the line's.
        var address: [links.location_most + 1]u8 = undefined;
        const web = shown.isHost(text);
        const prefix: []const u8 = if (web) "https://" else "";
        if (prefix.len + text.len > links.location_most) {
            shown.tell(window, text, WHY_UNREADABLE);
            return null;
        }
        @memcpy(address[0..prefix.len], prefix);
        @memcpy(address[prefix.len..][0..text.len], text);
        // Read against nowhere: as it is written.
        const nowhere: links.Location = .{};
        return shown.lead(object, window, address[0 .. prefix.len + text.len], &nowhere);
    }

    /// Whether `text` is a host's name and a path, with no scheme - its
    /// first part, up to a `/`, `?` or `#`, has a dot and no colon - and
    /// no file is called so.
    fn isHost(shown: *const Shown, text: []const u8) bool {
        var first = text.len;
        for (text, 0..) |byte, k| {
            if (byte == ':') return false;
            if (first == text.len and (byte == '/' or byte == '?' or byte == '#')) first = k;
        }
        const host = text[0..first];
        if (host.len == 0 or host[0] == '.') return false;
        const dot = for (host) |byte| {
            if (byte == '.') break true;
        } else false;
        if (!dot) return false;
        var name: [links.location_most + 1]u8 = undefined;
        if (text.len > links.location_most) return true;
        @memcpy(name[0..text.len], text);
        name[text.len] = 0;
        const lock = shown.dl.Lock(@ptrCast(&name), dos.SHARED_LOCK) orelse return true;
        shown.dl.UnLock(lock);
        return false;
    }

    /// Where `link`, read against `from`, leads gone to: a place on this
    /// page scrolled to, or the page it leads to opened, to be shown in
    /// place of this one; where it leads nowhere, said why in a
    /// requester.
    fn lead(shown: *const Shown, object: *Object, window: *intuition.Window, link: []const u8, from: *const links.Location) ?*Object {
        const session = shown.session;
        const top = ask(shown.ib, object, dtc.DTA_TopVert);
        switch (links.resolve(shown.ub, from, link, &session.next)) {
            .nowhere => |why| shown.tell(window, link, switch (why) {
                .kind => WHY_KIND,
                .unreadable => WHY_UNREADABLE,
            }),
            .here => |name| {
                // `#` and the name, as the requester shows it if there
                // is no such place: the name is what DTM_GOTO is given.
                var goto_name: [place_most + 2]u8 = @splat(0);
                if (name.len > place_most) {
                    shown.tell(window, link, WHY_NO_PLACE);
                    return null;
                }
                goto_name[0] = '#';
                @memcpy(goto_name[1..][0..name.len], name);
                session.remember(top);
                var goto = dtc.DtGoto{ .node_name = @ptrCast(&goto_name[1]) };
                if (shown.dt.DoDTMethodA(object, window, null, @ptrCast(&goto)) == 0) {
                    session.back_count -= 1;
                    shown.tell(window, goto_name[0 .. name.len + 1], WHY_NO_PLACE);
                }
            },
            .there => |name| {
                // The place's name is the old object's, which goes with
                // the window: kept before the next page is opened.
                session.arriveAt(name);
                const next = shown.loadWaiting(window, &session.next) orelse {
                    session.arrival = .none;
                    return null;
                };
                session.remember(top);
                session.now = session.next;
                return next;
            },
        }
        return null;
    }

    /// A form sent with POST to where `link` leads, and the page that
    /// answers opened, to be shown in place of this one; said why in a
    /// requester where it could not be.
    fn post(shown: *const Shown, window: *intuition.Window, link: []const u8, form: *const Form, top: i32) ?*Object {
        const session = shown.session;
        switch (links.resolve(shown.ub, &session.now, link, &session.next)) {
            .nowhere => |why| {
                shown.tell(window, link, switch (why) {
                    .kind => WHY_KIND,
                    .unreadable => WHY_UNREADABLE,
                });
                return null;
            },
            .here => session.next = session.now,
            .there => {},
        }
        if (!session.next.web) {
            shown.tell(window, link, WHY_POST_FILE);
            return null;
        }
        shown.ib.SetWindowPointerA(window, &[_]TagItem{ .{ .tag = wn.WA_BusyPointer, .data = 1 }, .{} });
        const made = made: {
            const bytes = session.web.post(shown.dl, &session.next, form.body, form.content_type[0..form.type_length]) orelse {
                shown.ib.SetWindowPointerA(window, null);
                shown.tell(window, link, @ptrCast(&session.web.why));
                return null;
            };
            defer shown.sys.FreeVec(bytes.ptr);
            var called: [dos.path_max + 1]u8 = undefined;
            const file = links.fileOf(shown.ub, session.next.slice(), &called);
            break :made memoryObject(shown.dt, session, bytes, if (file.len > 0) file.ptr else null, session.next.name(), shown.scale);
        } orelse {
            var why: [128]u8 = @splat(0);
            shown.ib.SetWindowPointerA(window, null);
            shown.tell(window, link, faultText(shown.dl, &why));
            return null;
        };
        session.arrival = .none;
        session.remember(top);
        session.now = session.next;
        return made;
    }

    /// Back where the last link was pressed: on this page, scrolled there;
    /// on another, that page opened, to be shown where it was left.
    fn goBack(shown: *const Shown, object: *Object, window: *intuition.Window, bars: Bars) ?*Object {
        const session = shown.session;
        if (session.back_count == 0) {
            shown.ib.DisplayBeep(shown.screen);
            return null;
        }
        const visit = &session.back[session.back_count - 1];
        if (visit.where.same(&session.now)) {
            session.back_count -= 1;
            scrollTo(shown.ib, object, window, visit.top);
            followObject(shown.ib, bars, object, window);
            shown.dt.RefreshDTObjectA(object, window, null, null);
            return null;
        }
        session.next = visit.where;
        const next = shown.loadWaiting(window, &session.next) orelse return null;
        session.back_count -= 1;
        session.now = session.next;
        session.arrival = .top;
        session.arrive_top = visit.top;
        return next;
    }

    /// The page just laid out put where it is to be: at a place on it, or
    /// as far down as it was left.
    fn arrive(shown: *const Shown, object: *Object, window: *intuition.Window) void {
        const session = shown.session;
        switch (session.arrival) {
            .none => {},
            .place => {
                var goto = dtc.DtGoto{ .node_name = @ptrCast(&session.arrive_place) };
                if (shown.dt.DoDTMethodA(object, window, null, @ptrCast(&goto)) == 0) {
                    var length: usize = 0;
                    while (session.arrive_place[length] != 0) length += 1;
                    session.arrival = .none;
                    shown.tell(window, session.arrive_place[0..length], WHY_NO_PLACE);
                }
            },
            .top => scrollTo(shown.ib, object, window, session.arrive_top),
        }
        session.arrival = .none;
    }

    /// The last file let go on the window opened as an object; null when
    /// none of them could be, each of which says why in a requester. It
    /// is gone to as a link is: Backspace comes back.
    fn dropped(shown: *const Shown, target: *sdk.anvil.DropTarget, window: *intuition.Window, object: *Object) ?*Object {
        const session = shown.session;
        var name: [dos.path_max + 1]u8 = undefined;
        var next: ?*Object = null;
        while (target.next(shown.dl, &name)) |file| {
            if (file.is_drawer) continue;
            const made = makeObject(shown.dl, shown.dt, session, file.name, dtc.DTST_FILE, shown.scale) orelse {
                var why: [128]u8 = @splat(0);
                var length: usize = 0;
                while (file.name[length] != 0) length += 1;
                shown.tell(window, file.name[0..length], faultText(shown.dl, &why));
                continue;
            };
            if (next) |earlier| shown.dt.DisposeDTObject(earlier);
            next = made;
            var length: usize = 0;
            while (file.name[length] != 0) length += 1;
            if (!session.next.take(file.name[0..length])) session.next = .{};
        }
        if (next != null) {
            session.remember(ask(shown.ib, object, dtc.DTA_TopVert));
            session.now = session.next;
            session.arrival = .none;
            shown.ib.ActivateWindow(window);
        }
        return next;
    }
};

/// A form the object sends with POST: its body, copied - the object's
/// own is its until the next press -, and its type.
const Form = struct {
    body: []u8,
    content_type: [256]u8 = @splat(0),
    type_length: usize = 0,
};

/// The form the press let go sent with POST (`DTA_LinkMethod`, since
/// datatypes.library 1.7); null for a link, a GET, or no memory for the
/// body - which is then followed as a link.
fn postedForm(shown: *const Shown, object: *Object) ?Form {
    const ib = shown.ib;
    var storage: usize = 0;
    if (ib.GetAttr(dtc.DTA_LinkMethod, object, &storage) == 0 or storage == 0) return null;
    const method: [*:0]const u8 = @ptrFromInt(storage);
    if (!(method[0] == 'P' and method[1] == 'O' and method[2] == 'S' and method[3] == 'T' and method[4] == 0)) return null;
    var length: usize = 0;
    _ = ib.GetAttr(dtc.DTA_LinkBodyLength, object, &length);
    var bytes: usize = 0;
    _ = ib.GetAttr(dtc.DTA_LinkBody, object, &bytes);
    const memory: [*]u8 = @ptrCast(shown.sys.AllocVec(@max(length, 1), exec.MEMF_ANY) orelse return null);
    if (length > 0 and bytes != 0) {
        const from: [*]const u8 = @ptrFromInt(bytes);
        @memcpy(memory[0..length], from[0..length]);
    } else length = 0;
    var form = Form{ .body = memory[0..length] };
    var typed: usize = 0;
    if (ib.GetAttr(dtc.DTA_LinkType, object, &typed) != 0 and typed != 0) {
        const kind: [*:0]const u8 = @ptrFromInt(typed);
        while (kind[form.type_length] != 0 and form.type_length < form.content_type.len - 1) : (form.type_length += 1) {
            form.content_type[form.type_length] = kind[form.type_length];
        }
    }
    return form;
}

/// The link last pressed in the object, as it writes it: `DTA_Link`, which
/// every class with links answers, or a text.datatype's `TDTA_Link`
/// where the class is older than that. Null where none was pressed.
fn pressedLink(ib: *IntuitionBase, object: *Object) ?[]const u8 {
    for ([_]utility.Tag{ dtc.DTA_Link, tdc.TDTA_Link }) |tag| {
        var storage: usize = 0;
        if (ib.GetAttr(tag, object, &storage) == 0 or storage == 0) continue;
        const pressed: [*:0]const u8 = @ptrFromInt(storage);
        var length: usize = 0;
        while (pressed[length] != 0) length += 1;
        if (length > 0) return pressed[0..length];
    }
    return null;
}

/// `name` as dos names it from its volume on, into `into`: what an
/// object is told it came from, so that what it names is found beside it
/// wherever MultiView was started. False where dos does not know it or
/// it is too long.
fn wholeName(dl: *DosBase, name: [*:0]const u8, into: *links.Location) bool {
    const lock = dl.Lock(name, dos.SHARED_LOCK) orelse return false;
    defer dl.UnLock(lock);
    var buffer: [links.location_most + 1]u8 = undefined;
    if (!dl.NameFromLock(lock, &buffer, buffer.len)) return false;
    var length: usize = 0;
    while (buffer[length] != 0) length += 1;
    return into.take(buffer[0..length]);
}

/// What an object names, fetched for it (`DTA_FetchHook`): a file read
/// whole, a page on the web. Called on the task that makes the object or
/// on the process that lays it out; null once the object's window is to
/// go.
///
/// A socket answers the task that opened bsdsocket.library: on
/// MultiView's own task the session's client fetches it, over the
/// connections it keeps; on another, a client of that task's own, made
/// for the one fetch.
fn fetchNamed(hook: *const dtc.FetchHook, address: [*:0]const u8, length: *usize) callconv(.c) ?[*]const u8 {
    const session: *Session = @ptrCast(@alignCast(hook.data.?));
    if (!@atomicLoad(bool, &session.fetching, .acquire)) return null;
    var size: usize = 0;
    while (address[size] != 0) size += 1;
    if (links.isWeb(address[0..size])) {
        var where: links.Location = .{};
        if (!where.take(address[0..size])) return null;
        const bytes = if (session.sys.FindTask(null) == session.task)
            session.web.fetchNamed(session.dl, &where) orelse return null
        else blk: {
            var own: fetch.Web = undefined;
            own.begin(session.sys, session.web.agent);
            defer own.close();
            break :blk own.fetchNamed(session.dl, &where) orelse return null;
        };
        length.* = bytes.len;
        return bytes.ptr;
    }
    return readFile(session.sys, session.dl, address, length);
}

fn releaseNamed(hook: *const dtc.FetchHook, bytes: [*]const u8, length: usize) callconv(.c) void {
    _ = length;
    const session: *Session = @ptrCast(@alignCast(hook.data.?));
    session.sys.FreeVec(@constCast(bytes));
}

/// A file's bytes in memory of their own, given back with FreeVec; null
/// where it cannot be read.
fn readFile(sys: *ExecBase, dl: *DosBase, name: [*:0]const u8, length: *usize) ?[*]const u8 {
    const file = dl.Open(name, dos.MODE_OLDFILE) orelse return null;
    defer _ = dl.Close(file);
    // dos's Seek answers the old place: to the end, then back.
    _ = dl.Seek(file, 0, dos.OFFSET_END);
    const size = dl.Seek(file, 0, dos.OFFSET_BEGINNING);
    if (size <= 0) return null;
    const bytes: [*]u8 = @ptrCast(sys.AllocVec(@intCast(size), exec.MEMF_ANY) orelse return null);
    if (dl.Read(file, bytes, @intCast(size)) != size) {
        sys.FreeVec(bytes);
        return null;
    }
    length.* = @intCast(size);
    return bytes;
}

/// Whether the object has been laid out for its window: no process is
/// laying it out any more.
fn laidOut(ib: *IntuitionBase, object: *Object) bool {
    var process: usize = 0;
    _ = ib.GetAttr(dtc.DTA_LayoutProc, object, &process);
    return process == 0;
}

/// The object's view moved to start `top` down.
fn scrollTo(ib: *IntuitionBase, object: *Object, window: *intuition.Window, top: i32) void {
    _ = ib.SetGadgetAttrsTagList(object, window, &[_]TagItem{
        .{ .tag = dtc.DTA_TopVert, .data = @bitCast(@as(isize, top)) },
        .{},
    });
}

/// What the object holds paused, or gone on with, if it lists `STM_PAUSE`
/// among what it can be told to do: a program offers what the object
/// says, not what it guesses from the kind of file.
fn pause(dt: *DataTypesBase, object: *Object, window: *intuition.Window) void {
    const methods = dt.GetDTTriggerMethods(object) orelse return;
    var k: usize = 0;
    while (methods[k].label != null) : (k += 1) {
        if (methods[k].method != dtc.STM_PAUSE) continue;
        var trigger = dtc.DtTrigger{ .function = dtc.STM_PAUSE };
        _ = dt.DoDTMethodA(object, window, null, @ptrCast(&trigger));
        return;
    }
}

/// What went wrong, in words. The library answers its own numbers for
/// what it could not do with a file, and dos's for everything else.
fn faultText(dl: *DosBase, into: *[128]u8) [*:0]const u8 {
    const said: [*:0]const u8 = switch (dl.IoErr()) {
        datatypes.DTERROR_UNKNOWN_DATATYPE => "there is no class for this kind of file",
        datatypes.DTERROR_COULDNT_OPEN => "it could not be opened",
        datatypes.DTERROR_COULDNT_OPEN_CLIPBOARD => "the clipboard could not be opened",
        datatypes.DTERROR_UNKNOWN_COMPRESSION => "it is packed in a way this system does not read",
        // What a class says when it asked for memory and did not get
        // it, which for a picture usually means it is larger than this
        // machine can hold.
        datatypes.DTERROR_TOO_LARGE => "it is larger than this machine can hold",
        datatypes.DTERROR_NOT_ENOUGH_DATA => "there is not enough memory for it, or it ends too soon",
        datatypes.DTERROR_INVALID_DATA => "it is not the kind of file it says it is",
        else => {
            _ = dl.Fault(dl.IoErr(), null, into, into.len);
            return @ptrCast(into);
        },
    };
    return said;
}

/// The name, and after it how much the picture was shrunk to fit, when
/// it was. The name alone for anything else.
fn withShrink(ib: *IntuitionBase, object: *Object, name: [*:0]const u8, into: *[320]u8) [*:0]const u8 {
    var by: usize = 1;
    if (ib.GetAttr(pic.PDTA_ShrunkBy, object, &by) == 0 or by <= 1) return name;
    var at: usize = 0;
    while (name[at] != 0 and at + 24 < into.len) : (at += 1) into[at] = name[at];
    const said = switch (by) {
        2 => " (half size)",
        4 => " (quarter size)",
        8 => " (eighth size)",
        else => " (smaller)",
    };
    for (said) |byte| {
        into[at] = byte;
        at += 1;
    }
    into[at] = 0;
    return @ptrCast(into);
}

/// The longest a name or an address is shown in a requester.
const shown_most = 80;

/// `text` as a requester shows it: whole when it is short, and otherwise
/// its start and its end with `...` between - the end of an address or a
/// name is what tells it from the others.
fn shortened(text: []const u8, into: *[shown_most + 1]u8) [*:0]const u8 {
    if (text.len <= shown_most) {
        @memcpy(into[0..text.len], text);
        into[text.len] = 0;
        return @ptrCast(into);
    }
    const head = 40;
    const tail = shown_most - head - 3;
    @memcpy(into[0..head], text[0..head]);
    @memcpy(into[head..][0..3], "...");
    @memcpy(into[head + 3 ..][0..tail], text[text.len - tail ..]);
    into[shown_most] = 0;
    return @ptrCast(into);
}

/// The number as a string, for the clipboard unit a name stands for.
fn writeNumber(into: *[8]u8, value: i32) [*:0]const u8 {
    var digits: [8]u8 = undefined;
    var count: usize = 0;
    var left: u32 = @intCast(value);
    while (true) {
        digits[count] = '0' + @as(u8, @truncate(left % 10));
        count += 1;
        left /= 10;
        if (left == 0) break;
    }
    for (0..count) |i| into[i] = digits[count - 1 - i];
    into[count] = 0;
    return @ptrCast(into);
}
