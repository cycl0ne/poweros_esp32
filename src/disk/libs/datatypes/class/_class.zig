// SPDX-License-Identifier: MIT
//! datatypesclass: what every data type object is, made by the library
//! when it is first opened.
//!
//! It is a gadgetclass gadget, so intuition drives an object like any
//! other gadget and a program may put one in a layout. What this class
//! adds is what every kind of contents has in common: where the source
//! came from, how much of it there is and how much is shown, what it is
//! called, and the methods that work it. A format's class subclasses
//! this one and answers the parts that are its own - reading the file,
//! drawing it, saying how big it is.
//!
//! **The source is the object's.** `DTA_Handle` comes in as a lock for
//! a file or as an open IFF handle for the clipboard, and from then on
//! the object owns it: a subclass reads it in `OM_NEW` and the object
//! closes whatever is left at `OM_DISPOSE`. That is why a program hands
//! a file name to `NewDTObjectA` and never opens anything itself. Bytes
//! in memory (`DTST_MEMORY`, `DTA_SourceSize` of them) stay the
//! program's: a subclass reads them in `OM_NEW`, and nothing is closed.
//!
//! **Laying out is not done where it is asked for.** `GM_LAYOUT` comes
//! from intuition's input, which may not wait, and reflowing a long text
//! or scaling a large picture takes as long as it takes. The class
//! answers `GM_LAYOUT` by starting a process (`layout/`), and the work
//! happens there as `DTM_ASYNCLAYOUT`.

const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const utility = sdk.utility;
const graphics = sdk.graphics;
const intuition = sdk.intuition;
const classes = intuition.classes;
const classusr = intuition.classusr;
const gc = intuition.gadgetclass;
const iffparse = sdk.iffparse;
const datatypes = sdk.datatypes;
const dtc = datatypes.datatypesclass;
const _base = @import("../datatypes_base.zig");
const DataTypesBase = _base.DataTypesBase;
const Class = classes.Class;
const Object = classes.Object;
const TagItem = utility.TagItem;

/// datatypesclass's part of an object.
pub const Data = extern struct {
    /// The scroll numbers, which `DTA_Top*` and its like read and write.
    special: dtc.DTSpecialInfo = .{},
    base: *DataTypesBase,
    /// Where the contents came from, and what is left of it to close.
    source_type: u32 = dtc.DTST_FILE,
    handle: ?*anyopaque = null,
    data_type: ?*datatypes.DataType = null,
    /// The file's name and the object's title, both copied.
    name: ?[*:0]u8 = null,
    title: ?[*:0]u8 = null,
    node_name: ?[*:0]const u8 = null,
    /// What the contents say about themselves; the caller's or the
    /// subclass's, not copied.
    obj_name: ?[*:0]const u8 = null,
    obj_author: ?[*:0]const u8 = null,
    obj_annotation: ?[*:0]const u8 = null,
    obj_copyright: ?[*:0]const u8 = null,
    obj_version: ?[*:0]const u8 = null,
    /// The font text in the object is drawn in.
    text_attr: ?*graphics.TextAttr = null,
    text_font: ?*graphics.TextFont = null,
    /// What the object answers and what it can be told to do.
    methods: ?[*]const u32 = null,
    trigger_methods: ?[*]const dtc.DTMethod = null,
    /// What went wrong, for a program to show.
    error_level: i32 = 0,
    error_number: i32 = 0,
    error_string: ?[*:0]const u8 = null,
    /// The size it would like to be, in units.
    nominal_vert: i32 = 0,
    nominal_horiz: i32 = 0,
    object_id: u32 = 0,
    user_data: usize = 0,
    busy: u8 = 0,
    sync: u8 = 0,
    control_panel: u8 = 1,
    immediate: u8 = 0,
    repeat: u8 = 0,
    pad: [3]u8 = @splat(0),
    /// The process laying the object out, while one is running.
    layout_proc: ?*anyopaque = null,
    /// What that process is working from, while it is running: the room
    /// it lays the object out against. A size that changes while it
    /// works is written here, under `special.lock`, so that the next
    /// pass measures against the size the window has now and not the one
    /// it had when the work started.
    layout_job: ?*anyopaque = null,
    /// How many bytes a source in memory has.
    source_size: usize = 0,
    /// Where the bytes came from, copied; the file's name where none was
    /// given.
    source_address: ?[*:0]u8 = null,
    /// How the contents fetch what they name: the program's.
    fetch_hook: ?*const dtc.FetchHook = null,
};

/// `DTA_Link` of a class that has no links, or none pressed; and
/// `DTA_LinkType` of one with no forms.
const no_link: [*:0]const u8 = "";
/// `DTA_LinkMethod` of a class with no forms.
const link_get: [*:0]const u8 = "GET";

/// A string copied into memory of its own, and the old copy given back.
pub fn takeString(db: *DataTypesBase, into: *?[*:0]u8, text: ?[*:0]const u8) void {
    const sys = db.sys_base;
    if (into.*) |old| sys.FreeVec(old);
    into.* = null;
    const from = text orelse return;
    var len: usize = 0;
    while (from[len] != 0) len += 1;
    const memory = sys.AllocVec(len + 1, exec.MEMF_ANY) orelse return;
    const copy: [*]u8 = @ptrCast(memory);
    @memcpy(copy[0..len], from[0..len]);
    copy[len] = 0;
    into.* = @ptrCast(copy);
}

/// Until the object's layout process, if one is running, has let go of
/// it: what is given back must not be in use there. A class's part of
/// an object is given back before datatypesclass's sees `OM_DISPOSE`,
/// so `DisposeDTObject` waits before the object is sent it.
pub fn waitForLayout(db: *DataTypesBase, own: *Data) void {
    const sys = db.sys_base;
    while (true) {
        sys.ObtainSemaphore(&own.special.lock);
        const running = own.special.flags & dtc.DTSIF_LAYOUTPROC != 0;
        sys.ReleaseSemaphore(&own.special.lock);
        if (!running) return;
        db.dos_base.Delay(1);
    }
}

/// Everything the object was given to read from, closed.
pub fn closeSource(db: *DataTypesBase, own: *Data) void {
    const handle = own.handle orelse return;
    own.handle = null;
    switch (own.source_type) {
        dtc.DTST_FILE => db.dos_base.UnLock(@ptrCast(@alignCast(handle))),
        dtc.DTST_CLIPBOARD => {
            const ip = db.iffparse_base;
            const iff: *iffparse.IFFHandle = @ptrCast(@alignCast(handle));
            const clip: ?*iffparse.ClipboardHandle = @ptrFromInt(iff.stream);
            ip.CloseIFF(iff);
            ip.CloseClipboard(clip);
            ip.FreeIFF(iff);
        },
        else => {},
    }
}

/// The attributes among `tags` that are this class's. Whether anything
/// that shows changed.
fn setAttrs(db: *DataTypesBase, own: *Data, tags: ?[*]const TagItem, new: bool) bool {
    const ub = db.utility_base;
    var changed = false;
    var state = tags;
    while (ub.NextTagItem(&state)) |item| {
        const value: i32 = @truncate(@as(isize, @bitCast(item.data)));
        switch (item.tag) {
            // Where the view starts. Only a move counts as a change: an
            // object that reported one for being set to the place it is
            // already at would answer whoever set it with news of their
            // own value, and a bar beside it that follows what it
            // reports would set it again - the two of them telling each
            // other the same number for ever. The place it came from is
            // kept for whoever draws the difference, so that is only
            // written when there is a difference.
            dtc.DTA_TopVert => if (value != own.special.top_vert) {
                own.special.old_top_vert = own.special.top_vert;
                own.special.top_vert = value;
                changed = true;
            },
            dtc.DTA_TopHoriz => if (value != own.special.top_horiz) {
                own.special.old_top_horiz = own.special.top_horiz;
                own.special.top_horiz = value;
                changed = true;
            },
            dtc.DTA_VisibleVert => own.special.vis_vert = value,
            dtc.DTA_VisibleHoriz => own.special.vis_horiz = value,
            dtc.DTA_TotalVert => own.special.tot_vert = value,
            dtc.DTA_TotalHoriz => own.special.tot_horiz = value,
            dtc.DTA_VertUnit => own.special.vert_unit = @max(value, 1),
            dtc.DTA_HorizUnit => own.special.horiz_unit = @max(value, 1),
            dtc.DTA_NominalVert => own.nominal_vert = value,
            dtc.DTA_NominalHoriz => own.nominal_horiz = value,
            dtc.DTA_Title => {
                takeString(db, &own.title, @ptrFromInt(item.data));
                changed = true;
            },
            dtc.DTA_NodeName => own.node_name = @ptrFromInt(item.data),
            dtc.DTA_ObjName => own.obj_name = @ptrFromInt(item.data),
            dtc.DTA_ObjAuthor => own.obj_author = @ptrFromInt(item.data),
            dtc.DTA_ObjAnnotation => own.obj_annotation = @ptrFromInt(item.data),
            dtc.DTA_ObjCopyright => own.obj_copyright = @ptrFromInt(item.data),
            dtc.DTA_ObjVersion => own.obj_version = @ptrFromInt(item.data),
            dtc.DTA_TextAttr => own.text_attr = @ptrFromInt(item.data),
            dtc.DTA_TextFont => own.text_font = @ptrFromInt(item.data),
            dtc.DTA_Methods => own.methods = @ptrFromInt(item.data),
            dtc.DTA_TriggerMethods => own.trigger_methods = @ptrFromInt(item.data),
            dtc.DTA_ErrorLevel => own.error_level = value,
            dtc.DTA_ErrorNumber => own.error_number = value,
            dtc.DTA_ErrorString => own.error_string = @ptrFromInt(item.data),
            dtc.DTA_ObjectID => own.object_id = @truncate(item.data),
            dtc.DTA_UserData => own.user_data = item.data,
            dtc.DTA_Busy => own.busy = @intFromBool(item.data != 0),
            dtc.DTA_Sync => {
                own.sync = @intFromBool(item.data != 0);
                changed = true;
            },
            dtc.DTA_ControlPanel => own.control_panel = @intFromBool(item.data != 0),
            dtc.DTA_Immediate => own.immediate = @intFromBool(item.data != 0),
            dtc.DTA_Repeat => own.repeat = @intFromBool(item.data != 0),
            else => if (new) switch (item.tag) {
                dtc.DTA_Name => takeString(db, &own.name, @ptrFromInt(item.data)),
                dtc.DTA_SourceType => own.source_type = @truncate(item.data),
                dtc.DTA_Handle => own.handle = @ptrFromInt(item.data),
                dtc.DTA_SourceSize => own.source_size = item.data,
                dtc.DTA_SourceAddress => takeString(db, &own.source_address, @ptrFromInt(item.data)),
                dtc.DTA_FetchHook => own.fetch_hook = @ptrFromInt(item.data),
                dtc.DTA_DataType => own.data_type = @ptrFromInt(item.data),
                else => {},
            },
        }
    }
    return changed;
}

fn getAttr(own: *Data, attr: utility.Tag, storage: *usize) bool {
    storage.* = switch (attr) {
        dtc.DTA_TopVert => @bitCast(@as(isize, own.special.top_vert)),
        dtc.DTA_VisibleVert => @bitCast(@as(isize, own.special.vis_vert)),
        dtc.DTA_TotalVert => @bitCast(@as(isize, own.special.tot_vert)),
        dtc.DTA_VertUnit => @bitCast(@as(isize, own.special.vert_unit)),
        dtc.DTA_TopHoriz => @bitCast(@as(isize, own.special.top_horiz)),
        dtc.DTA_VisibleHoriz => @bitCast(@as(isize, own.special.vis_horiz)),
        dtc.DTA_TotalHoriz => @bitCast(@as(isize, own.special.tot_horiz)),
        dtc.DTA_HorizUnit => @bitCast(@as(isize, own.special.horiz_unit)),
        dtc.DTA_NominalVert => @bitCast(@as(isize, own.nominal_vert)),
        dtc.DTA_NominalHoriz => @bitCast(@as(isize, own.nominal_horiz)),
        dtc.DTA_Name => @intFromPtr(own.name),
        dtc.DTA_Title => @intFromPtr(own.title),
        dtc.DTA_NodeName => @intFromPtr(own.node_name),
        dtc.DTA_ObjName => @intFromPtr(own.obj_name),
        dtc.DTA_ObjAuthor => @intFromPtr(own.obj_author),
        dtc.DTA_ObjAnnotation => @intFromPtr(own.obj_annotation),
        dtc.DTA_ObjCopyright => @intFromPtr(own.obj_copyright),
        dtc.DTA_ObjVersion => @intFromPtr(own.obj_version),
        dtc.DTA_SourceType => own.source_type,
        dtc.DTA_Handle => @intFromPtr(own.handle),
        dtc.DTA_SourceSize => own.source_size,
        dtc.DTA_SourceAddress => @intFromPtr(own.source_address orelse own.name),
        dtc.DTA_FetchHook => @intFromPtr(own.fetch_hook),
        dtc.DTA_Link => @intFromPtr(no_link),
        // Every link of a class with no forms is fetched as it is.
        dtc.DTA_LinkMethod => @intFromPtr(link_get),
        dtc.DTA_LinkBody => 0,
        dtc.DTA_LinkBodyLength => 0,
        dtc.DTA_LinkType => @intFromPtr(no_link),
        dtc.DTA_DataType => @intFromPtr(own.data_type),
        dtc.DTA_BaseName => if (own.data_type) |dt| @intFromPtr(dt.header.base_name) else 0,
        dtc.DTA_GroupID => if (own.data_type) |dt| dt.header.group_id else 0,
        dtc.DTA_TextAttr => @intFromPtr(own.text_attr),
        dtc.DTA_TextFont => @intFromPtr(own.text_font),
        dtc.DTA_Methods => @intFromPtr(own.methods),
        dtc.DTA_TriggerMethods => @intFromPtr(own.trigger_methods),
        dtc.DTA_Data => @intFromPtr(own),
        dtc.DTA_ErrorLevel => @bitCast(@as(isize, own.error_level)),
        dtc.DTA_ErrorNumber => @bitCast(@as(isize, own.error_number)),
        dtc.DTA_ErrorString => @intFromPtr(own.error_string),
        dtc.DTA_ObjectID => own.object_id,
        dtc.DTA_UserData => own.user_data,
        dtc.DTA_Busy => own.busy,
        dtc.DTA_Sync => own.sync,
        dtc.DTA_ControlPanel => own.control_panel,
        dtc.DTA_Immediate => own.immediate,
        dtc.DTA_Repeat => own.repeat,
        dtc.DTA_LayoutProc => @intFromPtr(own.layout_proc),
        else => return false,
    };
    return true;
}

/// The class's part of an object, for the library's own calls and for a
/// subclass that asks for `DTA_Data`.
pub fn dataOf(db: *DataTypesBase, o: *Object) ?*Data {
    var storage: usize = 0;
    if (db.intuition_base.GetAttr(dtc.DTA_Data, o, &storage) == 0) return null;
    return @ptrFromInt(storage);
}

/// Where a view starts after `notches` of the wheel: an eighth of what
/// shows per notch, kept between the start and the last place that still
/// fills the view.
fn wheeled(top: i32, visible: i32, total: i32, notches: i32) i32 {
    if (notches == 0) return top;
    const per_notch: i64 = @max(@divTrunc(visible, 8), 1);
    const last: i64 = @max(@as(i64, total) - visible, 0);
    return @intCast(@min(@max(@as(i64, top) + per_notch * notches, 0), last));
}

fn dispatch(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const cl: *Class = @ptrCast(hook);
    const db: *DataTypesBase = @ptrFromInt(cl.user_data);
    const ib = db.intuition_base;
    const msg: *classusr.Msg = @ptrCast(@alignCast(message orelse return 0));
    const o: ?*Object = @ptrCast(object);

    switch (msg.method_id) {
        classusr.OM_NEW => {
            const made = ib.SendSuperMessage(cl, o, msg);
            if (made == 0) return 0;
            const obj: *Object = @ptrFromInt(made);
            const new: *classusr.OpSet = @ptrCast(@alignCast(msg));
            const own = classes.instData(Data, cl, obj);
            own.* = .{ .base = db };
            db.sys_base.InitSemaphore(&own.special.lock);
            _ = setAttrs(db, own, new.attr_list, true);
            return made;
        },
        classusr.OM_DISPOSE => {
            const own = classes.instData(Data, cl, o orelse return 0);
            // Nothing goes while the object is being laid out.
            waitForLayout(db, own);
            closeSource(db, own);
            takeString(db, &own.name, null);
            takeString(db, &own.title, null);
            takeString(db, &own.source_address, null);
            // The kind the file was recognised as is the object's, as
            // its source is: whoever disposes of the object gives it
            // back, and that is not always the program - an object put
            // in a layout goes when the layout does.
            if (own.data_type) |kind| {
                own.data_type = null;
                @import("../type/releasedatatype.zig").ReleaseDataType(db, kind);
            }
            return ib.SendSuperMessage(cl, o, msg);
        },
        classusr.OM_SET, classusr.OM_UPDATE => {
            const set: *classusr.OpSet = @ptrCast(@alignCast(msg));
            const own = classes.instData(Data, cl, o.?);
            var changed = ib.SendSuperMessage(cl, o, msg);
            if (setAttrs(db, own, set.attr_list, false)) changed = 1;
            // An update comes from something the object follows - the
            // scroller beside it, moving as it is dragged - and nothing
            // else will draw the answer to it. A set comes from the
            // program, which draws when it is ready.
            if (changed != 0 and msg.method_id == classusr.OM_UPDATE and set.gadget_info != null) {
                sdk.gadgets.support.redraw(ib, o.?, set.gadget_info);
            }
            return changed;
        },
        classusr.OM_GET => {
            const get: *classusr.OpGet = @ptrCast(@alignCast(msg));
            const own = classes.instData(Data, cl, o.?);
            if (getAttr(own, get.attr_id, get.storage)) return 1;
            return ib.SendSuperMessage(cl, o, msg);
        },
        // The view moved an eighth of what shows per notch, as the bars
        // beside it would move it: through the object's own update, so a
        // class above this one sees it and it is drawn, and its target told
        // the new tops, so the bars follow. An object that has nothing out
        // of view leaves the wheel to the window.
        gc.GM_WHEEL => {
            const wh: *gc.GpWheel = @ptrCast(@alignCast(msg));
            const own = classes.instData(Data, cl, o.?);
            const sp = &own.special;
            const scrolls = sp.tot_vert > sp.vis_vert or sp.tot_horiz > sp.vis_horiz;
            if (!scrolls) return 0;
            const top_vert = wheeled(sp.top_vert, sp.vis_vert, sp.tot_vert, wh.down);
            const top_horiz = wheeled(sp.top_horiz, sp.vis_horiz, sp.tot_horiz, wh.across);
            if (top_vert == sp.top_vert and top_horiz == sp.top_horiz) return 1;
            const tags = [_]utility.TagItem{
                .{ .tag = dtc.DTA_TopVert, .data = @bitCast(@as(isize, top_vert)) },
                .{ .tag = dtc.DTA_TopHoriz, .data = @bitCast(@as(isize, top_horiz)) },
                .{},
            };
            var update = classusr.OpUpdate{ .method_id = classusr.OM_UPDATE, .attr_list = &tags, .gadget_info = wh.gadget_info, .flags = 0 };
            _ = ib.SendMessage(o.?, @ptrCast(&update));
            sdk.gadgets.support.notify(ib, o.?, wh.gadget_info, &tags, 0);
            return 1;
        },
        // What the object would like to be, in pixels: its units are
        // what it counts in.
        gc.GM_DOMAIN => {
            const ask: *gc.GpDomain = @ptrCast(@alignCast(msg));
            const own = classes.instData(Data, cl, o.?);
            const width = own.nominal_horiz * own.special.horiz_unit;
            const height = own.nominal_vert * own.special.vert_unit;
            ask.domain = switch (ask.which) {
                gc.GDOMAIN_MINIMUM => .{ .width = 0, .height = 0 },
                gc.GDOMAIN_NOMINAL => .{ .width = width, .height = height },
                else => .{ .width = gc.GDOMAIN_UNLIMITED, .height = gc.GDOMAIN_UNLIMITED },
            };
            return 1;
        },
        // The work is done on a process, because whoever asked may not
        // wait for it.
        gc.GM_LAYOUT => {
            const lay: *gc.GpLayout = @ptrCast(@alignCast(msg));
            return @import("../layout/doasynclayout.zig").DoAsyncLayout(db, o.?, lay);
        },
        // What a format's class answers for itself; here they do
        // nothing, so an object of a class that has not been written yet
        // is still a gadget that behaves.
        dtc.DTM_PROCLAYOUT, dtc.DTM_ASYNCLAYOUT => return 0,
        dtc.DTM_FRAMEBOX => {
            const frame: *dtc.DtFrameBox = @ptrCast(@alignCast(msg));
            frame.frame_info.* = frame.contents_info.*;
            return 1;
        },
        dtc.DTM_REMOVEDTOBJECT,
        dtc.DTM_CLEARSELECTED,
        dtc.DTM_SELECT,
        dtc.DTM_COPY,
        dtc.DTM_WRITE,
        dtc.DTM_GOTO,
        dtc.DTM_TRIGGER,
        dtc.DTM_OBTAINDRAWINFO,
        dtc.DTM_DRAW,
        dtc.DTM_RELEASEDRAWINFO,
        => return 0,
        else => return ib.SendSuperMessage(cl, o, msg),
    }
}

/// datatypesclass made and put on the public list, from gadgetclass.
pub fn make(db: *DataTypesBase) ?*Class {
    const ib = db.intuition_base;
    const cl = ib.MakeClass(dtc.DATATYPESCLASS, classusr.GADGETCLASS, null, @sizeOf(Data)) orelse return null;
    cl.dispatcher.entry = &dispatch;
    cl.user_data = @intFromPtr(db);
    ib.AddClass(cl);
    return cl;
}
