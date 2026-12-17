// SPDX-License-Identifier: MPL-2.0
//! intuition.library: screens and windows, the input that reaches them,
//! and the object system everything on them is built from.
//!
//! A **class** is a dispatcher (a utility Hook), a superclass and a slice
//! of instance data; an **object** is one block holding the data of each
//! class from rootclass down to its own, with a header in front of the
//! handle; and a **message** is a method ID and whatever that method
//! needs, handed to a class's dispatcher, which passes on what it does not
//! handle to the class it was made from. Fourteen classes are public from
//! the start, and every window border and gadget is made of them.
//!
//! What it builds on is below it in the ROM: layers.library, which gives a
//! window a rectangle of the display, and graphics.library, which draws.
//! Neither knows a window exists; this is the layer that does.
//!
//! Each call is a file of its own in the folder for its area - boopsi/ for
//! the class and object calls, image/, screen/, window/, gadget/, render/
//! and ibase/ - and input/ holds the handler on input.device's chain and
//! the task that acts on it. classes/ holds the classes, one file each.
//! The jump table is intuition_lvo.zig, the ROM tag and init
//! intuition_init.zig, the base intuition_base.zig. This file holds the
//! names the rest of the kernel reaches the library by, and the tests of
//! calls working together. Its functions are `sdk/fd/intuition_lib.fd` and
//! its types `sdk/libs/intuition/`.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const utility = sdk.utility;
const graphics = sdk.graphics;
const intuition = sdk.intuition;
const Class = intuition.Class;
const Object = intuition.Object;
const Msg = intuition.Msg;
const TagItem = utility.TagItem;

/// intuition.library's base (intuition_base.zig).
const intuition_base = @import("intuition_base.zig");
/// intuition.library's ROM tag and init routine (intuition_init.zig).
const intuition_init = @import("intuition_init.zig");

// The tag is an export in .resident, found there by its address; this
// keeps it in whatever is built from intuition.library.
comptime {
    _ = &intuition_init.intuition_library_tag;
}

/// The library's base, for the modules that keep a pointer to it.
pub const IntuitionBase = intuition_base.IntuitionBase;
/// What the library is on exec's list as.
pub const LIBRARY_NAME = intuition_init.LIBRARY_NAME;
/// The ROM tag, for the host tests that make the library from it.
pub const intuition_library_tag = intuition_init.intuition_library_tag;

// --- tests (host: ./zig build test) -----------------------------------------

const testing = std.testing;
const _window = @import("window/_window.zig");
const _kscreen = @import("screen/_screen.zig");
const _gadget = @import("gadget/_gadget.zig");
const _input = @import("input/_input.zig");
const _follow = @import("screen/_follow.zig");
const _plain = @import("screen/_plain.zig");
const _menus = @import("input/menus.zig");
const _menu_area = @import("menu/_menu.zig");
const gadgetclass = @import("classes/gadgetclass.zig");
const groupgclass = @import("classes/groupgclass.zig");
const kexec = @import("../exec/exec.zig");
const kutility = @import("../utility/utility.zig");
const krtg = @import("../rtg/rtg.zig");
const kgraphics = @import("../graphics/graphics.zig");
const klayers = @import("../layers/layers.zig");
const kkeymap = @import("../keymap/keymap.zig");
const kunicode = @import("../unicode/unicode.zig");
const fake = @import("../rtg_driver/fakeboard/fakeboard.zig");
const classusr = intuition.classusr;
const ic = intuition.imageclass;

test {
    _ = @import("intuition_base.zig");
    _ = @import("intuition_init.zig");
    _ = @import("intuition_lvo.zig");
    _ = @import("style/gadgetstylestate.zig");
    _ = @import("boopsi/_boopsi.zig");
    _ = @import("boopsi/addclass.zig");
    _ = @import("boopsi/coercemessage.zig");
    _ = @import("boopsi/disposeobject.zig");
    _ = @import("boopsi/findclass.zig");
    _ = @import("boopsi/freeclass.zig");
    _ = @import("boopsi/getattr.zig");
    _ = @import("boopsi/lockclasslist.zig");
    _ = @import("boopsi/makeclass.zig");
    _ = @import("boopsi/newobjecttaglist.zig");
    _ = @import("boopsi/nextobject.zig");
    _ = @import("boopsi/removeclass.zig");
    _ = @import("boopsi/sendmessage.zig");
    _ = @import("boopsi/sendsupermessage.zig");
    _ = @import("boopsi/setattrstaglist.zig");
    _ = @import("boopsi/unlockclasslist.zig");
    _ = @import("image/_image.zig");
    _ = @import("image/drawimage.zig");
    _ = @import("image/drawimagestate.zig");
    _ = @import("image/eraseimage.zig");
    _ = @import("image/pointinimage.zig");
    _ = @import("screen/_screen.zig");
    _ = @import("screen/_move.zig");
    _ = @import("screen/_plain.zig");
    _ = @import("screen/_mode.zig");
    _ = @import("screen/closescreen.zig");
    _ = @import("screen/freescreendrawinfo.zig");
    _ = @import("screen/getscreenattrs.zig");
    _ = @import("screen/getscreendrawinfo.zig");
    _ = @import("screen/lockpubscreen.zig");
    _ = @import("screen/openscreentaglist.zig");
    _ = @import("screen/screentoback.zig");
    _ = @import("screen/screentofront.zig");
    _ = @import("screen/screentoboard.zig");
    _ = @import("screen/getdeskplace.zig");
    _ = @import("screen/unlockpubscreen.zig");
    _ = @import("window/_window.zig");
    _ = @import("window/activatewindow.zig");
    _ = @import("window/beginrefresh.zig");
    _ = @import("window/changewindowbox.zig");
    _ = @import("window/closewindow.zig");
    _ = @import("window/endrefresh.zig");
    _ = @import("window/getwindowattrs.zig");
    _ = @import("window/modifyidcmp.zig");
    _ = @import("window/movewindow.zig");
    _ = @import("window/openwindowtaglist.zig");
    _ = @import("window/refreshwindowframe.zig");
    _ = @import("window/sizewindow.zig");
    _ = @import("window/windowtoback.zig");
    _ = @import("window/windowtofront.zig");
    _ = @import("window/zipwindow.zig");
    _ = @import("window/setwindowtitles.zig");
    _ = @import("window/windowlimits.zig");
    _ = @import("gadget/ongadget.zig");
    _ = @import("gadget/offgadget.zig");
    _ = @import("request/easyrequestargs.zig");
    _ = @import("request/buildeasyrequestargs.zig");
    _ = @import("request/sysreqhandler.zig");
    _ = @import("request/freesysrequest.zig");
    _ = @import("request/_request.zig");
    _ = @import("render/_render.zig");
    _ = @import("gadget/_gadget.zig");
    _ = @import("gadget/addglist.zig");
    _ = @import("gadget/obtaingirport.zig");
    _ = @import("gadget/refreshglist.zig");
    _ = @import("gadget/releasegirport.zig");
    _ = @import("gadget/removeglist.zig");
    _ = @import("gadget/setgadgetattrstaglist.zig");
    _ = @import("render/drawborder.zig");
    _ = @import("render/intuitextlength.zig");
    _ = @import("render/printitext.zig");
    _ = @import("ibase/lockibase.zig");
    _ = @import("ibase/unlockibase.zig");
    _ = @import("input/_input.zig");
    _ = @import("classes/buttongclass.zig");
    _ = @import("classes/draw.zig");
    _ = @import("classes/fillrectclass.zig");
    _ = @import("classes/frameiclass.zig");
    _ = @import("classes/frbuttonclass.zig");
    _ = @import("classes/gadgetclass.zig");
    _ = @import("classes/groupgclass.zig");
    _ = @import("classes/icclass.zig");
    _ = @import("classes/imageclass.zig");
    _ = @import("classes/itexticlass.zig");
    _ = @import("classes/modelclass.zig");
    _ = @import("classes/propgclass.zig");
    _ = @import("classes/rootclass.zig");
    _ = @import("classes/strgclass.zig");
    _ = @import("classes/sysiclass.zig");
    _ = @import("menu/_menu.zig");
    _ = @import("menu/setmenustrip.zig");
    _ = @import("menu/clearmenustrip.zig");
    _ = @import("menu/resetmenustrip.zig");
    _ = @import("menu/itemaddress.zig");
    _ = @import("menu/onmenu.zig");
    _ = @import("menu/offmenu.zig");
    _ = @import("menu/lendmenus.zig");
    _ = @import("input/menus.zig");
    _ = @import("input/verify.zig");
    _ = @import("gadget/activategadget.zig");
    _ = @import("gadget/dogadgetmethoda.zig");
    _ = @import("requester/_requester.zig");
    _ = @import("requester/initrequester.zig");
    _ = @import("requester/request.zig");
    _ = @import("requester/endrequest.zig");
    _ = @import("requester/setdmrequest.zig");
    _ = @import("requester/cleardmrequest.zig");
    _ = @import("request/autorequesttaglist.zig");
    _ = @import("request/buildsysrequesttaglist.zig");
    _ = @import("input/doubleclick.zig");
}

/// exec on its test RAM, and every library this one stands on.
pub fn setUp() !*IntuitionBase {
    try kexec.setUp();
    _ = try kunicode.makeForTests();
    _ = kexec.InitResident(kexec.SysBase, &kutility.utility_library_tag, null) orelse return error.NoUtility;
    _ = kexec.InitResident(kexec.SysBase, &krtg.rtg_library_tag, null) orelse return error.NoRtg;
    _ = kexec.InitResident(kexec.SysBase, &kgraphics.graphics_library_tag, null) orelse return error.NoGraphics;
    _ = kexec.InitResident(kexec.SysBase, &klayers.layers_library_tag, null) orelse return error.NoLayers;
    _ = kexec.InitResident(kexec.SysBase, &kkeymap.keymap_library_tag, null) orelse return error.NoKeymap;
    const made = kexec.InitResident(kexec.SysBase, &intuition_library_tag, null) orelse return error.NoIntuition;
    const ib: *IntuitionBase = @fieldParentPtr("lib", @as(*exec.Library, @ptrCast(@alignCast(made))));
    // The tests' displays are 64 by 40 and laid out for the 8-row font.
    ib.font_height = 8;
    return ib;
}

/// Nothing here expunges itself, so the test gives back every class, every
/// open and every library.
pub fn tearDown(ib: *IntuitionBase) !void {
    try testing.expect(ib.iface().FreeClass(ib.pointer_class));
    try testing.expect(ib.iface().FreeClass(ib.window_class));
    try testing.expect(ib.iface().FreeClass(ib.layout_class));
    try testing.expect(ib.iface().FreeClass(ib.string_class));
    try testing.expect(ib.iface().FreeClass(ib.itext_class));
    try testing.expect(ib.iface().FreeClass(ib.fillrect_class));
    try testing.expect(ib.iface().FreeClass(ib.group_class));
    try testing.expect(ib.iface().FreeClass(ib.frbutton_class));
    try testing.expect(ib.iface().FreeClass(ib.prop_class));
    try testing.expect(ib.iface().FreeClass(ib.button_class));
    try testing.expect(ib.iface().FreeClass(ib.gadget_class));
    try testing.expect(ib.iface().FreeClass(ib.sys_class));
    try testing.expect(ib.iface().FreeClass(ib.frame_class));
    try testing.expect(ib.iface().FreeClass(ib.model_class));
    try testing.expect(ib.iface().FreeClass(ib.ic_class));
    try testing.expect(ib.iface().FreeClass(ib.image_class));
    try testing.expect(ib.iface().FreeClass(ib.root_class));

    const gb: *kgraphics.GraphicsBase = @ptrCast(@alignCast(ib.graphics_base));
    const lb: *klayers.LayersBase = @ptrCast(@alignCast(ib.layers_base));
    const rb: *krtg.RtgBase = @ptrCast(@alignCast(gb.rtg_base));
    const ub: *kutility.UtilityBase = @ptrCast(@alignCast(ib.utility_base));

    @import("misc/_misc.zig").close(ib);
    if (ib.rtg_base) |opened| kexec.CloseLibrary(kexec.SysBase, @ptrCast(@alignCast(opened)));
    const kb: *kkeymap.KeymapBase = @ptrCast(@alignCast(ib.keymap_base.?));
    kexec.CloseLibrary(kexec.SysBase, &kb.lib);
    kexec.Remove(kexec.SysBase, &kb.lib.node);
    kexec.freeLibraryMemory(kexec.SysBase, &kb.lib);

    kexec.CloseLibrary(kexec.SysBase, @ptrCast(@alignCast(ib.unicode_base)));
    kexec.CloseLibrary(kexec.SysBase, &lb.lib);
    kexec.CloseLibrary(kexec.SysBase, &gb.lib);
    kexec.CloseLibrary(kexec.SysBase, &ub.lib);
    kexec.Remove(kexec.SysBase, &ib.lib.node);
    kexec.freeLibraryMemory(kexec.SysBase, &ib.lib);

    kexec.CloseLibrary(kexec.SysBase, &rb.lib);
    kexec.CloseLibrary(kexec.SysBase, &gb.lib);
    kexec.CloseLibrary(kexec.SysBase, &ub.lib);
    kexec.Remove(kexec.SysBase, &lb.lib.node);
    kexec.freeLibraryMemory(kexec.SysBase, &lb.lib);

    kgraphics.freeOwnedForTests(gb);
    kexec.CloseLibrary(kexec.SysBase, &rb.lib);
    kexec.CloseLibrary(kexec.SysBase, &ub.lib);
    kexec.Remove(kexec.SysBase, &gb.lib.node);
    kexec.freeLibraryMemory(kexec.SysBase, &gb.lib);

    kexec.CloseLibrary(kexec.SysBase, &ub.lib);
    kexec.Remove(kexec.SysBase, &rb.lib.node);
    kexec.freeLibraryMemory(kexec.SysBase, &rb.lib);

    kutility.freeForTests(ub);
    try kexec.expectNoLeaks();
}

test "intuition.library: made from its tag, with its classes public" {
    const ib = try setUp();
    defer kexec.deinit();

    try testing.expectEqualStrings(LIBRARY_NAME, ib.lib.name());
    try testing.expectEqual(@as(u16, intuition_init.LIBRARY_REVISION), ib.lib.revision);
    try testing.expectEqual(ib.root_class.?, ib.iface().FindClass(classusr.ROOTCLASS).?);
    try testing.expectEqual(ib.image_class.?, ib.iface().FindClass(classusr.IMAGECLASS).?);
    try testing.expect(ib.iface().FindClass("nosuchclass") == null);

    try testing.expectEqual(ib.ic_class.?, ib.iface().FindClass(classusr.ICCLASS).?);
    try testing.expectEqual(ib.model_class.?, ib.iface().FindClass(classusr.MODELCLASS).?);

    // imageclass and icclass are made from rootclass, which they hold
    // there; modelclass from icclass.
    try testing.expectEqual(ib.root_class.?, ib.image_class.?.super.?);
    try testing.expectEqual(ib.root_class.?, ib.ic_class.?.super.?);
    try testing.expectEqual(ib.ic_class.?, ib.model_class.?.super.?);
    // gadgetclass is made from rootclass too, and buttongclass from it.
    try testing.expectEqual(ib.gadget_class.?, ib.iface().FindClass(classusr.GADGETCLASS).?);
    try testing.expectEqual(ib.button_class.?, ib.iface().FindClass(classusr.BUTTONGCLASS).?);
    try testing.expectEqual(ib.root_class.?, ib.gadget_class.?.super.?);
    try testing.expectEqual(ib.gadget_class.?, ib.button_class.?.super.?);
    try testing.expectEqual(@as(u32, 5), ib.root_class.?.subclass_count);
    try testing.expect(ib.root_class.?.super == null);

    // And the rest of them, each from the one it is a kind of.
    try testing.expectEqual(ib.prop_class.?, ib.iface().FindClass(classusr.PROPGCLASS).?);
    try testing.expectEqual(ib.frbutton_class.?, ib.iface().FindClass(classusr.FRBUTTONCLASS).?);
    try testing.expectEqual(ib.group_class.?, ib.iface().FindClass(classusr.GROUPGCLASS).?);
    try testing.expectEqual(ib.fillrect_class.?, ib.iface().FindClass(classusr.FILLRECTCLASS).?);
    try testing.expectEqual(ib.itext_class.?, ib.iface().FindClass(classusr.ITEXTICLASS).?);
    try testing.expectEqual(ib.gadget_class.?, ib.prop_class.?.super.?);
    try testing.expectEqual(ib.button_class.?, ib.frbutton_class.?.super.?);
    try testing.expectEqual(ib.gadget_class.?, ib.group_class.?.super.?);
    try testing.expectEqual(ib.image_class.?, ib.fillrect_class.?.super.?);
    try testing.expectEqual(ib.image_class.?, ib.itext_class.?.super.?);
    try testing.expectEqual(ib.string_class.?, ib.iface().FindClass(classusr.STRGCLASS).?);
    try testing.expectEqual(ib.gadget_class.?, ib.string_class.?.super.?);
    try testing.expectEqual(ib.layout_class.?, ib.iface().FindClass(classusr.LAYOUTGCLASS).?);
    try testing.expectEqual(ib.group_class.?, ib.layout_class.?.super.?);
    try testing.expectEqual(ib.window_class.?, ib.iface().FindClass(classusr.WINDOWCLASS).?);
    try testing.expectEqual(ib.root_class.?, ib.window_class.?.super.?);
    try testing.expectEqual(ib.pointer_class.?, ib.iface().FindClass(classusr.POINTERCLASS).?);
    try testing.expectEqual(ib.root_class.?, ib.pointer_class.?.super.?);

    try testing.expectEqual(&ib.lib, kexec.OpenLibrary(kexec.SysBase, LIBRARY_NAME, intuition_init.LIBRARY_VERSION).?);
    kexec.CloseLibrary(kexec.SysBase, &ib.lib);
    try testing.expect(intuition_base.expunge(&ib.lib) == null);

    try tearDown(ib);
}

/// A proportional font for the system-font test: two glyphs of two widths.
const proportional_spec = graphics.fontimage.Spec{
    .height = 8,
    .baseline = 6,
    .x_size = 4,
    .default_char = 'i',
    .glyphs = &.{
        .{ .code = 'i', .advance = 2, .width = 1, .rows = 1, .pixels = &.{0x80} },
        .{ .code = 'm', .advance = 6, .width = 5, .rows = 1, .pixels = &.{0xF8} },
    },
};
const proportional_image: [graphics.fontimage.imageSize(proportional_spec)]u8 align(4) = graphics.fontimage.build(proportional_spec);

test "the system's fonts: pospaz until set, set for what opens next, and a fixed font that is fixed" {
    const ib = try setUp();
    defer kexec.deinit();
    const it = ib.iface();
    const gb = ib.graphics_base;
    const sf = sdk.intuition.screens;

    // Nothing set: pospaz at intuition's height, for each.
    const rom = it.OpenSystemFont(sf.SYSFONT_FIXED).?;
    try testing.expectEqual(@as(u16, @intCast(ib.font_height)), rom.image.height);
    gb.CloseFont(rom);

    // Set: pospaz 16 for screens, 8 for the rest; each held by intuition,
    // so the caller closes its own.
    const sixteen = gb.OpenFont(&.{ .name = graphics.POSPAZNAME, .y_size = 16 }).?;
    const eight = gb.OpenFont(&.{ .name = graphics.POSPAZNAME, .y_size = 8 }).?;
    try testing.expect(it.SetSystemFonts(sixteen, eight, eight));
    gb.CloseFont(sixteen);
    gb.CloseFont(eight);
    const screen_font = it.OpenSystemFont(sf.SYSFONT_SCREEN).?;
    try testing.expectEqual(@as(u16, 16), screen_font.image.height);
    gb.CloseFont(screen_font);
    try testing.expectEqual(@as(u32, 1), sixteen.open_count);

    // A proportional font is no console's: refused, nothing changes.
    var prop = graphics.TextFont{ .node = .{ .name = "prop.font" }, .image = @ptrCast(&proportional_image) };
    try testing.expect(gb.AddFont(&prop));
    try testing.expect(!it.SetSystemFonts(null, null, &prop));
    try testing.expect(it.SetSystemFonts(null, &prop, null));
    const text = it.OpenSystemFont(sf.SYSFONT_DEFAULT).?;
    try testing.expectEqual(&prop, text);
    gb.CloseFont(text);

    // Back to pospaz, and every open given back.
    try testing.expect(it.SetSystemFonts(null, null, null));
    try testing.expectEqual(@as(u32, 0), sixteen.open_count);
    try testing.expectEqual(@as(u32, 0), prop.open_count);
    try testing.expect(gb.RemFont(&prop));
    try tearDown(ib);
}

test "MakeClass: names, superclasses, offsets, and FreeClass waits for the last user" {
    const ib = try setUp();
    defer kexec.deinit();

    // A name taken, and a superclass that is not there.
    try testing.expect(ib.iface().MakeClass(classusr.IMAGECLASS, classusr.ROOTCLASS, null, 4) == null);
    try testing.expect(ib.iface().MakeClass("mine", "nosuchclass", null, 4) == null);

    // A private class made from imageclass by name: its data starts past
    // imageclass's, rounded up to 8. imageclass already has subclasses of
    // this library's own, so its count is watched from where it starts.
    const image_subclasses = ib.image_class.?.subclass_count;
    const private = ib.iface().MakeClass(null, classusr.IMAGECLASS, null, 3).?;
    try testing.expect(private.id == null);
    try testing.expectEqual(ib.image_class.?, private.super.?);
    try testing.expectEqual(@as(u32, 0), private.inst_offset % 8);
    try testing.expect(private.inst_offset >= ib.image_class.?.inst_offset + ib.image_class.?.inst_size);
    try testing.expectEqual(image_subclasses + 1, ib.image_class.?.subclass_count);

    // A private class cannot be made public; it is used by pointer.
    ib.iface().AddClass(private);
    try testing.expectEqual(@as(u32, 0), private.flags & intuition.classes.CLF_INLIST);

    // A class made from the private one, by pointer, holds it.
    const below = ib.iface().MakeClass("belowclass", null, private, 0).?;
    ib.iface().AddClass(below);
    try testing.expectEqual(below, ib.iface().FindClass("belowclass").?);
    try testing.expect(!ib.iface().FreeClass(private));

    // Freeing takes it off the list whatever happens; this one goes.
    try testing.expect(ib.iface().FreeClass(below));
    try testing.expect(ib.iface().FindClass("belowclass") == null);
    try testing.expectEqual(@as(u32, 0), private.subclass_count);
    try testing.expect(ib.iface().FreeClass(private));
    try testing.expectEqual(image_subclasses, ib.image_class.?.subclass_count);
    try testing.expect(ib.iface().FreeClass(null));

    try tearDown(ib);
}

/// A subclass of rootclass with a counter in each object: OM_NEW passes
/// up first and then sets its own part from the tags; OM_SET and OM_GET
/// are its own; everything else goes up.
const Counter = extern struct { value: u32, messages: u32 };
const COUNTER_Value = utility.TAG_USER + 1;

fn counterDispatch(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const cl: *Class = @ptrCast(hook);
    const ib: *IntuitionBase = @ptrFromInt(cl.user_data);
    const msg: *Msg = @ptrCast(@alignCast(message.?));
    const o: ?*Object = @ptrCast(object);
    switch (msg.method_id) {
        classusr.OM_NEW => {
            const made = ib.iface().SendSuperMessage(cl, o, msg);
            if (made == 0) return 0;
            const data = intuition.instData(Counter, cl, @ptrFromInt(made));
            const new: *classusr.OpSet = @ptrCast(@alignCast(msg));
            data.value = @intCast(ib.utility_base.GetTagData(COUNTER_Value, 7, new.attr_list));
            return made;
        },
        classusr.OM_SET => {
            const data = intuition.instData(Counter, cl, o.?);
            const set: *classusr.OpSet = @ptrCast(@alignCast(msg));
            data.value = @intCast(ib.utility_base.GetTagData(COUNTER_Value, data.value, set.attr_list));
            data.messages += 1;
            return 1;
        },
        classusr.OM_GET => {
            const get: *classusr.OpGet = @ptrCast(@alignCast(msg));
            if (get.attr_id != COUNTER_Value) return 0;
            get.storage.* = intuition.instData(Counter, cl, o.?).value;
            return 1;
        },
        else => return ib.iface().SendSuperMessage(cl, o, msg),
    }
}

test "objects: made by pointer and by name, set, read, counted and freed" {
    const ib = try setUp();
    defer kexec.deinit();

    const cl = ib.iface().MakeClass("counterclass", classusr.ROOTCLASS, null, @sizeOf(Counter)).?;
    cl.dispatcher.entry = &counterDispatch;
    cl.user_data = @intFromPtr(ib);

    // Not public yet: by name there is nothing, by pointer there is.
    try testing.expect(ib.iface().NewObjectTagList(null, "counterclass", null) == null);
    const first = ib.iface().NewObjectTagList(cl, null, null).?;
    try testing.expectEqual(cl, intuition.objectClass(first));
    try testing.expectEqual(@as(u32, 7), intuition.instData(Counter, cl, first).value);

    ib.iface().AddClass(cl);
    const tags = [_]TagItem{ .{ .tag = COUNTER_Value, .data = 42 }, .{} };
    const second = ib.iface().NewObjectTagList(null, "counterclass", &tags).?;
    try testing.expectEqual(@as(u32, 2), cl.object_count);

    // Set and read back through the library's calls.
    var got: usize = 0;
    try testing.expectEqual(@as(u32, 1), ib.iface().GetAttr(COUNTER_Value, second, &got));
    try testing.expectEqual(@as(usize, 42), got);
    const change = [_]TagItem{ .{ .tag = COUNTER_Value, .data = 9 }, .{} };
    try testing.expectEqual(@as(u32, 1), ib.iface().SetAttrsTagList(second, &change));
    try testing.expectEqual(@as(u32, 1), ib.iface().GetAttr(COUNTER_Value, second, &got));
    try testing.expectEqual(@as(usize, 9), got);
    // An attribute nobody knows reaches rootclass, which answers 0.
    try testing.expectEqual(@as(u32, 0), ib.iface().GetAttr(utility.TAG_USER + 99, second, &got));

    // Null objects are harmless everywhere.
    try testing.expectEqual(@as(u32, 0), ib.iface().SetAttrsTagList(null, &change));
    ib.iface().DisposeObject(null);

    // A class with objects stays, off the list; the last dispose lets it go.
    try testing.expect(!ib.iface().FreeClass(cl));
    try testing.expectEqual(@as(u32, 0), cl.flags & intuition.classes.CLF_INLIST);
    ib.iface().DisposeObject(first);
    ib.iface().DisposeObject(second);
    try testing.expectEqual(@as(u32, 0), cl.object_count);
    // Every count change took the class list and gave it back.
    try testing.expectEqual(@as(u16, 0), ib.class_lock.nestCount());
    try testing.expect(ib.iface().FreeClass(cl));

    try tearDown(ib);
}

test "OM_ADDTAIL, NextObject and OM_REMOVE: a list of objects, emptied while walked" {
    const ib = try setUp();
    defer kexec.deinit();

    var members: exec.MinList = .{};
    members.init();
    var made: [3]*Object = undefined;
    for (&made) |*o| {
        o.* = ib.iface().NewObjectTagList(null, classusr.IMAGECLASS, null).?;
        var add = classusr.OpAddTail{ .method_id = classusr.OM_ADDTAIL, .list = &members };
        try testing.expectEqual(@as(usize, 1), ib.iface().SendMessage(o.*, @ptrCast(&add)));
    }

    var at = members.head;
    var seen: usize = 0;
    while (ib.iface().NextObject(&at)) |o| : (seen += 1) {
        try testing.expectEqual(made[seen], o);
        var remove = Msg{ .method_id = classusr.OM_REMOVE };
        _ = ib.iface().SendMessage(o, &remove);
        ib.iface().DisposeObject(o);
    }
    try testing.expectEqual(@as(usize, 3), seen);
    try testing.expect(members.isEmpty());
    try testing.expectEqual(@as(u32, 0), ib.image_class.?.object_count);

    try tearDown(ib);
}

test "imageclass: attributes, hit tests, and a shape drawn in its pens" {
    const ib = try setUp();
    defer kexec.deinit();
    const gb = ib.graphics_base;

    // An eight-by-two shape: the top row alternate pixels, the bottom row
    // all clear.
    const shape = [_]u8{ 0b1010_1010, 0b0000_0000 };
    const red = graphics.penRGB(255, 0, 0);
    const tags = [_]TagItem{
        .{ .tag = ic.IA_Left, .data = 2 },
        .{ .tag = ic.IA_Top, .data = 1 },
        .{ .tag = ic.IA_Width, .data = 8 },
        .{ .tag = ic.IA_Height, .data = 2 },
        .{ .tag = ic.IA_FGPen, .data = red },
        .{ .tag = ic.IA_Data, .data = @intFromPtr(&shape) },
        .{},
    };
    const image = ib.iface().NewObjectTagList(null, classusr.IMAGECLASS, &tags).?;

    // Read back, the pointer included, and the default for what was not
    // given.
    var got: usize = 0;
    try testing.expectEqual(@as(u32, 1), ib.iface().GetAttr(ic.IA_Width, image, &got));
    try testing.expectEqual(@as(usize, 8), got);
    try testing.expectEqual(@as(u32, 1), ib.iface().GetAttr(ic.IA_Data, image, &got));
    try testing.expectEqual(@intFromPtr(&shape), got);
    got = 0;
    try testing.expectEqual(@as(u32, 1), ib.iface().GetAttr(ic.IA_BGPen, image, &got));
    try testing.expectEqual(@as(usize, 0), got);

    // A hit test is the box; a frame test the message's size at its corner.
    var hit = ic.ImpHitTest{ .method_id = ic.IM_HITTEST, .point = .{ .x = 9, .y = 2 } };
    try testing.expectEqual(@as(usize, 1), ib.iface().SendMessage(image, @ptrCast(&hit)));
    hit.point = .{ .x = 10, .y = 2 };
    try testing.expectEqual(@as(usize, 0), ib.iface().SendMessage(image, @ptrCast(&hit)));
    hit = .{ .method_id = ic.IM_HITFRAME, .point = .{ .x = 20, .y = 2 }, .dimensions = .{ .width = 30, .height = 5 } };
    try testing.expectEqual(@as(usize, 1), ib.iface().SendMessage(image, @ptrCast(&hit)));

    // A RastPort on sixteen by four pixels of memory, blue all over.
    var pixels: [16 * 4]u32 = @splat(0xFF0000FF);
    var surface = sdk.rtg.Surface{
        .pixels = @ptrCast(&pixels),
        .width = 16,
        .height = 4,
        .pitch = 16 * 4,
        .size_bytes = @sizeOf(@TypeOf(pixels)),
        .format = .bgra32,
    };
    const on = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(0, 255, 0) },
        .{ .tag = graphics.RPTAG_BPen, .data = graphics.penRGB(1, 2, 3) },
        .{},
    };
    const rp = gb.CreateRastPortTagList(&on).?;

    // Drawn at an offset of one across: set bits red, clear bits left
    // alone, since the background pen is transparent.
    var draw = ic.ImpDraw{ .method_id = ic.IM_DRAW, .rast_port = rp, .offset = .{ .x = 1, .y = 0 } };
    try testing.expectEqual(@as(usize, 1), ib.iface().SendMessage(image, @ptrCast(&draw)));
    for (0..8) |i| {
        const want: u32 = if (i % 2 == 0) 0xFFFF0000 else 0xFF0000FF;
        try testing.expectEqual(want, pixels[1 * 16 + 3 + i]);
        try testing.expectEqual(@as(u32, 0xFF0000FF), pixels[2 * 16 + 3 + i]);
    }
    try testing.expectEqual(@as(u32, 0xFF0000FF), pixels[1 * 16 + 2]);

    // The RastPort is as it was.
    var apen: u32 = 0;
    const ask = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = @intFromPtr(&apen) }, .{} };
    gb.GetRPAttrs(rp, &ask);
    try testing.expectEqual(graphics.penRGB(0, 255, 0), apen);

    // With a background pen, the clear bits take it - drawn through
    // IM_DRAWFRAME, which draws as IM_DRAW.
    const white = [_]TagItem{ .{ .tag = ic.IA_BGPen, .data = graphics.penRGB(255, 255, 255) }, .{} };
    try testing.expectEqual(@as(u32, 1), ib.iface().SetAttrsTagList(image, &white));
    draw.method_id = ic.IM_DRAWFRAME;
    try testing.expectEqual(@as(usize, 1), ib.iface().SendMessage(image, @ptrCast(&draw)));
    try testing.expectEqual(@as(u32, 0xFFFFFFFF), pixels[1 * 16 + 4]);
    try testing.expectEqual(@as(u32, 0xFFFFFFFF), pixels[2 * 16 + 3]);

    // Erased: the box in the RastPort's own background pen.
    var erase = ic.ImpErase{ .method_id = ic.IM_ERASE, .rast_port = rp, .offset = .{ .x = 1, .y = 0 } };
    try testing.expectEqual(@as(usize, 1), ib.iface().SendMessage(image, @ptrCast(&erase)));
    try testing.expectEqual(graphics.penRGB(1, 2, 3), pixels[1 * 16 + 3]);
    try testing.expectEqual(graphics.penRGB(1, 2, 3), pixels[2 * 16 + 10]);
    try testing.expectEqual(@as(u32, 0xFF0000FF), pixels[2 * 16 + 11]);

    // Anything imageclass does not know goes to rootclass: 0.
    var frame = Msg{ .method_id = ic.IM_FRAMEBOX };
    try testing.expectEqual(@as(usize, 0), ib.iface().SendMessage(image, &frame));

    ib.iface().DisposeObject(image);
    gb.FreeRastPort(rp);
    try tearDown(ib);
}

/// A subclass of rootclass that counts the updates it is sent and keeps
/// the last value of one tag - a target and a member for the tests.
const Recorder = extern struct { updates: u32, last: usize };
const REC_Value = utility.TAG_USER + 10;
const SLIDER_Position = utility.TAG_USER + 11;

fn recorderDispatch(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const cl: *Class = @ptrCast(hook);
    const ib: *IntuitionBase = @ptrFromInt(cl.user_data);
    const msg: *Msg = @ptrCast(@alignCast(message.?));
    const o: ?*Object = @ptrCast(object);
    if (msg.method_id != classusr.OM_UPDATE) return ib.iface().SendSuperMessage(cl, o, msg);
    const up: *classusr.OpUpdate = @ptrCast(@alignCast(msg));
    const r = intuition.instData(Recorder, cl, o.?);
    r.updates += 1;
    r.last = ib.utility_base.GetTagData(REC_Value, r.last, up.attr_list);
    return 1;
}

fn recorderClass(ib: *IntuitionBase) *Class {
    const cl = ib.iface().MakeClass(null, classusr.ROOTCLASS, null, @sizeOf(Recorder)).?;
    cl.dispatcher.entry = &recorderDispatch;
    cl.user_data = @intFromPtr(ib);
    return cl;
}

fn notify(ib: *IntuitionBase, o: *Object, tags: [*]const TagItem) void {
    var msg = classusr.OpUpdate{ .method_id = classusr.OM_NOTIFY, .attr_list = tags };
    _ = ib.iface().SendMessage(o, @ptrCast(&msg));
}

test "icclass: passes updates to its target through its map, and stops a loop" {
    const ib = try setUp();
    defer kexec.deinit();
    const icc = intuition.icclass;
    const rec_class = recorderClass(ib);
    const target = ib.iface().NewObjectTagList(rec_class, null, null).?;

    // The sender says "position", the target listens for "value".
    const map = [_]TagItem{ .{ .tag = SLIDER_Position, .data = REC_Value }, .{} };
    const make = [_]TagItem{
        .{ .tag = icc.ICA_TARGET, .data = @intFromPtr(target) },
        .{ .tag = icc.ICA_MAP, .data = @intFromPtr(&map) },
        .{},
    };
    const link = ib.iface().NewObjectTagList(null, classusr.ICCLASS, &make).?;
    const said = [_]TagItem{ .{ .tag = SLIDER_Position, .data = 5 }, .{} };
    notify(ib, link, &said);
    const r = intuition.instData(Recorder, rec_class, target);
    try testing.expectEqual(@as(u32, 1), r.updates);
    try testing.expectEqual(@as(usize, 5), r.last);
    // The sender's own list is as it sent it.
    try testing.expectEqual(SLIDER_Position, said[0].tag);

    // The target and the map are not read back.
    var got: usize = 0;
    try testing.expectEqual(@as(u32, 0), ib.iface().GetAttr(icc.ICA_TARGET, link, &got));

    // No target passes nothing on.
    const none = [_]TagItem{ .{ .tag = icc.ICA_TARGET, .data = 0 }, .{} };
    _ = ib.iface().SetAttrsTagList(link, &none);
    notify(ib, link, &said);
    try testing.expectEqual(@as(u32, 1), r.updates);

    // Two connections that are each other's targets: one round, then quiet.
    const other_make = [_]TagItem{ .{ .tag = icc.ICA_TARGET, .data = @intFromPtr(link) }, .{} };
    const other = ib.iface().NewObjectTagList(null, classusr.ICCLASS, &other_make).?;
    const back = [_]TagItem{ .{ .tag = icc.ICA_TARGET, .data = @intFromPtr(other) }, .{} };
    _ = ib.iface().SetAttrsTagList(link, &back);
    notify(ib, link, &said);
    var loop = Msg{ .method_id = icc.ICM_CHECKLOOP };
    try testing.expectEqual(@as(usize, 0), ib.iface().SendMessage(link, &loop));
    try testing.expectEqual(@as(usize, 0), ib.iface().SendMessage(other, &loop));

    ib.iface().DisposeObject(other);
    ib.iface().DisposeObject(link);
    ib.iface().DisposeObject(target);
    try testing.expect(ib.iface().FreeClass(rec_class));
    try tearDown(ib);
}

test "modelclass: every member told, then the target; members go with the model" {
    const ib = try setUp();
    defer kexec.deinit();
    const icc = intuition.icclass;
    const rec_class = recorderClass(ib);
    const target = ib.iface().NewObjectTagList(rec_class, null, null).?;
    const first = ib.iface().NewObjectTagList(rec_class, null, null).?;
    const second = ib.iface().NewObjectTagList(rec_class, null, null).?;

    const make = [_]TagItem{ .{ .tag = icc.ICA_TARGET, .data = @intFromPtr(target) }, .{} };
    const model = ib.iface().NewObjectTagList(null, classusr.MODELCLASS, &make).?;
    for ([_]*Object{ first, second }) |member| {
        var add = classusr.OpMember{ .method_id = classusr.OM_ADDMEMBER, .object = member };
        try testing.expectEqual(@as(usize, 1), ib.iface().SendMessage(model, @ptrCast(&add)));
    }

    const said = [_]TagItem{ .{ .tag = REC_Value, .data = 42 }, .{} };
    notify(ib, model, &said);
    for ([_]*Object{ first, second, target }) |o| {
        const r = intuition.instData(Recorder, rec_class, o);
        try testing.expectEqual(@as(u32, 1), r.updates);
        try testing.expectEqual(@as(usize, 42), r.last);
    }

    // Out of the model, out of the broadcast - and no longer the model's
    // to dispose of.
    var rem = classusr.OpMember{ .method_id = classusr.OM_REMMEMBER, .object = first };
    _ = ib.iface().SendMessage(model, @ptrCast(&rem));
    notify(ib, model, &said);
    try testing.expectEqual(@as(u32, 1), intuition.instData(Recorder, rec_class, first).updates);
    try testing.expectEqual(@as(u32, 2), intuition.instData(Recorder, rec_class, second).updates);

    // The model takes its remaining member with it.
    try testing.expectEqual(@as(u32, 3), rec_class.object_count);
    ib.iface().DisposeObject(model);
    try testing.expectEqual(@as(u32, 2), rec_class.object_count);

    ib.iface().DisposeObject(first);
    ib.iface().DisposeObject(target);
    try testing.expect(ib.iface().FreeClass(rec_class));
    try tearDown(ib);
}

test "DrawImage, EraseImage and PointInImage send the image methods" {
    const ib = try setUp();
    defer kexec.deinit();
    const gb = ib.graphics_base;

    const shape = [_]u8{0b1100_0000};
    const tags = [_]TagItem{
        .{ .tag = ic.IA_Width, .data = 2 },
        .{ .tag = ic.IA_Height, .data = 1 },
        .{ .tag = ic.IA_FGPen, .data = graphics.penRGB(255, 255, 255) },
        .{ .tag = ic.IA_Data, .data = @intFromPtr(&shape) },
        .{},
    };
    const image = ib.iface().NewObjectTagList(null, classusr.IMAGECLASS, &tags).?;

    var pixels: [4 * 2]u32 = @splat(0xFF000000);
    var surface = sdk.rtg.Surface{
        .pixels = @ptrCast(&pixels),
        .width = 4,
        .height = 2,
        .pitch = 4 * 4,
        .size_bytes = @sizeOf(@TypeOf(pixels)),
        .format = .bgra32,
    };
    const on = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_BPen, .data = graphics.penRGB(0, 0, 128) },
        .{},
    };
    const rp = gb.CreateRastPortTagList(&on).?;

    ib.iface().DrawImage(rp, image, 1, 1);
    try testing.expectEqual(@as(u32, 0xFFFFFFFF), pixels[4 + 1]);
    try testing.expectEqual(@as(u32, 0xFFFFFFFF), pixels[4 + 2]);
    try testing.expectEqual(@as(u32, 0xFF000000), pixels[4 + 3]);
    ib.iface().EraseImage(rp, image, 1, 1);
    try testing.expectEqual(graphics.penRGB(0, 0, 128), pixels[4 + 1]);
    try testing.expectEqual(@as(u32, 0xFF000000), pixels[4 + 3]);

    // Null draws nothing and contains everything.
    ib.iface().DrawImage(rp, null, 0, 0);
    try testing.expect(ib.iface().PointInImage(1000, 1000, null));
    try testing.expect(ib.iface().PointInImage(1, 0, image));
    try testing.expect(!ib.iface().PointInImage(2, 0, image));

    ib.iface().DisposeObject(image);
    gb.FreeRastPort(rp);
    try tearDown(ib);
}

/// Whether intuition shows the display of `board` in bands: false while
/// no screen is on it.
fn bandedOn(ib: *IntuitionBase, board: *sdk.rtg.RtgBoard) bool {
    const display = _kscreen.displayOf(ib, board) orelse return false;
    return display.banded;
}

/// A display for the screen tests: the fake board, showing a 64 by 40
/// buffer of its display memory.
const Display = struct {
    state: *fake.State,
    board: *sdk.rtg.RtgBoard,
    bitmap: *sdk.rtg.RtgBitMap,

    fn up(ib: *IntuitionBase) !Display {
        return sized(ib, 64, 40, .rgb565);
    }

    fn sized(ib: *IntuitionBase, width: u32, height: u32, format: sdk.rtg.bitmaps.PixelFormat) !Display {
        const gb: *kgraphics.GraphicsBase = @ptrCast(@alignCast(ib.graphics_base));
        const rb: *sdk.interface.rtg.RtgBase = @ptrCast(@alignCast(gb.rtg_base));
        const state = fake.add(ib.sys_base, rb) orelse return error.NoDriver;
        // The display is the size of the buffer it is brought up with.
        const board = fake.makeDisplay(state, width, height, format) orelse return error.NoBoard;
        const bitmap = rb.AllocBitMap(board, width, height, @intFromEnum(format), sdk.rtg.bitmaps.RTGBMF_DISPLAYABLE) orelse return error.NoBitMap;
        try testing.expectEqual(sdk.rtg.errors.RTGERR_OK, rb.ShowBitMap(board, bitmap));
        return .{ .state = state, .board = board, .bitmap = bitmap };
    }

    fn down(d: Display, ib: *IntuitionBase) void {
        const gb: *kgraphics.GraphicsBase = @ptrCast(@alignCast(ib.graphics_base));
        const rb: *sdk.interface.rtg.RtgBase = @ptrCast(@alignCast(gb.rtg_base));
        rb.FreeBitMap(d.bitmap);
        _ = fake.remove(d.state);
    }

    /// A pixel of what the display shows: the buffer it was brought up
    /// with, or whichever screen's is now in front.
    fn pixel(d: Display, x: usize, y: usize) u16 {
        const shown = d.board.showing orelse d.bitmap;
        const row = shown.pixels.? + y * shown.pitch;
        return @as([*]const u16, @ptrCast(@alignCast(row)))[x];
    }
};

fn screenAttr(ib: *IntuitionBase, s: *intuition.Screen, tag: utility.Tag) usize {
    var value: usize = 0;
    const ask = [_]TagItem{ .{ .tag = tag, .data = @intFromPtr(&value) }, .{} };
    ib.iface().GetScreenAttrs(s, &ask);
    return value;
}

test "screens: none without a display, one to a display, and closed again" {
    const ib = try setUp();
    defer kexec.deinit();
    const sc = intuition.screens;

    var why: u32 = 0;
    const with_code = [_]TagItem{ .{ .tag = sc.SA_ErrorCode, .data = @intFromPtr(&why) }, .{} };
    try testing.expect(ib.iface().OpenScreenTagList(&with_code) == null);
    try testing.expectEqual(sc.OSERR_NOMONITOR, why);

    const display = try Display.up(ib);
    const tags = [_]TagItem{
        .{ .tag = sc.SA_Title, .data = @intFromPtr("Test") },
        .{ .tag = sc.SA_ErrorCode, .data = @intFromPtr(&why) },
        .{},
    };
    const s = ib.iface().OpenScreenTagList(&tags).?;
    try testing.expectEqual(@as(usize, 64), screenAttr(ib, s, sc.SA_Width));
    try testing.expectEqual(@as(usize, 40), screenAttr(ib, s, sc.SA_Height));
    try testing.expectEqual(@as(usize, 16), screenAttr(ib, s, sc.SA_Depth));
    // Pospaz 8, a border above and below, and the trim line.
    try testing.expectEqual(@as(usize, 8 + 2 + 1), screenAttr(ib, s, sc.SA_BarHeight));
    try testing.expect(screenAttr(ib, s, sc.SA_RastPort) != 0);
    try testing.expectEqual(@as(usize, 0), screenAttr(ib, s, sc.SA_PubName));

    // The ground in the background pen, the bar in its fill, the trim line
    // under it - rgb565: grey 0xAAAAAA is 0xAD55, white 0xFFFF, black 0.
    try testing.expectEqual(@as(u16, 0xAD55), display.pixel(10, 30));
    try testing.expectEqual(@as(u16, 0xFFFF), display.pixel(40, 1));
    try testing.expectEqual(@as(u16, 0x0000), display.pixel(20, 10));
    // Some of the title is drawn, in black, somewhere in the bar.
    var ink: usize = 0;
    for (0..40) |x| {
        for (1..9) |y| {
            if (display.pixel(x, y) == 0) ink += 1;
        }
    }
    try testing.expect(ink > 10);

    // The pens, as the DrawInfo hands them out.
    const dri = ib.iface().GetScreenDrawInfo(s);
    try testing.expectEqual(sc.DRI_VERSION, dri.version);
    try testing.expectEqual(graphics.penRGB(0x66, 0x88, 0xBB), dri.pens[sc.FILLPEN]);
    try testing.expectEqual(@as(u32, 16), dri.depth);

    // A second screen: a buffer of its own, in front, and shown.
    const it = ib.iface();
    const first: *_kscreen.Screen = @ptrCast(@alignCast(s));
    try testing.expectEqual(display.bitmap, first.bitmap);
    const two = it.OpenScreenTagList(&[_]TagItem{ .{ .tag = sc.SA_ShowTitle, .data = 0 }, .{} }).?;
    const second: *_kscreen.Screen = @ptrCast(@alignCast(two));
    try testing.expect(second.own_bitmap);
    try testing.expectEqual(second.bitmap, display.board.showing.?);
    // Its ground, with no bar over it.
    try testing.expectEqual(@as(u16, 0xAD55), display.pixel(40, 1));
    // Behind, the first is shown again as it was; forward, the second.
    it.ScreenToBack(two);
    try testing.expectEqual(first.bitmap, display.board.showing.?);
    try testing.expectEqual(@as(u16, 0xFFFF), display.pixel(40, 1));
    it.ScreenDepth(two, sc.SDEPTH_TOFRONT);
    try testing.expectEqual(second.bitmap, display.board.showing.?);
    it.ScreenToFront(s);
    try testing.expectEqual(first.bitmap, display.board.showing.?);
    // One opened behind is not shown; the display's memory holds three.
    const three = it.OpenScreenTagList(&[_]TagItem{ .{ .tag = sc.SA_Behind, .data = 1 }, .{} }).?;
    try testing.expectEqual(first.bitmap, display.board.showing.?);
    // The fourth will not fit. Which room ran out first - the display's
    // for a bitmap, or the system's for the RastPort that goes with it -
    // is not the point and is not fixed: both come out of the one pool
    // the tests run on.
    try testing.expect(it.OpenScreenTagList(&with_code) == null);
    try testing.expect(why == sc.OSERR_NOTAVAILABLE or why == sc.OSERR_NOMEM);
    // Closing the one in front shows the one behind it.
    it.ScreenToFront(two);
    try testing.expect(it.CloseScreen(two));
    try testing.expectEqual(first.bitmap, display.board.showing.?);
    try testing.expect(it.CloseScreen(three));

    try testing.expect(ib.iface().CloseScreen(s));
    try testing.expectEqual(@as(u16, 0), display.pixel(10, 30));
    try testing.expect(ib.iface().CloseScreen(null));
    display.down(ib);
    try tearDown(ib);
}

test "screen buffers: a second buffer drawn and shown, the screen's own again, refused under menus" {
    const ib = try setUp();
    defer kexec.deinit();
    const sc = intuition.screens;
    const it = ib.iface();
    const display = try Display.up(ib);

    const screen = it.OpenScreenTagList(&[_]TagItem{.{}}).?;
    const s: *_kscreen.Screen = @ptrCast(@alignCast(screen));
    const front = it.AllocScreenBuffer(screen, sc.SB_SCREEN_BITMAP).?;
    try testing.expectEqual(s.bitmap, front.bitmap);
    // A copy of what the screen shows: its bar's white is there too.
    const back = it.AllocScreenBuffer(screen, sc.SB_COPY_BITMAP).?;
    try testing.expect(back.bitmap != s.bitmap);

    // Drawn into the back buffer, unseen; shown, it is what the display has.
    @import("screen/_screen.zig").setPen(ib, back.rast_port, graphics.penRGB(0xFF, 0, 0));
    ib.graphics_base.RectFill(back.rast_port, &.{ .min_x = 0, .min_y = 20, .max_x = 64, .max_y = 30 });
    try testing.expectEqual(@as(u16, 0xAD55), display.pixel(10, 25));
    try testing.expect(it.ChangeScreenBuffer(screen, back));
    try testing.expectEqual(back.bitmap, display.board.showing.?);
    try testing.expectEqual(@as(u16, 0xF800), display.pixel(10, 25));
    try testing.expectEqual(@as(u16, 0xFFFF), display.pixel(40, 1));

    // Not while menus are up: they are drawn in the screen's own buffer.
    ib.menu.stage = .shown;
    try testing.expect(!it.ChangeScreenBuffer(screen, front));
    ib.menu.stage = .idle;
    try testing.expect(it.ChangeScreenBuffer(screen, front));
    try testing.expectEqual(s.bitmap, display.board.showing.?);

    // Given back while shown: the screen's own is shown again first.
    try testing.expect(it.ChangeScreenBuffer(screen, back));
    it.FreeScreenBuffer(screen, back);
    try testing.expectEqual(s.bitmap, display.board.showing.?);
    it.FreeScreenBuffer(screen, front);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

/// Paints what it is asked to in red: a screen's own background hook.
fn redGround(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const ib: *IntuitionBase = @ptrCast(@alignCast(hook.data.?));
    const rp: *graphics.RastPort = @ptrCast(object.?);
    const msg: *sdk.layers.BackFillMsg = @ptrCast(@alignCast(message.?));
    _kscreen.setPen(ib, rp, graphics.penRGB(0xFF, 0, 0));
    ib.graphics_base.RectFill(rp, &msg.area);
    return 0;
}

test "screens: the depth gadget in the bar, and the tags a screen opens with or answers" {
    const ib = try setUp();
    defer kexec.deinit();
    const sc = intuition.screens;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.up(ib);

    const one = it.OpenScreenTagList(&[_]TagItem{ .{ .tag = sc.SA_Title, .data = @intFromPtr("One") }, .{} }).?;
    var ground = utility.Hook{ .entry = &redGround, .data = ib };
    const two = it.OpenScreenTagList(&[_]TagItem{
        .{ .tag = sc.SA_BackFill, .data = @intFromPtr(&ground) },
        .{ .tag = sc.SA_DetailPen, .data = graphics.penRGB(1, 2, 3) },
        .{ .tag = sc.SA_BlockPen, .data = graphics.penRGB(4, 5, 6) },
        .{ .tag = sc.SA_PubName, .data = @intFromPtr("Two") },
        .{ .tag = sc.SA_Type, .data = sc.CUSTOMSCREEN },
        .{},
    }).?;
    const first: *_kscreen.Screen = @ptrCast(@alignCast(one));
    const second: *_kscreen.Screen = @ptrCast(@alignCast(two));
    try testing.expectEqual(second.bitmap, display.board.showing.?);
    // Its ground is the hook's; its pens say what they were told; a
    // custom screen with a name is still private.
    try testing.expectEqual(@as(u16, 0xF800), display.pixel(10, 30));
    const dri = it.GetScreenDrawInfo(two);
    try testing.expectEqual(graphics.penRGB(1, 2, 3), dri.pens[sc.DETAILPEN]);
    try testing.expectEqual(graphics.penRGB(4, 5, 6), dri.pens[sc.BLOCKPEN]);
    it.FreeScreenDrawInfo(two, dri);
    try testing.expectEqual(@as(usize, 0), screenAttr(ib, two, sc.SA_PubName));
    try testing.expectEqual(@as(usize, sc.CUSTOMSCREEN), screenAttr(ib, two, sc.SA_Type));

    // The depth gadget at the bar's right end: the one in front goes back.
    try testing.expect(second.depth_image != null);
    const gx: i32 = 63 - 3;
    pointerEvent(ib, ie.IECODE_LBUTTON, gx, 3);
    try testing.expect(second.depth_pressed);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, gx, 3);
    try testing.expect(!second.depth_pressed);
    try testing.expectEqual(first.bitmap, display.board.showing.?);
    // Let go somewhere else, it does nothing.
    pointerEvent(ib, ie.IECODE_LBUTTON, gx, 3);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 10, 30);
    try testing.expectEqual(first.bitmap, display.board.showing.?);
    // And the first, in front now, goes back the same way.
    pointerEvent(ib, ie.IECODE_LBUTTON, gx, 3);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, gx, 3);
    try testing.expectEqual(second.bitmap, display.board.showing.?);
    // Shift sends it to the back as well.
    const shifted: ie.InputEvent = .{ .class = ie.IECLASS_NEWPOINTERPOS, .code = ie.IECODE_LBUTTON, .qualifier = ie.IEQUALIFIER_LSHIFT, .x = gx, .y = 3 };
    _input.handle(ib, &shifted);
    const up: ie.InputEvent = .{ .class = ie.IECLASS_NEWPOINTERPOS, .code = ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, .qualifier = ie.IEQUALIFIER_LSHIFT, .x = gx, .y = 3 };
    _input.handle(ib, &up);
    try testing.expectEqual(first.bitmap, display.board.showing.?);

    // What a program sizes its windows by, and the rest it can read back.
    try testing.expectEqual(@as(usize, 8 + 3), screenAttr(ib, one, sc.SA_WBorTop));
    try testing.expectEqual(@as(usize, 4), screenAttr(ib, one, sc.SA_WBorLeft));
    try testing.expectEqual(@as(usize, 4), screenAttr(ib, one, sc.SA_WBorRight));
    try testing.expectEqual(@as(usize, 2), screenAttr(ib, one, sc.SA_WBorBottom));
    try testing.expectEqual(@as(usize, 1), screenAttr(ib, one, sc.SA_BarVBorder));
    try testing.expectEqual(@as(usize, 5), screenAttr(ib, one, sc.SA_BarHBorder));
    try testing.expectEqualStrings("One", std.mem.span(@as([*:0]const u8, @ptrFromInt(screenAttr(ib, one, sc.SA_DefaultTitle)))));
    try testing.expectEqual(@as(usize, @intCast(gx)), screenAttr(ib, one, sc.SA_MouseX));
    try testing.expectEqual(@as(usize, 3), screenAttr(ib, one, sc.SA_MouseY));
    try testing.expect(it.CloseScreen(two));
    try testing.expect(it.CloseScreen(one));

    // A system font in place of the one given; like the Workbench screen,
    // its pens.
    const given = ib.graphics_base.OpenFont(&.{ .name = graphics.POSPAZNAME, .y_size = 16 }).?;
    defer ib.graphics_base.CloseFont(given);
    const sys_font = it.OpenScreenTagList(&[_]TagItem{
        .{ .tag = sc.SA_Font, .data = @intFromPtr(given) },
        .{ .tag = sc.SA_SysFont, .data = 0 },
        .{},
    }).?;
    try testing.expect(screenAttr(ib, sys_font, sc.SA_Font) != @intFromPtr(given));
    try testing.expect(it.CloseScreen(sys_font));
    const wb = it.LockPubScreen(null).?;
    const like = it.OpenScreenTagList(&[_]TagItem{ .{ .tag = sc.SA_LikeWorkbench, .data = 1 }, .{} }).?;
    const like_s: *_kscreen.Screen = @ptrCast(@alignCast(like));
    const wb_s: *_kscreen.Screen = @ptrCast(@alignCast(wb));
    try testing.expectEqualSlices(graphics.Pen, &wb_s.pens, &like_s.pens);
    try testing.expectEqual(screenAttr(ib, wb, sc.SA_WBorTop), screenAttr(ib, like, sc.SA_WBorTop));
    try testing.expect(it.CloseScreen(like));
    it.UnlockPubScreen(null, wb);
    try testing.expect(it.CloseScreen(wb));

    display.down(ib);
    try tearDown(ib);
}

test "screens: pulled down to show the one behind, by MoveScreen, by tags and by the bar" {
    const ib = try setUp();
    defer kexec.deinit();
    const sc = intuition.screens;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.up(ib);
    const log = &display.state.log;

    const back = it.OpenScreenTagList(&[_]TagItem{.{}}).?;
    const front = it.OpenScreenTagList(&[_]TagItem{.{}}).?;
    const behind: *_kscreen.Screen = @ptrCast(@alignCast(back));
    const ahead: *_kscreen.Screen = @ptrCast(@alignCast(front));
    try testing.expectEqual(ahead.bitmap, display.board.showing.?);
    // One whole buffer so far: the front screen's, from the top.
    try testing.expectEqual(@as(u32, 1), log.band_count);

    // Down by 20: the screen behind above it, each from its own top.
    it.MoveScreen(front, 0, 20);
    try testing.expectEqual(@as(usize, 20), screenAttr(ib, front, sc.SA_Top));
    try testing.expectEqual(@as(u32, 2), log.band_count);
    try testing.expectEqual(behind.shown, log.bands[0].bitmap);
    try testing.expectEqual(@as(u32, 0), log.bands[0].line);
    try testing.expectEqual(ahead.shown, log.bands[1].bitmap);
    try testing.expectEqual(@as(u32, 20), log.bands[1].line);
    try testing.expectEqual(@as(u32, 20), log.bands[1].origin);

    // The one behind pulled down too: above it nothing, a row of its
    // background pen repeated - not its own top shown again.
    it.MoveScreen(back, 0, 10);
    try testing.expectEqual(@as(u32, 3), log.band_count);
    try testing.expectEqual(behind.blank.?, log.bands[0].bitmap);
    try testing.expectEqual(sdk.rtg.RTGBANDF_REPEAT, log.bands[0].flags);
    {
        const blank_row: [*]const u16 = @ptrCast(@alignCast(behind.blank.?.pixels.?));
        const ground_row: [*]const u16 = @ptrCast(@alignCast(behind.bitmap.pixels.? + 30 * behind.bitmap.pitch));
        try testing.expectEqual(ground_row[10], blank_row[10]);
    }
    try testing.expectEqual(behind.shown, log.bands[1].bitmap);
    try testing.expectEqual(@as(u32, 10), log.bands[1].line);
    try testing.expectEqual(@as(u32, 10), log.bands[1].origin);
    it.MoveScreen(back, 0, -10);
    try testing.expectEqual(@as(u32, 2), log.band_count);

    // Never further than its bar stays on the glass, never above the top.
    it.MoveScreen(front, 0, 100);
    try testing.expectEqual(@as(usize, @intCast(40 - ahead.bar_height)), screenAttr(ib, front, sc.SA_Top));
    it.MoveScreen(front, 0, -100);
    try testing.expectEqual(@as(usize, 0), screenAttr(ib, front, sc.SA_Top));
    try testing.expectEqual(ahead.bitmap, display.board.showing.?);
    try testing.expect(!bandedOn(ib, display.board));

    // By tags: where it goes, or how far.
    it.ScreenPositionTagList(front, &[_]TagItem{ .{ .tag = sc.SPOS_Top, .data = 5 }, .{} });
    try testing.expectEqual(@as(usize, 5), screenAttr(ib, front, sc.SA_Top));
    const up_two: isize = -2;
    it.ScreenPositionTagList(front, &[_]TagItem{
        .{ .tag = sc.SPOS_Top, .data = @bitCast(up_two) },
        .{ .tag = sc.SPOS_Relative, .data = 1 },
        .{},
    });
    try testing.expectEqual(@as(usize, 3), screenAttr(ib, front, sc.SA_Top));

    // One that may not be dragged moves only when forced; while it is in
    // front at the top, it is all that is shown.
    const fixed = it.OpenScreenTagList(&[_]TagItem{ .{ .tag = sc.SA_Draggable, .data = 0 }, .{} }).?;
    const fixed_s: *_kscreen.Screen = @ptrCast(@alignCast(fixed));
    try testing.expectEqual(fixed_s.bitmap, display.board.showing.?);
    it.MoveScreen(fixed, 0, 10);
    try testing.expectEqual(@as(usize, 0), screenAttr(ib, fixed, sc.SA_Top));
    it.ScreenPositionTagList(fixed, &[_]TagItem{ .{ .tag = sc.SPOS_Top, .data = 10 }, .{ .tag = sc.SPOS_ForceDrag, .data = 1 }, .{} });
    try testing.expectEqual(@as(usize, 10), screenAttr(ib, fixed, sc.SA_Top));
    try testing.expectEqual(fixed_s.shown, log.bands[log.band_count - 1].bitmap);
    try testing.expect(it.CloseScreen(fixed));
    // The one in front again keeps its place.
    try testing.expectEqual(@as(usize, 3), screenAttr(ib, front, sc.SA_Top));
    try testing.expectEqual(ahead.shown, log.bands[1].bitmap);
    try testing.expectEqual(@as(u32, 3), log.bands[1].line);

    // Dragged by its bar: pressed at line 5, its bar's second line, and
    // let go 10 lines lower. The press lands in its bar, not in the one
    // behind that shows above it.
    pointerEvent(ib, ie.IECODE_LBUTTON, 10, 5);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 10, 15);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 10, 15);
    try testing.expectEqual(@as(usize, 13), screenAttr(ib, front, sc.SA_Top));
    // Coordinates on a screen pulled down are its own.
    try testing.expectEqual(@as(usize, 2), screenAttr(ib, front, sc.SA_MouseY));

    try testing.expect(it.CloseScreen(front));
    try testing.expectEqual(behind.bitmap, display.board.showing.?);
    try testing.expect(it.CloseScreen(back));
    display.down(ib);
    try tearDown(ib);
}

test "screens: a show the board refuses leaves the display in its bands, and the next showing puts it right" {
    const ib = try setUp();
    defer kexec.deinit();
    const sc = intuition.screens;
    const it = ib.iface();
    const display = try Display.up(ib);
    const glass = fake.instanceOf(display.board);

    const back = it.OpenScreenTagList(&[_]TagItem{.{}}).?;
    const front = it.OpenScreenTagList(&[_]TagItem{.{}}).?;
    const ahead: *_kscreen.Screen = @ptrCast(@alignCast(front));
    it.MoveScreen(front, 0, 20);
    try testing.expect(bandedOn(ib, display.board));
    try testing.expectEqual(@as(u32, 2), glass.showing_count);

    // Back to the top, and the board refuses the one buffer: the bands
    // stay up, and are still held to be.
    display.state.show_answer = sdk.rtg.errors.RTGERR_IO;
    it.MoveScreen(front, 0, -20);
    try testing.expectEqual(@as(usize, 0), screenAttr(ib, front, sc.SA_Top));
    try testing.expectEqual(@as(u32, 2), glass.showing_count);
    try testing.expect(bandedOn(ib, display.board));

    // The screens shown again: the front one alone, on both sides.
    _kscreen.showFront(ib, _kscreen.displayOf(ib, display.board).?);
    try testing.expect(!bandedOn(ib, display.board));
    try testing.expectEqual(@as(u32, 1), glass.showing_count);
    try testing.expectEqual(ahead.shown, glass.showing[0].bitmap);
    try testing.expectEqual(ahead.shown, display.board.showing.?);

    // Bands the board refuses, with one buffer up: the front screen
    // alone stays, and nothing is shown a second time.
    const shows = display.state.log.shown;
    display.state.show_answer = sdk.rtg.errors.RTGERR_NO_MEMORY;
    it.MoveScreen(front, 0, 20);
    try testing.expect(!bandedOn(ib, display.board));
    try testing.expectEqual(@as(u32, 1), glass.showing_count);
    // The bands were asked for, once, and nothing after them.
    try testing.expectEqual(shows + 1, display.state.log.shown);

    // Bands the board refuses, with another screen's buffer up: the
    // front screen alone is shown.
    it.ScreenToBack(front);
    try testing.expect(display.board.showing.? != ahead.shown);
    display.state.show_answer = sdk.rtg.errors.RTGERR_NO_MEMORY;
    it.ScreenToFront(front);
    try testing.expect(!bandedOn(ib, display.board));
    try testing.expectEqual(@as(u32, 1), glass.showing_count);
    try testing.expectEqual(ahead.shown, glass.showing[0].bitmap);
    try testing.expectEqual(ahead.shown, display.board.showing.?);

    // Bands the board refuses while other bands are up: the front screen
    // alone is shown in their place.
    it.MoveScreen(front, 0, -5);
    try testing.expect(bandedOn(ib, display.board));
    display.state.show_answer = sdk.rtg.errors.RTGERR_NO_MEMORY;
    it.MoveScreen(front, 0, 5);
    try testing.expect(!bandedOn(ib, display.board));
    try testing.expectEqual(@as(u32, 1), glass.showing_count);
    try testing.expectEqual(ahead.shown, glass.showing[0].bitmap);

    // And where the board refuses the front screen alone as well, the
    // bands that were up stay, and are still held to be.
    it.MoveScreen(front, 0, -5);
    try testing.expect(bandedOn(ib, display.board));
    display.state.show_answer = sdk.rtg.errors.RTGERR_IO;
    display.state.show_refusals = 2;
    it.MoveScreen(front, 0, 5);
    try testing.expect(bandedOn(ib, display.board));
    try testing.expectEqual(@as(u32, 2), glass.showing_count);

    // The next showing that works puts it right.
    it.MoveScreen(front, 0, -20);
    try testing.expect(!bandedOn(ib, display.board));
    try testing.expectEqual(@as(u32, 1), glass.showing_count);
    try testing.expectEqual(ahead.shown, glass.showing[0].bitmap);
    try testing.expect(it.CloseScreen(front));
    try testing.expect(it.CloseScreen(back));
    display.down(ib);
    try tearDown(ib);
}

test "screens: a display whose board is in no mode shows nothing, and the mode shows it again" {
    const ib = try setUp();
    defer kexec.deinit();
    const it = ib.iface();
    const display = try Display.up(ib);
    const screen = it.OpenScreenTagList(&[_]TagItem{.{}}).?;
    const opened: *_kscreen.Screen = @ptrCast(@alignCast(screen));
    const there = _kscreen.displayOf(ib, display.board).?;
    try testing.expectEqual(opened.shown, display.board.showing.?);

    // The board out of its mode, as a driver loaded while screens are up
    // makes it: no lines, and a show it refuses. Nothing is asked of it.
    const height = display.board.info.height;
    display.board.info.height = 0;
    display.state.show_answer = sdk.rtg.errors.RTGERR_IO;
    const shows = display.state.log.shown;
    _kscreen.showFront(ib, there);
    try testing.expectEqual(shows, display.state.log.shown);

    // In its mode again, it shows the front screen.
    display.board.info.height = height;
    display.state.show_answer = sdk.rtg.errors.RTGERR_OK;
    there.banded = true;
    _kscreen.showFront(ib, there);
    try testing.expectEqual(opened.shown, display.board.showing.?);
    try testing.expect(!bandedOn(ib, display.board));
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "DisplayBeep, CurrentTime, TimedDisplayAlert" {
    const ib = try setUp();
    defer kexec.deinit();
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.up(ib);

    const screen = it.OpenScreenTagList(&[_]TagItem{.{}}).?;
    const s: *_kscreen.Screen = @ptrCast(@alignCast(screen));
    // Complemented and back: the picture is as it was.
    const before = display.pixel(10, 30);
    it.DisplayBeep(null);
    try testing.expectEqual(before, display.pixel(10, 30));
    it.DisplayBeep(screen);
    try testing.expectEqual(before, display.pixel(10, 30));
    // Flashed by showing another picture, and back to the screen's own.
    try testing.expectEqual(s.bitmap, display.board.showing.?);

    // The time of the last event handled.
    const tick: ie.InputEvent = .{ .class = ie.IECLASS_TIMER, .time = .{ .secs = 12, .micro = 345 } };
    _input.handle(ib, &tick);
    var seconds: u32 = 0;
    var micros: u32 = 0;
    it.CurrentTime(&seconds, &micros);
    try testing.expectEqual(@as(u32, 12), seconds);
    try testing.expectEqual(@as(u32, 345), micros);

    // No time at all shows nothing; a few frames unanswered come down
    // again, the screen shown as before and the alert's picture given back.
    try testing.expect(!it.TimedDisplayAlert(exec.AT_Recovery, "Nothing", 20, 0));
    try testing.expect(!it.TimedDisplayAlert(exec.AT_Recovery, "Out of time\nTwo lines", 20, 3));
    try testing.expectEqual(s.bitmap, display.board.showing.?);
    try testing.expect(!ib.alert.active);

    // While one is up, a press is its answer and goes nowhere else: the
    // left button yes, the right one no, a touch on the right half no.
    const press = struct {
        fn at(base: *IntuitionBase, code: u32, x: i32) void {
            const e: ie.InputEvent = .{ .class = ie.IECLASS_NEWPOINTERPOS, .code = code, .x = x, .y = 5 };
            _input.handle(base, &e);
        }
    }.at;
    ib.alert = .{ .active = true, .half = 32 };
    press(ib, ie.IECODE_LBUTTON, 10);
    try testing.expectEqual(@import("misc/_misc.zig").Answer.yes, ib.alert.answer);
    ib.alert = .{ .active = true, .half = 32 };
    press(ib, ie.IECODE_RBUTTON, 10);
    try testing.expectEqual(@import("misc/_misc.zig").Answer.no, ib.alert.answer);
    ib.alert = .{ .active = true, .half = 32 };
    press(ib, ie.IECODE_LBUTTON, 40);
    try testing.expectEqual(@import("misc/_misc.zig").Answer.no, ib.alert.answer);
    ib.alert = .{};
    if (_kscreen.displayOf(ib, display.board)) |shown| shown.banded = false;

    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "gadget help: the gadget, the window, or nothing, told as the pointer comes to rest" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.up(ib);

    const button = it.NewObjectTagList(null, intuition.classusr.BUTTONGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 4 },
        .{ .tag = gc.GA_Top, .data = 4 },
        .{ .tag = gc.GA_Width, .data = 10 },
        .{ .tag = gc.GA_Height, .data = 8 },
        .{ .tag = gc.GA_GadgetHelp, .data = 1 },
        .{},
    }).?;
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(button) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_GADGETHELP },
        .{},
    }).?;
    it.HelpControl(w, wn.HC_GADGETHELP);
    // A window joining its group has help on as well.
    const joined = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 48 },
        .{ .tag = wn.WA_Width, .data = 10 },
        .{ .tag = wn.WA_Height, .data = 10 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_HelpGroupWindow, .data = @intFromPtr(w) },
        .{},
    }).?;
    const joined_w: *_window.Window = @ptrCast(@alignCast(joined));
    try testing.expect(joined_w.more_flags & _window.WMF_GADGETHELP != 0);

    const tick = struct {
        fn twice(base: *IntuitionBase) void {
            const e: ie.InputEvent = .{ .class = ie.IECLASS_TIMER };
            _input.handle(base, &e);
            _input.handle(base, &e);
        }
    }.twice;
    var got: [4]intuition.IntuiMessage = undefined;
    // Resting over the gadget: the gadget, with a code of all ones.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 8, 8);
    tick(ib);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_GADGETHELP, got[0].class);
    try testing.expectEqual(@as(?*anyopaque, @ptrCast(button)), got[0].iaddress);
    try testing.expectEqual(@as(u32, 0xFFFF_FFFF), got[0].code);
    // Resting there again: nothing new, nothing sent.
    tick(ib);
    try testing.expectEqual(@as(usize, 0), drainMessages(ib, w, &got));
    // Over the window but no gadget: the window.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 30, 20);
    tick(ib);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(@as(?*anyopaque, @ptrCast(w)), got[0].iaddress);
    // Over no window of the group: a null, to the active window.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 45, 35);
    tick(ib);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(@as(?*anyopaque, null), got[0].iaddress);
    // Off: nothing more.
    it.HelpControl(w, 0);
    try testing.expect(joined_w.more_flags & _window.WMF_GADGETHELP == 0);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 8, 8);
    tick(ib);
    try testing.expectEqual(@as(usize, 0), drainMessages(ib, w, &got));

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(joined);
    it.CloseWindow(w);
    it.DisposeObject(button);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "gadget tags: select render, label image, system gadgets, follow mouse, bounds, GadgetMouse, SYSIA_Pens" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const sc = intuition.screens;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.up(ib);

    const fill = struct {
        fn make(base: *IntuitionBase, pen: graphics.Pen, size: usize) *Object {
            return base.iface().NewObjectTagList(null, classusr.FILLRECTCLASS, &[_]TagItem{
                .{ .tag = ic.IA_Width, .data = size },
                .{ .tag = ic.IA_Height, .data = size },
                .{ .tag = ic.IA_FGPen, .data = pen },
                .{},
            }).?;
        }
    }.make;
    const red = fill(ib, graphics.penRGB(0xFF, 0, 0), 10);
    const green = fill(ib, graphics.penRGB(0, 0xFF, 0), 10);
    const blue = fill(ib, graphics.penRGB(0, 0, 0xFF), 6);

    // A button showing the select render while it is held.
    const button = it.NewObjectTagList(null, classusr.BUTTONGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 4 },
        .{ .tag = gc.GA_Top, .data = 4 },
        .{ .tag = gc.GA_Image, .data = @intFromPtr(red) },
        .{ .tag = gc.GA_SelectRender, .data = @intFromPtr(green) },
        .{ .tag = gc.GA_Highlight, .data = gc.GFLG_GADGHIMAGE },
        .{ .tag = gc.GA_FollowMouse, .data = 1 },
        .{ .tag = gc.GA_GadgetHelp, .data = 1 },
        .{ .tag = gc.GA_Bounds, .data = @intFromPtr(&gc.Box{ .left = 0, .top = 0, .width = 40, .height = 30 }) },
        .{},
    }).?;
    // Two standing for the window's own: a drag bar and a close gadget.
    const drag = it.NewObjectTagList(null, classusr.BUTTONGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 20 },
        .{ .tag = gc.GA_Top, .data = 4 },
        .{ .tag = gc.GA_Width, .data = 10 },
        .{ .tag = gc.GA_Height, .data = 8 },
        .{ .tag = gc.GA_SysGadget, .data = 1 },
        .{ .tag = gc.GA_SysGType, .data = gc.GTYP_WDRAGGING },
        .{ .tag = gc.GA_Previous, .data = @intFromPtr(button) },
        .{},
    }).?;
    const close = it.NewObjectTagList(null, classusr.BUTTONGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 4 },
        .{ .tag = gc.GA_Top, .data = 18 },
        .{ .tag = gc.GA_Width, .data = 8 },
        .{ .tag = gc.GA_Height, .data = 8 },
        .{ .tag = gc.GA_SysGadget, .data = 1 },
        .{ .tag = gc.GA_SysGType, .data = gc.GTYP_CLOSE },
        .{ .tag = gc.GA_Previous, .data = @intFromPtr(drag) },
        .{},
    }).?;
    // GA_Next links as GA_Previous does.
    try testing.expectEqual(@intFromPtr(drag), getAttr(ib, button, gc.GA_Next));

    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(button) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_CLOSEWINDOW | wn.IDCMP_MOUSEMOVE | wn.IDCMP_GADGETHELP },
        .{},
    }).?;
    const win: *_window.Window = @ptrCast(@alignCast(w));
    var got: [8]intuition.IntuiMessage = undefined;

    // Held: the select render; the moves while it is held reach the window.
    try testing.expectEqual(@as(u16, 0xF800), display.pixel(6, 6));
    pointerEvent(ib, ie.IECODE_LBUTTON, 6, 7);
    try testing.expectEqual(@as(u16, 0x07E0), display.pixel(6, 6));
    // Where the pointer is, from the gadget's corner.
    var gi = @import("gadget/_gadget.zig").infoFor(ib, win, button);
    var at = graphics.Point{};
    it.GadgetMouse(button, &gi, &at);
    try testing.expectEqual(@as(i32, 2), at.x);
    try testing.expectEqual(@as(i32, 3), at.y);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 7, 7);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_MOUSEMOVE, got[0].class);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 7, 7);
    try testing.expectEqual(@as(u16, 0xF800), display.pixel(6, 6));
    _ = drainMessages(ib, w, &got);

    // Its bounds reach past its box for gadget help.
    it.HelpControl(w, wn.HC_GADGETHELP);
    const timer_event: ie.InputEvent = .{ .class = ie.IECLASS_TIMER };
    pointerEvent(ib, ie.IECODE_NOBUTTON, 35, 25);
    _input.handle(ib, &timer_event);
    _input.handle(ib, &timer_event);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(@as(?*anyopaque, @ptrCast(button)), got[0].iaddress);
    it.HelpControl(w, 0);

    // The drag gadget drags the window; the close gadget asks to close it.
    pointerEvent(ib, ie.IECODE_LBUTTON, 24, 6);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 29, 9);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 29, 9);
    try testing.expectEqual(@as(usize, 5), windowAttr(ib, w, wn.WA_Left));
    try testing.expectEqual(@as(usize, 3), windowAttr(ib, w, wn.WA_Top));
    _ = drainMessages(ib, w, &got);
    click(ib, 5 + 6, 3 + 20);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_CLOSEWINDOW, got[0].class);

    // A framed button labelled with an image: the image in its middle.
    const labelled = it.NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{
        .{ .tag = gc.GA_LabelImage, .data = @intFromPtr(blue) },
        .{},
    }).?;
    const frame_w: i32 = @intCast(getAttr(ib, labelled, gc.GA_Width));
    try testing.expect(frame_w >= 6);
    const rp: *graphics.RastPort = @ptrFromInt(windowAttr(ib, w, wn.WA_RastPort));
    var render_gi = @import("gadget/_gadget.zig").infoFor(ib, win, labelled);
    var paint = gc.GpRender{ .gadget_info = &render_gi, .rast_port = rp, .redraw = gc.GREDRAW_REDRAW };
    ib.layers_base.LockLayer(win.layer);
    _ = it.SendMessage(labelled, @ptrCast(&paint));
    ib.layers_base.UnlockLayer(win.layer);
    const frame_h: i32 = @intCast(getAttr(ib, labelled, gc.GA_Height));
    try testing.expectEqual(@as(u16, 0x001F), display.pixel(@intCast(5 + @divTrunc(frame_w, 2)), @intCast(3 + @divTrunc(frame_h, 2))));

    // A system image in pens of its own: its ground is their fill pen.
    var pens = _kscreen.default_pens;
    pens[sc.FILLPEN] = graphics.penRGB(0xFF, 0, 0);
    const image = it.NewObjectTagList(ib.sys_class, null, &[_]TagItem{
        .{ .tag = ic.SYSIA_Which, .data = ic.DEPTHIMAGE },
        .{ .tag = ic.SYSIA_Pens, .data = @intFromPtr(&pens) },
        .{},
    }).?;
    ib.layers_base.LockLayer(win.layer);
    it.DrawImageState(rp, image, 10, 10, ic.IDS_NORMAL, null);
    ib.layers_base.UnlockLayer(win.layer);
    var reds: u32 = 0;
    for (15..35) |x| {
        for (14..23) |y| {
            if (display.pixel(x, y) == 0xF800) reds += 1;
        }
    }
    try testing.expect(reds > 10);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    for ([_]*Object{ button, drag, close, labelled, image, red, green, blue }) |o| it.DisposeObject(o);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "ShowTitle: the bar behind a screen-filling backdrop window, and in front of it again" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const it = ib.iface();
    const display = try Display.up(ib);

    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Backdrop, .data = 1 },
        .{},
    }).?;
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    // rgb565: the bar's fill white, the window's ground grey.
    try testing.expectEqual(@as(u16, 0xFFFF), display.pixel(40, 1));
    it.ShowTitle(screen, false);
    try testing.expectEqual(@as(u16, 0xAD55), display.pixel(40, 1));
    it.ShowTitle(screen, true);
    try testing.expectEqual(@as(u16, 0xFFFF), display.pixel(40, 1));

    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "public screens: the default opened on first use, locks keep it open" {
    const ib = try setUp();
    defer kexec.deinit();
    const sc = intuition.screens;
    const display = try Display.up(ib);

    // A name that nobody opened is not opened for the asking.
    try testing.expect(ib.iface().LockPubScreen("Nobody") == null);

    const wb = ib.iface().LockPubScreen(null).?;
    const name: [*:0]const u8 = @ptrFromInt(screenAttr(ib, wb, sc.SA_PubName));
    try testing.expectEqualStrings(sc.WBENCHNAME, std.mem.span(name));
    // Locked twice, once by name and once as the default: the same screen.
    try testing.expectEqual(wb, ib.iface().LockPubScreen(sc.WBENCHNAME).?);

    try testing.expect(!ib.iface().CloseScreen(wb));
    ib.iface().UnlockPubScreen(null, wb);
    try testing.expect(!ib.iface().CloseScreen(wb));
    ib.iface().UnlockPubScreen(sc.WBENCHNAME, null);
    try testing.expect(ib.iface().CloseScreen(wb));

    // A public name is unique, and a long one refused.
    var why: u32 = 0;
    const named = [_]TagItem{
        .{ .tag = sc.SA_PubName, .data = @intFromPtr("Mine") },
        .{ .tag = sc.SA_ShowTitle, .data = 0 },
        .{ .tag = sc.SA_ErrorCode, .data = @intFromPtr(&why) },
        .{},
    };
    const mine = ib.iface().OpenScreenTagList(&named).?;
    try testing.expectEqual(@as(usize, 0), screenAttr(ib, mine, sc.SA_BarHeight));
    // With no title of its own, its bar says its name.
    try testing.expectEqualStrings("Mine", std.mem.span(@as([*:0]const u8, @ptrFromInt(screenAttr(ib, mine, sc.SA_Title)))));
    try testing.expectEqual(screenAttr(ib, mine, sc.SA_PubName), screenAttr(ib, mine, sc.SA_DefaultTitle));
    try testing.expect(ib.iface().OpenScreenTagList(&named) == null);
    try testing.expectEqual(sc.OSERR_PUBNOTUNIQUE, why);
    const long = [_]TagItem{
        .{ .tag = sc.SA_PubName, .data = @intFromPtr("A name much longer than thirty-one characters") },
        .{ .tag = sc.SA_ErrorCode, .data = @intFromPtr(&why) },
        .{},
    };
    try testing.expect(ib.iface().OpenScreenTagList(&long) == null);
    try testing.expectEqual(sc.OSERR_BADNAME, why);
    try testing.expect(ib.iface().CloseScreen(mine));

    display.down(ib);
    try tearDown(ib);
}

test "screens by key: the left command key with M sends the front one back, with N brings the Workbench forward" {
    const ib = try setUp();
    defer kexec.deinit();
    const sc = intuition.screens;
    const wn = intuition.windows;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.up(ib);
    // The keys of M and N on the default keymap.
    const raw_m = 0x37;
    const raw_n = 0x36;

    const wb = it.LockPubScreen(null).?;
    const workbench: *_kscreen.Screen = @ptrCast(@alignCast(wb));
    const two = it.OpenScreenTagList(&[_]TagItem{ .{ .tag = sc.SA_ShowTitle, .data = 0 }, .{} }).?;
    const second: *_kscreen.Screen = @ptrCast(@alignCast(two));
    try testing.expectEqual(second.bitmap, display.board.showing.?);
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_CustomScreen, .data = @intFromPtr(two) },
        .{ .tag = wn.WA_Width, .data = 30 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_RAWKEY },
        .{},
    }).?;
    var got: [4]intuition.IntuiMessage = undefined;

    // Left-Amiga-N: the Workbench screen in front; neither the press nor
    // the release is the window's.
    keyEvent(ib, raw_n, ie.IEQUALIFIER_LCOMMAND);
    keyEvent(ib, raw_n | ie.IECODE_UP_PREFIX, ie.IEQUALIFIER_LCOMMAND);
    try testing.expectEqual(workbench.bitmap, display.board.showing.?);
    try testing.expectEqual(@as(usize, 0), drainMessages(ib, w, &got));
    // M: the one in front to the back, whichever it is.
    keyEvent(ib, raw_m, ie.IEQUALIFIER_LCOMMAND);
    keyEvent(ib, raw_m | ie.IECODE_UP_PREFIX, ie.IEQUALIFIER_LCOMMAND);
    try testing.expectEqual(second.bitmap, display.board.showing.?);
    keyEvent(ib, raw_m, ie.IEQUALIFIER_LCOMMAND);
    try testing.expectEqual(workbench.bitmap, display.board.showing.?);
    // With Shift, to the next monitor: there is none, and it stays.
    keyEvent(ib, raw_m, ie.IEQUALIFIER_LCOMMAND | ie.IEQUALIFIER_LSHIFT);
    try testing.expectEqual(workbench.bitmap, display.board.showing.?);
    try testing.expectEqual(display.board, workbench.display.board);
    try testing.expectEqual(@as(usize, 0), drainMessages(ib, w, &got));
    // A repeat is taken and does nothing.
    keyEvent(ib, raw_m, ie.IEQUALIFIER_LCOMMAND | ie.IEQUALIFIER_REPEAT);
    try testing.expectEqual(workbench.bitmap, display.board.showing.?);
    try testing.expectEqual(@as(usize, 0), drainMessages(ib, w, &got));
    // M alone, M with the right command key and the left one with
    // another key are the window's.
    keyEvent(ib, raw_m, 0);
    keyEvent(ib, raw_m, ie.IEQUALIFIER_RCOMMAND);
    keyEvent(ib, 0x35, ie.IEQUALIFIER_LCOMMAND);
    try testing.expectEqual(@as(usize, 3), drainMessages(ib, w, &got));
    try testing.expectEqual(@as(u32, raw_m), got[0].code);
    try testing.expectEqual(@as(u32, 0x35), got[2].code);
    try testing.expectEqual(workbench.bitmap, display.board.showing.?);

    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(two));
    it.UnlockPubScreen(null, wb);
    try testing.expect(it.CloseScreen(wb));
    display.down(ib);
    try tearDown(ib);
}

test "public screens: private until opened to visitors, the list, the default, and the owner told" {
    const ib = try setUp();
    defer kexec.deinit();
    const sc = intuition.screens;
    const wn = intuition.windows;
    const it = ib.iface();
    const sys = ib.sys_base;
    const display = try Display.up(ib);

    const bit = sys.AllocSignal(-1);
    try testing.expect(bit >= 0);
    defer sys.FreeSignal(bit);
    const mask = @as(u32, 1) << @intCast(bit);
    const mine = it.OpenScreenTagList(&[_]TagItem{
        .{ .tag = sc.SA_PubName, .data = @intFromPtr("Mine") },
        .{ .tag = sc.SA_PubSig, .data = @intCast(bit) },
        .{},
    }).?;

    // Private until its owner says otherwise; then found in any case.
    try testing.expect(it.LockPubScreen("Mine") == null);
    try testing.expectEqual(@as(u32, 1), it.PubScreenStatus(mine, 0));
    try testing.expectEqual(mine, it.LockPubScreen("MINE").?);

    // On the list, with its one visitor.
    {
        const list = it.LockPubScreenList();
        defer it.UnlockPubScreenList();
        const psn: *sc.PubScreenNode = @ptrCast(@alignCast(list.head.?));
        try testing.expectEqualStrings("Mine", std.mem.span(psn.node.name.?));
        try testing.expectEqual(mine, psn.screen);
        try testing.expectEqual(@as(u32, 0), psn.flags);
        try testing.expectEqual(@as(u32, 1), psn.visitor_count);
        try testing.expect(psn.node.succ.?.succ == null);
    }

    // Round and round: the only one comes after itself.
    var name: [32]u8 = undefined;
    try testing.expectEqualStrings("Mine", std.mem.span(it.NextPubScreen(null, &name).?));
    try testing.expectEqualStrings("Mine", std.mem.span(it.NextPubScreen(mine, &name).?));

    // The default: Workbench until chosen, then this one.
    try testing.expect(it.GetDefaultPubScreen(&name) == null);
    try testing.expectEqualStrings(sc.WBENCHNAME, std.mem.span(@as([*:0]const u8, @ptrCast(&name))));
    it.SetDefaultPubScreen("mine");
    try testing.expectEqual(mine, it.GetDefaultPubScreen(&name).?);
    try testing.expectEqualStrings("Mine", std.mem.span(@as([*:0]const u8, @ptrCast(&name))));
    try testing.expectEqual(mine, it.LockPubScreen(null).?);

    // A window opened on it by name is a visitor too, until it closes.
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_PubScreenName, .data = @intFromPtr("Mine") },
        .{ .tag = wn.WA_Width, .data = 20 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{},
    }).?;
    // Visitors keep it public and open.
    try testing.expectEqual(@as(u32, 0), it.PubScreenStatus(mine, sc.PSNF_PRIVATE));
    try testing.expect(!it.CloseScreen(mine));
    _ = sys.SetSignal(0, mask);
    it.UnlockPubScreen(null, mine);
    it.UnlockPubScreen(null, mine);
    try testing.expectEqual(@as(u32, 0), sys.SetSignal(0, 0) & mask);
    // The last visitor goes: the owner is told.
    it.CloseWindow(w);
    try testing.expectEqual(mask, sys.SetSignal(0, mask) & mask);

    // Private again, it is no longer the default.
    try testing.expectEqual(@as(u32, 1), it.PubScreenStatus(mine, sc.PSNF_PRIVATE));
    try testing.expect(it.GetDefaultPubScreen(null) == null);
    try testing.expect(it.LockPubScreen("Mine") == null);

    try testing.expectEqual(@as(u32, 0), it.SetPubScreenModes(sc.POPPUBSCREEN));
    try testing.expectEqual(sc.POPPUBSCREEN, it.SetPubScreenModes(0));

    try testing.expect(it.CloseScreen(mine));
    try testing.expect(it.NextPubScreen(null, &name) == null);
    display.down(ib);
    try tearDown(ib);
}

fn windowAttr(ib: *IntuitionBase, w: *intuition.Window, tag: utility.Tag) usize {
    var value: usize = 0;
    const ask = [_]TagItem{ .{ .tag = tag, .data = @intFromPtr(&value) }, .{} };
    ib.iface().GetWindowAttrs(w, &ask);
    return value;
}

/// A window of 40 by 30 called `title`, on `screen` or on the default one.
fn openTitled(ib: *IntuitionBase, title: [*:0]const u8, screen: ?*intuition.Screen) ?*intuition.Window {
    const wn = intuition.windows;
    const tags = [_]TagItem{
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{ .tag = wn.WA_Title, .data = @intFromPtr(title) },
        .{ .tag = if (screen == null) utility.TAG_IGNORE else wn.WA_CustomScreen, .data = @intFromPtr(screen) },
        .{},
    };
    return ib.iface().OpenWindowTagList(&tags);
}

/// Every message waiting on a window's port, replied, as their classes in
/// the order they came.
fn drainClasses(ib: *IntuitionBase, w: *intuition.Window, out: []u32) usize {
    var n: usize = 0;
    while (ib.iface().GetIMsg(w)) |im| {
        if (n < out.len) out[n] = im.class;
        n += 1;
        ib.iface().ReplyIMsg(im);
    }
    return n;
}

/// A backfill hook that paints one colour and counts what it was asked for.
const Ground = struct {
    var calls: u32 = 0;
    var area: graphics.Rect = .{};
    const pen = graphics.penRGB(0, 255, 0);

    fn paint(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
        const gb: *sdk.interface.graphics.GraphicsBase = @ptrCast(@alignCast(hook.data.?));
        const rp: *graphics.RastPort = @ptrCast(@alignCast(object.?));
        const msg: *graphics.BackFillMsg = @ptrCast(@alignCast(message.?));
        calls += 1;
        area = msg.area;
        const set = [_]TagItem{
            .{ .tag = graphics.RPTAG_APen, .data = pen },
            .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 },
            .{},
        };
        gb.SetRPAttrs(rp, &set);
        gb.RectFill(rp, &msg.area);
        return 0;
    }
};

test "an image erased in a window leaves the window's own ground behind" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const it = ib.iface();
    const gb = ib.graphics_base;
    const display = try Display.up(ib);

    Ground.calls = 0;
    var hook = utility.Hook{ .entry = &Ground.paint, .data = gb };

    // A window that paints its ground itself, and a block pen that is not
    // that ground - so an erase that used the pen and an erase that used
    // the hook cannot be mistaken for one another.
    const wrong = graphics.penRGB(255, 0, 0);
    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_BackFill, .data = @intFromPtr(&hook) },
        .{ .tag = wn.WA_BlockPen, .data = wrong },
        .{},
    }).?;
    try testing.expect(Ground.calls > 0); // it painted the window when it opened

    // An image drawn and then taken off again.
    const image = it.NewObjectTagList(null, classusr.FILLRECTCLASS, &[_]TagItem{
        .{ .tag = ic.IA_Width, .data = 10 },
        .{ .tag = ic.IA_Height, .data = 10 },
        .{ .tag = ic.IA_FGPen, .data = graphics.penRGB(0, 0, 255) },
        .{},
    }).?;
    const plain = it.NewObjectTagList(null, classusr.IMAGECLASS, &[_]TagItem{
        .{ .tag = ic.IA_Width, .data = 10 },
        .{ .tag = ic.IA_Height, .data = 10 },
        .{},
    }).?;
    const rp: *graphics.RastPort = @ptrFromInt(windowAttr(ib, w, wn.WA_RastPort));
    const layer: *sdk.layers.Layer = @ptrFromInt(windowAttr(ib, w, wn.WA_Layer));

    ib.layers_base.LockLayer(layer);
    ib.iface().DrawImage(rp, image, 4, 4);
    ib.layers_base.UnlockLayer(layer);
    try testing.expectEqual(@as(u16, 0x001F), display.pixel(6, 6));

    // Erased through imageclass: the window's ground comes back, not the
    // block pen, and not a hole.
    Ground.calls = 0;
    ib.layers_base.LockLayer(layer);
    ib.iface().EraseImage(rp, plain, 4, 4);
    ib.layers_base.UnlockLayer(layer);
    try testing.expectEqual(@as(u32, 1), Ground.calls);
    try testing.expectEqual(@as(u16, 0x07E0), display.pixel(6, 6));

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    ib.iface().CloseWindow(w);
    try testing.expect(ib.iface().CloseScreen(screen));
    it.DisposeObject(plain);
    it.DisposeObject(image);
    display.down(ib);
    try tearDown(ib);
}

test "windows: its own pens, the flag word in bulk, and a place it may not be moved from" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const display = try Display.up(ib);
    const paint = paintClass(ib);

    const ink = graphics.penRGB(255, 0, 255);
    const ground = graphics.penRGB(0, 128, 0);
    const g = it.NewObjectTagList(paint, null, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 2 },
        .{ .tag = gc.GA_Top, .data = 2 },
        .{ .tag = gc.GA_Width, .data = 8 },
        .{ .tag = gc.GA_Height, .data = 8 },
        .{},
    }).?;

    // WA_Flags carries the whole word; the close gadget comes from it and
    // not from a tag of its own.
    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{ .tag = wn.WA_Flags, .data = wn.WFLG_CLOSEGADGET | wn.WFLG_DRAGBAR },
        .{ .tag = wn.WA_DetailPen, .data = ink },
        .{ .tag = wn.WA_BlockPen, .data = ground },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(g) },
        .{},
    }).?;
    const win: *_window.Window = @ptrCast(@alignCast(w));
    try testing.expect(win.flags & wn.WFLG_CLOSEGADGET != 0);
    try testing.expect(win.flags & wn.WFLG_DRAGBAR != 0);

    // A gadget is told the window's pens, not only the screen's, so it can
    // look like the window it is on.
    const gi = _gadget.info(win);
    try testing.expectEqual(@as(u32, ink), gi.detail_pen);
    try testing.expectEqual(@as(u32, ground), gi.block_pen);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    ib.iface().CloseWindow(w);

    // A window that says where it goes is put there or not at all: this one
    // is off the right of a 64-wide display and may not be moved.
    try testing.expect(ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 40 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{},
    }) == null);

    // The same window, told it may be adjusted, opens - moved onto the
    // display rather than refused.
    const moved = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 40 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{ .tag = wn.WA_AutoAdjust, .data = 1 },
        .{},
    }).?;
    try testing.expectEqual(@as(usize, 24), windowAttr(ib, moved, wn.WA_Left));
    ib.iface().CloseWindow(moved);

    try testing.expect(ib.iface().CloseScreen(screen));
    it.DisposeObject(g);
    try testing.expect(ib.iface().FreeClass(paint));
    display.down(ib);
    try tearDown(ib);
}

/// Counts the times a window asks for a part of itself to be painted.
const Painter = struct {
    var calls: u32 = 0;
    fn paint(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
        _ = hook;
        _ = object;
        _ = message;
        calls += 1;
        return 0;
    }
};

test "windows: GimmeZeroZero gives the program the inside and keeps the border" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const gb = ib.graphics_base;
    const display = try Display.up(ib);
    const paint = paintClass(ib);
    const told_class = toldClass(ib);

    // A gadget at the very corner of the program's part, and one that
    // paints, so where each lands can be read off the display.
    const g = it.NewObjectTagList(told_class, null, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 0 },
        .{ .tag = gc.GA_Top, .data = 0 },
        .{ .tag = gc.GA_Width, .data = 6 },
        .{ .tag = gc.GA_Height, .data = 6 },
        .{},
    }).?;

    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Title, .data = @intFromPtr("T") },
        .{ .tag = wn.WA_GimmeZeroZero, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(g) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    const win: *_window.Window = @ptrCast(@alignCast(w));
    try testing.expect(win.inner_layer != null);

    const bl: i32 = @intCast(windowAttr(ib, w, wn.WA_BorderLeft));
    const bt: i32 = @intCast(windowAttr(ib, w, wn.WA_BorderTop));
    try testing.expect(bl > 0 and bt > 0);

    // What the program is handed is the interior's, not the window's: it
    // draws at its own (0,0) and the ink lands inside the border.
    const rp: *graphics.RastPort = @ptrFromInt(windowAttr(ib, w, wn.WA_RastPort));
    const mark = graphics.penRGB(255, 0, 0);
    const pen = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = mark }, .{} };
    ib.layers_base.LockLayer(@ptrFromInt(windowAttr(ib, w, wn.WA_Layer)));
    gb.SetRPAttrs(rp, &pen);
    const dot = graphics.Rect{ .min_x = 0, .min_y = 0, .max_x = 3, .max_y = 3 };
    gb.RectFill(rp, &dot);
    ib.layers_base.UnlockLayer(@ptrFromInt(windowAttr(ib, w, wn.WA_Layer)));
    try testing.expectEqual(@as(u16, 0xF800), display.pixel(@intCast(bl), @intCast(bt)));

    // And it cannot reach the border: the title bar is untouched.
    try testing.expect(display.pixel(0, 0) != 0xF800);

    // A gadget's box is measured from that corner too, so a press at the
    // interior's own corner finds the gadget sitting at 0,0 of it.
    click(ib, bl + 2, bt + 2);
    try testing.expectEqual(@as(u32, 1), intuition.instData(Told, told_class, g).active);

    // A press in the border is not that gadget, though it is at the
    // window's own 0,0 where a gadget measured from the window would be.
    const before = intuition.instData(Told, told_class, g).active;
    click(ib, 1, bt + 2);
    try testing.expectEqual(before, intuition.instData(Told, told_class, g).active);

    // WA_InnerWidth says how much room there is.
    try testing.expectEqual(
        @as(usize, @intCast(64 - bl - @as(i32, @intCast(windowAttr(ib, w, wn.WA_BorderRight))))),
        windowAttr(ib, w, wn.WA_InnerWidth),
    );

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    ib.iface().CloseWindow(w);
    try testing.expect(ib.iface().CloseScreen(screen));
    it.DisposeObject(g);
    try testing.expect(ib.iface().FreeClass(told_class));
    try testing.expect(ib.iface().FreeClass(paint));
    display.down(ib);
    try tearDown(ib);
}

test "windows: the zoom gadget flips to a box and back" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const ie = sdk.devices.inputevent;
    const display = try Display.up(ib);

    // A box of its own, and a title bar wide enough to hold the gadget.
    const box = wn.WindowBox{ .left = 2, .top = 2, .width = 30, .height = 20 };
    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 36 },
        .{ .tag = wn.WA_MinWidth, .data = 16 },
        .{ .tag = wn.WA_MinHeight, .data = 10 },
        .{ .tag = wn.WA_DragBar, .data = 1 },
        .{ .tag = wn.WA_Zoom, .data = @intFromPtr(&box) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    const win: *_window.Window = @ptrCast(@alignCast(w));

    // Asking for a box is what gives a window the gadget.
    try testing.expect(win.flags & wn.WFLG_HASZOOM != 0);
    try testing.expect(win.zoom_image != null);

    // Pressed and let go over it: the window is the box it was given.
    const at_x = 64 - _window.zoomWidth(8, false) + 4;
    pointerEvent(ib, ie.IECODE_LBUTTON, at_x, 3);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, at_x, 3);
    try testing.expectEqual(@as(usize, 2), windowAttr(ib, w, wn.WA_Left));
    try testing.expectEqual(@as(usize, 30), windowAttr(ib, w, wn.WA_Width));
    try testing.expectEqual(@as(usize, 20), windowAttr(ib, w, wn.WA_Height));

    // Again, and it is back where it was. The gadget moved with the window,
    // so the second press is at the new right-hand end.
    const back_x = 2 + 30 - _window.zoomWidth(8, false) + 4;
    pointerEvent(ib, ie.IECODE_LBUTTON, back_x, 3);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, back_x, 3);
    try testing.expectEqual(@as(usize, 0), windowAttr(ib, w, wn.WA_Left));
    try testing.expectEqual(@as(usize, 64), windowAttr(ib, w, wn.WA_Width));
    try testing.expectEqual(@as(usize, 36), windowAttr(ib, w, wn.WA_Height));

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    ib.iface().CloseWindow(w);
    try testing.expect(ib.iface().CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "windows: which border holds the size gadget, and who paints the empty parts" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const display = try Display.up(ib);

    // Saying neither puts the size gadget in the right border, which is
    // where a window that says nothing has it.
    const right = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 60 },
        .{ .tag = wn.WA_Height, .data = 36 },
        .{ .tag = wn.WA_SizeGadget, .data = 1 },
        .{},
    }).?;
    // The sizing gadget follows the screen's font, as the title bar
    // does, and keeps the shape its drawing is made for. The test
    // screen's font is the ROM's eight-row one, which puts the bar at
    // eleven rows, and there the gadgets come out at the sizes the
    // drawings were laid out in.
    const size_width: usize = @intCast(_window.sizeWidth(8));
    const size_height: usize = @intCast(_window.barHeight(8));
    try testing.expectEqual(@as(usize, 13), size_width);
    try testing.expectEqual(@as(usize, 11), size_height);
    try testing.expectEqual(@as(i32, 15), _window.closeWidth(8, false));
    try testing.expectEqual(@as(i32, 18), _window.depthWidth(8, false));
    try testing.expectEqual(@as(i32, 20), _window.closeWidth(8, true));
    try testing.expectEqual(@as(i32, 24), _window.depthWidth(8, true));
    try testing.expectEqual(size_width, windowAttr(ib, right, wn.WA_BorderRight));
    try testing.expect(windowAttr(ib, right, wn.WA_BorderBottom) < size_height);
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, right, wn.WA_Screen));
    ib.iface().CloseWindow(right);

    // Asking for the bottom moves it there and gives the right border back.
    const bottom = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 60 },
        .{ .tag = wn.WA_Height, .data = 36 },
        .{ .tag = wn.WA_SizeGadget, .data = 1 },
        .{ .tag = wn.WA_SizeBBottom, .data = 1 },
        .{},
    }).?;
    try testing.expectEqual(size_height, windowAttr(ib, bottom, wn.WA_BorderBottom));
    try testing.expect(windowAttr(ib, bottom, wn.WA_BorderRight) < size_width);
    ib.iface().CloseWindow(bottom);

    // A window may paint its own empty parts. The hook is called when the
    // window opens, which is the first thing there is to paint.
    Painter.calls = 0;
    var hook = utility.Hook{ .entry = &Painter.paint };
    const own = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{ .tag = wn.WA_BackFill, .data = @intFromPtr(&hook) },
        .{},
    }).?;
    try testing.expect(Painter.calls > 0);
    ib.iface().CloseWindow(own);

    try testing.expect(ib.iface().CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "windows: the pointer and the depth order are reported only when asked" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const ie = sdk.devices.inputevent;
    const display = try Display.up(ib);

    const quiet = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_MOUSEMOVE | wn.IDCMP_CHANGEWINDOW },
        .{},
    }).?;
    var got: [8]intuition.IntuiMessage = undefined;
    _ = drainMessages(ib, quiet, &got);

    // It listens for the class but never said it wanted the pointer, so a
    // move over it says nothing.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 20, 20);
    try testing.expectEqual(@as(usize, 0), drainMessages(ib, quiet, &got));

    // Nor is it told about being sent to the back, having not asked.
    ib.iface().WindowToBack(quiet);
    try testing.expectEqual(@as(usize, 0), drainMessages(ib, quiet, &got));

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, quiet, wn.WA_Screen));
    ib.iface().CloseWindow(quiet);

    // The same window, having asked for both, hears both.
    const asking = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_ReportMouse, .data = 1 },
        .{ .tag = wn.WA_NotifyDepth, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_MOUSEMOVE | wn.IDCMP_CHANGEWINDOW },
        .{},
    }).?;
    _ = drainMessages(ib, asking, &got);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 22, 22);
    var n = drainMessages(ib, asking, &got);
    try testing.expect(n >= 1);
    try testing.expectEqual(wn.IDCMP_MOUSEMOVE, got[0].class);

    ib.iface().WindowToBack(asking);
    n = drainMessages(ib, asking, &got);
    try testing.expect(n >= 1);
    try testing.expectEqual(wn.IDCMP_CHANGEWINDOW, got[n - 1].class);

    ib.iface().CloseWindow(asking);
    try testing.expect(ib.iface().CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "windows: a screen title is not mistaken for a list of gadgets" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const display = try Display.up(ib);

    // The two tags sit next to each other in the vocabulary, and a window
    // given the one must not be read as having been given the other: a
    // string walked as a list of objects is a fault, not a wrong picture.
    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{ .tag = wn.WA_ScreenTitle, .data = @intFromPtr("A title, not a gadget") },
        .{},
    }).?;
    const win: *_window.Window = @ptrCast(@alignCast(w));
    try testing.expect(win.gadgets == null);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    ib.iface().CloseWindow(w);
    try testing.expect(ib.iface().CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "windows: a task's end closes what it left open; a window of the system's is left" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const display = try Display.up(ib);
    const sys = kexec.SysBase;
    const boot = sys.cpu().this_task;
    const tags = [_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{},
    };
    const first = ib.iface().OpenWindowTagList(&tags).?;
    const second = ib.iface().OpenWindowTagList(&tags).?;
    // One Opener for the task, counting both, its end hook on the task.
    const opener: *_window.Opener = @ptrCast(@alignCast(ib.openers.head.?));
    try testing.expectEqual(boot, opener.task);
    try testing.expectEqual(@as(u32, 2), opener.windows);
    try testing.expectEqual(@as(?*kexec.Task, boot), opener.hook.task);
    ib.iface().CloseWindow(second);
    try testing.expectEqual(@as(u32, 1), opener.windows);

    // Opened inside BeginSystemMemory: the system's, no opener.
    sys.iface().BeginSystemMemory();
    const system = ib.iface().OpenWindowTagList(&tags).?;
    sys.iface().EndSystemMemory();
    try testing.expect(@as(*_window.Window, @ptrCast(@alignCast(system))).opener == null);

    // The task's end, as RemTask runs an end hook: off the task, then run.
    // The window it left goes, and the Opener with it.
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, first, wn.WA_Screen));
    kexec.RemTaskEndHook(sys, &opener.hook);
    opener.hook.code(sys.iface(), boot, &opener.hook);
    try testing.expect(ib.openers.isEmpty());
    const s: *_kscreen.Screen = @ptrCast(@alignCast(screen));
    try testing.expectEqual(@intFromPtr(system), @intFromPtr(s.windows.head.?));
    try testing.expect(s.windows.head.?.succ.?.succ == null);

    // The last window of a task closed by it: the Opener goes too.
    const again = ib.iface().OpenWindowTagList(&tags).?;
    try testing.expect(!ib.openers.isEmpty());
    ib.iface().CloseWindow(again);
    try testing.expect(ib.openers.isEmpty());
    try testing.expect(boot.end_hooks.head == null or boot.end_hooks.isEmpty());

    ib.iface().CloseWindow(system);
    try testing.expect(ib.iface().CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "pixels: a screen's format, read from it and from a window on it" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const display = try Display.up(ib);
    const it = ib.iface();
    const window = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{},
    }).?;
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, window, wn.WA_Screen));
    const rgb565: usize = @intFromEnum(sdk.rtg.bitmaps.PixelFormat.rgb565);
    try testing.expectEqual(rgb565, screenAttr(ib, screen, intuition.screens.SA_PixelFormat));
    try testing.expectEqual(rgb565, windowAttr(ib, window, wn.WA_PixelFormat));
    it.CloseWindow(window);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "ReturnActivation: a borrowed keyboard goes back, to the gadget that had it" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const display = try Display.sized(ib, 80, 80, .rgb565);

    var buffer: [16]u8 = @splat(0);
    const field = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 4 },
        .{ .tag = gc.GA_Top, .data = 14 },
        .{ .tag = gc.GA_Width, .data = 40 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.STRINGA_Buffer, .data = @intFromPtr(&buffer) },
        .{ .tag = gc.STRINGA_MaxChars, .data = buffer.len },
        .{},
    }).?;
    const typing = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 60 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(field) },
        .{},
    }).?;
    const typing_window: *_window.Window = @ptrCast(@alignCast(typing));
    // Nothing was active before the first window: nowhere to go back to.
    try testing.expect(!it.ReturnActivation(typing));
    try testing.expect(it.ActivateGadget(field, typing, null));
    rawKey(ib, 0x20); // 'a'
    try testing.expectEqual(@as(u8, 'a'), buffer[0]);

    // A second window takes the keyboard: the field has lost the keys.
    const other_tags = [_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 44 },
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    };
    const other = it.OpenWindowTagList(&other_tags).?;
    try testing.expect(ib.input.active == null);
    rawKey(ib, 0x35); // 'b', the second window's
    try testing.expectEqual(@as(u8, 0), buffer[1]);
    while (it.GetIMsg(other)) |told| it.ReplyIMsg(told);

    // Given back: the first window is the active one, and its field
    // takes the next key where the last one stopped.
    try testing.expect(it.ReturnActivation(other));
    try testing.expect(ib.active_window == typing_window);
    try testing.expect(ib.input.active == field);
    rawKey(ib, 0x33); // 'c'
    try testing.expectEqualStrings("ac", std.mem.sliceTo(&buffer, 0));

    // The same again, with the window to go back to active already: true,
    // and its input left as it is.
    try testing.expect(it.ReturnActivation(other));
    try testing.expect(ib.input.active == field);

    // A press on the second window takes the keyboard from the field as
    // well, and it goes back the same way.
    click(ib, 10, 58);
    try testing.expect(ib.active_window != typing_window);
    try testing.expect(ib.input.active == null);
    try testing.expect(typing_window.input_left == field);
    try testing.expect(it.ReturnActivation(other));
    try testing.expect(ib.input.active == field);
    rawKey(ib, 0x22); // 'd'
    try testing.expectEqualStrings("acd", std.mem.sliceTo(&buffer, 0));
    while (it.GetIMsg(other)) |told| it.ReplyIMsg(told);

    // The field taken out of its window while the second has the
    // keyboard: the window is active again, with nothing to type into.
    it.ActivateWindow(other);
    try testing.expect(typing_window.input_left == field);
    _ = it.RemoveGList(typing, field, 1);
    try testing.expect(typing_window.input_left == null);
    try testing.expect(it.ReturnActivation(other));
    try testing.expect(ib.active_window == typing_window);
    try testing.expect(ib.input.active == null);

    // A third window opened from the first: the second still goes back
    // to the first, and none goes back to a window that has closed.
    const third = it.OpenWindowTagList(&other_tags).?;
    try testing.expect(it.ReturnActivation(other));
    try testing.expect(ib.active_window == typing_window);
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, typing, wn.WA_Screen));
    it.CloseWindow(typing);
    try testing.expect(!it.ReturnActivation(other));
    try testing.expect(!it.ReturnActivation(third));

    it.CloseWindow(third);
    it.CloseWindow(other);
    it.DisposeObject(field);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "windows: a number each, never given again, found while the window is open" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const display = try Display.up(ib);
    const it = ib.iface();
    const tags = [_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{},
    };
    const first = it.OpenWindowTagList(&tags).?;
    const second = it.OpenWindowTagList(&tags).?;
    const first_number = windowAttr(ib, first, wn.WA_Number);
    const second_number = windowAttr(ib, second, wn.WA_Number);
    try testing.expect(first_number != 0);
    try testing.expect(second_number != first_number);
    try testing.expectEqual(@as(?*intuition.Window, first), it.FindWindowNumber(@intCast(first_number)));
    try testing.expectEqual(@as(?*intuition.Window, second), it.FindWindowNumber(@intCast(second_number)));
    try testing.expectEqual(@as(?*intuition.Window, null), it.FindWindowNumber(0));

    // Closed, the number finds nothing - not the window opened next, even
    // where it is given the memory the closed one had.
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, first, wn.WA_Screen));
    it.CloseWindow(first);
    const third = it.OpenWindowTagList(&tags).?;
    const third_number = windowAttr(ib, third, wn.WA_Number);
    try testing.expect(third_number != first_number and third_number != second_number);
    try testing.expectEqual(@as(?*intuition.Window, null), it.FindWindowNumber(@intCast(first_number)));
    try testing.expectEqual(@as(?*intuition.Window, third), it.FindWindowNumber(@intCast(third_number)));

    it.CloseWindow(third);
    it.CloseWindow(second);
    try testing.expectEqual(@as(?*intuition.Window, null), it.FindWindowNumber(@intCast(second_number)));
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "windows: found by a title or a pattern of it, case not counted, front to back across the screens (FindWindowTitle)" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const sc = intuition.screens;
    const display = try Display.up(ib);
    const it = ib.iface();
    const none: ?*intuition.Window = null;

    // Each opened in front of the last: front to back the untitled one,
    // Notepad, Shell 2, Shell 1 - and on a screen behind, Shell 3.
    const shell_1 = openTitled(ib, "Shell 1", null).?;
    const shell_2 = openTitled(ib, "Shell 2", null).?;
    const notepad = openTitled(ib, "Notepad", null).?;
    const untitled = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{},
    }).?;
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, shell_1, wn.WA_Screen));
    const behind = it.OpenScreenTagList(&[_]TagItem{ .{ .tag = sc.SA_Behind, .data = 1 }, .{} }).?;
    const shell_3 = openTitled(ib, "Shell 3", behind).?;

    const held = it.LockIBase(0);
    // A pattern walks every match: the frontmost first, then each one
    // behind it, then the screen behind.
    try testing.expectEqual(@as(?*intuition.Window, shell_2), it.FindWindowTitle(null, "shell#?"));
    try testing.expectEqual(@as(?*intuition.Window, shell_1), it.FindWindowTitle(shell_2, "shell#?"));
    try testing.expectEqual(@as(?*intuition.Window, shell_3), it.FindWindowTitle(shell_1, "shell#?"));
    try testing.expectEqual(none, it.FindWindowTitle(shell_3, "shell#?"));
    // A plain title, case not counted, the whole of it.
    try testing.expectEqual(@as(?*intuition.Window, notepad), it.FindWindowTitle(null, "NOTEPAD"));
    try testing.expectEqual(none, it.FindWindowTitle(null, "Shell"));
    try testing.expectEqual(@as(?*intuition.Window, shell_1), it.FindWindowTitle(null, "shell (1|9)"));
    try testing.expectEqual(@as(?*intuition.Window, shell_3), it.FindWindowTitle(null, "shell [3-9]"));
    // Every window with a title, the one without never.
    var count: usize = 0;
    var found = it.FindWindowTitle(null, "#?");
    while (found) |window| : (found = it.FindWindowTitle(window, "#?")) {
        try testing.expect(window != untitled);
        count += 1;
    }
    try testing.expectEqual(@as(usize, 4), count);
    // A pattern that does not parse finds nothing.
    try testing.expectEqual(none, it.FindWindowTitle(null, "(Shell"));
    it.UnlockIBase(held);

    // A window put away is open still, and found.
    it.HideWindow(notepad);
    try testing.expectEqual(@as(?*intuition.Window, notepad), it.FindWindowTitle(null, "notepad"));

    it.CloseWindow(shell_3);
    try testing.expect(it.CloseScreen(behind));
    it.CloseWindow(untitled);
    it.CloseWindow(notepad);
    it.CloseWindow(shell_2);
    it.CloseWindow(shell_1);
    try testing.expectEqual(none, it.FindWindowTitle(null, "#?"));
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "windows: the task that opened one, read back (WA_Task)" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const display = try Display.up(ib);
    const it = ib.iface();
    const tags = [_]TagItem{
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{},
    };
    const window = it.OpenWindowTagList(&tags).?;
    // The task that opened it: this one, which closes it when it ends.
    const mine = kexec.FindTask(kexec.SysBase, null).?;
    try testing.expectEqual(@intFromPtr(mine), windowAttr(ib, window, wn.WA_Task));
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, window, wn.WA_Screen));
    it.CloseWindow(window);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "windows: one put away and brought back (HideWindow, ShowWindow, WA_Hidden)" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const ie = sdk.devices.inputevent;
    const display = try Display.up(ib);
    const it = ib.iface();
    const tags = [_]TagItem{
        .{ .tag = wn.WA_Left, .data = 4 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 56 },
        .{ .tag = wn.WA_Height, .data = 26 },
        .{ .tag = wn.WA_CloseGadget, .data = 1 },
        .{},
    };
    const back = it.OpenWindowTagList(&tags).?;
    const front = it.OpenWindowTagList(&tags).?;
    it.ActivateWindow(back);
    it.ActivateWindow(front);
    try testing.expectEqual(@as(?*intuition.Window, front), it.ActiveWindow());
    // The frame's shine along its top, drawn by the window in front.
    try testing.expectEqual(@as(u16, 0xFFFF), display.pixel(4 + 30, 12));

    it.HideWindow(front);
    try testing.expectEqual(@as(usize, 1), windowAttr(ib, front, wn.WA_Hidden));
    try testing.expectEqual(@as(usize, 0), windowAttr(ib, back, wn.WA_Hidden));
    // The activation went where it would have gone had it closed, and
    // nothing of it is under the pointer or hit by it.
    try testing.expectEqual(@as(?*intuition.Window, back), it.ActiveWindow());
    // It is no longer the active window, and does not come back looking
    // like one.
    try testing.expectEqual(@as(usize, 0), windowAttr(ib, front, wn.WA_Active));
    pointerEvent(ib, ie.IECODE_NOBUTTON, 4 + 30, 12 + 18);
    try testing.expectEqual(@as(?*intuition.Window, back), it.WindowUnderPointer());
    // Activating it does nothing while it is away.
    it.ActivateWindow(front);
    try testing.expectEqual(@as(?*intuition.Window, back), it.ActiveWindow());
    // It is still open and still on the screen's list, in its place.
    try testing.expectEqual(@as(?*intuition.Window, front), it.NextWindow(null));
    try testing.expectEqual(@as(?*intuition.Window, back), it.NextWindow(front));
    // The one behind has the pixels, frame and all: the shine is still
    // there, and the one in front is no longer drawing it.
    try testing.expectEqual(@as(u16, 0xFFFF), display.pixel(4 + 30, 12));

    it.ShowWindow(front);
    try testing.expectEqual(@as(usize, 0), windowAttr(ib, front, wn.WA_Hidden));
    // Back where it was, border drawn again, and the pointer finds it.
    try testing.expectEqual(@as(u16, 0xFFFF), display.pixel(4 + 30, 12));
    pointerEvent(ib, ie.IECODE_NOBUTTON, 4 + 30, 12 + 18);
    try testing.expectEqual(@as(?*intuition.Window, front), it.WindowUnderPointer());
    // Shown, it is not made active by itself: the program says so.
    try testing.expectEqual(@as(?*intuition.Window, back), it.ActiveWindow());
    it.ActivateWindow(front);
    try testing.expectEqual(@as(?*intuition.Window, front), it.ActiveWindow());

    // With nothing else to take it, the activation is nobody's.
    it.HideWindow(back);
    it.HideWindow(front);
    try testing.expectEqual(@as(?*intuition.Window, null), it.ActiveWindow());
    // A window away is closed as any other.
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, front, wn.WA_Screen));
    it.CloseWindow(front);
    it.CloseWindow(back);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "windows: the hide gadget, and the window taking the hidden ones in (HideControl)" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const display = try Display.sized(ib, 128, 60, .rgb565);
    const it = ib.iface();
    var tags = [_]TagItem{
        .{ .tag = wn.WA_Left, .data = 4 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 56 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{ .tag = wn.WA_CloseGadget, .data = 1 },
        .{ .tag = wn.WA_DepthGadget, .data = 1 },
        .{ .tag = wn.WA_DragBar, .data = 1 },
        .{ .tag = wn.WA_HideGadget, .data = 1 },
        .{},
    };
    const w = it.OpenWindowTagList(&tags).?;
    const win: *_window.Window = @ptrCast(@alignCast(w));
    it.ActivateWindow(w);
    // Where the fourth gadget goes - left of the depth gadget - and where
    // a press lands on it: over the middle of its drawing.
    const gadget_x = _window.hideLeft(win);
    const at_x: i32 = 4 + gadget_x + 8;
    const at_y: i32 = 12 + 6;

    // No window of the screen takes the hidden ones in, so there is no
    // gadget there: the press reaches the bar and drags the window.
    try testing.expect(display.pixel(@intCast(at_x), @intCast(at_y)) != 0xFFFF);
    click(ib, at_x, at_y);
    try testing.expectEqual(@as(usize, 0), windowAttr(ib, w, wn.WA_Hidden));

    // The dock's own window takes them in: the gadget is drawn on the
    // window that may have one - the shine of its box, in a window that
    // is active - and the dock's own window goes without, since a window
    // that took the way back with it would be a window gone.
    tags[1].data = 36;
    const dock = it.OpenWindowTagList(&tags).?;
    const dock_win: *_window.Window = @ptrCast(@alignCast(dock));
    try testing.expect(it.HideControl(dock, true));
    try testing.expectEqual(@as(u16, 0xFFFF), display.pixel(@intCast(at_x), @intCast(at_y)));
    try testing.expect(win.hide_image != null);
    try testing.expect(dock_win.hide_image == null);

    // A window opened while there is a host is given the gadget as it
    // opens; one that would rather not be put away is not.
    tags[0].data = 68;
    tags[1].data = 12;
    const late = it.OpenWindowTagList(&tags).?;
    const late_win: *_window.Window = @ptrCast(@alignCast(late));
    tags[1].data = 36;
    tags[7].data = 0;
    const shy = it.OpenWindowTagList(&tags).?;
    const shy_win: *_window.Window = @ptrCast(@alignCast(shy));
    try testing.expect(late_win.hide_image != null);
    try testing.expect(shy_win.hide_image == null);
    // There is one host to a screen: a second one hears so, and the one
    // that holds it hears that it holds it.
    try testing.expect(!it.HideControl(late, true));
    try testing.expect(it.HideControl(dock, true));

    // Pressing the gadget puts the window away.
    click(ib, at_x, at_y);
    try testing.expectEqual(@as(usize, 1), windowAttr(ib, w, wn.WA_Hidden));
    // Where a window has no gadget, that part of the bar is bar again.
    click(ib, 68 + gadget_x + 8, 36 + 6);
    try testing.expectEqual(@as(usize, 0), windowAttr(ib, shy, wn.WA_Hidden));

    // The host closing is the end of the way back: every window it took
    // in comes back where it stood, and the gadgets go with it.
    it.CloseWindow(dock);
    try testing.expectEqual(@as(usize, 0), windowAttr(ib, w, wn.WA_Hidden));
    try testing.expect(win.hide_image == null);
    try testing.expect(late_win.hide_image == null);
    click(ib, at_x, at_y);
    try testing.expectEqual(@as(usize, 0), windowAttr(ib, w, wn.WA_Hidden));

    // Given up without the window closing: the same again.
    try testing.expect(it.HideControl(late, true));
    it.HideWindow(w);
    try testing.expect(it.HideControl(late, false));
    try testing.expectEqual(@as(usize, 0), windowAttr(ib, w, wn.WA_Hidden));
    try testing.expect(win.hide_image == null);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(shy);
    it.CloseWindow(late);
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "windows: the active one, the one under the pointer, the depth order, the front screen, the pointer hidden" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const ie = sdk.devices.inputevent;
    const pointer = @import("input/pointer.zig");
    const display = try Display.up(ib);
    const log = &display.state.log;
    const it = ib.iface();
    const tags = [_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{},
    };
    const back = it.OpenWindowTagList(&tags).?;
    const front = it.OpenWindowTagList(&tags).?;
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, front, wn.WA_Screen));
    try testing.expectEqual(@as(?*intuition.Screen, screen), it.FrontScreen());

    // Front to back, each window once, and nothing past the last.
    try testing.expectEqual(@as(?*intuition.Window, front), it.NextWindow(null));
    try testing.expectEqual(@as(?*intuition.Window, back), it.NextWindow(front));
    try testing.expectEqual(@as(?*intuition.Window, null), it.NextWindow(back));

    // The window the pointer stands over is the one a press would reach:
    // the frontmost of the two over the same box, and none over the bar.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 10, 20);
    try testing.expectEqual(@as(?*intuition.Window, front), it.WindowUnderPointer());
    pointerEvent(ib, ie.IECODE_NOBUTTON, 10, 2);
    try testing.expectEqual(@as(?*intuition.Window, null), it.WindowUnderPointer());

    // The active window is whichever was last activated.
    it.ActivateWindow(back);
    try testing.expectEqual(@as(?*intuition.Window, back), it.ActiveWindow());
    it.ActivateWindow(front);
    try testing.expectEqual(@as(?*intuition.Window, front), it.ActiveWindow());

    // The order after the front one is sent back: cycling the windows.
    it.WindowToBack(front);
    try testing.expectEqual(@as(?*intuition.Window, back), it.NextWindow(null));
    pointerEvent(ib, ie.IECODE_NOBUTTON, 10, 20);
    try testing.expectEqual(@as(?*intuition.Window, back), it.WindowUnderPointer());

    // The pointer hidden across the machine, whatever window is active.
    pointer.mouseSeen(ib);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 11, 21);
    try testing.expect(log.pointer_shown);
    it.HidePointer(true);
    try testing.expect(!log.pointer_shown);
    // A window activated, and a move, leave it hidden.
    it.ActivateWindow(back);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 12, 22);
    try testing.expect(!log.pointer_shown);
    it.HidePointer(false);
    try testing.expect(log.pointer_shown);

    it.CloseWindow(front);
    it.CloseWindow(back);
    try testing.expectEqual(@as(?*intuition.Window, null), it.NextWindow(null));
    try testing.expectEqual(@as(?*intuition.Window, null), it.ActiveWindow());
    try testing.expect(it.CloseScreen(screen));
    try testing.expectEqual(@as(?*intuition.Screen, null), it.FrontScreen());
    display.down(ib);
    try tearDown(ib);
}

test "windows: a border of frame and gadget images, and the screen held open" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const sc = intuition.screens;
    const display = try Display.up(ib);

    const tags = [_]TagItem{
        .{ .tag = wn.WA_Left, .data = 4 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 56 },
        .{ .tag = wn.WA_Height, .data = 26 },
        .{ .tag = wn.WA_CloseGadget, .data = 1 },
        .{ .tag = wn.WA_DepthGadget, .data = 1 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    };
    // No screen named: the default one is opened for it.
    const w = ib.iface().OpenWindowTagList(&tags).?;
    try testing.expectEqual(@as(usize, 4), windowAttr(ib, w, wn.WA_BorderLeft));
    try testing.expectEqual(@as(usize, 8 + 3), windowAttr(ib, w, wn.WA_BorderTop));
    try testing.expectEqual(@as(usize, 2), windowAttr(ib, w, wn.WA_BorderBottom));
    try testing.expectEqual(@as(usize, 56 - 8), windowAttr(ib, w, wn.WA_InnerWidth));
    try testing.expectEqual(@as(usize, 1), windowAttr(ib, w, wn.WA_Active));
    try testing.expectEqual(@as(usize, 0), windowAttr(ib, w, wn.WA_UserPort));

    // rgb565: white 0xFFFF, black 0, grey 0xAD55, the fill pen's blue 0x6457.
    // The outer frame: shine along the top-left, shadow at the bottom-right.
    try testing.expectEqual(@as(u16, 0xFFFF), display.pixel(4 + 30, 12));
    try testing.expectEqual(@as(u16, 0x0000), display.pixel(4 + 55, 12 + 20));
    // The title bar between the gadgets, active: the fill pen.
    try testing.expectEqual(@as(u16, 0x6457), display.pixel(4 + 24, 12 + 2));
    // Inside: the background pen.
    try testing.expectEqual(@as(u16, 0xAD55), display.pixel(4 + 20, 12 + 18));

    // A screen with a window on it stays open.
    const s: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    try testing.expect(!ib.iface().CloseScreen(s));

    // Deactivated, the bar is the background pen.
    const other = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 10 },
        .{ .tag = wn.WA_Height, .data = 10 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    try testing.expectEqual(@as(usize, 0), windowAttr(ib, w, wn.WA_Active));
    try testing.expectEqual(@as(u16, 0xAD55), display.pixel(4 + 24, 12 + 2));

    ib.iface().CloseWindow(other);

    // Moved left, what it leaves on the right is the screen's background
    // again - the ground's damage, backfilled.
    try testing.expectEqual(@as(u16, 0x0000), display.pixel(59, 30));
    ib.iface().MoveWindow(w, -4, 0);
    try testing.expectEqual(@as(u16, 0xAD55), display.pixel(59, 30));

    // A backdrop window is behind the ordinary one where they overlap and
    // visible where they do not.
    const backdrop = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 40 },
        .{ .tag = wn.WA_Top, .data = 20 },
        .{ .tag = wn.WA_Width, .data = 24 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{ .tag = wn.WA_Backdrop, .data = 1 },
        .{},
    }).?;
    // Its right edge's shadow shows past the ordinary window's right edge.
    try testing.expectEqual(@as(u16, 0x0000), display.pixel(63, 30));
    // Inside the ordinary window it is hidden: the background pen there.
    try testing.expectEqual(@as(u16, 0xAD55), display.pixel(44, 30));
    ib.iface().CloseWindow(backdrop);

    ib.iface().CloseWindow(w);
    ib.iface().CloseWindow(null);
    try testing.expect(ib.iface().CloseScreen(s));
    _ = sc;
    display.down(ib);
    try tearDown(ib);
}

test "windows: IDCMP - activation, a simple window repaired and told, moves and sizes" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const display = try Display.up(ib);
    const lb: *sdk.interface.layers.LayersBase = ib.layers_base;

    const everything = wn.IDCMP_REFRESHWINDOW | wn.IDCMP_NEWSIZE | wn.IDCMP_CHANGEWINDOW |
        wn.IDCMP_ACTIVEWINDOW | wn.IDCMP_INACTIVEWINDOW;
    const back = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 24 },
        .{ .tag = wn.WA_SimpleRefresh, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = everything },
        .{ .tag = wn.WA_MaxWidth, .data = 50 },
        .{ .tag = wn.WA_MinHeight, .data = 20 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    // Over its bottom right, and active in its place.
    const front = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 20 },
        .{ .tag = wn.WA_Top, .data = 20 },
        .{ .tag = wn.WA_Width, .data = 30 },
        .{ .tag = wn.WA_Height, .data = 16 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;

    var got: [8]u32 = undefined;
    try testing.expectEqual(@as(usize, 2), drainClasses(ib, back, &got));
    try testing.expectEqual(wn.IDCMP_ACTIVEWINDOW, got[0]);
    try testing.expectEqual(wn.IDCMP_INACTIVEWINDOW, got[1]);

    // Scribble in the back window where the front one covers it, then
    // close the front one: what was under it is damage, its border is put
    // back (the right edge's shadow) and the program is told, once.
    ib.iface().CloseWindow(front);
    try testing.expectEqual(@as(u16, 0x0000), display.pixel(39, 30));
    try testing.expectEqual(@as(usize, 2), drainClasses(ib, back, &got));
    try testing.expectEqual(wn.IDCMP_REFRESHWINDOW, got[0]);
    // And it is active again, as it was before the front one opened.
    try testing.expectEqual(wn.IDCMP_ACTIVEWINDOW, got[1]);

    // The program redraws inside BeginRefresh, where it can read what needs
    // it - the part the front window covered, in its own coordinates - and
    // afterwards no damage is left.
    try testing.expectEqual(@as(usize, 0), windowAttr(ib, back, wn.WA_Damage));
    ib.iface().BeginRefresh(back);
    const dirty: *graphics.Region = @ptrFromInt(windowAttr(ib, back, wn.WA_Damage));
    var rects: [4]graphics.Rect = undefined;
    const n = ib.graphics_base.RegionRectangles(dirty, &rects, rects.len);
    try testing.expect(n >= 1);
    for (rects[0..@min(n, rects.len)]) |r| {
        // Inside where the front window was: from (20, 8) in the back one's
        // coordinates on.
        try testing.expect(r.min_x >= 20 and r.min_y >= 8);
    }
    ib.iface().EndRefresh(back, true);
    try testing.expectEqual(@as(usize, 0), windowAttr(ib, back, wn.WA_Damage));
    var damage: usize = 0;
    const ask = [_]TagItem{ .{ .tag = sdk.layers.LATAG_GetDamage, .data = @intFromPtr(&damage) }, .{} };
    lb.GetLayerAttrs(@ptrFromInt(windowAttr(ib, back, wn.WA_Layer)), &ask);
    try testing.expect(damage == 0 or ib.graphics_base.RegionRectangles(@ptrFromInt(damage), null, 0) == 0);

    // A move says CHANGEWINDOW; a size NEWSIZE and CHANGEWINDOW, within
    // the limits - no wider than 50, no shorter than 20 - and on the screen.
    ib.iface().MoveWindow(back, 5, 2);
    try testing.expectEqual(@as(usize, 5), windowAttr(ib, back, wn.WA_Left));
    try testing.expectEqual(@as(usize, 1), drainClasses(ib, back, &got));
    try testing.expectEqual(wn.IDCMP_CHANGEWINDOW, got[0]);
    ib.iface().SizeWindow(back, 30, -10);
    try testing.expectEqual(@as(usize, 50), windowAttr(ib, back, wn.WA_Width));
    try testing.expectEqual(@as(usize, 20), windowAttr(ib, back, wn.WA_Height));
    // It grew wider, and a simple window keeps nothing: the new strip is
    // damage, so it is told to redraw as well.
    try testing.expectEqual(@as(usize, 3), drainClasses(ib, back, &got));
    try testing.expectEqual(wn.IDCMP_NEWSIZE, got[0]);
    try testing.expectEqual(wn.IDCMP_CHANGEWINDOW, got[1]);
    try testing.expectEqual(wn.IDCMP_REFRESHWINDOW, got[2]);
    ib.iface().BeginRefresh(back);
    ib.iface().EndRefresh(back, true);
    // Pushed off the right edge, it stops at it.
    ib.iface().MoveWindow(back, 100, 0);
    try testing.expectEqual(@as(usize, 64 - 50), windowAttr(ib, back, wn.WA_Left));

    // No port, no messages: taken away, and a message left on it goes too.
    ib.iface().MoveWindow(back, -1, 0);
    try testing.expect(ib.iface().ModifyIDCMP(back, 0));
    try testing.expectEqual(@as(usize, 0), windowAttr(ib, back, wn.WA_UserPort));
    try testing.expect(ib.iface().ModifyIDCMP(back, wn.IDCMP_CHANGEWINDOW));
    ib.iface().MoveWindow(back, 1, 0);

    const s: *intuition.Screen = @ptrFromInt(windowAttr(ib, back, wn.WA_Screen));
    ib.iface().CloseWindow(back);
    try testing.expect(ib.iface().CloseScreen(s));
    display.down(ib);
    try tearDown(ib);
}

test "windows: a size stops at the screen's edge and leaves the window where it is" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const ie = sdk.devices.inputevent;
    const display = try Display.up(ib);

    // On a screen of 64 by 40, with its bottom right corner at (49, 31).
    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 30 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 20 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{ .tag = wn.WA_SizeGadget, .data = 1 },
        .{ .tag = wn.WA_MaxWidth, .data = 0xFFFF },
        .{ .tag = wn.WA_MaxHeight, .data = 0xFFFF },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;

    // The sizing gadget dragged to the screen's corner and past what fits:
    // the window grows to the edges and does not move.
    pointerEvent(ib, ie.IECODE_LBUTTON, 48, 30);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 63, 39);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 63, 39);
    try testing.expectEqual(@as(usize, 30), windowAttr(ib, w, wn.WA_Left));
    try testing.expectEqual(@as(usize, 12), windowAttr(ib, w, wn.WA_Top));
    try testing.expectEqual(@as(usize, 64 - 30), windowAttr(ib, w, wn.WA_Width));
    try testing.expectEqual(@as(usize, 40 - 12), windowAttr(ib, w, wn.WA_Height));

    // SizeWindow the same.
    ib.iface().SizeWindow(w, -10, -10);
    ib.iface().SizeWindow(w, 100, 100);
    try testing.expectEqual(@as(usize, 30), windowAttr(ib, w, wn.WA_Left));
    try testing.expectEqual(@as(usize, 64 - 30), windowAttr(ib, w, wn.WA_Width));
    try testing.expectEqual(@as(usize, 40 - 12), windowAttr(ib, w, wn.WA_Height));

    // A box that does not fit where it is given is moved to make room.
    ib.iface().ChangeWindowBox(w, 30, 12, 50, 20);
    try testing.expectEqual(@as(usize, 64 - 50), windowAttr(ib, w, wn.WA_Left));
    try testing.expectEqual(@as(usize, 50), windowAttr(ib, w, wn.WA_Width));

    const s: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    ib.iface().CloseWindow(w);
    try testing.expect(ib.iface().CloseScreen(s));
    display.down(ib);
    try tearDown(ib);
}

test "windows: a sizing's steps hold the button in their qualifier, and it ends with a NEWSIZE that does not" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const ie = sdk.devices.inputevent;
    const display = try Display.up(ib);

    // On a screen of 64 by 40, with its bottom right corner at (49, 34).
    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 10 },
        .{ .tag = wn.WA_Top, .data = 5 },
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{ .tag = wn.WA_SizeGadget, .data = 1 },
        .{ .tag = wn.WA_MinWidth, .data = 20 },
        .{ .tag = wn.WA_MinHeight, .data = 15 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_NEWSIZE },
        .{},
    }).?;
    var got: [4]intuition.IntuiMessage = undefined;
    const held = ie.IEQUALIFIER_LEFTBUTTON;
    const Pointer = struct {
        fn at(base: *IntuitionBase, code: u32, qualifier: u32, x: i32, y: i32) void {
            _input.handle(base, &.{ .class = ie.IECLASS_NEWPOINTERPOS, .code = code, .qualifier = qualifier, .x = x, .y = y });
        }
    };

    // A step, then let go where the pointer stood: the step's message
    // holds the button, and one more says the sizing is over.
    Pointer.at(ib, ie.IECODE_LBUTTON, held, 48, 33);
    Pointer.at(ib, ie.IECODE_NOBUTTON, held, 44, 29);
    Pointer.at(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 0, 44, 29);
    try testing.expectEqual(@as(usize, 36), windowAttr(ib, w, wn.WA_Width));
    try testing.expectEqual(@as(usize, 26), windowAttr(ib, w, wn.WA_Height));
    try testing.expectEqual(@as(usize, 2), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_NEWSIZE, got[0].class);
    try testing.expect(got[0].qualifier & held != 0);
    try testing.expectEqual(wn.IDCMP_NEWSIZE, got[1].class);
    try testing.expect(got[1].qualifier & held == 0);

    // Let go somewhere else: that last step is the end, and nothing more.
    Pointer.at(ib, ie.IECODE_LBUTTON, held, 44, 29);
    Pointer.at(ib, ie.IECODE_NOBUTTON, held, 42, 27);
    Pointer.at(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 0, 40, 25);
    try testing.expectEqual(@as(usize, 32), windowAttr(ib, w, wn.WA_Width));
    try testing.expectEqual(@as(usize, 2), drainMessages(ib, w, &got));
    try testing.expect(got[0].qualifier & held != 0);
    try testing.expect(got[1].qualifier & held == 0);

    // Pressed and let go without a move: nothing was sized, nothing said.
    Pointer.at(ib, ie.IECODE_LBUTTON, held, 40, 25);
    Pointer.at(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 0, 40, 25);
    try testing.expectEqual(@as(usize, 0), drainMessages(ib, w, &got));

    const s: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    ib.iface().CloseWindow(w);
    try testing.expect(ib.iface().CloseScreen(s));
    display.down(ib);
    try tearDown(ib);
}

test "windows: a size draws each gadget where it now is and the ground where it was, leaves the program's drawing alone, and owes it what the ground covered" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const gb = ib.graphics_base;
    const display = try Display.up(ib);
    const paint = paintClass(ib);
    const red: u16 = 0xF800;
    const green: u16 = 0x07E0;

    for ([_]bool{ false, true }) |gimme| {
        // A red square ten pixels in from the bottom right corner of the
        // room its gadgets are measured in.
        const g = it.NewObjectTagList(paint, null, &[_]TagItem{
            .{ .tag = gc.GA_RelRight, .data = @bitCast(@as(isize, -9)) },
            .{ .tag = gc.GA_RelBottom, .data = @bitCast(@as(isize, -9)) },
            .{ .tag = gc.GA_Width, .data = 6 },
            .{ .tag = gc.GA_Height, .data = 6 },
            .{},
        }).?;
        intuition.instData(Paint, paint, g).pen = graphics.penRGB(255, 0, 0);
        const w = it.OpenWindowTagList(&[_]TagItem{
            .{ .tag = wn.WA_Width, .data = 40 },
            .{ .tag = wn.WA_Height, .data = 30 },
            .{ .tag = wn.WA_DragBar, .data = 1 },
            .{ .tag = wn.WA_GimmeZeroZero, .data = @intFromBool(gimme) },
            .{ .tag = wn.WA_MaxWidth, .data = 0xFFFF },
            .{ .tag = wn.WA_MaxHeight, .data = 0xFFFF },
            .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(g) },
            .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_REFRESHWINDOW },
            .{},
        }).?;
        var got: [4]u32 = undefined;
        _ = drainClasses(ib, w, &got);
        const left: i32 = @intCast(windowAttr(ib, w, wn.WA_BorderLeft));
        const top: i32 = @intCast(windowAttr(ib, w, wn.WA_BorderTop));
        const right: i32 = @intCast(windowAttr(ib, w, wn.WA_BorderRight));
        // Where the room's corner is on the display.
        const room_x: usize = if (gimme) @intCast(left) else 0;
        const room_y: usize = if (gimme) @intCast(top) else 0;
        const room_w: usize = if (gimme) @intCast(40 - left - right) else 40;
        const room_h: usize = if (gimme) @intCast(30 - top - @as(i32, @intCast(windowAttr(ib, w, wn.WA_BorderBottom)))) else 30;
        const old_x = room_x + room_w - 10;
        const old_y = room_y + room_h - 10;
        try testing.expectEqual(red, display.pixel(old_x + 1, old_y + 1));
        // The ground, from a part of the inside nothing is drawn on.
        const ground = display.pixel(@intCast(left + 12), @intCast(top + 10));

        // The program's own drawing, away from the gadget.
        const rp: *graphics.RastPort = @ptrFromInt(windowAttr(ib, w, wn.WA_RastPort));
        const layer: *sdk.layers.Layer = @ptrFromInt(windowAttr(ib, w, wn.WA_Layer));
        const x0: i32 = if (gimme) 2 else left + 2;
        const y0: i32 = if (gimme) 2 else top + 2;
        ib.layers_base.LockLayer(layer);
        gb.SetRPAttrs(rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(0, 255, 0) }, .{} });
        gb.RectFill(rp, &.{ .min_x = x0, .min_y = y0, .max_x = x0 + 4, .max_y = y0 + 4 });
        ib.layers_base.UnlockLayer(layer);
        const mine_x: usize = @intCast(left + 3);
        const mine_y: usize = @intCast(top + 3);
        try testing.expectEqual(green, display.pixel(mine_x, mine_y));

        it.SizeWindow(w, 10, 6);
        // The square where the size took it, its old place the ground, and
        // where the right border was the ground too - unless the room is
        // a layer of its own, which paints what it grew by itself.
        try testing.expectEqual(red, display.pixel(old_x + 11, old_y + 7));
        try testing.expectEqual(ground, display.pixel(old_x + 1, old_y + 1));
        try testing.expectEqual(ground, display.pixel(@intCast(40 - right + 1), @intCast(top + 2)));
        // What the program drew is as it was.
        try testing.expectEqual(green, display.pixel(mine_x, mine_y));

        // What the ground went on is the program's to draw again: it is
        // told, and it is in the damage - the gadget's old place, and where
        // the right border was - but its own drawing is not.
        const told = drainClasses(ib, w, &got);
        try testing.expect(told >= 1);
        try testing.expectEqual(wn.IDCMP_REFRESHWINDOW, got[0]);
        it.BeginRefresh(w);
        const dirty: *graphics.Region = @ptrFromInt(windowAttr(ib, w, wn.WA_Damage));
        const room_old_x: i32 = @intCast(room_w - 9);
        const room_old_y: i32 = @intCast(room_h - 9);
        try testing.expect(gb.PointInRegion(dirty, room_old_x, room_old_y));
        if (!gimme) try testing.expect(gb.PointInRegion(dirty, 40 - right + 1, top + 2));
        try testing.expect(!gb.PointInRegion(dirty, x0 + 1, y0 + 1));
        it.EndRefresh(w, true);

        const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
        it.CloseWindow(w);
        it.DisposeObject(g);
        try testing.expect(it.CloseScreen(screen));
    }
    try testing.expect(it.FreeClass(paint));
    display.down(ib);
    try tearDown(ib);
}

test "windows: with IPREFS_OffScreen a window hangs past the edges, and enough of it stays" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.sized(ib, 128, 40, .rgb565);

    var on: u32 = 9;
    _ = it.GetDefPrefs(&[_]TagItem{ .{ .tag = intuition.IPREFS_OffScreen, .data = @intFromPtr(&on) }, .{} });
    try testing.expectEqual(@as(u32, 0), on);
    try testing.expect(!it.SetPrefs(&[_]TagItem{ .{ .tag = intuition.IPREFS_OffScreen, .data = 2 }, .{} }));
    try testing.expect(it.SetPrefs(&[_]TagItem{ .{ .tag = intuition.IPREFS_OffScreen, .data = 1 }, .{} }));
    _ = it.GetPrefs(&[_]TagItem{ .{ .tag = intuition.IPREFS_OffScreen, .data = @intFromPtr(&on) }, .{} });
    try testing.expectEqual(@as(u32, 1), on);

    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 40 },
        .{ .tag = wn.WA_Top, .data = 10 },
        .{ .tag = wn.WA_Width, .data = 80 },
        .{ .tag = wn.WA_Height, .data = 24 },
        .{ .tag = wn.WA_Title, .data = @intFromPtr("Off") },
        .{ .tag = wn.WA_DragBar, .data = 1 },
        .{ .tag = wn.WA_SizeGadget, .data = 1 },
        .{ .tag = wn.WA_MaxWidth, .data = 0xFFFF },
        .{ .tag = wn.WA_MaxHeight, .data = 0xFFFF },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    const bar: i32 = @intCast(windowAttr(ib, w, wn.WA_BorderTop));
    const left = struct {
        fn of(base: *IntuitionBase, window: *intuition.Window) i32 {
            return @truncate(@as(isize, @bitCast(windowAttr(base, window, wn.WA_Left))));
        }
    }.of;

    // Dragged by its title bar past the left edge: 64 of its 80 pixels stay.
    pointerEvent(ib, ie.IECODE_LBUTTON, 60, 11);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 0, 11);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 0, 11);
    try testing.expectEqual(@as(i32, 64 - 80), left(ib, w));

    // Past the right edge, past the bottom with its title bar left, and
    // never above the top.
    it.MoveWindow(w, 1000, 0);
    try testing.expectEqual(@as(i32, 128 - 64), left(ib, w));
    it.MoveWindow(w, 0, 1000);
    try testing.expectEqual(@as(usize, @intCast(40 - bar)), windowAttr(ib, w, wn.WA_Top));
    it.MoveWindow(w, 0, -1000);
    try testing.expectEqual(@as(usize, 0), windowAttr(ib, w, wn.WA_Top));

    // Sized past the right edge it stays where it is.
    it.SizeWindow(w, 30, 0);
    try testing.expectEqual(@as(i32, 128 - 64), left(ib, w));
    try testing.expectEqual(@as(usize, 110), windowAttr(ib, w, wn.WA_Width));

    // Turned off, the next move brings all of it back on.
    try testing.expect(it.SetPrefs(&[_]TagItem{ .{ .tag = intuition.IPREFS_OffScreen, .data = 0 }, .{} }));
    it.MoveWindow(w, -1, 0);
    try testing.expectEqual(@as(i32, 128 - 110), left(ib, w));

    const s: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(s));
    display.down(ib);
    try tearDown(ib);
}

test "windows: the title bars' gadgets narrow, or wide with IPREFS_WideGadgets" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const it = ib.iface();
    const display = try Display.sized(ib, 128, 40, .rgb565);

    // Narrow is what the system starts with.
    var wide: u32 = 9;
    _ = it.GetDefPrefs(&[_]TagItem{ .{ .tag = intuition.IPREFS_WideGadgets, .data = @intFromPtr(&wide) }, .{} });
    try testing.expectEqual(@as(u32, 0), wide);

    const zoom = wn.WindowBox{ .left = 0, .top = 12, .width = 80, .height = 20 };
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 120 },
        .{ .tag = wn.WA_Height, .data = 26 },
        .{ .tag = wn.WA_CloseGadget, .data = 1 },
        .{ .tag = wn.WA_DepthGadget, .data = 1 },
        .{ .tag = wn.WA_DragBar, .data = 1 },
        .{ .tag = wn.WA_Zoom, .data = @intFromPtr(&zoom) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_CLOSEWINDOW },
        .{},
    }).?;
    const win: *_window.Window = @ptrCast(@alignCast(w));
    const s: *_kscreen.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    var got: [2]intuition.IntuiMessage = undefined;

    // The eight-row font makes the window's bar 11 rows: a close gadget
    // 15 wide, depth and zoom 18. The screen's bar is 11 rows with its
    // trim line, so its depth gadget is 10 rows and 15 wide.
    try testing.expectEqual(@as(usize, 15), getAttr(ib, win.close_image.?, ic.IA_Width));
    try testing.expectEqual(@as(usize, 18), getAttr(ib, win.depth_image.?, ic.IA_Width));
    try testing.expectEqual(@as(usize, 18), getAttr(ib, win.zoom_image.?, ic.IA_Width));
    try testing.expectEqual(@as(i32, 11), s.bar_height);
    try testing.expectEqual(@as(i32, 15), s.depth_width);
    try testing.expectEqual(@as(usize, 15), getAttr(ib, s.depth_image.?, ic.IA_Width));
    // Two columns past the close gadget is the drag bar.
    click(ib, 17, 14);
    try testing.expectEqual(@as(usize, 0), drainMessages(ib, w, &got));

    // A value that means nothing is refused and changes nothing.
    try testing.expect(!it.SetPrefs(&[_]TagItem{ .{ .tag = intuition.IPREFS_WideGadgets, .data = 2 }, .{} }));
    try testing.expectEqual(@as(usize, 15), getAttr(ib, win.close_image.?, ic.IA_Width));

    // Wide: the window open and the screen's bar take it at once, and the
    // close gadget reaches where the drag bar was.
    try testing.expect(it.SetPrefs(&[_]TagItem{ .{ .tag = intuition.IPREFS_WideGadgets, .data = 1 }, .{} }));
    _ = it.GetPrefs(&[_]TagItem{ .{ .tag = intuition.IPREFS_WideGadgets, .data = @intFromPtr(&wide) }, .{} });
    try testing.expectEqual(@as(u32, 1), wide);
    try testing.expectEqual(@as(usize, 20), getAttr(ib, win.close_image.?, ic.IA_Width));
    try testing.expectEqual(@as(usize, 24), getAttr(ib, win.depth_image.?, ic.IA_Width));
    try testing.expectEqual(@as(usize, 24), getAttr(ib, win.zoom_image.?, ic.IA_Width));
    try testing.expectEqual(@as(i32, 21), s.depth_width);
    try testing.expectEqual(@as(usize, 21), getAttr(ib, s.depth_image.?, ic.IA_Width));
    click(ib, 17, 14);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_CLOSEWINDOW, got[0].class);
    _ = it.GetDefPrefs(&[_]TagItem{ .{ .tag = intuition.IPREFS_WideGadgets, .data = @intFromPtr(&wide) }, .{} });
    try testing.expectEqual(@as(u32, 0), wide);

    // And narrow again.
    try testing.expect(it.SetPrefs(&[_]TagItem{ .{ .tag = intuition.IPREFS_WideGadgets, .data = 0 }, .{} }));
    try testing.expectEqual(@as(usize, 15), getAttr(ib, win.close_image.?, ic.IA_Width));
    try testing.expectEqual(@as(i32, 15), s.depth_width);

    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(@ptrCast(s)));
    display.down(ib);
    try tearDown(ib);
}

/// Every message on a window's port, copied out and replied.
fn drainMessages(ib: *IntuitionBase, w: *intuition.Window, out: []intuition.IntuiMessage) usize {
    var n: usize = 0;
    while (ib.iface().GetIMsg(w)) |im| {
        if (n < out.len) out[n] = im.*;
        n += 1;
        ib.iface().ReplyIMsg(im);
    }
    return n;
}

fn pointerEvent(ib: *IntuitionBase, code: u32, x: i32, y: i32) void {
    const ie = sdk.devices.inputevent;
    const e: ie.InputEvent = .{ .class = ie.IECLASS_NEWPOINTERPOS, .code = code, .x = x, .y = y };
    _input.handle(ib, &e);
}

fn click(ib: *IntuitionBase, x: i32, y: i32) void {
    const ie = sdk.devices.inputevent;
    pointerEvent(ib, ie.IECODE_LBUTTON, x, y);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, x, y);
}

test "the built-in pens are the ones palette.prefs says they are" {
    try testing.expectEqualSlices(sdk.graphics.Pen, &sdk.prefs.palette.defaults, &_kscreen.default_pens);
}

test "SetScreenPens: the system's pens reach a screen and its window's ground; a screen's own stay" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const sc = intuition.screens;
    const it = ib.iface();
    const display = try Display.sized(ib, 80, 80, .rgb565);

    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 60 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_NEWPREFS },
        .{},
    }).?;
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    const kept: *_kscreen.Screen = @ptrCast(@alignCast(screen));
    var pens = kept.pens;
    pens[sc.BACKGROUNDPEN] = graphics.penRGB(0xFF, 0, 0);
    it.SetScreenPens(null, &pens);
    try testing.expectEqual(graphics.penRGB(0xFF, 0, 0), kept.pens[sc.BACKGROUNDPEN]);
    // The window's inside painted in it, and the window told.
    try testing.expectEqual(@as(u16, 0xF800), display.pixel(30, 40));
    const told = it.GetIMsg(w).?;
    try testing.expectEqual(wn.IDCMP_NEWPREFS, told.class);
    it.ReplyIMsg(told);

    // A screen's own pens are its own: the system's pass it by.
    var own = pens;
    own[sc.BACKGROUNDPEN] = graphics.penRGB(0, 0, 0xFF);
    it.SetScreenPens(screen, &own);
    it.SetScreenPens(null, null);
    try testing.expectEqual(graphics.penRGB(0, 0, 0xFF), kept.pens[sc.BACKGROUNDPEN]);
    // Given back, it follows the system's - the built-in ones again.
    it.SetScreenPens(screen, null);
    try testing.expectEqual(_kscreen.default_pens[sc.BACKGROUNDPEN], kept.pens[sc.BACKGROUNDPEN]);
    while (it.GetIMsg(w)) |m| it.ReplyIMsg(m);

    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "windows: one that is not the active one draws its choices in grey, its gadgets drawn again as the activation comes and goes" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const sc = intuition.screens;
    const gc = intuition.gadgetclass;
    const pg = intuition.propgclass;
    const style = intuition.style;
    const _style = @import("style/_style.zig");
    const it = ib.iface();
    const display = try Display.sized(ib, 80, 60, .rgb565);

    const bar = it.NewObjectTagList(null, classusr.PROPGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 6 },
        .{ .tag = gc.GA_Top, .data = 16 },
        .{ .tag = gc.GA_Width, .data = 12 },
        .{ .tag = gc.GA_Height, .data = 20 },
        .{ .tag = pg.PGA_Freedom, .data = pg.FREEVERT },
        .{ .tag = pg.PGA_Total, .data = 100 },
        .{ .tag = pg.PGA_Visible, .data = 50 },
        .{},
    }).?;
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 36 },
        .{ .tag = wn.WA_Height, .data = 44 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(bar) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    const other = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 40 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 36 },
        .{ .tag = wn.WA_Height, .data = 44 },
        .{},
    }).?;
    const kw: *_window.Window = @ptrCast(@alignCast(w));
    const screen = kw.screen;
    const fill = screen.pens[sc.FILLPEN];
    const ground = screen.pens[sc.BACKGROUNDPEN];
    const grey = _style.greyOf(fill);
    // The built-in fill's grey: its lightness, its alpha kept.
    try testing.expectEqual(graphics.penRGB(0x66, 0x88, 0xBB), fill);
    try testing.expectEqual(graphics.penRGB(0x84, 0x84, 0x84), grey);

    const to565 = struct {
        fn of(pen: graphics.Pen) u16 {
            const red: u16 = @intCast((pen >> 16) & 0xFF);
            const green: u16 = @intCast((pen >> 8) & 0xFF);
            const blue: u16 = @intCast(pen & 0xFF);
            return (red >> 3) << 11 | (green >> 2) << 5 | blue >> 3;
        }
    }.of;
    const place = _gadget.box(ib, kw, bar);
    const Count = struct {
        fn in(d: Display, x0: i32, y0: i32, b: _gadget.Box, colour: u16) usize {
            var n: usize = 0;
            var y: i32 = 0;
            while (y < b.height) : (y += 1) {
                var x: i32 = 0;
                while (x < b.width) : (x += 1) {
                    if (d.pixel(@intCast(x0 + b.left + x), @intCast(y0 + b.top + y)) == colour) n += 1;
                }
            }
            return n;
        }
    };

    // Active: the screen's DrawInfo, the knob in the fill.
    try testing.expectEqual(&screen.draw_info, _gadget.info(kw).draw_info);
    try testing.expect(Count.in(display, kw.left, kw.top, place, to565(fill)) > 0);
    try testing.expectEqual(@as(usize, 0), Count.in(display, kw.left, kw.top, place, to565(grey)));

    // Another made active: the screen's DrawInfo for such a window, the
    // knob drawn again in the fill's grey.
    it.ActivateWindow(other);
    const dri = &screen.inactive_draw_info;
    try testing.expectEqual(dri, _gadget.info(kw).draw_info);
    try testing.expect(dri.flags & sc.DRIF_INACTIVE != 0);
    try testing.expectEqual(grey, dri.pens[sc.FILLPEN]);
    try testing.expectEqual(ground, dri.pens[sc.BACKGROUNDPEN]);
    try testing.expectEqual(@as(usize, 0), Count.in(display, kw.left, kw.top, place, to565(fill)));
    try testing.expect(Count.in(display, kw.left, kw.top, place, to565(grey)) > 0);

    // Active again: the fill again.
    it.ActivateWindow(w);
    try testing.expectEqual(&screen.draw_info, _gadget.info(kw).draw_info);
    try testing.expect(Count.in(display, kw.left, kw.top, place, to565(fill)) > 0);
    try testing.expectEqual(@as(usize, 0), Count.in(display, kw.left, kw.top, place, to565(grey)));

    // Through the DrawInfo for such a window: a choice in grey, a button at
    // rest and a checked box's ground as they are; a colour of a style's
    // own in its grey, through the screen's own DrawInfo as it is.
    try testing.expectEqual(@as(usize, grey), it.GetStyleAttr(dri, null, style.PART_KNOB, style.STATE_NORMAL, style.STYLE_Background));
    try testing.expectEqual(@as(usize, grey), it.GetStyleAttr(dri, null, style.PART_MAIN, style.STATE_PRESSED, style.STYLE_Background));
    try testing.expectEqual(@as(usize, ground), it.GetStyleAttr(dri, null, style.PART_MAIN, style.STATE_NORMAL, style.STYLE_Background));
    try testing.expectEqual(@as(usize, ground), it.GetStyleAttr(dri, null, ic.PART_CHECK, style.STATE_CHECKED, style.STYLE_Background));
    const own = _style.keep(ib, &[_]TagItem{
        .{ .tag = style.STYLE_Part, .data = style.PART_SELECTION },
        .{ .tag = style.STYLE_BackgroundRGB, .data = 0xFF2F_6FD0 },
        .{},
    }).?;
    try testing.expectEqual(@as(usize, 0xFF67_6767), it.GetStyleAttr(dri, own, style.PART_SELECTION, style.STATE_NORMAL, style.STYLE_Background));
    try testing.expectEqual(@as(usize, 0xFF2F_6FD0), it.GetStyleAttr(&screen.draw_info, own, style.PART_SELECTION, style.STATE_NORMAL, style.STYLE_Background));
    _style.drop(ib, own);

    // New pens: the DrawInfo for such a window follows them.
    var pens = screen.pens;
    pens[sc.FILLPEN] = graphics.penRGB(0xFF, 0, 0);
    it.SetScreenPens(@ptrCast(screen), &pens);
    try testing.expectEqual(_style.greyOf(graphics.penRGB(0xFF, 0, 0)), dri.pens[sc.FILLPEN]);
    it.SetScreenPens(@ptrCast(screen), null);

    // A window with no border, or one never active, keeps the screen's.
    const plain = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 40 },
        .{ .tag = wn.WA_Top, .data = 30 },
        .{ .tag = wn.WA_Width, .data = 20 },
        .{ .tag = wn.WA_Height, .data = 10 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{},
    }).?;
    try testing.expectEqual(&screen.draw_info, _gadget.info(@ptrCast(@alignCast(plain))).draw_info);

    it.CloseWindow(plain);
    it.CloseWindow(other);
    it.CloseWindow(w);
    it.DisposeObject(bar);
    try testing.expect(it.CloseScreen(@ptrCast(screen)));
    display.down(ib);
    try tearDown(ib);
}

test "screens: the dim text is mixed from the text and the ground until a colour is given" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const sc = intuition.screens;
    const it = ib.iface();
    const display = try Display.sized(ib, 80, 80, .rgb565);

    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 60 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{},
    }).?;
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    const kept: *_kscreen.Screen = @ptrCast(@alignCast(screen));
    // Black on grey: six parts of the text to four of the ground.
    try testing.expectEqual(graphics.penRGB(0x44, 0x44, 0x44), kept.pens[sc.DIMTEXTPEN]);
    try testing.expectEqual(graphics.penRGB(0x44, 0x44, 0x44), it.GetScreenDrawInfo(screen).pens[sc.DIMTEXTPEN]);

    // A new ground, the dim text left at 0: mixed again, and the system's
    // pens keep it as given.
    var pens = _kscreen.default_pens;
    pens[sc.BACKGROUNDPEN] = graphics.penRGB(0xFF, 0xFF, 0xFF);
    it.SetScreenPens(null, &pens);
    try testing.expectEqual(graphics.penRGB(0x66, 0x66, 0x66), kept.pens[sc.DIMTEXTPEN]);
    var got: [sc.NUMDRIPENS]graphics.Pen = undefined;
    _ = it.GetPrefs(&[_]TagItem{ .{ .tag = intuition.IPREFS_Pens, .data = @intFromPtr(&got) }, .{} });
    try testing.expectEqual(@as(graphics.Pen, 0), got[sc.DIMTEXTPEN]);

    // Given, it is that colour, whatever the ground.
    pens[sc.DIMTEXTPEN] = graphics.penRGB(0x12, 0x34, 0x56);
    it.SetScreenPens(null, &pens);
    try testing.expectEqual(graphics.penRGB(0x12, 0x34, 0x56), kept.pens[sc.DIMTEXTPEN]);

    // A part whose text is not the screen's mixes its own.
    it.SetScreenPens(null, null);
    const red_text = [_]TagItem{
        .{ .tag = intuition.style.STYLE_Part, .data = intuition.style.PART_MAIN },
        .{ .tag = intuition.style.STYLE_TextRGB, .data = graphics.penRGB(0xFF, 0, 0) },
        .{},
    };
    const _style = @import("style/_style.zig");
    const own = _style.keep(ib, &red_text).?;
    var styled: [sc.NUMDRIPENS]graphics.Pen = undefined;
    it.StylePens(it.GetScreenDrawInfo(screen), own, intuition.style.PART_MAIN, &styled);
    try testing.expectEqual(sc.dimText(graphics.penRGB(0xFF, 0, 0), kept.pens[sc.BACKGROUNDPEN]), styled[sc.DIMTEXTPEN]);
    it.StylePens(it.GetScreenDrawInfo(screen), null, intuition.style.PART_MAIN, &styled);
    try testing.expectEqual(kept.pens[sc.DIMTEXTPEN], styled[sc.DIMTEXTPEN]);
    _style.drop(ib, own);

    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "screens: composed, the ground has no buffer, and is its pens wherever a window leaves it" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const sc = intuition.screens;
    const layers = sdk.layers;
    const it = ib.iface();
    const display = try Display.sized(ib, 80, 80, .rgb565);
    display.board.info.flags |= sdk.rtg.boards.RTGBF_COMPOSE;
    // Closed, a window goes at once rather than fading on the input task;
    // and a small shadow, whose picture the tests' memory has room for.
    ib.window_fade = 0;
    ib.window_shadow = 3;

    const screen = it.OpenScreenTagList(&[_]TagItem{ .{ .tag = sc.SA_Title, .data = @intFromPtr("Composed") }, .{} }).?;
    const kept: *_kscreen.Screen = @ptrCast(@alignCast(screen));
    // The bar has a buffer, the ground none.
    var composed: u32 = 0;
    ib.layers_base.GetLayerAttrs(kept.bar.?, &[_]TagItem{ .{ .tag = layers.LATAG_GetComposed, .data = @intFromPtr(&composed) }, .{} });
    try testing.expectEqual(@as(u32, 1), composed);
    ib.layers_base.GetLayerAttrs(kept.ground.?, &[_]TagItem{ .{ .tag = layers.LATAG_GetComposed, .data = @intFromPtr(&composed) }, .{} });
    try testing.expectEqual(@as(u32, 0), composed);
    const ground = display.pixel(70, 70);
    try testing.expect(ground != 0);

    // A window with a shadow over it, taken away: the ground is painted
    // again where it was, and its shadow is gone.
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 10 },
        .{ .tag = wn.WA_Top, .data = 20 },
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{ .tag = wn.WA_CustomScreen, .data = @intFromPtr(screen) },
        .{},
    }).?;
    // Its frame, and its shadow below it.
    try testing.expect(display.pixel(10, 35) != ground);
    try testing.expect(display.pixel(30, 50) != ground);
    it.CloseWindow(w);
    for (12..80) |y| for (0..80) |x| try testing.expectEqual(ground, display.pixel(x, y));

    // New pens reach it: the ground is painted in the new background.
    var pens = kept.pens;
    pens[sc.BACKGROUNDPEN] = graphics.penRGB(0xFF, 0, 0);
    it.SetScreenPens(screen, &pens);
    try testing.expectEqual(@as(u16, 0xF800), display.pixel(70, 70));
    try testing.expectEqual(@as(u16, 0xF800), display.pixel(5, 40));

    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

/// A desktop's ground for the tests: one colour, the program's to change.
const Painted = struct {
    hook: utility.Hook,
    gb: *sdk.interface.graphics.GraphicsBase,
    pen: graphics.Pen,

    fn paint(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
        const p: *Painted = @fieldParentPtr("hook", hook);
        const rp: *graphics.RastPort = @ptrCast(@alignCast(object.?));
        const msg: *const graphics.BackFillMsg = @ptrCast(@alignCast(message.?));
        p.gb.SetRPAttrs(rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = p.pen }, .{} });
        p.gb.RectFill(rp, &msg.area);
        return 0;
    }
};

test "windows: with no buffer, a window is what its backfill paints, wherever it is seen" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const sc = intuition.screens;
    const layers = sdk.layers;
    const it = ib.iface();
    const display = try Display.sized(ib, 80, 80, .rgb565);
    display.board.info.flags |= sdk.rtg.boards.RTGBF_COMPOSE;
    ib.window_fade = 0;
    ib.window_shadow = 3;

    const screen = it.OpenScreenTagList(&[_]TagItem{ .{ .tag = sc.SA_Title, .data = @intFromPtr("Desk") }, .{} }).?;
    var ground = Painted{ .hook = .{ .entry = &Painted.paint }, .gb = ib.graphics_base, .pen = graphics.penRGB(0, 0, 0xFF) };
    const desk = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 80 },
        .{ .tag = wn.WA_Height, .data = 68 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Backdrop, .data = 1 },
        .{ .tag = wn.WA_SimpleRefresh, .data = 1 },
        .{ .tag = wn.WA_BackFill, .data = @intFromPtr(&ground.hook) },
        .{ .tag = wn.WA_NoBuffer, .data = 1 },
        .{ .tag = wn.WA_CustomScreen, .data = @intFromPtr(screen) },
        .{},
    }).?;
    var layer: usize = 0;
    it.GetWindowAttrs(desk, &[_]TagItem{ .{ .tag = wn.WA_Layer, .data = @intFromPtr(&layer) }, .{} });
    const desk_layer: *layers.Layer = @ptrFromInt(layer);
    var composed: u32 = 1;
    ib.layers_base.GetLayerAttrs(desk_layer, &[_]TagItem{ .{ .tag = layers.LATAG_GetComposed, .data = @intFromPtr(&composed) }, .{} });
    try testing.expectEqual(@as(u32, 0), composed);
    try testing.expectEqual(@as(u16, 0x001F), display.pixel(40, 40));

    // Drawn into, it shows nothing of it: it is its hook.
    var rp: usize = 0;
    it.GetWindowAttrs(desk, &[_]TagItem{ .{ .tag = wn.WA_RastPort, .data = @intFromPtr(&rp) }, .{} });
    ib.graphics_base.SetRPAttrs(@ptrFromInt(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(0xFF, 0, 0) }, .{} });
    ib.graphics_base.RectFill(@ptrFromInt(rp), &.{ .max_x = 80, .max_y = 68 });
    try testing.expectEqual(@as(u16, 0x001F), display.pixel(40, 40));

    // What the hook paints changes; painted again over a part, that part
    // shows it.
    ground.pen = graphics.penRGB(0, 0xFF, 0);
    ib.layers_base.RefillLayer(desk_layer, &.{ .min_x = 0, .min_y = 0, .max_x = 40, .max_y = 30 });
    try testing.expectEqual(@as(u16, 0x07E0), display.pixel(10, 20));
    try testing.expectEqual(@as(u16, 0x001F), display.pixel(60, 60));

    // A window with a shadow over it, closed: what it covered is painted
    // by the hook as it is now.
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 30 },
        .{ .tag = wn.WA_Top, .data = 30 },
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{ .tag = wn.WA_CustomScreen, .data = @intFromPtr(screen) },
        .{},
    }).?;
    try testing.expect(display.pixel(30, 40) != 0x001F);
    it.CloseWindow(w);
    try testing.expectEqual(@as(u16, 0x07E0), display.pixel(31, 31));
    try testing.expectEqual(@as(u16, 0x07E0), display.pixel(35, 62));
    try testing.expectEqual(@as(u16, 0x001F), display.pixel(70, 70));

    // With a border, the same tag is no use: it has a buffer.
    const framed = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 30 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{ .tag = wn.WA_BackFill, .data = @intFromPtr(&ground.hook) },
        .{ .tag = wn.WA_NoBuffer, .data = 1 },
        .{ .tag = wn.WA_CustomScreen, .data = @intFromPtr(screen) },
        .{},
    }).?;
    it.GetWindowAttrs(framed, &[_]TagItem{ .{ .tag = wn.WA_Layer, .data = @intFromPtr(&layer) }, .{} });
    ib.layers_base.GetLayerAttrs(@ptrFromInt(layer), &[_]TagItem{ .{ .tag = layers.LATAG_GetComposed, .data = @intFromPtr(&composed) }, .{} });
    try testing.expectEqual(@as(u32, 1), composed);
    it.CloseWindow(framed);

    it.CloseWindow(desk);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "input: a window that stops being the active one takes the keys from its field" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const display = try Display.sized(ib, 80, 80, .rgb565);

    var buffer: [16]u8 = @splat(0);
    const field = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 4 },
        .{ .tag = gc.GA_Top, .data = 14 },
        .{ .tag = gc.GA_Width, .data = 40 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.STRINGA_Buffer, .data = @intFromPtr(&buffer) },
        .{ .tag = gc.STRINGA_MaxChars, .data = buffer.len },
        .{},
    }).?;
    const typing = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 60 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(field) },
        .{},
    }).?;
    try testing.expect(it.ActivateGadget(field, typing, null));
    rawKey(ib, 0x20); // 'a'
    try testing.expectEqual(@as(u8, 'a'), buffer[0]);

    // Another window opens as the active one, with no press anywhere: the
    // field has lost the keys, and the next one is the new window's.
    const other = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 44 },
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_RAWKEY },
        .{},
    }).?;
    try testing.expect(ib.active_window == @as(*_window.Window, @ptrCast(@alignCast(other))));
    try testing.expect(ib.input.active == null);
    rawKey(ib, 0x35); // 'b'
    try testing.expectEqual(@as(u8, 0), buffer[1]);
    const told = it.GetIMsg(other).?;
    try testing.expectEqual(wn.IDCMP_RAWKEY, told.class);
    try testing.expectEqual(@as(u32, 0x35), told.code);
    it.ReplyIMsg(told);
    while (it.GetIMsg(other)) |more| it.ReplyIMsg(more);

    // The first window made the active one again: its field waits to be
    // chosen, as a window's does that was pressed back to the front.
    it.ActivateWindow(typing);
    try testing.expect(ib.active_window == @as(*_window.Window, @ptrCast(@alignCast(typing))));
    try testing.expect(ib.input.active == null);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, typing, wn.WA_Screen));
    it.CloseWindow(other);
    it.CloseWindow(typing);
    it.DisposeObject(field);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "input: a window that never takes the activation is pressed beside a field being typed into" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const display = try Display.sized(ib, 80, 80, .rgb565);

    var buffer: [16]u8 = @splat(0);
    const field = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 4 },
        .{ .tag = gc.GA_Top, .data = 14 },
        .{ .tag = gc.GA_Width, .data = 40 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.STRINGA_Buffer, .data = @intFromPtr(&buffer) },
        .{ .tag = gc.STRINGA_MaxChars, .data = buffer.len },
        .{},
    }).?;
    const typing = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 60 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(field) },
        .{},
    }).?;
    try testing.expect(it.ActivateGadget(field, typing, null));

    const key = it.NewObjectTagList(null, classusr.BUTTONGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_ID, .data = 3 },
        .{ .tag = gc.GA_Left, .data = 0 },
        .{ .tag = gc.GA_Top, .data = 0 },
        .{ .tag = gc.GA_Width, .data = 30 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{},
    }).?;
    const keys = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 44 },
        .{ .tag = wn.WA_Width, .data = 30 },
        .{ .tag = wn.WA_Height, .data = 10 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_NoActivate, .data = 1 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(key) },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_GADGETUP },
        .{},
    }).?;
    // Opened, and asked to be, it is not the active window.
    const kept: *_window.Window = @ptrCast(@alignCast(keys));
    try testing.expect(kept.flags & wn.WFLG_NOACTIVATE != 0);
    try testing.expect(ib.active_window == @as(*_window.Window, @ptrCast(@alignCast(typing))));
    it.ActivateWindow(keys);
    try testing.expect(ib.active_window == @as(*_window.Window, @ptrCast(@alignCast(typing))));

    // Its button pressed and let go: it reports, and the field still has
    // the keys in the window that is still active.
    click(ib, 10, 48);
    const told = it.GetIMsg(keys).?;
    try testing.expectEqual(wn.IDCMP_GADGETUP, told.class);
    it.ReplyIMsg(told);
    try testing.expect(ib.input.active == field);
    try testing.expect(ib.active_window == @as(*_window.Window, @ptrCast(@alignCast(typing))));
    // And the field takes a key after it.
    rawKey(ib, 0x20); // 'a'
    try testing.expectEqual(@as(u8, 'a'), buffer[0]);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, typing, wn.WA_Screen));
    it.CloseWindow(keys);
    it.DisposeObject(key);
    it.CloseWindow(typing);
    it.DisposeObject(field);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "input: clicks, keys and ticks to the active window; the border gadgets act" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const ie = sdk.devices.inputevent;
    const display = try Display.up(ib);
    const lb: *sdk.interface.layers.LayersBase = ib.layers_base;

    // Something to be in front of, out of the way in the bottom right.
    const other = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 54 },
        .{ .tag = wn.WA_Top, .data = 30 },
        .{ .tag = wn.WA_Width, .data = 10 },
        .{ .tag = wn.WA_Height, .data = 10 },
        .{},
    }).?;
    const listen = wn.IDCMP_MOUSEBUTTONS | wn.IDCMP_RAWKEY | wn.IDCMP_INTUITICKS | wn.IDCMP_CLOSEWINDOW |
        wn.IDCMP_CHANGEWINDOW | wn.IDCMP_NEWSIZE | wn.IDCMP_ACTIVEWINDOW;
    // Close 4..18, drag bar 19..25, zoom 26..42, depth 43..59; the size
    // gadget in the bottom right corner.
    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 4 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 56 },
        .{ .tag = wn.WA_Height, .data = 26 },
        .{ .tag = wn.WA_MinWidth, .data = 20 },
        .{ .tag = wn.WA_MinHeight, .data = 15 },
        .{ .tag = wn.WA_CloseGadget, .data = 1 },
        .{ .tag = wn.WA_DepthGadget, .data = 1 },
        .{ .tag = wn.WA_SizeGadget, .data = 1 },
        .{ .tag = wn.WA_DragBar, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = listen },
        .{},
    }).?;
    var got: [8]intuition.IntuiMessage = undefined;

    // A click inside: active first, then the button down and up, where it
    // was in the window.
    click(ib, 14, 27);
    try testing.expectEqual(@as(usize, 3), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_ACTIVEWINDOW, got[0].class);
    try testing.expectEqual(wn.IDCMP_MOUSEBUTTONS, got[1].class);
    try testing.expectEqual(wn.SELECTDOWN, got[1].code);
    try testing.expectEqual(@as(i32, 10), got[1].mouse_x);
    try testing.expectEqual(@as(i32, 15), got[1].mouse_y);
    try testing.expectEqual(wn.SELECTUP, got[2].code);

    // A key, with its qualifier.
    const key: ie.InputEvent = .{ .class = ie.IECLASS_RAWKEY, .code = 0x20, .qualifier = ie.IEQUALIFIER_LSHIFT };
    _input.handle(ib, &key);
    // Asked for as characters, a key that makes one comes as that character
    // - through the default keymap, "deutsch", so the key where Y is on a
    // US keyboard is a z - and a cursor key still comes as a rawkey.
    try testing.expect(ib.iface().ModifyIDCMP(w, listen | wn.IDCMP_VANILLAKEY));
    const z: ie.InputEvent = .{ .class = ie.IECLASS_RAWKEY, .code = 0x15 };
    _input.handle(ib, &z);
    const up: ie.InputEvent = .{ .class = ie.IECLASS_RAWKEY, .code = 0x4C };
    _input.handle(ib, &up);
    try testing.expectEqual(@as(usize, 3), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_RAWKEY, got[0].class);
    try testing.expectEqual(wn.IDCMP_VANILLAKEY, got[1].class);
    try testing.expectEqual(@as(u32, 'z'), got[1].code);
    try testing.expectEqual(wn.IDCMP_RAWKEY, got[2].class);
    try testing.expect(ib.iface().ModifyIDCMP(w, listen));
    _input.handle(ib, &key);
    // Two ticks while the first is not replied are one; replied, the next
    // comes.
    const tick: ie.InputEvent = .{ .class = ie.IECLASS_TIMER };
    _input.handle(ib, &tick);
    _input.handle(ib, &tick);
    try testing.expectEqual(@as(usize, 2), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_RAWKEY, got[0].class);
    try testing.expectEqual(@as(u32, 0x20), got[0].code);
    try testing.expectEqual(ie.IEQUALIFIER_LSHIFT, got[0].qualifier);
    try testing.expectEqual(wn.IDCMP_INTUITICKS, got[1].class);
    _input.handle(ib, &tick);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));

    // The drag bar: held, moved by two and one, let go.
    pointerEvent(ib, ie.IECODE_LBUTTON, 22, 14);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 24, 15);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 24, 15);
    try testing.expectEqual(@as(usize, 6), windowAttr(ib, w, wn.WA_Left));
    try testing.expectEqual(@as(usize, 13), windowAttr(ib, w, wn.WA_Top));
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_CHANGEWINDOW, got[0].class);

    // The size gadget, now at 6+56-5, 13+26-3: two narrower, two shorter,
    // and let go where the pointer stood - one more NEWSIZE says the
    // sizing is over.
    pointerEvent(ib, ie.IECODE_LBUTTON, 57, 36);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 55, 34);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 55, 34);
    try testing.expectEqual(@as(usize, 54), windowAttr(ib, w, wn.WA_Width));
    try testing.expectEqual(@as(usize, 24), windowAttr(ib, w, wn.WA_Height));
    try testing.expectEqual(@as(usize, 3), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_NEWSIZE, got[0].class);
    try testing.expectEqual(wn.IDCMP_NEWSIZE, got[2].class);

    // The close gadget let go somewhere else does nothing; let go over it,
    // it says so - and the window stays open until the program closes it.
    pointerEvent(ib, ie.IECODE_LBUTTON, 10, 16);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 10, 30);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 10, 30);
    try testing.expectEqual(@as(usize, 0), drainMessages(ib, w, &got));
    click(ib, 10, 16);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_CLOSEWINDOW, got[0].class);

    // The depth gadget: in front, so to the back; then to the front again.
    const layer: *sdk.layers.Layer = @ptrFromInt(windowAttr(ib, w, wn.WA_Layer));
    var in_front: usize = 0;
    const ask = [_]TagItem{ .{ .tag = sdk.layers.LATAG_GetInFront, .data = @intFromPtr(&in_front) }, .{} };
    lb.GetLayerAttrs(layer, &ask);
    try testing.expectEqual(@as(usize, 0), in_front);
    click(ib, 50, 16);
    lb.GetLayerAttrs(layer, &ask);
    try testing.expect(in_front != 0);
    click(ib, 50, 16);
    lb.GetLayerAttrs(layer, &ask);
    try testing.expectEqual(@as(usize, 0), in_front);

    // A press on the other window makes it active; this one is told nothing
    // it did not ask for.
    click(ib, 62, 38);
    try testing.expectEqual(@as(usize, 1), windowAttr(ib, other, wn.WA_Active));
    _ = drainMessages(ib, w, &got);

    const s: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    ib.iface().CloseWindow(w);
    ib.iface().CloseWindow(other);
    try testing.expect(ib.iface().CloseScreen(s));
    display.down(ib);
    try tearDown(ib);
}

test "input: the depth gadget brings a covered window forward and sends an uncovered one back" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const ie = sdk.devices.inputevent;
    const display = try Display.sized(ib, 112, 56, .rgb565);
    const lb: *sdk.interface.layers.LayersBase = ib.layers_base;

    // Three windows, each in front of the one before: the first a
    // GimmeZeroZero one, whose interior is a layer in front of its own;
    // the second over its bottom right; the third clear of both. At an
    // eight-row font a depth gadget is the last seventeen columns.
    const Opened = struct {
        fn at(it: anytype, left: usize, top: usize, gimme: bool) *intuition.Window {
            return it.OpenWindowTagList(&[_]TagItem{
                .{ .tag = wn.WA_Left, .data = left },
                .{ .tag = wn.WA_Top, .data = top },
                .{ .tag = wn.WA_Width, .data = 42 },
                .{ .tag = wn.WA_Height, .data = 22 },
                .{ .tag = wn.WA_DepthGadget, .data = 1 },
                .{ .tag = wn.WA_DragBar, .data = 1 },
                .{ .tag = wn.WA_GimmeZeroZero, .data = @intFromBool(gimme) },
                .{},
            }).?;
        }
    };
    const first = Opened.at(ib.iface(), 2, 12, true);
    const second = Opened.at(ib.iface(), 24, 24, false);
    const clear = Opened.at(ib.iface(), 68, 30, false);
    const first_layer: *sdk.layers.Layer = @ptrFromInt(windowAttr(ib, first, wn.WA_Layer));
    const second_layer: *sdk.layers.Layer = @ptrFromInt(windowAttr(ib, second, wn.WA_Layer));

    const Order = struct {
        /// Whether `front` is somewhere in front of `back`.
        fn before(layers_base: *sdk.interface.layers.LayersBase, front: *sdk.layers.Layer, back: *sdk.layers.Layer) bool {
            var at: usize = @intFromPtr(back);
            while (at != 0) {
                var next: usize = 0;
                const ask = [_]TagItem{ .{ .tag = sdk.layers.LATAG_GetInFront, .data = @intFromPtr(&next) }, .{} };
                layers_base.GetLayerAttrs(@ptrFromInt(at), &ask);
                if (next == @intFromPtr(front)) return true;
                at = next;
            }
            return false;
        }
    };
    try testing.expect(Order.before(lb, second_layer, first_layer));

    // The second: nothing that overlaps it is in front of it - the third
    // is, but elsewhere - so to the back, behind the first.
    click(ib, 24 + 36, 27);
    try testing.expect(Order.before(lb, first_layer, second_layer));

    // The first, now uncovered: to the back as well, its interior with it.
    click(ib, 2 + 36, 15);
    try testing.expect(Order.before(lb, second_layer, first_layer));

    // Again: the second covers it now, so to the front.
    click(ib, 2 + 36, 15);
    try testing.expect(Order.before(lb, first_layer, second_layer));

    // The second, covered, with Shift held: to the back all the same.
    const down: ie.InputEvent = .{ .class = ie.IECLASS_NEWPOINTERPOS, .code = ie.IECODE_LBUTTON, .qualifier = ie.IEQUALIFIER_LSHIFT, .x = 24 + 36, .y = 27 };
    const up: ie.InputEvent = .{ .class = ie.IECLASS_NEWPOINTERPOS, .code = ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, .qualifier = ie.IEQUALIFIER_LSHIFT, .x = 24 + 36, .y = 27 };
    _input.handle(ib, &down);
    _input.handle(ib, &up);
    try testing.expect(Order.before(lb, first_layer, second_layer));

    const s: *intuition.Screen = @ptrFromInt(windowAttr(ib, first, wn.WA_Screen));
    ib.iface().CloseWindow(clear);
    ib.iface().CloseWindow(second);
    ib.iface().CloseWindow(first);
    try testing.expect(ib.iface().CloseScreen(s));
    display.down(ib);
    try tearDown(ib);
}

test "WA_StayInFront: in front of every ordinary window, at the back only behind its own kind, the keyboard above it" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const it = ib.iface();
    const display = try Display.sized(ib, 112, 56, .rgb565);
    const lb: *sdk.interface.layers.LayersBase = ib.layers_base;

    const At = struct {
        /// A window on the spot the others are on, of the kind asked for;
        /// one with a depth gadget further right, so that the others
        /// leave the gadget clear.
        fn open(i: anytype, kind: enum { ordinary, depth, gimme, stays, above, backdrop }) *intuition.Window {
            return i.OpenWindowTagList(&[_]TagItem{
                .{ .tag = wn.WA_Left, .data = if (kind == .depth) 24 else 2 },
                .{ .tag = wn.WA_Top, .data = if (kind == .stays) 24 else 12 },
                .{ .tag = wn.WA_Width, .data = 42 },
                .{ .tag = wn.WA_Height, .data = if (kind == .stays) 10 else 22 },
                .{ .tag = wn.WA_DepthGadget, .data = @intFromBool(kind == .depth) },
                .{ .tag = wn.WA_GimmeZeroZero, .data = @intFromBool(kind == .gimme) },
                .{ .tag = wn.WA_Borderless, .data = @intFromBool(kind == .stays or kind == .above) },
                .{ .tag = wn.WA_StayInFront, .data = @intFromBool(kind == .stays or kind == .backdrop) },
                .{ .tag = _window.WA_Above, .data = @intFromBool(kind == .above) },
                .{ .tag = wn.WA_Backdrop, .data = @intFromBool(kind == .backdrop) },
                .{},
            }).?;
        }
        fn layer(w: *intuition.Window) *sdk.layers.Layer {
            return @as(*_window.Window, @ptrCast(@alignCast(w))).layer;
        }
        /// Whether `front` is somewhere in front of `back`.
        fn before(layers_base: *sdk.interface.layers.LayersBase, front: *intuition.Window, back: *intuition.Window) bool {
            return inFrontOf(layers_base, layer(front), layer(back));
        }
        fn inFrontOf(layers_base: *sdk.interface.layers.LayersBase, front: *sdk.layers.Layer, back: *sdk.layers.Layer) bool {
            var at: usize = @intFromPtr(back);
            while (at != 0) {
                var next: usize = 0;
                const ask = [_]TagItem{ .{ .tag = sdk.layers.LATAG_GetInFront, .data = @intFromPtr(&next) }, .{} };
                layers_base.GetLayerAttrs(@ptrFromInt(at), &ask);
                if (next == @intFromPtr(front)) return true;
                at = next;
            }
            return false;
        }
    };

    // An ordinary window opened after the dock goes behind it, and stays
    // there when it is brought to the front, or put in front of the dock.
    const dock = At.open(it, .stays);
    const plain = At.open(it, .ordinary);
    try testing.expect(At.before(lb, dock, plain));
    try testing.expectEqual(@as(usize, 1), windowAttr(ib, dock, wn.WA_StayInFront));
    try testing.expectEqual(@as(usize, 0), windowAttr(ib, plain, wn.WA_StayInFront));
    it.WindowToFront(plain);
    try testing.expect(At.before(lb, dock, plain));
    it.MoveWindowInFrontOf(plain, dock);
    try testing.expect(At.before(lb, dock, plain));
    // The dock to the back: there is no other of its kind, so it stays.
    it.WindowToBack(dock);
    try testing.expect(At.before(lb, dock, plain));

    // A second dock opens in front of the first; to the back it goes
    // behind the first, in front of the ordinary window still.
    const second = At.open(it, .stays);
    try testing.expect(At.before(lb, second, dock));
    it.WindowToBack(second);
    try testing.expect(At.before(lb, dock, second));
    try testing.expect(At.before(lb, second, plain));
    it.WindowToFront(second);
    try testing.expect(At.before(lb, second, dock));

    // A GimmeZeroZero window opened now: its interior in front of its
    // border, both behind the docks.
    const gimme = At.open(it, .gimme);
    const gimme_w: *_window.Window = @ptrCast(@alignCast(gimme));
    try testing.expect(At.inFrontOf(lb, gimme_w.inner_layer.?, gimme_w.layer));
    try testing.expect(At.inFrontOf(lb, At.layer(dock), gimme_w.inner_layer.?));
    try testing.expect(At.before(lb, gimme, plain));

    // The keyboard is above them all, and a dock that opens or comes to
    // the front while it is up goes behind it.
    const keys = At.open(it, .above);
    try testing.expect(At.before(lb, keys, second));
    try testing.expectEqual(@as(usize, 1), windowAttr(ib, keys, wn.WA_StayInFront));
    const third = At.open(it, .stays);
    try testing.expect(At.before(lb, keys, third));
    try testing.expect(At.before(lb, third, second));
    it.WindowToFront(dock);
    try testing.expect(At.before(lb, keys, dock));
    try testing.expect(At.before(lb, dock, third));
    it.CloseWindow(keys);
    it.CloseWindow(third);
    it.CloseWindow(gimme);

    // A backdrop window asking to stay in front is a backdrop window.
    const back = At.open(it, .backdrop);
    try testing.expectEqual(@as(usize, 0), windowAttr(ib, back, wn.WA_StayInFront));
    try testing.expect(At.before(lb, plain, back));
    it.CloseWindow(back);

    // The depth gadget of a window only the docks overlap from in front
    // sends it to the back: nothing of its kind covers it. Pressed again,
    // the ordinary window now over its left part brings it forward,
    // behind the docks still.
    const deep = At.open(it, .depth);
    try testing.expect(At.before(lb, deep, plain));
    click(ib, 24 + 36, 15);
    try testing.expect(At.before(lb, plain, deep));
    click(ib, 24 + 36, 15);
    try testing.expect(At.before(lb, deep, plain));
    try testing.expect(At.before(lb, dock, deep));

    const s: *intuition.Screen = @ptrFromInt(windowAttr(ib, plain, wn.WA_Screen));
    it.CloseWindow(deep);
    it.CloseWindow(second);
    it.CloseWindow(dock);
    it.CloseWindow(plain);
    try testing.expect(it.CloseScreen(s));
    display.down(ib);
    try tearDown(ib);
}

/// A key pressed and let go, as the input chain delivers one.
fn rawKey(ib: *IntuitionBase, code: u32) void {
    const ie = sdk.devices.inputevent;
    const down: ie.InputEvent = .{ .class = ie.IECLASS_RAWKEY, .code = code };
    _input.handle(ib, &down);
    const up: ie.InputEvent = .{ .class = ie.IECLASS_RAWKEY, .code = code | ie.IECODE_UP_PREFIX };
    _input.handle(ib, &up);
}

/// A key pressed and let go with Shift held.
fn shiftedKey(ib: *IntuitionBase, code: u32) void {
    const ie = sdk.devices.inputevent;
    const down: ie.InputEvent = .{ .class = ie.IECLASS_RAWKEY, .code = code, .qualifier = ie.IEQUALIFIER_LSHIFT };
    _input.handle(ib, &down);
    const up: ie.InputEvent = .{ .class = ie.IECLASS_RAWKEY, .code = code | ie.IECODE_UP_PREFIX, .qualifier = ie.IEQUALIFIER_LSHIFT };
    _input.handle(ib, &up);
}

/// A key pressed and let go with `qualifier` held.
fn heldKey(ib: *IntuitionBase, code: u32, qualifier: u32) void {
    const ie = sdk.devices.inputevent;
    const down: ie.InputEvent = .{ .class = ie.IECLASS_RAWKEY, .code = code, .qualifier = qualifier };
    _input.handle(ib, &down);
    const up: ie.InputEvent = .{ .class = ie.IECLASS_RAWKEY, .code = code | ie.IECODE_UP_PREFIX, .qualifier = qualifier };
    _input.handle(ib, &up);
}

fn getAttr(ib: *IntuitionBase, o: *Object, attr: utility.Tag) usize {
    var value: usize = 0;
    _ = ib.iface().GetAttr(attr, o, &value);
    return value;
}

test "a string gadget: a right-aligned cursor stays inside the field" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const display = try Display.up(ib);

    // Text pushed against the right edge, with the cursor after it - the
    // place it has nowhere to go but onto the frame.
    const left = 2;
    const width = 56;
    const field = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = left },
        .{ .tag = gc.GA_Top, .data = 2 },
        .{ .tag = gc.GA_Width, .data = width },
        .{ .tag = gc.GA_Height, .data = 12 },
        .{ .tag = gc.STRINGA_MaxChars, .data = 16 },
        .{ .tag = gc.STRINGA_Justification, .data = gc.GACT_STRINGRIGHT },
        .{ .tag = gc.STRINGA_TextVal, .data = @intFromPtr("ab") },
        .{},
    }).?;

    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(field) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;

    // Activated with the cursor past the last character: press at the far
    // right of the field, which puts it after the text.
    click(ib, left + width - 3, 6);

    // The field's own right-hand edge is the last column it may write in.
    // Nothing of the cursor may be beyond it.
    const past = left + width;
    var ink_outside = false;
    var y: i32 = 2;
    while (y < 14) : (y += 1) {
        var x: i32 = past;
        while (x < past + 8) : (x += 1) {
            if (display.pixel(@intCast(x), @intCast(y)) != 0xAD55) ink_outside = true;
        }
    }
    try testing.expect(!ink_outside);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    ib.iface().CloseWindow(w);
    try testing.expect(ib.iface().CloseScreen(screen));
    it.DisposeObject(field);
    display.down(ib);
    try tearDown(ib);
}

test "a string gadget: a press puts the cursor on the character the pointer is in" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const display = try Display.up(ib);

    // Six characters of eight columns each, the first two columns into
    // the field.
    const left = 2;
    const field = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = left },
        .{ .tag = gc.GA_Top, .data = 2 },
        .{ .tag = gc.GA_Width, .data = 60 },
        .{ .tag = gc.GA_Height, .data = 12 },
        .{ .tag = gc.STRINGA_MaxChars, .data = 16 },
        .{ .tag = gc.STRINGA_TextVal, .data = @intFromPtr("abcdef") },
        .{},
    }).?;
    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(field) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    const text = left + 2;

    // The cell of the `d`, columns 24 to 31 of the text: its first
    // column, and one in its right half, nearer the place after it.
    click(ib, text + 24, 6);
    try testing.expectEqual(@as(usize, 3), getAttr(ib, field, gc.STRINGA_BufferPos));
    click(ib, text + 30, 6);
    try testing.expectEqual(@as(usize, 3), getAttr(ib, field, gc.STRINGA_BufferPos));
    // The last column of the cell before it.
    click(ib, text + 23, 6);
    try testing.expectEqual(@as(usize, 2), getAttr(ib, field, gc.STRINGA_BufferPos));
    // Past the text: after its last character.
    click(ib, text + 54, 6);
    try testing.expectEqual(@as(usize, 6), getAttr(ib, field, gc.STRINGA_BufferPos));
    // Its first column: before the first.
    click(ib, text, 6);
    try testing.expectEqual(@as(usize, 0), getAttr(ib, field, gc.STRINGA_BufferPos));

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    ib.iface().CloseWindow(w);
    try testing.expect(ib.iface().CloseScreen(screen));
    it.DisposeObject(field);
    display.down(ib);
    try tearDown(ib);
}

/// A gadget's own edit hook: what the default edit put in, made upper case.
fn upperCase(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    _ = hook;
    const w: *intuition.SGWork = @ptrCast(@alignCast(object.?));
    const command: *const u32 = @ptrCast(@alignCast(message.?));
    if (command.* != intuition.sghooks.SGH_KEY) return 0;
    if (w.edit_op == intuition.sghooks.EO_INSERTCHAR) {
        const c = &w.work_buffer[w.buffer_pos - 1];
        if (c.* >= 'a' and c.* <= 'z') c.* -= 32;
    }
    return 1;
}

/// A global edit hook: the key `d` refused, every other left to the hook it
/// replaced, which its data holds.
fn noD(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const w: *intuition.SGWork = @ptrCast(@alignCast(object.?));
    if (w.code == 'd') {
        w.actions &= ~intuition.sghooks.SGA_USE;
        return 1;
    }
    const previous: *utility.Hook = @ptrCast(@alignCast(hook.data.?));
    return previous.entry.?(previous, object, message);
}

test "a string gadget's edit: its own hook, a global one, fixed field, no filter, Help" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.up(ib);

    var own_hook = utility.Hook{ .entry = &upperCase };
    var text = [_]u8{0} ** 16;
    const field = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 2 },
        .{ .tag = gc.GA_Top, .data = 2 },
        .{ .tag = gc.GA_Width, .data = 50 },
        .{ .tag = gc.GA_Height, .data = 12 },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{ .tag = gc.STRINGA_MaxChars, .data = text.len },
        .{ .tag = gc.STRINGA_Buffer, .data = @intFromPtr(&text) },
        .{ .tag = gc.STRINGA_EditHook, .data = @intFromPtr(&own_hook) },
        .{ .tag = gc.STRINGA_ExitHelp, .data = 1 },
        .{},
    }).?;
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(field) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_GADGETUP },
        .{},
    }).?;

    // The gadget's own hook after the default edit: upper case.
    click(ib, 4, 6);
    rawKey(ib, 0x20); // a
    rawKey(ib, 0x21); // s
    try testing.expectEqualStrings("AS", text[0..2]);

    // A global hook in front: `d` refused, the rest edited as before.
    var global = utility.Hook{ .entry = &noD };
    const previous = it.SetEditHook(&global);
    global.data = previous;
    rawKey(ib, 0x22); // d
    rawKey(ib, 0x20); // a
    try testing.expectEqualStrings("ASA", std.mem.sliceTo(&text, 0));
    try testing.expectEqual(&global, it.SetEditHook(null));

    // Help ends it, with a code of 0x5F.
    var got: [4]intuition.IntuiMessage = undefined;
    rawKey(ib, 0x5F);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_GADGETUP, got[0].class);
    try testing.expectEqual(@as(u32, 0x5F), got[0].code);

    // Fixed field: a key replaces, Backspace only moves back.
    _ = it.SetGadgetAttrsTagList(field, w, &[_]TagItem{
        .{ .tag = gc.STRINGA_EditHook, .data = 0 },
        .{ .tag = gc.STRINGA_FixedFieldMode, .data = 1 },
        .{},
    });
    click(ib, 4, 6);
    rawKey(ib, 0x21); // s over the A
    try testing.expectEqualStrings("sSA", std.mem.sliceTo(&text, 0));
    rawKey(ib, 0x41); // Backspace
    try testing.expectEqualStrings("sSA", std.mem.sliceTo(&text, 0));
    rawKey(ib, 0x20); // a, where the cursor went back to
    try testing.expectEqualStrings("aSA", std.mem.sliceTo(&text, 0));

    // No filter: a control character goes in.
    _ = it.SetGadgetAttrsTagList(field, w, &[_]TagItem{
        .{ .tag = gc.STRINGA_FixedFieldMode, .data = 0 },
        .{ .tag = gc.STRINGA_NoFilterMode, .data = 1 },
        .{},
    });
    const ctrl_a: ie.InputEvent = .{ .class = ie.IECLASS_RAWKEY, .code = 0x20, .qualifier = ie.IEQUALIFIER_CONTROL };
    _input.handle(ib, &ctrl_a);
    try testing.expectEqual(@as(u8, 0x01), text[1]);
    rawKey(ib, 0x45); // Escape
    _ = drainMessages(ib, w, &got);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(field);
    display.down(ib);
    try tearDown(ib);
}

test "a character typed by no key: into the string gadget, or to the window that listens" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.up(ib);

    var text = [_]u8{0} ** 16;
    const field = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 2 },
        .{ .tag = gc.GA_Top, .data = 2 },
        .{ .tag = gc.GA_Width, .data = 50 },
        .{ .tag = gc.GA_Height, .data = 12 },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{ .tag = gc.STRINGA_MaxChars, .data = text.len },
        .{ .tag = gc.STRINGA_Buffer, .data = @intFromPtr(&text) },
        .{},
    }).?;
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(field) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_GADGETUP | wn.IDCMP_RAWKEY },
        .{},
    }).?;
    var got: [4]intuition.IntuiMessage = undefined;

    // No gadget has the keyboard and the window hears keys only: nothing.
    const face: ie.InputEvent = .{ .class = ie.IECLASS_CHARACTER, .code = 0x1F600 };
    _input.handle(ib, &face);
    try testing.expectEqual(@as(usize, 0), drainMessages(ib, w, &got));

    // It listens for characters: the code point is the message's code.
    try testing.expect(it.ModifyIDCMP(w, wn.IDCMP_GADGETUP | wn.IDCMP_VANILLAKEY));
    _input.handle(ib, &face);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_VANILLAKEY, got[0].class);
    // The event says nothing of the keys held: a Shift that is down
    // stays down through it, and is the message's.
    const shift_down: ie.InputEvent = .{ .class = ie.IECLASS_RAWKEY, .code = 0x60, .qualifier = ie.IEQUALIFIER_LSHIFT };
    _input.handle(ib, &shift_down);
    _ = drainMessages(ib, w, &got);
    _input.handle(ib, &face);
    try testing.expectEqual(ie.IEQUALIFIER_LSHIFT, ib.input.qualifier);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(ie.IEQUALIFIER_LSHIFT, got[0].qualifier & ie.IEQUALIFIER_LSHIFT);
    const shift_up: ie.InputEvent = .{ .class = ie.IECLASS_RAWKEY, .code = 0x60 | ie.IECODE_UP_PREFIX };
    _input.handle(ib, &shift_up);
    _ = drainMessages(ib, w, &got);
    try testing.expectEqual(@as(u32, 0), ib.input.qualifier);
    try testing.expectEqual(@as(u32, 0x1F600), got[0].code);
    // What is no character of a text is passed by.
    for ([_]u32{ 0x0D, 0x1B, 0x7F, 0x9B, 0xD800, 0x110000 }) |code| {
        const none: ie.InputEvent = .{ .class = ie.IECLASS_CHARACTER, .code = code };
        _input.handle(ib, &none);
    }
    try testing.expectEqual(@as(usize, 0), drainMessages(ib, w, &got));

    // The string gadget has the keyboard: the character goes into its
    // text as UTF-8, and the window is not told.
    click(ib, 4, 6);
    rawKey(ib, 0x20); // a
    _input.handle(ib, &face);
    try testing.expectEqualStrings("a\xF0\x9F\x98\x80", std.mem.sliceTo(&text, 0));
    try testing.expectEqual(@as(usize, 0), drainMessages(ib, w, &got));
    // A code that is a cursor key's number as a key is a letter here:
    // U+004F is O, and 0x4F the key Cursor Left.
    const letter: ie.InputEvent = .{ .class = ie.IECLASS_CHARACTER, .code = 'O' };
    _input.handle(ib, &letter);
    try testing.expectEqualStrings("a\xF0\x9F\x98\x80O", std.mem.sliceTo(&text, 0));
    // And what is no character leaves the text and the gadget as they are.
    const escape: ie.InputEvent = .{ .class = ie.IECLASS_CHARACTER, .code = 0x1B };
    _input.handle(ib, &escape);
    rawKey(ib, 0x21); // s
    try testing.expectEqualStrings("a\xF0\x9F\x98\x80Os", std.mem.sliceTo(&text, 0));
    rawKey(ib, 0x44); // Return
    _ = drainMessages(ib, w, &got);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(field);
    display.down(ib);
    try tearDown(ib);
}

test "a string gadget: Escape puts back what was there, whoever owns the buffer" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const display = try Display.up(ib);

    // A buffer of the caller's, and no undo room offered with it - which is
    // what a program that has text to edit actually passes. The gadget must
    // find somewhere to keep the old copy itself, or Escape does nothing
    // and says nothing.
    var mine = [_]u8{0} ** 32;
    const start = "kept";
    @memcpy(mine[0..start.len], start);
    const field = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 2 },
        .{ .tag = gc.GA_Top, .data = 2 },
        .{ .tag = gc.GA_Width, .data = 50 },
        .{ .tag = gc.GA_Height, .data = 12 },
        .{ .tag = gc.STRINGA_MaxChars, .data = mine.len },
        .{ .tag = gc.STRINGA_Buffer, .data = @intFromPtr(&mine) },
        .{},
    }).?;

    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(field) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;

    // Activated, typed into, then Escape.
    click(ib, 10, 6);
    rawKey(ib, 0x21); // 'x'
    rawKey(ib, 0x32); // 'm'
    try testing.expect(firstChar(ib, field) != 'k');
    rawKey(ib, 0x45); // Escape
    try testing.expectEqualStrings("kept", mine[0..4]);

    // The buffer is the caller's and is not swapped for another one later:
    // a gadget that took its own would have nothing pointing at it.
    var other = [_]u8{0} ** 32;
    const swap = [_]TagItem{ .{ .tag = gc.STRINGA_Buffer, .data = @intFromPtr(&other) }, .{} };
    _ = ib.iface().SetGadgetAttrsTagList(field, @ptrCast(@alignCast(w)), &swap);
    click(ib, 4, 6);
    rawKey(ib, 0x21); // 'x'
    // What was typed went into the caller's buffer, and the one offered
    // afterwards was never taken up.
    try testing.expect(!std.mem.eql(u8, mine[0..4], "kept"));
    try testing.expectEqual(@as(u8, 0), other[0]);
    rawKey(ib, 0x45);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    ib.iface().CloseWindow(w);
    try testing.expect(ib.iface().CloseScreen(screen));
    it.DisposeObject(field);
    display.down(ib);
    try tearDown(ib);
}

test "a string gadget: typed into, moved about - Shift to the ends - finished and cancelled" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.up(ib);

    // Its own buffer, with what it starts with written in.
    const field = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 4 },
        .{ .tag = gc.GA_Top, .data = 4 },
        .{ .tag = gc.GA_Width, .data = 50 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.GA_ID, .data = 5 },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{ .tag = gc.STRINGA_MaxChars, .data = 16 },
        .{ .tag = gc.STRINGA_TextVal, .data = @intFromPtr("ab") },
        .{},
    }).?;
    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 28 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(field) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_GADGETUP },
        .{},
    }).?;
    var got: [4]intuition.IntuiMessage = undefined;
    const buffer: [*:0]const u8 = @ptrFromInt(getAttr(ib, field, gc.STRINGA_Buffer));
    try testing.expectEqualStrings("ab", std.mem.span(buffer));

    // Pressed: it takes the keys. 'c' goes in at the cursor, which the
    // press put at the end of what is there.
    pointerEvent(ib, ie.IECODE_LBUTTON, 40, 12 + 8);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 40, 12 + 8);
    rawKey(ib, 0x33); // c
    try testing.expectEqualStrings("abc", std.mem.span(buffer));

    // Left twice and a character goes in between the others.
    rawKey(ib, 0x4F); // cursor left
    rawKey(ib, 0x4F);
    rawKey(ib, 0x21); // s
    try testing.expectEqualStrings("asbc", std.mem.span(buffer));

    // Backspace takes out what is before the cursor.
    rawKey(ib, 0x41);
    try testing.expectEqualStrings("abc", std.mem.span(buffer));

    // With Shift, the cursor keys go to the end and the start.
    shiftedKey(ib, 0x4E); // cursor right
    rawKey(ib, 0x22); // d
    try testing.expectEqualStrings("abcd", std.mem.span(buffer));
    shiftedKey(ib, 0x4F); // cursor left
    rawKey(ib, 0x32); // x
    try testing.expectEqualStrings("xabcd", std.mem.span(buffer));

    // Shift-Backspace takes out everything before the cursor,
    // Shift-Delete everything after it.
    rawKey(ib, 0x4E);
    shiftedKey(ib, 0x41);
    try testing.expectEqualStrings("bcd", std.mem.span(buffer));
    shiftedKey(ib, 0x4E);
    rawKey(ib, 0x4F);
    shiftedKey(ib, 0x46);
    try testing.expectEqualStrings("bc", std.mem.span(buffer));
    shiftedKey(ib, 0x4F);
    rawKey(ib, 0x20); // a
    try testing.expectEqualStrings("abc", std.mem.span(buffer));

    // Return finishes it, and the window hears that it was let go.
    rawKey(ib, 0x44);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_GADGETUP, got[0].class);

    // Typed into again and cancelled: what it held when it was activated
    // is what it holds afterwards.
    pointerEvent(ib, ie.IECODE_LBUTTON, 40, 12 + 8);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 40, 12 + 8);
    rawKey(ib, 0x33);
    rawKey(ib, 0x33);
    try testing.expectEqualStrings("abccc", std.mem.span(buffer));
    rawKey(ib, 0x45); // escape
    try testing.expectEqualStrings("abc", std.mem.span(buffer));

    // A number written in is the text, and the text read back is a number.
    const set = [_]TagItem{ .{ .tag = gc.STRINGA_LongVal, .data = @bitCast(@as(isize, -42)) }, .{} };
    _ = ib.iface().SetGadgetAttrsTagList(field, @ptrCast(@alignCast(w)), &set);
    try testing.expectEqualStrings("-42", std.mem.span(buffer));
    try testing.expectEqual(@as(isize, -42), @as(isize, @bitCast(getAttr(ib, field, gc.STRINGA_LongVal))));

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    ib.iface().CloseWindow(w);
    try testing.expect(ib.iface().CloseScreen(screen));
    it.DisposeObject(field);
    display.down(ib);
    try tearDown(ib);
}

test "a string gadget: a syllable is one step, and a key's string goes in whole" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const km = sdk.keymap;
    const it = ib.iface();
    const display = try Display.up(ib);

    // The default keymap with one key changed: Q sends a syllable, three
    // characters of three bytes each.
    const default = ib.keymap_base.?.AskKeyMapDefault();
    var types: [km.HI_FIRST]u8 = undefined;
    var keys: [km.HI_FIRST]km.KeyMapEntry = undefined;
    @memcpy(&types, default.lo_key_map_types[0..km.HI_FIRST]);
    @memcpy(&keys, default.lo_key_map[0..km.HI_FIRST]);
    types[0x10] = km.KCF_STRING;
    keys[0x10] = comptime sdk.keymap.tables.string1("क्ष");
    var map = default.*;
    map.lo_key_map_types = &types;
    map.lo_key_map = &keys;

    const field = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 4 },
        .{ .tag = gc.GA_Top, .data = 4 },
        .{ .tag = gc.GA_Width, .data = 50 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.STRINGA_MaxChars, .data = 24 },
        .{ .tag = gc.STRINGA_AltKeyMap, .data = @intFromPtr(&map) },
        .{ .tag = gc.STRINGA_TextVal, .data = @intFromPtr("a") },
        .{},
    }).?;
    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 28 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(field) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    const buffer: [*:0]const u8 = @ptrFromInt(getAttr(ib, field, gc.STRINGA_Buffer));
    pointerEvent(ib, sdk.devices.inputevent.IECODE_LBUTTON, 40, 12 + 8);
    pointerEvent(ib, sdk.devices.inputevent.IECODE_LBUTTON | sdk.devices.inputevent.IECODE_UP_PREFIX, 40, 12 + 8);

    // The key's three characters go in, and the cursor is behind them.
    rawKey(ib, 0x10);
    try testing.expectEqualStrings("aक्ष", std.mem.span(buffer));
    try testing.expectEqual(@as(usize, 10), getAttr(ib, field, gc.STRINGA_BufferPos));
    rawKey(ib, 0x33); // c
    try testing.expectEqualStrings("aक्षc", std.mem.span(buffer));

    // Left over the c, then over the syllable in one step; Right back.
    rawKey(ib, 0x4F);
    rawKey(ib, 0x4F);
    try testing.expectEqual(@as(usize, 1), getAttr(ib, field, gc.STRINGA_BufferPos));
    rawKey(ib, 0x4E);
    try testing.expectEqual(@as(usize, 10), getAttr(ib, field, gc.STRINGA_BufferPos));

    // Backspace takes the character last typed: the syllable's second
    // consonant, then the sign that joined it, then the first.
    rawKey(ib, 0x41);
    try testing.expectEqualStrings("aक्c", std.mem.span(buffer));
    rawKey(ib, 0x41);
    try testing.expectEqualStrings("aकc", std.mem.span(buffer));

    // Delete takes a syllable whole.
    rawKey(ib, 0x10);
    try testing.expectEqualStrings("aकक्षc", std.mem.span(buffer));
    rawKey(ib, 0x4F);
    try testing.expectEqual(@as(usize, 4), getAttr(ib, field, gc.STRINGA_BufferPos));
    rawKey(ib, 0x46);
    try testing.expectEqualStrings("aकc", std.mem.span(buffer));

    // A string goes in whole or not at all: the 24 bytes hold the NUL,
    // 14 are taken, and the next syllable has room for two characters.
    rawKey(ib, 0x10);
    try testing.expectEqualStrings("aकक्षc", std.mem.span(buffer));
    rawKey(ib, 0x33);
    rawKey(ib, 0x33);
    rawKey(ib, 0x33);
    try testing.expectEqualStrings("aकक्षcccc", std.mem.span(buffer));
    rawKey(ib, 0x10);
    try testing.expectEqualStrings("aकक्षcccc", std.mem.span(buffer));
    try testing.expectEqual(@as(usize, 16), getAttr(ib, field, gc.STRINGA_BufferPos));

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    ib.iface().CloseWindow(w);
    try testing.expect(ib.iface().CloseScreen(screen));
    it.DisposeObject(field);
    display.down(ib);
    try tearDown(ib);
}

test "a string gadget: UTF-8 in whole, stepped over and taken out whole, and only when it fits" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.up(ib);

    // Eight bytes, the NUL among them.
    const field = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 4 },
        .{ .tag = gc.GA_Top, .data = 4 },
        .{ .tag = gc.GA_Width, .data = 50 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.STRINGA_MaxChars, .data = 8 },
        .{ .tag = gc.STRINGA_TextVal, .data = @intFromPtr("a") },
        .{},
    }).?;
    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 28 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(field) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    const buffer: [*:0]const u8 = @ptrFromInt(getAttr(ib, field, gc.STRINGA_Buffer));
    pointerEvent(ib, ie.IECODE_LBUTTON, 40, 12 + 8);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 40, 12 + 8);

    // ü has a key of its own on the default keymap, € is AltGr and e.
    rawKey(ib, 0x1A);
    heldKey(ib, 0x12, ie.IEQUALIFIER_RALT);
    try testing.expectEqualStrings("aü€", std.mem.span(buffer));
    try testing.expectEqual(@as(usize, 6), getAttr(ib, field, gc.STRINGA_BufferPos));

    // Left steps over a character, all its bytes: twice is before the ü.
    rawKey(ib, 0x4F);
    rawKey(ib, 0x4F);
    try testing.expectEqual(@as(usize, 1), getAttr(ib, field, gc.STRINGA_BufferPos));
    rawKey(ib, 0x33); // c
    try testing.expectEqualStrings("acü€", std.mem.span(buffer));

    // Seven bytes: a € more would not fit with the NUL, and stays out.
    heldKey(ib, 0x12, ie.IEQUALIFIER_RALT);
    try testing.expectEqualStrings("acü€", std.mem.span(buffer));

    // Delete takes the ü out whole, Backspace at the end the €.
    rawKey(ib, 0x46);
    try testing.expectEqualStrings("ac€", std.mem.span(buffer));
    rawKey(ib, 0x4E);
    try testing.expectEqual(@as(usize, 5), getAttr(ib, field, gc.STRINGA_BufferPos));
    rawKey(ib, 0x41);
    try testing.expectEqualStrings("ac", std.mem.span(buffer));

    // A position set inside a character goes back to where it starts.
    const set = [_]TagItem{
        .{ .tag = gc.STRINGA_TextVal, .data = @intFromPtr("ü€") },
        .{ .tag = gc.STRINGA_BufferPos, .data = 4 },
        .{},
    };
    _ = ib.iface().SetGadgetAttrsTagList(field, @ptrCast(@alignCast(w)), &set);
    try testing.expectEqual(@as(usize, 2), getAttr(ib, field, gc.STRINGA_BufferPos));
    // A text longer than the room is cut where a character starts.
    const long = [_]TagItem{ .{ .tag = gc.STRINGA_TextVal, .data = @intFromPtr("ab€€") }, .{} };
    _ = ib.iface().SetGadgetAttrsTagList(field, @ptrCast(@alignCast(w)), &long);
    try testing.expectEqualStrings("ab€", std.mem.span(buffer));

    // A letter with its mark: the cursor keys step over the two as one,
    // Delete takes both, Backspace the mark alone.
    const marked = [_]TagItem{
        .{ .tag = gc.STRINGA_TextVal, .data = @intFromPtr("e\u{301}xa\u{308}") },
        .{ .tag = gc.STRINGA_BufferPos, .data = 7 },
        .{},
    };
    _ = ib.iface().SetGadgetAttrsTagList(field, @ptrCast(@alignCast(w)), &marked);
    rawKey(ib, 0x4F);
    try testing.expectEqual(@as(usize, 4), getAttr(ib, field, gc.STRINGA_BufferPos));
    rawKey(ib, 0x4F);
    rawKey(ib, 0x4F);
    try testing.expectEqual(@as(usize, 0), getAttr(ib, field, gc.STRINGA_BufferPos));
    rawKey(ib, 0x4E);
    try testing.expectEqual(@as(usize, 3), getAttr(ib, field, gc.STRINGA_BufferPos));
    rawKey(ib, 0x46);
    try testing.expectEqualStrings("e\u{301}a\u{308}", std.mem.span(buffer));
    rawKey(ib, 0x46);
    try testing.expectEqualStrings("e\u{301}", std.mem.span(buffer));
    rawKey(ib, 0x41);
    try testing.expectEqualStrings("e", std.mem.span(buffer));

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    ib.iface().CloseWindow(w);
    try testing.expect(ib.iface().CloseScreen(screen));
    it.DisposeObject(field);
    display.down(ib);
    try tearDown(ib);
}

test "the rest of the classes: a box, words, a framed button and a group" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const ie = sdk.devices.inputevent;
    _ = ie;
    const it = ib.iface();
    const display = try Display.up(ib);

    // fillrectclass: a box of one colour, drawn where it is put.
    const red = graphics.penRGB(255, 0, 0);
    const fill = it.NewObjectTagList(null, classusr.FILLRECTCLASS, &[_]TagItem{
        .{ .tag = ic.IA_Width, .data = 8 },
        .{ .tag = ic.IA_Height, .data = 4 },
        .{ .tag = ic.IA_FGPen, .data = red },
        .{},
    }).?;
    // itexticlass: the same, but its shape is words, in the image's pen:
    // the run's own is passed over.
    const words = [_]TagItem{
        .{ .tag = intuition.IT_FrontPen, .data = graphics.penRGB(255, 0, 0) },
        .{ .tag = intuition.IT_Text, .data = @intFromPtr("Hi") },
        .{},
    };
    const label = it.NewObjectTagList(null, classusr.ITEXTICLASS, &[_]TagItem{
        .{ .tag = ic.IA_Width, .data = 20 },
        .{ .tag = ic.IA_Height, .data = 8 },
        .{ .tag = ic.IA_FGPen, .data = graphics.penRGB(255, 255, 255) },
        .{ .tag = ic.IA_Data, .data = @intFromPtr(&words) },
        .{},
    }).?;

    // A group of two framed buttons, placed inside the group's own box.
    const one = it.NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 0 },
        .{ .tag = gc.GA_Top, .data = 0 },
        .{ .tag = gc.GA_Width, .data = 12 },
        .{ .tag = gc.GA_Height, .data = 8 },
        .{ .tag = gc.GA_ID, .data = 1 },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{ .tag = intuition.icclass.ICA_TARGET, .data = intuition.icclass.ICTARGET_IDCMP },
        .{},
    }).?;
    const two = it.NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 14 },
        .{ .tag = gc.GA_Top, .data = 0 },
        .{ .tag = gc.GA_Width, .data = 12 },
        .{ .tag = gc.GA_Height, .data = 8 },
        .{ .tag = gc.GA_ID, .data = 2 },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{ .tag = intuition.icclass.ICA_TARGET, .data = intuition.icclass.ICTARGET_IDCMP },
        .{},
    }).?;
    const group = it.NewObjectTagList(null, classusr.GROUPGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 4 },
        .{ .tag = gc.GA_Top, .data = 4 },
        .{ .tag = gc.GA_Width, .data = 30 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{},
    }).?;
    var add = classusr.OpMember{ .method_id = classusr.OM_ADDMEMBER, .object = one };
    try testing.expect(it.SendMessage(group, @ptrCast(&add)) != 0);
    add.object = two;
    try testing.expect(it.SendMessage(group, @ptrCast(&add)) != 0);

    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 28 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(group) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_GADGETUP | wn.IDCMP_IDCMPUPDATE },
        .{},
    }).?;
    var got: [8]intuition.IntuiMessage = undefined;

    // The two images drawn straight into the window's RastPort.
    const rp: *graphics.RastPort = @ptrFromInt(windowAttr(ib, w, wn.WA_RastPort));
    ib.layers_base.LockLayer(@ptrFromInt(windowAttr(ib, w, wn.WA_Layer)));
    ib.iface().DrawImage(rp, fill, 40, 2);
    ib.iface().DrawImage(rp, label, 40, 8);
    ib.layers_base.UnlockLayer(@ptrFromInt(windowAttr(ib, w, wn.WA_Layer)));
    // The box is that colour all through, and stops where it ends.
    try testing.expectEqual(@as(u16, 0xF800), display.pixel(40, 12 + 2));
    try testing.expectEqual(@as(u16, 0xF800), display.pixel(47, 12 + 5));
    try testing.expectEqual(@as(u16, 0xAD55), display.pixel(48, 12 + 2));
    // The words put some ink down where there was ground.
    var ink = false;
    for (0..16) |x| {
        for (0..8) |y| {
            if (display.pixel(40 + x, 12 + 8 + y) == 0xFFFF) ink = true;
        }
    }
    try testing.expect(ink);

    // The group's second button is hit inside the group's own box: the
    // group is at 4,4 and the button 14 further on. The member tells its
    // own target which one it is - the group is the gadget the window
    // knows, so the ID in an IDCMP message would be the group's.
    click(ib, 4 + 14 + 6, 12 + 4 + 4);
    const n = drainMessages(ib, w, &got);
    try testing.expect(n >= 1);
    try testing.expectEqual(wn.IDCMP_IDCMPUPDATE, got[0].class);
    const told: [*]const TagItem = @ptrCast(@alignCast(got[0].iaddress.?));
    try testing.expectEqual(gc.GA_ID, told[0].tag);
    try testing.expectEqual(@as(usize, 2), told[0].data);

    // A press in the gap between them belongs to neither.
    click(ib, 4 + 13, 12 + 4 + 4);
    try testing.expectEqual(@as(usize, 0), drainMessages(ib, w, &got));

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    ib.iface().CloseWindow(w);
    try testing.expect(ib.iface().CloseScreen(screen));
    it.DisposeObject(group); // its members go with it
    it.DisposeObject(label);
    it.DisposeObject(fill);
    display.down(ib);
    try tearDown(ib);
}

/// The first character of what is in a line-of-text gadget.
fn firstChar(ib: *IntuitionBase, o: *Object) usize {
    const gc = intuition.gadgetclass;
    var text: usize = 0;
    _ = ib.iface().GetAttr(gc.STRINGA_TextVal, o, &text);
    if (text == 0) return 0;
    const p: [*:0]const u8 = @ptrFromInt(text);
    return p[0];
}

/// A gadget that counts the times it is taken up and put down again - the
/// two messages a group has to pass on to whichever member holds the input.
const Told = extern struct { active: u32, inactive: u32, laid_out: u32, rendered: u32 };

fn toldDispatch(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const cl: *Class = @ptrCast(hook);
    const ib: *IntuitionBase = @ptrFromInt(cl.user_data);
    const msg: *Msg = @ptrCast(@alignCast(message.?));
    const o: ?*Object = @ptrCast(object);
    const gc = intuition.gadgetclass;
    const ie = sdk.devices.inputevent;
    switch (msg.method_id) {
        gc.GM_HITTEST => return gc.GMR_GADGETHIT,
        gc.GM_RENDER => {
            intuition.instData(Told, cl, o.?).rendered += 1;
            return 0;
        },
        gc.GM_GOACTIVE => {
            intuition.instData(Told, cl, o.?).active += 1;
            return gc.GMR_MEACTIVE;
        },
        gc.GM_HANDLEINPUT => {
            const in: *gc.GpInput = @ptrCast(@alignCast(msg));
            const e = in.event orelse return gc.GMR_MEACTIVE;
            const up = ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX;
            if (e.class == ie.IECLASS_NEWPOINTERPOS and e.code == up) return gc.GMR_NOREUSE;
            return gc.GMR_MEACTIVE;
        },
        gc.GM_GOINACTIVE => {
            intuition.instData(Told, cl, o.?).inactive += 1;
            return 0;
        },
        gc.GM_LAYOUT => {
            intuition.instData(Told, cl, o.?).laid_out += 1;
            return 0;
        },
        else => return ib.iface().SendSuperMessage(cl, o, msg),
    }
}

fn toldClass(ib: *IntuitionBase) *Class {
    const cl = ib.iface().MakeClass(null, classusr.GADGETCLASS, null, @sizeOf(Told)).?;
    cl.dispatcher.entry = &toldDispatch;
    cl.user_data = @intFromPtr(ib);
    return cl;
}

/// A gadget that fills its box with one colour, so that what covers what
/// can be read off the display.
/// A box in one pen; with `half`, its left half alone. `drawn_on` is the
/// RastPort it was drawn through last.
const Paint = extern struct { pen: u32, half: u32, drawn_on: usize };

fn paintDispatch(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const cl: *Class = @ptrCast(hook);
    const ib: *IntuitionBase = @ptrFromInt(cl.user_data);
    const msg: *Msg = @ptrCast(@alignCast(message.?));
    const o: ?*Object = @ptrCast(object);
    const gc = intuition.gadgetclass;
    switch (msg.method_id) {
        gc.GM_HITTEST => return gc.GMR_GADGETHIT,
        gc.GM_RENDER => {
            const r: *gc.GpRender = @ptrCast(@alignCast(msg));
            const gi = r.gadget_info orelse return 0;
            const g = gadgetclass.gadgetOf(ib, o.?);
            const b = _gadget.boxIn(g, gi.domain_width, gi.domain_height);
            const gb = ib.graphics_base;
            const own = intuition.instData(Paint, cl, o.?);
            own.drawn_on = @intFromPtr(r.rast_port);
            const pen = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = own.pen }, .{} };
            gb.SetRPAttrs(r.rast_port, &pen);
            const width = if (own.half != 0) @divTrunc(b.width, 2) else b.width;
            const rect = graphics.Rect{ .min_x = b.left, .min_y = b.top, .max_x = b.left + width, .max_y = b.top + b.height };
            gb.RectFill(r.rast_port, &rect);
            return 0;
        },
        else => return ib.iface().SendSuperMessage(cl, o, msg),
    }
}

fn paintClass(ib: *IntuitionBase) *Class {
    const cl = ib.iface().MakeClass(null, classusr.GADGETCLASS, null, @sizeOf(Paint)).?;
    cl.dispatcher.entry = &paintDispatch;
    cl.user_data = @intFromPtr(ib);
    return cl;
}

test "gadgets: Tab hands the keyboard on, and a resize says so" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const display = try Display.up(ib);
    const told_class = toldClass(ib);

    // Two lines of text, one after the other, and a button between them
    // that does not take the keyboard - Tab goes past it.
    const first = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 2 },
        .{ .tag = gc.GA_Top, .data = 2 },
        .{ .tag = gc.GA_Width, .data = 50 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.GA_TabCycle, .data = 1 },
        .{ .tag = gc.STRINGA_MaxChars, .data = 16 },
        .{},
    }).?;
    const middle = it.NewObjectTagList(told_class, null, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 2 },
        .{ .tag = gc.GA_Top, .data = 14 },
        .{ .tag = gc.GA_Width, .data = 50 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.GA_Previous, .data = @intFromPtr(first) },
        .{},
    }).?;
    const second = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 2 },
        .{ .tag = gc.GA_Top, .data = 26 },
        .{ .tag = gc.GA_Width, .data = 50 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.GA_TabCycle, .data = 1 },
        .{ .tag = gc.STRINGA_MaxChars, .data = 16 },
        .{ .tag = gc.GA_Previous, .data = @intFromPtr(middle) },
        .{},
    }).?;

    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 60 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_MinWidth, .data = 30 },
        .{ .tag = wn.WA_MinHeight, .data = 20 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(first) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;

    // Typed into the first, then Tab: what is typed next goes to the
    // second, without the pointer having moved.
    click(ib, 10, 6);
    rawKey(ib, 0x20); // 'a'
    rawKey(ib, 0x42); // Tab
    rawKey(ib, 0x35); // 'b'
    try testing.expectEqual(@as(usize, 'a'), firstChar(ib, first));
    try testing.expectEqual(@as(usize, 'b'), firstChar(ib, second));

    // The button in between never had it: Tab passed over it.
    try testing.expectEqual(@as(u32, 0), intuition.instData(Told, told_class, middle).active);

    // A resize tells every gadget the room it is measured against changed.
    const before = intuition.instData(Told, told_class, middle).laid_out;
    ib.iface().SizeWindow(w, -6, -4);
    try testing.expect(intuition.instData(Told, told_class, middle).laid_out > before);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    ib.iface().CloseWindow(w);
    try testing.expect(ib.iface().CloseScreen(screen));
    it.DisposeObject(first);
    it.DisposeObject(middle);
    it.DisposeObject(second);
    try testing.expect(ib.iface().FreeClass(told_class));
    display.down(ib);
    try tearDown(ib);
}

test "gadgets: one queued for drawing is drawn once by intuition, and not once it has left its window" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const sc = intuition.screens;
    const it = ib.iface();
    const display = try Display.up(ib);
    const told_class = toldClass(ib);
    const moving = it.NewObjectTagList(told_class, null, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 2 },
        .{ .tag = gc.GA_Top, .data = 14 },
        .{ .tag = gc.GA_Width, .data = 20 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{},
    }).?;
    const still = it.NewObjectTagList(told_class, null, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 30 },
        .{ .tag = gc.GA_Top, .data = 14 },
        .{ .tag = gc.GA_Width, .data = 20 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.GA_Previous, .data = @intFromPtr(moving) },
        .{ .tag = gc.GA_Animate, .data = 0 },
        .{},
    }).?;
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 60 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(moving) },
        .{},
    }).?;
    const drawn = struct {
        fn of(cl: *Class, o: *Object) u32 {
            return intuition.instData(Told, cl, o).rendered;
        }
    }.of;
    const before = drawn(told_class, moving);
    const still_before = drawn(told_class, still);

    // Asked for three times before intuition gets to it: drawn once.
    it.QueueGadgetRefresh(moving);
    it.QueueGadgetRefresh(moving);
    it.QueueGadgetRefresh(moving);
    _input.refreshQueued(ib);
    try testing.expectEqual(before + 1, drawn(told_class, moving));
    try testing.expectEqual(still_before, drawn(told_class, still));
    _input.refreshQueued(ib);
    try testing.expectEqual(before + 1, drawn(told_class, moving));

    // Taken out of its window with a drawing owed: never drawn.
    it.QueueGadgetRefresh(moving);
    _ = it.RemoveGList(w, moving, 1);
    try testing.expectEqual(@as(u32, 0), gadgetclass.gadgetOf(ib, moving).flags & gc.GFLG_REFRESH);
    _input.refreshQueued(ib);
    try testing.expectEqual(before + 1, drawn(told_class, moving));

    // GA_Animate, and a screen that says no for every gadget on it.
    const dri = it.GetScreenDrawInfo(@ptrFromInt(windowAttr(ib, w, wn.WA_Screen)));
    try testing.expect(gc.animates(gc.gadget(moving), dri));
    try testing.expect(!gc.animates(gc.gadget(still), dri));
    it.FreeScreenDrawInfo(@ptrFromInt(windowAttr(ib, w, wn.WA_Screen)), dri);
    const quiet = it.OpenScreenTagList(&[_]TagItem{ .{ .tag = sc.SA_Animate, .data = 0 }, .{} }).?;
    const quiet_dri = it.GetScreenDrawInfo(quiet);
    try testing.expect(!gc.animates(gc.gadget(moving), quiet_dri));
    it.FreeScreenDrawInfo(quiet, quiet_dri);
    try testing.expect(it.CloseScreen(quiet));

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(moving);
    it.DisposeObject(still);
    try testing.expect(it.FreeClass(told_class));
    display.down(ib);
    try tearDown(ib);
}

test "gadgets: the pointer over a gadget hovers it, the one with the input is focused" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.up(ib);

    // Two buttons side by side and a line of text under them.
    const left = it.NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 2 },
        .{ .tag = gc.GA_Top, .data = 14 },
        .{ .tag = gc.GA_Width, .data = 20 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{},
    }).?;
    const right = it.NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 30 },
        .{ .tag = gc.GA_Top, .data = 14 },
        .{ .tag = gc.GA_Width, .data = 20 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.GA_Previous, .data = @intFromPtr(left) },
        .{},
    }).?;
    const field = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 2 },
        .{ .tag = gc.GA_Top, .data = 26 },
        .{ .tag = gc.GA_Width, .data = 50 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.STRINGA_MaxChars, .data = 16 },
        .{ .tag = gc.GA_Previous, .data = @intFromPtr(right) },
        .{},
    }).?;
    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 60 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(left) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    const flagsOf = struct {
        fn of(base: *IntuitionBase, o: *intuition.Object) u32 {
            return gadgetclass.gadgetOf(base, o).flags & (gc.GFLG_HOVERED | gc.GFLG_FOCUSED);
        }
    }.of;

    // A finger has no hover.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 10, 18);
    try testing.expectEqual(@as(u32, 0), flagsOf(ib, left));

    // A mouse's pointer does: over one, then the other, then neither.
    @import("input/pointer.zig").mouseSeen(ib);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 10, 18);
    try testing.expectEqual(gc.GFLG_HOVERED, flagsOf(ib, left));
    pointerEvent(ib, ie.IECODE_NOBUTTON, 12, 19);
    try testing.expectEqual(gc.GFLG_HOVERED, flagsOf(ib, left));
    pointerEvent(ib, ie.IECODE_NOBUTTON, 40, 18);
    try testing.expectEqual(@as(u32, 0), flagsOf(ib, left));
    try testing.expectEqual(gc.GFLG_HOVERED, flagsOf(ib, right));
    pointerEvent(ib, ie.IECODE_NOBUTTON, 25, 18);
    try testing.expectEqual(@as(u32, 0), flagsOf(ib, right));

    // The line of text pressed has the input, and is focused while it
    // has it; a press elsewhere takes both away.
    click(ib, 10, 30);
    try testing.expect(flagsOf(ib, field) & gc.GFLG_FOCUSED != 0);
    click(ib, 56, 37);
    try testing.expectEqual(@as(u32, 0), flagsOf(ib, field) & gc.GFLG_FOCUSED);

    // Closing the window lets go of the gadget it was hovering.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 40, 18);
    try testing.expectEqual(gc.GFLG_HOVERED, flagsOf(ib, right));
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    ib.iface().CloseWindow(w);
    try testing.expectEqual(@as(?*intuition.Object, null), ib.input.hovered);
    try testing.expectEqual(@as(u32, 0), flagsOf(ib, right));
    try testing.expect(ib.iface().CloseScreen(screen));
    it.DisposeObject(left);
    it.DisposeObject(right);
    it.DisposeObject(field);
    display.down(ib);
    try tearDown(ib);
}

test "gadgets: under the default a hovered gadget is drawn again only when its look follows the pointer" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.up(ib);
    const told_class = toldClass(ib);

    // Two gadgets side by side; the right one's class says its look
    // follows the pointer, as a tool's button does.
    const plain = it.NewObjectTagList(told_class, null, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 2 },
        .{ .tag = gc.GA_Top, .data = 14 },
        .{ .tag = gc.GA_Width, .data = 20 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{},
    }).?;
    const tool = it.NewObjectTagList(told_class, null, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 30 },
        .{ .tag = gc.GA_Top, .data = 14 },
        .{ .tag = gc.GA_Width, .data = 20 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.GA_Previous, .data = @intFromPtr(plain) },
        .{},
    }).?;
    gadgetclass.gadgetOf(ib, tool).flags |= gc.GFLG_HOVERLOOK;
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 60 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(plain) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    const plain_drawn = intuition.instData(Told, told_class, plain).rendered;
    const tool_drawn = intuition.instData(Told, told_class, tool).rendered;

    @import("input/pointer.zig").mouseSeen(ib);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 10, 18);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 40, 18);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 25, 18);
    // Both were hovered and left; only the one whose look follows the
    // pointer was drawn for it, as it came and as it went.
    try testing.expectEqual(plain_drawn, intuition.instData(Told, told_class, plain).rendered);
    try testing.expectEqual(tool_drawn + 2, intuition.instData(Told, told_class, tool).rendered);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(plain);
    it.DisposeObject(tool);
    try testing.expect(it.FreeClass(told_class));
    display.down(ib);
    try tearDown(ib);
}

test "IDCMP: moves and repeats are held to a few at a time, news always goes" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const ie = sdk.devices.inputevent;
    const display = try Display.up(ib);

    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_MouseQueue, .data = 3 },
        .{ .tag = wn.WA_RptQueue, .data = 2 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_MOUSEMOVE | wn.IDCMP_RAWKEY | wn.IDCMP_MOUSEBUTTONS },
        .{},
    }).?;
    const win: *_window.Window = @ptrCast(@alignCast(w));

    // A program that never replies hears three moves and no more: the next
    // move says where the pointer is anyway, so the rest are no loss.
    var sent: u32 = 0;
    for (0..20) |_| {
        if (_window.sendWith(ib, win, wn.IDCMP_MOUSEMOVE, 0, null)) sent += 1;
    }
    try testing.expectEqual(@as(u32, 3), sent);

    // A key held down is the same: it says the same thing over again.
    ib.input.qualifier = ie.IEQUALIFIER_REPEAT;
    sent = 0;
    for (0..20) |_| {
        if (_window.sendWith(ib, win, wn.IDCMP_RAWKEY, 65, null)) sent += 1;
    }
    try testing.expectEqual(@as(u32, 2), sent);

    // A button is news, and news is never dropped however far behind the
    // program is.
    ib.input.qualifier = 0;
    sent = 0;
    for (0..20) |_| {
        if (_window.sendWith(ib, win, wn.IDCMP_MOUSEBUTTONS, ie.IECODE_LBUTTON, null)) sent += 1;
    }
    try testing.expectEqual(@as(u32, 20), sent);

    // Replied, the places come back and the window hears moves again.
    var got: [64]intuition.IntuiMessage = undefined;
    _ = drainMessages(ib, w, &got);
    sent = 0;
    for (0..20) |_| {
        if (_window.sendWith(ib, win, wn.IDCMP_MOUSEMOVE, 0, null)) sent += 1;
    }
    try testing.expectEqual(@as(u32, 3), sent);
    _ = drainMessages(ib, w, &got);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    ib.iface().CloseWindow(w);
    try testing.expect(ib.iface().CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "GetIMsg, ReplyIMsg, WaitIMsg: a window's messages typed, and other signals heard" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const it = ib.iface();
    const sys = ib.sys_base;
    const display = try Display.up(ib);

    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_CLOSEWINDOW | wn.IDCMP_RAWKEY },
        .{},
    }).?;
    const win: *_window.Window = @ptrCast(@alignCast(w));
    const port: *exec.MsgPort = @ptrFromInt(windowAttr(ib, w, wn.WA_UserPort));

    // Nothing there: nothing taken.
    try testing.expectEqual(@as(?*intuition.IntuiMessage, null), it.GetIMsg(w));

    // Two messages: a wait answers at once with the port's signal, and
    // they come in order, as what they are.
    try testing.expect(_window.sendWith(ib, win, wn.IDCMP_RAWKEY, 0x20, null));
    try testing.expect(_window.sendWith(ib, win, wn.IDCMP_CLOSEWINDOW, 0, null));
    try testing.expectEqual(port.sigMask(), it.WaitIMsg(w, 0));
    const first = it.GetIMsg(w).?;
    try testing.expectEqual(wn.IDCMP_RAWKEY, first.class);
    try testing.expectEqual(@as(u32, 0x20), first.code);
    try testing.expectEqual(w, first.window.?);
    it.ReplyIMsg(first);
    const second = it.GetIMsg(w).?;
    try testing.expectEqual(wn.IDCMP_CLOSEWINDOW, second.class);
    it.ReplyIMsg(second);
    try testing.expectEqual(@as(?*intuition.IntuiMessage, null), it.GetIMsg(w));

    // A message waiting and Ctrl-C already set: both are answered.
    try testing.expect(_window.sendWith(ib, win, wn.IDCMP_CLOSEWINDOW, 0, null));
    _ = sys.SetSignal(exec.SIGBREAKF_CTRL_C, exec.SIGBREAKF_CTRL_C);
    try testing.expectEqual(port.sigMask() | exec.SIGBREAKF_CTRL_C, it.WaitIMsg(w, exec.SIGBREAKF_CTRL_C));
    it.ReplyIMsg(it.GetIMsg(w).?);

    // Without a port: nothing to take, the other signals alone waited
    // for, and nothing to wait for at all answers 0.
    try testing.expect(it.ModifyIDCMP(w, 0));
    try testing.expectEqual(@as(?*intuition.IntuiMessage, null), it.GetIMsg(w));
    try testing.expectEqual(@as(u32, 0), it.WaitIMsg(w, 0));
    try testing.expectEqual(exec.SIGBREAKF_CTRL_C, it.WaitIMsg(w, exec.SIGBREAKF_CTRL_C));
    try testing.expectEqual(@as(u32, 0), sys.SetSignal(0, 0) & exec.SIGBREAKF_CTRL_C);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "MoveWindowInFrontOf, ScrollWindowRaster, SetMouseQueue, ReportMouse" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const gb = ib.graphics_base;
    const display = try Display.up(ib);

    // Three windows on the same spot, each opened in front of the last.
    var open: [3]*intuition.Window = undefined;
    for (&open) |*w| w.* = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_MOUSEMOVE },
        .{},
    }).?;
    const a: *_window.Window = @ptrCast(@alignCast(open[0]));
    const b: *_window.Window = @ptrCast(@alignCast(open[1]));
    const c: *_window.Window = @ptrCast(@alignCast(open[2]));
    const info = a.screen.layer_info;
    try testing.expectEqual(c.layer, ib.layers_base.WhichLayer(info, 10, 10).?);
    // The oldest in front of the newest: now on top.
    it.MoveWindowInFrontOf(open[0], open[2]);
    try testing.expectEqual(a.layer, ib.layers_base.WhichLayer(info, 10, 10).?);
    // The newest just in front of the middle one: still behind the oldest.
    it.MoveWindowInFrontOf(open[2], open[1]);
    try testing.expectEqual(a.layer, ib.layers_base.WhichLayer(info, 10, 10).?);
    it.WindowToBack(open[0]);
    try testing.expectEqual(c.layer, ib.layers_base.WhichLayer(info, 10, 10).?);
    _ = b;

    // Two red bands in the window on top, scrolled up by five rows: both
    // move, and the five rows at the bottom they left are cleared.
    const red = graphics.penRGB(0xFF, 0, 0);
    const rp = c.rp;
    ib.layers_base.LockLayer(c.layer);
    @import("screen/_screen.zig").setPen(ib, rp, red);
    gb.RectFill(rp, &.{ .min_x = 0, .min_y = 10, .max_x = 64, .max_y = 13 });
    gb.RectFill(rp, &.{ .min_x = 0, .min_y = 36, .max_x = 64, .max_y = 40 });
    ib.layers_base.UnlockLayer(c.layer);
    const red565: u16 = 0xF800;
    try testing.expect(it.ScrollWindowRaster(open[2], 0, 5, &.{ .max_x = 64, .max_y = 40 }));
    try testing.expectEqual(red565, display.pixel(1, 5));
    try testing.expect(display.pixel(1, 10) != red565);
    try testing.expectEqual(red565, display.pixel(1, 31));
    try testing.expect(display.pixel(1, 37) != red565);
    // Further than the area is high: all of it cleared, nothing moved.
    try testing.expect(it.ScrollWindowRaster(open[2], 0, 40, &.{ .max_x = 64, .max_y = 40 }));
    try testing.expect(display.pixel(1, 5) != red565);

    // The mouse queue: the old length back, the new one kept to.
    try testing.expectEqual(@as(u32, wn.DEFAULTMOUSEQUEUE), it.SetMouseQueue(open[2], 2));
    var sent: u32 = 0;
    for (0..10) |_| {
        if (_window.sendWith(ib, c, wn.IDCMP_MOUSEMOVE, 0, null)) sent += 1;
    }
    try testing.expectEqual(@as(u32, 2), sent);
    try testing.expectEqual(@as(u32, 2), it.SetMouseQueue(open[2], 0));
    var got: [16]intuition.IntuiMessage = undefined;
    _ = drainMessages(ib, open[2], &got);

    // Moves with no button held reach the active window only once it asks.
    it.ActivateWindow(open[2]);
    _ = drainMessages(ib, open[2], &got);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 20, 20);
    try testing.expectEqual(@as(usize, 0), drainMessages(ib, open[2], &got));
    it.ReportMouse(open[2], true);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 21, 20);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, open[2], &got));
    it.ReportMouse(open[2], false);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 22, 20);
    try testing.expectEqual(@as(usize, 0), drainMessages(ib, open[2], &got));

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, open[0], wn.WA_Screen));
    for (open) |w| it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "border gadgets: the border made deep enough, drawn with the border, in a GimmeZeroZero window's outer layer" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const display = try Display.up(ib);

    // A framed button down the right edge, ten pixels in from it.
    const button = it.NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{
        .{ .tag = gc.GA_RelRight, .data = @bitCast(@as(isize, -9)) },
        .{ .tag = gc.GA_Top, .data = 14 },
        .{ .tag = gc.GA_Width, .data = 10 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.GA_RightBorder, .data = 1 },
        .{},
    }).?;
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_DragBar, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(button) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    try testing.expectEqual(@as(usize, 10), windowAttr(ib, w, wn.WA_BorderRight));

    // The button's shine along its top, in the border.
    try testing.expectEqual(@as(u16, 0xFFFF), display.pixel(56, 14));
    // Another window taken active: the border is drawn again, inactive,
    // and the button with it.
    const other = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Top, .data = 28 },
        .{ .tag = wn.WA_Width, .data = 12 },
        .{ .tag = wn.WA_Height, .data = 12 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    try testing.expectEqual(@as(usize, 0), windowAttr(ib, w, wn.WA_Active));
    try testing.expectEqual(@as(u16, 0xFFFF), display.pixel(56, 14));
    // Below it, the border's inactive fill: the background pen.
    try testing.expectEqual(@as(u16, 0xAD55), display.pixel(56, 30));
    it.CloseWindow(other);
    it.CloseWindow(w);

    // In a GimmeZeroZero window it belongs to the outer layer, measured
    // from the window's corner.
    const gzz = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_DragBar, .data = 1 },
        .{ .tag = wn.WA_GimmeZeroZero, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(button) },
        .{},
    }).?;
    const win: *_window.Window = @ptrCast(@alignCast(gzz));
    const gi = @import("gadget/_gadget.zig").infoFor(ib, win, button);
    try testing.expectEqual(win.layer, gi.layer.?);
    try testing.expectEqual(@as(i32, 0), gi.domain_left);
    try testing.expectEqual(@as(i32, 64), gi.domain_width);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, gzz, wn.WA_Screen));
    it.CloseWindow(gzz);
    it.DisposeObject(button);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "ObtainGIRPort: a gadget draws in its own RastPort, and the lock comes back" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const gb = ib.graphics_base;
    const display = try Display.up(ib);
    const paint = paintClass(ib);

    const g = it.NewObjectTagList(paint, null, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 10 },
        .{ .tag = gc.GA_Top, .data = 10 },
        .{ .tag = gc.GA_Width, .data = 12 },
        .{ .tag = gc.GA_Height, .data = 8 },
        .{},
    }).?;
    intuition.instData(Paint, paint, g).pen = graphics.penRGB(255, 0, 0);

    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(g) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    const win: *_window.Window = @ptrCast(@alignCast(w));

    // What a program has set on its own RastPort before any gadget draws.
    const rp: *graphics.RastPort = @ptrFromInt(windowAttr(ib, w, wn.WA_RastPort));
    const mine = graphics.penRGB(0, 255, 0);
    const set = [_]TagItem{
        .{ .tag = graphics.RPTAG_APen, .data = mine },
        .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_COMPLEMENT },
        .{},
    };
    gb.SetRPAttrs(rp, &set);

    // The gadget is given a RastPort of its own, not the program's.
    var gi = _gadget.info(win);
    const got = it.ObtainGIRPort(&gi).?;
    try testing.expect(got != rp);
    // Its ground is the window's: EraseRect through it paints what the
    // window's own does, not its block pen.
    var ground_rp: usize = 0;
    var ground_got: usize = 0;
    gb.GetRPAttrs(rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_BackFill, .data = @intFromPtr(&ground_rp) }, .{} });
    gb.GetRPAttrs(got, &[_]TagItem{ .{ .tag = graphics.RPTAG_BackFill, .data = @intFromPtr(&ground_got) }, .{} });
    try testing.expect(ground_rp != 0);
    try testing.expectEqual(ground_rp, ground_got);
    it.ReleaseGIRPort(got);

    // It draws through it, and the program's pen and mode are untouched
    // afterwards - a gadget that set them carelessly could not reach them.
    _gadget.renderAll(ib, win);
    try testing.expectEqual(@as(u16, 0xF800), display.pixel(12, 12));
    var pen_now: usize = 0;
    var mode_now: usize = 0;
    const ask = [_]TagItem{
        .{ .tag = graphics.RPTAG_APen, .data = @intFromPtr(&pen_now) },
        .{ .tag = graphics.RPTAG_DrMd, .data = @intFromPtr(&mode_now) },
        .{},
    };
    gb.GetRPAttrs(rp, &ask);
    try testing.expectEqual(@as(usize, mine), pen_now);
    try testing.expectEqual(@as(usize, graphics.DRMD_COMPLEMENT), mode_now);

    // Every obtain gave its layer back: the table is empty, so nothing is
    // still holding a lock that was never released.
    for (ib.held) |slot| try testing.expect(slot.rp == null);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    ib.iface().CloseWindow(w);
    try testing.expect(ib.iface().CloseScreen(screen));
    it.DisposeObject(g);
    try testing.expect(ib.iface().FreeClass(paint));
    display.down(ib);
    try tearDown(ib);
}

test "GA_ClipRect: a gadget draws only inside its clip, which a group hands on to its members while they are in it - and its window" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const display = try Display.up(ib);
    const paint = paintClass(ib);

    // A red box in a group, the group clipped to the box's left half.
    const g = it.NewObjectTagList(paint, null, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 10 },
        .{ .tag = gc.GA_Top, .data = 10 },
        .{ .tag = gc.GA_Width, .data = 12 },
        .{ .tag = gc.GA_Height, .data = 8 },
        .{},
    }).?;
    intuition.instData(Paint, paint, g).pen = graphics.penRGB(255, 0, 0);
    const group = it.NewObjectTagList(null, classusr.GROUPGCLASS, null).?;
    var add = classusr.OpMember{ .method_id = classusr.OM_ADDMEMBER, .object = g };
    try testing.expect(it.SendMessage(group, @ptrCast(&add)) != 0);
    const half = graphics.Rect{ .min_x = 10, .min_y = 10, .max_x = 16, .max_y = 18 };
    _ = it.SetAttrsTagList(group, &[_]TagItem{ .{ .tag = gc.GA_ClipRect, .data = @intFromPtr(&half) }, .{} });
    // The member was given the group's clip.
    var kept: usize = 0;
    _ = it.GetAttr(gc.GA_ClipRect, g, &kept);
    try testing.expectEqual(half, @as(*const graphics.Rect, @ptrFromInt(kept)).*);

    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(group) },
        .{},
    }).?;
    const win: *_window.Window = @ptrCast(@alignCast(w));
    const background = display.pixel(30, 30);

    // Drawn with the window: the left half only.
    _gadget.renderAll(ib, win);
    try testing.expectEqual(@as(u16, 0xF800), display.pixel(12, 12));
    try testing.expectEqual(background, display.pixel(19, 12));
    // Drawn on its own, as a refresh does: still the left half only.
    _gadget.render(ib, win, g, gc.GREDRAW_UPDATE);
    try testing.expectEqual(@as(u16, 0xF800), display.pixel(15, 15));
    try testing.expectEqual(background, display.pixel(16, 15));

    // No clip: the whole box.
    _ = it.SetAttrsTagList(group, &[_]TagItem{ .{ .tag = gc.GA_ClipRect, .data = 0 }, .{} });
    _gadget.renderAll(ib, win);
    try testing.expectEqual(@as(u16, 0xF800), display.pixel(19, 12));

    // Clipped again and the member taken out: it is cut to nothing now,
    // and no gadget of the window.
    _ = it.SetAttrsTagList(group, &[_]TagItem{ .{ .tag = gc.GA_ClipRect, .data = @intFromPtr(&half) }, .{} });
    try testing.expectEqual(win, gadgetclass.gadgetOf(ib, g).window.?);
    var take = classusr.OpMember{ .method_id = classusr.OM_REMMEMBER, .object = g };
    try testing.expect(it.SendMessage(group, @ptrCast(&take)) != 0);
    _ = it.GetAttr(gc.GA_ClipRect, g, &kept);
    try testing.expectEqual(classusr.unclipped, @as(*const graphics.Rect, @ptrFromInt(kept)).*);
    try testing.expect(gadgetclass.gadgetOf(ib, g).window == null);
    // Back in while the group is in the window: the window's again, and
    // drawn where it is when the pointer passes over it.
    try testing.expect(it.SendMessage(group, @ptrCast(&add)) != 0);
    try testing.expectEqual(win, gadgetclass.gadgetOf(ib, g).window.?);
    try testing.expect(gadgetclass.gadgetOf(ib, g).requester == null);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(group);
    try testing.expect(it.FreeClass(paint));
    display.down(ib);
    try tearDown(ib);
}

test "a gadget drawn for a change: aside, a picture of what of its box shows, on the window's ground" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const display = try Display.up(ib);
    const paint = paintClass(ib);
    const red: u16 = 0xF800;

    const g = it.NewObjectTagList(paint, null, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 10 },
        .{ .tag = gc.GA_Top, .data = 14 },
        .{ .tag = gc.GA_Width, .data = 12 },
        .{ .tag = gc.GA_Height, .data = 8 },
        .{},
    }).?;
    const own = intuition.instData(Paint, paint, g);
    own.pen = graphics.penRGB(255, 0, 0);
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(g) },
        .{},
    }).?;
    const win: *_window.Window = @ptrCast(@alignCast(w));
    const background = display.pixel(30, 30);

    // Drawn through a picture, not the window's RastPort.
    _gadget.render(ib, win, g, gc.GREDRAW_UPDATE);
    try testing.expect(own.drawn_on != @intFromPtr(win.gi_rp.?));
    try testing.expectEqual(red, display.pixel(10, 14));
    try testing.expectEqual(red, display.pixel(21, 21));
    // The picture starts as the ground: what the gadget no longer draws
    // is gone.
    own.half = 1;
    _gadget.render(ib, win, g, gc.GREDRAW_UPDATE);
    try testing.expectEqual(red, display.pixel(15, 18));
    try testing.expectEqual(background, display.pixel(16, 18));
    try testing.expectEqual(background, display.pixel(21, 21));

    // A box that starts above and left of the room - a member of a group
    // scrolled down - drawn the same way, the part of it that shows.
    own.half = 0;
    _ = it.SetAttrsTagList(g, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = @bitCast(@as(isize, -6)) },
        .{ .tag = gc.GA_Top, .data = @bitCast(@as(isize, -4)) },
        .{},
    });
    _gadget.render(ib, win, g, gc.GREDRAW_UPDATE);
    try testing.expect(own.drawn_on != @intFromPtr(win.gi_rp.?));
    try testing.expectEqual(red, display.pixel(0, 0));
    try testing.expectEqual(red, display.pixel(5, 3));

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(g);
    try testing.expect(it.FreeClass(paint));
    display.down(ib);
    try tearDown(ib);
}

test "icclass: an update aimed at a window's IDCMP reaches it" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const icc = intuition.icclass;
    const it = ib.iface();
    const display = try Display.up(ib);

    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_IDCMPUPDATE },
        .{},
    }).?;

    // A connection whose target is the window's port rather than another
    // object. It is told through the GadgetInfo the update carries, which
    // is the only thing that says which window.
    const conn = it.NewObjectTagList(null, classusr.ICCLASS, &[_]TagItem{
        .{ .tag = icc.ICA_TARGET, .data = icc.ICTARGET_IDCMP },
        .{},
    }).?;

    var gi = _gadget.info(@ptrCast(@alignCast(w)));
    const tags = [_]TagItem{ .{ .tag = gc.GA_ID, .data = 77 }, .{} };
    var msg = classusr.OpUpdate{
        .method_id = classusr.OM_UPDATE,
        .attr_list = &tags,
        .gadget_info = &gi,
        .flags = 0,
    };
    _ = it.SendMessage(conn, @ptrCast(&msg));

    var got: [4]intuition.IntuiMessage = undefined;
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_IDCMPUPDATE, got[0].class);
    const told: [*]const TagItem = @ptrCast(@alignCast(got[0].iaddress.?));
    try testing.expectEqual(gc.GA_ID, told[0].tag);
    try testing.expectEqual(@as(usize, 77), told[0].data);
    try testing.expectEqual(@as(u32, 0), got[0].code);

    // Mapped to ICSPECIAL_CODE, an attribute becomes the message's code.
    const map = [_]TagItem{ .{ .tag = gc.GA_ID, .data = icc.ICSPECIAL_CODE }, .{} };
    _ = it.SetAttrsTagList(conn, &[_]TagItem{ .{ .tag = icc.ICA_MAP, .data = @intFromPtr(&map) }, .{} });
    _ = it.SendMessage(conn, @ptrCast(&msg));
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_IDCMPUPDATE, got[0].class);
    try testing.expectEqual(@as(u32, 77), got[0].code);
    const mapped: [*]const TagItem = @ptrCast(@alignCast(got[0].iaddress.?));
    try testing.expectEqual(icc.ICSPECIAL_CODE, mapped[0].tag);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.DisposeObject(conn);
    ib.iface().CloseWindow(w);
    try testing.expect(ib.iface().CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "windows: the active window closed, the one active before it is active again" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const it = ib.iface();
    const display = try Display.up(ib);

    // Four windows on one screen: three made active in turn, one never.
    var windows: [4]*intuition.Window = undefined;
    for (&windows, 0..) |*w, i| {
        w.* = it.OpenWindowTagList(&[_]TagItem{
            .{ .tag = wn.WA_Left, .data = 4 * i },
            .{ .tag = wn.WA_Top, .data = 4 * i },
            .{ .tag = wn.WA_Width, .data = 32 },
            .{ .tag = wn.WA_Height, .data = 20 },
            .{ .tag = wn.WA_Activate, .data = @intFromBool(i != 3) },
            .{},
        }).?;
    }
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, windows[0], wn.WA_Screen));
    try testing.expectEqual(@intFromPtr(windows[2]), @intFromPtr(ib.active_window.?));

    // The first made active again, then the last: closing it hands the
    // activation back to the first, and closing that to the middle one.
    it.ActivateWindow(windows[0]);
    it.ActivateWindow(windows[2]);
    it.CloseWindow(windows[2]);
    try testing.expectEqual(@intFromPtr(windows[0]), @intFromPtr(ib.active_window.?));
    it.CloseWindow(windows[0]);
    try testing.expectEqual(@intFromPtr(windows[1]), @intFromPtr(ib.active_window.?));

    // A window that is not active closes without taking anything along.
    it.CloseWindow(windows[3]);
    try testing.expectEqual(@intFromPtr(windows[1]), @intFromPtr(ib.active_window.?));
    // The last that ever was active closed: none is.
    it.CloseWindow(windows[1]);
    try testing.expect(ib.active_window == null);

    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "input: a press in another window takes the gadget's hold away" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const display = try Display.up(ib);
    const told_class = toldClass(ib);

    // A gadget that holds the input until a release over itself - which is
    // what a line of text does, and what a press elsewhere must end.
    const holder = it.NewObjectTagList(told_class, null, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 4 },
        .{ .tag = gc.GA_Top, .data = 4 },
        .{ .tag = gc.GA_Width, .data = 20 },
        .{ .tag = gc.GA_Height, .data = 20 },
        .{},
    }).?;
    const left = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 32 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(holder) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    const right = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 32 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 32 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{},
    }).?;

    const state = intuition.instData(Told, told_class, holder);
    const ie = sdk.devices.inputevent;
    pointerEvent(ib, ie.IECODE_LBUTTON, 10, 10);
    try testing.expectEqual(@as(u32, 1), state.active);
    try testing.expectEqual(@as(u32, 0), state.inactive);

    // Pressed in the other window without ever letting go in this one: the
    // gadget is told it is done and the other window takes the press.
    pointerEvent(ib, ie.IECODE_LBUTTON, 44, 20);
    try testing.expectEqual(@as(u32, 1), state.inactive);
    try testing.expectEqual(@intFromPtr(right), @intFromPtr(ib.active_window.?));
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 44, 20);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, left, wn.WA_Screen));
    ib.iface().CloseWindow(right);
    ib.iface().CloseWindow(left);
    try testing.expect(ib.iface().CloseScreen(screen));
    it.DisposeObject(holder);
    try testing.expect(ib.iface().FreeClass(told_class));
    display.down(ib);
    try tearDown(ib);
}

test "input: a disabled gadget swallows the press, a border gadget takes it" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const display = try Display.up(ib);
    const told_class = toldClass(ib);

    // Two gadgets over the same ground, the disabled one in front, and a
    // third up in the window's title-bar row.
    const off = it.NewObjectTagList(told_class, null, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 10 },
        .{ .tag = gc.GA_Top, .data = 20 },
        .{ .tag = gc.GA_Width, .data = 20 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.GA_Disabled, .data = 1 },
        .{},
    }).?;
    const under = it.NewObjectTagList(told_class, null, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 10 },
        .{ .tag = gc.GA_Top, .data = 20 },
        .{ .tag = gc.GA_Width, .data = 20 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.GA_Previous, .data = @intFromPtr(off) },
        .{},
    }).?;
    const up_top = it.NewObjectTagList(told_class, null, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 24 },
        .{ .tag = gc.GA_Top, .data = 0 },
        .{ .tag = gc.GA_Width, .data = 16 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.GA_Previous, .data = @intFromPtr(under) },
        .{},
    }).?;

    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Title, .data = @intFromPtr("T") },
        .{ .tag = wn.WA_DragBar, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(off) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;

    // A press where the disabled one is goes no further: the gadget behind
    // it hears nothing, because the press belonged to the disabled one.
    click(ib, 20, 25);
    try testing.expectEqual(@as(u32, 0), intuition.instData(Told, told_class, under).active);
    try testing.expectEqual(@as(u32, 0), intuition.instData(Told, told_class, off).active);

    // A gadget put in the title-bar row is pressed there, rather than the
    // press being taken as the beginning of a drag.
    const before_left = windowAttr(ib, w, wn.WA_Left);
    click(ib, 30, 4);
    try testing.expectEqual(@as(u32, 1), intuition.instData(Told, told_class, up_top).active);
    try testing.expectEqual(before_left, windowAttr(ib, w, wn.WA_Left));

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    ib.iface().CloseWindow(w);
    try testing.expect(ib.iface().CloseScreen(screen));
    it.DisposeObject(off);
    it.DisposeObject(under);
    it.DisposeObject(up_top);
    try testing.expect(ib.iface().FreeClass(told_class));
    display.down(ib);
    try tearDown(ib);
}

test "gadgets: drawn back to front, so the one a press finds is on top" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const display = try Display.up(ib);
    const paint = paintClass(ib);

    // Two gadgets of the same window, overlapping. The first of the list
    // is the one a press finds, so it has to be the one seen.
    const front = it.NewObjectTagList(paint, null, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 20 },
        .{ .tag = gc.GA_Top, .data = 20 },
        .{ .tag = gc.GA_Width, .data = 16 },
        .{ .tag = gc.GA_Height, .data = 8 },
        .{},
    }).?;
    const behind = it.NewObjectTagList(paint, null, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 28 },
        .{ .tag = gc.GA_Top, .data = 20 },
        .{ .tag = gc.GA_Width, .data = 16 },
        .{ .tag = gc.GA_Height, .data = 8 },
        .{ .tag = gc.GA_Previous, .data = @intFromPtr(front) },
        .{},
    }).?;
    intuition.instData(Paint, paint, front).pen = graphics.penRGB(255, 0, 0);
    intuition.instData(Paint, paint, behind).pen = graphics.penRGB(0, 0, 255);

    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(front) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    _gadget.renderAll(ib, @ptrCast(@alignCast(w)));

    // The display is the window, so a gadget's box is where it is drawn.
    // Where only one of them is, each has its own colour.
    try testing.expectEqual(@as(u16, 0xF800), display.pixel(22, 22));
    try testing.expectEqual(@as(u16, 0x001F), display.pixel(40, 22));
    // Where they meet, the first of the list is on top - drawn last.
    try testing.expectEqual(@as(u16, 0xF800), display.pixel(30, 22));
    // And that is the one a press there finds, which is the whole point.
    try testing.expect(_gadget.hit(ib, @ptrCast(@alignCast(w)), 30, 22).gadget == front);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    ib.iface().CloseWindow(w);
    try testing.expect(ib.iface().CloseScreen(screen));
    it.DisposeObject(front);
    it.DisposeObject(behind);
    try testing.expect(ib.iface().FreeClass(paint));
    display.down(ib);
    try tearDown(ib);
}

test "gadgets: a toggle stays as it was left, and a border gadget keeps to the border" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const display = try Display.up(ib);

    // A toggle: pressed once it is on, pressed again it is off, and it does
    // not flicker while the pointer wanders over it.
    const toggle = it.NewObjectTagList(null, classusr.BUTTONGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 4 },
        .{ .tag = gc.GA_Top, .data = 4 },
        .{ .tag = gc.GA_Width, .data = 20 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.GA_ToggleSelect, .data = 1 },
        .{},
    }).?;
    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(toggle) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;

    try testing.expectEqual(@as(usize, 0), getAttr(ib, toggle, gc.GA_Selected));
    click(ib, 10, 8);
    try testing.expectEqual(@as(usize, 1), getAttr(ib, toggle, gc.GA_Selected));
    click(ib, 10, 8);
    try testing.expectEqual(@as(usize, 0), getAttr(ib, toggle, gc.GA_Selected));

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    ib.iface().CloseWindow(w);
    it.DisposeObject(toggle);

    // A GimmeZeroZero window's gadgets belong to its interior, unless one
    // says it belongs to the border - and then it is measured from the
    // window's corner, not the interior's.
    const inside = it.NewObjectTagList(null, classusr.BUTTONGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 0 },
        .{ .tag = gc.GA_Top, .data = 0 },
        .{ .tag = gc.GA_Width, .data = 8 },
        .{ .tag = gc.GA_Height, .data = 8 },
        .{},
    }).?;
    const on_border = it.NewObjectTagList(null, classusr.BUTTONGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 0 },
        .{ .tag = gc.GA_Top, .data = 0 },
        .{ .tag = gc.GA_Width, .data = 8 },
        .{ .tag = gc.GA_Height, .data = 8 },
        .{ .tag = gc.GA_GZZGadget, .data = 1 },
        .{ .tag = gc.GA_Previous, .data = @intFromPtr(inside) },
        .{},
    }).?;
    const gzz = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{ .tag = wn.WA_Title, .data = @intFromPtr("T") },
        .{ .tag = wn.WA_GimmeZeroZero, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(inside) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    const win: *_window.Window = @ptrCast(@alignCast(gzz));
    const bl: i32 = @intCast(windowAttr(ib, gzz, wn.WA_BorderLeft));
    const bt: i32 = @intCast(windowAttr(ib, gzz, wn.WA_BorderTop));

    // The one on the border draws through the border's layer and is found
    // at the window's own corner.
    const border_info = _gadget.infoFor(ib, win, on_border);
    try testing.expectEqual(@as(i32, 0), border_info.domain_left);
    try testing.expectEqual(@intFromPtr(win.layer), @intFromPtr(border_info.layer.?));

    // The one inside is measured from the interior's corner.
    const inside_info = _gadget.infoFor(ib, win, inside);
    try testing.expectEqual(bl, inside_info.domain_left);
    try testing.expectEqual(bt, inside_info.domain_top);
    try testing.expectEqual(@intFromPtr(win.inner_layer.?), @intFromPtr(inside_info.layer.?));

    // A press at the window's own corner is the border one's, not the
    // interior one's, though both say they sit at 0,0.
    try testing.expect(_gadget.hit(ib, win, 2, 2).gadget == on_border);
    try testing.expect(_gadget.hit(ib, win, bl + 2, bt + 2).gadget == inside);

    ib.iface().CloseWindow(gzz);
    try testing.expect(ib.iface().CloseScreen(screen));
    it.DisposeObject(inside);
    it.DisposeObject(on_border);
    display.down(ib);
    try tearDown(ib);
}

test "a group holds what it is given, and gives a member back where it found it" {
    const ib = try setUp();
    defer kexec.deinit();
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const told_class = toldClass(ib);

    const group = it.NewObjectTagList(null, classusr.GROUPGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 30 },
        .{ .tag = gc.GA_Top, .data = 20 },
        .{ .tag = gc.GA_Width, .data = 4 },
        .{ .tag = gc.GA_Height, .data = 4 },
        .{},
    }).?;

    // More than a handful: a group holds what it is given, and the
    // seventeenth is not turned away in silence.
    var members: [40]*Object = undefined;
    for (&members, 0..) |*slot, i| {
        slot.* = it.NewObjectTagList(told_class, null, &[_]TagItem{
            .{ .tag = gc.GA_Left, .data = 0 },
            .{ .tag = gc.GA_Top, .data = @as(usize, i) * 2 },
            .{ .tag = gc.GA_Width, .data = 6 },
            .{ .tag = gc.GA_Height, .data = 2 },
            .{},
        }).?;
        var add = classusr.OpMember{ .method_id = classusr.OM_ADDMEMBER, .object = slot.* };
        try testing.expect(it.SendMessage(group, @ptrCast(&add)) != 0);
    }

    // They are on a list, so anything that walks objects can walk them.
    const p = intuition.instData(groupgclass.Data, ib.group_class.?, group);
    var state: ?*sdk.exec.MinNode = p.members.head;
    var seen: u32 = 0;
    while (it.NextObject(&state)) |_| seen += 1;
    try testing.expectEqual(@as(u32, members.len), seen);

    // The group grew to hold them: the last one's bottom is its height.
    try testing.expectEqual(@as(usize, (members.len - 1) * 2 + 2), getAttr(ib, group, gc.GA_Height));

    // A member says where it is inside the group when it joins, and the
    // group adds its own corner - so the first one sits at the group's.
    try testing.expectEqual(@as(usize, 30), getAttr(ib, members[0], gc.GA_Left));
    try testing.expectEqual(@as(usize, 20), getAttr(ib, members[0], gc.GA_Top));

    // Taken out, it is put back where it said it was, so handing it to
    // another group places it once rather than twice.
    var off = classusr.OpMember{ .method_id = classusr.OM_REMMEMBER, .object = members[0] };
    try testing.expect(it.SendMessage(group, @ptrCast(&off)) != 0);
    try testing.expectEqual(@as(usize, 0), getAttr(ib, members[0], gc.GA_Left));
    try testing.expectEqual(@as(usize, 0), getAttr(ib, members[0], gc.GA_Top));

    state = p.members.head;
    seen = 0;
    while (it.NextObject(&state)) |_| seen += 1;
    try testing.expectEqual(@as(u32, members.len - 1), seen);

    it.DisposeObject(members[0]); // no longer the group's
    it.DisposeObject(group); // the rest go with it
    try testing.expect(ib.iface().FreeClass(told_class));
    try tearDown(ib);
}

test "a group sized by its window keeps that size when a member joins" {
    const ib = try setUp();
    defer kexec.deinit();
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const told_class = toldClass(ib);

    // As a window object puts its layout in once it is made: inside the
    // border, its width and height what it is less than the window's room.
    const group = it.NewObjectTagList(null, classusr.GROUPGCLASS, null).?;
    _ = it.SetAttrsTagList(group, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 4 },
        .{ .tag = gc.GA_Top, .data = 19 },
        .{ .tag = gc.GA_RelWidth, .data = @bitCast(@as(isize, -26)) },
        .{ .tag = gc.GA_RelHeight, .data = @bitCast(@as(isize, -38)) },
        .{},
    });
    // Placed once, and so of a size: a member shown again. One never placed
    // is of none.
    const members = [_]*Object{
        it.NewObjectTagList(told_class, null, &[_]TagItem{
            .{ .tag = gc.GA_Left, .data = 2 },
            .{ .tag = gc.GA_Top, .data = 2 },
            .{ .tag = gc.GA_Width, .data = 596 },
            .{ .tag = gc.GA_Height, .data = 120 },
            .{},
        }).?,
        it.NewObjectTagList(told_class, null, &[_]TagItem{
            .{ .tag = gc.GA_Width, .data = 0 },
            .{ .tag = gc.GA_Height, .data = 0 },
            .{},
        }).?,
    };
    for (members) |member| {
        var add = classusr.OpMember{ .method_id = classusr.OM_ADDMEMBER, .object = member };
        try testing.expect(it.SendMessage(group, @ptrCast(&add)) != 0);
        try testing.expectEqual(@as(isize, -26), @as(isize, @bitCast(getAttr(ib, group, gc.GA_RelWidth))));
        try testing.expectEqual(@as(isize, -38), @as(isize, @bitCast(getAttr(ib, group, gc.GA_RelHeight))));
    }
    const g = gadgetclass.gadgetOf(ib, group);
    try testing.expect(g.flags & gadgetclass.GFLG_RELWIDTH != 0 and g.flags & gadgetclass.GFLG_RELHEIGHT != 0);
    // The member is still put inside the group's corner.
    try testing.expectEqual(@as(usize, 6), getAttr(ib, members[0], gc.GA_Left));
    try testing.expectEqual(@as(usize, 21), getAttr(ib, members[0], gc.GA_Top));

    it.DisposeObject(group);
    try testing.expect(ib.iface().FreeClass(told_class));
    try tearDown(ib);
}

test "a group made with a size keeps it; one made without starts at none" {
    const ib = try setUp();
    defer kexec.deinit();
    const gc = intuition.gadgetclass;
    const it = ib.iface();

    const window_sized = it.NewObjectTagList(null, classusr.GROUPGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_RelWidth, .data = @bitCast(@as(isize, -26)) },
        .{ .tag = gc.GA_RelHeight, .data = @bitCast(@as(isize, -38)) },
        .{},
    }).?;
    try testing.expectEqual(@as(isize, -26), @as(isize, @bitCast(getAttr(ib, window_sized, gc.GA_RelWidth))));
    try testing.expectEqual(@as(isize, -38), @as(isize, @bitCast(getAttr(ib, window_sized, gc.GA_RelHeight))));
    const g = gadgetclass.gadgetOf(ib, window_sized);
    try testing.expect(g.flags & gadgetclass.GFLG_RELWIDTH != 0 and g.flags & gadgetclass.GFLG_RELHEIGHT != 0);

    // Its own width given, its height not: that one starts at none.
    const half = it.NewObjectTagList(null, classusr.GROUPGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Width, .data = 120 },
        .{},
    }).?;
    try testing.expectEqual(@as(usize, 120), getAttr(ib, half, gc.GA_Width));
    try testing.expectEqual(@as(usize, 0), getAttr(ib, half, gc.GA_Height));

    const bare = it.NewObjectTagList(null, classusr.GROUPGCLASS, null).?;
    try testing.expectEqual(@as(usize, 0), getAttr(ib, bare, gc.GA_Width));
    try testing.expectEqual(@as(usize, 0), getAttr(ib, bare, gc.GA_Height));

    for ([_]*Object{ window_sized, half, bare }) |group| it.DisposeObject(group);
    try tearDown(ib);
}

test "a group tells the member that had the input that it is done, and that the room changed" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const display = try Display.up(ib);
    const told_class = toldClass(ib);

    const member = it.NewObjectTagList(told_class, null, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 0 },
        .{ .tag = gc.GA_Top, .data = 0 },
        .{ .tag = gc.GA_Width, .data = 10 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{},
    }).?;
    const group = it.NewObjectTagList(null, classusr.GROUPGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 4 },
        .{ .tag = gc.GA_Top, .data = 4 },
        .{ .tag = gc.GA_Width, .data = 10 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{},
    }).?;
    var add = classusr.OpMember{ .method_id = classusr.OM_ADDMEMBER, .object = member };
    try testing.expect(it.SendMessage(group, @ptrCast(&add)) != 0);

    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 28 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(group) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;

    // Pressed and let go again inside the member: it is taken up once and
    // put down once. Without the second the member would go on believing
    // it had the input - a field would keep its cursor for ever.
    const state = intuition.instData(Told, told_class, member);
    // The window opened with the group in it, and the group said so to
    // its member.
    try testing.expectEqual(@as(u32, 1), state.laid_out);
    click(ib, 4 + 5, 12 + 4 + 5);
    try testing.expectEqual(@as(u32, 1), state.active);
    try testing.expectEqual(@as(u32, 1), state.inactive);

    // And again, which it could not be if the group still thought the
    // first press was going on.
    click(ib, 4 + 5, 12 + 4 + 5);
    try testing.expectEqual(@as(u32, 2), state.active);
    try testing.expectEqual(@as(u32, 2), state.inactive);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    ib.iface().CloseWindow(w);
    try testing.expect(ib.iface().CloseScreen(screen));
    it.DisposeObject(group); // its member goes with it
    try testing.expect(ib.iface().FreeClass(told_class));
    display.down(ib);
    try tearDown(ib);
}

test "a group's hit test names the member under the point, and one over none forgets the last" {
    const ib = try setUp();
    defer kexec.deinit();
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const told_class = toldClass(ib);

    // Two members with room between them.
    const group = it.NewObjectTagList(null, classusr.GROUPGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 10 },
        .{ .tag = gc.GA_Top, .data = 10 },
        .{},
    }).?;
    var members: [2]*Object = undefined;
    for (&members, 0..) |*slot, i| {
        slot.* = it.NewObjectTagList(told_class, null, &[_]TagItem{
            .{ .tag = gc.GA_Left, .data = @as(usize, i) * 20 },
            .{ .tag = gc.GA_Top, .data = 0 },
            .{ .tag = gc.GA_Width, .data = 10 },
            .{ .tag = gc.GA_Height, .data = 10 },
            .{},
        }).?;
        var add = classusr.OpMember{ .method_id = classusr.OM_ADDMEMBER, .object = slot.* };
        try testing.expect(it.SendMessage(group, @ptrCast(&add)) != 0);
    }

    // The pointer over the first, as intuition asks while it passes: that
    // one would take a press.
    var over = gc.GpHitTest{ .gadget_info = null, .mouse = .{ .x = 5, .y = 5 } };
    try testing.expectEqual(gc.GMR_GADGETHIT, it.SendMessage(group, @ptrCast(&over)));
    try testing.expectEqual(@as(?*Object, members[0]), groupgclass.activeMember(ib, group));

    // Between them: none, and nothing left of the first. A class made
    // from a group that answers for such a place itself - a row of tabs -
    // is then pressed in its own name, not the first member's.
    var between = gc.GpHitTest{ .gadget_info = null, .mouse = .{ .x = 15, .y = 5 } };
    try testing.expectEqual(@as(usize, 0), it.SendMessage(group, @ptrCast(&between)));
    try testing.expectEqual(@as(?*Object, null), groupgclass.activeMember(ib, group));
    try testing.expectEqual(group, _gadget.innermost(ib, group));

    // Over the second: that one.
    var second = gc.GpHitTest{ .gadget_info = null, .mouse = .{ .x = 25, .y = 5 } };
    try testing.expectEqual(gc.GMR_GADGETHIT, it.SendMessage(group, @ptrCast(&second)));
    try testing.expectEqual(@as(?*Object, members[1]), groupgclass.activeMember(ib, group));

    it.DisposeObject(group); // its members go with it
    try testing.expect(ib.iface().FreeClass(told_class));
    try tearDown(ib);
}

test "a group: the member typed into keeps the keys while the pointer hovers the others (1.131)" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.up(ib);
    const told_class = toldClass(ib);
    const hover_class = it.MakeClass(null, classusr.GADGETCLASS, null, @sizeOf(HoverSeen)).?;
    hover_class.dispatcher.entry = &hoverDispatch;
    hover_class.user_data = @intFromPtr(ib);

    // A line of text over two gadgets, in one group, as a program's
    // layout puts an address line over a page: one told of the pointer's
    // moves over it, one that counts the times it is taken up and put
    // down.
    const group = it.NewObjectTagList(null, classusr.GROUPGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 2 },
        .{ .tag = gc.GA_Top, .data = 14 },
        .{},
    }).?;
    const field = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 0 },
        .{ .tag = gc.GA_Top, .data = 0 },
        .{ .tag = gc.GA_Width, .data = 50 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.GA_ID, .data = 7 },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{ .tag = gc.STRINGA_MaxChars, .data = 16 },
        .{ .tag = gc.STRINGA_TextVal, .data = @intFromPtr("ac") },
        .{},
    }).?;
    const page = it.NewObjectTagList(hover_class, null, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 0 },
        .{ .tag = gc.GA_Top, .data = 12 },
        .{ .tag = gc.GA_Width, .data = 30 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.GA_HoverMoves, .data = 1 },
        .{},
    }).?;
    const other = it.NewObjectTagList(told_class, null, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 40 },
        .{ .tag = gc.GA_Top, .data = 12 },
        .{ .tag = gc.GA_Width, .data = 10 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{},
    }).?;
    for ([_]*Object{ field, page, other }) |member| {
        var add = classusr.OpMember{ .method_id = classusr.OM_ADDMEMBER, .object = member };
        try testing.expect(it.SendMessage(group, @ptrCast(&add)) != 0);
    }
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 60 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(group) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_GADGETUP | wn.IDCMP_RAWKEY },
        .{},
    }).?;
    const buffer: [*:0]const u8 = @ptrFromInt(getAttr(ib, field, gc.STRINGA_Buffer));
    const seen = intuition.instData(HoverSeen, hover_class, page);
    const counted = intuition.instData(Told, told_class, other);

    // Pressed through the group, past its end: the line has the keys.
    @import("input/pointer.zig").mouseSeen(ib);
    click(ib, 46, 18);
    rawKey(ib, 0x27); // k
    try testing.expectEqualStrings("ack", std.mem.span(buffer));

    // The pointer over the page: the page is hovered and told of the
    // moves, the line keeps the keys and its focus - the group's hit test
    // found the page and handed it nothing - and a tick between changes
    // nothing either.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 10, 30);
    try testing.expectEqual(@as(u32, 1), seen.moves);
    try testing.expect(gadgetclass.gadgetOf(ib, page).flags & gc.GFLG_HOVERED != 0);
    try testing.expect(gadgetclass.gadgetOf(ib, field).flags & gc.GFLG_FOCUSED != 0);
    try testing.expectEqual(@as(?*Object, field), groupgclass.activeMember(ib, group));
    try testing.expectEqual(@as(?*Object, page), groupgclass.memberUnder(ib, group));
    tickEvent(ib);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 12, 31);
    try testing.expectEqual(@as(u32, 2), seen.moves);
    rawKey(ib, 0x37); // m
    try testing.expectEqualStrings("ackm", std.mem.span(buffer));

    // Over the other gadget and over none of them: the page told it was
    // left, the other never taken up nor put down.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 45, 30);
    try testing.expectEqual(@as(u32, 1), seen.leaves);
    try testing.expectEqual(@as(?*Object, other), groupgclass.memberUnder(ib, group));
    tickEvent(ib);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 36, 30);
    try testing.expectEqual(@as(?*Object, null), groupgclass.memberUnder(ib, group));
    tickEvent(ib);

    // The keys that edit and move work as they do with the pointer on the
    // line: Left twice, a character, Backspace, Delete, Home, End.
    rawKey(ib, 0x4F);
    rawKey(ib, 0x4F);
    rawKey(ib, 0x21); // s
    try testing.expectEqualStrings("acskm", std.mem.span(buffer));
    rawKey(ib, 0x41);
    try testing.expectEqualStrings("ackm", std.mem.span(buffer));
    rawKey(ib, 0x46);
    try testing.expectEqualStrings("acm", std.mem.span(buffer));
    rawKey(ib, 0x70);
    rawKey(ib, 0x32); // x
    rawKey(ib, 0x71);
    rawKey(ib, 0x22); // d
    try testing.expectEqualStrings("xacmd", std.mem.span(buffer));
    try testing.expectEqual(@as(u32, 0), counted.active);
    try testing.expectEqual(@as(u32, 0), counted.inactive);

    // Return: the line is let go of, in its own name, and the window
    // heard none of the keys but Return let go, after the line was done.
    rawKey(ib, 0x44);
    var got: [4]intuition.IntuiMessage = undefined;
    try testing.expectEqual(@as(usize, 2), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_GADGETUP, got[0].class);
    try testing.expectEqual(@as(?*anyopaque, @ptrCast(field)), got[0].iaddress);
    try testing.expectEqual(wn.IDCMP_RAWKEY, got[1].class);
    try testing.expectEqual(@as(u32, 0x44 | ie.IECODE_UP_PREFIX), got[1].code);
    try testing.expectEqual(@as(?*Object, null), ib.input.active);
    try testing.expectEqual(@as(u32, 0), gadgetclass.gadgetOf(ib, field).flags & gc.GFLG_FOCUSED);
    try testing.expectEqual(@as(u32, 0), counted.inactive);

    // With nothing holding the input, the member under the pointer is the
    // one a press goes to again.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 45, 31);
    try testing.expectEqual(@as(?*Object, other), groupgclass.activeMember(ib, group));
    click(ib, 45, 31);
    try testing.expectEqual(@as(u32, 1), counted.active);
    try testing.expectEqual(@as(u32, 1), counted.inactive);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(group); // its members go with it
    try testing.expect(it.FreeClass(told_class));
    try testing.expect(it.FreeClass(hover_class));
    display.down(ib);
    try tearDown(ib);
}

/// Where a gadget is, as its own attributes say.
fn boxOf(ib: *IntuitionBase, o: *Object) _gadget.Box {
    const gc = intuition.gadgetclass;
    return .{
        .left = @intCast(@as(isize, @bitCast(getAttr(ib, o, gc.GA_Left)))),
        .top = @intCast(@as(isize, @bitCast(getAttr(ib, o, gc.GA_Top)))),
        .width = @intCast(@as(isize, @bitCast(getAttr(ib, o, gc.GA_Width)))),
        .height = @intCast(@as(isize, @bitCast(getAttr(ib, o, gc.GA_Height)))),
    };
}

fn framedButton(ib: *IntuitionBase, text: [*:0]const u8, id: usize) *Object {
    const gc = intuition.gadgetclass;
    return ib.iface().NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Text, .data = @intFromPtr(text) },
        .{ .tag = gc.GA_ID, .data = id },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{},
    }).?;
}

test "layoutgclass: one tree laid out in the room of each board" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const pg = intuition.propgclass;
    const lg = intuition.layoutgclass;
    const it = ib.iface();
    const display = try Display.up(ib);

    const name = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.STRINGA_MaxChars, .data = 40 },
        .{},
    }).?;
    const slider = it.NewObjectTagList(null, classusr.PROPGCLASS, &[_]TagItem{
        .{ .tag = pg.PGA_Freedom, .data = pg.FREEHORIZ },
        .{ .tag = gc.GA_Width, .data = 60 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{},
    }).?;
    const big = framedButton(ib, "Big", 3);
    const ok = framedButton(ib, "OK", 1);
    const cancel = framedButton(ib, "Cancel", 2);
    const row = it.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = lg.LAYOUTA_Orientation, .data = lg.LORIENT_HORIZ },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(ok) },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(cancel) },
        .{},
    }).?;
    const layout = it.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 0 },
        .{ .tag = gc.GA_Top, .data = 0 },
        .{ .tag = gc.GA_RelWidth, .data = 0 },
        .{ .tag = gc.GA_RelHeight, .data = 0 },
        .{ .tag = lg.LAYOUTA_Margin, .data = 4 },
        .{ .tag = lg.LAYOUTA_Spacing, .data = 3 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(name) },
        .{ .tag = lg.CHILDA_Label, .data = @intFromPtr("Name") },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(slider) },
        .{ .tag = lg.CHILDA_Label, .data = @intFromPtr("Size") },
        .{ .tag = lg.CHILDA_WeightHeight, .data = 0 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(big) },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(row) },
        .{ .tag = lg.CHILDA_WeightHeight, .data = 0 },
        .{ .tag = lg.CHILDA_MinHeight, .data = 20 },
        .{},
    }).?;

    // What the tree needs, from what its children need.
    var least = gc.GpDomain{ .which = gc.GDOMAIN_MINIMUM };
    try testing.expectEqual(@as(usize, 1), it.SendMessage(layout, @ptrCast(&least)));
    var big_least = gc.GpDomain{ .which = gc.GDOMAIN_MINIMUM };
    _ = it.SendMessage(big, @ptrCast(&big_least));
    try testing.expectEqual(4 + 12 + 3 + 10 + 3 + big_least.domain.height + 3 + 20 + 4, least.domain.height);

    // A window to be measured in - the display is too small for the boards'
    // own, so the room is the one each board's screen would give.
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 28 },
        .{ .tag = wn.WA_GimmeZeroZero, .data = 1 },
        .{},
    }).?;
    const win: *_window.Window = @ptrCast(@alignCast(w));

    // The same rules in each room: the labelled children after one label
    // column, the name as wide as the room, the slider its own height, the
    // row of buttons at the bottom as tall as it asked, the big button in
    // what is left, the two buttons sharing the row.
    for ([_][2]i32{ .{ 1016, 560 }, .{ 472, 280 } }) |room| {
        var gi = _gadget.info(win);
        gi.domain_width = room[0];
        gi.domain_height = room[1];
        var lay = gc.GpLayout{ .gadget_info = &gi, .initial = 0 };
        _ = it.SendMessage(layout, @ptrCast(&lay));
        const inner_w = room[0];
        const inner_h = room[1];
        const n = boxOf(ib, name);
        const s = boxOf(ib, slider);
        const b = boxOf(ib, big);
        const r = boxOf(ib, row);
        const o = boxOf(ib, ok);
        const c = boxOf(ib, cancel);

        try testing.expectEqual(n.left, s.left);
        try testing.expect(n.left > 4 + 3);
        try testing.expectEqual(inner_w - 4, n.left + n.width);
        try testing.expectEqual(@as(i32, 4), n.top);
        try testing.expectEqual(@as(i32, 8 + 4), n.height); // a line of the font in its frame
        try testing.expectEqual(n.top + n.height + 3, s.top);
        try testing.expectEqual(@as(i32, 10), s.height);
        try testing.expectEqual(inner_w - 4, s.left + s.width);

        try testing.expectEqual(@as(i32, 20), r.height);
        try testing.expectEqual(inner_h - 4, r.top + r.height);
        try testing.expectEqual(@as(i32, 4), r.left);
        try testing.expectEqual(inner_w - 8, r.width);
        try testing.expectEqual(@as(i32, 4), b.left);
        try testing.expectEqual(s.top + s.height + 3, b.top);
        try testing.expectEqual(r.top - 3, b.top + b.height);

        // In the row: side by side, the gap between them, the row filled;
        // each as tall as the row.
        try testing.expectEqual(r.left, o.left);
        try testing.expectEqual(o.left + o.width + 4, c.left);
        try testing.expectEqual(r.left + r.width, c.left + c.width);
        try testing.expectEqual(r.height, o.height);
        try testing.expectEqual(r.top, c.top);
        // Each is its nominal width and half of what was spare.
        var ok_wants = gc.GpDomain{ .which = gc.GDOMAIN_NOMINAL };
        var cancel_wants = gc.GpDomain{ .which = gc.GDOMAIN_NOMINAL };
        try testing.expectEqual(@as(usize, 1), it.SendMessage(ok, @ptrCast(&ok_wants)));
        try testing.expectEqual(@as(usize, 1), it.SendMessage(cancel, @ptrCast(&cancel_wants)));
        try testing.expect(cancel_wants.domain.width > ok_wants.domain.width);
        try testing.expect(@abs((o.width - ok_wants.domain.width) - (c.width - cancel_wants.domain.width)) <= 1);
    }

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(layout); // and everything in it
    display.down(ib);
    try tearDown(ib);
}

test "layoutgclass: a frame with a title takes its room before the children are placed" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const lg = intuition.layoutgclass;
    const it = ib.iface();
    const display = try Display.up(ib);

    // The same tree twice, once in a titled frame.
    var children: [3]*classusr.Object = undefined;
    var layouts: [3]*classusr.Object = undefined;
    const titles = [_]?[*:0]const u8{ null, "Backups", "A title longer than the layout is wide" };
    for (&children, &layouts, titles) |*child, *layout, title| {
        child.* = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
            .{ .tag = gc.STRINGA_MaxChars, .data = 40 },
            .{},
        }).?;
        layout.* = it.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
            .{ .tag = gc.GA_Left, .data = 0 },
            .{ .tag = gc.GA_Top, .data = 0 },
            .{ .tag = gc.GA_Width, .data = 200 },
            .{ .tag = gc.GA_Height, .data = 60 },
            .{ .tag = lg.LAYOUTA_Margin, .data = 4 },
            .{ .tag = if (title != null) lg.LAYOUTA_FrameTitle else utility.TAG_IGNORE, .data = @intFromPtr(title) },
            .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(child.*) },
            .{},
        }).?;
    }

    // Framed, it asks for more room both ways, and a title wider than the
    // layout widens it.
    var sizes: [3]gc.GpDomain = undefined;
    for (&sizes, layouts) |*size, layout| {
        size.* = .{ .which = gc.GDOMAIN_MINIMUM };
        try testing.expectEqual(@as(usize, 1), it.SendMessage(layout, @ptrCast(size)));
    }
    try testing.expect(sizes[1].domain.width > sizes[0].domain.width);
    try testing.expect(sizes[1].domain.height >= sizes[0].domain.height + 8);
    try testing.expect(sizes[2].domain.width > sizes[1].domain.width);

    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 28 },
        .{ .tag = wn.WA_GimmeZeroZero, .data = 1 },
        .{},
    }).?;
    const win: *_window.Window = @ptrCast(@alignCast(w));
    var gi = _gadget.info(win);
    gi.domain_width = 400;
    gi.domain_height = 200;
    var lay = gc.GpLayout{ .gadget_info = &gi, .initial = 0 };
    for (layouts) |layout| _ = it.SendMessage(layout, @ptrCast(&lay));

    // The child of the framed layout sits in from every side by the
    // frame, and a line further down for the title.
    const plain = boxOf(ib, children[0]);
    const framed = boxOf(ib, children[1]);
    try testing.expect(framed.left > plain.left);
    try testing.expect(framed.top >= plain.top + 8);
    try testing.expect(framed.left + framed.width < plain.left + plain.width);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    for (layouts) |layout| it.DisposeObject(layout); // and the child in it
    display.down(ib);
    try tearDown(ib);
}

test "layoutgclass: a child smaller than its room sits where CHILDA_Align says" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const lg = intuition.layoutgclass;
    const it = ib.iface();
    const display = try Display.up(ib);

    // A column of three buttons kept at their own width: as before, in the
    // middle, at the right.
    var buttons: [3]*Object = undefined;
    for (&buttons, 0..) |*button, i| button.* = framedButton(ib, "OK", i);
    const column = it.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Width, .data = 200 },
        .{ .tag = gc.GA_Height, .data = 90 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(buttons[0]) },
        .{ .tag = lg.CHILDA_WeightWidth, .data = 0 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(buttons[1]) },
        .{ .tag = lg.CHILDA_WeightWidth, .data = 0 },
        .{ .tag = lg.CHILDA_Align, .data = lg.CALIGN_HCENTRE },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(buttons[2]) },
        .{ .tag = lg.CHILDA_WeightWidth, .data = 0 },
        .{ .tag = lg.CHILDA_Align, .data = lg.CALIGN_RIGHT },
        .{},
    }).?;
    // A row of two kept at their own height: at the top, at the bottom.
    var low: [2]*Object = undefined;
    for (&low, 0..) |*button, i| button.* = framedButton(ib, "Go", 10 + i);
    const row = it.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Width, .data = 200 },
        .{ .tag = gc.GA_Height, .data = 90 },
        .{ .tag = lg.LAYOUTA_Orientation, .data = lg.LORIENT_HORIZ },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(low[0]) },
        .{ .tag = lg.CHILDA_WeightHeight, .data = 0 },
        .{ .tag = lg.CHILDA_Align, .data = lg.CALIGN_TOP },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(low[1]) },
        .{ .tag = lg.CHILDA_WeightHeight, .data = 0 },
        .{ .tag = lg.CHILDA_Align, .data = lg.CALIGN_BOTTOM },
        .{},
    }).?;

    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 28 },
        .{ .tag = wn.WA_GimmeZeroZero, .data = 1 },
        .{},
    }).?;
    const win: *_window.Window = @ptrCast(@alignCast(w));
    var gi = _gadget.info(win);
    gi.domain_width = 400;
    gi.domain_height = 200;
    var lay = gc.GpLayout{ .gadget_info = &gi, .initial = 0 };
    _ = it.SendMessage(column, @ptrCast(&lay));
    _ = it.SendMessage(row, @ptrCast(&lay));

    const first = boxOf(ib, buttons[0]);
    const middle = boxOf(ib, buttons[1]);
    const last = boxOf(ib, buttons[2]);
    try testing.expect(first.width < 200);
    try testing.expectEqual(@as(i32, 0), first.left);
    try testing.expectEqual(@divTrunc(200 - middle.width, 2), middle.left);
    try testing.expectEqual(200 - last.width, last.left);

    const top = boxOf(ib, low[0]);
    const bottom = boxOf(ib, low[1]);
    try testing.expect(top.height < 90);
    try testing.expectEqual(@as(i32, 0), top.top);
    try testing.expectEqual(90 - bottom.height, bottom.top);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(column);
    it.DisposeObject(row);
    display.down(ib);
    try tearDown(ib);
}

test "layoutgclass: a space takes the spare room, and a press on it is on nothing" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const lg = intuition.layoutgclass;
    const it = ib.iface();
    const display = try Display.up(ib);

    // A row of 300: a button, a space, a button - the second at the right
    // end. A second row: a space either side of a button, which sits in
    // the middle; the space before it with twice the weight, a third of
    // the way along instead.
    var ends: [2]*Object = undefined;
    for (&ends, 0..) |*button, i| button.* = framedButton(ib, "OK", i);
    const row = it.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Width, .data = 300 },
        .{ .tag = gc.GA_Height, .data = 40 },
        .{ .tag = lg.LAYOUTA_Orientation, .data = lg.LORIENT_HORIZ },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(ends[0]) },
        .{ .tag = lg.CHILDA_WeightWidth, .data = 0 },
        .{ .tag = lg.LAYOUTA_AddSpace },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(ends[1]) },
        .{ .tag = lg.CHILDA_WeightWidth, .data = 0 },
        .{},
    }).?;
    const middle = framedButton(ib, "Go", 10);
    const centred = it.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Width, .data = 300 },
        .{ .tag = gc.GA_Height, .data = 40 },
        .{ .tag = lg.LAYOUTA_Orientation, .data = lg.LORIENT_HORIZ },
        .{ .tag = lg.LAYOUTA_Spacing, .data = 0 },
        .{ .tag = lg.LAYOUTA_AddSpace },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(middle) },
        .{ .tag = lg.CHILDA_WeightWidth, .data = 0 },
        .{ .tag = lg.LAYOUTA_AddSpace },
        .{},
    }).?;
    const third = framedButton(ib, "Go", 11);
    const weighed = it.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Width, .data = 300 },
        .{ .tag = gc.GA_Height, .data = 40 },
        .{ .tag = lg.LAYOUTA_Orientation, .data = lg.LORIENT_HORIZ },
        .{ .tag = lg.LAYOUTA_Spacing, .data = 0 },
        .{ .tag = lg.LAYOUTA_AddSpace },
        .{ .tag = lg.CHILDA_WeightWidth, .data = 50 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(third) },
        .{ .tag = lg.CHILDA_WeightWidth, .data = 0 },
        .{ .tag = lg.LAYOUTA_AddSpace },
        .{},
    }).?;

    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 28 },
        .{ .tag = wn.WA_GimmeZeroZero, .data = 1 },
        .{},
    }).?;
    const win: *_window.Window = @ptrCast(@alignCast(w));
    var gi = _gadget.info(win);
    gi.domain_width = 400;
    gi.domain_height = 200;
    var lay = gc.GpLayout{ .gadget_info = &gi, .initial = 0 };
    for ([_]*Object{ row, centred, weighed }) |layout| _ = it.SendMessage(layout, @ptrCast(&lay));

    const first = boxOf(ib, ends[0]);
    const last = boxOf(ib, ends[1]);
    try testing.expectEqual(@as(i32, 0), first.left);
    try testing.expectEqual(300 - last.width, last.left);
    // The pixel a share leaves over goes to the first space.
    const mid = boxOf(ib, middle);
    try testing.expect(@abs(mid.left - @divTrunc(300 - mid.width, 2)) <= 1);
    const along = boxOf(ib, third);
    try testing.expect(@abs(along.left - @divTrunc(300 - along.width, 3)) <= 1);

    // On a button, a hit; on the space between, none.
    const down = first.top + @divTrunc(first.height, 2);
    var on_button = gc.GpHitTest{ .gadget_info = &gi, .mouse = .{ .x = 2, .y = down } };
    try testing.expectEqual(gc.GMR_GADGETHIT, it.SendMessage(row, @ptrCast(&on_button)));
    var on_space = gc.GpHitTest{ .gadget_info = &gi, .mouse = .{ .x = 150, .y = down } };
    try testing.expectEqual(@as(usize, 0), it.SendMessage(row, @ptrCast(&on_space)));

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(row);
    it.DisposeObject(centred);
    it.DisposeObject(weighed);
    display.down(ib);
    try tearDown(ib);
}

/// A group's members in order, into `seen`; how many there are.
fn membersOf(ib: *IntuitionBase, group: *Object, seen: []*Object) usize {
    const it = ib.iface();
    const data = intuition.instData(@import("classes/groupgclass.zig").Data, ib.group_class.?, group);
    var state: ?*sdk.exec.MinNode = data.members.head;
    var n: usize = 0;
    while (it.NextObject(&state)) |member| : (n += 1) {
        if (n < seen.len) seen[n] = member;
    }
    return n;
}

test "layoutgclass: a hidden child takes no room and is no member, and shown again is back where it was" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const lg = intuition.layoutgclass;
    const it = ib.iface();
    const display = try Display.up(ib);

    // A column of three, the middle one hidden from the start.
    var parts: [3]*Object = undefined;
    for (&parts, 0..) |*button, i| button.* = framedButton(ib, "OK", i);
    const column = it.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Width, .data = 200 },
        .{ .tag = gc.GA_Height, .data = 200 },
        .{ .tag = lg.LAYOUTA_Spacing, .data = 4 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(parts[0]) },
        .{ .tag = lg.CHILDA_WeightHeight, .data = 0 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(parts[1]) },
        .{ .tag = lg.CHILDA_WeightHeight, .data = 0 },
        .{ .tag = lg.CHILDA_Hidden, .data = 1 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(parts[2]) },
        .{ .tag = lg.CHILDA_WeightHeight, .data = 0 },
        .{},
    }).?;

    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 28 },
        .{ .tag = wn.WA_GimmeZeroZero, .data = 1 },
        .{},
    }).?;
    const win: *_window.Window = @ptrCast(@alignCast(w));
    var gi = _gadget.info(win);
    gi.domain_width = 400;
    gi.domain_height = 300;
    var lay = gc.GpLayout{ .gadget_info = &gi, .initial = 0 };
    _ = it.SendMessage(column, @ptrCast(&lay));
    var nominal = gc.GpDomain{ .gadget_info = &gi, .which = gc.GDOMAIN_NOMINAL };

    // Hidden: the third right under the first, one spacing between, and
    // the column as tall as the two.
    var seen: [3]*Object = undefined;
    try testing.expectEqual(@as(usize, 2), membersOf(ib, column, &seen));
    try testing.expectEqual(parts[0], seen[0]);
    try testing.expectEqual(parts[2], seen[1]);
    const first = boxOf(ib, parts[0]);
    try testing.expectEqual(first.top + first.height + 4, boxOf(ib, parts[2]).top);
    _ = it.SendMessage(column, @ptrCast(&nominal));
    try testing.expectEqual(first.height * 2 + 4, nominal.domain.height);

    // Shown: between the two again, in the members as in the column.
    const show = [_]TagItem{
        .{ .tag = lg.LAYOUTA_ModifyChild, .data = @intFromPtr(parts[1]) },
        .{ .tag = lg.CHILDA_Hidden, .data = 0 },
        .{},
    };
    _ = it.SetAttrsTagList(column, &show);
    _ = it.SendMessage(column, @ptrCast(&lay));
    try testing.expectEqual(@as(usize, 3), membersOf(ib, column, &seen));
    for (parts, seen) |part, member| try testing.expectEqual(part, member);
    const middle = boxOf(ib, parts[1]);
    try testing.expectEqual(first.top + first.height + 4, middle.top);
    try testing.expectEqual(middle.top + middle.height + 4, boxOf(ib, parts[2]).top);
    _ = it.SendMessage(column, @ptrCast(&nominal));
    try testing.expectEqual(first.height * 3 + 8, nominal.domain.height);

    // The first hidden and shown: back at the head. A child the layout
    // does not have is told nothing.
    for ([_]usize{ 1, 0 }) |hidden| {
        const toggle = [_]TagItem{
            .{ .tag = lg.LAYOUTA_ModifyChild, .data = @intFromPtr(parts[0]) },
            .{ .tag = lg.CHILDA_Hidden, .data = hidden },
            .{ .tag = lg.LAYOUTA_ModifyChild, .data = @intFromPtr(column) },
            .{ .tag = lg.CHILDA_Hidden, .data = 1 },
            .{},
        };
        _ = it.SetAttrsTagList(column, &toggle);
    }
    try testing.expectEqual(@as(usize, 3), membersOf(ib, column, &seen));
    for (parts, seen) |part, member| try testing.expectEqual(part, member);

    // The last hidden and taken out: it is the program's again. The middle
    // one hidden goes with the layout all the same.
    const leave = [_]TagItem{
        .{ .tag = lg.LAYOUTA_ModifyChild, .data = @intFromPtr(parts[2]) },
        .{ .tag = lg.CHILDA_Hidden, .data = 1 },
        .{ .tag = lg.LAYOUTA_ModifyChild, .data = @intFromPtr(parts[1]) },
        .{ .tag = lg.CHILDA_Hidden, .data = 1 },
        .{},
    };
    _ = it.SetAttrsTagList(column, &leave);
    var off = classusr.OpMember{ .method_id = classusr.OM_REMMEMBER, .object = parts[2] };
    try testing.expectEqual(@as(usize, 1), it.SendMessage(column, @ptrCast(&off)));
    try testing.expectEqual(@as(usize, 1), membersOf(ib, column, &seen));

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(column);
    it.DisposeObject(parts[2]);
    display.down(ib);
    try tearDown(ib);
}

test "layoutgclass: a child's maximum holds its nominal size, and the layout's with it" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const lg = intuition.layoutgclass;
    const it = ib.iface();
    const display = try Display.up(ib);

    // A gadget that asks for 300 by 200, told it may be 20 by 10 and no
    // more than 120 by 60, in a column made without a size.
    const big = it.NewObjectTagList(null, classusr.GADGETCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Width, .data = 300 },
        .{ .tag = gc.GA_Height, .data = 200 },
        .{},
    }).?;
    const column = it.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(big) },
        .{ .tag = lg.CHILDA_MinWidth, .data = 20 },
        .{ .tag = lg.CHILDA_MinHeight, .data = 10 },
        .{ .tag = lg.CHILDA_MaxWidth, .data = 120 },
        .{ .tag = lg.CHILDA_MaxHeight, .data = 60 },
        .{},
    }).?;

    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 28 },
        .{ .tag = wn.WA_GimmeZeroZero, .data = 1 },
        .{},
    }).?;
    const win: *_window.Window = @ptrCast(@alignCast(w));
    var gi = _gadget.info(win);
    gi.domain_width = 400;
    gi.domain_height = 300;
    var lay = gc.GpLayout{ .gadget_info = &gi, .initial = 0 };
    _ = it.SendMessage(column, @ptrCast(&lay));

    const box = boxOf(ib, big);
    try testing.expectEqual(@as(i32, 120), box.width);
    try testing.expectEqual(@as(i32, 60), box.height);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(column);
    display.down(ib);
    try tearDown(ib);
}

test "layoutgclass: a grid lines its cells up across rows, spans, and keeps reading order" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const lg = intuition.layoutgclass;
    const it = ib.iface();
    const display = try Display.up(ib);

    // Two columns of labelled fields, the labels of each column of a
    // different length; a button across both; and one more field that
    // names its cell - the second column of the first row - and is added
    // last.
    var fields: [4]*Object = undefined;
    for (&fields) |*field| field.* = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.STRINGA_MaxChars, .data = 16 },
        .{},
    }).?;
    const wide = framedButton(ib, "Across", 1);
    const named = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.STRINGA_MaxChars, .data = 16 },
        .{},
    }).?;
    const grid = it.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Width, .data = 300 },
        .{ .tag = gc.GA_Height, .data = 120 },
        .{ .tag = lg.LAYOUTA_Orientation, .data = lg.LORIENT_GRID },
        .{ .tag = lg.LAYOUTA_Columns, .data = 2 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(fields[0]) },
        .{ .tag = lg.CHILDA_Label, .data = @intFromPtr("A") },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(fields[1]) },
        .{ .tag = lg.CHILDA_Label, .data = @intFromPtr("Longer") },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(fields[2]) },
        .{ .tag = lg.CHILDA_Label, .data = @intFromPtr("Longest of all") },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(wide) },
        .{ .tag = lg.CHILDA_ColumnSpan, .data = 2 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(fields[3]) },
        .{ .tag = lg.CHILDA_Label, .data = @intFromPtr("B") },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(named) },
        .{ .tag = lg.CHILDA_Column, .data = 1 },
        .{ .tag = lg.CHILDA_Row, .data = 3 },
        .{},
    }).?;

    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 28 },
        .{ .tag = wn.WA_GimmeZeroZero, .data = 1 },
        .{},
    }).?;
    const win: *_window.Window = @ptrCast(@alignCast(w));
    var gi = _gadget.info(win);
    gi.domain_width = 400;
    gi.domain_height = 200;
    var lay = gc.GpLayout{ .gadget_info = &gi, .initial = 0 };
    _ = it.SendMessage(grid, @ptrCast(&lay));

    // Reading order: A and Longer in the first row, Longest of all in the
    // second, Across the third, B the fourth's first cell, the named one
    // beside it.
    const a = boxOf(ib, fields[0]);
    const longer = boxOf(ib, fields[1]);
    const longest = boxOf(ib, fields[2]);
    const across = boxOf(ib, wide);
    const b = boxOf(ib, fields[3]);
    const beside = boxOf(ib, named);
    // A column's fields start together, after its widest label.
    try testing.expectEqual(a.left, longest.left);
    try testing.expectEqual(a.left, b.left);
    try testing.expect(a.left > 8 * 10);
    // A row's cells start together; the second column after the first.
    try testing.expectEqual(a.top, longer.top);
    try testing.expect(longer.left > a.left + a.width);
    try testing.expectEqual(b.top, beside.top);
    try testing.expect(longest.top > a.top and across.top > longest.top and b.top > across.top);
    // Across both columns, from the grid's edge to the far side.
    try testing.expectEqual(@as(i32, 0), across.left);
    try testing.expectEqual(longer.left + longer.width, across.left + across.width);

    // The children are in reading order now, the named one last of all
    // as it was added, since its cell is the last.
    const members = intuition.instData(@import("classes/groupgclass.zig").Data, ib.group_class.?, grid);
    var state: ?*sdk.exec.MinNode = members.members.head;
    var seen: [6]*Object = undefined;
    var n: usize = 0;
    while (it.NextObject(&state)) |member| : (n += 1) seen[n] = member;
    try testing.expectEqual(@as(usize, 6), n);
    try testing.expectEqual(named, seen[5]);

    // At its smallest, two columns and the gap between them.
    var smallest = gc.GpDomain{ .gadget_info = &gi, .which = gc.GDOMAIN_MINIMUM };
    _ = it.SendMessage(grid, @ptrCast(&smallest));
    try testing.expect(smallest.domain.width < 300);
    try testing.expect(smallest.domain.width >= a.left + 4);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(grid);
    display.down(ib);
    try tearDown(ib);
}

test "layoutgclass: a row that wraps fits in one line when it can, in two when it cannot" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const lg = intuition.layoutgclass;
    const it = ib.iface();
    const display = try Display.up(ib);

    // The same row of five twice: once with room for all, once with
    // room for about two.
    var rows: [2]*Object = undefined;
    var buttons: [2][5]*Object = undefined;
    const widths = [_]usize{ 400, 100 };
    for (&rows, &buttons, widths) |*row, *five, width| {
        for (five, 0..) |*button, i| button.* = framedButton(ib, "Button", i);
        row.* = it.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
            .{ .tag = gc.GA_Width, .data = width },
            .{ .tag = gc.GA_Height, .data = 150 },
            .{ .tag = lg.LAYOUTA_Orientation, .data = lg.LORIENT_HORIZ },
            .{ .tag = lg.LAYOUTA_Wrap, .data = 1 },
            .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(five[0]) },
            .{ .tag = lg.CHILDA_WeightHeight, .data = 0 },
            .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(five[1]) },
            .{ .tag = lg.CHILDA_WeightHeight, .data = 0 },
            .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(five[2]) },
            .{ .tag = lg.CHILDA_WeightHeight, .data = 0 },
            .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(five[3]) },
            .{ .tag = lg.CHILDA_WeightHeight, .data = 0 },
            .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(five[4]) },
            .{ .tag = lg.CHILDA_WeightHeight, .data = 0 },
            .{},
        }).?;
    }

    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 28 },
        .{ .tag = wn.WA_GimmeZeroZero, .data = 1 },
        .{},
    }).?;
    const win: *_window.Window = @ptrCast(@alignCast(w));
    var gi = _gadget.info(win);
    gi.domain_width = 500;
    gi.domain_height = 200;
    var lay = gc.GpLayout{ .gadget_info = &gi, .initial = 0 };
    for (rows) |row| _ = it.SendMessage(row, @ptrCast(&lay));

    // Room for all: one line, as a row that does not wrap.
    const one = boxOf(ib, buttons[0][0]);
    for (buttons[0][1..]) |button| try testing.expectEqual(one.top, boxOf(ib, button).top);
    // Room for a few: the first line starts at the left and the next
    // below it, at the left again; nothing past the row's width.
    const first = boxOf(ib, buttons[1][0]);
    const last = boxOf(ib, buttons[1][4]);
    try testing.expect(last.top > first.top);
    for (buttons[1]) |button| {
        const box = boxOf(ib, button);
        try testing.expect(box.left + box.width <= 100);
    }
    var lines_start: usize = 0;
    for (buttons[1]) |button| {
        if (boxOf(ib, button).left == 0) lines_start += 1;
    }
    try testing.expect(lines_start >= 2);

    // At its smallest it is its widest child; and as deep as its lines
    // go at the width it was given.
    var smallest = gc.GpDomain{ .gadget_info = &gi, .which = gc.GDOMAIN_MINIMUM };
    _ = it.SendMessage(rows[1], @ptrCast(&smallest));
    try testing.expectEqual(first.width, smallest.domain.width);
    try testing.expect(smallest.domain.height >= last.top + last.height - first.top);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    for (rows) |row| it.DisposeObject(row);
    display.down(ib);
    try tearDown(ib);
}

test "layoutgclass: in a window, its smallest size, and a button that reports by its own ID" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const lg = intuition.layoutgclass;
    const it = ib.iface();
    // Room left in the fake board's memory for a window to be sized in.
    const display = try Display.sized(ib, 112, 56, .rgb565);

    const ok = framedButton(ib, "OK", 1);
    const cancel = framedButton(ib, "No", 2);
    const row = it.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = lg.LAYOUTA_Orientation, .data = lg.LORIENT_HORIZ },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(ok) },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(cancel) },
        .{},
    }).?;
    const name = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{.{}}).?;
    const layout = it.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_RelWidth, .data = 0 },
        .{ .tag = gc.GA_RelHeight, .data = 0 },
        .{ .tag = lg.LAYOUTA_Margin, .data = 2 },
        .{ .tag = lg.LAYOUTA_Spacing, .data = 2 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(name) },
        .{ .tag = lg.CHILDA_Label, .data = @intFromPtr("N") },
        .{ .tag = lg.CHILDA_WeightHeight, .data = 0 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(row) },
        .{},
    }).?;
    var least = gc.GpDomain{ .which = gc.GDOMAIN_MINIMUM };
    _ = it.SendMessage(layout, @ptrCast(&least));

    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 112 },
        .{ .tag = wn.WA_Height, .data = 44 },
        .{ .tag = wn.WA_SimpleRefresh, .data = 1 },
        .{ .tag = wn.WA_GimmeZeroZero, .data = 1 },
        .{ .tag = wn.WA_SizeGadget, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_GADGETUP },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(layout) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    const win: *_window.Window = @ptrCast(@alignCast(w));
    const bl: i32 = @intCast(windowAttr(ib, w, wn.WA_BorderLeft));
    const bt: i32 = @intCast(windowAttr(ib, w, wn.WA_BorderTop));
    const frame_w = 112 - @as(i32, @intCast(windowAttr(ib, w, wn.WA_InnerWidth)));
    const frame_h = 44 - @as(i32, @intCast(windowAttr(ib, w, wn.WA_InnerHeight)));

    // The window was made no smaller than the layout fits in, its border
    // counted; sized down as far as it goes, everything still fits.
    try testing.expectEqual(least.domain.width + frame_w, win.min_width);
    try testing.expectEqual(least.domain.height + frame_h, win.min_height);
    it.ChangeWindowBox(w, 0, 12, 10, 10);
    try testing.expectEqual(win.min_width, win.width);
    try testing.expectEqual(win.min_height, win.height);
    const inner_h: i32 = @intCast(windowAttr(ib, w, wn.WA_InnerHeight));
    const inner_w: i32 = @intCast(windowAttr(ib, w, wn.WA_InnerWidth));
    const r = boxOf(ib, row);
    try testing.expectEqual(inner_h - 2, r.top + r.height);
    try testing.expectEqual(inner_w - 2, boxOf(ib, cancel).left + boxOf(ib, cancel).width);

    // And grown again, the row with it.
    it.ChangeWindowBox(w, 0, 12, 112, 44);
    try testing.expectEqual(@as(i32, @intCast(windowAttr(ib, w, wn.WA_InnerWidth))) - 2, boxOf(ib, cancel).left + boxOf(ib, cancel).width);

    // A button of the row pressed: the window hears it from the button,
    // with the button's own ID - not from either layout.
    var msgs: [4]intuition.IntuiMessage = undefined;
    _ = drainMessages(ib, w, &msgs);
    const c = boxOf(ib, cancel);
    click(ib, bl + c.left + 2, 12 + bt + c.top + 2);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &msgs));
    try testing.expectEqual(wn.IDCMP_GADGETUP, msgs[0].class);
    try testing.expectEqual(@as(?*anyopaque, @ptrCast(cancel)), msgs[0].iaddress);
    try testing.expectEqual(@as(usize, 2), getAttr(ib, @ptrCast(msgs[0].iaddress.?), gc.GA_ID));

    // The label is drawn left of its child, in the text pen: something
    // other than the window's ground is in the label column.
    const n = boxOf(ib, name);
    const ground = display.pixel(@intCast(bl + 1), @intCast(12 + bt + n.top + n.height - 1));
    var inked = false;
    var y = n.top;
    while (y < n.top + n.height) : (y += 1) {
        var x: i32 = 2;
        while (x < n.left - 2) : (x += 1) {
            if (display.pixel(@intCast(bl + x), @intCast(12 + bt + y)) != ground) inked = true;
        }
    }
    try testing.expect(inked);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(layout);
    display.down(ib);
    try tearDown(ib);
}

test "preferences: read, changed, told about, and set back to what the system starts with, a tag each" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const sc = intuition.screens;
    const style = intuition.style;
    const it = ib.iface();
    const display = try Display.up(ib);

    const listening = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_NEWPREFS },
        .{},
    }).?;

    // What the system starts with, and what it has now: this rig set the
    // font height, so the two are different questions.
    var ms: u32 = 0;
    var rows: u32 = 0;
    var keys: u32 = 99;
    const ask = [_]TagItem{
        .{ .tag = intuition.IPREFS_DoubleClick, .data = @intFromPtr(&ms) },
        .{ .tag = intuition.IPREFS_ScreenFontHeight, .data = @intFromPtr(&rows) },
        .{ .tag = intuition.IPREFS_Keyboard, .data = @intFromPtr(&keys) },
        .{ .tag = intuition.IPREFS_Style, .data = @intFromPtr(&ms) },
        .{},
    };
    // The style is not read back: three of the four written.
    try testing.expectEqual(@as(u32, 3), it.GetDefPrefs(&ask));
    try testing.expectEqual(@as(u32, 500), ms);
    try testing.expectEqual(@as(u32, 16), rows);
    try testing.expectEqual(intuition.KEYBOARD_AUTO, keys);
    try testing.expectEqual(@as(u32, 3), it.GetPrefs(&ask));
    try testing.expectEqual(@as(u32, 8), rows);
    try testing.expect(it.DoubleClick(10, 0, 10, 499_999));
    try testing.expect(!it.DoubleClick(10, 0, 10, 500_001));

    // Changed: the next press is measured by the new time, and the window
    // is told.
    try testing.expect(it.SetPrefs(&[_]TagItem{
        .{ .tag = intuition.IPREFS_DoubleClick, .data = 100 },
        .{ .tag = intuition.IPREFS_ScreenFontHeight, .data = 11 },
        .{ .tag = intuition.IPREFS_Keyboard, .data = intuition.KEYBOARD_ALWAYS },
        .{},
    }));
    try testing.expect(it.DoubleClick(10, 0, 10, 99_999));
    try testing.expect(!it.DoubleClick(10, 0, 10, 100_001));
    const told = it.GetIMsg(listening).?;
    try testing.expectEqual(wn.IDCMP_NEWPREFS, told.class);
    it.ReplyIMsg(told);
    _ = it.GetPrefs(&ask);
    try testing.expectEqual(@as(u32, 100), ms);
    try testing.expectEqual(@as(u32, 11), rows);
    try testing.expectEqual(intuition.KEYBOARD_ALWAYS, keys);

    // A value that means nothing is refused and the rest are taken; the
    // one left out keeps its value.
    try testing.expect(!it.SetPrefs(&[_]TagItem{
        .{ .tag = intuition.IPREFS_DoubleClick, .data = 0 },
        .{ .tag = intuition.IPREFS_Keyboard, .data = 7 },
        .{ .tag = intuition.IPREFS_ScreenFontHeight, .data = 12 },
        .{},
    }));
    _ = it.GetPrefs(&ask);
    try testing.expectEqual(@as(u32, 100), ms);
    try testing.expectEqual(@as(u32, 12), rows);
    try testing.expectEqual(intuition.KEYBOARD_ALWAYS, keys);
    while (it.GetIMsg(listening)) |m| it.ReplyIMsg(m);

    // The pens: set, read back, and the built-in ones from GetDefPrefs.
    var pens = _kscreen.default_pens;
    pens[sc.BACKGROUNDPEN] = graphics.penRGB(0x33, 0x66, 0x99);
    try testing.expect(it.SetPrefs(&[_]TagItem{ .{ .tag = intuition.IPREFS_Pens, .data = @intFromPtr(&pens) }, .{} }));
    var now: [sc.NUMDRIPENS]graphics.Pen = undefined;
    try testing.expectEqual(@as(u32, 1), it.GetPrefs(&[_]TagItem{ .{ .tag = intuition.IPREFS_Pens, .data = @intFromPtr(&now) }, .{} }));
    try testing.expectEqual(pens[sc.BACKGROUNDPEN], now[sc.BACKGROUNDPEN]);
    _ = it.GetDefPrefs(&[_]TagItem{ .{ .tag = intuition.IPREFS_Pens, .data = @intFromPtr(&now) }, .{} });
    try testing.expectEqualSlices(graphics.Pen, &_kscreen.default_pens, &now);

    // The style, as SetStyle with no screen sets it.
    const dri = it.GetScreenDrawInfo(@ptrFromInt(windowAttr(ib, listening, wn.WA_Screen)));
    try testing.expect(it.SetPrefs(&[_]TagItem{ .{ .tag = intuition.IPREFS_Style, .data = @intFromPtr(&[_]TagItem{ .{ .tag = style.STYLE_Radius, .data = 4 }, .{} }) }, .{} }));
    try testing.expectEqual(@as(usize, 4), it.GetStyleAttr(dri, null, style.PART_MAIN, style.STATE_NORMAL, style.STYLE_Radius));
    try testing.expect(it.SetPrefs(&[_]TagItem{ .{ .tag = intuition.IPREFS_Style, .data = 0 }, .{} }));
    try testing.expectEqual(@as(usize, 0), it.GetStyleAttr(dri, null, style.PART_MAIN, style.STATE_NORMAL, style.STYLE_Radius));
    it.FreeScreenDrawInfo(@ptrFromInt(windowAttr(ib, listening, wn.WA_Screen)), dri);

    // A font given alone: the others keep theirs. Read back, each is an
    // open of the caller's.
    var screen_font: ?*graphics.TextFont = null;
    var fixed_font: ?*graphics.TextFont = null;
    const fonts = [_]TagItem{
        .{ .tag = intuition.IPREFS_ScreenFont, .data = @intFromPtr(&screen_font) },
        .{ .tag = intuition.IPREFS_FixedFont, .data = @intFromPtr(&fixed_font) },
        .{},
    };
    try testing.expectEqual(@as(u32, 2), it.GetPrefs(&fonts));
    const fixed_before = fixed_font.?.image.height;
    ib.graphics_base.CloseFont(screen_font);
    ib.graphics_base.CloseFont(fixed_font);
    const tall = ib.graphics_base.OpenFont(&.{ .name = graphics.POSPAZNAME, .y_size = 16 }).?;
    try testing.expect(it.SetPrefs(&[_]TagItem{ .{ .tag = intuition.IPREFS_ScreenFont, .data = @intFromPtr(tall) }, .{} }));
    ib.graphics_base.CloseFont(tall);
    _ = it.GetPrefs(&fonts);
    try testing.expectEqual(@as(u16, 16), screen_font.?.image.height);
    try testing.expectEqual(fixed_before, fixed_font.?.image.height);
    ib.graphics_base.CloseFont(screen_font);
    ib.graphics_base.CloseFont(fixed_font);

    // Back to what the system starts with.
    var born_ms: u32 = 0;
    var born_rows: u32 = 0;
    _ = it.GetDefPrefs(&[_]TagItem{
        .{ .tag = intuition.IPREFS_DoubleClick, .data = @intFromPtr(&born_ms) },
        .{ .tag = intuition.IPREFS_ScreenFontHeight, .data = @intFromPtr(&born_rows) },
        .{},
    });
    try testing.expect(it.SetPrefs(&[_]TagItem{
        .{ .tag = intuition.IPREFS_DoubleClick, .data = born_ms },
        .{ .tag = intuition.IPREFS_ScreenFontHeight, .data = born_rows },
        .{ .tag = intuition.IPREFS_Pens, .data = 0 },
        .{ .tag = intuition.IPREFS_ScreenFont, .data = 0 },
        .{},
    }));
    _ = it.GetPrefs(&ask);
    try testing.expectEqual(@as(u32, 500), ms);
    try testing.expectEqual(@as(u32, 16), rows);

    const on: *intuition.Screen = @ptrFromInt(windowAttr(ib, listening, wn.WA_Screen));
    it.CloseWindow(listening);
    try testing.expect(it.CloseScreen(on));
    display.down(ib);
    try tearDown(ib);
}

test "OpenWindowTagList: a maximum of -1 is as large as the screen" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const it = ib.iface();
    const display = try Display.up(ib);
    const window = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{ .tag = wn.WA_MaxWidth, .data = @bitCast(@as(isize, -1)) },
        .{ .tag = wn.WA_MaxHeight, .data = @bitCast(@as(isize, -1)) },
        .{},
    }).?;
    const on: *intuition.Screen = @ptrFromInt(windowAttr(ib, window, wn.WA_Screen));
    var width: usize = 0;
    it.GetScreenAttrs(on, &[_]TagItem{ .{ .tag = intuition.screens.SA_Width, .data = @intFromPtr(&width) }, .{} });
    try testing.expectEqual(width, windowAttr(ib, window, wn.WA_MaxWidth));
    it.CloseWindow(window);
    try testing.expect(it.CloseScreen(on));
    display.down(ib);
    try tearDown(ib);
}

test "WA_UserPort: windows share the program's port, and each takes only its own messages when it goes" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const it = ib.iface();
    const sys = kexec.SysBase.iface();
    const display = try Display.up(ib);
    const ie = sdk.devices.inputevent;
    const port = sys.CreateMsgPort().?;

    const opened = [2]*intuition.Window{
        it.OpenWindowTagList(&[_]TagItem{
            .{ .tag = wn.WA_Width, .data = 40 },
            .{ .tag = wn.WA_Height, .data = 20 },
            .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_DISKINSERTED },
            .{ .tag = wn.WA_UserPort, .data = @intFromPtr(port) },
            .{},
        }).?,
        it.OpenWindowTagList(&[_]TagItem{
            .{ .tag = wn.WA_Top, .data = 18 },
            .{ .tag = wn.WA_Width, .data = 40 },
            .{ .tag = wn.WA_Height, .data = 20 },
            .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_DISKINSERTED },
            .{ .tag = wn.WA_UserPort, .data = @intFromPtr(port) },
            .{},
        }).?,
    };
    try testing.expectEqual(@intFromPtr(port), windowAttr(ib, opened[1], wn.WA_UserPort));

    // One card, two messages on the one port, each naming its window.
    _input.handle(ib, &ie.InputEvent{ .class = ie.IECLASS_DISKINSERTED });
    _input.handle(ib, &ie.InputEvent{ .class = ie.IECLASS_DISKINSERTED });
    var count: usize = 0;
    var node = port.msg_list.head;
    while (node) |n| : (node = n.succ) {
        if (n.succ != null) count += 1;
    }
    try testing.expectEqual(@as(usize, 4), count);

    // The first closes: its two go, the second's two stay, and so does the
    // port.
    const on: *intuition.Screen = @ptrFromInt(windowAttr(ib, opened[0], wn.WA_Screen));
    it.CloseWindow(opened[0]);
    var kept: usize = 0;
    while (sys.GetMsg(port)) |message| {
        const told: *wn.IntuiMessage = @ptrCast(@alignCast(message));
        try testing.expectEqual(@intFromPtr(opened[1]), @intFromPtr(told.window));
        kept += 1;
        sys.ReplyMsg(message);
    }
    try testing.expectEqual(@as(usize, 2), kept);

    // ModifyIDCMP(0) on the second does the same: its message off, the
    // port left for the program to delete.
    _input.handle(ib, &ie.InputEvent{ .class = ie.IECLASS_DISKINSERTED });
    try testing.expect(it.ModifyIDCMP(opened[1], 0));
    try testing.expect(sys.GetMsg(port) == null);
    try testing.expectEqual(@as(usize, 0), windowAttr(ib, opened[1], wn.WA_UserPort));
    it.CloseWindow(opened[1]);
    sys.DeleteMsgPort(port);
    try testing.expect(it.CloseScreen(on));
    display.down(ib);
    try tearDown(ib);
}

test "disk messages: every window that asked for one hears it, whichever screen it is on" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const it = ib.iface();
    const display = try Display.up(ib);
    const ie = sdk.devices.inputevent;

    // Two windows that listen and one that does not, the listeners on
    // two different screens so the walk has to leave one screen for the
    // other.
    const first = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_DISKINSERTED | wn.IDCMP_DISKREMOVED },
        .{},
    }).?;
    const screen = it.OpenScreenTagList(&[_]TagItem{
        .{ .tag = intuition.screens.SA_Width, .data = 64 },
        .{ .tag = intuition.screens.SA_Height, .data = 40 },
        .{},
    }).?;
    const second = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_CustomScreen, .data = @intFromPtr(screen) },
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_DISKINSERTED },
        .{},
    }).?;

    // A card put in: both listeners hear it.
    _input.handle(ib, &ie.InputEvent{ .class = ie.IECLASS_DISKINSERTED });
    const one = it.GetIMsg(first).?;
    try testing.expectEqual(wn.IDCMP_DISKINSERTED, one.class);
    it.ReplyIMsg(one);
    const two = it.GetIMsg(second).?;
    try testing.expectEqual(wn.IDCMP_DISKINSERTED, two.class);
    it.ReplyIMsg(two);

    // Taken out again: only the window that asked for that one, which is
    // what says the classes are kept apart and not simply broadcast.
    _input.handle(ib, &ie.InputEvent{ .class = ie.IECLASS_DISKREMOVED });
    const gone = it.GetIMsg(first).?;
    try testing.expectEqual(wn.IDCMP_DISKREMOVED, gone.class);
    it.ReplyIMsg(gone);
    try testing.expect(it.GetIMsg(second) == null);

    it.CloseWindow(second);
    try testing.expect(it.CloseScreen(screen));
    const on: *intuition.Screen = @ptrFromInt(windowAttr(ib, first, wn.WA_Screen));
    it.CloseWindow(first);
    try testing.expect(it.CloseScreen(on));
    display.down(ib);
    try tearDown(ib);
}

test "USB messages: a device plugged in or pulled out is told to every window that asked, its subclass the code" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const it = ib.iface();
    const display = try Display.up(ib);
    const ie = sdk.devices.inputevent;

    const listening = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_USBCHANGE },
        .{},
    }).?;
    const other = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_DISKINSERTED },
        .{},
    }).?;

    _input.handle(ib, &ie.InputEvent{ .class = ie.IECLASS_USB, .subclass = ie.IESUBCLASS_USB_ATTACHED, .code = 2, .x = 0x046D, .y = 0xC31C });
    const came = it.GetIMsg(listening).?;
    try testing.expectEqual(wn.IDCMP_USBCHANGE, came.class);
    try testing.expectEqual(ie.IESUBCLASS_USB_ATTACHED, came.code);
    it.ReplyIMsg(came);
    try testing.expect(it.GetIMsg(other) == null);

    _input.handle(ib, &ie.InputEvent{ .class = ie.IECLASS_USB, .subclass = ie.IESUBCLASS_USB_DETACHED, .code = 2 });
    const went = it.GetIMsg(listening).?;
    try testing.expectEqual(ie.IESUBCLASS_USB_DETACHED, went.code);
    it.ReplyIMsg(went);
    try testing.expect(it.GetIMsg(other) == null);

    const on: *intuition.Screen = @ptrFromInt(windowAttr(ib, listening, wn.WA_Screen));
    it.CloseWindow(other);
    it.CloseWindow(listening);
    try testing.expect(it.CloseScreen(on));
    display.down(ib);
    try tearDown(ib);
}

test "windowclass: opened at its layout's size in the middle, answered a word at a time, closed and opened again" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const lg = intuition.layoutgclass;
    const wc = intuition.windowclass;
    const it = ib.iface();
    const display = try Display.sized(ib, 112, 56, .rgb565);

    const ok = framedButton(ib, "OK", 1);
    const cancel = framedButton(ib, "No", 2);
    const layout = it.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = lg.LAYOUTA_Orientation, .data = lg.LORIENT_HORIZ },
        .{ .tag = lg.LAYOUTA_Margin, .data = 2 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(ok) },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(cancel) },
        .{},
    }).?;
    var nominal = gc.GpDomain{ .which = gc.GDOMAIN_NOMINAL };
    _ = it.SendMessage(layout, @ptrCast(&nominal));

    const object = it.NewObjectTagList(null, classusr.WINDOWCLASS, &[_]TagItem{
        .{ .tag = wn.WA_Title, .data = @intFromPtr("W") },
        .{ .tag = wn.WA_SizeGadget, .data = 1 },
        .{ .tag = wn.WA_SimpleRefresh, .data = 1 },
        .{ .tag = wc.WINDOWA_Layout, .data = @intFromPtr(layout) },
        .{},
    }).?;
    try testing.expectEqual(@as(usize, 0), getAttr(ib, object, wc.WINDOWA_Window));

    // Opened: as big inside as the layout looks right at, in the middle of
    // the screen, the layout filling it.
    var open = wc.WmOpen{};
    const w: *intuition.Window = @ptrFromInt(it.SendMessage(object, @ptrCast(&open)));
    try testing.expectEqual(@intFromPtr(w), getAttr(ib, object, wc.WINDOWA_Window));
    try testing.expectEqual(@intFromPtr(w), it.SendMessage(object, @ptrCast(&open)));
    try testing.expect(getAttr(ib, object, wc.WINDOWA_SigMask) != 0);
    const win: *_window.Window = @ptrCast(@alignCast(w));
    try testing.expectEqual(@as(usize, @intCast(nominal.domain.width)), windowAttr(ib, w, wn.WA_InnerWidth));
    try testing.expectEqual(@as(usize, @intCast(nominal.domain.height)), windowAttr(ib, w, wn.WA_InnerHeight));
    try testing.expectEqual(@divTrunc(112 - win.width, 2), win.left);
    try testing.expectEqual(@divTrunc(56 - win.height, 2), win.top);
    const bl: i32 = @intCast(windowAttr(ib, w, wn.WA_BorderLeft));
    const bt: i32 = @intCast(windowAttr(ib, w, wn.WA_BorderTop));
    try testing.expectEqual(bl + 2, boxOf(ib, ok).left);
    try testing.expectEqual(bt + 2, boxOf(ib, ok).top);

    // A press, answered as a word: which class, which gadget, its code;
    // then nothing more.
    var code: u32 = 99;
    var handle = wc.WmHandleInput{ .code = &code };
    try testing.expectEqual(wc.WMHI_LASTMSG, it.SendMessage(object, @ptrCast(&handle)));
    const c = boxOf(ib, cancel);
    click(ib, win.left + c.left + 2, win.top + c.top + 2);
    try testing.expectEqual(wc.WMHI_GADGETUP | 2, it.SendMessage(object, @ptrCast(&handle)));
    try testing.expectEqual(@as(u32, 0), code);
    try testing.expectEqual(wc.WMHI_LASTMSG, it.SendMessage(object, @ptrCast(&handle)));

    // Its title set while it is open.
    _ = it.SetAttrsTagList(object, &[_]TagItem{ .{ .tag = wn.WA_Title, .data = @intFromPtr("V") }, .{} });
    try testing.expectEqualStrings("V", std.mem.span(@as([*:0]const u8, @ptrFromInt(windowAttr(ib, w, wn.WA_Title)))));

    // Closed and kept; opened again, the layout in it again.
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    try testing.expect(it.LockPubScreen(null) == screen); // held open past the window
    var shut = wc.WmClose{};
    try testing.expectEqual(@as(usize, 1), it.SendMessage(object, @ptrCast(&shut)));
    try testing.expectEqual(@as(usize, 0), it.SendMessage(object, @ptrCast(&shut)));
    try testing.expectEqual(@as(usize, 0), getAttr(ib, object, wc.WINDOWA_Window));
    try testing.expectEqual(wc.WMHI_LASTMSG, it.SendMessage(object, @ptrCast(&handle)));
    const again: *intuition.Window = @ptrFromInt(it.SendMessage(object, @ptrCast(&open)));
    const win2: *_window.Window = @ptrCast(@alignCast(again));
    const c2 = boxOf(ib, cancel);
    click(ib, win2.left + c2.left + 2, win2.top + c2.top + 2);
    try testing.expectEqual(wc.WMHI_GADGETUP | 2, it.SendMessage(object, @ptrCast(&handle)));

    // Disposed while open: the window closes, the layout and its gadgets go.
    it.DisposeObject(object);
    it.UnlockPubScreen(null, screen);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "windowclass: a size is replied at the next WM_HANDLEINPUT, or when the window closes" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const lg = intuition.layoutgclass;
    const wc = intuition.windowclass;
    const it = ib.iface();
    const display = try Display.sized(ib, 112, 56, .rgb565);

    const layout = it.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(framedButton(ib, "OK", 1)) },
        .{},
    }).?;
    const object = it.NewObjectTagList(null, classusr.WINDOWCLASS, &[_]TagItem{
        .{ .tag = wn.WA_Title, .data = @intFromPtr("W") },
        .{ .tag = wn.WA_SizeGadget, .data = 1 },
        .{ .tag = wn.WA_SimpleRefresh, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_NEWSIZE },
        .{ .tag = wc.WINDOWA_Layout, .data = @intFromPtr(layout) },
        .{},
    }).?;
    var open = wc.WmOpen{};
    const w: *intuition.Window = @ptrFromInt(it.SendMessage(object, @ptrCast(&open)));
    const win: *_window.Window = @ptrCast(@alignCast(w));
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    try testing.expect(it.LockPubScreen(null) == screen); // held open past the window
    var code: u32 = 0;
    var handle = wc.WmHandleInput{ .code = &code };
    try testing.expectEqual(wc.WMHI_LASTMSG, it.SendMessage(object, @ptrCast(&handle)));

    // Sized: the word, and the message still out until the program asks
    // for the next - which is when a sizing's next step may come.
    it.SizeWindow(w, 8, 4);
    try testing.expectEqual(wc.WMHI_NEWSIZE, it.SendMessage(object, @ptrCast(&handle)));
    try testing.expect(win.reply_port.msg_list.isEmpty());
    try testing.expectEqual(wc.WMHI_LASTMSG, it.SendMessage(object, @ptrCast(&handle)));
    try testing.expect(!win.reply_port.msg_list.isEmpty());

    // Sized again and disposed of with the message held: replied as the
    // window closes, so nothing is left over.
    it.SizeWindow(w, -8, -4);
    try testing.expectEqual(wc.WMHI_NEWSIZE, it.SendMessage(object, @ptrCast(&handle)));
    it.DisposeObject(object);
    it.UnlockPubScreen(null, screen);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "windowclass: the pointer's moves are WMHI_MOUSEMOVE, with where it is" {
    const ib = try setUp();
    defer kexec.deinit();
    const ie = sdk.devices.inputevent;
    const wn = intuition.windows;
    const lg = intuition.layoutgclass;
    const wc = intuition.windowclass;
    const it = ib.iface();
    const display = try Display.sized(ib, 112, 56, .rgb565);

    const layout = it.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(framedButton(ib, "OK", 1)) },
        .{},
    }).?;
    const object = it.NewObjectTagList(null, classusr.WINDOWCLASS, &[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 10 },
        .{ .tag = wn.WA_Top, .data = 6 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_ReportMouse, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_MOUSEMOVE },
        .{ .tag = wc.WINDOWA_Layout, .data = @intFromPtr(layout) },
        .{},
    }).?;
    var open = wc.WmOpen{};
    const w: *intuition.Window = @ptrFromInt(it.SendMessage(object, @ptrCast(&open)));
    var code: u32 = 0;
    var handle = wc.WmHandleInput{ .code = &code };
    while (it.SendMessage(object, @ptrCast(&handle)) != wc.WMHI_LASTMSG) {}

    // A move over the window, and one past its left edge: each a word,
    // and where the pointer was, from the window's corner.
    var place: usize = 0;
    pointerEvent(ib, ie.IECODE_NOBUTTON, 30, 20);
    try testing.expectEqual(wc.WMHI_MOUSEMOVE, it.SendMessage(object, @ptrCast(&handle)));
    _ = it.GetAttr(wc.WINDOWA_MouseX, object, &place);
    try testing.expectEqual(@as(isize, 20), @as(isize, @bitCast(place)));
    _ = it.GetAttr(wc.WINDOWA_MouseY, object, &place);
    try testing.expectEqual(@as(isize, 14), @as(isize, @bitCast(place)));
    while (it.SendMessage(object, @ptrCast(&handle)) != wc.WMHI_LASTMSG) {}
    pointerEvent(ib, ie.IECODE_NOBUTTON, 4, 20);
    try testing.expectEqual(wc.WMHI_MOUSEMOVE, it.SendMessage(object, @ptrCast(&handle)));
    _ = it.GetAttr(wc.WINDOWA_MouseX, object, &place);
    try testing.expectEqual(@as(isize, -6), @as(isize, @bitCast(place)));
    while (it.SendMessage(object, @ptrCast(&handle)) != wc.WMHI_LASTMSG) {}

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    try testing.expect(it.LockPubScreen(null) == screen); // held open past the window
    it.DisposeObject(object);
    it.UnlockPubScreen(null, screen);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "windowclass: a move is WMHI_CHANGEWINDOW, and the screen names its display" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const lg = intuition.layoutgclass;
    const wc = intuition.windowclass;
    const it = ib.iface();
    const display = try Display.sized(ib, 112, 56, .rgb565);

    const layout = it.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(framedButton(ib, "OK", 1)) },
        .{},
    }).?;
    const object = it.NewObjectTagList(null, classusr.WINDOWCLASS, &[_]TagItem{
        .{ .tag = wn.WA_Title, .data = @intFromPtr("W") },
        .{ .tag = wn.WA_DragBar, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_CHANGEWINDOW },
        .{ .tag = wc.WINDOWA_Layout, .data = @intFromPtr(layout) },
        .{},
    }).?;
    var open = wc.WmOpen{};
    const w: *intuition.Window = @ptrFromInt(it.SendMessage(object, @ptrCast(&open)));
    var code: u32 = 0;
    var handle = wc.WmHandleInput{ .code = &code };
    try testing.expectEqual(wc.WMHI_LASTMSG, it.SendMessage(object, @ptrCast(&handle)));

    // Moved: the program hears of it, once.
    it.MoveWindow(w, 4, 2);
    try testing.expectEqual(wc.WMHI_CHANGEWINDOW, it.SendMessage(object, @ptrCast(&handle)));
    try testing.expectEqual(wc.WMHI_LASTMSG, it.SendMessage(object, @ptrCast(&handle)));

    // SA_Board: the display the screen is on.
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    try testing.expect(it.LockPubScreen(null) == screen); // held open past the window
    var board: usize = 0;
    it.GetScreenAttrs(screen, &[_]TagItem{ .{ .tag = intuition.screens.SA_Board, .data = @intFromPtr(&board) }, .{} });
    try testing.expectEqual(@intFromPtr(display.board), board);

    it.DisposeObject(object);
    it.UnlockPubScreen(null, screen);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "windowclass: WM_RETHINK - the layout measured again once something in it grew, the window grown to it" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const lg = intuition.layoutgclass;
    const wc = intuition.windowclass;
    const it = ib.iface();
    const display = try Display.sized(ib, 96, 85, .rgb565);

    const one = framedButton(ib, "One", 1);
    const column = it.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = lg.LAYOUTA_Margin, .data = 2 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(one) },
        .{},
    }).?;
    const object = it.NewObjectTagList(null, classusr.WINDOWCLASS, &[_]TagItem{
        .{ .tag = wn.WA_Title, .data = @intFromPtr("W") },
        .{ .tag = wn.WA_SizeGadget, .data = 1 },
        .{ .tag = wc.WINDOWA_Layout, .data = @intFromPtr(column) },
        .{},
    }).?;
    // Not open: nothing to lay out.
    var rethink = wc.WmRethink{};
    try testing.expectEqual(@as(usize, 0), it.SendMessage(object, @ptrCast(&rethink)));

    var open = wc.WmOpen{};
    const w: *intuition.Window = @ptrFromInt(it.SendMessage(object, @ptrCast(&open)));
    const win: *_window.Window = @ptrCast(@alignCast(w));
    const was = win.height;

    // A second button in the column: the window does not know until told.
    const two = framedButton(ib, "Two", 2);
    var add = classusr.OpMember{ .method_id = classusr.OM_ADDMEMBER, .object = two };
    _ = it.SendMessage(column, @ptrCast(&add));
    try testing.expectEqual(was, win.height);

    // Told: both placed, one under the other, the window as tall as they
    // need and no smaller from now on.
    try testing.expectEqual(@as(usize, 1), it.SendMessage(object, @ptrCast(&rethink)));
    try testing.expect(win.height > was);
    try testing.expectEqual(win.height, win.min_height);
    try testing.expect(boxOf(ib, two).top >= boxOf(ib, one).top + boxOf(ib, one).height);
    const bottom: i32 = @intCast(windowAttr(ib, w, wn.WA_BorderBottom));
    try testing.expect(boxOf(ib, two).top + boxOf(ib, two).height <= win.height - bottom);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    _ = it.LockPubScreen(null);
    it.DisposeObject(object);
    it.UnlockPubScreen(null, screen);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "WA_Position: a window in the middle of its screen, or around the pointer and kept on the screen" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.up(ib);

    const middle = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 20 },
        .{ .tag = wn.WA_Height, .data = 10 },
        .{ .tag = wn.WA_Position, .data = wn.WPOS_CENTERSCREEN },
        .{},
    }).?;
    try testing.expectEqual(@as(i32, 22), @as(*_window.Window, @ptrCast(@alignCast(middle))).left);
    try testing.expectEqual(@as(i32, 15), @as(*_window.Window, @ptrCast(@alignCast(middle))).top);

    pointerEvent(ib, ie.IECODE_NOBUTTON, 30, 20);
    const pointer = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 20 },
        .{ .tag = wn.WA_Height, .data = 10 },
        .{ .tag = wn.WA_Position, .data = wn.WPOS_CENTERMOUSE },
        .{},
    }).?;
    try testing.expectEqual(@as(i32, 20), @as(*_window.Window, @ptrCast(@alignCast(pointer))).left);
    try testing.expectEqual(@as(i32, 15), @as(*_window.Window, @ptrCast(@alignCast(pointer))).top);

    // Near the corner: the pointer is not in its middle, the window stays
    // on the screen.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 62, 38);
    const edge = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 20 },
        .{ .tag = wn.WA_Height, .data = 10 },
        .{ .tag = wn.WA_Position, .data = wn.WPOS_CENTERMOUSE },
        .{},
    }).?;
    try testing.expectEqual(@as(i32, 44), @as(*_window.Window, @ptrCast(@alignCast(edge))).left);
    try testing.expectEqual(@as(i32, 30), @as(*_window.Window, @ptrCast(@alignCast(edge))).top);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, middle, wn.WA_Screen));
    it.CloseWindow(edge);
    it.CloseWindow(pointer);
    it.CloseWindow(middle);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "gadgets in a layout: Tab reaches them and goes round, ActivateGadget takes them, removal forgets them" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const lg = intuition.layoutgclass;
    const it = ib.iface();
    const display = try Display.up(ib);

    // Two lines of text in a layout, a button between them that does not
    // take the keyboard, and a line of the window's own after the layout.
    const first = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_TabCycle, .data = 1 },
        .{ .tag = gc.STRINGA_MaxChars, .data = 16 },
        .{},
    }).?;
    const second = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_TabCycle, .data = 1 },
        .{ .tag = gc.STRINGA_MaxChars, .data = 16 },
        .{},
    }).?;
    const layout = it.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 0 },
        .{ .tag = gc.GA_Top, .data = 0 },
        .{ .tag = gc.GA_Width, .data = 60 },
        .{ .tag = gc.GA_Height, .data = 28 },
        .{ .tag = lg.LAYOUTA_Spacing, .data = 1 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(first) },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(framedButton(ib, "B", 3)) },
        .{ .tag = lg.CHILDA_WeightHeight, .data = 0 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(second) },
        .{},
    }).?;
    const own = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 0 },
        .{ .tag = gc.GA_Top, .data = 29 },
        .{ .tag = gc.GA_Width, .data = 60 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.GA_TabCycle, .data = 1 },
        .{ .tag = gc.STRINGA_MaxChars, .data = 16 },
        .{ .tag = gc.GA_Previous, .data = @intFromPtr(layout) },
        .{},
    }).?;

    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(layout) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;

    // Into the first by the pointer, then Tab and Tab again: past the
    // button to the second, out of the layout to the window's own, and
    // round to the first.
    const f = boxOf(ib, first);
    click(ib, f.left + 2, f.top + 2);
    rawKey(ib, 0x20); // 'a'
    rawKey(ib, 0x42); // Tab
    rawKey(ib, 0x35); // 'b'
    rawKey(ib, 0x42);
    rawKey(ib, 0x33); // 'c'
    rawKey(ib, 0x42);
    try testing.expectEqual(ib.input.active.?, first);
    try testing.expectEqual(@as(usize, 'a'), firstChar(ib, first));
    try testing.expectEqual(@as(usize, 'b'), firstChar(ib, second));
    try testing.expectEqual(@as(usize, 'c'), firstChar(ib, own));

    // Back again with shift: from the first round to the window's own.
    const ie = sdk.devices.inputevent;
    const shifted: ie.InputEvent = .{ .class = ie.IECLASS_RAWKEY, .code = 0x42, .qualifier = ie.IEQUALIFIER_LSHIFT };
    _input.handle(ib, &shifted);
    try testing.expectEqual(ib.input.active.?, own);

    // A member can be given the keys by call: it knows its window. Only
    // with nothing else holding them - Return lets the window's own go.
    rawKey(ib, 0x44);
    try testing.expect(ib.input.active == null);
    try testing.expect(it.ActivateGadget(second, w, null));
    try testing.expectEqual(ib.input.active.?, second);

    // Taken out with the keys in one of its members: the member lets go.
    try testing.expectEqual(@as(i32, 0), it.RemoveGList(w, layout, 1));
    try testing.expect(ib.input.active == null);
    try testing.expect(gadgetclass.gadgetOf(ib, second).window == null);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(layout);
    it.DisposeObject(own);
    display.down(ib);
    try tearDown(ib);
}

test "layoutgclass: a child replaced takes its place, its record and its window; the old one let go of and disposed" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const lg = intuition.layoutgclass;
    const it = ib.iface();
    const display = try Display.up(ib);

    // Two lines of text with a button between them, the second labelled.
    const first = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_TabCycle, .data = 1 },
        .{ .tag = gc.STRINGA_MaxChars, .data = 16 },
        .{},
    }).?;
    const second = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_TabCycle, .data = 1 },
        .{ .tag = gc.STRINGA_MaxChars, .data = 16 },
        .{},
    }).?;
    const layout = it.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 0 },
        .{ .tag = gc.GA_Top, .data = 0 },
        .{ .tag = gc.GA_Width, .data = 60 },
        .{ .tag = gc.GA_Height, .data = 28 },
        .{ .tag = lg.LAYOUTA_Spacing, .data = 1 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(first) },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(framedButton(ib, "B", 3)) },
        .{ .tag = lg.CHILDA_WeightHeight, .data = 0 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(second) },
        .{ .tag = lg.CHILDA_Label, .data = @intFromPtr("_x") },
        .{},
    }).?;
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(layout) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    const was = boxOf(ib, second);
    try testing.expect(it.ActivateGadget(second, w, null));
    try testing.expectEqual(ib.input.active.?, second);

    // The second replaced while it has the keys: it lets go of them and
    // is disposed of (the leak check at the end says so); the new one
    // stands where it stood, in the window, with its label's key.
    const third = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_TabCycle, .data = 1 },
        .{ .tag = gc.STRINGA_MaxChars, .data = 16 },
        .{},
    }).?;
    _ = it.SetGadgetAttrsTagList(layout, w, &[_]TagItem{
        .{ .tag = lg.LAYOUTA_ModifyChild, .data = @intFromPtr(second) },
        .{ .tag = lg.CHILDA_Replace, .data = @intFromPtr(third) },
        .{},
    });
    try testing.expect(ib.input.active == null);
    try testing.expect(@intFromPtr(gadgetclass.gadgetOf(ib, third).window) == @intFromPtr(w));
    try testing.expectEqual(@as(usize, 'x'), getAttr(ib, third, gc.GA_Key));
    const now = boxOf(ib, third);
    try testing.expectEqual(was.left, now.left);
    try testing.expectEqual(was.top, now.top);
    try testing.expectEqual(was.width, now.width);
    try testing.expectEqual(was.height, now.height);

    // In the old one's place among the members: Tab from the first goes
    // past the button to it.
    const f = boxOf(ib, first);
    click(ib, f.left + 2, f.top + 2);
    rawKey(ib, 0x42); // Tab
    try testing.expectEqual(ib.input.active.?, third);

    // A child already there is not taken again, and a gadget that is no
    // child names none.
    _ = it.SetGadgetAttrsTagList(layout, w, &[_]TagItem{
        .{ .tag = lg.LAYOUTA_ModifyChild, .data = @intFromPtr(third) },
        .{ .tag = lg.CHILDA_Replace, .data = @intFromPtr(first) },
        .{},
    });
    try testing.expect(@intFromPtr(gadgetclass.gadgetOf(ib, third).window) == @intFromPtr(w));
    try testing.expectEqual(f.top, boxOf(ib, first).top);

    // A hidden child replaced stays hidden, out of the members; shown
    // again, the new one is a member where the old one was, in the window.
    const fourth = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_TabCycle, .data = 1 },
        .{ .tag = gc.STRINGA_MaxChars, .data = 16 },
        .{},
    }).?;
    var seen: [4]*Object = undefined;
    click(ib, 62, 38); // beside the layout: the field lets go of the keys
    try testing.expect(ib.input.active == null);
    _ = it.SetGadgetAttrsTagList(layout, w, &[_]TagItem{
        .{ .tag = lg.LAYOUTA_ModifyChild, .data = @intFromPtr(third) },
        .{ .tag = lg.CHILDA_Hidden, .data = 1 },
        .{},
    });
    try testing.expectEqual(@as(usize, 2), membersOf(ib, layout, &seen));
    _ = it.SetGadgetAttrsTagList(layout, w, &[_]TagItem{
        .{ .tag = lg.LAYOUTA_ModifyChild, .data = @intFromPtr(third) },
        .{ .tag = lg.CHILDA_Replace, .data = @intFromPtr(fourth) },
        .{},
    });
    try testing.expectEqual(@as(usize, 2), membersOf(ib, layout, &seen));
    try testing.expectEqual(@as(usize, 'x'), getAttr(ib, fourth, gc.GA_Key));
    _ = it.SetGadgetAttrsTagList(layout, w, &[_]TagItem{
        .{ .tag = lg.LAYOUTA_ModifyChild, .data = @intFromPtr(fourth) },
        .{ .tag = lg.CHILDA_Hidden, .data = 0 },
        .{},
    });
    try testing.expectEqual(@as(usize, 3), membersOf(ib, layout, &seen));
    try testing.expectEqual(first, seen[0]);
    try testing.expectEqual(fourth, seen[2]);
    try testing.expect(@intFromPtr(gadgetclass.gadgetOf(ib, fourth).window) == @intFromPtr(w));

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(layout);
    display.down(ib);
    try tearDown(ib);
}

test "gadget shortcuts: a `_` names the key, the window works the gadget, and the label loses the mark" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const lg = intuition.layoutgclass;
    const wc = intuition.windowclass;
    const pg = intuition.propgclass;
    const it = ib.iface();
    const display = try Display.sized(ib, 112, 56, .rgb565);

    // A `_` in a button's own label, and in the labels a layout gives its
    // other children.
    const ok = framedButton(ib, "_Ok", 1);
    try testing.expectEqual(@as(usize, 'o'), getAttr(ib, ok, gc.GA_Key));
    // The mark is not drawn, so it takes no room: the same button as one
    // labelled without it.
    const plain = framedButton(ib, "Ok", 9);
    var marked_size = gc.GpDomain{ .which = gc.GDOMAIN_NOMINAL };
    var plain_size = gc.GpDomain{ .which = gc.GDOMAIN_NOMINAL };
    _ = it.SendMessage(ok, @ptrCast(&marked_size));
    _ = it.SendMessage(plain, @ptrCast(&plain_size));
    try testing.expectEqual(plain_size.domain.width, marked_size.domain.width);
    it.DisposeObject(plain);

    const name = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_ID, .data = 2 },
        .{ .tag = gc.STRINGA_MaxChars, .data = 16 },
        .{},
    }).?;
    const volume = it.NewObjectTagList(null, classusr.PROPGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_ID, .data = 3 },
        .{ .tag = pg.PGA_Freedom, .data = pg.FREEVERT },
        .{ .tag = pg.PGA_Total, .data = 10 },
        .{ .tag = pg.PGA_Visible, .data = 1 },
        .{ .tag = pg.PGA_Top, .data = 0 },
        .{},
    }).?;
    const layout = it.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = lg.LAYOUTA_Margin, .data = 2 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(name) },
        .{ .tag = lg.CHILDA_Label, .data = @intFromPtr("_Name") },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(volume) },
        .{ .tag = lg.CHILDA_Label, .data = @intFromPtr("_Volume") },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(ok) },
        .{ .tag = lg.CHILDA_WeightHeight, .data = 0 },
        .{},
    }).?;
    try testing.expectEqual(@as(usize, 'n'), getAttr(ib, name, gc.GA_Key));
    try testing.expectEqual(@as(usize, 'v'), getAttr(ib, volume, gc.GA_Key));

    const object = it.NewObjectTagList(null, classusr.WINDOWCLASS, &[_]TagItem{
        .{ .tag = wn.WA_Title, .data = @intFromPtr("K") },
        .{ .tag = wn.WA_SimpleRefresh, .data = 1 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wc.WINDOWA_Layout, .data = @intFromPtr(layout) },
        .{},
    }).?;
    var open = wc.WmOpen{};
    const w: *intuition.Window = @ptrFromInt(it.SendMessage(object, @ptrCast(&open)));
    var code: u32 = 99;
    var handle = wc.WmHandleInput{ .code = &code };

    // A key no gadget answers to is the program's, as it always was.
    rawKey(ib, 0x32); // 'x'
    try testing.expectEqual(wc.WMHI_VANILLAKEY | 'x', it.SendMessage(object, @ptrCast(&handle)));
    try testing.expectEqual(wc.WINDOW_NOGADGET, getAttr(ib, object, wc.WINDOWA_GadgetID));

    // The button's key: reported as a press that finished.
    rawKey(ib, 0x18); // 'o'
    try testing.expectEqual(wc.WMHI_GADGETUP | 1, it.SendMessage(object, @ptrCast(&handle)));
    try testing.expectEqual(@as(u32, 1), code);
    // In upper case too: the case a key is typed in makes no difference.
    const shifted_o: sdk.devices.inputevent.InputEvent = .{
        .class = sdk.devices.inputevent.IECLASS_RAWKEY,
        .code = 0x18,
        .qualifier = sdk.devices.inputevent.IEQUALIFIER_LSHIFT,
    };
    _input.handle(ib, &shifted_o);
    try testing.expectEqual(wc.WMHI_GADGETUP | 1, it.SendMessage(object, @ptrCast(&handle)));
    // The word says the gadget; the object says it too, and the keys held.
    try testing.expectEqual(@as(usize, 1), getAttr(ib, object, wc.WINDOWA_GadgetID));
    try testing.expect(getAttr(ib, object, wc.WINDOWA_Qualifier) & sdk.devices.inputevent.IEQUALIFIER_LSHIFT != 0);

    // The scroller's key moves it on a thing, and back with Shift held.
    rawKey(ib, 0x34); // 'v'
    try testing.expectEqual(wc.WMHI_GADGETUP | 3, it.SendMessage(object, @ptrCast(&handle)));
    try testing.expectEqual(@as(u32, 1), code);
    try testing.expectEqual(@as(usize, 1), getAttr(ib, volume, pg.PGA_Top));
    const shifted_v: sdk.devices.inputevent.InputEvent = .{
        .class = sdk.devices.inputevent.IECLASS_RAWKEY,
        .code = 0x34,
        .qualifier = sdk.devices.inputevent.IEQUALIFIER_LSHIFT,
    };
    _input.handle(ib, &shifted_v);
    try testing.expectEqual(wc.WMHI_GADGETUP | 3, it.SendMessage(object, @ptrCast(&handle)));
    try testing.expectEqual(@as(usize, 0), getAttr(ib, volume, pg.PGA_Top));

    // A disabled gadget answers to nothing: its key is the program's.
    _ = it.SetAttrsTagList(ok, &[_]TagItem{ .{ .tag = gc.GA_Disabled, .data = 1 }, .{} });
    rawKey(ib, 0x18);
    try testing.expectEqual(wc.WMHI_VANILLAKEY | 'o', it.SendMessage(object, @ptrCast(&handle)));
    _ = it.SetAttrsTagList(ok, &[_]TagItem{ .{ .tag = gc.GA_Disabled, .data = 0 }, .{} });

    // The line of text's key gives it the keyboard, with nothing reported;
    // what is typed after that is text.
    rawKey(ib, 0x36); // 'n'
    try testing.expectEqual(wc.WMHI_LASTMSG, it.SendMessage(object, @ptrCast(&handle)));
    try testing.expectEqual(ib.input.active.?, name);
    rawKey(ib, 0x18); // 'o', into the line now
    try testing.expectEqual(@as(usize, 'o'), firstChar(ib, name));

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.DisposeObject(object);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "windowclass: an update says which gadget told it, and whether it was interim" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const wc = intuition.windowclass;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.up(ib);

    const object = it.NewObjectTagList(null, classusr.WINDOWCLASS, &[_]TagItem{
        .{ .tag = wn.WA_Title, .data = @intFromPtr("U") },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_IDCMPUPDATE },
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{},
    }).?;
    var open = wc.WmOpen{};
    const w: *intuition.Window = @ptrFromInt(it.SendMessage(object, @ptrCast(&open)));
    const win: *_window.Window = @ptrCast(@alignCast(w));
    var code: u32 = 0;
    var handle = wc.WmHandleInput{ .code = &code };

    // Told while still being worked: the gadget's GA_ID, and REPEAT.
    const moving = ib.utility_base.CloneTagItems(&[_]TagItem{ .{ .tag = gc.GA_ID, .data = 7 }, .{} }).?;
    try testing.expect(_window.sendUpdate(ib, win, moving, true));
    try testing.expectEqual(wc.WMHI_IDCMPUPDATE, it.SendMessage(object, @ptrCast(&handle)));
    try testing.expectEqual(@as(usize, 7), getAttr(ib, object, wc.WINDOWA_GadgetID));
    try testing.expect(getAttr(ib, object, wc.WINDOWA_Qualifier) & ie.IEQUALIFIER_REPEAT != 0);

    // Told as it finished, by something with no GA_ID: no gadget, no REPEAT.
    const done = ib.utility_base.CloneTagItems(&[_]TagItem{ .{ .tag = gc.GA_Top, .data = 3 }, .{} }).?;
    try testing.expect(_window.sendUpdate(ib, win, done, false));
    try testing.expectEqual(wc.WMHI_IDCMPUPDATE, it.SendMessage(object, @ptrCast(&handle)));
    try testing.expectEqual(wc.WINDOW_NOGADGET, getAttr(ib, object, wc.WINDOWA_GadgetID));
    try testing.expect(getAttr(ib, object, wc.WINDOWA_Qualifier) & ie.IEQUALIFIER_REPEAT == 0);
    try testing.expectEqual(wc.WMHI_LASTMSG, it.SendMessage(object, @ptrCast(&handle)));

    // Made without bars: none to read.
    try testing.expectEqual(@as(usize, 0), getAttr(ib, object, wc.WINDOWA_VertScroller));
    try testing.expectEqual(@as(usize, 0), getAttr(ib, object, wc.WINDOWA_HorizScroller));

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.DisposeObject(object);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "a plain button with a label is as small as its frame round the label" {
    const ib = try setUp();
    defer kexec.deinit();
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const plain = it.NewObjectTagList(null, classusr.BUTTONGCLASS, &[_]TagItem{ .{ .tag = gc.GA_Text, .data = @intFromPtr("OK") }, .{} }).?;
    const framed = framedButton(ib, "OK", 1);
    const wide = it.NewObjectTagList(null, classusr.BUTTONGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Text, .data = @intFromPtr("OK") },
        .{ .tag = gc.GA_Width, .data = 70 },
        .{ .tag = gc.GA_Height, .data = 3 },
        .{},
    }).?;
    inline for (.{ gc.GDOMAIN_MINIMUM, gc.GDOMAIN_NOMINAL }) |which| {
        var a = gc.GpDomain{ .which = which };
        var b = gc.GpDomain{ .which = which };
        try testing.expectEqual(@as(usize, 1), it.SendMessage(plain, @ptrCast(&a)));
        _ = it.SendMessage(framed, @ptrCast(&b));
        try testing.expectEqual(b.domain.width, a.domain.width);
        try testing.expectEqual(b.domain.height, a.domain.height);
        try testing.expect(a.domain.width < 80);
    }
    // Made with a size: that, where the label fits in it.
    var least = gc.GpDomain{ .which = gc.GDOMAIN_MINIMUM };
    var looks = gc.GpDomain{ .which = gc.GDOMAIN_NOMINAL };
    _ = it.SendMessage(wide, @ptrCast(&least));
    _ = it.SendMessage(wide, @ptrCast(&looks));
    try testing.expectEqual(@as(i32, 70), looks.domain.width);
    try testing.expectEqual(least.domain.height, looks.domain.height);
    it.DisposeObject(plain);
    it.DisposeObject(framed);
    it.DisposeObject(wide);
    try tearDown(ib);
}

test "sliders: what stands where, in things and in fractions" {
    const pg = intuition.propgclass;

    // A hundred things with ten in view: nine of the ninety-nine gaps are
    // in view, and the knob is that much of the container. Nothing is
    // scrolled yet, so it is at the near end.
    const at_top = pg.valuesOf(100, 10, 0);
    try testing.expectEqual(@as(u32, 0), at_top.pot);
    try testing.expectEqual(@as(u32, (9 * pg.MAXBODY) / 99), at_top.body);

    // Scrolled as far as it goes: the knob is at the far end, and a top
    // past that is brought back to it.
    const at_end = pg.valuesOf(100, 10, 90);
    try testing.expectEqual(pg.MAXPOT, at_end.pot);
    try testing.expectEqual(@as(u32, 90), pg.valuesOf(100, 10, 500).top);

    // Everything in view: the knob fills the container and does not move.
    const all = pg.valuesOf(10, 10, 0);
    try testing.expectEqual(pg.MAXBODY, all.body);
    try testing.expectEqual(@as(u32, 0), all.pot);

    // One thing in view - a slider that picks a value rather than a view
    // of a list. There is no overlap to leave, so the knob is measured
    // whole against the total: a hundredth of the container, not nothing.
    // A knob of no size is one a page cannot step by.
    const one = pg.valuesOf(100, 1, 0);
    try testing.expectEqual(@as(u32, pg.MAXBODY / 100), one.body);
    try testing.expect(one.body > 0);
    try testing.expectEqual(@as(u32, 99), pg.valuesOf(100, 1, 99).top);
    try testing.expectEqual(pg.MAXPOT, pg.valuesOf(100, 1, 99).pot);

    // Two in view has one of overlap, which is where the rule begins.
    try testing.expectEqual(@as(u32, pg.MAXBODY / 99), pg.valuesOf(100, 2, 0).body);

    // A knob at the far end names the last thing that can be first, for a
    // single-thing view as much as for any other.
    try testing.expectEqual(@as(u32, 99), pg.topOf(100, 1, pg.MAXPOT));

    // And back the other way, which is what a drag answers with.
    try testing.expectEqual(@as(u32, 0), pg.topOf(100, 10, 0));
    try testing.expectEqual(@as(u32, 90), pg.topOf(100, 10, pg.MAXPOT));
    try testing.expectEqual(@as(u32, 45), pg.topOf(100, 10, pg.MAXPOT / 2));
}

test "the wheel: to the gadget under the pointer through a group, and else to the window" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const pg = intuition.propgclass;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.up(ib);

    // A bar in a group at the window's left: a hundred things, sixteen in
    // view, so a notch is two.
    const bar = it.NewObjectTagList(null, classusr.PROPGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 4 },
        .{ .tag = gc.GA_Top, .data = 4 },
        .{ .tag = gc.GA_Width, .data = 10 },
        .{ .tag = gc.GA_Height, .data = 20 },
        .{ .tag = gc.GA_ID, .data = 5 },
        .{ .tag = pg.PGA_Freedom, .data = pg.FREEVERT },
        .{ .tag = pg.PGA_Total, .data = 100 },
        .{ .tag = pg.PGA_Visible, .data = 16 },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{ .tag = intuition.icclass.ICA_TARGET, .data = intuition.icclass.ICTARGET_IDCMP },
        .{},
    }).?;
    const group = it.NewObjectTagList(null, classusr.GROUPGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 4 },
        .{ .tag = gc.GA_Top, .data = 4 },
        .{ .tag = gc.GA_Width, .data = 10 },
        .{ .tag = gc.GA_Height, .data = 20 },
        .{},
    }).?;
    var add = classusr.OpMember{ .method_id = classusr.OM_ADDMEMBER, .object = bar };
    try testing.expect(it.SendMessage(group, @ptrCast(&add)) != 0);
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 28 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(group) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_IDCMPUPDATE | wn.IDCMP_MOUSEWHEEL | wn.IDCMP_GADGETUP },
        .{},
    }).?;
    var got: [8]intuition.IntuiMessage = undefined;
    const wheelEvent = struct {
        fn turn(base: *IntuitionBase, across: i32, down: i32, qualifier: u32) void {
            const e = ie.InputEvent{ .class = ie.IECLASS_RAWMOUSE, .code = ie.IECODE_WHEEL, .qualifier = qualifier, .x = across, .y = down };
            _input.handle(base, &e);
        }
    }.turn;

    // Over the bar, through the group: two notches down are four things,
    // told to its target as a drag's end is and reported, as a press let go
    // is, as the bar's own GADGETUP with its top; the window hears no wheel.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 8, 12 + 10);
    wheelEvent(ib, 0, 2, 0);
    try testing.expectEqual(@as(usize, 4), getAttr(ib, bar, pg.PGA_Top));
    const n = drainMessages(ib, w, &got);
    try testing.expect(n >= 1);
    var reported = false;
    for (got[0..@min(n, got.len)]) |m| {
        try testing.expect(m.class != wn.IDCMP_MOUSEWHEEL);
        if (m.class == wn.IDCMP_GADGETUP) {
            try testing.expectEqual(@as(u32, 4), m.code);
            try testing.expectEqual(@as(?*anyopaque, @ptrCast(bar)), m.iaddress);
            reported = true;
        }
    }
    try testing.expect(reported);
    // Up past the start it stops there.
    wheelEvent(ib, 0, -9, 0);
    try testing.expectEqual(@as(usize, 0), getAttr(ib, bar, pg.PGA_Top));
    _ = drainMessages(ib, w, &got);

    // Over the window where no gadget is: to the program, the notches in
    // the code; Shift turns them across.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 40, 12 + 15);
    wheelEvent(ib, 0, 3, 0);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_MOUSEWHEEL, got[0].class);
    try testing.expectEqual(@as(i16, 3), wn.wheelDown(got[0].code));
    try testing.expectEqual(@as(i16, 0), wn.wheelAcross(got[0].code));
    wheelEvent(ib, 0, -1, ie.IEQUALIFIER_LSHIFT);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(@as(i16, -1), wn.wheelAcross(got[0].code));
    try testing.expectEqual(@as(i16, 0), wn.wheelDown(got[0].code));

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(group); // the bar goes with it
    display.down(ib);
    try tearDown(ib);
}

test "sliders: dragged, paged, and set" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const pg = intuition.propgclass;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.up(ib);

    // A slider down the right of a window: a hundred things, ten in view.
    const slider = it.NewObjectTagList(null, classusr.PROPGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 4 },
        .{ .tag = gc.GA_Top, .data = 4 },
        .{ .tag = gc.GA_Width, .data = 10 },
        .{ .tag = gc.GA_Height, .data = 20 },
        .{ .tag = gc.GA_ID, .data = 3 },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{ .tag = pg.PGA_Freedom, .data = pg.FREEVERT },
        .{ .tag = pg.PGA_Total, .data = 100 },
        .{ .tag = pg.PGA_Visible, .data = 50 },
        .{ .tag = pg.PGA_Top, .data = 0 },
        .{ .tag = intuition.icclass.ICA_TARGET, .data = intuition.icclass.ICTARGET_IDCMP },
        .{},
    }).?;
    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 28 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(slider) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_GADGETUP | wn.IDCMP_IDCMPUPDATE },
        .{},
    }).?;
    var got: [8]intuition.IntuiMessage = undefined;

    // What it was given in things it answers in fractions as well.
    try testing.expectEqual(@as(usize, 0), getAttr(ib, slider, pg.PGA_Top));
    try testing.expectEqual(@as(usize, 0), getAttr(ib, slider, pg.PGA_VertPot));
    try testing.expectEqual(@as(usize, (49 * pg.MAXBODY) / 99), getAttr(ib, slider, pg.PGA_VertBody));

    // Half of them are in view, so the knob is half the container and a
    // press near the top of it takes hold; dragged past the bottom it
    // stops at the last thing that can be first.
    pointerEvent(ib, ie.IECODE_LBUTTON, 8, 12 + 8);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 8, 12 + 60);
    try testing.expectEqual(@as(usize, 50), getAttr(ib, slider, pg.PGA_Top));
    try testing.expectEqual(@as(usize, pg.MAXPOT), getAttr(ib, slider, pg.PGA_VertPot));
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 8, 12 + 60);

    // The window was told as it went and once more at the end, and then
    // that the gadget was let go.
    const n = drainMessages(ib, w, &got);
    try testing.expect(n >= 2);
    try testing.expectEqual(wn.IDCMP_IDCMPUPDATE, got[0].class);
    const told: [*]const TagItem = @ptrCast(@alignCast(got[0].iaddress.?));
    try testing.expectEqual(pg.PGA_Top, told[0].tag);
    try testing.expectEqual(wn.IDCMP_GADGETUP, got[n - 1].class);

    // Which slider moved goes with it, so a program listening to several
    // on one target can tell them apart.
    var said_id = false;
    var t: usize = 0;
    while (told[t].tag != utility.TAG_DONE) : (t += 1) {
        if (told[t].tag == gc.GA_ID) {
            try testing.expectEqual(@as(usize, 3), told[t].data);
            said_id = true;
        }
    }
    try testing.expect(said_id);

    // A program setting it moves the knob: back to the near end.
    const home = [_]TagItem{ .{ .tag = pg.PGA_Top, .data = 0 }, .{} };
    _ = ib.iface().SetGadgetAttrsTagList(slider, @ptrCast(@alignCast(w)), &home);
    try testing.expectEqual(@as(usize, 0), getAttr(ib, slider, pg.PGA_VertPot));

    // A press below the knob is a page: the last thing in view becomes the
    // first, so one line of the old view stays in the new one.
    _ = drainMessages(ib, w, &got);
    pointerEvent(ib, ie.IECODE_LBUTTON, 8, 12 + 22);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 8, 12 + 22);
    try testing.expectEqual(@as(usize, 49), getAttr(ib, slider, pg.PGA_Top));

    // And a slider given fractions rather than things answers in them.
    const free = it.NewObjectTagList(null, classusr.PROPGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Width, .data = 20 },
        .{ .tag = gc.GA_Height, .data = 8 },
        .{ .tag = pg.PGA_Freedom, .data = pg.FREEHORIZ },
        .{ .tag = pg.PGA_HorizPot, .data = pg.MAXPOT / 4 },
        .{ .tag = pg.PGA_HorizBody, .data = pg.MAXBODY / 2 },
        .{},
    }).?;
    try testing.expectEqual(@as(usize, pg.MAXPOT / 4), getAttr(ib, free, pg.PGA_HorizPot));
    try testing.expectEqual(@as(usize, pg.MAXBODY / 2), getAttr(ib, free, pg.PGA_HorizBody));
    it.DisposeObject(free);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    ib.iface().CloseWindow(w);
    try testing.expect(ib.iface().CloseScreen(screen));
    it.DisposeObject(slider);
    display.down(ib);
    try tearDown(ib);
}

test "sliders: the flags a freedom change keeps, and one told only in fractions" {
    const ib = try setUp();
    defer kexec.deinit();
    const gc = intuition.gadgetclass;
    const pg = intuition.propgclass;
    const it = ib.iface();

    // Setting which way the knob may move changes that and nothing else.
    // The look is asked for first, so a freedom that masked the whole word
    // down to its own two bits would take it away again.
    const look = it.NewObjectTagList(null, classusr.PROPGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Width, .data = 12 },
        .{ .tag = gc.GA_Height, .data = 40 },
        .{ .tag = pg.PGA_NewLook, .data = 1 },
        .{ .tag = pg.PGA_Borderless, .data = 1 },
        .{ .tag = pg.PGA_Freedom, .data = pg.FREEVERT },
        .{},
    }).?;
    try testing.expectEqual(@as(usize, 1), getAttr(ib, look, pg.PGA_NewLook));
    try testing.expectEqual(@as(usize, 1), getAttr(ib, look, pg.PGA_Borderless));
    try testing.expectEqual(@as(usize, pg.FREEVERT), getAttr(ib, look, pg.PGA_Freedom));
    it.DisposeObject(look);

    // A slider given a pot and no counts still says which thing is first:
    // it starts with a count of its own, so the two are in step from the
    // beginning whichever the program speaks in.
    const fractions = it.NewObjectTagList(null, classusr.PROPGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Width, .data = 12 },
        .{ .tag = gc.GA_Height, .data = 40 },
        .{ .tag = pg.PGA_VertPot, .data = pg.MAXPOT },
        .{},
    }).?;
    const total = getAttr(ib, fractions, pg.PGA_Total);
    const visible = getAttr(ib, fractions, pg.PGA_Visible);
    try testing.expect(total > 0 and visible > 0 and visible < total);
    try testing.expectEqual(total - visible, getAttr(ib, fractions, pg.PGA_Top));
    // And its knob has a size, rather than the whole container.
    try testing.expect(getAttr(ib, fractions, pg.PGA_VertBody) < pg.MAXBODY);
    it.DisposeObject(fractions);

    // A knob free both ways is read along the horizontal, so that is the
    // pot `PGA_Top` follows.
    const both = it.NewObjectTagList(null, classusr.PROPGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Width, .data = 40 },
        .{ .tag = gc.GA_Height, .data = 40 },
        .{ .tag = pg.PGA_Freedom, .data = pg.FREEHORIZ | pg.FREEVERT },
        .{ .tag = pg.PGA_VertPot, .data = 0 },
        .{ .tag = pg.PGA_HorizPot, .data = pg.MAXPOT },
        .{},
    }).?;
    try testing.expectEqual(
        getAttr(ib, both, pg.PGA_Total) - getAttr(ib, both, pg.PGA_Visible),
        getAttr(ib, both, pg.PGA_Top),
    );
    it.DisposeObject(both);

    // A knob free neither way could not be used and has no axis to answer
    // on, so it is made vertical.
    const stuck = it.NewObjectTagList(null, classusr.PROPGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Width, .data = 12 },
        .{ .tag = gc.GA_Height, .data = 40 },
        .{ .tag = pg.PGA_Freedom, .data = 0 },
        .{},
    }).?;
    try testing.expectEqual(@as(usize, pg.FREEVERT), getAttr(ib, stuck, pg.PGA_Freedom));
    it.DisposeObject(stuck);

    try tearDown(ib);
}

test "sliders: in a window's border one of the new look takes the border's colours, frame or not; the old look keeps its own, in grey while inactive" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const pg = intuition.propgclass;
    const it = ib.iface();
    const display = try Display.up(ib);

    // A bar down the right border, half of it knob: with its frame, the
    // knob's inside at row 20 and the channel below the knob at row 28;
    // row 35 is the border under the bar.
    const knob_inside = .{ 58, 20 };
    const beside = .{ 58, 28 };
    const border = .{ 58, 35 };
    var screen: ?*intuition.Screen = null;
    for ([_]bool{ true, false }) |new_look| {
        const bar = it.NewObjectTagList(null, classusr.PROPGCLASS, &[_]TagItem{
            .{ .tag = gc.GA_RelRight, .data = @bitCast(@as(isize, -9)) },
            .{ .tag = gc.GA_Top, .data = 14 },
            .{ .tag = gc.GA_Width, .data = 10 },
            .{ .tag = gc.GA_Height, .data = 20 },
            .{ .tag = gc.GA_RightBorder, .data = 1 },
            .{ .tag = pg.PGA_NewLook, .data = @intFromBool(new_look) },
            .{ .tag = pg.PGA_Freedom, .data = pg.FREEVERT },
            .{ .tag = pg.PGA_Total, .data = 10 },
            .{ .tag = pg.PGA_Visible, .data = 5 },
            .{},
        }).?;
        const w = it.OpenWindowTagList(&[_]TagItem{
            .{ .tag = wn.WA_Width, .data = 64 },
            .{ .tag = wn.WA_Height, .data = 40 },
            .{ .tag = wn.WA_DragBar, .data = 1 },
            .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(bar) },
            .{ .tag = wn.WA_Activate, .data = 1 },
            .{},
        }).?;
        screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
        const active_knob = display.pixel(knob_inside[0], knob_inside[1]);
        const active_border = display.pixel(border[0], border[1]);
        try testing.expect(active_border != 0xAD55);
        // In the new look the channel is the border, the window's fill.
        if (new_look) try testing.expectEqual(active_border, display.pixel(beside[0], beside[1]));

        // Another window taken active: the border is drawn again in the
        // background pen, and the bar with it.
        const other = it.OpenWindowTagList(&[_]TagItem{
            .{ .tag = wn.WA_Top, .data = 28 },
            .{ .tag = wn.WA_Width, .data = 12 },
            .{ .tag = wn.WA_Height, .data = 12 },
            .{ .tag = wn.WA_Borderless, .data = 1 },
            .{ .tag = wn.WA_Activate, .data = 1 },
            .{},
        }).?;
        try testing.expectEqual(@as(usize, 0), windowAttr(ib, w, wn.WA_Active));
        try testing.expectEqual(@as(u16, 0xAD55), display.pixel(border[0], border[1]));
        if (new_look) {
            // The channel and the knob are the inactive border's colour,
            // the knob told apart by its edge.
            try testing.expectEqual(@as(u16, 0xAD55), display.pixel(beside[0], beside[1]));
            try testing.expectEqual(@as(u16, 0xAD55), display.pixel(knob_inside[0], knob_inside[1]));
        } else {
            // The old look's knob keeps its own colour, the fill - in its
            // grey while the window is not the active one, as a knob
            // anywhere else in such a window is.
            try testing.expectEqual(@as(u16, 0x6457), active_knob);
            try testing.expectEqual(@as(u16, 0x8430), display.pixel(knob_inside[0], knob_inside[1]));
        }
        it.CloseWindow(other);
        it.CloseWindow(w);
        it.DisposeObject(bar);
    }
    try testing.expect(it.CloseScreen(screen.?));
    display.down(ib);
    try tearDown(ib);
}

test "gadgets: buttons pressed, followed off and on, told about, disabled and taken out" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.up(ib);

    // A labelled button of its own frame, and one placed from the window's
    // right edge that tells the window what happens to it.
    const a = it.NewObjectTagList(null, classusr.BUTTONGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 6 },
        .{ .tag = gc.GA_Top, .data = 4 },
        .{ .tag = gc.GA_Width, .data = 20 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.GA_Text, .data = @intFromPtr("A") },
        .{ .tag = gc.GA_ID, .data = 7 },
        .{ .tag = gc.GA_Immediate, .data = 1 },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{},
    }).?;
    const b = it.NewObjectTagList(null, classusr.BUTTONGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_RelRight, .data = @bitCast(@as(isize, -25)) },
        .{ .tag = gc.GA_Top, .data = 4 },
        .{ .tag = gc.GA_Width, .data = 20 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.GA_ID, .data = 9 },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{ .tag = gc.GA_Previous, .data = @intFromPtr(a) },
        .{ .tag = intuition.icclass.ICA_TARGET, .data = intuition.icclass.ICTARGET_IDCMP },
        .{},
    }).?;
    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 28 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(a) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_GADGETDOWN | wn.IDCMP_GADGETUP | wn.IDCMP_IDCMPUPDATE },
        .{},
    }).?;
    var got: [8]intuition.IntuiMessage = undefined;

    // Both drawn when the window opened: a raised frame, the ground inside.
    // B's left is the window's width - 1 - 25.
    try testing.expectEqual(@as(u16, 0xFFFF), display.pixel(6, 12 + 4));
    try testing.expectEqual(@as(u16, 0xAD55), display.pixel(8, 12 + 6));
    try testing.expectEqual(@as(u16, 0xFFFF), display.pixel(38, 12 + 4));

    // Pressed: GADGETDOWN, and drawn selected - sunk and filled - while held.
    pointerEvent(ib, ie.IECODE_LBUTTON, 10, 12 + 8);
    try testing.expectEqual(@as(u16, 0x6457), display.pixel(8, 12 + 6));
    // Off it, it lets go; back on, it is pressed again.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 40, 36);
    try testing.expectEqual(@as(u16, 0xAD55), display.pixel(8, 12 + 6));
    pointerEvent(ib, ie.IECODE_NOBUTTON, 12, 12 + 8);
    try testing.expectEqual(@as(u16, 0x6457), display.pixel(8, 12 + 6));
    // Let go over it: GADGETUP, the gadget in iaddress, and drawn let go.
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 12, 12 + 8);
    try testing.expectEqual(@as(u16, 0xAD55), display.pixel(8, 12 + 6));
    try testing.expectEqual(@as(usize, 2), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_GADGETDOWN, got[0].class);
    try testing.expectEqual(wn.IDCMP_GADGETUP, got[1].class);
    try testing.expectEqual(@as(usize, 7), getAttr(ib, @ptrCast(got[1].iaddress.?), gc.GA_ID));

    // Let go somewhere else: pressed, but no GADGETUP.
    pointerEvent(ib, ie.IECODE_LBUTTON, 10, 12 + 8);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 40, 36);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 40, 36);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_GADGETDOWN, got[0].class);

    // B tells the window its ID - an interim update on the press, a final
    // one on the release - and then GADGETUP.
    click(ib, 45, 12 + 8);
    try testing.expectEqual(@as(usize, 3), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_IDCMPUPDATE, got[0].class);
    try testing.expectEqual(wn.IDCMP_IDCMPUPDATE, got[1].class);
    const told: [*]const TagItem = @ptrCast(@alignCast(got[1].iaddress.?));
    try testing.expectEqual(gc.GA_ID, told[0].tag);
    try testing.expectEqual(@as(usize, 9), told[0].data);
    try testing.expectEqual(wn.IDCMP_GADGETUP, got[2].class);

    // Disabled, A is not pressed at all.
    const off = [_]TagItem{ .{ .tag = gc.GA_Disabled, .data = 1 }, .{} };
    _ = ib.iface().SetGadgetAttrsTagList(a, @ptrCast(@alignCast(w)), &off);
    click(ib, 10, 12 + 8);
    try testing.expectEqual(@as(usize, 0), drainMessages(ib, w, &got));

    // Taken out, first B then A, each from where it was.
    try testing.expectEqual(@as(i32, 1), ib.iface().RemoveGList(@ptrCast(@alignCast(w)), b, 1));
    try testing.expectEqual(@as(i32, 0), ib.iface().RemoveGList(@ptrCast(@alignCast(w)), a, -1));
    try testing.expectEqual(@as(i32, -1), ib.iface().RemoveGList(@ptrCast(@alignCast(w)), a, 1));
    // And back in, one at the end of the other.
    try testing.expectEqual(@as(u32, 0), ib.iface().AddGList(@ptrCast(@alignCast(w)), b, -1, 1));
    try testing.expectEqual(@as(u32, 0), ib.iface().AddGList(@ptrCast(@alignCast(w)), a, 0, 1));
    try testing.expectEqual(@as(i32, 1), ib.iface().RemoveGList(@ptrCast(@alignCast(w)), b, 1));

    const s: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    ib.iface().CloseWindow(w);
    it.DisposeObject(a);
    it.DisposeObject(b);
    try testing.expect(ib.iface().CloseScreen(s));
    display.down(ib);
    try tearDown(ib);
}

test "sysiclass: it refuses an image it has no design for, and knows its own size" {
    const ib = try setUp();
    defer kexec.deinit();
    const it = ib.iface();

    // An image kind this class cannot draw is not made at all. An object
    // that answered every call and put nothing on the display would be
    // worse: the caller would never learn it had asked for nothing.
    try testing.expect(it.NewObjectTagList(ib.sys_class, null, &[_]TagItem{
        .{ .tag = ic.SYSIA_Which, .data = 9999 },
        .{},
    }) == null);

    // One it can draw has a size of its own, which is what makes it that
    // image rather than a stretched copy of one.
    const close = it.NewObjectTagList(ib.sys_class, null, &[_]TagItem{
        .{ .tag = ic.SYSIA_Which, .data = ic.CLOSEIMAGE },
        .{},
    }).?;
    try testing.expect(getAttr(ib, close, ic.IA_Width) > 0);
    try testing.expect(getAttr(ib, close, ic.IA_Height) > 0);

    // And a caller that says how big still gets what it asked for.
    const wide = it.NewObjectTagList(ib.sys_class, null, &[_]TagItem{
        .{ .tag = ic.SYSIA_Which, .data = ic.CLOSEIMAGE },
        .{ .tag = ic.IA_Width, .data = 40 },
        .{ .tag = ic.IA_Height, .data = 9 },
        .{},
    }).?;
    try testing.expectEqual(@as(usize, 40), getAttr(ib, wide, ic.IA_Width));
    try testing.expectEqual(@as(usize, 9), getAttr(ib, wide, ic.IA_Height));

    it.DisposeObject(wide);
    it.DisposeObject(close);
    try tearDown(ib);
}

test "sysiclass: a check box and a radio button, in each state" {
    const ib = try setUp();
    defer kexec.deinit();
    const it = ib.iface();
    var canvas: Canvas = .{};
    const rp = canvas.up(ib);
    const white: u32 = 0xFFFFFFFF;
    const black: u32 = 0xFF000000;
    const grey: u32 = 0xFFAAAAAA;
    const blue: u32 = 0xFF6688BB;

    // A check box: its own size, a bevel with sides two pixels thick on
    // the background pen, and a tick in the text pen only when selected -
    // disabled or not, since the gadget ghosts over it.
    const check = it.NewObjectTagList(ib.sys_class, null, &[_]TagItem{
        .{ .tag = ic.SYSIA_Which, .data = ic.CHECKIMAGE },
        .{},
    }).?;
    try testing.expectEqual(@as(usize, 26), getAttr(ib, check, ic.IA_Width));
    try testing.expectEqual(@as(usize, 11), getAttr(ib, check, ic.IA_Height));
    const Tick = struct {
        fn count(c: *const Canvas) usize {
            var n: usize = 0;
            for (2..24) |x| {
                for (1..10) |y| n += @intFromBool(c.px(x, y) == 0xFF000000);
            }
            return n;
        }
    };
    for ([_]u32{ ic.IDS_NORMAL, ic.IDS_INACTIVENORMAL, ic.IDS_DISABLED }) |state| {
        it.DrawImageState(rp, check, 0, 0, state, null);
        try testing.expectEqual(@as(usize, 0), Tick.count(&canvas));
        try testing.expectEqual(grey, canvas.px(4, 5));
    }
    for ([_]u32{ ic.IDS_SELECTED, ic.IDS_INACTIVESELECTED, ic.IDS_SELECTEDDISABLED }) |state| {
        it.DrawImageState(rp, check, 0, 0, state, null);
        try testing.expect(Tick.count(&canvas) > 10);
        try testing.expectEqual(black, canvas.px(12, 7));
        try testing.expectEqual(grey, canvas.px(4, 5));
        // The bevel stays raised.
        try testing.expectEqual(white, canvas.px(5, 0));
        try testing.expectEqual(white, canvas.px(1, 5));
        try testing.expectEqual(black, canvas.px(24, 5));
        try testing.expectEqual(black, canvas.px(5, 10));
    }
    it.DisposeObject(check);

    // A radio button: lit from the top left, the other way round with a
    // dot in the fill pen when selected.
    const mx = it.NewObjectTagList(ib.sys_class, null, &[_]TagItem{
        .{ .tag = ic.SYSIA_Which, .data = ic.MXIMAGE },
        .{},
    }).?;
    try testing.expectEqual(@as(usize, 17), getAttr(ib, mx, ic.IA_Width));
    try testing.expectEqual(@as(usize, 9), getAttr(ib, mx, ic.IA_Height));
    it.DrawImageState(rp, mx, 0, 0, ic.IDS_NORMAL, null);
    try testing.expectEqual(white, canvas.px(0, 4));
    try testing.expectEqual(white, canvas.px(8, 0));
    try testing.expectEqual(black, canvas.px(16, 4));
    try testing.expectEqual(black, canvas.px(8, 8));
    try testing.expectEqual(grey, canvas.px(8, 4));
    it.DrawImageState(rp, mx, 0, 0, ic.IDS_SELECTED, null);
    try testing.expectEqual(black, canvas.px(0, 4));
    try testing.expectEqual(black, canvas.px(8, 0));
    try testing.expectEqual(white, canvas.px(16, 4));
    try testing.expectEqual(white, canvas.px(8, 8));
    try testing.expectEqual(blue, canvas.px(8, 4));
    it.DisposeObject(mx);

    ib.graphics_base.FreeRastPort(rp);
    try tearDown(ib);
}

test "images: a chain is drawn as one, and a button is as big as what it shows" {
    const ib = try setUp();
    defer kexec.deinit();
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const display = try Display.up(ib);

    // Two boxes of one colour, the second chained to the first. Drawing the
    // first puts both down.
    const red = graphics.penRGB(255, 0, 0);
    const blue = graphics.penRGB(0, 0, 255);
    const second = it.NewObjectTagList(null, classusr.FILLRECTCLASS, &[_]TagItem{
        .{ .tag = ic.IA_Left, .data = 10 },
        .{ .tag = ic.IA_Width, .data = 6 },
        .{ .tag = ic.IA_Height, .data = 6 },
        .{ .tag = ic.IA_FGPen, .data = blue },
        .{},
    }).?;
    const first = it.NewObjectTagList(null, classusr.FILLRECTCLASS, &[_]TagItem{
        .{ .tag = ic.IA_Width, .data = 6 },
        .{ .tag = ic.IA_Height, .data = 6 },
        .{ .tag = ic.IA_FGPen, .data = red },
        .{ .tag = ic.IA_NextImage, .data = @intFromPtr(second) },
        .{},
    }).?;

    const wn = intuition.windows;
    const w = ib.iface().OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    const rp: *graphics.RastPort = @ptrFromInt(windowAttr(ib, w, wn.WA_RastPort));
    ib.layers_base.LockLayer(@ptrFromInt(windowAttr(ib, w, wn.WA_Layer)));
    ib.iface().DrawImage(rp, first, 2, 2);
    ib.layers_base.UnlockLayer(@ptrFromInt(windowAttr(ib, w, wn.WA_Layer)));
    try testing.expectEqual(@as(u16, 0xF800), display.pixel(4, 4));
    try testing.expectEqual(@as(u16, 0x001F), display.pixel(14, 4));

    // A button given an image is that image's size, without being told one.
    const button = it.NewObjectTagList(null, classusr.BUTTONGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Image, .data = @intFromPtr(second) },
        .{},
    }).?;
    try testing.expectEqual(@as(usize, 6), getAttr(ib, button, gc.GA_Width));
    try testing.expectEqual(@as(usize, 6), getAttr(ib, button, gc.GA_Height));

    // And one with neither image nor frame is still hit anywhere in its box:
    // there is no shape to miss.
    const plain = it.NewObjectTagList(null, classusr.BUTTONGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Width, .data = 10 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.GA_Image, .data = @intFromPtr(second) },
        .{},
    }).?;
    const clear = [_]TagItem{ .{ .tag = gc.GA_Image, .data = 0 }, .{} };
    _ = it.SetAttrsTagList(plain, &clear);
    var ht = gc.GpHitTest{ .gadget_info = null, .mouse = .{ .x = 1, .y = 1 } };
    try testing.expectEqual(gc.GMR_GADGETHIT, it.SendMessage(plain, @ptrCast(&ht)));

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    ib.iface().CloseWindow(w);
    try testing.expect(ib.iface().CloseScreen(screen));
    it.DisposeObject(plain);
    it.DisposeObject(button);
    it.DisposeObject(first);
    it.DisposeObject(second);
    display.down(ib);
    try tearDown(ib);
}

/// A frame drawn the way frameiclass drew one before there were styles:
/// kept here as the measure the default style has to meet pixel for pixel.
fn frameBeforeStyles(ib: *IntuitionBase, rp: *graphics.RastPort, frame_type: u32, recessed: bool, edges_only: bool, ids: u32, w: i32, h: i32) void {
    const d = @import("classes/draw.zig");
    const sc = intuition.screens;
    const gb = ib.graphics_base;
    const pens = d.pensOf(null);
    const selected = ids == ic.IDS_SELECTED or ids == ic.IDS_INACTIVESELECTED;
    const sunk = recessed != selected;
    const light = if (sunk) pens[sc.SHADOWPEN] else pens[sc.SHINEPEN];
    const dark = if (sunk) pens[sc.SHINEPEN] else pens[sc.SHADOWPEN];
    const stroke: i32 = if (frame_type == ic.FRAME_DEFAULT) 1 else 2;
    const ridge_inset: i32 = if (frame_type == ic.FRAME_RIDGE) 1 else 0;
    const joins: d.Joins = if (frame_type == ic.FRAME_DEFAULT) .none else .angled;
    d.bevel(gb, rp, 0, 0, w, h, light, dark, stroke, joins);
    var dx = stroke;
    var dy: i32 = 1;
    if (ridge_inset > 0) {
        dx = ridge_inset * stroke;
        dy = ridge_inset;
        d.bevel(gb, rp, dx, dy, w - 2 * dx, h - 2 * dy, dark, light, stroke, joins);
        dx += stroke;
        dy += 1;
    }
    if (!edges_only) {
        const fill = if (selected) pens[sc.FILLPEN] else pens[sc.BACKGROUNDPEN];
        d.box(gb, rp, dx, dy, w - 2 * dx, h - 2 * dy, fill);
    }
}

test "styles: with the default alone, every frame is the frame it was before styles" {
    const ib = try setUp();
    defer kexec.deinit();
    const gb = ib.graphics_base;
    const it = ib.iface();

    const w = 17;
    const h = 11;
    var now: [w * h]u32 = undefined;
    var before: [w * h]u32 = undefined;
    var now_surface = sdk.rtg.bitmaps.Surface{ .pixels = @ptrCast(&now), .width = w, .height = h, .pitch = w * 4, .size_bytes = w * h * 4, .format = .rgba32 };
    var before_surface = now_surface;
    before_surface.pixels = @ptrCast(&before);
    const now_rp = gb.CreateRastPortTagList(&[_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&now_surface) }, .{} }).?;
    const before_rp = gb.CreateRastPortTagList(&[_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&before_surface) }, .{} }).?;

    const kinds = [_]u32{ ic.FRAME_DEFAULT, ic.FRAME_BUTTON, ic.FRAME_RIDGE };
    const states = [_]u32{ ic.IDS_NORMAL, ic.IDS_SELECTED, ic.IDS_DISABLED, ic.IDS_SELECTEDDISABLED, ic.IDS_INACTIVESELECTED, ic.IDS_INACTIVENORMAL };
    for (kinds) |kind| for ([_]bool{ false, true }) |recessed| for ([_]bool{ false, true }) |edges_only| {
        const o = it.NewObjectTagList(ib.frame_class, null, &[_]TagItem{
            .{ .tag = ic.IA_FrameType, .data = kind },
            .{ .tag = ic.IA_Recessed, .data = @intFromBool(recessed) },
            .{ .tag = ic.IA_EdgesOnly, .data = @intFromBool(edges_only) },
            .{},
        }).?;
        defer it.DisposeObject(o);
        for (states) |ids| {
            // Something that is neither pen, so an edge left bare shows.
            @memset(&now, 0x5A5A_5A5A);
            @memset(&before, 0x5A5A_5A5A);
            var draw = ic.ImpDraw{ .method_id = ic.IM_DRAWFRAME, .rast_port = now_rp, .state = ids, .dimensions = .{ .width = w, .height = h } };
            _ = it.SendMessage(o, @ptrCast(&draw));
            frameBeforeStyles(ib, before_rp, kind, recessed, edges_only, ids, w, h);
            try testing.expectEqualSlices(u32, &before, &now);
        }
    };

    gb.FreeRastPort(now_rp);
    gb.FreeRastPort(before_rp);
    try tearDown(ib);
}

test "styles: first one wins, TAG_MORE included, and a tag not known is passed over" {
    const ib = try setUp();
    defer kexec.deinit();
    const style = intuition.style;
    const _style = @import("style/_style.zig");

    const behind = [_]TagItem{
        .{ .tag = style.STYLE_Part, .data = style.PART_MAIN },
        .{ .tag = style.STYLE_BackgroundRGB, .data = 0xFF22_2222 },
        .{ .tag = style.STYLE_Radius, .data = 7 },
        .{},
    };
    var front = [_]TagItem{
        .{ .tag = style.STYLE_Part, .data = style.PART_MAIN },
        .{ .tag = style.STYLE_BackgroundRGB, .data = 0xFF11_1111 },
        .{ .tag = style.STYLE_Dummy + 0x7F, .data = 12345 },
        .{ .tag = utility.TAG_MORE, .data = @intFromPtr(&behind) },
    };
    const own = _style.keep(ib, &front).?;
    // The list is read once: what it says afterwards changes nothing.
    @memset(&front, .{});

    const it = ib.iface();
    try testing.expectEqual(@as(usize, 0xFF11_1111), it.GetStyleAttr(null, own, style.PART_MAIN, style.STATE_NORMAL, style.STYLE_Background));
    try testing.expectEqual(@as(usize, 7), it.GetStyleAttr(null, own, style.PART_MAIN, style.STATE_NORMAL, style.STYLE_Radius));
    _style.drop(ib, own);
    try tearDown(ib);
}

test "styles: the most particular state wins, the exact combination before it, the gadget's own before its screen's" {
    const ib = try setUp();
    defer kexec.deinit();
    const style = intuition.style;
    const sc = intuition.screens;
    const _style = @import("style/_style.zig");
    const d = @import("classes/draw.zig");
    const it = ib.iface();
    const pens = d.pensOf(null);
    const bg = style.STYLE_Background;

    // The default alone: the screen's pens, as frames always were.
    try testing.expectEqual(@as(usize, pens[sc.BACKGROUNDPEN]), it.GetStyleAttr(null, null, style.PART_MAIN, style.STATE_NORMAL, bg));
    try testing.expectEqual(@as(usize, pens[sc.FILLPEN]), it.GetStyleAttr(null, null, style.PART_MAIN, style.STATE_PRESSED, bg));
    try testing.expectEqual(@as(usize, pens[sc.FILLTEXTPEN]), it.GetStyleAttr(null, null, style.PART_MAIN, style.STATE_PRESSED, style.STYLE_TextPen));

    const own = _style.keep(ib, &[_]TagItem{
        .{ .tag = style.STYLE_Part, .data = style.PART_MAIN },
        .{ .tag = style.STYLE_BackgroundRGB, .data = 0xFF00_00AA },
        .{ .tag = style.STYLE_State, .data = style.STATE_DISABLED },
        .{ .tag = style.STYLE_BackgroundRGB, .data = 0xFF00_00DD },
        .{ .tag = style.STYLE_State, .data = style.STATE_CHECKED | style.STATE_DISABLED },
        .{ .tag = style.STYLE_BackgroundRGB, .data = 0xFF00_00CC },
        .{ .tag = style.STYLE_Part, .data = style.PART_TRACK },
        .{ .tag = style.STYLE_Radius, .data = 3 },
        .{ .tag = style.STYLE_Part, .data = style.classPart(style.PART_TRACK, 2) },
        .{ .tag = style.STYLE_Radius, .data = 9 },
        .{},
    }).?;

    // Normal is the gadget's; pressed it says nothing about, and the
    // default's pressed is more particular than the gadget's normal.
    try testing.expectEqual(@as(usize, 0xFF00_00AA), it.GetStyleAttr(null, own, style.PART_MAIN, style.STATE_NORMAL, bg));
    try testing.expectEqual(@as(usize, pens[sc.FILLPEN]), it.GetStyleAttr(null, own, style.PART_MAIN, style.STATE_PRESSED, bg));
    // The combination named exactly; another combination falls to the
    // single state that wins it, disabled over pressed.
    try testing.expectEqual(@as(usize, 0xFF00_00CC), it.GetStyleAttr(null, own, style.PART_MAIN, style.STATE_CHECKED | style.STATE_DISABLED, bg));
    try testing.expectEqual(@as(usize, 0xFF00_00DD), it.GetStyleAttr(null, own, style.PART_MAIN, style.STATE_PRESSED | style.STATE_DISABLED, bg));
    // A class's own part: its own entry when it has one, its base's when not.
    try testing.expectEqual(@as(usize, 9), it.GetStyleAttr(null, own, style.classPart(style.PART_TRACK, 2), style.STATE_NORMAL, style.STYLE_Radius));
    try testing.expectEqual(@as(usize, 3), it.GetStyleAttr(null, own, style.classPart(style.PART_TRACK, 5), style.STATE_NORMAL, style.STYLE_Radius));

    // A screen's style, under the gadget's own.
    const screen_style = _style.keep(ib, &[_]TagItem{
        .{ .tag = style.STYLE_Part, .data = style.PART_MAIN },
        .{ .tag = style.STYLE_BackgroundRGB, .data = 0xFF00_BB00 },
        .{ .tag = style.STYLE_Radius, .data = 4 },
        .{},
    }).?;
    const dri = sc.DrawInfo{ .pens = pens, .style = screen_style };
    try testing.expectEqual(@as(usize, 0xFF00_00AA), it.GetStyleAttr(&dri, own, style.PART_MAIN, style.STATE_NORMAL, bg));
    try testing.expectEqual(@as(usize, 0xFF00_BB00), it.GetStyleAttr(&dri, null, style.PART_MAIN, style.STATE_NORMAL, bg));
    try testing.expectEqual(@as(usize, 4), it.GetStyleAttr(&dri, own, style.PART_MAIN, style.STATE_NORMAL, style.STYLE_Radius));

    _style.drop(ib, own);
    _style.drop(ib, screen_style);
    try tearDown(ib);
}

test "styles: DrawPart measures without drawing, and a gadget and a screen keep a style of their own" {
    const ib = try setUp();
    defer kexec.deinit();
    const style = intuition.style;
    const sc = intuition.screens;
    const gc = intuition.gadgetclass;
    const it = ib.iface();

    // The default button: two pixels of bevel and two of room at each
    // side, one and one at the top and bottom.
    var inside: graphics.Rect = undefined;
    it.DrawPart(null, null, null, style.PART_MAIN, style.STATE_NORMAL, 0, &.{ .max_x = 100, .max_y = 50 }, &inside);
    try testing.expectEqual(graphics.Rect{ .min_x = 4, .min_y = 2, .max_x = 96, .max_y = 48 }, inside);
    // A box smaller than its border: an empty middle, never a negative one.
    it.DrawPart(null, null, null, style.PART_MAIN, style.STATE_NORMAL, 0, &.{ .max_x = 4, .max_y = 2 }, &inside);
    try testing.expect(inside.isEmpty() and inside.width() == 0 and inside.height() == 0);

    // GA_Style, kept and read back; given back when the gadget goes.
    const g = it.NewObjectTagList(ib.gadget_class, null, &[_]TagItem{
        .{ .tag = gc.GA_Style, .data = @intFromPtr(&[_]TagItem{ .{ .tag = style.STYLE_Radius, .data = 5 }, .{} }) },
        .{},
    }).?;
    var kept: usize = 0;
    try testing.expectEqual(@as(u32, 1), it.GetAttr(gc.GA_Style, g, &kept));
    try testing.expectEqual(@as(usize, 5), it.GetStyleAttr(null, @ptrFromInt(kept), style.PART_MAIN, style.STATE_NORMAL, style.STYLE_Radius));
    it.DisposeObject(g);

    // SA_Style: the screen's DrawInfo carries it, and it goes with the
    // screen.
    const display = try Display.up(ib);
    const s = it.OpenScreenTagList(&[_]TagItem{
        .{ .tag = sc.SA_Style, .data = @intFromPtr(&[_]TagItem{ .{ .tag = style.STYLE_Radius, .data = 6 }, .{} }) },
        .{},
    }).?;
    const dri = it.GetScreenDrawInfo(s);
    try testing.expect(dri.style != null);
    try testing.expectEqual(@as(usize, 6), it.GetStyleAttr(dri, null, style.PART_MAIN, style.STATE_NORMAL, style.STYLE_Radius));
    it.FreeScreenDrawInfo(s, dri);
    try testing.expect(it.CloseScreen(s));
    display.down(ib);
    try tearDown(ib);
}

test "styles: a tool's button is flat at rest and framed under the pointer, what it holds kept in place" {
    const ib = try setUp();
    defer kexec.deinit();
    const style = intuition.style;
    const sc = intuition.screens;
    const it = ib.iface();
    const tool = ic.PART_TOOL;

    try testing.expectEqual(@as(usize, style.BORDER_NONE), it.GetStyleAttr(null, null, tool, style.STATE_NORMAL, style.STYLE_Border));
    try testing.expectEqual(@as(usize, style.BORDER_FLAT), it.GetStyleAttr(null, null, tool, style.STATE_HOVERED, style.STYLE_Border));
    try testing.expectEqual(@as(usize, style.BORDER_FLAT), it.GetStyleAttr(null, null, tool, style.STATE_PRESSED, style.STYLE_Border));
    try testing.expectEqual(@as(usize, style.BORDER_FLAT), it.GetStyleAttr(null, null, tool, style.STATE_CHECKED | style.STATE_HOVERED, style.STYLE_Border));
    try testing.expectEqual(@as(usize, style.BORDER_NONE), it.GetStyleAttr(null, null, tool, style.STATE_DISABLED, style.STYLE_Border));
    // Its grounds and edges are blended from the pens: on the built-in
    // grey, a light grey under the pointer, light blue-greys pressed and
    // on, the text in the text pen.
    const grounds = [_]struct { state: u32, background: u32, edge: u32 }{
        .{ .state = style.STATE_HOVERED, .background = 0xFFCBCDD0, .edge = 0xFF6A6A6A },
        .{ .state = style.STATE_PRESSED, .background = 0xFFA4ACB9, .edge = 0xFF33445E },
        .{ .state = style.STATE_CHECKED | style.STATE_HOVERED, .background = 0xFFB9C1CE, .edge = 0xFF33445E },
    };
    for (grounds) |want| {
        try testing.expectEqual(@as(usize, want.background), it.GetStyleAttr(null, null, tool, want.state, style.STYLE_Background));
        try testing.expectEqual(@as(usize, want.edge), it.GetStyleAttr(null, null, tool, want.state, style.STYLE_BorderPen));
    }
    try testing.expectEqual(
        it.GetStyleAttr(null, null, tool, style.STATE_NORMAL, style.STYLE_TextPen),
        it.GetStyleAttr(null, null, tool, style.STATE_CHECKED, style.STYLE_TextPen),
    );
    // Disabled, its text faded into the ground, as a disabled command
    // picture is.
    try testing.expectEqual(@as(usize, 0xFF606060), it.GetStyleAttr(null, null, tool, style.STATE_DISABLED, style.STYLE_TextPen));
    // On a dark screen the same blends are dark: the ground under the
    // pointer between the background and the shine.
    var dark: [sc.NUMDRIPENS]graphics.Pen = @splat(0xFF000000);
    dark[sc.BACKGROUNDPEN] = 0xFF2A2E35;
    dark[sc.SHINEPEN] = 0xFF4B525D;
    dark[sc.FILLPEN] = 0xFF5B9BF0;
    dark[sc.TEXTPEN] = 0xFFE6E8EB;
    const dark_info = sc.DrawInfo{ .pens = &dark };
    try testing.expectEqual(@as(usize, 0xFF3C4552), it.GetStyleAttr(&dark_info, null, tool, style.STATE_HOVERED, style.STYLE_Background));
    try testing.expectEqual(@as(usize, 0xFF435773), it.GetStyleAttr(&dark_info, null, tool, style.STATE_CHECKED, style.STYLE_Background));
    try testing.expectEqual(@as(usize, 0xFF7C7F85), it.GetStyleAttr(&dark_info, null, tool, style.STATE_DISABLED, style.STYLE_TextPen));

    // The room inside is the same in every state: the border, where there
    // is one, takes what is padding without it.
    const box = graphics.Rect{ .max_x = 100, .max_y = 50 };
    var at_rest: graphics.Rect = undefined;
    it.DrawPart(null, null, null, tool, style.STATE_NORMAL, 0, &box, &at_rest);
    try testing.expectEqual(graphics.Rect{ .min_x = 4, .min_y = 2, .max_x = 96, .max_y = 48 }, at_rest);
    for ([_]u32{ style.STATE_HOVERED, style.STATE_PRESSED, style.STATE_CHECKED, style.STATE_DISABLED }) |state| {
        var inside: graphics.Rect = undefined;
        it.DrawPart(null, null, null, tool, state, 0, &box, &inside);
        try testing.expectEqual(at_rest, inside);
    }
    try tearDown(ib);
}

test "styles: a blend of pens is their mean by weight, and follows the screen's pens" {
    const ib = try setUp();
    defer kexec.deinit();
    const style = intuition.style;
    const sc = intuition.screens;
    const gc = intuition.gadgetclass;
    const it = ib.iface();

    var pens: [sc.NUMDRIPENS]graphics.Pen = @splat(0xFF000000);
    pens[sc.SHINEPEN] = 0xFFFFFFFF;
    pens[sc.FILLPEN] = 0x80204060;
    // Half and half, a channel at a time, alpha too.
    const half = style.blend(&.{ .{ .pen = sc.SHINEPEN }, .{ .pen = sc.FILLPEN } });
    try testing.expect(style.isBlend(half) and !style.isBlend(sc.SHINEPEN));
    try testing.expectEqual(@as(graphics.Pen, 0xC090A0B0), style.blendColour(half, &pens, sc.NUMDRIPENS));
    // Three parts of one to one of the other, rounded.
    const quarter = style.blend(&.{ .{ .pen = sc.SHINEPEN, .weight = 3 }, .{ .pen = sc.TEXTPEN } });
    try testing.expectEqual(@as(graphics.Pen, 0xFFBFBFBF), style.blendColour(quarter, &pens, sc.NUMDRIPENS));
    // A pen of weight 0 counts for nothing, a pen the screen does not
    // have is its first, and a blend of no weight is the first pen.
    pens[0] = 0xFF102030;
    try testing.expectEqual(pens[sc.SHINEPEN], style.blendColour(style.blend(&.{ .{ .pen = sc.FILLPEN, .weight = 0 }, .{ .pen = sc.SHINEPEN } }), &pens, sc.NUMDRIPENS));
    try testing.expectEqual(pens[0], style.blendColour(style.blend(&.{.{ .pen = 30 }}), &pens, sc.NUMDRIPENS));
    try testing.expectEqual(pens[0], style.blendColour(style.blend(&.{}), &pens, sc.NUMDRIPENS));
    // What is kept is cut to three pens, each index and weight to 31.
    var kept: [style.blend_pens]style.BlendPen = undefined;
    const many = style.blend(&.{ .{ .pen = 1, .weight = 40 }, .{ .pen = 2 }, .{ .pen = 99, .weight = 2 }, .{ .pen = 4 } });
    try testing.expectEqual(@as(usize, 3), style.blendPens(many, &kept));
    try testing.expectEqual(style.BlendPen{ .pen = 1, .weight = 31 }, kept[0]);
    try testing.expectEqual(style.BlendPen{ .pen = 31, .weight = 2 }, kept[2]);

    // In a gadget's own style, as a border's colour: read back as the
    // colour of the pens it is drawn with.
    const g = it.NewObjectTagList(ib.gadget_class, null, &[_]TagItem{
        .{ .tag = gc.GA_Style, .data = @intFromPtr(&[_]TagItem{ .{ .tag = style.STYLE_BorderPen, .data = half }, .{} }) },
        .{},
    }).?;
    var own: usize = 0;
    _ = it.GetAttr(gc.GA_Style, g, &own);
    const info = sc.DrawInfo{ .pens = &pens };
    try testing.expectEqual(@as(usize, 0xC090A0B0), it.GetStyleAttr(&info, @ptrFromInt(own), style.PART_MAIN, style.STATE_NORMAL, style.STYLE_BorderPen));
    pens[sc.FILLPEN] = 0xFF000000;
    try testing.expectEqual(@as(usize, 0xFF808080), it.GetStyleAttr(&info, @ptrFromInt(own), style.PART_MAIN, style.STATE_NORMAL, style.STYLE_BorderPen));
    it.DisposeObject(g);
    try tearDown(ib);
}

test "styles: SetStyle gives the system a style under a screen's own, and replaces a screen's" {
    const ib = try setUp();
    defer kexec.deinit();
    const style = intuition.style;
    const sc = intuition.screens;
    const wn = intuition.windows;
    const it = ib.iface();
    const display = try Display.up(ib);

    const plain = it.OpenScreenTagList(&[_]TagItem{.{}}).?;
    const own = it.OpenScreenTagList(&[_]TagItem{
        .{ .tag = sc.SA_Style, .data = @intFromPtr(&[_]TagItem{ .{ .tag = style.STYLE_Radius, .data = 6 }, .{} }) },
        .{},
    }).?;
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_CustomScreen, .data = @intFromPtr(plain) },
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_NEWPREFS },
        .{},
    }).?;
    const plain_dri = it.GetScreenDrawInfo(plain);
    const own_dri = it.GetScreenDrawInfo(own);
    const radius = struct {
        fn of(base: *IntuitionBase, dri: *const sc.DrawInfo) usize {
            return base.iface().GetStyleAttr(dri, null, style.PART_MAIN, style.STATE_NORMAL, style.STYLE_Radius);
        }
    }.of;

    // The system's style reaches the screen without one of its own, and
    // its window hears; the screen with its own keeps it.
    try testing.expect(it.SetStyle(null, &[_]TagItem{ .{ .tag = style.STYLE_Radius, .data = 3 }, .{} }));
    try testing.expectEqual(@as(usize, 3), radius(ib, plain_dri));
    try testing.expectEqual(@as(usize, 6), radius(ib, own_dri));
    var got: [4]intuition.IntuiMessage = undefined;
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_NEWPREFS, got[0].class);

    // A screen's own replaced; then taken away, which leaves the system's.
    try testing.expect(it.SetStyle(own, &[_]TagItem{ .{ .tag = style.STYLE_Radius, .data = 9 }, .{} }));
    try testing.expectEqual(@as(usize, 9), radius(ib, own_dri));
    try testing.expect(it.SetStyle(own, null));
    try testing.expectEqual(@as(usize, 3), radius(ib, own_dri));

    // A gadget's style that stands alone asks neither the screen's nor the
    // system's: the default's square corners, unless it says otherwise.
    const kept_styles = @import("style/_style.zig");
    const bare = kept_styles.keep(ib, &[_]TagItem{ .{ .tag = style.STYLE_Alone, .data = 1 }, .{} }).?;
    const round = kept_styles.keep(ib, &[_]TagItem{ .{ .tag = style.STYLE_Alone, .data = 1 }, .{ .tag = style.STYLE_Radius, .data = 5 }, .{} }).?;
    try testing.expectEqual(@as(usize, 3), it.GetStyleAttr(plain_dri, null, style.PART_MAIN, style.STATE_NORMAL, style.STYLE_Radius));
    try testing.expectEqual(@as(usize, 0), it.GetStyleAttr(plain_dri, bare, style.PART_MAIN, style.STATE_NORMAL, style.STYLE_Radius));
    try testing.expectEqual(@as(usize, 5), it.GetStyleAttr(plain_dri, round, style.PART_MAIN, style.STATE_NORMAL, style.STYLE_Radius));
    kept_styles.drop(ib, bare);
    kept_styles.drop(ib, round);

    // No style at all: the default again, which has square corners.
    try testing.expect(it.SetStyle(null, null));
    try testing.expectEqual(@as(usize, 0), radius(ib, plain_dri));

    it.FreeScreenDrawInfo(plain, plain_dri);
    it.FreeScreenDrawInfo(own, own_dri);
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(own));
    try testing.expect(it.CloseScreen(plain));
    display.down(ib);
    try tearDown(ib);
}

test "styles: a mixed state is the two looks part of the way, colour by channel and number rounded" {
    const ib = try setUp();
    defer kexec.deinit();
    const style = intuition.style;
    const _style = @import("style/_style.zig");
    const it = ib.iface();
    const own = _style.keep(ib, &[_]TagItem{
        .{ .tag = style.STYLE_BackgroundRGB, .data = 0xFF000000 },
        .{ .tag = style.STYLE_Radius, .data = 0 },
        .{ .tag = style.STYLE_State, .data = style.STATE_PRESSED },
        .{ .tag = style.STYLE_BackgroundRGB, .data = 0xFFFFFF00 },
        .{ .tag = style.STYLE_Radius, .data = 10 },
        .{},
    }).?;
    const at = struct {
        fn of(base: *IntuitionBase, kept: *const intuition.Style, amount: u8, attr: utility.Tag) usize {
            return base.iface().GetStyleAttr(null, kept, style.PART_MAIN, style.mixState(style.STATE_NORMAL, style.STATE_PRESSED, amount), attr);
        }
    }.of;
    try testing.expectEqual(@as(usize, 0xFF000000), at(ib, own, 0, style.STYLE_BackgroundRGB));
    try testing.expectEqual(@as(usize, 0xFFFFFF00), at(ib, own, 255, style.STYLE_BackgroundRGB));
    try testing.expectEqual(@as(usize, 0xFF808000), at(ib, own, 128, style.STYLE_BackgroundRGB));
    try testing.expectEqual(@as(usize, 5), at(ib, own, 128, style.STYLE_Radius));
    // A pen in one state and a colour in the other: the pen looked up.
    try testing.expectEqual(it.GetStyleAttr(null, own, style.PART_MAIN, style.STATE_PRESSED, style.STYLE_BackgroundRGB), at(ib, own, 255, style.STYLE_BackgroundRGB));
    _style.drop(ib, own);
    try tearDown(ib);
}

test "styles: without motion.library a gadget whose style takes time changes at once" {
    const ib = try setUp();
    defer kexec.deinit();
    const style = intuition.style;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const button = it.NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Style, .data = @intFromPtr(&[_]TagItem{ .{ .tag = style.STYLE_Transition, .data = 150 }, .{} }) },
        .{},
    }).?;
    const _transition = @import("style/_transition.zig");
    try testing.expectEqual(style.STATE_NORMAL, _transition.state(ib, button, null, style.PART_MAIN, style.STATE_NORMAL));
    try testing.expectEqual(style.STATE_PRESSED, _transition.state(ib, button, null, style.PART_MAIN, style.STATE_PRESSED));
    try testing.expectEqual(style.STATE_PRESSED, _transition.shown(gc.gadget(button), style.STATE_PRESSED));
    // A class of a program's own asks the same through the jump table.
    try testing.expectEqual(style.STATE_NORMAL, it.GadgetStyleState(button, null, style.PART_MAIN, style.STATE_NORMAL));
    it.DisposeObject(button);
    try tearDown(ib);
}

test "styles: a background given as a fill style is copied, answered, and painted under its own border" {
    const ib = try setUp();
    defer kexec.deinit();
    const style = intuition.style;
    const _style = @import("style/_style.zig");
    const gb = ib.graphics_base;
    const it = ib.iface();

    // Black at the top to white at the bottom, a flat red line round it.
    var down = graphics.FillStyle{ .flags = graphics.FILLF_NODITHER };
    const own = _style.keep(ib, &[_]TagItem{
        .{ .tag = style.STYLE_Border, .data = style.BORDER_FLAT },
        .{ .tag = style.STYLE_BorderRGB, .data = 0xFFFF_0000 },
        .{ .tag = style.STYLE_BorderWidth, .data = 1 },
        .{ .tag = style.STYLE_Padding, .data = 0 },
        .{ .tag = style.STYLE_BackgroundFill, .data = @intFromPtr(&down) },
        .{},
    }).?;
    // Changed after it was read: the style's copy is what counts.
    down.stops[0].pen = 0xFF00_FF00;
    const kept: *const graphics.FillStyle = @ptrFromInt(it.GetStyleAttr(null, own, style.PART_MAIN, style.STATE_NORMAL, style.STYLE_BackgroundFill));
    try testing.expectEqual(@as(graphics.Pen, 0xFF00_0000), kept.stops[0].pen);
    try testing.expectEqual(@as(usize, 0xFF00_0000), it.GetStyleAttr(null, own, style.PART_MAIN, style.STATE_NORMAL, style.STYLE_Background));

    const w = 8;
    const h = 10;
    var pixels: [w * h]u32 = @splat(0);
    var surface = sdk.rtg.bitmaps.Surface{ .pixels = @ptrCast(&pixels), .width = w, .height = h, .pitch = w * 4, .size_bytes = w * h * 4, .format = .bgra32 };
    const rp = gb.CreateRastPortTagList(&[_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) }, .{} }).?;
    it.DrawPart(rp, null, own, style.PART_MAIN, style.STATE_NORMAL, 0, &.{ .max_x = w, .max_y = h }, null);

    // The border in its own colour, the inside dark at the top and light
    // at the bottom.
    try testing.expectEqual(@as(u32, 0xFFFF_0000), pixels[0]);
    try testing.expectEqual(@as(u32, 0xFFFF_0000), pixels[(h - 1) * w + 3]);
    const top = pixels[1 * w + 3] & 0xFF;
    const bottom = pixels[(h - 2) * w + 3] & 0xFF;
    try testing.expect(top < 0x40 and bottom > 0xC0);
    // And the RastPort is left without the fill style, as it came.
    var fill: usize = 1;
    gb.GetRPAttrs(rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_FillStyle, .data = @intFromPtr(&fill) }, .{} });
    try testing.expectEqual(@as(usize, 0), fill);

    gb.FreeRastPort(rp);
    _style.drop(ib, own);
    try tearDown(ib);
}

test "styles: a drop box's inner bevel sits a border's thickness inside its outer one" {
    const ib = try setUp();
    defer kexec.deinit();
    const gb = ib.graphics_base;
    const it = ib.iface();

    const w = 30;
    const h = 14;
    const ground: u32 = 0xFF12_3456;
    var pixels: [w * h]u32 = @splat(ground);
    var surface = sdk.rtg.bitmaps.Surface{ .pixels = @ptrCast(&pixels), .width = w, .height = h, .pitch = w * 4, .size_bytes = w * h * 4, .format = .bgra32 };
    const rp = gb.CreateRastPortTagList(&[_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) }, .{} }).?;
    const o = it.NewObjectTagList(ib.frame_class, null, &[_]TagItem{ .{ .tag = ic.IA_FrameType, .data = ic.FRAME_ICONDROPBOX }, .{} }).?;
    var draw = ic.ImpDraw{ .method_id = ic.IM_DRAWFRAME, .rast_port = rp, .dimensions = .{ .width = w, .height = h } };
    _ = it.SendMessage(o, @ptrCast(&draw));
    // Along the middle row from the left: the outer bevel (2), the ground
    // between (2), the inner bevel (2) - the inside is the same pen as the
    // gap, the background.
    const row = 7 * w;
    const shine = pixels[row + 0];
    try testing.expectEqual(shine, pixels[row + 1]);
    const gap = pixels[row + 2];
    try testing.expect(gap != shine);
    try testing.expectEqual(gap, pixels[row + 3]);
    const inner = pixels[row + 4];
    try testing.expect(inner != gap and inner != shine);
    try testing.expectEqual(gap, pixels[row + 6]);
    // Down the middle column: one row each.
    try testing.expectEqual(shine, pixels[0 * w + 15]);
    try testing.expectEqual(gap, pixels[1 * w + 15]);
    try testing.expectEqual(inner, pixels[2 * w + 15]);

    it.DisposeObject(o);
    gb.FreeRastPort(rp);
    try tearDown(ib);
}

test "styles: a rounded bevel is drawn in its shine on the top and its shadow on the bottom" {
    const ib = try setUp();
    defer kexec.deinit();
    const style = intuition.style;
    const _style = @import("style/_style.zig");
    const gb = ib.graphics_base;
    const it = ib.iface();

    const own = _style.keep(ib, &[_]TagItem{
        .{ .tag = style.STYLE_Border, .data = style.BORDER_RAISED },
        .{ .tag = style.STYLE_BorderWidth, .data = 2 },
        .{ .tag = style.STYLE_ShineRGB, .data = 0xFFFF_FFFF },
        .{ .tag = style.STYLE_ShadowRGB, .data = 0xFF00_0000 },
        .{ .tag = style.STYLE_BackgroundRGB, .data = 0xFF80_8080 },
        .{ .tag = style.STYLE_Radius, .data = 5 },
        .{},
    }).?;
    const w = 40;
    const h = 16;
    var pixels: [w * h]u32 = @splat(0);
    var surface = sdk.rtg.bitmaps.Surface{ .pixels = @ptrCast(&pixels), .width = w, .height = h, .pitch = w * 4, .size_bytes = w * h * 4, .format = .bgra32 };
    const rp = gb.CreateRastPortTagList(&[_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) }, .{} }).?;
    it.DrawPart(rp, null, own, style.PART_MAIN, style.STATE_NORMAL, 0, &.{ .max_x = w, .max_y = h }, null);
    try testing.expectEqual(@as(u32, 0xFFFF_FFFF), pixels[0 * w + 20]);
    try testing.expectEqual(@as(u32, 0xFF00_0000), pixels[(h - 1) * w + 20]);
    try testing.expectEqual(@as(u32, 0xFF80_8080), pixels[8 * w + 20]);
    // Turned the other way, recessed: the shadow on top.
    it.DrawPart(rp, null, own, style.PART_MAIN, style.STATE_NORMAL, style.DPF_INVERT, &.{ .max_x = w, .max_y = h }, null);
    try testing.expectEqual(@as(u32, 0xFF00_0000), pixels[0 * w + 20]);
    try testing.expectEqual(@as(u32, 0xFFFF_FFFF), pixels[(h - 1) * w + 20]);

    gb.FreeRastPort(rp);
    _style.drop(ib, own);
    try tearDown(ib);
}

test "styles: a frame is drawn and measured in the style the message hands it" {
    const ib = try setUp();
    defer kexec.deinit();
    const style = intuition.style;
    const _style = @import("style/_style.zig");
    const gb = ib.graphics_base;
    const it = ib.iface();

    // A gadget's own style: a red face, a flat line, room inside.
    const own = _style.keep(ib, &[_]TagItem{
        .{ .tag = style.STYLE_Border, .data = style.BORDER_FLAT },
        .{ .tag = style.STYLE_BorderWidth, .data = 1 },
        .{ .tag = style.STYLE_BackgroundRGB, .data = 0xFFFF_0000 },
        .{ .tag = style.STYLE_PaddingX, .data = 10 },
        .{},
    }).?;
    const frame = it.NewObjectTagList(ib.frame_class, null, &[_]TagItem{ .{ .tag = ic.IA_FrameType, .data = ic.FRAME_BUTTON }, .{} }).?;

    const w = 12;
    const h = 8;
    var pixels: [w * h]u32 = @splat(0);
    var surface = sdk.rtg.bitmaps.Surface{ .pixels = @ptrCast(&pixels), .width = w, .height = h, .pitch = w * 4, .size_bytes = w * h * 4, .format = .bgra32 };
    const rp = gb.CreateRastPortTagList(&[_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) }, .{} }).?;
    var draw = ic.ImpDraw{ .method_id = ic.IM_DRAWFRAME, .rast_port = rp, .dimensions = .{ .width = w, .height = h } };
    _ = it.SendMessage(frame, @ptrCast(&draw));
    try testing.expect(pixels[4 * w + 6] != 0xFFFF_0000);
    draw.style = own;
    _ = it.SendMessage(frame, @ptrCast(&draw));
    try testing.expectEqual(@as(u32, 0xFFFF_0000), pixels[4 * w + 6]);

    // Measured with its padding: twenty wider than the contents and the
    // line, where the screen's style alone gives less.
    const contents = ic.Box{ .width = 30, .height = 10 };
    var plain = ic.Box{};
    var ask = ic.ImpFrameBox{ .contents = &contents, .frame = &plain };
    _ = it.SendMessage(frame, @ptrCast(&ask));
    var padded = ic.Box{};
    ask = .{ .contents = &contents, .frame = &padded, .style = own };
    _ = it.SendMessage(frame, @ptrCast(&ask));
    try testing.expectEqual(@as(i32, 30 + 20 + 2), padded.width);
    try testing.expect(plain.width < padded.width);

    it.DisposeObject(frame);
    gb.FreeRastPort(rp);
    _style.drop(ib, own);
    try tearDown(ib);
}

test "styles: a frame on a RastPort with a wide line is the frame on a plain one, and the width comes back" {
    const ib = try setUp();
    defer kexec.deinit();
    const gb = ib.graphics_base;
    const it = ib.iface();

    const w = 17;
    const h = 11;
    var wide: [w * h]u32 = @splat(0);
    var plain: [w * h]u32 = @splat(0);
    var wide_surface = sdk.rtg.bitmaps.Surface{ .pixels = @ptrCast(&wide), .width = w, .height = h, .pitch = w * 4, .size_bytes = w * h * 4, .format = .rgba32 };
    var plain_surface = wide_surface;
    plain_surface.pixels = @ptrCast(&plain);
    const wide_rp = gb.CreateRastPortTagList(&[_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&wide_surface) },
        .{ .tag = graphics.RPTAG_LineWidth, .data = 5 },
        .{},
    }).?;
    const plain_rp = gb.CreateRastPortTagList(&[_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&plain_surface) }, .{} }).?;

    const o = it.NewObjectTagList(ib.frame_class, null, &[_]TagItem{ .{ .tag = ic.IA_FrameType, .data = ic.FRAME_RIDGE }, .{} }).?;
    var draw = ic.ImpDraw{ .method_id = ic.IM_DRAWFRAME, .rast_port = wide_rp, .dimensions = .{ .width = w, .height = h } };
    _ = it.SendMessage(o, @ptrCast(&draw));
    draw.rast_port = plain_rp;
    _ = it.SendMessage(o, @ptrCast(&draw));
    try testing.expectEqualSlices(u32, &plain, &wide);

    var width: u32 = 0;
    gb.GetRPAttrs(wide_rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_LineWidth, .data = @intFromPtr(&width) }, .{} });
    try testing.expectEqual(@as(u32, 5), width);

    it.DisposeObject(o);
    gb.FreeRastPort(wide_rp);
    gb.FreeRastPort(plain_rp);
    try tearDown(ib);
}

test "styles: a round part is drawn smooth, and the RastPort's own setting comes back" {
    const ib = try setUp();
    defer kexec.deinit();
    const style = intuition.style;
    const _style = @import("style/_style.zig");
    const gb = ib.graphics_base;
    const it = ib.iface();

    const own = _style.keep(ib, &[_]TagItem{
        .{ .tag = style.STYLE_Border, .data = style.BORDER_NONE },
        .{ .tag = style.STYLE_BackgroundRGB, .data = 0xFFFF_FFFF },
        .{ .tag = style.STYLE_Radius, .data = 6 },
        .{},
    }).?;
    const w = 16;
    var pixels: [w * w]u32 = @splat(0xFF00_0000);
    var surface = sdk.rtg.bitmaps.Surface{ .pixels = @ptrCast(&pixels), .width = w, .height = w, .pitch = w * 4, .size_bytes = w * w * 4, .format = .bgra32 };
    const rp = gb.CreateRastPortTagList(&[_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) }, .{} }).?;
    it.DrawPart(rp, null, own, style.PART_MAIN, style.STATE_NORMAL, 0, &.{ .max_x = w, .max_y = w }, null);

    // A corner pixel neither black nor white: the curve is smooth.
    var between = false;
    for (0..6) |i| {
        const g = pixels[i * w + 1] & 0xFF;
        if (g != 0 and g != 0xFF) between = true;
    }
    try testing.expect(between);
    var smooth: u32 = 7;
    gb.GetRPAttrs(rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_Smooth, .data = @intFromPtr(&smooth) }, .{} });
    try testing.expectEqual(@as(u32, 0), smooth);

    gb.FreeRastPort(rp);
    _style.drop(ib, own);
    try tearDown(ib);
}

test "styles: a check box's tick and box follow the style, and the default is the old look" {
    const ib = try setUp();
    defer kexec.deinit();
    const style = intuition.style;
    const sc = intuition.screens;
    const _style = @import("style/_style.zig");
    const d = @import("classes/draw.zig");
    const gb = ib.graphics_base;
    const it = ib.iface();

    const w = 26;
    const h = 11;
    var pixels: [w * h]u32 = @splat(0);
    var surface = sdk.rtg.bitmaps.Surface{ .pixels = @ptrCast(&pixels), .width = w, .height = h, .pitch = w * 4, .size_bytes = w * h * 4, .format = .bgra32 };
    const rp = gb.CreateRastPortTagList(&[_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) }, .{} }).?;

    // A red tick, and a box with a flat line and round corners.
    const themed = _style.keep(ib, &[_]TagItem{
        .{ .tag = style.STYLE_Part, .data = ic.PART_CHECKMARK },
        .{ .tag = style.STYLE_BackgroundRGB, .data = 0xFFFF_0000 },
        .{ .tag = style.STYLE_Part, .data = ic.PART_CHECK },
        .{ .tag = style.STYLE_Border, .data = style.BORDER_FLAT },
        .{ .tag = style.STYLE_BorderWidth, .data = 1 },
        .{ .tag = style.STYLE_Radius, .data = 4 },
        .{},
    }).?;
    var dri = sc.DrawInfo{ .pens = d.pensOf(null), .style = themed };
    const box = it.NewObjectTagList(ib.sys_class, null, &[_]TagItem{
        .{ .tag = ic.SYSIA_Which, .data = ic.CHECKIMAGE },
        .{ .tag = ic.IA_Width, .data = w },
        .{ .tag = ic.IA_Height, .data = h },
        .{ .tag = ic.SYSIA_DrawInfo, .data = @intFromPtr(&dri) },
        .{},
    }).?;
    var draw = ic.ImpDraw{ .method_id = ic.IM_DRAW, .rast_port = rp, .state = ic.IDS_SELECTED, .draw_info = &dri };
    _ = it.SendMessage(box, @ptrCast(&draw));

    var red = false;
    for (pixels) |px| {
        if (px == 0xFFFF_0000) red = true;
    }
    try testing.expect(red);
    // The corner is the window's ground, outside the rounded box, where
    // the old bevel put its shine.
    try testing.expectEqual(d.pensOf(null)[sc.BACKGROUNDPEN], pixels[0]);
    it.DisposeObject(box);

    // The default: the corner is the bevel's shine, as it always was.
    dri.style = null;
    const plain = it.NewObjectTagList(ib.sys_class, null, &[_]TagItem{
        .{ .tag = ic.SYSIA_Which, .data = ic.CHECKIMAGE },
        .{ .tag = ic.IA_Width, .data = w },
        .{ .tag = ic.IA_Height, .data = h },
        .{ .tag = ic.SYSIA_DrawInfo, .data = @intFromPtr(&dri) },
        .{},
    }).?;
    _ = it.SendMessage(plain, @ptrCast(&draw));
    try testing.expectEqual(d.pensOf(null)[sc.SHINEPEN], pixels[0]);
    it.DisposeObject(plain);

    gb.FreeRastPort(rp);
    _style.drop(ib, themed);
    try tearDown(ib);
}

test "frameiclass: a thick frame's edges meet on the diagonal" {
    const ib = try setUp();
    defer kexec.deinit();
    const gb = ib.graphics_base;
    const it = ib.iface();

    // A surface of its own, so every pixel of the frame can be read.
    const side = 12;
    var pixels: [side * side]u32 = undefined;
    @memset(&pixels, 0);
    var surface = sdk.rtg.bitmaps.Surface{
        .pixels = @ptrCast(&pixels),
        .width = side,
        .height = side,
        .pitch = side * 4,
        .size_bytes = side * side * 4,
        .format = .rgba32,
    };
    const rp = gb.CreateRastPortTagList(&[_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{},
    }).?;

    const shine = graphics.penRGB(255, 255, 255);
    const shadow = graphics.penRGB(0, 0, 0);
    // A button frame: two pixels down each side, one along the top and
    // bottom. Drawn with the screen's own shine and shadow so the two can
    // be told apart.
    const o = it.NewObjectTagList(ib.frame_class, null, &[_]TagItem{
        .{ .tag = ic.IA_FrameType, .data = ic.FRAME_BUTTON },
        .{ .tag = ic.IA_EdgesOnly, .data = 1 },
        .{},
    }).?;
    var draw = ic.ImpDraw{
        .method_id = ic.IM_DRAWFRAME,
        .rast_port = rp,
        .dimensions = .{ .width = side, .height = side },
    };
    try testing.expectEqual(@as(usize, 1), it.SendMessage(o, @ptrCast(&draw)));

    const at = struct {
        fn px(p: []const u32, x: usize, y: usize) u32 {
            return p[y * side + x];
        }
    };
    // The two corners each colour owns outright.
    try testing.expectEqual(shine, at.px(&pixels, 0, 0));
    try testing.expectEqual(shadow, at.px(&pixels, side - 1, side - 1));

    // And the two the edges meet at, which a frame drawn without angled
    // joins leaves bare: the light edge reaches the bottom left, the dark
    // one the top right.
    try testing.expectEqual(shine, at.px(&pixels, 0, side - 1));
    try testing.expectEqual(shadow, at.px(&pixels, side - 1, 0));

    // Two pixels thick down each side, one along the top.
    try testing.expectEqual(shine, at.px(&pixels, 1, 5));
    try testing.expectEqual(@as(u32, 0), at.px(&pixels, 2, 5));
    try testing.expectEqual(shadow, at.px(&pixels, side - 2, 5));
    try testing.expectEqual(@as(u32, 0), at.px(&pixels, side - 3, 5));
    try testing.expectEqual(@as(u32, 0), at.px(&pixels, 5, 1));

    it.DisposeObject(o);
    gb.FreeRastPort(rp);
    try tearDown(ib);
}

test "frameiclass: how much bigger than its contents a frame has to be" {
    const ib = try setUp();
    defer kexec.deinit();
    const it = ib.iface();

    // A frame is asked how big it must be to sit around something, and it
    // answers with a box centred on it. How much bigger depends on the kind:
    // the inner frame a ridge has, plus one stroke to get inside it and one
    // for a little air, on each of the two sides.
    const kinds = [_]struct { frame: u32, pad_w: i32, pad_h: i32 }{
        .{ .frame = ic.FRAME_DEFAULT, .pad_w = 4, .pad_h = 4 },
        .{ .frame = ic.FRAME_BUTTON, .pad_w = 8, .pad_h = 4 },
        .{ .frame = ic.FRAME_RIDGE, .pad_w = 12, .pad_h = 6 },
        .{ .frame = ic.FRAME_ICONDROPBOX, .pad_w = 16, .pad_h = 8 },
    };
    for (kinds) |kind| {
        const o = it.NewObjectTagList(ib.frame_class, null, &[_]TagItem{
            .{ .tag = ic.IA_FrameType, .data = kind.frame },
            .{},
        }).?;
        const contents = ic.Box{ .left = 10, .top = 20, .width = 30, .height = 12 };
        var box = ic.Box{};
        var ask = ic.ImpFrameBox{ .contents = &contents, .frame = &box };
        try testing.expectEqual(@as(usize, 1), it.SendMessage(o, @ptrCast(&ask)));
        try testing.expectEqual(30 + kind.pad_w, box.width);
        try testing.expectEqual(12 + kind.pad_h, box.height);
        // Centred on what it holds: the same room on each side.
        try testing.expectEqual(10 - @divTrunc(kind.pad_w, 2), box.left);
        try testing.expectEqual(20 - @divTrunc(kind.pad_h, 2), box.top);

        // Told the size itself, it works out only where the frame goes.
        var given = ic.Box{ .width = 60, .height = 40 };
        var place = ic.ImpFrameBox{ .contents = &contents, .frame = &given, .flags = ic.FRAMEF_SPECIFY };
        try testing.expectEqual(@as(usize, 1), it.SendMessage(o, @ptrCast(&place)));
        try testing.expectEqual(@as(i32, 60), given.width);
        try testing.expectEqual(@as(i32, 10 - 15), given.left);
        it.DisposeObject(o);
    }
    try tearDown(ib);
}

test "frameiclass and sysiclass: a bevel sized by the message, a gadget in the pens" {
    const ib = try setUp();
    defer kexec.deinit();
    const gb = ib.graphics_base;

    var pixels: [12 * 8]u32 = @splat(0xFF112233);
    var surface = sdk.rtg.Surface{
        .pixels = @ptrCast(&pixels),
        .width = 12,
        .height = 8,
        .pitch = 12 * 4,
        .size_bytes = @sizeOf(@TypeOf(pixels)),
        .format = .bgra32,
    };
    const on = [_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) }, .{} };
    const rp = gb.CreateRastPortTagList(&on).?;

    // A button frame, drawn to 12 by 8 whatever its own size: shine along
    // the top and two columns on the left, shadow at the bottom and right,
    // the background pen inside.
    const button = [_]TagItem{ .{ .tag = ic.IA_FrameType, .data = ic.FRAME_BUTTON }, .{} };
    const frame = ib.iface().NewObjectTagList(null, classusr.FRAMEICLASS, &button).?;
    var draw = ic.ImpDraw{ .method_id = ic.IM_DRAWFRAME, .rast_port = rp, .dimensions = .{ .width = 12, .height = 8 } };
    try testing.expectEqual(@as(usize, 1), ib.iface().SendMessage(frame, @ptrCast(&draw)));
    const white: u32 = 0xFFFFFFFF;
    const black: u32 = 0xFF000000;
    const grey: u32 = 0xFFAAAAAA;
    try testing.expectEqual(white, pixels[0 * 12 + 5]);
    try testing.expectEqual(white, pixels[3 * 12 + 0]);
    try testing.expectEqual(white, pixels[3 * 12 + 1]);
    try testing.expectEqual(black, pixels[7 * 12 + 5]);
    try testing.expectEqual(black, pixels[3 * 12 + 11]);
    try testing.expectEqual(black, pixels[3 * 12 + 10]);
    try testing.expectEqual(grey, pixels[3 * 12 + 5]);

    // Recessed, the two swap.
    const sunk = [_]TagItem{ .{ .tag = ic.IA_Recessed, .data = 1 }, .{} };
    _ = ib.iface().SetAttrsTagList(frame, &sunk);
    _ = ib.iface().SendMessage(frame, @ptrCast(&draw));
    try testing.expectEqual(black, pixels[0 * 12 + 5]);
    try testing.expectEqual(white, pixels[7 * 12 + 5]);
    ib.iface().DisposeObject(frame);

    // A close gadget: the fill pen when active, the background pen when
    // not, with its box in the middle.
    const close_tags = [_]TagItem{
        .{ .tag = ic.SYSIA_Which, .data = ic.CLOSEIMAGE },
        .{ .tag = ic.IA_Width, .data = 12 },
        .{ .tag = ic.IA_Height, .data = 8 },
        .{},
    };
    const close = ib.iface().NewObjectTagList(null, classusr.SYSICLASS, &close_tags).?;
    // The design's box, 7,3 to 11,7 on a 20 by 11 grid, scaled to 12 by 8:
    // x 4 to 6, y 2 to 5 - outlined in shadow, shine inside.
    ib.iface().DrawImageState(rp, close, 0, 0, ic.IDS_NORMAL, null);
    try testing.expectEqual(@as(u32, 0xFF6688BB), pixels[1 * 12 + 1]);
    try testing.expectEqual(white, pixels[0 * 12 + 1]);
    try testing.expectEqual(black, pixels[2 * 12 + 4]);
    try testing.expectEqual(white, pixels[3 * 12 + 5]);
    try testing.expectEqual(black, pixels[5 * 12 + 6]);
    // A line of shine down its right side, where the title bar begins.
    try testing.expectEqual(white, pixels[3 * 12 + 11]);
    // Selected: the box in the background pen and the edge pressed.
    ib.iface().DrawImageState(rp, close, 0, 0, ic.IDS_SELECTED, null);
    try testing.expectEqual(grey, pixels[3 * 12 + 5]);
    try testing.expectEqual(black, pixels[0 * 12 + 1]);
    // Inactive: the ground is the background pen.
    ib.iface().DrawImageState(rp, close, 0, 0, ic.IDS_INACTIVENORMAL, null);
    try testing.expectEqual(grey, pixels[1 * 12 + 1]);
    ib.iface().DisposeObject(close);

    gb.FreeRastPort(rp);
    try tearDown(ib);
}

/// A RastPort over a surface of the test's own, so each pixel can be read.
const Canvas = struct {
    const side = 48;
    pixels: [side * side]u32 = [_]u32{0} ** (side * side),
    surface: sdk.rtg.bitmaps.Surface = .{},

    fn up(canvas: *Canvas, ib: *IntuitionBase) *graphics.RastPort {
        canvas.surface = .{
            .pixels = @ptrCast(&canvas.pixels),
            .width = side,
            .height = side,
            .pitch = side * 4,
            .size_bytes = side * side * 4,
            // B, G, R, A in memory: a pixel read as a u32 is the pen.
            .format = .bgra32,
        };
        return ib.graphics_base.CreateRastPortTagList(&[_]TagItem{
            .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&canvas.surface) },
            .{},
        }).?;
    }

    fn px(canvas: *const Canvas, x: usize, y: usize) u32 {
        return canvas.pixels[y * side + x];
    }
};

fn rpAttr(ib: *IntuitionBase, rp: *graphics.RastPort, tag: utility.Tag) usize {
    var value: usize = 0;
    ib.graphics_base.GetRPAttrs(rp, &[_]TagItem{ .{ .tag = tag, .data = @intFromPtr(&value) }, .{} });
    return value;
}

test "PrintIText: each run in what it names and the RastPort's own for the rest, the RastPort left as it was" {
    const ib = try setUp();
    defer kexec.deinit();
    const gb = ib.graphics_base;
    const it = ib.iface();
    var canvas: Canvas = .{};
    const rp = canvas.up(ib);
    const pospaz = gb.OpenFont(&.{ .name = graphics.POSPAZNAME, .y_size = 8 }).?;

    const green = graphics.penRGB(0, 255, 0);
    gb.SetRPAttrs(rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = green }, .{} });

    // A space in JAM2 is its whole cell in the back pen: 8x8 in pospaz 8,
    // with its top left where the run says, whatever the baseline.
    const red = graphics.penRGB(255, 0, 0);
    const blue = graphics.penRGB(0, 0, 255);
    const second = [_]TagItem{
        .{ .tag = intuition.IT_BackPen, .data = blue },
        .{ .tag = intuition.IT_DrawMode, .data = graphics.DRMD_JAM2 },
        .{ .tag = intuition.IT_Left, .data = 20 },
        .{ .tag = intuition.IT_Top, .data = 10 },
        .{ .tag = intuition.IT_Font, .data = @intFromPtr(pospaz) },
        .{ .tag = intuition.IT_Text, .data = @intFromPtr(" ") },
        .{},
    };
    const first = [_]TagItem{
        .{ .tag = intuition.IT_BackPen, .data = red },
        .{ .tag = intuition.IT_DrawMode, .data = graphics.DRMD_JAM2 },
        .{ .tag = intuition.IT_Font, .data = @intFromPtr(pospaz) },
        .{ .tag = intuition.IT_Text, .data = @intFromPtr(" ") },
        .{ .tag = intuition.IT_Next, .data = @intFromPtr(&second) },
        .{},
    };
    it.PrintIText(rp, &first, 4, 2);
    try testing.expectEqual(red, canvas.px(4, 2));
    try testing.expectEqual(red, canvas.px(11, 9));
    try testing.expectEqual(@as(u32, 0), canvas.px(12, 2));
    try testing.expectEqual(@as(u32, 0), canvas.px(4, 10));
    try testing.expectEqual(blue, canvas.px(24, 12));
    try testing.expectEqual(blue, canvas.px(31, 19));
    try testing.expectEqual(@as(u32, 0), canvas.px(32, 12));

    // The caller's pen, mode and font are its own again; the point is where
    // the last run ended.
    try testing.expectEqual(@as(usize, green), rpAttr(ib, rp, graphics.RPTAG_APen));
    try testing.expectEqual(@as(usize, graphics.DRMD_JAM1), rpAttr(ib, rp, graphics.RPTAG_DrMd));
    try testing.expectEqual(@as(usize, 0), rpAttr(ib, rp, graphics.RPTAG_Font));
    var cursor: graphics.Point = .{};
    gb.GetRPAttrs(rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_Cursor, .data = @intFromPtr(&cursor) }, .{} });
    try testing.expectEqual(@as(i32, 4 + 20 + 8), cursor.x);

    // Null draws nothing, and neither does a run with no text; the run
    // after it is still drawn.
    it.PrintIText(rp, null, 0, 0);
    const after_empty = [_]TagItem{
        .{ .tag = intuition.IT_BackPen, .data = blue },
        .{ .tag = intuition.IT_DrawMode, .data = graphics.DRMD_JAM2 },
        .{ .tag = intuition.IT_Font, .data = @intFromPtr(pospaz) },
        .{ .tag = intuition.IT_Left, .data = 8 },
        .{ .tag = intuition.IT_Text, .data = @intFromPtr(" ") },
        .{},
    };
    const empty = [_]TagItem{
        .{ .tag = intuition.IT_BackPen, .data = red },
        .{ .tag = intuition.IT_DrawMode, .data = graphics.DRMD_JAM2 },
        .{ .tag = intuition.IT_Font, .data = @intFromPtr(pospaz) },
        .{ .tag = intuition.IT_Next, .data = @intFromPtr(&after_empty) },
        .{},
    };
    it.PrintIText(rp, &empty, 24, 24);
    try testing.expectEqual(@as(u32, 0), canvas.px(24, 24));
    try testing.expectEqual(blue, canvas.px(32, 24));

    // What a run does not name is the RastPort's: a space in the caller's
    // own back pen and mode. And nothing carries over from the run before:
    // the first run is JAM2 in red, the second names no mode and is drawn
    // in the caller's JAM1, so its space leaves the canvas alone.
    gb.SetRPAttrs(rp, &[_]TagItem{
        .{ .tag = graphics.RPTAG_BPen, .data = green },
        .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM2 },
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(pospaz) },
        .{},
    });
    const own = [_]TagItem{ .{ .tag = intuition.IT_Text, .data = @intFromPtr(" ") }, .{} };
    it.PrintIText(rp, &own, 4, 30);
    try testing.expectEqual(green, canvas.px(4, 30));
    gb.SetRPAttrs(rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 }, .{} });
    const plain = [_]TagItem{
        .{ .tag = intuition.IT_Text, .data = @intFromPtr(" ") },
        .{ .tag = intuition.IT_Left, .data = 16 },
        .{},
    };
    const jammed = [_]TagItem{
        .{ .tag = intuition.IT_BackPen, .data = red },
        .{ .tag = intuition.IT_DrawMode, .data = graphics.DRMD_JAM2 },
        .{ .tag = intuition.IT_Text, .data = @intFromPtr(" ") },
        .{ .tag = intuition.IT_Next, .data = @intFromPtr(&plain) },
        .{},
    };
    it.PrintIText(rp, &jammed, 4, 40);
    try testing.expectEqual(red, canvas.px(4, 40));
    try testing.expectEqual(@as(u32, 0), canvas.px(20, 40));
    gb.SetRPAttrs(rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_Font, .data = 0 }, .{} });

    gb.CloseFont(pospaz);
    gb.FreeRastPort(rp);
    try tearDown(ib);
}

test "IntuiTextLength: one run, in its font and style or the screen's default" {
    const ib = try setUp();
    defer kexec.deinit();
    const it = ib.iface();

    const three = intuition.text.plainRun("abc", null);
    try testing.expectEqual(@as(i32, 3 * 8), it.IntuiTextLength(&three));

    // The runs after it are not added: each is drawn where it says.
    const after = intuition.text.plainRun("defgh", null);
    const linked = [_]TagItem{
        .{ .tag = intuition.IT_Text, .data = @intFromPtr("abc") },
        .{ .tag = intuition.IT_Next, .data = @intFromPtr(&after) },
        .{},
    };
    try testing.expectEqual(@as(i32, 3 * 8), it.IntuiTextLength(&linked));

    // Bold takes a pixel more for every letter.
    const bold = [_]TagItem{
        .{ .tag = intuition.IT_Text, .data = @intFromPtr("abc") },
        .{ .tag = intuition.IT_Style, .data = graphics.FSF_BOLD },
        .{},
    };
    try testing.expectEqual(@as(i32, 3 * 9), it.IntuiTextLength(&bold));

    try testing.expectEqual(@as(i32, 0), it.IntuiTextLength(null));
    const none = [_]TagItem{.{}};
    try testing.expectEqual(@as(i32, 0), it.IntuiTextLength(&none));
    const empty = intuition.text.plainRun("", null);
    try testing.expectEqual(@as(i32, 0), it.IntuiTextLength(&empty));

    try tearDown(ib);
}

test "DrawBorder: a line through the points, every Border of the chain, the RastPort left as it was" {
    const ib = try setUp();
    defer kexec.deinit();
    const gb = ib.graphics_base;
    const it = ib.iface();
    var canvas: Canvas = .{};
    const rp = canvas.up(ib);
    gb.Move(rp, 1, 1);

    const red = graphics.penRGB(255, 0, 0);
    const blue = graphics.penRGB(0, 0, 255);
    // A 10x6 box, and a rule of one stretch chained after it.
    const corners = [_]i32{ 0, 0, 9, 0, 9, 5, 0, 5, 0, 0 };
    const rule = [_]i32{ 0, 0, 7, 0 };
    const under = intuition.Border{ .left = 0, .top = 10, .front_pen = blue, .count = rule.len / 2, .xy = &rule };
    const box = intuition.Border{ .left = 2, .front_pen = red, .count = corners.len / 2, .xy = &corners, .next = &under };
    it.DrawBorder(rp, &box, 10, 20);

    try testing.expectEqual(red, canvas.px(12, 20)); // top left corner
    try testing.expectEqual(red, canvas.px(21, 25)); // bottom right
    try testing.expectEqual(red, canvas.px(16, 25)); // along the bottom
    try testing.expectEqual(@as(u32, 0), canvas.px(16, 22)); // inside
    try testing.expectEqual(@as(u32, 0), canvas.px(22, 20)); // past the right
    try testing.expectEqual(blue, canvas.px(10, 30));
    try testing.expectEqual(blue, canvas.px(17, 30));
    try testing.expectEqual(@as(u32, 0), canvas.px(18, 30));

    var cursor: graphics.Point = .{};
    gb.GetRPAttrs(rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_Cursor, .data = @intFromPtr(&cursor) }, .{} });
    try testing.expectEqual(@as(i32, 1), cursor.x);
    try testing.expectEqual(@as(i32, 1), cursor.y);

    // One point is no line, and null is nothing.
    const dot = intuition.Border{ .front_pen = red, .count = 1, .xy = &rule };
    it.DrawBorder(rp, &dot, 40, 40);
    it.DrawBorder(rp, null, 0, 0);
    try testing.expectEqual(@as(u32, 0), canvas.px(40, 40));

    gb.FreeRastPort(rp);
    try tearDown(ib);
}

test "LockIBase: the screens held, nesting, and let go as often as taken" {
    const ib = try setUp();
    defer kexec.deinit();
    const it = ib.iface();
    const me = ib.sys_base.FindTask(null);

    try testing.expectEqual(@as(u32, 0), it.LockIBase(0));
    try testing.expectEqual(me, ib.screen_lock.owner);
    // A call that takes the same semaphore goes through while it is held.
    const again = it.LockIBase(0);
    try testing.expectEqual(@as(u16, 2), ib.screen_lock.nestCount());
    it.UnlockIBase(again);
    it.UnlockIBase(0);
    try testing.expectEqual(@as(?*exec.Task, null), ib.screen_lock.owner);
    try testing.expectEqual(@as(u16, 0), ib.screen_lock.nestCount());

    try tearDown(ib);
}

test "ZipWindow: to the box it was given and back" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const it = ib.iface();
    const display = try Display.up(ib);

    // The test display is 64 by 40.
    const zoom = wn.WindowBox{ .left = 0, .top = 0, .width = 60, .height = 36 };
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 4 },
        .{ .tag = wn.WA_Top, .data = 6 },
        .{ .tag = wn.WA_Width, .data = 30 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{ .tag = wn.WA_Zoom, .data = @intFromPtr(&zoom) },
        .{},
    }).?;
    it.ZipWindow(w);
    try testing.expectEqual(@as(usize, 0), windowAttr(ib, w, wn.WA_Left));
    try testing.expectEqual(@as(usize, 60), windowAttr(ib, w, wn.WA_Width));
    try testing.expectEqual(@as(usize, 36), windowAttr(ib, w, wn.WA_Height));
    it.ZipWindow(w);
    try testing.expectEqual(@as(usize, 4), windowAttr(ib, w, wn.WA_Left));
    try testing.expectEqual(@as(usize, 6), windowAttr(ib, w, wn.WA_Top));
    try testing.expectEqual(@as(usize, 30), windowAttr(ib, w, wn.WA_Width));
    try testing.expectEqual(@as(usize, 20), windowAttr(ib, w, wn.WA_Height));

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "SetWindowTitles: each title set, left or cleared; the screen bar follows the active window" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const sc = intuition.screens;
    const it = ib.iface();
    const display = try Display.up(ib);

    const a_bar: [*:0]const u8 = "A's bar";
    const b_bar: [*:0]const u8 = "B's bar";
    const renamed: [*:0]const u8 = "Renamed";
    // The screen's own title, before any window has shown another.
    const screen = it.LockPubScreen(null).?;
    const own = screenAttr(ib, screen, sc.SA_Title);
    try testing.expect(own != 0);
    const a = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 30 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{ .tag = wn.WA_Title, .data = @intFromPtr("A") },
        .{ .tag = wn.WA_ScreenTitle, .data = @intFromPtr(a_bar) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    try testing.expectEqual(@intFromPtr(a_bar), screenAttr(ib, screen, sc.SA_Title));

    // The window's title changes and the screen's stays.
    it.SetWindowTitles(a, renamed, wn.TITLE_UNCHANGED);
    try testing.expectEqual(@intFromPtr(renamed), windowAttr(ib, a, wn.WA_Title));
    try testing.expectEqual(@intFromPtr(a_bar), screenAttr(ib, screen, sc.SA_Title));
    // The active window's screen title shows at once.
    it.SetWindowTitles(a, wn.TITLE_UNCHANGED, b_bar);
    try testing.expectEqual(@intFromPtr(renamed), windowAttr(ib, a, wn.WA_Title));
    try testing.expectEqual(@intFromPtr(b_bar), screenAttr(ib, screen, sc.SA_Title));

    // A window that asks for none shows the screen's own, and when the
    // active window closes, the screen says its own title again.
    const b = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 32 },
        .{ .tag = wn.WA_Width, .data = 30 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    try testing.expectEqual(own, screenAttr(ib, screen, sc.SA_Title));
    it.ActivateWindow(a);
    try testing.expectEqual(@intFromPtr(b_bar), screenAttr(ib, screen, sc.SA_Title));
    it.CloseWindow(a);
    try testing.expectEqual(own, screenAttr(ib, screen, sc.SA_Title));

    // Null clears a title.
    it.SetWindowTitles(b, null, wn.TITLE_UNCHANGED);
    try testing.expectEqual(@as(usize, 0), windowAttr(ib, b, wn.WA_Title));

    it.CloseWindow(b);
    it.UnlockPubScreen(null, screen);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "WindowLimits: 0 leaves a limit, one that does not fit is refused, a negative maximum is the screen" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const sc = intuition.screens;
    const it = ib.iface();
    const display = try Display.up(ib);

    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{},
    }).?;
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));

    const min_height = windowAttr(ib, w, wn.WA_MinHeight);
    try testing.expect(it.WindowLimits(w, 20, 0, 0, 0));
    try testing.expectEqual(@as(usize, 20), windowAttr(ib, w, wn.WA_MinWidth));
    try testing.expectEqual(min_height, windowAttr(ib, w, wn.WA_MinHeight));

    // Larger than it is: refused, and the height asked for alongside taken.
    try testing.expect(!it.WindowLimits(w, 50, 20, 0, 0));
    try testing.expectEqual(@as(usize, 20), windowAttr(ib, w, wn.WA_MinWidth));
    try testing.expectEqual(@as(usize, 20), windowAttr(ib, w, wn.WA_MinHeight));

    try testing.expect(it.WindowLimits(w, 0, 0, -1, -1));
    try testing.expectEqual(screenAttr(ib, screen, sc.SA_Width), windowAttr(ib, w, wn.WA_MaxWidth));
    try testing.expectEqual(screenAttr(ib, screen, sc.SA_Height), windowAttr(ib, w, wn.WA_MaxHeight));
    try testing.expect(!it.WindowLimits(w, 0, 0, 30, 0));

    // Sizing afterwards keeps to them.
    it.SizeWindow(w, -40, -30);
    try testing.expectEqual(@as(usize, 20), windowAttr(ib, w, wn.WA_Width));
    try testing.expectEqual(@as(usize, 20), windowAttr(ib, w, wn.WA_Height));

    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "OffGadget and OnGadget: a press is swallowed while it is off, and reaches it again" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const display = try Display.up(ib);
    const told_class = toldClass(ib);

    const g = it.NewObjectTagList(told_class, null, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 10 },
        .{ .tag = gc.GA_Top, .data = 10 },
        .{ .tag = gc.GA_Width, .data = 20 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{},
    }).?;
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(g) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;

    it.OffGadget(g, w, null);
    try testing.expectEqual(@as(usize, 1), getAttr(ib, g, gc.GA_Disabled));
    click(ib, 15, 15);
    try testing.expectEqual(@as(u32, 0), intuition.instData(Told, told_class, g).active);

    it.OnGadget(g, w, null);
    try testing.expectEqual(@as(usize, 0), getAttr(ib, g, gc.GA_Disabled));
    click(ib, 15, 15);
    try testing.expectEqual(@as(u32, 1), intuition.instData(Told, told_class, g).active);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(g);
    try testing.expect(it.FreeClass(told_class));
    display.down(ib);
    try tearDown(ib);
}

test "a disabled button is ghosted: one pixel in four in the block pen, and back when it is on" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const display = try Display.up(ib);

    const button = it.NewObjectTagList(null, classusr.BUTTONGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 8 },
        .{ .tag = gc.GA_Top, .data = 8 },
        .{ .tag = gc.GA_Width, .data = 40 },
        .{ .tag = gc.GA_Height, .data = 20 },
        .{},
    }).?;
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(button) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;

    // The pattern is anchored to the display: on an even row the second
    // pixel of every four, on an odd row the fourth.
    const on_even = display.pixel(21, 16);
    const beside_even = display.pixel(22, 16);
    const on_odd = display.pixel(23, 17);
    const beside_odd = display.pixel(21, 17);
    it.OffGadget(button, w, null);
    try testing.expect(display.pixel(21, 16) != on_even);
    try testing.expect(display.pixel(23, 17) != on_odd);
    try testing.expectEqual(display.pixel(21, 16), display.pixel(23, 17));
    try testing.expectEqual(beside_even, display.pixel(22, 16));
    try testing.expectEqual(beside_odd, display.pixel(21, 17));

    it.OnGadget(button, w, null);
    try testing.expectEqual(on_even, display.pixel(21, 16));
    try testing.expectEqual(on_odd, display.pixel(23, 17));

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(button);
    display.down(ib);
    try tearDown(ib);
}

test "an easy requester: its buttons numbered and spread, answered by a button and by the caller's own class" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const requesters = intuition.requesters;
    const it = ib.iface();
    // What the fake board's memory holds, with room to spare for where
    // the board's rows start, so the words are short.
    const display = try Display.sized(ib, 128, 60, .rgb565);

    const ask = intuition.EasyStruct{
        .title = "Ask",
        .text_format = "%s",
        .gadget_format = "Y|N",
    };
    const stream = sdk.exec.fmtStream(.{@as([*:0]const u8, "a")});
    const req = it.BuildEasyRequestArgs(null, &ask, wn.IDCMP_MOUSEBUTTONS, &stream).?;
    const w: *_window.Window = @ptrCast(@alignCast(req));
    const request: *@import("request/_request.zig").Request = @ptrCast(@alignCast(w.request.?));

    try testing.expectEqualStrings("a", std.mem.span(lineText(ib, request, 0)));
    try testing.expectEqual(@as(u32, 2), request.button_count);
    const yes = request.buttons[0].?;
    const no = request.buttons[1].?;
    try testing.expectEqual(@as(usize, 1), getAttr(ib, yes, gc.GA_ID));
    try testing.expectEqual(@as(usize, 0), getAttr(ib, no, gc.GA_ID));
    try testing.expectEqual(@intFromPtr(ask.title.?), windowAttr(ib, req, wn.WA_Title));

    // Spread to the frame: the first at the left margin, the last ending at
    // the right one.
    const inner = windowAttr(ib, req, wn.WA_InnerWidth);
    const left_edge = windowAttr(ib, req, wn.WA_BorderLeft);
    try testing.expectEqual(left_edge + 4, getAttr(ib, yes, gc.GA_Left));
    try testing.expectEqual(left_edge + inner - 4, getAttr(ib, no, gc.GA_Left) + getAttr(ib, no, gc.GA_Width));

    // Nothing waiting: not answered.
    try testing.expectEqual(requesters.SYSREQ_PENDING, it.SysReqHandler(req, null, false));

    // Y, pressed and let go.
    const at_x = windowAttr(ib, req, wn.WA_Left) + getAttr(ib, yes, gc.GA_Left) + 4;
    const at_y = windowAttr(ib, req, wn.WA_Top) + getAttr(ib, yes, gc.GA_Top) + 4;
    click(ib, @intCast(at_x), @intCast(at_y));
    try testing.expectEqual(@as(i32, 1), it.SysReqHandler(req, null, false));

    // A click on the message is the caller's own class.
    var class: u32 = 0;
    const body_x = windowAttr(ib, req, wn.WA_Left) + left_edge + 8;
    const body_y = windowAttr(ib, req, wn.WA_Top) + windowAttr(ib, req, wn.WA_BorderTop) + 8;
    click(ib, @intCast(body_x), @intCast(body_y));
    try testing.expectEqual(requesters.SYSREQ_IDCMP, it.SysReqHandler(req, &class, false));
    try testing.expectEqual(wn.IDCMP_MOUSEBUTTONS, class);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, req, wn.WA_Screen));
    it.FreeSysRequest(req);
    // A failed one answers 0, and freeing it does nothing.
    try testing.expectEqual(@as(i32, 0), it.SysReqHandler(null, null, false));
    it.FreeSysRequest(null);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "an easy requester: formatted and then split into lines, a single button centred and answering 0" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    // Taller than wide, within the fake board's memory: two lines fit.
    const display = try Display.sized(ib, 96, 85, .rgb565);

    const ask = intuition.EasyStruct{
        .title = "A",
        .text_format = "%s\nb",
        .gadget_format = "OK",
    };
    const stream = sdk.exec.fmtStream(.{@as([*:0]const u8, "a")});
    const req = it.BuildEasyRequestArgs(null, &ask, 0, &stream).?;
    const w: *_window.Window = @ptrCast(@alignCast(req));
    const request: *@import("request/_request.zig").Request = @ptrCast(@alignCast(w.request.?));

    try testing.expectEqual(@as(u32, 2), request.line_count);
    try testing.expectEqualStrings("a", std.mem.span(lineText(ib, request, 0)));
    try testing.expectEqualStrings("b", std.mem.span(lineText(ib, request, 1)));
    try testing.expectEqual(@as(?[*]const TagItem, &request.lines[1]), @import("render/_render.zig").runOf(ib.utility_base, &request.lines[0]).next);
    try testing.expectEqual(@as(u32, 1), request.button_count);
    const ok = request.buttons[0].?;
    try testing.expectEqual(@as(usize, 0), getAttr(ib, ok, gc.GA_ID));

    // Centred on the frame, which is the interior less a margin each side.
    const inner = windowAttr(ib, req, wn.WA_InnerWidth);
    const left_edge = windowAttr(ib, req, wn.WA_BorderLeft);
    const width = getAttr(ib, ok, gc.GA_Width);
    try testing.expectEqual(left_edge + 4 + (inner - 8 - width) / 2, getAttr(ib, ok, gc.GA_Left));

    const at_x = windowAttr(ib, req, wn.WA_Left) + getAttr(ib, ok, gc.GA_Left) + 4;
    const at_y = windowAttr(ib, req, wn.WA_Top) + getAttr(ib, ok, gc.GA_Top) + 4;
    click(ib, @intCast(at_x), @intCast(at_y));
    try testing.expectEqual(@as(i32, 0), it.SysReqHandler(req, null, false));

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, req, wn.WA_Screen));
    it.FreeSysRequest(req);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "fillrectclass: a pattern in two pens or one, a solid box without, and the frame's size" {
    const ib = try setUp();
    defer kexec.deinit();
    const gb = ib.graphics_base;
    const it = ib.iface();
    var canvas: Canvas = .{};
    const rp = canvas.up(ib);

    const red = graphics.penRGB(255, 0, 0);
    const blue = graphics.penRGB(0, 0, 255);
    // Two rows: the first four pixels, then the next four.
    const tile = [_]u8{ 0xF0, 0x00, 0x0F, 0x00 };
    const two_pens = it.NewObjectTagList(null, classusr.FILLRECTCLASS, &[_]TagItem{
        .{ .tag = ic.IA_Width, .data = 16 },
        .{ .tag = ic.IA_Height, .data = 4 },
        .{ .tag = ic.IA_FGPen, .data = red },
        .{ .tag = ic.IA_BGPen, .data = blue },
        .{ .tag = ic.IA_APattern, .data = @intFromPtr(&tile) },
        .{ .tag = ic.IA_APatSize, .data = 1 },
        .{ .tag = ic.IA_Mode, .data = graphics.DRMD_JAM2 },
        .{},
    }).?;
    it.DrawImage(rp, two_pens, 0, 0);
    try testing.expectEqual(red, canvas.px(0, 0));
    try testing.expectEqual(red, canvas.px(3, 0));
    try testing.expectEqual(blue, canvas.px(4, 0));
    try testing.expectEqual(blue, canvas.px(0, 1));
    try testing.expectEqual(red, canvas.px(4, 1));
    try testing.expectEqual(red, canvas.px(7, 1));
    // The tile repeats down the box.
    try testing.expectEqual(red, canvas.px(0, 2));
    try testing.expectEqual(red, canvas.px(4, 3));
    try testing.expectEqual(@as(u32, 0), canvas.px(0, 4));

    // JAM1 leaves a clear bit's pixel as it was; the mode is settable, and
    // setting anything says it shows.
    try testing.expectEqual(@as(u32, 1), it.SetAttrsTagList(two_pens, &[_]TagItem{ .{ .tag = ic.IA_Mode, .data = graphics.DRMD_JAM1 }, .{} }));
    it.DrawImage(rp, two_pens, 0, 10);
    try testing.expectEqual(red, canvas.px(0, 10));
    try testing.expectEqual(@as(u32, 0), canvas.px(4, 10));

    // No pattern: one colour, and IM_DRAWFRAME fills the size it is given.
    const solid = it.NewObjectTagList(null, classusr.FILLRECTCLASS, &[_]TagItem{
        .{ .tag = ic.IA_Width, .data = 4 },
        .{ .tag = ic.IA_Height, .data = 4 },
        .{ .tag = ic.IA_FGPen, .data = blue },
        .{},
    }).?;
    var frame = ic.ImpDraw{
        .method_id = ic.IM_DRAWFRAME,
        .rast_port = rp,
        .offset = .{ .x = 20, .y = 20 },
        .dimensions = .{ .width = 10, .height = 2 },
    };
    try testing.expectEqual(@as(usize, 1), it.SendMessage(solid, @ptrCast(&frame)));
    try testing.expectEqual(blue, canvas.px(20, 20));
    try testing.expectEqual(blue, canvas.px(29, 21));
    try testing.expectEqual(@as(u32, 0), canvas.px(30, 20));
    try testing.expectEqual(@as(u32, 0), canvas.px(20, 22));

    it.DisposeObject(solid);
    it.DisposeObject(two_pens);
    gb.FreeRastPort(rp);
    try tearDown(ib);
}

test "frameiclass: a frame's own attributes set, and the answer says it shows" {
    const ib = try setUp();
    defer kexec.deinit();
    const it = ib.iface();
    const frame = it.NewObjectTagList(null, classusr.FRAMEICLASS, &[_]TagItem{.{}}).?;
    const data = intuition.instData(@import("classes/frameiclass.zig").Data, ib.frame_class.?, frame);
    try testing.expectEqual(@as(u32, 0), data.flags);
    try testing.expectEqual(@as(usize, 1), it.SetAttrsTagList(frame, &[_]TagItem{
        .{ .tag = ic.IA_Recessed, .data = 1 },
        .{ .tag = ic.IA_FrameType, .data = ic.FRAME_RIDGE },
        .{},
    }));
    try testing.expect(data.flags != 0);
    try testing.expectEqual(ic.FRAME_RIDGE, data.frame_type);
    it.DisposeObject(frame);
    try tearDown(ib);
}

test "the classes against their sources: a string gadget's size and name, a framed button, a group, a system image" {
    const ib = try setUp();
    defer kexec.deinit();
    const gc = intuition.gadgetclass;
    const it = ib.iface();

    // A string gadget keeps the size its buffer was made for, and names
    // itself to its target.
    const recorder_class = recorderClass(ib);
    const recorder = it.NewObjectTagList(recorder_class, null, &[_]TagItem{.{}}).?;
    const map = [_]TagItem{ .{ .tag = gc.GA_ID, .data = REC_Value }, .{} };
    const field = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_ID, .data = 7 },
        .{ .tag = gc.STRINGA_MaxChars, .data = 8 },
        .{ .tag = intuition.icclass.ICA_TARGET, .data = @intFromPtr(recorder) },
        .{ .tag = intuition.icclass.ICA_MAP, .data = @intFromPtr(&map) },
        .{},
    }).?;
    _ = it.SetAttrsTagList(field, &[_]TagItem{ .{ .tag = gc.STRINGA_MaxChars, .data = 100 }, .{} });
    try testing.expectEqual(@as(usize, 8), getAttr(ib, field, gc.STRINGA_MaxChars));
    // Made active, then ended by a press outside it, which tells the target.
    var code: i32 = 0;
    var active = gc.GpInput{ .method_id = gc.GM_GOACTIVE, .gadget_info = null, .event = null, .termination = &code, .mouse = .{} };
    _ = it.SendMessage(field, @ptrCast(&active));
    const press = sdk.devices.inputevent.InputEvent{
        .class = sdk.devices.inputevent.IECLASS_NEWPOINTERPOS,
        .code = sdk.devices.inputevent.IECODE_LBUTTON,
    };
    var outside = gc.GpInput{ .method_id = gc.GM_HANDLEINPUT, .gadget_info = null, .event = &press, .termination = &code, .mouse = .{ .x = -1, .y = -1 } };
    try testing.expectEqual(gc.GMR_REUSE, it.SendMessage(field, @ptrCast(&outside)));
    try testing.expectEqual(@as(usize, 7), intuition.instData(Recorder, recorder_class, recorder).last);

    // A framed button without a size is its frame round its label: the
    // default font's eight pixels a letter, and the button frame's room.
    const framed = it.NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Text, .data = @intFromPtr("OK") },
        .{},
    }).?;
    try testing.expectEqual(@as(usize, 2 * 8 + 8), getAttr(ib, framed, gc.GA_Width));
    try testing.expectEqual(@as(usize, 8 + 4), getAttr(ib, framed, gc.GA_Height));
    // With an image it is the frame round the image, not the image itself.
    const picture = it.NewObjectTagList(null, classusr.FILLRECTCLASS, &[_]TagItem{
        .{ .tag = intuition.imageclass.IA_Width, .data = 10 },
        .{ .tag = intuition.imageclass.IA_Height, .data = 6 },
        .{},
    }).?;
    const pictured = it.NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Image, .data = @intFromPtr(picture) },
        .{},
    }).?;
    try testing.expectEqual(@as(usize, 10 + 8), getAttr(ib, pictured, gc.GA_Width));
    try testing.expectEqual(@as(usize, 6 + 4), getAttr(ib, pictured, gc.GA_Height));

    // A group starts with no size at all.
    const group = it.NewObjectTagList(null, classusr.GROUPGCLASS, &[_]TagItem{.{}}).?;
    try testing.expectEqual(@as(usize, 0), getAttr(ib, group, gc.GA_Width));
    try testing.expectEqual(@as(usize, 0), getAttr(ib, group, gc.GA_Height));

    // A system image that does not say which is not made.
    try testing.expect(it.NewObjectTagList(null, classusr.SYSICLASS, &[_]TagItem{.{}}) == null);

    it.DisposeObject(group);
    it.DisposeObject(pictured);
    it.DisposeObject(picture);
    it.DisposeObject(framed);
    it.DisposeObject(field);
    it.DisposeObject(recorder);
    try testing.expect(it.FreeClass(recorder_class));
    try tearDown(ib);
}

test "input: the menu button is the window's with WA_RMBTrap, let go always; the middle one is told" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.up(ib);

    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_MOUSEBUTTONS },
        .{},
    }).?;
    var got: [4]intuition.IntuiMessage = undefined;

    // Without WA_RMBTrap the press and the let-go are the menus', and the
    // window hears nothing of either.
    pointerEvent(ib, ie.IECODE_RBUTTON, 10, 10);
    pointerEvent(ib, ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, 10, 10);
    try testing.expectEqual(@as(usize, 0), drainMessages(ib, w, &got));

    // With it, both.
    const wnd: *_window.Window = @ptrCast(@alignCast(w));
    wnd.flags |= _window.WF_RMBTRAP;
    pointerEvent(ib, ie.IECODE_RBUTTON, 10, 10);
    pointerEvent(ib, ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, 10, 10);
    try testing.expectEqual(@as(usize, 2), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.MENUDOWN, got[0].code);
    try testing.expectEqual(wn.MENUUP, got[1].code);

    // The middle button goes through as it is, wherever the pointer is.
    pointerEvent(ib, ie.IECODE_MBUTTON, 200, 200);
    pointerEvent(ib, ie.IECODE_MBUTTON | ie.IECODE_UP_PREFIX, 200, 200);
    try testing.expectEqual(@as(usize, 2), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.MIDDLEDOWN, got[0].code);
    try testing.expectEqual(wn.MIDDLEUP, got[1].code);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

/// A gadget that ends a press on the release of the button that made it,
/// and says which in its termination: what a class that takes the menu
/// button (`GA_MenuButton`) does.
const BothButtons = extern struct { pressed_by: u32 };

fn bothButtonsDispatch(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const ie = sdk.devices.inputevent;
    const gc = intuition.gadgetclass;
    const cl: *Class = @ptrCast(hook);
    const ib: *IntuitionBase = @ptrFromInt(cl.user_data);
    const msg: *Msg = @ptrCast(@alignCast(message.?));
    const o: ?*Object = @ptrCast(object);
    switch (msg.method_id) {
        gc.GM_GOACTIVE => {
            const in: *gc.GpInput = @ptrCast(@alignCast(msg));
            const e = in.event orelse return gc.GMR_NOREUSE;
            intuition.instData(BothButtons, cl, o.?).pressed_by = e.code;
            return gc.GMR_MEACTIVE;
        },
        gc.GM_HANDLEINPUT => {
            const in: *gc.GpInput = @ptrCast(@alignCast(msg));
            const e = in.event orelse return gc.GMR_MEACTIVE;
            const pressed_by = intuition.instData(BothButtons, cl, o.?).pressed_by;
            if (e.class != ie.IECLASS_NEWPOINTERPOS or e.code != pressed_by | ie.IECODE_UP_PREFIX) return gc.GMR_MEACTIVE;
            in.termination.* = @intCast(pressed_by);
            return gc.GMR_NOREUSE | gc.GMR_VERIFY;
        },
        gc.GM_RENDER => return 0,
        else => return ib.iface().SendSuperMessage(cl, o, msg),
    }
}

test "input: a gadget made with GA_MenuButton is pressed by the menu button over it, the menus elsewhere" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.up(ib);

    const cl = it.MakeClass(null, classusr.GADGETCLASS, null, @sizeOf(BothButtons)).?;
    cl.dispatcher.entry = &bothButtonsDispatch;
    cl.user_data = @intFromPtr(ib);
    const both = it.NewObjectTagList(cl, null, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 4 },
        .{ .tag = gc.GA_Top, .data = 4 },
        .{ .tag = gc.GA_Width, .data = 20 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.GA_ID, .data = 5 },
        .{ .tag = gc.GA_Immediate, .data = 1 },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{ .tag = gc.GA_MenuButton, .data = 1 },
        .{},
    }).?;
    try testing.expectEqual(@as(usize, 1), getAttr(ib, both, gc.GA_MenuButton));
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 28 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(both) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_RMBTrap, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_GADGETDOWN | wn.IDCMP_GADGETUP | wn.IDCMP_MOUSEBUTTONS },
        .{},
    }).?;
    var got: [4]intuition.IntuiMessage = undefined;
    const menu_press = ie.InputEvent{ .class = ie.IECLASS_NEWPOINTERPOS, .code = ie.IECODE_RBUTTON, .qualifier = ie.IEQUALIFIER_RBUTTON, .x = 8, .y = 12 + 8 };

    // The menu button over it: pressed, GADGETDOWN saying so in its
    // qualifier, and done on that button's release - the select button's
    // meanwhile changes nothing.
    _input.handle(ib, &menu_press);
    pointerEvent(ib, ie.IECODE_LBUTTON, 9, 12 + 8);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 9, 12 + 8);
    pointerEvent(ib, ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, 10, 12 + 8);
    try testing.expectEqual(@as(usize, 2), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_GADGETDOWN, got[0].class);
    try testing.expect(got[0].qualifier & ie.IEQUALIFIER_RBUTTON != 0);
    try testing.expectEqual(wn.IDCMP_GADGETUP, got[1].class);
    try testing.expectEqual(ie.IECODE_RBUTTON, got[1].code);

    // The select button presses it as ever.
    click(ib, 8, 12 + 8);
    try testing.expectEqual(@as(usize, 2), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_GADGETDOWN, got[0].class);
    try testing.expectEqual(ie.IECODE_LBUTTON, got[1].code);

    // Beside it, the menu button is the window's (WA_RMBTrap).
    pointerEvent(ib, ie.IECODE_RBUTTON, 40, 12 + 20);
    pointerEvent(ib, ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, 40, 12 + 20);
    try testing.expectEqual(@as(usize, 2), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.MENUDOWN, got[0].code);

    // Without GA_MenuButton, over it too.
    _ = it.SetGadgetAttrsTagList(both, @ptrCast(@alignCast(w)), &[_]TagItem{ .{ .tag = gc.GA_MenuButton, .data = 0 }, .{} });
    _input.handle(ib, &menu_press);
    pointerEvent(ib, ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, 8, 12 + 8);
    try testing.expectEqual(@as(usize, 2), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_MOUSEBUTTONS, got[0].class);
    try testing.expectEqual(wn.MENUDOWN, got[0].code);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    it.DisposeObject(both);
    try testing.expect(it.FreeClass(cl));
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

// --- menus --------------------------------------------------------------------------

/// A strip for the menu tests, on a 96 by 64 display with an 11-pixel bar:
///
/// - "Project" at 0, 30 wide, its panel's items from (5, 11): Open (0, 0),
///   Save (0, 10) with the shortcut S, More (0, 20) with two subitems A
///   (30, 0) and B (30, 10), B with the shortcut B. Each item is 40 by 10.
/// - "Opts" at 30, 30 wide, its items from (35, 11): One (0, 0), toggling,
///   and Two (0, 10), each checkable and each ruling the other out.
const TestMenus = struct {
    texts: [7][2]TagItem,
    items: [7]intuition.MenuItem,
    menus: [2]intuition.Menu,

    const mn = intuition.menus;
    const open = 0;
    const save = 1;
    const more = 2;
    const sub_a = 3;
    const sub_b = 4;
    const one = 5;
    const two = 6;

    fn make(self: *TestMenus) void {
        const words = [_][*:0]const u8{ "Open", "Save", "More", "A", "B", "One", "Two" };
        for (&self.texts, words) |*text, word| text.* = .{ .{ .tag = intuition.IT_Text, .data = @intFromPtr(word) }, .{} };
        const boxes = [_][4]i32{
            .{ 0, 0, 40, 10 },  .{ 0, 10, 40, 10 },  .{ 0, 20, 40, 10 },
            .{ 30, 0, 20, 10 }, .{ 30, 10, 20, 10 }, .{ 0, 0, 30, 10 },
            .{ 0, 10, 30, 10 },
        };
        for (&self.items, boxes, 0..) |*item, b, i| {
            item.* = .{ .left = b[0], .top = b[1], .width = b[2], .height = b[3], .item_fill = &self.texts[i] };
        }
        self.items[open].next_item = &self.items[save];
        self.items[save].next_item = &self.items[more];
        self.items[save].flags |= mn.COMMSEQ;
        self.items[save].command = 'S';
        self.items[more].sub_item = &self.items[sub_a];
        self.items[sub_a].next_item = &self.items[sub_b];
        self.items[sub_b].flags |= mn.COMMSEQ;
        self.items[sub_b].command = 'b';
        self.items[one].next_item = &self.items[two];
        self.items[one].flags |= mn.CHECKIT | mn.MENUTOGGLE;
        self.items[one].mutual_exclude = 0b10;
        self.items[two].flags |= mn.CHECKIT;
        self.items[two].mutual_exclude = 0b01;
        self.menus[0] = .{ .left = 0, .width = 30, .name = "Project", .first_item = &self.items[open], .next_menu = &self.menus[1] };
        self.menus[1] = .{ .left = 30, .width = 30, .name = "Opts", .first_item = &self.items[one] };
    }
};

/// A window for the menu tests, borderless at the bottom right, out of the
/// panels' way, active and listening for `idcmp`.
fn menuWindow(ib: *IntuitionBase, idcmp: u32, more: []const TagItem) !*intuition.Window {
    const wn = intuition.windows;
    var tags: [12]TagItem = undefined;
    const fixed = [_]TagItem{
        .{ .tag = wn.WA_Left, .data = 66 },
        .{ .tag = wn.WA_Top, .data = 44 },
        .{ .tag = wn.WA_Width, .data = 30 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = idcmp },
    };
    for (fixed, 0..) |t, i| tags[i] = t;
    for (more, 0..) |t, i| tags[fixed.len + i] = t;
    tags[fixed.len + more.len] = .{};
    return ib.iface().OpenWindowTagList(&tags) orelse error.NoWindow;
}

/// The next message waiting for a window, taken but not replied.
fn nextMessage(ib: *IntuitionBase, w: *intuition.Window) ?*intuition.IntuiMessage {
    const port: *exec.MsgPort = @ptrFromInt(windowAttr(ib, w, intuition.windows.WA_UserPort));
    return @ptrCast(@alignCast(ib.sys_base.GetMsg(port) orelse return null));
}

fn tickEvent(ib: *IntuitionBase) void {
    const ie = sdk.devices.inputevent;
    const e: ie.InputEvent = .{ .class = ie.IECLASS_TIMER };
    _input.handle(ib, &e);
}

fn keyEvent(ib: *IntuitionBase, code: u32, qualifier: u32) void {
    const ie = sdk.devices.inputevent;
    const e: ie.InputEvent = .{ .class = ie.IECLASS_RAWKEY, .code = code, .qualifier = qualifier };
    _input.handle(ib, &e);
}

test "menus: menu numbers, ItemAddress, the laid-out panels and OnMenu/OffMenu" {
    const ib = try setUp();
    defer kexec.deinit();
    const mn = intuition.menus;
    const it = ib.iface();
    const display = try Display.sized(ib, 96, 64, .rgb565);
    var strip: TestMenus = undefined;
    strip.make();

    try testing.expectEqual(@as(u32, 0xF820), mn.FULLMENUNUM(0, 1, mn.NOSUB));
    try testing.expectEqual(@as(u32, 1), mn.ITEMNUM(0xF820));
    try testing.expectEqual(mn.NOSUB, mn.SUBNUM(0xF820));
    try testing.expectEqual(&strip.items[TestMenus.save], it.ItemAddress(&strip.menus[0], mn.FULLMENUNUM(0, 1, mn.NOSUB)).?);
    try testing.expectEqual(&strip.items[TestMenus.sub_b], it.ItemAddress(&strip.menus[0], mn.FULLMENUNUM(0, 2, 1)).?);
    try testing.expectEqual(&strip.items[TestMenus.two], it.ItemAddress(&strip.menus[0], mn.FULLMENUNUM(1, 1, mn.NOSUB)).?);
    // A title alone, nothing at all, and what the strip does not have.
    try testing.expect(it.ItemAddress(&strip.menus[0], mn.FULLMENUNUM(0, mn.NOITEM, mn.NOSUB)) == null);
    try testing.expect(it.ItemAddress(&strip.menus[0], mn.MENUNULL) == null);
    try testing.expect(it.ItemAddress(&strip.menus[0], mn.FULLMENUNUM(0, 7, mn.NOSUB)) == null);
    try testing.expect(it.ItemAddress(null, 0) == null);

    const w = try menuWindow(ib, 0, &.{});
    // The screen's menu images, sized to its font, unless it says.
    const dri = it.GetScreenDrawInfo(@ptrFromInt(windowAttr(ib, w, intuition.windows.WA_Screen)));
    try testing.expect(dri.check_mark != null and dri.amiga_key != null);
    try testing.expectEqual(@intFromPtr(dri.check_mark), windowAttr(ib, w, intuition.windows.WA_Checkmark));
    try testing.expectEqual(@intFromPtr(dri.amiga_key), windowAttr(ib, w, intuition.windows.WA_AmigaKey));
    try testing.expectEqual(@as(i32, 8 + 7), _menu_area.imageWidth(ib, dri.check_mark));
    try testing.expectEqual(@as(i32, 8), _menu_area.imageHeight(ib, dri.amiga_key));
    it.FreeScreenDrawInfo(@ptrFromInt(windowAttr(ib, w, intuition.windows.WA_Screen)), dri);
    try testing.expect(it.SetMenuStrip(w, &strip.menus[0]));
    // Project's panel: the items' boxes (0..39 by 0..29) and the trim of
    // four across and two down, from the bar - 0 whatever the items say.
    try testing.expectEqual(@as(i32, -4), strip.menus[0].jazz_x);
    try testing.expectEqual(@as(i32, -2), strip.menus[0].jazz_y);
    try testing.expectEqual(@as(i32, 43), strip.menus[0].beat_x);
    try testing.expectEqual(@as(i32, 31), strip.menus[0].beat_y);
    // Opts' items are 30 wide; its panel still spans its title.
    try testing.expectEqual(@as(i32, 33), strip.menus[1].beat_x);

    it.OffMenu(w, mn.FULLMENUNUM(0, 1, mn.NOSUB));
    try testing.expect(strip.items[TestMenus.save].flags & mn.ITEMENABLED == 0);
    it.OffMenu(w, mn.FULLMENUNUM(0, 2, 0));
    try testing.expect(strip.items[TestMenus.sub_a].flags & mn.ITEMENABLED == 0);
    it.OffMenu(w, mn.FULLMENUNUM(1, mn.NOITEM, mn.NOSUB));
    try testing.expect(strip.menus[1].flags & mn.MENUENABLED == 0);
    it.OnMenu(w, mn.FULLMENUNUM(0, 1, mn.NOSUB));
    it.OnMenu(w, mn.FULLMENUNUM(0, 2, 0));
    it.OnMenu(w, mn.FULLMENUNUM(1, mn.NOITEM, mn.NOSUB));
    try testing.expect(strip.items[TestMenus.save].flags & mn.ITEMENABLED != 0);
    try testing.expect(strip.items[TestMenus.sub_a].flags & mn.ITEMENABLED != 0);
    try testing.expect(strip.menus[1].flags & mn.MENUENABLED != 0);
    // Nothing the strip has: nothing changes, and no strip at all is fine.
    it.OffMenu(w, mn.FULLMENUNUM(5, 0, mn.NOSUB));

    it.ClearMenuStrip(w);
    it.OffMenu(w, 0);
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, intuition.windows.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "menus: the menu button shows the strip, the pointer highlights, letting go picks" {
    const ib = try setUp();
    defer kexec.deinit();
    const mn = intuition.menus;
    const wn = intuition.windows;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.sized(ib, 96, 64, .rgb565);
    var strip: TestMenus = undefined;
    strip.make();
    const w = try menuWindow(ib, wn.IDCMP_MENUPICK | wn.IDCMP_MOUSEBUTTONS, &.{});
    _ = it.SetMenuStrip(w, &strip.menus[0]);
    const wnd: *_window.Window = @ptrCast(@alignCast(w));
    var got: [4]intuition.IntuiMessage = undefined;

    // The ground under where the panel will be.
    const ground = display.pixel(42, 25);
    try testing.expectEqual(@as(u16, 0xAD55), ground);

    // Down over Project: the titles over the bar, its panel under it.
    pointerEvent(ib, ie.IECODE_RBUTTON, 10, 5);
    try testing.expectEqual(_menus.Stage.shown, ib.menu.stage);
    try testing.expect(ib.menu.strip != null and ib.menu.items.layer != null);
    try testing.expect(wnd.flags & _window.WF_MENUSTATE != 0);
    try testing.expect(strip.menus[0].flags & mn.MIDRAWN != 0);
    // The panel's fill beside Save's word, then inverted under the pointer.
    try testing.expectEqual(@as(u16, 0xFFFF), display.pixel(42, 25));
    pointerEvent(ib, ie.IECODE_NOBUTTON, 20, 25);
    try testing.expectEqual(mn.FULLMENUNUM(0, 1, mn.NOSUB), ib.menu.selected);
    try testing.expectEqual(@as(u16, 0x0000), display.pixel(42, 25));
    try testing.expect(strip.items[TestMenus.save].flags & mn.HIGHITEM != 0);
    // Disabled while shown: ghosted and no longer highlighted at once;
    // enabled again, highlighted again under the pointer.
    it.OffMenu(w, mn.FULLMENUNUM(0, 1, mn.NOSUB));
    try testing.expect(strip.items[TestMenus.save].flags & mn.HIGHITEM == 0);
    try testing.expect(display.pixel(42, 25) != 0x0000 or display.pixel(43, 25) != 0x0000);
    it.OnMenu(w, mn.FULLMENUNUM(0, 1, mn.NOSUB));
    try testing.expect(strip.items[TestMenus.save].flags & mn.HIGHITEM != 0);
    try testing.expectEqual(@as(u16, 0x0000), display.pixel(42, 25));
    // A whole menu disabled while its panel is open: its items can no
    // longer be highlighted.
    it.OffMenu(w, mn.FULLMENUNUM(0, mn.NOITEM, mn.NOSUB));
    try testing.expect(strip.items[TestMenus.save].flags & mn.HIGHITEM == 0);
    it.OnMenu(w, mn.FULLMENUNUM(0, mn.NOITEM, mn.NOSUB));
    try testing.expect(strip.items[TestMenus.save].flags & mn.HIGHITEM != 0);
    // Off it again, onto Open.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 20, 15);
    try testing.expectEqual(@as(u16, 0xFFFF), display.pixel(42, 25));
    try testing.expect(strip.items[TestMenus.save].flags & mn.HIGHITEM == 0);

    // Over to Opts: Project's panel goes, Opts' comes.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 40, 5);
    try testing.expect(strip.menus[0].flags & mn.MIDRAWN == 0);
    try testing.expect(strip.menus[1].flags & mn.MIDRAWN != 0);
    try testing.expectEqual(@as(u32, 1), mn.MENUNUM(ib.menu.drawn));

    // Back, and let go over Save: picked, alone in the chain, and the
    // screen as it was.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 10, 5);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 20, 25);
    pointerEvent(ib, ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, 20, 25);
    try testing.expectEqual(_menus.Stage.idle, ib.menu.stage);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_MENUPICK, got[0].class);
    try testing.expectEqual(mn.FULLMENUNUM(0, 1, mn.NOSUB), got[0].code);
    try testing.expectEqual(mn.MENUNULL, strip.items[TestMenus.save].next_select);
    try testing.expectEqual(ground, display.pixel(42, 25));
    try testing.expect(wnd.flags & _window.WF_MENUSTATE == 0);

    // Let go over nothing: MENUNULL. Over a title alone: the same.
    pointerEvent(ib, ie.IECODE_RBUTTON, 10, 5);
    pointerEvent(ib, ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, 10, 5);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(mn.MENUNULL, got[0].code);
    // A disabled item is not picked.
    it.OffMenu(w, mn.FULLMENUNUM(0, 0, mn.NOSUB));
    pointerEvent(ib, ie.IECODE_RBUTTON, 10, 5);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 20, 15);
    pointerEvent(ib, ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, 20, 15);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(mn.MENUNULL, got[0].code);

    it.ClearMenuStrip(w);
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

/// A pointer event a finger made, as input.device marks it.
fn fingerEvent(ib: *IntuitionBase, code: u32, x: i32, y: i32) void {
    const ie = sdk.devices.inputevent;
    const e: ie.InputEvent = .{ .class = ie.IECLASS_NEWPOINTERPOS, .subclass = ie.IESUBCLASS_FINGER, .code = code, .x = x, .y = y };
    _input.handle(ib, &e);
}

fn fingerTap(ib: *IntuitionBase, x: i32, y: i32) void {
    const ie = sdk.devices.inputevent;
    fingerEvent(ib, ie.IECODE_LBUTTON, x, y);
    fingerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, x, y);
}

test "menus by a finger: a tap on the bar opens them and they stay, a tap picks, one elsewhere closes them" {
    const ib = try setUp();
    defer kexec.deinit();
    const mn = intuition.menus;
    const wn = intuition.windows;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.sized(ib, 96, 64, .rgb565);
    var strip: TestMenus = undefined;
    strip.make();
    const w = try menuWindow(ib, wn.IDCMP_MENUPICK | wn.IDCMP_MOUSEBUTTONS, &.{});
    _ = it.SetMenuStrip(w, &strip.menus[0]);
    var got: [4]intuition.IntuiMessage = undefined;

    // A tap on the bar over Project: its panel, and the menus stay.
    fingerTap(ib, 10, 5);
    try testing.expectEqual(_menus.Stage.shown, ib.menu.stage);
    try testing.expectEqual(@as(u32, 0), mn.MENUNUM(ib.menu.drawn));
    try testing.expectEqual(@as(usize, 0), drainMessages(ib, w, &got));
    // A tap on another title: its panel instead, still up.
    fingerTap(ib, 40, 5);
    try testing.expectEqual(_menus.Stage.shown, ib.menu.stage);
    try testing.expectEqual(@as(u32, 1), mn.MENUNUM(ib.menu.drawn));
    // Back to Project, and a finger down on Save highlights it; lifted
    // there, Save is picked and the menus close.
    fingerTap(ib, 10, 5);
    fingerEvent(ib, ie.IECODE_LBUTTON, 20, 25);
    try testing.expect(strip.items[TestMenus.save].flags & mn.HIGHITEM != 0);
    try testing.expectEqual(_menus.Stage.shown, ib.menu.stage);
    fingerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 20, 25);
    try testing.expectEqual(_menus.Stage.idle, ib.menu.stage);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_MENUPICK, got[0].class);
    try testing.expectEqual(mn.FULLMENUNUM(0, 1, mn.NOSUB), got[0].code);

    // A tap anywhere else: closed, nothing picked.
    fingerTap(ib, 10, 5);
    fingerTap(ib, 90, 60);
    try testing.expectEqual(_menus.Stage.idle, ib.menu.stage);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(mn.MENUNULL, got[0].code);

    // A finger dragged along the bar past its wobble pulls the screen
    // down, and opens nothing; a mouse's click there opens nothing either.
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    fingerEvent(ib, ie.IECODE_LBUTTON, 10, 5);
    fingerEvent(ib, ie.IECODE_NOBUTTON, 10, 25);
    fingerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 10, 25);
    try testing.expectEqual(_menus.Stage.idle, ib.menu.stage);
    try testing.expectEqual(@as(usize, 20), screenAttr(ib, screen, intuition.screens.SA_Top));
    it.MoveScreen(screen, 0, -20);
    pointerEvent(ib, ie.IECODE_LBUTTON, 10, 5);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 10, 5);
    try testing.expectEqual(_menus.Stage.idle, ib.menu.stage);
    // A window that traps the menu button gets no menus from a tap.
    const kw: *_window.Window = @ptrCast(@alignCast(w));
    kw.flags |= _window.WF_RMBTRAP;
    fingerTap(ib, 10, 5);
    try testing.expectEqual(_menus.Stage.idle, ib.menu.stage);
    kw.flags &= ~_window.WF_RMBTRAP;

    it.ClearMenuStrip(w);
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "WA_MenuBar: the titles in the bar while active, a click opens them, a strip put back leaves the bar" {
    const ib = try setUp();
    defer kexec.deinit();
    const mn = intuition.menus;
    const wn = intuition.windows;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.sized(ib, 96, 64, .rgb565);
    var strip: TestMenus = undefined;
    strip.make();
    const w = try menuWindow(ib, wn.IDCMP_MENUPICK | wn.IDCMP_MOUSEBUTTONS, &.{.{ .tag = wn.WA_MenuBar, .data = 1 }});
    try testing.expectEqual(@as(usize, 1), windowAttr(ib, w, wn.WA_MenuBar));
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    const bar: *_kscreen.Screen = @ptrCast(@alignCast(screen));
    // No strip yet: the bar shows the title; with one, the titles.
    try testing.expectEqual(@as(usize, 0), bar.bar_titles);
    _ = it.SetMenuStrip(w, &strip.menus[0]);
    const shown = bar.bar_titles;
    try testing.expect(shown != 0);
    var got: [4]intuition.IntuiMessage = undefined;

    // A click on Project opens it, and it stays when the button is let go.
    click(ib, 10, 5);
    try testing.expectEqual(_menus.Stage.shown, ib.menu.stage);
    try testing.expectEqual(@as(u32, 0), mn.MENUNUM(ib.menu.drawn));
    // The pointer, no button down, along the bar to Opts: its panel.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 40, 5);
    try testing.expectEqual(@as(u32, 1), mn.MENUNUM(ib.menu.drawn));
    // Back to Project, and a click on Save picks it.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 10, 5);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 20, 25);
    click(ib, 20, 25);
    try testing.expectEqual(_menus.Stage.idle, ib.menu.stage);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(mn.FULLMENUNUM(0, 1, mn.NOSUB), got[0].code);
    // A click past the titles opens nothing: the bar drags the screen.
    click(ib, 80, 5);
    try testing.expectEqual(_menus.Stage.idle, ib.menu.stage);

    // The strip taken away and put back, as a program changes its items:
    // the bar is left as it is, across ticks too.
    it.ClearMenuStrip(w);
    tickEvent(ib);
    _ = it.ResetMenuStrip(w, &strip.menus[0]);
    tickEvent(ib);
    tickEvent(ib);
    try testing.expectEqual(shown, bar.bar_titles);
    // A title disabled is drawn again, ghosted.
    it.OffMenu(w, mn.FULLMENUNUM(1, mn.NOITEM, mn.NOSUB));
    try testing.expect(bar.bar_titles != shown);
    it.OnMenu(w, mn.FULLMENUNUM(1, mn.NOITEM, mn.NOSUB));
    try testing.expectEqual(shown, bar.bar_titles);
    // Taken away for good: two ticks later the title.
    it.ClearMenuStrip(w);
    tickEvent(ib);
    try testing.expectEqual(shown, bar.bar_titles);
    tickEvent(ib);
    try testing.expectEqual(@as(usize, 0), bar.bar_titles);
    _ = it.SetMenuStrip(w, &strip.menus[0]);
    try testing.expectEqual(shown, bar.bar_titles);

    // Another window active: the title, and a click there opens nothing;
    // this one active again: its titles.
    const other = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 4 },
        .{ .tag = wn.WA_Top, .data = 44 },
        .{ .tag = wn.WA_Width, .data = 30 },
        .{ .tag = wn.WA_Height, .data = 16 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    try testing.expectEqual(@as(usize, 0), bar.bar_titles);
    click(ib, 10, 5);
    try testing.expectEqual(_menus.Stage.idle, ib.menu.stage);
    it.ActivateWindow(w);
    try testing.expectEqual(shown, bar.bar_titles);
    // Closed while active: the title again.
    it.ClearMenuStrip(w);
    it.CloseWindow(w);
    try testing.expectEqual(@as(usize, 0), bar.bar_titles);

    it.CloseWindow(other);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "a finger's window drag waits out its wobble; a mouse's moves at once" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.sized(ib, 128, 60, .rgb565);
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 40 },
        .{ .tag = wn.WA_Top, .data = 10 },
        .{ .tag = wn.WA_Width, .data = 60 },
        .{ .tag = wn.WA_Height, .data = 24 },
        .{ .tag = wn.WA_Title, .data = @intFromPtr("Wobble") },
        .{ .tag = wn.WA_DragBar, .data = 1 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    const left = struct {
        fn of(base: *IntuitionBase, window: *intuition.Window) i32 {
            return @truncate(@as(isize, @bitCast(windowAttr(base, window, wn.WA_Left))));
        }
    }.of;

    // A finger on the title bar rolls five pixels: nothing moves.
    fingerEvent(ib, ie.IECODE_LBUTTON, 60, 11);
    fingerEvent(ib, ie.IECODE_NOBUTTON, 65, 13);
    try testing.expectEqual(@as(i32, 40), left(ib, w));
    // Past the wobble it follows, from where it came down.
    fingerEvent(ib, ie.IECODE_NOBUTTON, 75, 11);
    try testing.expectEqual(@as(i32, 55), left(ib, w));
    fingerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 75, 11);
    // A finger lifted inside its wobble leaves it where it was.
    fingerEvent(ib, ie.IECODE_LBUTTON, 70, 11);
    fingerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 74, 11);
    try testing.expectEqual(@as(i32, 55), left(ib, w));
    // A mouse moves it by a pixel.
    pointerEvent(ib, ie.IECODE_LBUTTON, 70, 11);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 71, 11);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 71, 11);
    try testing.expectEqual(@as(i32, 56), left(ib, w));

    const s: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(s));
    display.down(ib);
    try tearDown(ib);
}

test "DoubleTap: within the double-click time and near, of a mouse or a finger" {
    const ib = try setUp();
    defer kexec.deinit();
    const it = ib.iface();
    const first = intuition.Tap{ .seconds = 10, .micros = 0, .x = 100, .y = 50 };
    try testing.expect(it.DoubleTap(&first, &.{ .seconds = 10, .micros = 200_000, .x = 100, .y = 50 }));
    // A finger's second tap a few pixels off.
    try testing.expect(it.DoubleTap(&first, &.{ .seconds = 10, .micros = 200_000, .x = 112, .y = 41 }));
    // Too far, across or down.
    try testing.expect(!it.DoubleTap(&first, &.{ .seconds = 10, .micros = 200_000, .x = 117, .y = 50 }));
    try testing.expect(!it.DoubleTap(&first, &.{ .seconds = 10, .micros = 200_000, .x = 100, .y = 33 }));
    // Too late, and before the first.
    try testing.expect(!it.DoubleTap(&first, &.{ .seconds = 20, .micros = 0, .x = 100, .y = 50 }));
    try testing.expect(!it.DoubleTap(&first, &.{ .seconds = 9, .micros = 0, .x = 100, .y = 50 }));
    try tearDown(ib);
}

test "menus: subitems, checkmarks, excluding each other, and picking several by dragging" {
    const ib = try setUp();
    defer kexec.deinit();
    const mn = intuition.menus;
    const wn = intuition.windows;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.sized(ib, 96, 64, .rgb565);
    var strip: TestMenus = undefined;
    strip.make();
    const w = try menuWindow(ib, wn.IDCMP_MENUPICK, &.{});
    _ = it.SetMenuStrip(w, &strip.menus[0]);
    var got: [4]intuition.IntuiMessage = undefined;

    // More opens its subitems beside it; B is picked, More itself is not.
    pointerEvent(ib, ie.IECODE_RBUTTON, 10, 5);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 20, 35);
    try testing.expect(ib.menu.subs.layer != null);
    try testing.expect(strip.items[TestMenus.more].flags & mn.ISDRAWN != 0);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 45, 45);
    try testing.expectEqual(mn.FULLMENUNUM(0, 2, 1), ib.menu.selected);
    pointerEvent(ib, ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, 45, 45);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(mn.FULLMENUNUM(0, 2, 1), got[0].code);
    try testing.expect(strip.items[TestMenus.more].flags & mn.ISDRAWN == 0);

    // Over to Opts with the select button held: One and then Two picked,
    // each checked, Two unchecking One, in that order in the chain.
    pointerEvent(ib, ie.IECODE_RBUTTON, 40, 5);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 45, 15);
    pointerEvent(ib, ie.IECODE_LBUTTON, 45, 15);
    try testing.expect(strip.items[TestMenus.one].flags & mn.CHECKED != 0);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 45, 25);
    try testing.expect(strip.items[TestMenus.two].flags & mn.CHECKED != 0);
    try testing.expect(strip.items[TestMenus.one].flags & mn.CHECKED == 0);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 45, 25);
    pointerEvent(ib, ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, 45, 25);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    const first = mn.FULLMENUNUM(1, 0, mn.NOSUB);
    const second = mn.FULLMENUNUM(1, 1, mn.NOSUB);
    try testing.expectEqual(first, got[0].code);
    try testing.expectEqual(second, strip.items[TestMenus.one].next_select);
    try testing.expectEqual(mn.MENUNULL, strip.items[TestMenus.two].next_select);

    // Two picked again stays checked; One, which toggles, checks and then
    // unchecks.
    pointerEvent(ib, ie.IECODE_RBUTTON, 40, 5);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 45, 25);
    pointerEvent(ib, ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, 45, 25);
    try testing.expect(strip.items[TestMenus.two].flags & mn.CHECKED != 0);
    for (0..2) |round| {
        pointerEvent(ib, ie.IECODE_RBUTTON, 40, 5);
        pointerEvent(ib, ie.IECODE_NOBUTTON, 45, 15);
        pointerEvent(ib, ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, 45, 15);
        try testing.expectEqual(round == 0, strip.items[TestMenus.one].flags & mn.CHECKED != 0);
    }
    _ = drainMessages(ib, w, &got);

    it.ClearMenuStrip(w);
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "menus: IDCMP_MENUVERIFY holds them back, cancels them, times out, and warns the other windows" {
    const ib = try setUp();
    defer kexec.deinit();
    const mn = intuition.menus;
    const wn = intuition.windows;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.sized(ib, 96, 64, .rgb565);
    var strip: TestMenus = undefined;
    strip.make();
    const listen = wn.IDCMP_MENUPICK | wn.IDCMP_MENUVERIFY | wn.IDCMP_MOUSEBUTTONS;
    const other = try menuWindow(ib, listen, &.{.{ .tag = wn.WA_Left, .data = 0 }});
    const w = try menuWindow(ib, listen, &.{});
    _ = it.SetMenuStrip(w, &strip.menus[0]);
    var got: [4]intuition.IntuiMessage = undefined;

    // Asked first; nothing shown until it answers.
    pointerEvent(ib, ie.IECODE_RBUTTON, 10, 5);
    try testing.expectEqual(_menus.Stage.verify, ib.menu.stage);
    try testing.expect(ib.menu.strip == null);
    const hot = nextMessage(ib, w).?;
    try testing.expectEqual(wn.IDCMP_MENUVERIFY, hot.class);
    try testing.expectEqual(mn.MENUHOT, hot.code);
    ib.sys_base.ReplyMsg(&hot.msg);
    // Then the other window is warned, and it too is waited for.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 10, 5);
    try testing.expectEqual(_menus.Stage.verify, ib.menu.stage);
    const waiting = nextMessage(ib, other).?;
    try testing.expectEqual(mn.MENUWAITING, waiting.code);
    ib.sys_base.ReplyMsg(&waiting.msg);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 10, 5);
    try testing.expectEqual(_menus.Stage.shown, ib.menu.stage);
    // Over, and the warned window hears so.
    pointerEvent(ib, ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, 10, 5);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_MENUPICK, got[0].class);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, other, &got));
    try testing.expectEqual(wn.IDCMP_MOUSEBUTTONS, got[0].class);
    try testing.expectEqual(wn.MENUUP, got[0].code);

    // Cancelled: no menus, and the let-go is the window's own.
    pointerEvent(ib, ie.IECODE_RBUTTON, 10, 5);
    const cancel = nextMessage(ib, w).?;
    cancel.code = mn.MENUCANCEL;
    ib.sys_base.ReplyMsg(&cancel.msg);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 10, 5);
    try testing.expectEqual(_menus.Stage.idle, ib.menu.stage);
    pointerEvent(ib, ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, 10, 5);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.MENUUP, got[0].code);
    try testing.expectEqual(@as(usize, 0), drainMessages(ib, other, &got));

    // No answer for three seconds of ticks: no menus, and the window is
    // told nothing was picked. The late reply is freed when it comes.
    pointerEvent(ib, ie.IECODE_RBUTTON, 10, 5);
    const late = nextMessage(ib, w).?;
    for (0..31) |_| tickEvent(ib);
    try testing.expectEqual(_menus.Stage.idle, ib.menu.stage);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_MENUPICK, got[0].class);
    try testing.expectEqual(mn.MENUNULL, got[0].code);
    ib.sys_base.ReplyMsg(&late.msg);
    pointerEvent(ib, ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, 10, 5);
    _ = drainMessages(ib, w, &got);

    // Giving up while it waits: the window hears the let-go and that
    // nothing was picked.
    pointerEvent(ib, ie.IECODE_RBUTTON, 10, 5);
    const dropped = nextMessage(ib, w).?;
    pointerEvent(ib, ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, 10, 5);
    try testing.expectEqual(_menus.Stage.idle, ib.menu.stage);
    try testing.expectEqual(@as(usize, 2), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.MENUUP, got[0].code);
    try testing.expectEqual(mn.MENUNULL, got[1].code);
    ib.sys_base.ReplyMsg(&dropped.msg);
    tickEvent(ib);

    it.ClearMenuStrip(w);
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    it.CloseWindow(other);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "menus: right-Amiga shortcuts, the Help key, lending, and a strip taken away while shown" {
    const ib = try setUp();
    defer kexec.deinit();
    const mn = intuition.menus;
    const wn = intuition.windows;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.sized(ib, 96, 64, .rgb565);
    var strip: TestMenus = undefined;
    strip.make();
    const listen = wn.IDCMP_MENUPICK | wn.IDCMP_MENUHELP | wn.IDCMP_RAWKEY;
    const w = try menuWindow(ib, listen, &.{.{ .tag = wn.WA_MenuHelp, .data = 1 }});
    _ = it.SetMenuStrip(w, &strip.menus[0]);
    var got: [4]intuition.IntuiMessage = undefined;

    // Right-Amiga S picks Save, and right-Amiga B the subitem B, whatever
    // the case; the key itself is not the window's. S without it is.
    keyEvent(ib, 0x21, ie.IEQUALIFIER_RCOMMAND);
    keyEvent(ib, 0x35, ie.IEQUALIFIER_RCOMMAND);
    keyEvent(ib, 0x21, 0);
    try testing.expectEqual(@as(usize, 3), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_MENUPICK, got[0].class);
    try testing.expectEqual(mn.FULLMENUNUM(0, 1, mn.NOSUB), got[0].code);
    try testing.expectEqual(mn.FULLMENUNUM(0, 2, 1), got[1].code);
    try testing.expectEqual(wn.IDCMP_RAWKEY, got[2].class);
    // A disabled one is no pick.
    it.OffMenu(w, mn.FULLMENUNUM(0, 1, mn.NOSUB));
    keyEvent(ib, 0x21, ie.IEQUALIFIER_RCOMMAND);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(mn.MENUNULL, got[0].code);
    it.OnMenu(w, mn.FULLMENUNUM(0, 1, mn.NOSUB));

    // Help over Open: IDCMP_MENUHELP with Open's number, nothing picked.
    pointerEvent(ib, ie.IECODE_RBUTTON, 10, 5);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 20, 15);
    keyEvent(ib, 0x5F, 0);
    try testing.expectEqual(_menus.Stage.idle, ib.menu.stage);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_MENUHELP, got[0].class);
    try testing.expectEqual(mn.FULLMENUNUM(0, 0, mn.NOSUB), got[0].code);
    pointerEvent(ib, ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, 20, 15);
    _ = drainMessages(ib, w, &got);

    // The strip taken away while shown: the session ends, nothing picked.
    pointerEvent(ib, ie.IECODE_RBUTTON, 10, 5);
    it.ClearMenuStrip(w);
    try testing.expectEqual(_menus.Stage.idle, ib.menu.stage);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(mn.MENUNULL, got[0].code);
    pointerEvent(ib, ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, 10, 5);
    _ = drainMessages(ib, w, &got);
    _ = it.SetMenuStrip(w, &strip.menus[0]);

    // A window with no menus of its own lends w's: w is active for the
    // session, gets the pick, and the lender is active again after.
    const lender = try menuWindow(ib, 0, &.{.{ .tag = wn.WA_Left, .data = 0 }});
    it.LendMenus(lender, w);
    try testing.expectEqual(@as(usize, 1), windowAttr(ib, lender, wn.WA_Active));
    pointerEvent(ib, ie.IECODE_RBUTTON, 10, 5);
    try testing.expectEqual(@as(usize, 1), windowAttr(ib, w, wn.WA_Active));
    pointerEvent(ib, ie.IECODE_NOBUTTON, 20, 15);
    pointerEvent(ib, ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, 20, 15);
    try testing.expectEqual(@as(usize, 1), windowAttr(ib, lender, wn.WA_Active));
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(mn.FULLMENUNUM(0, 0, mn.NOSUB), got[0].code);

    // The window closing while its menus are shown ends them, and the loan
    // with it.
    it.ActivateWindow(w);
    pointerEvent(ib, ie.IECODE_RBUTTON, 10, 5);
    try testing.expectEqual(_menus.Stage.shown, ib.menu.stage);
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expectEqual(_menus.Stage.idle, ib.menu.stage);
    const lender_window: *_window.Window = @ptrCast(@alignCast(lender));
    try testing.expect(lender_window.menu_lend == null);
    pointerEvent(ib, ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, 10, 5);
    it.CloseWindow(lender);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "ActivateGadget gives a line of text the keys; DoGadgetMethodA fills in the GadgetInfo" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const display = try Display.up(ib);

    const field = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 2 },
        .{ .tag = gc.GA_Top, .data = 2 },
        .{ .tag = gc.GA_Width, .data = 50 },
        .{ .tag = gc.GA_Height, .data = 12 },
        .{ .tag = gc.STRINGA_MaxChars, .data = 16 },
        .{},
    }).?;
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(field) },
        .{},
    }).?;

    // Not while the window is not the active one, nor for a requester.
    try testing.expect(!it.ActivateGadget(field, w, null));
    it.ActivateWindow(w);
    var other: intuition.Requester = .{};
    try testing.expect(!it.ActivateGadget(field, w, &other));
    // Disabled, no.
    it.OffGadget(field, w, null);
    try testing.expect(!it.ActivateGadget(field, w, null));
    it.OnGadget(field, w, null);

    // Then it takes the keys without having been clicked: A, deutsch.
    try testing.expect(it.ActivateGadget(field, w, null));
    try testing.expectEqual(field, ib.input.active.?);
    keyEvent(ib, 0x20, 0);
    keyEvent(ib, 0x20 | sdk.devices.inputevent.IECODE_UP_PREFIX, 0);
    var text: usize = 0;
    _ = it.GetAttr(gc.STRINGA_TextVal, field, &text);
    try testing.expectEqualStrings("a", std.mem.span(@as([*:0]const u8, @ptrFromInt(text))));
    // Something has the input already: a second time is refused.
    try testing.expect(!it.ActivateGadget(field, w, null));

    // Any gadget method: the GadgetInfo second, for this window.
    var probe = gc.GpHitTest{ .gadget_info = null, .mouse = .{ .x = 1, .y = 1 } };
    try testing.expectEqual(gc.GMR_GADGETHIT, it.DoGadgetMethodA(field, w, null, @ptrCast(&probe)));
    try testing.expect(probe.gadget_info != null);
    try testing.expectEqual(@intFromPtr(w), @intFromPtr(probe.gadget_info.?.window));
    // OM_SET's is third; without a window there is none.
    const tags = [_]TagItem{ .{ .tag = gc.STRINGA_TextVal, .data = @intFromPtr("xy") }, .{} };
    var set = classusr.OpSet{ .method_id = classusr.OM_SET, .attr_list = &tags };
    _ = it.DoGadgetMethodA(field, w, null, @ptrCast(&set));
    try testing.expect(set.gadget_info != null);
    _ = it.DoGadgetMethodA(field, null, null, @ptrCast(&set));
    try testing.expect(set.gadget_info == null);
    _ = it.GetAttr(gc.STRINGA_TextVal, field, &text);
    try testing.expectEqualStrings("xy", std.mem.span(@as([*:0]const u8, @ptrFromInt(text))));

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(field);
    display.down(ib);
    try tearDown(ib);
}

test "a line of text with the keys gives way to the menu button: no answer, the press goes on" {
    const ib = try setUp();
    defer kexec.deinit();
    const ie = sdk.devices.inputevent;
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const display = try Display.up(ib);

    const field = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 2 },
        .{ .tag = gc.GA_Top, .data = 2 },
        .{ .tag = gc.GA_Width, .data = 50 },
        .{ .tag = gc.GA_Height, .data = 12 },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{ .tag = gc.STRINGA_MaxChars, .data = 16 },
        .{},
    }).?;
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Width, .data = 64 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_GADGETUP | wn.IDCMP_MOUSEBUTTONS },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(field) },
        .{},
    }).?;
    var got: [4]intuition.IntuiMessage = undefined;
    // The menu button the window's own, so that where the press went
    // shows as a message.
    const wnd: *_window.Window = @ptrCast(@alignCast(w));
    wnd.flags |= _window.WF_RMBTRAP;

    try testing.expect(it.ActivateGadget(field, w, null));
    keyEvent(ib, 0x20, 0);
    keyEvent(ib, 0x20 | ie.IECODE_UP_PREFIX, 0);

    // The press ends the field without a GADGETUP, and reaches the window.
    pointerEvent(ib, ie.IECODE_RBUTTON, 10, 10);
    pointerEvent(ib, ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, 10, 10);
    try testing.expect(ib.input.active == null);
    try testing.expectEqual(@as(usize, 2), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_MOUSEBUTTONS, got[0].class);
    try testing.expectEqual(wn.MENUDOWN, got[0].code);
    try testing.expectEqual(wn.MENUUP, got[1].code);

    // What was typed stays, and a key now types nothing.
    keyEvent(ib, 0x21, 0);
    keyEvent(ib, 0x21 | ie.IECODE_UP_PREFIX, 0);
    var text: usize = 0;
    _ = it.GetAttr(gc.STRINGA_TextVal, field, &text);
    try testing.expectEqualStrings("a", std.mem.span(@as([*:0]const u8, @ptrFromInt(text))));

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(field);
    display.down(ib);
    try tearDown(ib);
}

// --- requesters in a window ---------------------------------------------------------

fn pointerEventAt(ib: *IntuitionBase, code: u32, x: i32, y: i32, seconds: u32) void {
    const ie = sdk.devices.inputevent;
    const e: ie.InputEvent = .{ .class = ie.IECLASS_NEWPOINTERPOS, .code = code, .x = x, .y = y, .time = .{ .secs = seconds } };
    _input.handle(ib, &e);
}

fn tickEventAt(ib: *IntuitionBase, seconds: u32) void {
    const ie = sdk.devices.inputevent;
    const e: ie.InputEvent = .{ .class = ie.IECLASS_TIMER, .time = .{ .secs = seconds } };
    _input.handle(ib, &e);
}

fn testButton(ib: *IntuitionBase, id: usize, left: i32, top: i32, end: bool) *Object {
    const gc = intuition.gadgetclass;
    return ib.iface().NewObjectTagList(null, classusr.BUTTONGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = @intCast(left) },
        .{ .tag = gc.GA_Top, .data = @intCast(top) },
        .{ .tag = gc.GA_Width, .data = 16 },
        .{ .tag = gc.GA_Height, .data = 8 },
        .{ .tag = gc.GA_ID, .data = id },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{ .tag = gc.GA_EndGadget, .data = @intFromBool(end) },
        .{},
    }).?;
}

test "requesters: one up in front of its window, only its gadgets pressed, an end gadget takes it down" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const rq = intuition.requesters;
    const it = ib.iface();
    const display = try Display.sized(ib, 96, 64, .rgb565);

    // A window at (10, 10), 60 by 40, with a button of its own at its top
    // left; a requester at (20, 10) in it, 30 by 20, filled in white, with
    // an end gadget at its top left.
    const own = testButton(ib, 1, 2, 2, false);
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 10 },
        .{ .tag = wn.WA_Top, .data = 10 },
        .{ .tag = wn.WA_Width, .data = 60 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(own) },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_GADGETUP | wn.IDCMP_REQSET | wn.IDCMP_REQCLEAR | wn.IDCMP_RAWKEY },
        .{},
    }).?;
    const wnd: *_window.Window = @ptrCast(@alignCast(w));
    const ok = testButton(ib, 7, 2, 2, true);
    var box: intuition.Requester = undefined;
    it.InitRequester(&box);
    box.left = 20;
    box.top = 10;
    box.width = 30;
    box.height = 20;
    box.back_fill = graphics.penRGB(0xFF, 0xFF, 0xFF);
    box.gadgets = ok;
    var got: [4]intuition.IntuiMessage = undefined;

    const under = display.pixel(10 + 20 + 25, 10 + 10 + 15);
    try testing.expect(it.Request(&box, w));
    try testing.expect(!it.Request(&box, w)); // already up
    try testing.expect(box.layer != null and box.flags & rq.REQACTIVE != 0);
    try testing.expect(wnd.flags & _window.WF_INREQUEST != 0);
    try testing.expectEqual(@as(u16, 0xFFFF), display.pixel(10 + 20 + 25, 10 + 10 + 15));
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_REQSET, got[0].class);
    try testing.expectEqual(@intFromPtr(&box), @intFromPtr(got[0].iaddress));

    // The window's own button is not pressed, nor are keys the window's.
    click(ib, 10 + 5, 10 + 5);
    keyEvent(ib, 0x20, 0);
    try testing.expectEqual(@as(usize, 0), drainMessages(ib, w, &got));
    // The requester's is, and ends it: GADGETUP, then REQCLEAR.
    click(ib, 10 + 20 + 2 + 5, 10 + 10 + 2 + 4);
    try testing.expectEqual(@as(usize, 2), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_GADGETUP, got[0].class);
    try testing.expectEqual(wn.IDCMP_REQCLEAR, got[1].class);
    try testing.expect(box.layer == null and box.flags & rq.REQACTIVE == 0);
    try testing.expect(wnd.first_request == null and wnd.flags & _window.WF_INREQUEST == 0);
    try testing.expectEqual(under, display.pixel(10 + 20 + 25, 10 + 10 + 15));
    // And the window's own button works again.
    click(ib, 10 + 5, 10 + 5);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_GADGETUP, got[0].class);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(ok);
    it.DisposeObject(own);
    display.down(ib);
    try tearDown(ib);
}

test "requesters: stacked, placed by POINTREL, noisy, moved with the window, cut by it, and closed with it" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const rq = intuition.requesters;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const display = try Display.sized(ib, 96, 64, .rgb565);

    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 10 },
        .{ .tag = wn.WA_Top, .data = 10 },
        .{ .tag = wn.WA_Width, .data = 60 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_MinWidth, .data = 10 },
        .{ .tag = wn.WA_MinHeight, .data = 10 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_GADGETUP | wn.IDCMP_REQSET | wn.IDCMP_REQCLEAR | wn.IDCMP_RAWKEY | wn.IDCMP_MOUSEBUTTONS },
        .{},
    }).?;
    const wnd: *_window.Window = @ptrCast(@alignCast(w));
    var got: [4]intuition.IntuiMessage = undefined;

    // In the middle, and kept inside when it is moved out of it.
    const first_button = testButton(ib, 1, 2, 2, false);
    var first: intuition.Requester = .{ .width = 30, .height = 20, .flags = rq.POINTREL, .gadgets = first_button };
    try testing.expect(it.Request(&first, w));
    try testing.expectEqual(@as(i32, 15), first.left);
    try testing.expectEqual(@as(i32, 10), first.top);
    var second: intuition.Requester = .{ .width = 20, .height = 10, .flags = rq.POINTREL | rq.NOISYREQ, .rel_left = 100 };
    try testing.expect(it.Request(&second, w));
    try testing.expectEqual(@as(i32, 40), second.left);
    try testing.expectEqual(&second, wnd.first_request.?);
    try testing.expectEqual(@as(u32, 2), wnd.req_count);
    _ = drainMessages(ib, w, &got);

    // The one in front is noisy: presses it does not take and keys reach
    // the window, and the older one's gadgets are not pressed.
    click(ib, 10 + 15 + 2 + 5, 10 + 10 + 2 + 4);
    keyEvent(ib, 0x20, 0);
    try testing.expectEqual(@as(usize, 3), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_MOUSEBUTTONS, got[0].class);
    try testing.expectEqual(wn.IDCMP_RAWKEY, got[2].class);

    // The older one taken down from behind; the newer stays up. Then the
    // first again, and its gadget answers and takes the input by call.
    it.EndRequest(&first, w);
    try testing.expectEqual(&second, wnd.first_request.?);
    try testing.expectEqual(@as(u32, 1), wnd.req_count);
    it.EndRequest(&second, w);
    try testing.expect(it.Request(&first, w));
    _ = drainMessages(ib, w, &got);
    click(ib, 10 + 15 + 2 + 5, 10 + 10 + 2 + 4);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_GADGETUP, got[0].class);
    // Its gadget is measured from its corner, drawn through its layer.
    var probe = gc.GpHitTest{ .gadget_info = null, .mouse = .{ .x = 1, .y = 1 } };
    _ = it.DoGadgetMethodA(first_button, w, &first, @ptrCast(&probe));
    try testing.expectEqual(@intFromPtr(&first), @intFromPtr(probe.gadget_info.?.requester));
    try testing.expectEqual(@as(i32, 15), probe.gadget_info.?.domain_left);
    try testing.expectEqual(@intFromPtr(first.layer), @intFromPtr(probe.gadget_info.?.layer));
    it.OffGadget(first_button, w, &first);
    click(ib, 10 + 15 + 2 + 5, 10 + 10 + 2 + 4);
    try testing.expectEqual(@as(usize, 0), drainMessages(ib, w, &got));
    it.OnGadget(first_button, w, &first);

    // Moved with the window, carried as it is.
    it.MoveWindow(w, 10, 5);
    var bounds: graphics.Rect = .{};
    ib.layers_base.GetLayerAttrs(first.layer.?, &[_]TagItem{ .{ .tag = sdk.layers.LATAG_GetBounds, .data = @intFromPtr(&bounds) }, .{} });
    try testing.expectEqual(@as(i32, 20 + 15), bounds.min_x);
    try testing.expectEqual(@as(i32, 15 + 10), bounds.min_y);
    // Sized so that it is cut, then so that it is outside altogether.
    it.SizeWindow(w, -20, 0);
    try testing.expect(first.flags & rq.REQOFFWINDOW != 0);
    ib.layers_base.GetLayerAttrs(first.layer.?, &[_]TagItem{ .{ .tag = sdk.layers.LATAG_GetBounds, .data = @intFromPtr(&bounds) }, .{} });
    try testing.expectEqual(@as(i32, 20 + 40), bounds.max_x);
    it.SizeWindow(w, -30, -25);
    try testing.expect(first.layer == null and first.flags & rq.REQACTIVE != 0);
    it.SizeWindow(w, 50, 25);
    try testing.expect(first.layer != null);

    // Closing the window takes it down with nothing told.
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(first.flags & rq.REQACTIVE == 0 and first.layer == null);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(first_button);
    display.down(ib);
    try tearDown(ib);
}

test "requesters: a double-click of the menu button puts up the double-click requester after IDCMP_REQVERIFY" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const mn = intuition.menus;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.sized(ib, 96, 64, .rgb565);
    var strip: TestMenus = undefined;
    strip.make();
    const w = try menuWindow(ib, wn.IDCMP_MENUPICK | wn.IDCMP_REQVERIFY | wn.IDCMP_REQSET | wn.IDCMP_REQCLEAR, &.{});
    _ = it.SetMenuStrip(w, &strip.menus[0]);
    const wnd: *_window.Window = @ptrCast(@alignCast(w));
    var quick: intuition.Requester = .{ .width = 20, .height = 10, .flags = intuition.requesters.POINTREL };
    try testing.expect(it.SetDMRequest(w, &quick));
    var got: [4]intuition.IntuiMessage = undefined;

    // One press, held past the double-click time: the menus, as ever.
    pointerEventAt(ib, ie.IECODE_RBUTTON, 70, 50, 10);
    try testing.expectEqual(_menus.Stage.dmr, ib.menu.stage);
    try testing.expect(ib.menu.strip != null);
    tickEventAt(ib, 12);
    try testing.expectEqual(_menus.Stage.shown, ib.menu.stage);
    pointerEventAt(ib, ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, 70, 50, 12);
    _ = drainMessages(ib, w, &got);

    // Pressed and let go, then nothing in time: nothing picked.
    pointerEventAt(ib, ie.IECODE_RBUTTON, 70, 50, 20);
    pointerEventAt(ib, ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, 70, 50, 20);
    try testing.expect(ib.menu.strip == null);
    tickEventAt(ib, 22);
    try testing.expectEqual(_menus.Stage.idle, ib.menu.stage);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(mn.MENUNULL, got[0].code);

    // Twice in time: asked with REQVERIFY, then up under the pointer.
    pointerEventAt(ib, ie.IECODE_RBUTTON, 70, 50, 30);
    pointerEventAt(ib, ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, 70, 50, 30);
    pointerEventAt(ib, ie.IECODE_RBUTTON, 72, 51, 31);
    const verify = nextMessage(ib, w).?;
    try testing.expectEqual(wn.IDCMP_REQVERIFY, verify.class);
    ib.sys_base.ReplyMsg(&verify.msg);
    tickEventAt(ib, 31);
    try testing.expectEqual(&quick, wnd.first_request.?);
    try testing.expectEqual(@as(i32, 72 - 66), quick.left);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_REQSET, got[0].class);
    // Refused to change while it is up; the menu button is the
    // requester's now.
    try testing.expect(!it.ClearDMRequest(w));
    pointerEventAt(ib, ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, 72, 51, 31);
    pointerEventAt(ib, ie.IECODE_RBUTTON, 72, 51, 40);
    try testing.expectEqual(_menus.Stage.idle, ib.menu.stage);
    it.EndRequest(&quick, w);
    try testing.expect(it.ClearDMRequest(w));

    it.ClearMenuStrip(w);
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

/// A gadget that draws nothing but its ground: it erases its box, as a
/// button flat at rest does.
fn eraserDispatch(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const cl: *Class = @ptrCast(hook);
    const ib: *IntuitionBase = @ptrFromInt(cl.user_data);
    const msg: *Msg = @ptrCast(@alignCast(message.?));
    const o: ?*Object = @ptrCast(object);
    const gc = intuition.gadgetclass;
    if (msg.method_id != gc.GM_RENDER) return ib.iface().SendSuperMessage(cl, o, msg);
    const r: *gc.GpRender = @ptrCast(@alignCast(msg));
    const gi = r.gadget_info orelse return 0;
    const b = _gadget.boxIn(gadgetclass.gadgetOf(ib, o.?), gi.domain_width, gi.domain_height);
    ib.graphics_base.EraseRect(r.rast_port, &.{ .min_x = b.left, .min_y = b.top, .max_x = b.left + b.width, .max_y = b.top + b.height });
    return 0;
}

test "requesters: a gadget in one stands on its fill - what it erases is the fill - and without a fill on what is there" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const rq = intuition.requesters;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const display = try Display.sized(ib, 96, 64, .rgb565);

    // A window at (10, 10), 60 by 40; a requester at (20, 10) in it, 30 by
    // 20, filled in white, with an eraser at (2, 2), 10 by 8.
    const eraser_class = it.MakeClass(null, classusr.GADGETCLASS, null, 0).?;
    eraser_class.dispatcher.entry = &eraserDispatch;
    eraser_class.user_data = @intFromPtr(ib);
    const eraser = it.NewObjectTagList(eraser_class, null, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 2 },
        .{ .tag = gc.GA_Top, .data = 2 },
        .{ .tag = gc.GA_Width, .data = 10 },
        .{ .tag = gc.GA_Height, .data = 8 },
        .{},
    }).?;
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 10 },
        .{ .tag = wn.WA_Top, .data = 10 },
        .{ .tag = wn.WA_Width, .data = 60 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{},
    }).?;
    var box: intuition.Requester = undefined;
    it.InitRequester(&box);
    box.left = 20;
    box.top = 10;
    box.width = 30;
    box.height = 20;
    box.back_fill = graphics.penRGB(0xFF, 0xFF, 0xFF);
    box.gadgets = eraser;
    const in_eraser = .{ 10 + 20 + 2 + 5, 10 + 10 + 2 + 4 };
    const under = display.pixel(in_eraser[0], in_eraser[1]);
    try testing.expect(under != 0xFFFF);

    // Drawn with the requester, and again by itself: white both times.
    try testing.expect(it.Request(&box, w));
    try testing.expectEqual(@as(u16, 0xFFFF), display.pixel(in_eraser[0], in_eraser[1]));
    it.RefreshGList(eraser, w, 1);
    try testing.expectEqual(@as(u16, 0xFFFF), display.pixel(in_eraser[0], in_eraser[1]));
    it.EndRequest(&box, w);
    try testing.expectEqual(under, display.pixel(in_eraser[0], in_eraser[1]));

    // Without a fill, the requester is what was there, and so is the
    // eraser.
    box.flags = rq.NOREQBACKFILL;
    try testing.expect(it.Request(&box, w));
    try testing.expectEqual(under, display.pixel(in_eraser[0], in_eraser[1]));
    it.RefreshGList(eraser, w, 1);
    try testing.expectEqual(under, display.pixel(in_eraser[0], in_eraser[1]));
    it.EndRequest(&box, w);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(eraser);
    try testing.expect(it.FreeClass(eraser_class));
    display.down(ib);
    try tearDown(ib);
}

/// A gadget that puts a popup up when it is pressed, and counts the times
/// it is told the popup is down, and why.
const Opener = extern struct {
    popup: ?*intuition.Requester = null,
    downs: u32 = 0,
    how: u32 = 0,
    told_in_window: u32 = 0,
};

fn openerDispatch(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const cl: *Class = @ptrCast(hook);
    const ib: *IntuitionBase = @ptrFromInt(cl.user_data);
    const msg: *Msg = @ptrCast(@alignCast(message.?));
    const o: ?*Object = @ptrCast(object);
    const gc = intuition.gadgetclass;
    switch (msg.method_id) {
        gc.GM_HITTEST => return gc.GMR_GADGETHIT,
        gc.GM_GOACTIVE => {
            const in: *gc.GpInput = @ptrCast(@alignCast(msg));
            const own = intuition.instData(Opener, cl, o.?);
            _ = ib.iface().Request(own.popup.?, in.gadget_info.?.window);
            return gc.GMR_NOREUSE;
        },
        gc.GM_POPDOWN => {
            const down: *gc.GpPopDown = @ptrCast(@alignCast(msg));
            const own = intuition.instData(Opener, cl, o.?);
            own.downs += 1;
            own.how = down.how;
            own.told_in_window = @intFromBool(down.gadget_info != null);
            return 0;
        },
        else => return ib.iface().SendSuperMessage(cl, o, msg),
    }
}

test "requesters: a popup a gadget puts up goes when used, on a press beside it, the menu button, Escape, another window active, and its owner is told" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const rq = intuition.requesters;
    const gc = intuition.gadgetclass;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.sized(ib, 96, 64, .rgb565);

    // A window at (10, 10), 60 by 40, with the opener at its top left; the
    // popup at (20, 10) in it, 30 by 20, with a button at its top left.
    const opener_class = it.MakeClass(null, classusr.GADGETCLASS, null, @sizeOf(Opener)).?;
    opener_class.dispatcher.entry = &openerDispatch;
    opener_class.user_data = @intFromPtr(ib);
    const opener = it.NewObjectTagList(opener_class, null, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 2 },
        .{ .tag = gc.GA_Top, .data = 2 },
        .{ .tag = gc.GA_Width, .data = 16 },
        .{ .tag = gc.GA_Height, .data = 8 },
        .{},
    }).?;
    const own = intuition.instData(Opener, opener_class, opener);
    own.* = .{};
    const button = testButton(ib, 7, 2, 2, false);
    var popup: intuition.Requester = undefined;
    it.InitRequester(&popup);
    popup.left = 20;
    popup.top = 10;
    popup.width = 30;
    popup.height = 20;
    popup.flags = rq.POPUPREQ;
    popup.owner = opener;
    popup.gadgets = button;
    own.popup = &popup;
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 10 },
        .{ .tag = wn.WA_Top, .data = 10 },
        .{ .tag = wn.WA_Width, .data = 60 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(opener) },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_GADGETUP | wn.IDCMP_REQSET | wn.IDCMP_REQCLEAR | wn.IDCMP_RAWKEY | wn.IDCMP_MOUSEBUTTONS },
        .{},
    }).?;
    var got: [4]intuition.IntuiMessage = undefined;
    const opener_x = 10 + 5;
    const opener_y = 10 + 5;
    const under = display.pixel(10 + 20 + 25, 10 + 10 + 15);

    // Pressed, the opener puts it up from intuition's own task.
    click(ib, opener_x, opener_y);
    try testing.expect(popup.flags & rq.REQACTIVE != 0);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_REQSET, got[0].class);

    // Its button used: the window hears it, then the popup is down and
    // what it covered back, and the opener told so.
    click(ib, 10 + 20 + 2 + 5, 10 + 10 + 2 + 4);
    try testing.expectEqual(@as(usize, 2), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_GADGETUP, got[0].class);
    try testing.expectEqual(@intFromPtr(button), @intFromPtr(got[0].iaddress));
    try testing.expectEqual(wn.IDCMP_REQCLEAR, got[1].class);
    try testing.expect(popup.flags & rq.REQACTIVE == 0 and popup.layer == null);
    try testing.expectEqual(under, display.pixel(10 + 20 + 25, 10 + 10 + 15));
    try testing.expectEqual(@as(u32, 1), own.downs);
    try testing.expectEqual(gc.POPDOWN_USED, own.how);
    try testing.expectEqual(@as(u32, 1), own.told_in_window);

    // A press beside it takes it down and does nothing else: not even on
    // the opener, which would put it up again.
    click(ib, opener_x, opener_y);
    _ = drainMessages(ib, w, &got);
    click(ib, opener_x, opener_y);
    try testing.expect(popup.flags & rq.REQACTIVE == 0);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_REQCLEAR, got[0].class);
    try testing.expectEqual(@as(u32, 2), own.downs);
    try testing.expectEqual(gc.POPDOWN_DISMISSED, own.how);
    // Nor in the window where nothing is: no MOUSEBUTTONS.
    click(ib, opener_x, opener_y);
    _ = drainMessages(ib, w, &got);
    click(ib, 10 + 5, 10 + 35);
    try testing.expect(popup.flags & rq.REQACTIVE == 0);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_REQCLEAR, got[0].class);
    try testing.expectEqual(@as(u32, 3), own.downs);

    // A press on it, but on none of its gadgets, leaves it up.
    click(ib, opener_x, opener_y);
    _ = drainMessages(ib, w, &got);
    click(ib, 10 + 20 + 25, 10 + 10 + 15);
    try testing.expect(popup.flags & rq.REQACTIVE != 0);
    try testing.expectEqual(@as(usize, 0), drainMessages(ib, w, &got));

    // Escape, and the menu button.
    rawKey(ib, 0x45);
    try testing.expect(popup.flags & rq.REQACTIVE == 0);
    try testing.expectEqual(@as(u32, 4), own.downs);
    try testing.expectEqual(gc.POPDOWN_DISMISSED, own.how);
    _ = drainMessages(ib, w, &got);
    click(ib, opener_x, opener_y);
    pointerEvent(ib, ie.IECODE_RBUTTON, 10 + 5, 10 + 35);
    pointerEvent(ib, ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, 10 + 5, 10 + 35);
    try testing.expect(popup.flags & rq.REQACTIVE == 0);
    try testing.expectEqual(@as(u32, 5), own.downs);
    _ = drainMessages(ib, w, &got);

    // EndRequest: ended, not dismissed.
    click(ib, opener_x, opener_y);
    it.EndRequest(&popup, w);
    try testing.expectEqual(@as(u32, 6), own.downs);
    try testing.expectEqual(gc.POPDOWN_ENDED, own.how);
    _ = drainMessages(ib, w, &got);

    // Another window active.
    click(ib, opener_x, opener_y);
    const other = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 72 },
        .{ .tag = wn.WA_Top, .data = 10 },
        .{ .tag = wn.WA_Width, .data = 20 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{},
    }).?;
    it.ActivateWindow(other);
    try testing.expect(popup.flags & rq.REQACTIVE == 0);
    try testing.expectEqual(@as(u32, 7), own.downs);
    try testing.expectEqual(gc.POPDOWN_DISMISSED, own.how);
    it.CloseWindow(other);
    it.ActivateWindow(w);
    _ = drainMessages(ib, w, &got);

    // Its window closing: ended, with no window to draw in.
    click(ib, opener_x, opener_y);
    try testing.expect(popup.flags & rq.REQACTIVE != 0);
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expectEqual(@as(u32, 8), own.downs);
    try testing.expectEqual(gc.POPDOWN_ENDED, own.how);
    try testing.expectEqual(@as(u32, 0), own.told_in_window);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(button);
    it.DisposeObject(opener);
    try testing.expect(it.FreeClass(opener_class));
    display.down(ib);
    try tearDown(ib);
}

test "requesters: a popup lies over the screen - past its window's edges, in front of a window that stays in front - and is moved onto it" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const rq = intuition.requesters;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const display = try Display.sized(ib, 96, 64, .rgb565);

    // A window at (10, 10), 40 by 30, with the opener at its top left; the
    // popup at (30, 5) in it, 40 by 20 and white, so from 40 to 80 across
    // the screen, with a button at (22, 2) in it - outside the window. A
    // window that stays in front at (60, 8), 30 by 40, under the popup's
    // right half.
    const opener_class = it.MakeClass(null, classusr.GADGETCLASS, null, @sizeOf(Opener)).?;
    opener_class.dispatcher.entry = &openerDispatch;
    opener_class.user_data = @intFromPtr(ib);
    const opener = it.NewObjectTagList(opener_class, null, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 2 },
        .{ .tag = gc.GA_Top, .data = 2 },
        .{ .tag = gc.GA_Width, .data = 16 },
        .{ .tag = gc.GA_Height, .data = 8 },
        .{},
    }).?;
    const own = intuition.instData(Opener, opener_class, opener);
    own.* = .{};
    const button = testButton(ib, 7, 22, 2, false);
    var popup: intuition.Requester = undefined;
    it.InitRequester(&popup);
    popup.left = 30;
    popup.top = 5;
    popup.width = 40;
    popup.height = 20;
    popup.back_fill = graphics.penRGB(0xFF, 0xFF, 0xFF);
    popup.flags = rq.POPUPREQ;
    popup.owner = opener;
    popup.gadgets = button;
    own.popup = &popup;
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 10 },
        .{ .tag = wn.WA_Top, .data = 10 },
        .{ .tag = wn.WA_Width, .data = 40 },
        .{ .tag = wn.WA_Height, .data = 30 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(opener) },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_GADGETUP | wn.IDCMP_REQSET | wn.IDCMP_REQCLEAR },
        .{},
    }).?;
    const stays = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 60 },
        .{ .tag = wn.WA_Top, .data = 8 },
        .{ .tag = wn.WA_Width, .data = 30 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_StayInFront, .data = 1 },
        .{},
    }).?;
    it.ActivateWindow(w);
    var got: [4]intuition.IntuiMessage = undefined;
    _ = drainMessages(ib, w, &got);
    const opener_x = 10 + 5;
    const opener_y = 10 + 5;
    const beside = display.pixel(55, 30);
    const on_stays = display.pixel(70, 30);
    try testing.expect(beside != 0xFFFF and on_stays != 0xFFFF);

    // Up, it is whole: beside the window and over the one in front.
    click(ib, opener_x, opener_y);
    try testing.expect(popup.flags & rq.REQACTIVE != 0);
    try testing.expect(popup.flags & rq.REQOFFWINDOW != 0);
    try testing.expectEqual(@as(i32, 30), popup.left);
    try testing.expectEqual(@as(u16, 0xFFFF), display.pixel(55, 30));
    try testing.expectEqual(@as(u16, 0xFFFF), display.pixel(70, 30));
    _ = drainMessages(ib, w, &got);

    // Its button outside the window is pressed like any: the window hears
    // it, the popup goes, and what it covered is back.
    click(ib, 10 + 30 + 22 + 5, 10 + 5 + 2 + 4);
    try testing.expectEqual(@as(usize, 2), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_GADGETUP, got[0].class);
    try testing.expectEqual(@intFromPtr(button), @intFromPtr(got[0].iaddress));
    try testing.expectEqual(wn.IDCMP_REQCLEAR, got[1].class);
    try testing.expect(popup.flags & rq.REQACTIVE == 0);
    try testing.expectEqual(gc.POPDOWN_USED, own.how);
    try testing.expectEqual(beside, display.pixel(55, 30));
    try testing.expectEqual(on_stays, display.pixel(70, 30));

    // Asked for at 60, it would reach 110 on a screen 96 wide: it is moved
    // 14 to the left, to end at the screen's edge.
    popup.left = 60;
    click(ib, opener_x, opener_y);
    try testing.expect(popup.flags & rq.REQACTIVE != 0);
    try testing.expectEqual(@as(i32, 46), popup.left);
    try testing.expectEqual(@as(u16, 0xFFFF), display.pixel(95, 30));
    rawKey(ib, 0x45);
    try testing.expect(popup.flags & rq.REQACTIVE == 0);
    try testing.expectEqual(on_stays, display.pixel(70, 30));
    _ = drainMessages(ib, w, &got);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(stays);
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(button);
    it.DisposeObject(opener);
    try testing.expect(it.FreeClass(opener_class));
    display.down(ib);
    try tearDown(ib);
}

test "requesters: a popup put up from a popup goes with it when one of its gadgets is used, and alone on a press beside it" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const rq = intuition.requesters;
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    const display = try Display.sized(ib, 96, 64, .rgb565);

    // The window at (10, 10), 60 by 40, with an opener at its top left. Its
    // popup at (20, 10), 30 by 20, holds a second opener at its own top
    // left, whose popup is at (24, 22), 30 by 16, with a button in it.
    const opener_class = it.MakeClass(null, classusr.GADGETCLASS, null, @sizeOf(Opener)).?;
    opener_class.dispatcher.entry = &openerDispatch;
    opener_class.user_data = @intFromPtr(ib);
    const box = [_]TagItem{
        .{ .tag = gc.GA_Left, .data = 2 },
        .{ .tag = gc.GA_Top, .data = 2 },
        .{ .tag = gc.GA_Width, .data = 16 },
        .{ .tag = gc.GA_Height, .data = 8 },
        .{},
    };
    const opener = it.NewObjectTagList(opener_class, null, &box).?;
    const inner = it.NewObjectTagList(opener_class, null, &box).?;
    const outer_own = intuition.instData(Opener, opener_class, opener);
    const inner_own = intuition.instData(Opener, opener_class, inner);
    outer_own.* = .{};
    inner_own.* = .{};
    const button = testButton(ib, 7, 2, 2, false);
    var first: intuition.Requester = undefined;
    it.InitRequester(&first);
    first.left = 20;
    first.top = 10;
    first.width = 30;
    first.height = 20;
    first.flags = rq.POPUPREQ;
    first.owner = opener;
    first.gadgets = inner;
    outer_own.popup = &first;
    var second: intuition.Requester = undefined;
    it.InitRequester(&second);
    second.left = 24;
    second.top = 22;
    second.width = 30;
    second.height = 16;
    second.flags = rq.POPUPREQ;
    second.owner = inner;
    second.gadgets = button;
    inner_own.popup = &second;
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 10 },
        .{ .tag = wn.WA_Top, .data = 10 },
        .{ .tag = wn.WA_Width, .data = 60 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(opener) },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_GADGETUP | wn.IDCMP_REQSET | wn.IDCMP_REQCLEAR },
        .{},
    }).?;
    var got: [4]intuition.IntuiMessage = undefined;
    const opener_at = .{ 10 + 5, 10 + 5 };
    const inner_at = .{ 10 + 20 + 5, 10 + 10 + 5 };
    const button_at = .{ 10 + 24 + 2 + 5, 10 + 22 + 2 + 4 };

    // Both up, the second in front.
    click(ib, opener_at[0], opener_at[1]);
    click(ib, inner_at[0], inner_at[1]);
    try testing.expect(first.flags & rq.REQACTIVE != 0 and second.flags & rq.REQACTIVE != 0);
    try testing.expectEqual(&second, @as(*_window.Window, @ptrCast(@alignCast(w))).first_request.?);
    _ = drainMessages(ib, w, &got);

    // The button used: the window hears it, then both go, the newer first,
    // and each opener is told it was used.
    click(ib, button_at[0], button_at[1]);
    try testing.expectEqual(@as(usize, 3), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_GADGETUP, got[0].class);
    try testing.expectEqual(wn.IDCMP_REQCLEAR, got[1].class);
    try testing.expectEqual(@intFromPtr(&second), @intFromPtr(got[1].iaddress));
    try testing.expectEqual(wn.IDCMP_REQCLEAR, got[2].class);
    try testing.expectEqual(@intFromPtr(&first), @intFromPtr(got[2].iaddress));
    try testing.expect(first.flags & rq.REQACTIVE == 0 and second.flags & rq.REQACTIVE == 0);
    try testing.expectEqual(@as(u32, 1), inner_own.downs);
    try testing.expectEqual(gc.POPDOWN_USED, inner_own.how);
    try testing.expectEqual(@as(u32, 1), outer_own.downs);
    try testing.expectEqual(gc.POPDOWN_USED, outer_own.how);

    // Up again; a press on the first, beside the second: the second goes
    // alone, and Escape then takes the first.
    click(ib, opener_at[0], opener_at[1]);
    click(ib, inner_at[0], inner_at[1]);
    click(ib, 10 + 20 + 25, 10 + 10 + 4);
    try testing.expect(first.flags & rq.REQACTIVE != 0 and second.flags & rq.REQACTIVE == 0);
    try testing.expectEqual(gc.POPDOWN_DISMISSED, inner_own.how);
    try testing.expectEqual(@as(u32, 1), outer_own.downs);
    rawKey(ib, 0x45);
    try testing.expect(first.flags & rq.REQACTIVE == 0);
    try testing.expectEqual(@as(u32, 2), outer_own.downs);
    try testing.expectEqual(gc.POPDOWN_DISMISSED, outer_own.how);
    _ = drainMessages(ib, w, &got);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(button);
    it.DisposeObject(inner);
    it.DisposeObject(opener);
    try testing.expect(it.FreeClass(opener_class));
    display.down(ib);
    try tearDown(ib);
}

/// A system requester's lines and buttons, what BuildSysRequestTagList makes of
/// the texts.
/// A requester's line `line`, its words.
fn lineText(ib: *IntuitionBase, request: *const @import("request/_request.zig").Request, line: usize) [*:0]const u8 {
    return @import("render/_render.zig").runOf(ib.utility_base, &request.lines[line]).text.?;
}

fn sysRequestOf(req: *intuition.Window) *@import("request/_request.zig").Request {
    const w: *_window.Window = @ptrCast(@alignCast(req));
    return @ptrCast(@alignCast(w.request.?));
}

test "BuildSysRequestTagList: a line a run of the body" {
    const ib = try setUp();
    defer kexec.deinit();
    const it = ib.iface();
    // Tall enough for two lines and a button under them.
    const display = try Display.sized(ib, 96, 85, .rgb565);

    const second = intuition.text.plainRun("b", null);
    const body = [_]TagItem{
        .{ .tag = intuition.IT_Text, .data = @intFromPtr("a") },
        .{ .tag = intuition.IT_Next, .data = @intFromPtr(&second) },
        .{},
    };
    const no = intuition.text.plainRun("N", null);
    const req = it.BuildSysRequestTagList(null, &[_]TagItem{
        .{ .tag = intuition.requesters.SYSREQ_Body, .data = @intFromPtr(&body) },
        .{ .tag = intuition.requesters.SYSREQ_Negative, .data = @intFromPtr(&no) },
        .{},
    }).?;
    const request = sysRequestOf(req);
    try testing.expectEqual(@as(u32, 2), request.line_count);
    try testing.expectEqualStrings("a", std.mem.span(lineText(ib, request, 0)));
    try testing.expectEqualStrings("b", std.mem.span(lineText(ib, request, 1)));
    try testing.expectEqual(@as(u32, 1), request.button_count);
    it.FreeSysRequest(req);

    const screen = it.LockPubScreen(null).?;
    it.UnlockPubScreen(null, screen);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "BuildSysRequestTagList: the left button 1, the right 0, the words taken as they are; DoubleClick" {
    const ib = try setUp();
    defer kexec.deinit();
    const gc = intuition.gadgetclass;
    const it = ib.iface();
    // What the fake board's memory holds with room to spare, wide enough
    // for two buttons.
    const display = try Display.sized(ib, 128, 60, .rgb565);

    const body = intuition.text.plainRun("b%s", null);
    const yes = intuition.text.plainRun("Y", null);
    const no = intuition.text.plainRun("N", null);
    const req = it.BuildSysRequestTagList(null, &[_]TagItem{
        .{ .tag = intuition.requesters.SYSREQ_Body, .data = @intFromPtr(&body) },
        .{ .tag = intuition.requesters.SYSREQ_Positive, .data = @intFromPtr(&yes) },
        .{ .tag = intuition.requesters.SYSREQ_Negative, .data = @intFromPtr(&no) },
        .{},
    }).?;
    // Without its body or its right button there is nothing to show.
    try testing.expect(it.BuildSysRequestTagList(null, &[_]TagItem{
        .{ .tag = intuition.requesters.SYSREQ_Body, .data = @intFromPtr(&body) },
        .{},
    }) == null);
    const request = sysRequestOf(req);
    try testing.expectEqualStrings("b%s", std.mem.span(lineText(ib, request, 0)));
    try testing.expectEqual(@as(u32, 2), request.button_count);
    var id: usize = 9;
    _ = it.GetAttr(gc.GA_ID, request.buttons[0], &id);
    try testing.expectEqual(@as(usize, 1), id);
    _ = it.GetAttr(gc.GA_ID, request.buttons[1], &id);
    try testing.expectEqual(@as(usize, 0), id);
    it.FreeSysRequest(req);

    try testing.expect(it.DoubleClick(10, 0, 10, 499_999));
    try testing.expect(!it.DoubleClick(10, 0, 10, 500_000));
    try testing.expect(!it.DoubleClick(10, 0, 9, 0));

    const screen = it.LockPubScreen(null).?;
    it.UnlockPubScreen(null, screen);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "IDCMP_SIZEVERIFY: sizing waits for the reply, is given up by letting go or by silence, and NEWSIZE ends it" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.up(ib);

    // At (4, 12), 56 by 26, its size gadget in the bottom right ten rows;
    // a zoom gadget at the right of its bar, flipping to 30 by 20.
    const zoom = wn.WindowBox{ .left = -1, .top = -1, .width = 30, .height = 20 };
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 4 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 56 },
        .{ .tag = wn.WA_Height, .data = 26 },
        .{ .tag = wn.WA_MinWidth, .data = 20 },
        .{ .tag = wn.WA_MinHeight, .data = 15 },
        .{ .tag = wn.WA_SizeGadget, .data = 1 },
        .{ .tag = wn.WA_Zoom, .data = @intFromPtr(&zoom) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_SIZEVERIFY | wn.IDCMP_NEWSIZE },
        .{},
    }).?;
    const wnd: *_window.Window = @ptrCast(@alignCast(w));
    var got: [4]intuition.IntuiMessage = undefined;

    // Pressed: asked, and nothing moves until the reply.
    pointerEvent(ib, ie.IECODE_LBUTTON, 55, 35);
    const asked = nextMessage(ib, w).?;
    try testing.expectEqual(wn.IDCMP_SIZEVERIFY, asked.class);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 50, 30);
    try testing.expectEqual(@as(i32, 56), wnd.width);
    ib.sys_base.ReplyMsg(&asked.msg);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 50, 30);
    try testing.expectEqual(@as(i32, 56 - 5), wnd.width);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 50, 30);
    try testing.expect(drainMessages(ib, w, &got) >= 1);
    try testing.expectEqual(wn.IDCMP_NEWSIZE, got[0].class);

    // Pressed and let go before the reply: no sizing, NEWSIZE says it is
    // over, and the late reply is freed.
    pointerEvent(ib, ie.IECODE_LBUTTON, 50, 30);
    const early = nextMessage(ib, w).?;
    pointerEvent(ib, ie.IECODE_NOBUTTON, 45, 28);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 45, 28);
    try testing.expectEqual(@as(i32, 51), wnd.width);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_NEWSIZE, got[0].class);
    ib.sys_base.ReplyMsg(&early.msg);
    tickEvent(ib);

    // No reply for three seconds: given up the same way.
    pointerEvent(ib, ie.IECODE_LBUTTON, 50, 30);
    const silent = nextMessage(ib, w).?;
    for (0..31) |_| tickEvent(ib);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_NEWSIZE, got[0].class);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 40, 28);
    try testing.expectEqual(@as(i32, 51), wnd.width);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 40, 28);
    ib.sys_base.ReplyMsg(&silent.msg);
    tickEvent(ib);

    // Answered and let go without moving: NEWSIZE all the same.
    pointerEvent(ib, ie.IECODE_LBUTTON, 50, 30);
    ib.sys_base.ReplyMsg(&nextMessage(ib, w).?.msg);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 50, 30);
    try testing.expectEqual(@as(usize, 1), drainMessages(ib, w, &got));
    try testing.expectEqual(wn.IDCMP_NEWSIZE, got[0].class);

    // The zoom gadget: asked when let go over it, zipped once answered.
    const zoom_x = 4 + wnd.width - @divTrunc(_window.zoomWidth(8, false), 2);
    click(ib, zoom_x, 14);
    const zooming = nextMessage(ib, w).?;
    try testing.expectEqual(wn.IDCMP_SIZEVERIFY, zooming.class);
    try testing.expectEqual(@as(i32, 51), wnd.width);
    ib.sys_base.ReplyMsg(&zooming.msg);
    tickEvent(ib);
    try testing.expectEqual(@as(i32, 30), wnd.width);
    try testing.expect(drainMessages(ib, w, &got) >= 1);
    try testing.expectEqual(wn.IDCMP_NEWSIZE, got[0].class);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "the busy ring: drawn at the first eighth, turned exactly at the quarters, whole between" {
    const pointer = @import("input/pointer.zig");
    const drawn = &pointer.busy_picture;
    const size = drawn.width;
    try testing.expectEqualSlices(u32, &drawn.pixels, &pointer.busy_frames[0].pixels);
    var opaque_drawn: u32 = 0;
    for (drawn.pixels) |pixel| opaque_drawn += @intFromBool(pixel != 0);
    for (pointer.busy_frames, 0..) |frame, eighth| {
        var count: u32 = 0;
        for (0..size) |y| {
            for (0..size) |x| {
                const pixel = frame.pixels[y * size + x];
                count += @intFromBool(pixel != 0);
                // A quarter turn clockwise puts the drawn (x, y) at
                // (size-1-y, x).
                const from: ?u32 = switch (eighth) {
                    2 => drawn.pixels[(size - 1 - x) * size + y],
                    4 => drawn.pixels[(size - 1 - y) * size + (size - 1 - x)],
                    6 => drawn.pixels[x * size + (size - 1 - y)],
                    else => null,
                };
                if (from) |expected| try testing.expectEqual(expected, pixel);
            }
        }
        // Between the quarters it neither loses nor gains much of itself.
        try testing.expect(count * 10 >= opaque_drawn * 9 and count * 10 <= opaque_drawn * 11);
    }
}

test "the pointer: seen once a mouse is, the active window's, busy now or after a while" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const pc = intuition.pointerclass;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.up(ib);
    const log = &display.state.log;
    const pointer = @import("input/pointer.zig");

    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 4 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 30 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    const kw: *_window.Window = @ptrCast(@alignCast(w));
    // The default picture on the board, not shown: nothing but a finger
    // has pointed yet.
    try testing.expectEqual(pointer.Kind.default, ib.pointer.kind);
    try testing.expect(log.pointer_image != null);
    try testing.expect(!log.pointer_shown);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 10, 20);
    try testing.expect(!log.pointer_shown);
    // Placed by its point, which is the arrow's top left.
    try testing.expectEqual(@as(i32, 10), log.pointer_left);
    try testing.expectEqual(@as(i32, 20), log.pointer_top);

    // A mouse: shown from the next pointer event on.
    pointer.mouseSeen(ib);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 11, 21);
    try testing.expect(log.pointer_shown);

    // A picture of the window's own: a 2 by 2 square with its point in
    // the bottom right.
    var pixels = [_]u32{ 0xFF0000FF, 0xFF0000FF, 0xFF0000FF, 0xFF0000FF };
    const picture = sdk.rtg.Surface{ .pixels = @ptrCast(&pixels), .width = 2, .height = 2, .pitch = 8, .format = .rgba32 };
    const own = it.NewObjectTagList(null, pc.POINTERCLASS, &[_]TagItem{
        .{ .tag = pc.POINTERA_BitMap, .data = @intFromPtr(&picture) },
        .{ .tag = pc.POINTERA_XOffset, .data = @bitCast(@as(isize, -1)) },
        .{ .tag = pc.POINTERA_YOffset, .data = @bitCast(@as(isize, -1)) },
        .{},
    }).?;
    it.SetWindowPointerA(w, &[_]TagItem{ .{ .tag = wn.WA_Pointer, .data = @intFromPtr(own) }, .{} });
    try testing.expectEqual(pointer.Kind.custom, ib.pointer.kind);
    try testing.expectEqual(@as(u32, 2), log.pointer_image.?.width);
    try testing.expectEqual(@as(i32, 10), log.pointer_left);
    try testing.expectEqual(@as(i32, 20), log.pointer_top);

    // Busy at once, then the default again with no tags.
    it.SetWindowPointerA(w, &[_]TagItem{ .{ .tag = wn.WA_BusyPointer, .data = 1 }, .{} });
    try testing.expectEqual(pointer.Kind.busy, ib.pointer.kind);
    // The ring's point is its middle, 8 in from its corner.
    try testing.expectEqual(@as(i32, 3), log.pointer_left);
    try testing.expectEqual(@as(i32, 13), log.pointer_top);
    // It turns an eighth on each tick.
    const was = ib.pointer.frame;
    tickEvent(ib);
    try testing.expectEqual((was + 1) % pointer.busy_turn, ib.pointer.frame);
    it.SetWindowPointerA(w, null);
    try testing.expectEqual(pointer.Kind.default, ib.pointer.kind);

    // Busy after three ticks, and a change before then calls it off.
    const delayed = [_]TagItem{ .{ .tag = wn.WA_BusyPointer, .data = 1 }, .{ .tag = wn.WA_PointerDelay, .data = 1 }, .{} };
    it.SetWindowPointerA(w, &delayed);
    tickEvent(ib);
    tickEvent(ib);
    try testing.expectEqual(pointer.Kind.default, ib.pointer.kind);
    tickEvent(ib);
    try testing.expectEqual(pointer.Kind.busy, ib.pointer.kind);
    it.SetWindowPointerA(w, null);
    it.SetWindowPointerA(w, &delayed);
    tickEvent(ib);
    it.SetWindowPointerA(w, &[_]TagItem{ .{ .tag = wn.WA_Pointer, .data = @intFromPtr(own) }, .{} });
    tickEvent(ib);
    tickEvent(ib);
    tickEvent(ib);
    try testing.expectEqual(pointer.Kind.custom, ib.pointer.kind);

    // Another window active has its own, the default; back again, this
    // one's.
    const other = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 40 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 20 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_BusyPointer, .data = 1 },
        .{},
    }).?;
    try testing.expectEqual(pointer.Kind.busy, ib.pointer.kind);
    it.ActivateWindow(w);
    try testing.expectEqual(pointer.Kind.custom, ib.pointer.kind);
    // Closing the active window makes the one active before it active
    // again, with its own.
    it.ActivateWindow(other);
    it.CloseWindow(other);
    try testing.expectEqual(pointer.Kind.custom, ib.pointer.kind);

    // Hidden: not shown while this window is active, the picture left as
    // it was; shown again with the next pointer, and hidden only here.
    const sets = log.pointer_sets;
    it.SetWindowPointerA(w, &[_]TagItem{ .{ .tag = wn.WA_HidePointer, .data = 1 }, .{ .tag = wn.WA_Pointer, .data = @intFromPtr(own) }, .{} });
    try testing.expectEqual(pointer.Kind.hidden, ib.pointer.kind);
    try testing.expect(!log.pointer_shown);
    try testing.expectEqual(sets, log.pointer_sets);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 12, 22);
    try testing.expect(!log.pointer_shown);
    const shown_there = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 40 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 20 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    try testing.expect(log.pointer_shown);
    it.ActivateWindow(w);
    try testing.expect(!log.pointer_shown);
    it.CloseWindow(shown_there);
    // Hidden after the delay, like any other change.
    it.SetWindowPointerA(w, &[_]TagItem{ .{ .tag = wn.WA_Pointer, .data = @intFromPtr(own) }, .{} });
    try testing.expect(log.pointer_shown);
    it.SetWindowPointerA(w, &[_]TagItem{ .{ .tag = wn.WA_HidePointer, .data = 1 }, .{ .tag = wn.WA_PointerDelay, .data = 1 }, .{} });
    tickEvent(ib);
    tickEvent(ib);
    try testing.expect(log.pointer_shown);
    tickEvent(ib);
    try testing.expect(!log.pointer_shown);
    it.SetWindowPointerA(w, &[_]TagItem{ .{ .tag = wn.WA_Pointer, .data = @intFromPtr(own) }, .{} });
    try testing.expectEqual(pointer.Kind.custom, ib.pointer.kind);
    try testing.expect(log.pointer_shown);

    // Disposed of: off the window, and the default up.
    it.DisposeObject(own);
    try testing.expect(kw.pointer == null);
    try testing.expectEqual(pointer.Kind.default, ib.pointer.kind);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

/// A gadget that keeps what `GM_HOVER` told it, and answers the hand.
const HoverSeen = extern struct { moves: u32, leaves: u32, x: i32, y: i32 };

fn hoverDispatch(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const cl: *Class = @ptrCast(hook);
    const ib: *IntuitionBase = @ptrFromInt(cl.user_data);
    const msg: *Msg = @ptrCast(@alignCast(message.?));
    const o: ?*Object = @ptrCast(object);
    if (msg.method_id == intuition.gadgetclass.GM_HOVER) {
        const h: *intuition.gadgetclass.GpHover = @ptrCast(@alignCast(msg));
        const seen = intuition.instData(HoverSeen, cl, o.?);
        if (h.flags & intuition.gadgetclass.GMHF_LEAVE != 0) {
            seen.leaves += 1;
        } else {
            seen.moves += 1;
        }
        seen.x = h.mouse.x;
        seen.y = h.mouse.y;
        return intuition.windows.POINTERTYPE_LINK;
    }
    if (msg.method_id == classusr.OM_NEW) {
        const made = ib.iface().SendSuperMessage(cl, o, msg);
        if (made != 0) intuition.instData(HoverSeen, cl, @ptrFromInt(made)).* = .{ .moves = 0, .leaves = 0, .x = 0, .y = 0 };
        return made;
    }
    return ib.iface().SendSuperMessage(cl, o, msg);
}

test "the pointer: the system's by name, and the one the gadget under it answers (1.124)" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.up(ib);
    const log = &display.state.log;
    const pointer = @import("input/pointer.zig");

    // A gadget told of the moves over it, a button that is not, and a
    // line of text, told of them unless made without.
    const cl = it.MakeClass(null, classusr.GADGETCLASS, null, @sizeOf(HoverSeen)).?;
    cl.dispatcher.entry = &hoverDispatch;
    cl.user_data = @intFromPtr(ib);
    const told = it.NewObjectTagList(cl, null, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 2 },
        .{ .tag = gc.GA_Top, .data = 14 },
        .{ .tag = gc.GA_Width, .data = 20 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.GA_HoverMoves, .data = 1 },
        .{},
    }).?;
    const plain = it.NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 30 },
        .{ .tag = gc.GA_Top, .data = 14 },
        .{ .tag = gc.GA_Width, .data = 20 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.GA_Previous, .data = @intFromPtr(told) },
        .{},
    }).?;
    const field = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 2 },
        .{ .tag = gc.GA_Top, .data = 26 },
        .{ .tag = gc.GA_Width, .data = 50 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.STRINGA_MaxChars, .data = 16 },
        .{ .tag = gc.GA_Previous, .data = @intFromPtr(plain) },
        .{},
    }).?;
    const quiet = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.STRINGA_MaxChars, .data = 4 },
        .{ .tag = gc.GA_HoverMoves, .data = 0 },
        .{},
    }).?;
    var got: usize = 9;
    _ = it.GetAttr(gc.GA_HoverMoves, field, &got);
    try testing.expectEqual(@as(usize, 1), got);
    _ = it.GetAttr(gc.GA_HoverMoves, plain, &got);
    try testing.expectEqual(@as(usize, 0), got);
    _ = it.GetAttr(gc.GA_HoverMoves, quiet, &got);
    try testing.expectEqual(@as(usize, 0), got);
    _ = it.SetAttrsTagList(quiet, &[_]TagItem{ .{ .tag = gc.GA_HoverMoves, .data = 1 }, .{} });
    _ = it.GetAttr(gc.GA_HoverMoves, quiet, &got);
    try testing.expectEqual(@as(usize, 1), got);

    // A window opened with the text pointer has it.
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 60 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(told) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_PointerType, .data = wn.POINTERTYPE_TEXT },
        .{},
    }).?;
    try testing.expectEqual(pointer.Kind.system, ib.pointer.kind);
    try testing.expectEqual(@as(u8, wn.POINTERTYPE_TEXT), ib.pointer.named);
    try testing.expectEqual(@as(u32, 9), log.pointer_image.?.width);
    // Placed by its point, the middle of the I-beam's stem.
    pointer.mouseSeen(ib);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 56, 37);
    try testing.expect(log.pointer_shown);
    try testing.expectEqual(@as(i32, 52), log.pointer_left);
    try testing.expectEqual(@as(i32, 27), log.pointer_top);

    // Another by name; busy and hidden before it; busy and none by name;
    // a number past them the arrow.
    it.SetWindowPointerA(w, &[_]TagItem{ .{ .tag = wn.WA_PointerType, .data = wn.POINTERTYPE_LINK }, .{} });
    try testing.expectEqual(@as(u8, wn.POINTERTYPE_LINK), ib.pointer.named);
    try testing.expectEqual(@as(u32, 17), log.pointer_image.?.width);
    it.SetWindowPointerA(w, &[_]TagItem{ .{ .tag = wn.WA_PointerType, .data = wn.POINTERTYPE_LINK }, .{ .tag = wn.WA_BusyPointer, .data = 1 }, .{} });
    try testing.expectEqual(pointer.Kind.busy, ib.pointer.kind);
    it.SetWindowPointerA(w, &[_]TagItem{ .{ .tag = wn.WA_PointerType, .data = wn.POINTERTYPE_BUSY }, .{} });
    try testing.expectEqual(pointer.Kind.busy, ib.pointer.kind);
    it.SetWindowPointerA(w, &[_]TagItem{ .{ .tag = wn.WA_PointerType, .data = wn.POINTERTYPE_NONE }, .{} });
    try testing.expectEqual(pointer.Kind.hidden, ib.pointer.kind);
    try testing.expect(!log.pointer_shown);
    it.SetWindowPointerA(w, &[_]TagItem{ .{ .tag = wn.WA_PointerType, .data = 99 }, .{} });
    try testing.expectEqual(pointer.Kind.default, ib.pointer.kind);
    try testing.expect(log.pointer_shown);
    // Every one of them has a picture the board takes.
    var named: u32 = 0;
    while (named < wn.POINTERTYPE_COUNT) : (named += 1) {
        it.SetWindowPointerA(w, &[_]TagItem{ .{ .tag = wn.WA_PointerType, .data = named }, .{} });
        const want: pointer.Kind = switch (named) {
            wn.POINTERTYPE_NORMAL => .default,
            wn.POINTERTYPE_BUSY => .busy,
            wn.POINTERTYPE_NONE => .hidden,
            else => .system,
        };
        try testing.expectEqual(want, ib.pointer.kind);
    }
    it.SetWindowPointerA(w, null);
    try testing.expectEqual(pointer.Kind.default, ib.pointer.kind);

    // Over the gadget that is told: each move, where in its box, and its
    // answer shown.
    const seen = intuition.instData(HoverSeen, cl, told);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 10, 18);
    try testing.expectEqual(@as(u32, 1), seen.moves);
    try testing.expectEqual(@as(i32, 8), seen.x);
    try testing.expectEqual(@as(i32, 4), seen.y);
    try testing.expectEqual(pointer.Kind.system, ib.pointer.kind);
    try testing.expectEqual(@as(u8, wn.POINTERTYPE_LINK), ib.pointer.named);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 12, 19);
    try testing.expectEqual(@as(u32, 2), seen.moves);
    try testing.expectEqual(@as(i32, 10), seen.x);
    try testing.expectEqual(@as(i32, 5), seen.y);
    // Onto the line of text: the gadget told it left, the text pointer.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 10, 30);
    try testing.expectEqual(@as(u32, 1), seen.leaves);
    try testing.expectEqual(@as(u32, 2), seen.moves);
    try testing.expectEqual(@as(u8, wn.POINTERTYPE_TEXT), ib.pointer.named);
    // Over the button the window's own again; the window's by name there,
    // the gadget's before it over the line of text.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 40, 18);
    try testing.expectEqual(pointer.Kind.default, ib.pointer.kind);
    it.SetWindowPointerA(w, &[_]TagItem{ .{ .tag = wn.WA_PointerType, .data = wn.POINTERTYPE_CROSSHAIR }, .{} });
    try testing.expectEqual(@as(u8, wn.POINTERTYPE_CROSSHAIR), ib.pointer.named);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 10, 30);
    try testing.expectEqual(@as(u8, wn.POINTERTYPE_TEXT), ib.pointer.named);
    // The window busy is busy over it too; not busy, the gadget's again.
    it.SetWindowPointerA(w, &[_]TagItem{ .{ .tag = wn.WA_BusyPointer, .data = 1 }, .{} });
    try testing.expectEqual(pointer.Kind.busy, ib.pointer.kind);
    it.SetWindowPointerA(w, &[_]TagItem{ .{ .tag = wn.WA_PointerType, .data = wn.POINTERTYPE_CROSSHAIR }, .{} });
    try testing.expectEqual(@as(u8, wn.POINTERTYPE_TEXT), ib.pointer.named);
    // Off the gadgets, the window's.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 56, 37);
    try testing.expectEqual(@as(u8, wn.POINTERTYPE_CROSSHAIR), ib.pointer.named);

    // Taken out of the window while the pointer is over it: told it left.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 10, 18);
    try testing.expectEqual(@as(u32, 3), seen.moves);
    try testing.expectEqual(@as(u8, wn.POINTERTYPE_LINK), ib.pointer.named);
    _ = it.RemoveGList(w, told, 1);
    try testing.expectEqual(@as(u32, 2), seen.leaves);
    try testing.expectEqual(@as(u8, wn.POINTERTYPE_CROSSHAIR), ib.pointer.named);
    _ = it.AddGList(w, told, 0, 1);

    // Closing the window while over it: told it left, and the arrow up.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 11, 18);
    try testing.expectEqual(@as(u32, 4), seen.moves);
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expectEqual(@as(u32, 3), seen.leaves);
    try testing.expectEqual(@as(u8, 0), ib.pointer.hover);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(told);
    it.DisposeObject(plain);
    it.DisposeObject(field);
    it.DisposeObject(quiet);
    try testing.expect(it.FreeClass(cl));
    display.down(ib);
    try tearDown(ib);
}

test "the pointer (1.129): a line of text with the input and no button held holds nothing - the pointer is the one of what is under it, held it stays the text pointer" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const gc = intuition.gadgetclass;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.up(ib);
    const pointer = @import("input/pointer.zig");

    const cl = it.MakeClass(null, classusr.GADGETCLASS, null, @sizeOf(HoverSeen)).?;
    cl.dispatcher.entry = &hoverDispatch;
    cl.user_data = @intFromPtr(ib);
    const told = it.NewObjectTagList(cl, null, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 2 },
        .{ .tag = gc.GA_Top, .data = 14 },
        .{ .tag = gc.GA_Width, .data = 20 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.GA_HoverMoves, .data = 1 },
        .{},
    }).?;
    const field = it.NewObjectTagList(null, classusr.STRGCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Left, .data = 2 },
        .{ .tag = gc.GA_Top, .data = 26 },
        .{ .tag = gc.GA_Width, .data = 50 },
        .{ .tag = gc.GA_Height, .data = 10 },
        .{ .tag = gc.STRINGA_MaxChars, .data = 16 },
        .{ .tag = gc.GA_Previous, .data = @intFromPtr(told) },
        .{},
    }).?;
    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 0 },
        .{ .tag = wn.WA_Top, .data = 0 },
        .{ .tag = wn.WA_Width, .data = 60 },
        .{ .tag = wn.WA_Height, .data = 40 },
        .{ .tag = wn.WA_Gadgets, .data = @intFromPtr(told) },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_PointerType, .data = wn.POINTERTYPE_CROSSHAIR },
        .{},
    }).?;
    pointer.mouseSeen(ib);
    const seen = intuition.instData(HoverSeen, cl, told);

    // Pressed, the line of text has the input and the text pointer.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 10, 30);
    try testing.expectEqual(@as(u8, wn.POINTERTYPE_TEXT), ib.pointer.named);
    click(ib, 10, 30);
    try testing.expect(ib.input.active == field);
    try testing.expectEqual(@as(u8, wn.POINTERTYPE_TEXT), ib.pointer.named);
    // Off it, the window's own; over the gadget told of the moves, told
    // and its hand; back over the line, the text pointer - the input
    // the line's all the while.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 56, 37);
    try testing.expectEqual(@as(u8, wn.POINTERTYPE_CROSSHAIR), ib.pointer.named);
    try testing.expect(ib.input.active == field);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 10, 18);
    try testing.expectEqual(@as(u32, 1), seen.moves);
    try testing.expectEqual(@as(u8, wn.POINTERTYPE_LINK), ib.pointer.named);
    pointerEvent(ib, ie.IECODE_NOBUTTON, 10, 30);
    try testing.expectEqual(@as(u32, 1), seen.leaves);
    try testing.expectEqual(@as(u8, wn.POINTERTYPE_TEXT), ib.pointer.named);
    try testing.expect(ib.input.active == field);
    // Pressed in it and dragged off, the button held: the text pointer
    // still, nothing else told; let go, what is under it.
    pointerEvent(ib, ie.IECODE_LBUTTON, 12, 30);
    const dragged: ie.InputEvent = .{ .class = ie.IECLASS_NEWPOINTERPOS, .code = ie.IECODE_NOBUTTON, .qualifier = ie.IEQUALIFIER_LEFTBUTTON, .x = 12, .y = 18 };
    _input.handle(ib, &dragged);
    try testing.expectEqual(@as(u8, wn.POINTERTYPE_TEXT), ib.pointer.named);
    try testing.expectEqual(@as(u32, 1), seen.moves);
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 12, 18);
    try testing.expectEqual(@as(u32, 2), seen.moves);
    try testing.expectEqual(@as(u8, wn.POINTERTYPE_LINK), ib.pointer.named);

    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, w, wn.WA_Screen));
    it.CloseWindow(w);
    try testing.expect(it.CloseScreen(screen));
    it.DisposeObject(told);
    it.DisposeObject(field);
    try testing.expect(it.FreeClass(cl));
    display.down(ib);
    try tearDown(ib);
}

test "a drag: the picture on the board following the pointer, the screen saying so, the window under the drop, flown back, ended by a close" {
    const ib = try setUp();
    defer kexec.deinit();
    const wn = intuition.windows;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const display = try Display.up(ib);
    const log = &display.state.log;

    const w = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 2 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 24 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }).?;
    const other = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Left, .data = 34 },
        .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 24 },
        .{ .tag = wn.WA_Height, .data = 20 },
        .{},
    }).?;
    pointerEvent(ib, ie.IECODE_LBUTTON, 10, 20);
    const screen: *intuition.Screen = @ptrFromInt(windowAttr(ib, other, wn.WA_Screen));
    // Whether a picture is dragged across the screen (SA_Dragging).
    var dragging: usize = 9;
    const ask = [_]TagItem{ .{ .tag = intuition.screens.SA_Dragging, .data = @intFromPtr(&dragging) }, .{} };
    it.GetScreenAttrs(screen, &ask);
    try testing.expectEqual(@as(usize, 0), dragging);

    // A four by four picture, held at its middle.
    var pixels: [16]u32 = @splat(0x00FF00FF);
    const picture = sdk.rtg.Surface{ .pixels = @ptrCast(&pixels), .width = 4, .height = 4, .pitch = 16, .format = .rgba32 };
    try testing.expect(it.BeginDrag(w, &picture, 2, 2));
    it.GetScreenAttrs(screen, &ask);
    try testing.expectEqual(@as(usize, 1), dragging);
    try testing.expectEqual(@as(u32, 4), log.overlay_image.?.width);
    try testing.expectEqual(@as(i32, 8), log.overlay_left);
    try testing.expectEqual(@as(i32, 18), log.overlay_top);
    try testing.expect(!it.BeginDrag(other, &picture, 0, 0)); // one at a time

    // It goes where the pointer goes, by itself.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 40, 25);
    try testing.expectEqual(@as(i32, 38), log.overlay_left);
    try testing.expectEqual(@as(i32, 23), log.overlay_top);
    // Let go over the other window: that is the answer, the picture gone.
    try testing.expectEqual(other, it.EndDrag(w, 0).?);
    try testing.expect(log.overlay_image == null);
    it.GetScreenAttrs(screen, &ask);
    try testing.expectEqual(@as(usize, 0), dragging);
    try testing.expect(it.EndDrag(w, 0) == null); // no drag now

    // Flown back: the last place it is put is where it began.
    try testing.expect(it.BeginDrag(w, &picture, 2, 2));
    pointerEvent(ib, ie.IECODE_NOBUTTON, 62, 38);
    try testing.expect(it.EndDrag(w, intuition.DRAGF_FLYBACK) == null); // over no window
    try testing.expectEqual(@as(i32, 38), log.overlay_left);
    try testing.expectEqual(@as(i32, 23), log.overlay_top);
    try testing.expect(log.overlay_image == null);

    // A window closed while it drags ends the drag.
    try testing.expect(it.BeginDrag(w, &picture, 0, 0));
    it.CloseWindow(w);
    try testing.expect(log.overlay_image == null);
    it.GetScreenAttrs(screen, &ask);
    try testing.expectEqual(@as(usize, 0), dragging);
    try testing.expect(it.BeginDrag(other, &picture, 0, 0));
    pointerEvent(ib, ie.IECODE_NOBUTTON, 40, 25);
    try testing.expectEqual(other, it.EndDrag(other, 0).?);
    it.CloseWindow(other);
    try testing.expect(it.CloseScreen(screen));
    display.down(ib);
    try tearDown(ib);
}

test "a screen shown scaled: the pointer counted on the display and placed on the screen as far across and down it" {
    const ib = try setUp();
    defer kexec.deinit();
    const sc = intuition.screens;
    const ie = sdk.devices.inputevent;
    const gb: *kgraphics.GraphicsBase = @ptrCast(@alignCast(ib.graphics_base));
    const rb: *sdk.interface.rtg.RtgBase = @ptrCast(@alignCast(gb.rtg_base));
    const drivers: *sdk.interface.rtgdriver.RtgDriverBase = @ptrCast(rb);
    const format = sdk.rtg.PixelFormat.rgb565;
    // A display whose planes scale, with a mode of half its size as well.
    const state = fake.add(ib.sys_base, rb) orelse return error.NoDriver;
    state.scales = true;
    const board = fake.makeDisplay(state, 64, 40, format) orelse return error.NoBoard;
    const home = rb.AllocBitMap(board, 64, 40, @intFromEnum(format), sdk.rtg.bitmaps.RTGBMF_DISPLAYABLE) orelse return error.NoBitMap;
    try testing.expectEqual(sdk.rtg.errors.RTGERR_OK, rb.ShowBitMap(board, home));
    const half_size: sdk.rtg.RtgTimings = .{ .h_active = 32, .v_active = 20 };
    const half = drivers.AddBoardMode(board, &half_size, @intFromEnum(format), 0);
    try testing.expect(half != 0);
    const tags = [_]TagItem{ .{ .tag = sc.SA_Title, .data = @intFromPtr("Scaled") }, .{} };
    const s = ib.iface().OpenScreenTagList(&tags).?;
    try testing.expectEqual(@as(usize, 64), screenAttr(ib, s, sc.SA_Width));

    // The board put in the mode of half the size under the screen: the
    // library shows the screen in it at half its size.
    const scaled: *_kscreen.Screen = @ptrCast(@alignCast(s));
    const band = [_]sdk.rtg.RtgBand{.{ .bitmap = scaled.shown }};
    try testing.expectEqual(sdk.rtg.errors.RTGERR_OK, rb.ShowBoard(board, half, &band, 1));
    try testing.expectEqual(@as(u32, 32), board.info.width);

    // A place on the display is twice as far across and down the screen:
    // display column 10 shows the screen's 20 and 21, and the pointer is
    // on the one under its middle - line 5 likewise on 11.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 10, 5);
    try testing.expectEqual(@as(i32, 10), ib.input.disp_x);
    try testing.expectEqual(@as(i32, 21), ib.input.x);
    try testing.expectEqual(@as(i32, 11), ib.input.y);
    try testing.expectEqual(@as(usize, 21), screenAttr(ib, s, sc.SA_MouseX));
    try testing.expectEqual(@as(usize, 11), screenAttr(ib, s, sc.SA_MouseY));
    const on = _input.pointerOn(ib, scaled);
    try testing.expectEqual(@as(i32, 21), on.x);
    try testing.expectEqual(@as(i32, 11), on.y);
    // The display's last pixel is on the screen's last.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 31, 19);
    try testing.expectEqual(@as(i32, 63), ib.input.x);
    try testing.expectEqual(@as(i32, 39), ib.input.y);
    // Pulled down, its bar stays on the glass in the lines it is shown in.
    try testing.expectEqual(20 - @divFloor(scaled.bar_height + 1, 2), _kscreen.lowestTop(scaled));

    try testing.expect(ib.iface().CloseScreen(s));
    rb.FreeBitMap(home);
    _ = fake.remove(state);
}

test "a display put in a mode of another width under its screens: one pulled down moves with its band, by the ratio of the widths" {
    const ib = try setUp();
    defer kexec.deinit();
    const sc = intuition.screens;
    const ie = sdk.devices.inputevent;
    const gb: *kgraphics.GraphicsBase = @ptrCast(@alignCast(ib.graphics_base));
    const rb: *sdk.interface.rtg.RtgBase = @ptrCast(@alignCast(gb.rtg_base));
    const drivers: *sdk.interface.rtgdriver.RtgDriverBase = @ptrCast(rb);
    const format = sdk.rtg.PixelFormat.rgb565;
    // A display whose planes scale, with a mode of half its width as well.
    const state = fake.add(ib.sys_base, rb) orelse return error.NoDriver;
    state.scales = true;
    const board = fake.makeDisplay(state, 64, 40, format) orelse return error.NoBoard;
    const home = rb.AllocBitMap(board, 64, 40, @intFromEnum(format), sdk.rtg.bitmaps.RTGBMF_DISPLAYABLE) orelse return error.NoBitMap;
    try testing.expectEqual(sdk.rtg.errors.RTGERR_OK, rb.ShowBitMap(board, home));
    const whole = board.info.mode_id;
    const half_size: sdk.rtg.RtgTimings = .{ .h_active = 32, .v_active = 20 };
    const half = drivers.AddBoardMode(board, &half_size, @intFromEnum(format), 0);
    try testing.expect(half != 0);

    // A screen behind, and one in front of it pulled down to the
    // display's middle.
    const behind_tags = [_]TagItem{ .{ .tag = sc.SA_Title, .data = @intFromPtr("Behind") }, .{} };
    const behind = ib.iface().OpenScreenTagList(&behind_tags).?;
    const front_tags = [_]TagItem{ .{ .tag = sc.SA_Title, .data = @intFromPtr("Front") }, .{} };
    const front = ib.iface().OpenScreenTagList(&front_tags).?;
    const back: *_kscreen.Screen = @ptrCast(@alignCast(behind));
    const pulled: *_kscreen.Screen = @ptrCast(@alignCast(front));
    _kscreen.moveTo(ib, pulled, 20);
    try testing.expectEqual(@as(i32, 20), pulled.top);

    // The board put in the mode of half the width as rtg.library puts it
    // there for a monitor without its mode: each band from the line it
    // started at as the widths are.
    const narrower = [_]sdk.rtg.RtgBand{
        .{ .bitmap = back.shown, .line = 0, .origin = 0 },
        .{ .bitmap = pulled.shown, .line = 10, .origin = 10 },
    };
    try testing.expectEqual(sdk.rtg.errors.RTGERR_OK, rb.ShowBoard(board, half, &narrower, narrower.len));
    // Told the boards changed, intuition moves the top with its band, and
    // lays the display out again as the library moved it.
    const shows = state.log.shown;
    _follow.follow(ib);
    try testing.expectEqual(@as(i32, 10), pulled.top);
    try testing.expectEqual(@as(i32, 0), back.top);
    try testing.expectEqual(shows + 1, state.log.shown);
    try testing.expectEqual(@as(u32, 2), state.log.band_count);
    try testing.expectEqual(@as(u32, 10), state.log.bands[1].line);
    try testing.expectEqual(@as(?*_kscreen.Screen, back), _kscreen.screenAtLine(ib, _kscreen.displayOf(ib, board).?, 9));
    try testing.expectEqual(@as(?*_kscreen.Screen, pulled), _kscreen.screenAtLine(ib, _kscreen.displayOf(ib, board).?, 10));
    // The pointer two lines below its top edge is on it: display line 2
    // of it shows its rows 4 and 5, column 5 its 10 and 11.
    pointerEvent(ib, ie.IECODE_NOBUTTON, 5, 12);
    try testing.expectEqual(@as(i32, 11), ib.input.x);
    try testing.expectEqual(@as(i32, 5), ib.input.y);
    // Told again with nothing changed, it moves nothing and shows nothing.
    _follow.follow(ib);
    try testing.expectEqual(@as(i32, 10), pulled.top);
    try testing.expectEqual(shows + 1, state.log.shown);

    // Back in the whole width: back where it was.
    const wider = [_]sdk.rtg.RtgBand{
        .{ .bitmap = back.shown, .line = 0, .origin = 0 },
        .{ .bitmap = pulled.shown, .line = 20, .origin = 20 },
    };
    try testing.expectEqual(sdk.rtg.errors.RTGERR_OK, rb.ShowBoard(board, whole, &wider, wider.len));
    _follow.follow(ib);
    try testing.expectEqual(@as(i32, 20), pulled.top);

    try testing.expect(ib.iface().CloseScreen(front));
    try testing.expect(ib.iface().CloseScreen(behind));
    rb.FreeBitMap(home);
    _ = fake.remove(state);
}

test "two displays: a screen the first board has no room for stays on its own, each display with its own front, bands and alert" {
    const ib = try setUp();
    defer kexec.deinit();
    const sc = intuition.screens;
    const it = ib.iface();
    const gb: *kgraphics.GraphicsBase = @ptrCast(@alignCast(ib.graphics_base));
    const rb: *sdk.interface.rtg.RtgBase = @ptrCast(@alignCast(gb.rtg_base));
    const format = sdk.rtg.PixelFormat.rgb565;

    // A screen on the only display, drawing in the buffer it shows.
    const here = try Display.up(ib);
    const old = it.OpenScreenTagList(&[_]TagItem{ .{ .tag = sc.SA_Title, .data = @intFromPtr("Old") }, .{} }).?;
    const kept: *_kscreen.Screen = @ptrCast(@alignCast(old));

    // A board whose display memory is the system's, with room for the
    // picture it shows and a band's row and not for another screen, made
    // the first: the screen's buffer cannot go there, so the screen stays
    // on its display, shown again, and the first board keeps its picture.
    const state = here.state;
    state.system_memory = true;
    state.region_size = 8 * 1024;
    const board = fake.makeDisplay(state, 64, 40, format) orelse return error.NoBoard;
    state.system_memory = false;
    state.region_size = state.region_bytes;
    const home = rb.AllocBitMap(board, 64, 40, @intFromEnum(format), sdk.rtg.bitmaps.RTGBMF_DISPLAYABLE) orelse return error.NoBitMap;
    try testing.expectEqual(sdk.rtg.errors.RTGERR_OK, rb.ShowBitMap(board, home));
    const line: sdk.rtg.RtgSettings = .{ .flags = sdk.rtg.settings.RTGSET_FIRST };
    try testing.expectEqual(sdk.rtg.errors.RTGERR_OK, rb.SetBoardSettings(board, &line));
    try testing.expectEqual(board, rb.NextBoard(null).?);
    _follow.follow(ib);
    try testing.expectEqual(here.board, kept.display.board);
    try testing.expectEqual(kept.bitmap, here.board.showing.?);
    try testing.expect(_kscreen.displayOf(ib, board) == null);
    try testing.expectEqual(home, board.showing.?);

    // A screen opened on the first board: a display of its own, drawing
    // in the picture the board showed.
    const new = it.OpenScreenTagList(&[_]TagItem{
        .{ .tag = sc.SA_Title, .data = @intFromPtr("New") },
        .{ .tag = sc.SA_Board, .data = @intFromPtr(board) },
        .{},
    }).?;
    const opened: *_kscreen.Screen = @ptrCast(@alignCast(new));
    const there = _kscreen.displayOf(ib, board).?;
    const own = _kscreen.displayOf(ib, here.board).?;
    try testing.expectEqual(there, opened.display);
    try testing.expectEqual(home, there.home);
    try testing.expectEqual(own, kept.display);
    // Each display shows its own front screen.
    try testing.expectEqual(opened, _kscreen.frontOn(ib, there).?);
    try testing.expectEqual(kept, _kscreen.frontOn(ib, own).?);
    try testing.expectEqual(opened.bitmap, board.showing.?);
    try testing.expectEqual(kept.bitmap, here.board.showing.?);

    // Pulled down, a screen puts its own display in bands, not the other.
    try testing.expect(!bandedOn(ib, here.board));
    _kscreen.moveTo(ib, opened, 20);
    try testing.expect(bandedOn(ib, board));
    try testing.expect(!bandedOn(ib, here.board));
    try testing.expectEqual(kept.bitmap, here.board.showing.?);

    // An alert holds its own display alone: what changes there waits for
    // it to come down, the other display shows its changes at once.
    ib.alert = .{ .active = true, .half = 32, .board = board };
    _kscreen.moveTo(ib, opened, 0);
    try testing.expect(bandedOn(ib, board));
    _kscreen.moveTo(ib, kept, 10);
    try testing.expect(bandedOn(ib, here.board));
    ib.alert = .{};
    _kscreen.showFront(ib, there);
    try testing.expect(!bandedOn(ib, board));
    try testing.expectEqual(opened.bitmap, board.showing.?);
    _kscreen.moveTo(ib, kept, 0);
    try testing.expectEqual(kept.bitmap, here.board.showing.?);

    // A screen brought to the front of one display leaves the other as it
    // is, and so does an alert shown on the front screen's display.
    it.ScreenToFront(old);
    try testing.expectEqual(opened.bitmap, board.showing.?);
    try testing.expect(!it.TimedDisplayAlert(exec.AT_Recovery, "Out of time", 20, 3));
    try testing.expect(!ib.alert.active);
    try testing.expectEqual(kept.bitmap, here.board.showing.?);
    try testing.expectEqual(opened.bitmap, board.showing.?);

    // Each display goes with its last screen, its board left showing the
    // picture it was brought up with.
    try testing.expect(it.CloseScreen(new));
    try testing.expect(_kscreen.displayOf(ib, board) == null);
    try testing.expectEqual(home, board.showing.?);
    try testing.expect(it.CloseScreen(old));
    try testing.expect(_kscreen.displayOf(ib, here.board) == null);
    // The settings line taken away: rtg.library keeps it past its board.
    const none: sdk.rtg.RtgSettings = .{};
    try testing.expectEqual(sdk.rtg.errors.RTGERR_OK, rb.SetBoardSettings(board, &none));
    rb.FreeBitMap(home);
    here.down(ib);
    try tearDown(ib);
}

test "screens: opened on the board named, put in the mode asked for where first, else on the pointer's display" {
    const ib = try setUp();
    defer kexec.deinit();
    const sc = intuition.screens;
    const it = ib.iface();
    const gb: *kgraphics.GraphicsBase = @ptrCast(@alignCast(ib.graphics_base));
    const rb: *sdk.interface.rtg.RtgBase = @ptrCast(@alignCast(gb.rtg_base));
    const drivers: *sdk.interface.rtgdriver.RtgDriverBase = @ptrCast(rb);
    const format = sdk.rtg.PixelFormat.rgb565;
    const any = sdk.rtg.RTG_ANY;

    // The desktop on the first board.
    const here = try Display.up(ib);
    const desk = it.OpenScreenTagList(&[_]TagItem{ .{ .tag = sc.SA_Title, .data = @intFromPtr("Desk") }, .{} }).?;
    const desktop: *_kscreen.Screen = @ptrCast(@alignCast(desk));
    try testing.expectEqual(@intFromPtr(here.board), screenAttr(ib, desk, sc.SA_Board));

    // A second board that shows nothing, its display memory the system's,
    // with a smaller mode beside its own that its settings line names.
    const state = here.state;
    state.system_memory = true;
    state.region_size = 16 * 1024;
    const board = fake.makeDisplay(state, 64, 40, format) orelse return error.NoBoard;
    state.system_memory = false;
    state.region_size = state.region_bytes;
    const whole = rb.FindBoardMode(board, 64, 40, any, any);
    try testing.expect(whole != 0);
    const small_size: sdk.rtg.RtgTimings = .{ .h_active = 48, .v_active = 32 };
    const small = drivers.AddBoardMode(board, &small_size, @intFromEnum(format), 0);
    try testing.expect(small != 0);
    const line: sdk.rtg.RtgSettings = .{ .flags = sdk.rtg.RTGSET_MODE, .mode_width = 48, .mode_height = 32 };
    try testing.expectEqual(sdk.rtg.errors.RTGERR_OK, rb.SetBoardSettings(board, &line));
    try testing.expect(rb.BoardDisplayBitMap(board) == null);
    const name = board.info.name.?;

    // Named, it is lit in its settings line's mode; the desktop's display
    // goes on showing the desktop.
    var why: u32 = 0;
    const lit = it.OpenScreenTagList(&[_]TagItem{
        .{ .tag = sc.SA_Title, .data = @intFromPtr("Lit") },
        .{ .tag = sc.SA_BoardName, .data = @intFromPtr(name) },
        .{ .tag = sc.SA_ErrorCode, .data = @intFromPtr(&why) },
        .{},
    }).?;
    const on_it: *_kscreen.Screen = @ptrCast(@alignCast(lit));
    try testing.expectEqual(@intFromPtr(board), screenAttr(ib, lit, sc.SA_Board));
    try testing.expectEqual(@intFromPtr(name), screenAttr(ib, lit, sc.SA_BoardName));
    try testing.expectEqual(@as(usize, small), screenAttr(ib, lit, sc.SA_BoardMode));
    try testing.expectEqual(@as(usize, 48), screenAttr(ib, lit, sc.SA_Width));
    try testing.expectEqual(@as(usize, 32), screenAttr(ib, lit, sc.SA_Height));
    try testing.expectEqual(on_it.bitmap, board.showing.?);
    try testing.expectEqual(desktop.bitmap, here.board.showing.?);

    // A later screen there opens in the board's mode, whatever it asks.
    const second = it.OpenScreenTagList(&[_]TagItem{
        .{ .tag = sc.SA_Board, .data = @intFromPtr(board) },
        .{ .tag = sc.SA_BoardMode, .data = whole },
        .{},
    }).?;
    try testing.expectEqual(@as(usize, small), screenAttr(ib, second, sc.SA_BoardMode));
    try testing.expectEqual(@as(usize, 48), screenAttr(ib, second, sc.SA_Width));
    try testing.expect(it.CloseScreen(second));

    // A mode the board has not got, a name no board has, and an address
    // that is no board of the library's.
    try testing.expect(it.OpenScreenTagList(&[_]TagItem{
        .{ .tag = sc.SA_Board, .data = @intFromPtr(board) },
        .{ .tag = sc.SA_BoardMode, .data = 0x7777 },
        .{ .tag = sc.SA_ErrorCode, .data = @intFromPtr(&why) },
        .{},
    }) == null);
    try testing.expectEqual(sc.OSERR_UNKNOWNMODE, why);
    try testing.expect(it.OpenScreenTagList(&[_]TagItem{
        .{ .tag = sc.SA_BoardName, .data = @intFromPtr("nowhere.0") },
        .{ .tag = sc.SA_ErrorCode, .data = @intFromPtr(&why) },
        .{},
    }) == null);
    try testing.expectEqual(sc.OSERR_NOMONITOR, why);
    const stranger: u64 = 0;
    try testing.expect(it.OpenScreenTagList(&[_]TagItem{
        .{ .tag = sc.SA_Board, .data = @intFromPtr(&stranger) },
        .{ .tag = sc.SA_ErrorCode, .data = @intFromPtr(&why) },
        .{},
    }) == null);
    try testing.expectEqual(sc.OSERR_NOMONITOR, why);

    // With no board named, the display the pointer is on: the first on
    // the desk until a pointer event names another, whatever screen is in
    // front of the others.
    const plain = it.OpenScreenTagList(&[_]TagItem{.{}}).?;
    try testing.expectEqual(@intFromPtr(here.board), screenAttr(ib, plain, sc.SA_Board));
    try testing.expect(it.CloseScreen(plain));
    it.ScreenToFront(desk);
    const ie = sdk.devices.inputevent;
    _input.handle(ib, &.{ .class = ie.IECLASS_NEWPOINTERPOS, .code = ie.IECODE_NOBUTTON, .x = 4, .y = 4, .address = board });
    const beside = it.OpenScreenTagList(&[_]TagItem{.{}}).?;
    try testing.expectEqual(@intFromPtr(board), screenAttr(ib, beside, sc.SA_Board));
    try testing.expect(it.CloseScreen(beside));

    // With its last screen closed, a display goes; the board goes on
    // showing the black picture it was lit with.
    try testing.expect(it.CloseScreen(lit));
    try testing.expect(_kscreen.displayOf(ib, board) == null);
    try testing.expectEqual(@as(u32, 48), rb.BoardDisplayBitMap(board).?.width);

    // The first screen on a board that shows a picture puts it in the mode
    // asked for, on a picture made again in that mode.
    const asked = it.OpenScreenTagList(&[_]TagItem{
        .{ .tag = sc.SA_Board, .data = @intFromPtr(board) },
        .{ .tag = sc.SA_BoardMode, .data = whole },
        .{},
    }).?;
    try testing.expectEqual(@as(usize, whole), screenAttr(ib, asked, sc.SA_BoardMode));
    try testing.expectEqual(@as(usize, 64), screenAttr(ib, asked, sc.SA_Width));
    try testing.expectEqual(@as(usize, 40), screenAttr(ib, asked, sc.SA_Height));
    try testing.expect(it.CloseScreen(asked));
    try testing.expect(it.CloseScreen(desk));

    // What the test made, given back: the settings line, and the picture
    // the board was left showing.
    const none: sdk.rtg.RtgSettings = .{};
    try testing.expectEqual(sdk.rtg.errors.RTGERR_OK, rb.SetBoardSettings(board, &none));
    rb.FreeBitMap(rb.BoardDisplayBitMap(board).?);
    here.down(ib);
    try tearDown(ib);
}

test "the pointer across two displays: on past the edge they meet at, held with a button down or a picture dragged, the screen under it and its picture there" {
    const ib = try setUp();
    defer kexec.deinit();
    const sc = intuition.screens;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const gb: *kgraphics.GraphicsBase = @ptrCast(@alignCast(ib.graphics_base));
    const rb: *sdk.interface.rtg.RtgBase = @ptrCast(@alignCast(gb.rtg_base));
    const format = sdk.rtg.PixelFormat.rgb565;

    // A screen on the first board, one on a second board.
    const here = try Display.up(ib);
    const desk = it.OpenScreenTagList(&[_]TagItem{ .{ .tag = sc.SA_Title, .data = @intFromPtr("Desk") }, .{} }).?;
    const state = here.state;
    state.system_memory = true;
    state.region_size = 16 * 1024;
    const board = fake.makeDisplay(state, 48, 32, format) orelse return error.NoBoard;
    state.system_memory = false;
    state.region_size = state.region_bytes;
    const other = it.OpenScreenTagList(&[_]TagItem{ .{ .tag = sc.SA_Board, .data = @intFromPtr(board) }, .{} }).?;
    const beside: *_kscreen.Screen = @ptrCast(@alignCast(other));

    // The desk: the first board's display at the left, the second's
    // beside it, their tops in line.
    const width: i32 = @intCast(here.board.info.width);
    try testing.expectEqual(@as(u32, 2), ib.desk.count);
    try testing.expectEqual(here.board, ib.desk.places[0].board.?);
    try testing.expectEqual(board, ib.desk.places[1].board.?);
    try testing.expectEqual(width, ib.desk.places[1].left);
    try testing.expectEqual(@as(i32, 0), ib.desk.places[1].top);

    // The pointer starts on the first display. A move past its right edge
    // goes on to the second, as far as it went, and the position names
    // that board.
    const st = &ib.input;
    var move: ie.InputEvent = .{ .class = ie.IECLASS_RAWMOUSE, .code = ie.IECODE_NOBUTTON, .qualifier = ie.IEQUALIFIER_RELATIVEMOUSE, .x = width - 1, .y = 10 };
    var at = _input.relativeMove(ib, st, &move);
    try testing.expectEqual(here.board, st.mouse_board.?);
    try testing.expectEqual(width - 1, at.x);
    move.x = 5;
    move.y = 0;
    at = _input.relativeMove(ib, st, &move);
    try testing.expectEqual(board, st.mouse_board.?);
    try testing.expectEqual(@as(i32, 4), at.x);
    try testing.expectEqual(@as(i32, 10), at.y);
    try testing.expectEqual(@as(?*anyopaque, board), at.address);

    // Intuition's task takes it: the screen under the pointer is the
    // second display's, which is the front screen now, and the pointer's
    // picture is on its board. A screen on the first display has the
    // pointer counted across the desk: as far right of its edge as it is.
    _input.handle(ib, &at);
    try testing.expectEqual(beside, _input.screenUnder(ib).?);
    try testing.expectEqual(other, it.FrontScreen().?);
    try testing.expectEqual(board, ib.pointer.board.?);
    try testing.expectEqual(@as(usize, 4), screenAttr(ib, other, sc.SA_MouseX));
    try testing.expectEqual(@as(usize, @intCast(width + 4)), screenAttr(ib, desk, sc.SA_MouseX));
    try testing.expectEqual(@as(usize, 10), screenAttr(ib, desk, sc.SA_MouseY));

    // With a button held it stays on its display; let go, the same move
    // goes back across.
    move = .{ .class = ie.IECLASS_RAWMOUSE, .code = ie.IECODE_NOBUTTON, .qualifier = ie.IEQUALIFIER_RELATIVEMOUSE | ie.IEQUALIFIER_LEFTBUTTON, .x = -10 };
    at = _input.relativeMove(ib, st, &move);
    try testing.expectEqual(board, st.mouse_board.?);
    try testing.expectEqual(@as(i32, 0), at.x);
    move.qualifier = ie.IEQUALIFIER_RELATIVEMOUSE;
    at = _input.relativeMove(ib, st, &move);
    try testing.expectEqual(here.board, st.mouse_board.?);
    try testing.expectEqual(width - 10, at.x);

    // A tablet is spread over the display the pointer is on; a place given
    // with a board on the desk puts the pointer on that board.
    const tablet: ie.InputEvent = .{ .class = ie.IECLASS_NEWPOINTERPOS, .subclass = ie.IESUBCLASS_TABLET, .code = ie.IECODE_NOBUTTON, .x = ie.IETABLET_MAX, .y = ie.IETABLET_MAX };
    at = _input.tabletMove(ib, st, &tablet);
    try testing.expectEqual(width - 1, at.x);
    var put: ie.InputEvent = .{ .class = ie.IECLASS_NEWPOINTERPOS, .code = ie.IECODE_NOBUTTON, .x = 3, .y = 3, .address = board };
    _input.placeAt(ib, st, &put);
    try testing.expectEqual(board, st.mouse_board.?);
    at = _input.tabletMove(ib, st, &tablet);
    try testing.expectEqual(@as(i32, 47), at.x);
    try testing.expectEqual(@as(i32, 31), at.y);

    // A picture dragged keeps it on its display too.
    ib.drag.board = board;
    move = .{ .class = ie.IECLASS_RAWMOUSE, .code = ie.IECODE_NOBUTTON, .qualifier = ie.IEQUALIFIER_RELATIVEMOUSE, .x = -100 };
    at = _input.relativeMove(ib, st, &move);
    try testing.expectEqual(board, st.mouse_board.?);
    try testing.expectEqual(@as(i32, 0), at.x);
    ib.drag.board = null;

    // The second display's last screen closed: off the desk, and the
    // pointer's picture back on the first board; the next move is there.
    try testing.expect(it.CloseScreen(other));
    try testing.expectEqual(@as(u32, 1), ib.desk.count);
    try testing.expectEqual(here.board, ib.pointer.board.?);
    move.x = 1;
    at = _input.relativeMove(ib, st, &move);
    try testing.expectEqual(here.board, st.mouse_board.?);
    try testing.expectEqual(@as(i32, 1), at.x);

    try testing.expect(it.CloseScreen(desk));
    rb.FreeBitMap(rb.BoardDisplayBitMap(board).?);
    here.down(ib);
    try tearDown(ib);
}

test "depth on each display: to front, to back and pulled down within its own, the other display as it is" {
    const ib = try setUp();
    defer kexec.deinit();
    const sc = intuition.screens;
    const it = ib.iface();
    const gb: *kgraphics.GraphicsBase = @ptrCast(@alignCast(ib.graphics_base));
    const rb: *sdk.interface.rtg.RtgBase = @ptrCast(@alignCast(gb.rtg_base));
    const format = sdk.rtg.PixelFormat.rgb565;

    // A screen on the first board, two on a second one.
    const here = try Display.up(ib);
    const desk = it.OpenScreenTagList(&[_]TagItem{ .{ .tag = sc.SA_Title, .data = @intFromPtr("Desk") }, .{} }).?;
    const desktop: *_kscreen.Screen = @ptrCast(@alignCast(desk));
    const state = here.state;
    state.system_memory = true;
    state.region_size = 16 * 1024;
    const board = fake.makeDisplay(state, 48, 32, format) orelse return error.NoBoard;
    state.system_memory = false;
    state.region_size = state.region_bytes;
    const on_board = [_]TagItem{ .{ .tag = sc.SA_Board, .data = @intFromPtr(board) }, .{} };
    const back = it.OpenScreenTagList(&on_board).?;
    const front = it.OpenScreenTagList(&on_board).?;
    const behind: *_kscreen.Screen = @ptrCast(@alignCast(back));
    const ahead: *_kscreen.Screen = @ptrCast(@alignCast(front));
    const there = _kscreen.displayOf(ib, board).?;
    try testing.expectEqual(ahead.bitmap, board.showing.?);
    try testing.expectEqual(desktop.bitmap, here.board.showing.?);

    // To the back of its display: the one behind it is shown there; the
    // desktop's display is left as it is.
    it.ScreenToBack(front);
    try testing.expectEqual(behind, _kscreen.frontOn(ib, there).?);
    try testing.expectEqual(behind.bitmap, board.showing.?);
    try testing.expectEqual(desktop.bitmap, here.board.showing.?);
    // And to its front again, by ScreenDepth as the depth gadget does it.
    it.ScreenDepth(front, sc.SDEPTH_TOFRONT);
    try testing.expectEqual(ahead, _kscreen.frontOn(ib, there).?);
    try testing.expectEqual(ahead.bitmap, board.showing.?);
    try testing.expectEqual(desktop.bitmap, here.board.showing.?);

    // The desktop to the front: it was its display's front already, and
    // the other display keeps its own.
    it.ScreenToFront(desk);
    try testing.expectEqual(desktop, _kscreen.frontOn(ib, _kscreen.displayOf(ib, here.board).?).?);
    try testing.expectEqual(ahead, _kscreen.frontOn(ib, there).?);
    try testing.expectEqual(ahead.bitmap, board.showing.?);
    try testing.expectEqual(desktop.bitmap, here.board.showing.?);

    // Pulled down, the front screen shows the one behind it above it, on
    // its display alone.
    _kscreen.moveTo(ib, ahead, 16);
    try testing.expect(bandedOn(ib, board));
    try testing.expect(!bandedOn(ib, here.board));
    try testing.expectEqual(behind, _kscreen.screenAtLine(ib, there, 15).?);
    try testing.expectEqual(ahead, _kscreen.screenAtLine(ib, there, 16).?);
    try testing.expectEqual(desktop.bitmap, here.board.showing.?);
    _kscreen.moveTo(ib, ahead, 0);
    try testing.expect(!bandedOn(ib, board));
    try testing.expectEqual(ahead.bitmap, board.showing.?);

    try testing.expect(it.CloseScreen(front));
    try testing.expect(it.CloseScreen(back));
    try testing.expect(it.CloseScreen(desk));
    rb.FreeBitMap(rb.BoardDisplayBitMap(board).?);
    here.down(ib);
    try tearDown(ib);
}

test "a change of the boards: a second board keeps its screens, the desktop follows the first board, a board that goes gives its screens to the first" {
    const ib = try setUp();
    defer kexec.deinit();
    const sc = intuition.screens;
    const it = ib.iface();
    const gb: *kgraphics.GraphicsBase = @ptrCast(@alignCast(ib.graphics_base));
    const rb: *sdk.interface.rtg.RtgBase = @ptrCast(@alignCast(gb.rtg_base));
    const format = sdk.rtg.PixelFormat.rgb565;

    // The desktop on the first board, drawing in the buffer it shows; a
    // screen on a second board, drawing in the first picture it was lit
    // with.
    const here = try Display.up(ib);
    const desk = it.OpenScreenTagList(&[_]TagItem{ .{ .tag = sc.SA_Title, .data = @intFromPtr("Desk") }, .{} }).?;
    const desktop: *_kscreen.Screen = @ptrCast(@alignCast(desk));
    try testing.expectEqual(here.board, ib.first_board.?);
    const state = here.state;
    state.system_memory = true;
    state.region_size = 24 * 1024;
    const board = fake.makeDisplay(state, 48, 32, format) orelse return error.NoBoard;
    const device = state.devices[state.device_count - 1].?;
    state.system_memory = false;
    state.region_size = state.region_bytes;
    const other = it.OpenScreenTagList(&[_]TagItem{ .{ .tag = sc.SA_Board, .data = @intFromPtr(board) }, .{} }).?;
    const beside: *_kscreen.Screen = @ptrCast(@alignCast(other));
    const lit = rb.BoardDisplayBitMap(board).?;
    try testing.expectEqual(lit, beside.bitmap);
    try testing.expectEqual(here.board, ib.first_board.?);

    // Something of the boards changed that is neither - a mode set, a
    // monitor come or gone: each display keeps its screens, and shows
    // them.
    _follow.follow(ib);
    try testing.expectEqual(here.board, desktop.display.board);
    try testing.expectEqual(board, beside.display.board);
    try testing.expectEqual(desktop.bitmap, here.board.showing.?);
    try testing.expectEqual(lit, board.showing.?);
    try testing.expectEqual(@as(u32, 2), ib.desk.count);

    // The second board made the first: the desktop goes with it, made
    // again in the size of the screen that is there - which stays in
    // front - in a buffer of its own, the board's picture being that
    // screen's. The old board shows its picture, black, and is off the
    // desk.
    const line: sdk.rtg.RtgSettings = .{ .flags = sdk.rtg.settings.RTGSET_FIRST };
    try testing.expectEqual(sdk.rtg.errors.RTGERR_OK, rb.SetBoardSettings(board, &line));
    _follow.follow(ib);
    try testing.expectEqual(board, ib.first_board.?);
    try testing.expectEqual(board, desktop.display.board);
    try testing.expectEqual(board, beside.display.board);
    try testing.expectEqual(@as(i32, 48), desktop.width);
    try testing.expectEqual(@as(i32, 32), desktop.height);
    try testing.expect(desktop.own_bitmap);
    try testing.expectEqual(@as(?*anyopaque, @ptrCast(board)), desktop.bitmap.board);
    try testing.expectEqual(beside, _kscreen.frontOn(ib, beside.display).?);
    try testing.expect(_kscreen.displayOf(ib, here.board) == null);
    try testing.expectEqual(here.bitmap, here.board.showing.?);
    try testing.expectEqual(@as(u16, 0), here.pixel(32, 20));
    try testing.expectEqual(@as(u32, 1), ib.desk.count);
    try testing.expectEqual(board, ib.desk.places[0].board.?);

    // Its device gone: both its screens go to the first board there is,
    // as they are - it has no screen of its own to keep the mode of - on
    // a display whose home is the picture it shows.
    fake.removeDevice(state, device);
    try testing.expect(board.info.flags & sdk.rtg.boards.RTGBF_GONE != 0);
    _follow.follow(ib);
    try testing.expectEqual(here.board, ib.first_board.?);
    try testing.expectEqual(here.board, desktop.display.board);
    try testing.expectEqual(here.board, beside.display.board);
    try testing.expect(_kscreen.displayOf(ib, board) == null);
    try testing.expectEqual(here.bitmap, beside.display.home);
    try testing.expectEqual(@as(u32, 1), ib.desk.count);
    try testing.expectEqual(here.board, ib.desk.places[0].board.?);

    // Both draw in buffers of their own now, which go as they close; the
    // home stays the board's, to be freed here.
    try testing.expect(desktop.own_bitmap);
    try testing.expect(beside.own_bitmap);
    try testing.expectEqual(lit, beside.bitmap);
    try testing.expect(it.CloseScreen(other));
    try testing.expect(it.CloseScreen(desk));
    const none: sdk.rtg.RtgSettings = .{};
    try testing.expectEqual(sdk.rtg.errors.RTGERR_OK, rb.SetBoardSettings(board, &none));
    here.down(ib);
    try tearDown(ib);
}

/// A pixel of what a board shows, in a 16-bit format.
fn shownPixel(board: *sdk.rtg.RtgBoard, x: usize, y: usize) u16 {
    const shown = board.showing.?;
    const row = shown.pixels.? + y * shown.pitch;
    return @as([*]const u16, @ptrCast(@alignCast(row)))[x];
}

test "ScreenToBoard: a screen to another monitor and back, made again in its size, its windows laid out, its buffers following; refused while held, onto another format, a board gone" {
    const ib = try setUp();
    defer kexec.deinit();
    const sc = intuition.screens;
    const wn = intuition.windows;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const gb: *kgraphics.GraphicsBase = @ptrCast(@alignCast(ib.graphics_base));
    const rb: *sdk.interface.rtg.RtgBase = @ptrCast(@alignCast(gb.rtg_base));
    const format = sdk.rtg.PixelFormat.rgb565;

    // The desktop, 64 by 40 with an 11-row bar, drawing in the buffer its
    // display shows; on it a backdrop under the bar, a window in the
    // bottom right corner, and one in the middle with something drawn.
    const here = try Display.up(ib);
    const desk = it.OpenScreenTagList(&[_]TagItem{ .{ .tag = sc.SA_Title, .data = @intFromPtr("Desk") }, .{} }).?;
    const desktop: *_kscreen.Screen = @ptrCast(@alignCast(desk));
    try testing.expectEqual(@as(i32, 11), desktop.bar_height);
    const on_desk: TagItem = .{ .tag = wn.WA_CustomScreen, .data = @intFromPtr(desk) };
    const told: TagItem = .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_NEWSIZE | wn.IDCMP_CHANGEWINDOW };
    const span = it.OpenWindowTagList(&[_]TagItem{
        on_desk,                               .{ .tag = wn.WA_Top, .data = 11 },
        .{ .tag = wn.WA_Width, .data = 64 },   .{ .tag = wn.WA_Height, .data = 29 },
        .{ .tag = wn.WA_Backdrop, .data = 1 }, .{ .tag = wn.WA_Borderless, .data = 1 },
        told,                                  .{},
    }).?;
    const corner = it.OpenWindowTagList(&[_]TagItem{
        on_desk,                             .{ .tag = wn.WA_Left, .data = 54 },
        .{ .tag = wn.WA_Top, .data = 34 },   .{ .tag = wn.WA_Width, .data = 10 },
        .{ .tag = wn.WA_Height, .data = 6 }, .{ .tag = wn.WA_Borderless, .data = 1 },
        .{},
    }).?;
    const middle = it.OpenWindowTagList(&[_]TagItem{
        on_desk,                                   .{ .tag = wn.WA_Left, .data = 22 },
        .{ .tag = wn.WA_Top, .data = 16 },         .{ .tag = wn.WA_Width, .data = 20 },
        .{ .tag = wn.WA_Height, .data = 8 },       .{ .tag = wn.WA_Borderless, .data = 1 },
        .{ .tag = wn.WA_SmartRefresh, .data = 1 }, told,
        .{},
    }).?;
    const span_w: *_window.Window = @ptrCast(@alignCast(span));
    const corner_w: *_window.Window = @ptrCast(@alignCast(corner));
    const middle_w: *_window.Window = @ptrCast(@alignCast(middle));
    _kscreen.setPen(ib, middle_w.rp, graphics.penRGB(255, 0, 0));
    ib.graphics_base.RectFill(middle_w.rp, &.{ .min_x = 2, .min_y = 2, .max_x = 6, .max_y = 6 });
    try testing.expectEqual(@as(u16, 0xF800), here.pixel(24, 18));
    var classes: [4]u32 = undefined;
    _ = drainClasses(ib, span, &classes);
    _ = drainClasses(ib, middle, &classes);
    // A buffer of its own, and one standing for the screen's.
    const own_sb = it.AllocScreenBuffer(desk, 0).?;
    const its_sb = it.AllocScreenBuffer(desk, sc.SB_SCREEN_BITMAP).?;

    // A second board, 48 by 32, a screen on it drawing in its picture;
    // and a third in another format, which has gone by the end.
    const state = here.state;
    state.system_memory = true;
    state.region_size = 24 * 1024;
    const board = fake.makeDisplay(state, 48, 32, format) orelse return error.NoBoard;
    state.region_size = 4 * 1024;
    const wide = fake.makeDisplay(state, 16, 8, .bgra32) orelse return error.NoBoard;
    const wide_device = state.devices[state.device_count - 1].?;
    state.system_memory = false;
    state.region_size = state.region_bytes;
    const other = it.OpenScreenTagList(&[_]TagItem{ .{ .tag = sc.SA_Board, .data = @intFromPtr(board) }, .{} }).?;
    const lit = rb.BoardDisplayBitMap(board).?;

    // Held by its bar: refused, and so is the other format - whose board
    // is lit for it all the same, as for a screen opening there - and a
    // board that has gone.
    pointerEvent(ib, ie.IECODE_LBUTTON, 30, 3);
    try testing.expect(!it.ScreenToBoard(desk, board));
    pointerEvent(ib, ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, 30, 3);
    try testing.expect(!it.ScreenToBoard(desk, wide));
    const wide_lit = rb.BoardDisplayBitMap(wide).?;
    try testing.expect(_kscreen.displayOf(ib, wide) == null);
    fake.removeDevice(state, wide_device);
    try testing.expect(!it.ScreenToBoard(desk, wide));
    try testing.expectEqual(here.board, desktop.display.board);
    try testing.expect(it.ScreenToBoard(desk, here.board));

    // Moved: in front there, 48 by 32, in a buffer of its own - the
    // board's picture is the other screen's. The backdrop spans it, the
    // corner window stays in the corner, the middle one keeps its middle
    // where it was as 48 is to 64 and 32 to 40, what it shows with it.
    try testing.expect(it.ScreenToBoard(desk, board));
    try testing.expectEqual(board, desktop.display.board);
    try testing.expectEqual(desktop, _kscreen.frontOn(ib, desktop.display).?);
    try testing.expectEqual(@as(usize, 48), screenAttr(ib, desk, sc.SA_Width));
    try testing.expectEqual(@as(usize, 32), screenAttr(ib, desk, sc.SA_Height));
    try testing.expect(desktop.own_bitmap);
    try testing.expectEqual(desktop.bitmap, board.showing.?);
    try testing.expectEqual([4]i32{ 0, 11, 48, 21 }, [4]i32{ span_w.left, span_w.top, span_w.width, span_w.height });
    try testing.expectEqual([4]i32{ 38, 26, 10, 6 }, [4]i32{ corner_w.left, corner_w.top, corner_w.width, corner_w.height });
    try testing.expectEqual([4]i32{ 14, 12, 20, 8 }, [4]i32{ middle_w.left, middle_w.top, middle_w.width, middle_w.height });
    try testing.expectEqual(@as(u16, 0xF800), shownPixel(board, 16, 14));
    try testing.expectEqual(@as(usize, 2), drainClasses(ib, span, &classes));
    try testing.expectEqual([2]u32{ wn.IDCMP_NEWSIZE, wn.IDCMP_CHANGEWINDOW }, classes[0..2].*);
    try testing.expectEqual(@as(usize, 1), drainClasses(ib, middle, &classes));
    try testing.expectEqual(wn.IDCMP_CHANGEWINDOW, classes[0]);
    // What it draws lands there.
    ib.graphics_base.RectFill(middle_w.rp, &.{ .min_x = 10, .min_y = 2, .max_x = 12, .max_y = 4 });
    try testing.expectEqual(@as(u16, 0xF800), shownPixel(board, 24, 14));
    // And what its gadgets draw.
    try testing.expectEqual(@intFromPtr(desktop.bitmap), bufferOf(ib, middle_w.gi_rp.?));
    // The display it left shows its picture, black, and is off the desk.
    try testing.expect(_kscreen.displayOf(ib, here.board) == null);
    try testing.expectEqual(here.bitmap, here.board.showing.?);
    try testing.expectEqual(@as(u16, 0), here.pixel(24, 18));
    try testing.expectEqual(@as(u32, 1), ib.desk.count);
    // A buffer of the old size is not shown; the screen's own is the new
    // one.
    try testing.expect(!it.ChangeScreenBuffer(desk, own_sb));
    try testing.expect(it.ChangeScreenBuffer(desk, its_sb));
    try testing.expectEqual(desktop.bitmap, its_sb.bitmap);

    // And back, to a board with no screen: its picture is the screen's
    // again, the windows where they were, the buffer it had there given
    // back, the other screen shown again.
    try testing.expect(it.ScreenToBoard(desk, here.board));
    try testing.expectEqual(here.board, desktop.display.board);
    try testing.expectEqual(here.bitmap, desktop.bitmap);
    try testing.expect(!desktop.own_bitmap);
    try testing.expectEqual(@as(i32, 64), desktop.width);
    try testing.expectEqual([4]i32{ 0, 11, 64, 29 }, [4]i32{ span_w.left, span_w.top, span_w.width, span_w.height });
    try testing.expectEqual([4]i32{ 54, 34, 10, 6 }, [4]i32{ corner_w.left, corner_w.top, corner_w.width, corner_w.height });
    try testing.expectEqual([4]i32{ 22, 16, 20, 8 }, [4]i32{ middle_w.left, middle_w.top, middle_w.width, middle_w.height });
    try testing.expectEqual(@as(u16, 0xF800), here.pixel(24, 18));
    try testing.expectEqual(@as(u16, 0xF800), here.pixel(32, 18));
    try testing.expectEqual(lit, board.showing.?);
    try testing.expectEqual(@as(u32, 2), ib.desk.count);
    try testing.expect(it.ChangeScreenBuffer(desk, own_sb));
    try testing.expect(it.ChangeScreenBuffer(desk, its_sb));
    try testing.expectEqual(here.bitmap, its_sb.bitmap);

    it.FreeScreenBuffer(desk, its_sb);
    it.FreeScreenBuffer(desk, own_sb);
    it.CloseWindow(middle);
    it.CloseWindow(corner);
    it.CloseWindow(span);
    try testing.expect(it.CloseScreen(other));
    try testing.expect(it.CloseScreen(desk));
    rb.FreeBitMap(lit);
    rb.FreeBitMap(wide_lit);
    here.down(ib);
    try tearDown(ib);
}

test "a screen to another monitor by hand: the left command key with Shift and M sends it on, round the monitors, past another format; its bar dragged across an edge takes it over, and the drag goes on there" {
    const ib = try setUp();
    defer kexec.deinit();
    const sc = intuition.screens;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const gb: *kgraphics.GraphicsBase = @ptrCast(@alignCast(ib.graphics_base));
    const rb: *sdk.interface.rtg.RtgBase = @ptrCast(@alignCast(gb.rtg_base));
    // The key of M on the default keymap.
    const raw_m = 0x37;
    const send_on = ie.IEQUALIFIER_LCOMMAND | ie.IEQUALIFIER_LSHIFT;

    // Three boards in this order: 64 by 40 with the desktop on it, 48 by
    // 32, and one in another format.
    const here = try Display.up(ib);
    const desk = it.OpenScreenTagList(&[_]TagItem{ .{ .tag = sc.SA_Title, .data = @intFromPtr("Desk") }, .{} }).?;
    const desktop: *_kscreen.Screen = @ptrCast(@alignCast(desk));
    const state = here.state;
    state.system_memory = true;
    state.region_size = 24 * 1024;
    const board = fake.makeDisplay(state, 48, 32, .rgb565) orelse return error.NoBoard;
    state.region_size = 4 * 1024;
    const wide = fake.makeDisplay(state, 16, 8, .bgra32) orelse return error.NoBoard;
    state.system_memory = false;
    state.region_size = state.region_bytes;

    // Sent on: to the next board, made again in its size.
    keyEvent(ib, raw_m, send_on);
    keyEvent(ib, raw_m | ie.IECODE_UP_PREFIX, send_on);
    try testing.expectEqual(board, desktop.display.board);
    try testing.expectEqual(@as(i32, 48), desktop.width);
    try testing.expectEqual(desktop.bitmap, board.showing.?);
    const lit = desktop.bitmap;
    // And on: the board in another format is passed over, and after the
    // last board comes the first.
    keyEvent(ib, raw_m, send_on);
    try testing.expectEqual(here.board, desktop.display.board);
    try testing.expectEqual(@as(i32, 64), desktop.width);
    try testing.expectEqual(here.bitmap, desktop.bitmap);
    try testing.expect(_kscreen.displayOf(ib, wide) == null);
    const wide_lit = rb.BoardDisplayBitMap(wide).?;

    // Its bar pressed on its display, the pointer then on the next one:
    // the screen goes there, and goes on down with the pointer, as far
    // as it was pulled.
    _input.handle(ib, &.{ .class = ie.IECLASS_NEWPOINTERPOS, .code = ie.IECODE_LBUTTON, .x = 30, .y = 3, .address = here.board });
    _input.handle(ib, &.{ .class = ie.IECLASS_NEWPOINTERPOS, .code = ie.IECODE_NOBUTTON, .x = 2, .y = 3, .address = board });
    try testing.expectEqual(board, desktop.display.board);
    try testing.expectEqual(@as(i32, 48), desktop.width);
    try testing.expectEqual(@as(i32, 0), desktop.top);
    _input.handle(ib, &.{ .class = ie.IECLASS_NEWPOINTERPOS, .code = ie.IECODE_NOBUTTON, .x = 2, .y = 8, .address = board });
    _input.handle(ib, &.{ .class = ie.IECLASS_NEWPOINTERPOS, .code = ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, .x = 2, .y = 8, .address = board });
    try testing.expectEqual(@as(i32, 5), desktop.top);
    try testing.expectEqual(@as(u32, 1), ib.desk.count);
    // Taken onto a display it cannot go to: it stays, and the drag ends -
    // the pointer moving on moves it no more.
    _input.handle(ib, &.{ .class = ie.IECLASS_NEWPOINTERPOS, .code = ie.IECODE_LBUTTON, .x = 2, .y = 8, .address = board });
    _input.handle(ib, &.{ .class = ie.IECLASS_NEWPOINTERPOS, .code = ie.IECODE_NOBUTTON, .x = 2, .y = 2, .address = wide });
    _input.handle(ib, &.{ .class = ie.IECLASS_NEWPOINTERPOS, .code = ie.IECODE_NOBUTTON, .x = 2, .y = 20, .address = board });
    _input.handle(ib, &.{ .class = ie.IECLASS_NEWPOINTERPOS, .code = ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX, .x = 2, .y = 20, .address = board });
    try testing.expectEqual(board, desktop.display.board);
    try testing.expectEqual(@as(i32, 5), desktop.top);

    try testing.expect(it.CloseScreen(desk));
    rb.FreeBitMap(lit);
    rb.FreeBitMap(wide_lit);
    here.down(ib);
    try tearDown(ib);
}

/// The plain screen on a board's display, or null.
fn plainOn(ib: *IntuitionBase, board: *const sdk.rtg.RtgBoard) ?*_kscreen.Screen {
    var node = ib.screen_list.head;
    while (node) |n| : (node = n.succ) {
        if (n.succ == null) break;
        const s: *_kscreen.Screen = @ptrCast(@alignCast(n));
        if (s.plain and s.display.board == board) return s;
    }
    return null;
}

/// How many plain screens are open.
fn plainScreens(ib: *IntuitionBase) usize {
    var count: usize = 0;
    var node = ib.screen_list.head;
    while (node) |n| : (node = n.succ) {
        if (n.succ == null) break;
        const s: *_kscreen.Screen = @ptrCast(@alignCast(n));
        if (s.plain) count += 1;
    }
    return count;
}

/// The board's buffer a RastPort draws on.
fn bufferOf(ib: *IntuitionBase, rp: *graphics.RastPort) usize {
    var bitmap: usize = 0;
    ib.graphics_base.GetRPAttrs(rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_BitMap, .data = @intFromPtr(&bitmap) }, .{} });
    return bitmap;
}

test "a display put in another mode: each screen on it made again at the new size, its windows laid out, its gadgets drawing there, the old pictures given back; a mode in another format changes nothing" {
    const ib = try setUp();
    defer kexec.deinit();
    const sc = intuition.screens;
    const wn = intuition.windows;
    const it = ib.iface();
    const gb: *kgraphics.GraphicsBase = @ptrCast(@alignCast(ib.graphics_base));
    const rb: *sdk.interface.rtg.RtgBase = @ptrCast(@alignCast(gb.rtg_base));
    const drivers: *sdk.interface.rtgdriver.RtgDriverBase = @ptrCast(rb);
    const format = sdk.rtg.PixelFormat.rgb565;
    const any = sdk.rtg.RTG_ANY;
    const _mode = @import("screen/_mode.zig");

    // A board 48 by 32 with a mode of 24 by 16 as well, and two screens
    // on it: the front one in its home, one behind in a buffer of its
    // own; a window on the front one along its right edge.
    const here = try Display.up(ib);
    const state = here.state;
    state.system_memory = true;
    state.region_size = 24 * 1024;
    const board = fake.makeDisplay(state, 48, 32, format) orelse return error.NoBoard;
    state.system_memory = false;
    state.region_size = state.region_bytes;
    const half_size: sdk.rtg.RtgTimings = .{ .h_active = 24, .v_active = 16 };
    const half = drivers.AddBoardMode(board, &half_size, @intFromEnum(format), 0);
    try testing.expect(half != 0);
    const front_handle = it.OpenScreenTagList(&[_]TagItem{ .{ .tag = sc.SA_Board, .data = @intFromPtr(board) }, .{ .tag = sc.SA_Title, .data = @intFromPtr("Front") }, .{} }).?;
    const back_handle = it.OpenScreenTagList(&[_]TagItem{ .{ .tag = sc.SA_Board, .data = @intFromPtr(board) }, .{ .tag = sc.SA_Behind, .data = 1 }, .{} }).?;
    const front: *_kscreen.Screen = @ptrCast(@alignCast(front_handle));
    const back: *_kscreen.Screen = @ptrCast(@alignCast(back_handle));
    try testing.expect(!front.own_bitmap and back.own_bitmap);
    const window = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_CustomScreen, .data = @intFromPtr(front_handle) }, .{ .tag = wn.WA_Left, .data = 28 },
        .{ .tag = wn.WA_Top, .data = 14 },                                 .{ .tag = wn.WA_Width, .data = 20 },
        .{ .tag = wn.WA_Height, .data = 10 },                              .{},
    }).?;
    const win: *_window.Window = @ptrCast(@alignCast(window));
    const display = front.display;
    const old_home = display.home;
    const full = board.info.mode_id;

    // In 24 by 16: both screens that size, the front one in the new home,
    // which the board shows, the one behind in a new buffer of its own;
    // the window still along the right edge, and on the screen.
    var small: sdk.rtg.RtgMode = .{};
    try testing.expectEqual(half, rb.BestBoardMode(board, 24, 16, any, any, &small));
    try testing.expect(_mode.change(ib, display, &small));
    try testing.expectEqual(half, board.info.mode_id);
    try testing.expectEqual([4]i32{ 24, 16, 24, 16 }, [4]i32{ front.width, front.height, back.width, back.height });
    try testing.expect(display.home != old_home);
    try testing.expectEqual(display.home, front.bitmap);
    try testing.expect(!front.own_bitmap and back.own_bitmap);
    try testing.expectEqual([2]u32{ 24, 16 }, [2]u32{ back.bitmap.width, back.bitmap.height });
    try testing.expectEqual(front.bitmap, board.showing.?);
    try testing.expectEqual(@as(i32, 24), win.left + win.width);
    try testing.expect(win.top >= 0 and win.top + win.height <= 16);
    // Its gadgets draw where the window does: on the new picture.
    try testing.expectEqual(@intFromPtr(front.bitmap), bufferOf(ib, win.rp));
    try testing.expectEqual(@intFromPtr(front.bitmap), bufferOf(ib, win.gi_rp.?));
    // Asked again for the mode it is in: nothing to do.
    try testing.expect(_mode.change(ib, display, &small));
    try testing.expectEqual(front.bitmap, display.home);

    // Back in 48 by 32.
    var whole: sdk.rtg.RtgMode = .{};
    try testing.expectEqual(full, rb.BestBoardMode(board, 48, 32, any, any, &whole));
    try testing.expect(_mode.change(ib, display, &whole));
    try testing.expectEqual(full, board.info.mode_id);
    try testing.expectEqual([4]i32{ 48, 32, 48, 32 }, [4]i32{ front.width, front.height, back.width, back.height });
    try testing.expectEqual(@as(i32, 48), win.left + win.width);

    // A mode in another pixel format: refused, nothing changed.
    var other = small;
    other.format = .bgra32;
    const home_now = display.home;
    try testing.expect(!_mode.change(ib, display, &other));
    try testing.expectEqual(full, board.info.mode_id);
    try testing.expectEqual(home_now, display.home);
    try testing.expectEqual(@as(i32, 48), front.width);

    it.CloseWindow(window);
    try testing.expect(it.CloseScreen(back_handle));
    try testing.expect(it.CloseScreen(front_handle));
    rb.FreeBitMap(rb.BoardDisplayBitMap(board).?);
    here.down(ib);
    try tearDown(ib);
}

test "a display follows its board's settings line: another mode named is put in force at once, the same line again changes nothing, a mode the board has not got leaves it, none is the board's own" {
    const ib = try setUp();
    defer kexec.deinit();
    const sc = intuition.screens;
    const it = ib.iface();
    const gb: *kgraphics.GraphicsBase = @ptrCast(@alignCast(ib.graphics_base));
    const rb: *sdk.interface.rtg.RtgBase = @ptrCast(@alignCast(gb.rtg_base));
    const drivers: *sdk.interface.rtgdriver.RtgDriverBase = @ptrCast(rb);
    const format = sdk.rtg.PixelFormat.rgb565;
    const any = sdk.rtg.RTG_ANY;
    const ok = sdk.rtg.errors.RTGERR_OK;
    const _mode = @import("screen/_mode.zig");

    // A board 48 by 32 with a mode of 24 by 16 as well, a screen on it,
    // and no line.
    const here = try Display.up(ib);
    const state = here.state;
    state.system_memory = true;
    state.region_size = 24 * 1024;
    const board = fake.makeDisplay(state, 48, 32, format) orelse return error.NoBoard;
    state.system_memory = false;
    state.region_size = state.region_bytes;
    const half_size: sdk.rtg.RtgTimings = .{ .h_active = 24, .v_active = 16 };
    const half = drivers.AddBoardMode(board, &half_size, @intFromEnum(format), 0);
    try testing.expect(half != 0);
    const handle = it.OpenScreenTagList(&[_]TagItem{ .{ .tag = sc.SA_Board, .data = @intFromPtr(board) }, .{} }).?;
    const screen: *_kscreen.Screen = @ptrCast(@alignCast(handle));
    const display = screen.display;
    const full = board.info.mode_id;
    try testing.expectEqual(@as(u32, 0), display.line.width);

    // The line names 24 by 16: the display is in it, and the screen that
    // size.
    try testing.expectEqual(ok, rb.SetBoardSettings(board, &.{ .flags = sdk.rtg.RTGSET_MODE, .mode_width = 24, .mode_height = 16 }));
    _mode.follow(ib);
    try testing.expectEqual(half, board.info.mode_id);
    try testing.expectEqual([2]i32{ 24, 16 }, [2]i32{ screen.width, screen.height });
    try testing.expectEqual([2]u32{ 24, 16 }, [2]u32{ display.line.width, display.line.height });

    // Put in 48 by 32 by other means - a screen asking for it - the same
    // line again, a brightness beside it, leaves it there.
    var whole: sdk.rtg.RtgMode = .{};
    try testing.expectEqual(full, rb.BestBoardMode(board, 48, 32, any, any, &whole));
    try testing.expect(_mode.change(ib, display, &whole));
    try testing.expectEqual(ok, rb.SetBoardSettings(board, &.{ .flags = sdk.rtg.RTGSET_MODE | sdk.rtg.RTGSET_BRIGHTNESS, .mode_width = 24, .mode_height = 16, .brightness = 50 }));
    _mode.follow(ib);
    try testing.expectEqual(full, board.info.mode_id);
    try testing.expectEqual(@as(i32, 48), screen.width);

    // A mode the board has not got: remembered, the display as it is.
    try testing.expectEqual(ok, rb.SetBoardSettings(board, &.{ .flags = sdk.rtg.RTGSET_MODE, .mode_width = 20, .mode_height = 10 }));
    _mode.follow(ib);
    try testing.expectEqual(full, board.info.mode_id);
    try testing.expectEqual(@as(u32, 20), display.line.width);

    // 24 by 16 again, then no mode: the board's own default.
    try testing.expectEqual(ok, rb.SetBoardSettings(board, &.{ .flags = sdk.rtg.RTGSET_MODE, .mode_width = 24, .mode_height = 16 }));
    _mode.follow(ib);
    try testing.expectEqual(half, board.info.mode_id);
    try testing.expectEqual(ok, rb.SetBoardSettings(board, &.{}));
    _mode.follow(ib);
    try testing.expectEqual(full, board.info.mode_id);
    try testing.expectEqual([2]i32{ 48, 32 }, [2]i32{ screen.width, screen.height });
    try testing.expectEqual(@as(u32, 0), display.line.width);

    try testing.expect(it.CloseScreen(handle));
    rb.FreeBitMap(rb.BoardDisplayBitMap(board).?);
    here.down(ib);
    try tearDown(ib);
}

test "plain screens: a monitor with no screen shows one of intuition's own, behind every screen that comes, with the pointer that is on it; the menu button there is its own; it gives way to one asking for another mode, and goes with its board" {
    const ib = try setUp();
    defer kexec.deinit();
    const sc = intuition.screens;
    const wn = intuition.windows;
    const ie = sdk.devices.inputevent;
    const it = ib.iface();
    const gb: *kgraphics.GraphicsBase = @ptrCast(@alignCast(ib.graphics_base));
    const rb: *sdk.interface.rtg.RtgBase = @ptrCast(@alignCast(gb.rtg_base));
    const drivers: *sdk.interface.rtgdriver.RtgDriverBase = @ptrCast(rb);
    const format = sdk.rtg.PixelFormat.rgb565;

    // No screen up: none.
    const here = try Display.up(ib);
    _plain.fill(ib);
    try testing.expectEqual(@as(usize, 0), plainScreens(ib));
    // The desktop up on the one display: none.
    const desk = it.OpenScreenTagList(&[_]TagItem{ .{ .tag = sc.SA_Title, .data = @intFromPtr("Desk") }, .{} }).?;
    const desktop: *_kscreen.Screen = @ptrCast(@alignCast(desk));
    _plain.fill(ib);
    try testing.expectEqual(@as(usize, 0), plainScreens(ib));

    // A second board, 48 by 32, with a mode of half that as well; and a
    // third, whose monitor is away.
    const state = here.state;
    state.system_memory = true;
    state.region_size = 24 * 1024;
    const board = fake.makeDisplay(state, 48, 32, format) orelse return error.NoBoard;
    const board_device = state.devices[state.device_count - 1].?;
    state.region_size = 4 * 1024;
    const away = fake.makeDisplay(state, 16, 8, format) orelse return error.NoBoard;
    state.system_memory = false;
    state.region_size = state.region_bytes;
    away.info.flags |= sdk.rtg.boards.RTGBF_NO_DISPLAY;
    const half_size: sdk.rtg.RtgTimings = .{ .h_active = 24, .v_active = 16 };
    const half = drivers.AddBoardMode(board, &half_size, @intFromEnum(format), 0);
    try testing.expect(half != 0);

    // The pointer on the second board, which shows no screen yet: shown
    // on the first display meanwhile.
    const pointer = @import("input/pointer.zig");
    ib.input.disp_board = board;
    pointer.update(ib);
    try testing.expectEqual(here.board, ib.pointer.board.?);

    // Looked for: the second board shows a plain screen, its size, no
    // bar, on the picture it is lit with and painted as the desktop's
    // ground; the board with no monitor gets none; the pointer is shown
    // there again. Looked for again, nothing more.
    _plain.fill(ib);
    try testing.expectEqual(board, ib.pointer.board.?);
    ib.input.disp_board = null;
    pointer.update(ib);
    const plain = plainOn(ib, board) orelse return error.NoPlainScreen;
    try testing.expectEqual(@as(usize, 1), plainScreens(ib));
    try testing.expect(_kscreen.displayOf(ib, away) == null);
    try testing.expectEqual([3]i32{ 48, 32, 0 }, [3]i32{ plain.width, plain.height, plain.bar_height });
    try testing.expect(!plain.own_bitmap);
    try testing.expectEqual(plain.bitmap, board.showing.?);
    const lit = plain.bitmap;
    try testing.expectEqual(here.pixel(10, 20), shownPixel(board, 10, 20));
    try testing.expectEqual(desktop, _kscreen.frontOn(ib, desktop.display).?);
    try testing.expectEqual(@as(u32, 2), ib.desk.count);
    _plain.fill(ib);
    try testing.expectEqual(@as(usize, 1), plainScreens(ib));

    // A program can neither close it nor move it, and brought to the
    // front it is still behind the rest.
    try testing.expect(!it.CloseScreen(@ptrCast(plain)));
    try testing.expect(!it.ScreenToBoard(@ptrCast(plain), here.board));
    it.ScreenToFront(@ptrCast(plain));
    try testing.expectEqual(desktop, _kscreen.frontmost(ib).?);
    try testing.expectEqual(lit, board.showing.?);

    // The menu button on the plain screen's monitor is that display's: the
    // active window, on the desktop, is not told of it. On the desktop's
    // display it is, wherever the pointer is.
    const trap = it.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_CustomScreen, .data = @intFromPtr(desk) }, .{ .tag = wn.WA_Top, .data = 12 },
        .{ .tag = wn.WA_Width, .data = 20 },                       .{ .tag = wn.WA_Height, .data = 10 },
        .{ .tag = wn.WA_RMBTrap, .data = 1 },                      .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_MOUSEBUTTONS },    .{},
    }).?;
    var classes: [4]u32 = undefined;
    _input.handle(ib, &.{ .class = ie.IECLASS_NEWPOINTERPOS, .code = ie.IECODE_RBUTTON, .x = 10, .y = 10, .address = board });
    _input.handle(ib, &.{ .class = ie.IECLASS_NEWPOINTERPOS, .code = ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, .x = 10, .y = 10, .address = board });
    try testing.expectEqual(@as(usize, 0), drainClasses(ib, trap, &classes));
    _input.handle(ib, &.{ .class = ie.IECLASS_NEWPOINTERPOS, .code = ie.IECODE_RBUTTON, .x = 10, .y = 30, .address = here.board });
    _input.handle(ib, &.{ .class = ie.IECLASS_NEWPOINTERPOS, .code = ie.IECODE_RBUTTON | ie.IECODE_UP_PREFIX, .x = 10, .y = 30, .address = here.board });
    try testing.expectEqual(@as(usize, 2), drainClasses(ib, trap, &classes));
    it.CloseWindow(trap);

    // A screen opened there, even behind the others, comes in front of
    // it, in the board's mode and a buffer of its own; sent to the back
    // it stays in front; closed, the plain screen shows again.
    const other = it.OpenScreenTagList(&[_]TagItem{
        .{ .tag = sc.SA_Board, .data = @intFromPtr(board) }, .{ .tag = sc.SA_Behind, .data = 1 }, .{},
    }).?;
    const other_s: *_kscreen.Screen = @ptrCast(@alignCast(other));
    try testing.expect(other_s.own_bitmap);
    try testing.expectEqual(@as(i32, 48), other_s.width);
    try testing.expectEqual(other_s.bitmap, board.showing.?);
    it.ScreenToBack(other);
    try testing.expectEqual(other_s.bitmap, board.showing.?);
    try testing.expect(it.CloseScreen(other));
    try testing.expectEqual(lit, board.showing.?);

    // The desktop moved there: in front of the plain screen, in a buffer
    // of its own. Its display, left with no screen, is shown a plain one
    // once looked for, on the picture the desktop drew in. And back: in
    // front of that one, which stays, the second board showing its own
    // plain screen again.
    try testing.expect(it.ScreenToBoard(desk, board));
    try testing.expect(desktop.own_bitmap);
    try testing.expectEqual(desktop.bitmap, board.showing.?);
    try testing.expect(_kscreen.displayOf(ib, here.board) == null);
    _plain.fill(ib);
    const plain_here = plainOn(ib, here.board) orelse return error.NoPlainScreen;
    try testing.expectEqual(here.bitmap, plain_here.bitmap);
    try testing.expectEqual(here.bitmap, here.board.showing.?);
    try testing.expectEqual(shownPixel(board, 10, 20), here.pixel(10, 20));
    try testing.expect(it.ScreenToBoard(desk, here.board));
    try testing.expect(desktop.own_bitmap);
    try testing.expectEqual(@as(i32, 64), desktop.width);
    try testing.expectEqual(desktop.bitmap, here.board.showing.?);
    try testing.expectEqual(desktop, _kscreen.frontOn(ib, desktop.display).?);
    try testing.expectEqual(lit, board.showing.?);
    try testing.expectEqual(@as(usize, 2), plainScreens(ib));

    // A screen asking for another mode is the board's first: the plain
    // screen gives way, and the board is put in that mode. Closed, the
    // board is left with none, and is shown a plain one again, in the
    // mode it is in.
    const small = it.OpenScreenTagList(&[_]TagItem{
        .{ .tag = sc.SA_Board, .data = @intFromPtr(board) }, .{ .tag = sc.SA_BoardMode, .data = half }, .{},
    }).?;
    const small_s: *_kscreen.Screen = @ptrCast(@alignCast(small));
    try testing.expect(plainOn(ib, board) == null);
    try testing.expectEqual(@as(i32, 24), small_s.width);
    try testing.expect(!small_s.own_bitmap);
    try testing.expectEqual(half, board.info.mode_id);
    try testing.expectEqual(small_s.bitmap, board.showing.?);
    try testing.expect(it.CloseScreen(small));
    try testing.expect(_kscreen.displayOf(ib, board) == null);
    _plain.fill(ib);
    const plain_again = plainOn(ib, board) orelse return error.NoPlainScreen;
    try testing.expectEqual(@as(i32, 24), plain_again.width);
    const small_lit = plain_again.bitmap;

    // A board that goes takes its plain screen with it; nothing comes to
    // the first board, where the desktop stays in front of its own.
    fake.removeDevice(state, board_device);
    _follow.follow(ib);
    try testing.expect(_kscreen.displayOf(ib, board) == null);
    try testing.expectEqual(@as(usize, 1), plainScreens(ib));
    try testing.expectEqual(desktop.bitmap, here.board.showing.?);
    try testing.expectEqual(plain_here, plainOn(ib, here.board).?);

    // The desktop closed: the plain screen shows. Only intuition closes
    // that one.
    try testing.expect(it.CloseScreen(desk));
    try testing.expectEqual(here.bitmap, here.board.showing.?);
    plain_here.plain = false;
    try testing.expect(it.CloseScreen(@ptrCast(plain_here)));
    away.info.flags &= ~sdk.rtg.boards.RTGBF_NO_DISPLAY;
    rb.FreeBitMap(small_lit);
    here.down(ib);
    try tearDown(ib);
}

test "the desk as the settings lines place the displays: one below, crossed at the bottom, one to the left, crossed at the left, one naming none right of one placed; GetDeskPlace answers each" {
    const ib = try setUp();
    defer kexec.deinit();
    const sc = intuition.screens;
    const it = ib.iface();
    const gb: *kgraphics.GraphicsBase = @ptrCast(@alignCast(ib.graphics_base));
    const rb: *sdk.interface.rtg.RtgBase = @ptrCast(@alignCast(gb.rtg_base));
    const format = sdk.rtg.PixelFormat.rgb565;
    const _desk = @import("screen/_desk.zig");

    // A screen on the first board, 64 by 40, one on a second board, 48 by
    // 32: without a place, side by side.
    const here = try Display.up(ib);
    const desk = it.OpenScreenTagList(&[_]TagItem{ .{ .tag = sc.SA_Title, .data = @intFromPtr("Desk") }, .{} }).?;
    const state = here.state;
    state.system_memory = true;
    state.region_size = 16 * 1024;
    const board = fake.makeDisplay(state, 48, 32, format) orelse return error.NoBoard;
    state.system_memory = false;
    state.region_size = state.region_bytes;
    // No screen on the second yet: not on the desk.
    var place: sc.DeskPlace = .{ .left = 99 };
    try testing.expect(!it.GetDeskPlace(board, &place));
    try testing.expectEqual(@as(i32, 99), place.left);
    const other = it.OpenScreenTagList(&[_]TagItem{ .{ .tag = sc.SA_Board, .data = @intFromPtr(board) }, .{} }).?;
    try testing.expectEqual(@as(u32, 2), ib.desk.count);
    try testing.expectEqual(@as(i32, 64), ib.desk.places[1].left);
    try testing.expectEqual(@as(i32, 0), ib.desk.places[1].top);
    try testing.expect(it.GetDeskPlace(here.board, &place));
    try testing.expectEqual(sc.DeskPlace{ .left = 0, .top = 0, .width = 64, .height = 40 }, place);
    try testing.expect(it.GetDeskPlace(board, &place));
    try testing.expectEqual(sc.DeskPlace{ .left = 64, .top = 0, .width = 48, .height = 32 }, place);

    // Its line puts it below the first, 8 in: once rtg.library has said
    // so - the input task follows the boards - the desk is laid again. A
    // move down past the first display's bottom edge goes on there where
    // the second is under it, and stops at the edge where it is not.
    const below: sdk.rtg.RtgSettings = .{ .flags = sdk.rtg.settings.RTGSET_PLACE, .place_x = 8, .place_y = 40 };
    try testing.expectEqual(sdk.rtg.errors.RTGERR_OK, rb.SetBoardSettings(board, &below));
    _follow.follow(ib);
    try testing.expectEqual(board, ib.desk.places[1].board.?);
    try testing.expectEqual(@as(i32, 8), ib.desk.places[1].left);
    try testing.expectEqual(@as(i32, 40), ib.desk.places[1].top);
    try testing.expect(it.GetDeskPlace(board, &place));
    try testing.expectEqual(sc.DeskPlace{ .left = 8, .top = 40, .width = 48, .height = 32 }, place);
    var spot = _desk.travel(&ib.desk, 0, 20, 44, true);
    try testing.expectEqual(@as(u32, 1), spot.place);
    try testing.expectEqual(@as(i32, 12), spot.x);
    try testing.expectEqual(@as(i32, 4), spot.y);
    spot = _desk.travel(&ib.desk, 0, 60, 44, true);
    try testing.expectEqual(@as(u32, 0), spot.place);
    try testing.expectEqual(@as(i32, 39), spot.y);
    // And back up from the second.
    spot = _desk.travel(&ib.desk, 1, 12, -3, true);
    try testing.expectEqual(@as(u32, 0), spot.place);
    try testing.expectEqual(@as(i32, 20), spot.x);
    try testing.expectEqual(@as(i32, 37), spot.y);

    // To the left of the first, its top 4 down: its right edge meets the
    // first's left edge on the lines both have.
    const left: sdk.rtg.RtgSettings = .{ .flags = sdk.rtg.settings.RTGSET_PLACE, .place_x = -48, .place_y = 4 };
    try testing.expectEqual(sdk.rtg.errors.RTGERR_OK, rb.SetBoardSettings(board, &left));
    _follow.follow(ib);
    try testing.expectEqual(@as(i32, -48), ib.desk.places[1].left);
    spot = _desk.travel(&ib.desk, 0, -5, 10, true);
    try testing.expectEqual(@as(u32, 1), spot.place);
    try testing.expectEqual(@as(i32, 43), spot.x);
    try testing.expectEqual(@as(i32, 6), spot.y);
    spot = _desk.travel(&ib.desk, 0, -5, 2, true);
    try testing.expectEqual(@as(u32, 0), spot.place);
    try testing.expectEqual(@as(i32, 0), spot.x);

    // The line without a place: beside the first again.
    const none: sdk.rtg.RtgSettings = .{};
    try testing.expectEqual(sdk.rtg.errors.RTGERR_OK, rb.SetBoardSettings(board, &none));
    _follow.follow(ib);
    try testing.expectEqual(@as(i32, 64), ib.desk.places[1].left);
    try testing.expectEqual(@as(i32, 0), ib.desk.places[1].top);

    // The first placed at 100,20 and the second naming none: right of
    // the first, their tops in line - never over it at 0,0.
    const away: sdk.rtg.RtgSettings = .{ .flags = sdk.rtg.settings.RTGSET_PLACE, .place_x = 100, .place_y = 20 };
    try testing.expectEqual(sdk.rtg.errors.RTGERR_OK, rb.SetBoardSettings(here.board, &away));
    _follow.follow(ib);
    try testing.expectEqual(@as(i32, 100), ib.desk.places[0].left);
    try testing.expectEqual(@as(i32, 20), ib.desk.places[0].top);
    try testing.expect(it.GetDeskPlace(board, &place));
    try testing.expectEqual(sc.DeskPlace{ .left = 164, .top = 20, .width = 48, .height = 32 }, place);
    try testing.expectEqual(sdk.rtg.errors.RTGERR_OK, rb.SetBoardSettings(here.board, &none));
    _follow.follow(ib);

    try testing.expect(it.CloseScreen(other));
    try testing.expect(it.CloseScreen(desk));
    rb.FreeBitMap(rb.BoardDisplayBitMap(board).?);
    here.down(ib);
    try tearDown(ib);
}

test "public screens: under a semaphore of their own (1.125) - the list held takes both, the screen list's first; locked, let go and looked at while another task holds the screen list" {
    const ib = try setUp();
    defer kexec.deinit();
    const it = ib.iface();
    const sc = intuition.screens;
    const display = try Display.up(ib);
    const me = ib.sys_base.FindTask(null);

    const wb = it.LockPubScreen(null).?;
    it.UnlockPubScreen(null, wb);

    _ = it.LockPubScreenList();
    try testing.expectEqual(me, ib.screen_lock.owner);
    try testing.expectEqual(me, ib.pub_lock.owner);
    it.UnlockPubScreenList();
    try testing.expectEqual(@as(?*exec.Task, null), ib.screen_lock.owner);
    try testing.expectEqual(@as(?*exec.Task, null), ib.pub_lock.owner);

    // Another task holds the screen list - as a program does whose
    // SetGadgetAttrsTagList disposes of an object whose layout is making
    // an SVG picture, which looks up the default public screen. A call
    // here that waited for the screen list would wait for good on the
    // machine; in a host test, where nothing else runs, its Wait fails.
    var other: exec.Task = .{};
    ib.screen_lock.owner = &other;
    ib.screen_lock.state = exec.semaphores.SEMF_EXCLUSIVE | 1;
    const again = it.LockPubScreen(null).?;
    try testing.expectEqual(wb, again);
    try testing.expectEqual(wb, it.LockPubScreen(sc.WBENCHNAME).?);
    var name: [32]u8 = undefined;
    try testing.expect(it.GetDefaultPubScreen(&name) == null);
    try testing.expectEqualStrings(sc.WBENCHNAME, std.mem.sliceTo(&name, 0));
    try testing.expect(it.NextPubScreen(null, &name) != null);
    it.SetDefaultPubScreen(sc.WBENCHNAME);
    try testing.expect(it.GetDefaultPubScreen(null) == wb);
    it.SetDefaultPubScreen(null);
    // Not private while it has visitors.
    try testing.expectEqual(@as(u32, 0), it.PubScreenStatus(wb, sc.PSNF_PRIVATE));
    it.UnlockPubScreen(null, again);
    it.UnlockPubScreen(sc.WBENCHNAME, null);
    const kept: *_kscreen.Screen = @ptrCast(@alignCast(wb));
    try testing.expectEqual(@as(u32, 0), kept.pub_node.visitor_count);
    try testing.expectEqual(@as(u16, 1), ib.screen_lock.nestCount());
    try testing.expectEqual(@as(?*exec.Task, &other), ib.screen_lock.owner);
    ib.screen_lock.owner = null;
    ib.screen_lock.state = 0;

    try testing.expect(it.CloseScreen(wb));
    display.down(ib);
    try tearDown(ib);
}
