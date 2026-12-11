// SPDX-License-Identifier: MPL-2.0
//! groupgclass: a gadget made of gadgets.
//!
//! Members go in with `OM_ADDMEMBER` and come out with `OM_REMMEMBER`, and
//! the group stands in for all of them: it draws each in turn, hands a
//! press to whichever one is under it, and passes on what that one
//! answers, so the window sees one gadget where the program keeps several.
//!
//! **A member is placed inside the group and kept in the window.** Its
//! `GA_Left` and `GA_Top` when it joins are where it sits in the group;
//! the group adds its own corner to them there and then, so from that
//! moment the member is a gadget of the window like any other and draws
//! itself where it is. The group grows to hold it - from no size at all
//! when it was made without one - unless its size is the window's
//! (`GA_RelWidth`, `GA_RelHeight`), which it keeps. Moving the group moves
//! every member by the same amount.
//!
//! What a member does reaches the window in the member's own name: a
//! member with `GA_RelVerify` let go over itself is the gadget of that
//! `IDCMP_GADGETUP`, not the group, which reports only for a member that
//! did not ask to (`activeMember`, and `_gadget.reporter`).
//!
//! **A hit test names the member under the point, or none.** The member
//! it finds is the one a press that follows goes to; a point over no
//! member leaves none, whatever an earlier hit test found - intuition asks
//! one each time the pointer passes from gadget to gadget, so the member
//! last passed over would otherwise still be the one with the input. A
//! class made from this one that answers for a part of its box itself,
//! where no member stands - a row of tabs - asks this class's hit test
//! first and then says whether the point is its own: a press there is
//! then its own, reported in its name, and not the last member's.
//!
//! **A member with the input keeps it while the pointer moves on.** From
//! the `GM_GOACTIVE` a member takes to the `GM_GOINACTIVE` that ends it,
//! a hit test names the member under the point (`memberUnder`) and leaves
//! the one with the input as it is: intuition hit-tests as the pointer
//! hovers from gadget to gadget while a line of text is being typed into,
//! and a group that handed the keys to whatever the pointer passed over
//! would give them to a member that never took them, which answers the
//! first event by giving up - and the line is never told it lost them,
//! so it goes on showing its cursor with nothing reaching it (since
//! intuition 1.131).
//!
//! **A clip on the group is a clip on its members** (`GA_ClipRect`): set
//! on the group, it is set on each of them, a member that joins takes the
//! group's, and one that leaves is unclipped again.
//!
//! **So is its window, and its requester.** A member that joins a group
//! already added to a window, or put up in a requester, is that window's
//! or that requester's gadget from then on - drawn there when the pointer
//! passes over it, and one `ActivateGadget` can give the keys to - and one
//! that leaves is the program's again. A class that makes its members as
//! it lays itself out, a ribbon folding its groups, needs nothing more.
//!
//! Disposing of the group disposes of its members, since they are its.

const sdk = @import("sdk");
const exec = sdk.exec;
const utility = sdk.utility;
const graphics = sdk.graphics;
const intuition = sdk.intuition;
const classes = intuition.classes;
const classusr = intuition.classusr;
const gc = intuition.gadgetclass;
const Class = classes.Class;
const Object = classes.Object;
const TagItem = utility.TagItem;
const IntuitionBase = @import("../intuition.zig").IntuitionBase;
const gadgetclass = @import("gadgetclass.zig");
const _gadget = @import("../gadget/_gadget.zig");

/// groupgclass's part of an object.
pub const Data = extern struct {
    /// Its members, on a list through each object's own node - the one
    /// `OM_ADDTAIL` puts there and `NextObject` walks. A list rather than a
    /// fixed few, so that a group holds what it is given and anything that
    /// can walk a list of objects can walk this one.
    members: exec.MinList = .{},
    /// The member with the input, while one has it (`holding`); otherwise
    /// the member under the point of the last hit test, null when it was
    /// over none: the one that goes active.
    active: ?*Object = null,
    /// The member under the point of the last hit test, null when it was
    /// over none, whether or not another has the input: the one the
    /// pointer hovers.
    under: ?*Object = null,
    /// A member has the input: from the `GM_GOACTIVE` it took to the
    /// `GM_GOINACTIVE` that ends it. A hit test meanwhile leaves `active`.
    holding: u8 = 0,
    pad: [3]u8 = .{ 0, 0, 0 },
};

/// Each member in turn.
const Walk = struct {
    ib: *IntuitionBase,
    state: ?*exec.MinNode,

    fn over(ib: *IntuitionBase, p: *Data) Walk {
        return .{ .ib = ib, .state = p.members.head };
    }

    fn next(w: *Walk) ?*Object {
        return w.ib.iface().NextObject(&w.state);
    }
};

/// Make groupgclass, from gadgetclass, and put it on the public list.
pub fn make(ib: *IntuitionBase) ?*Class {
    const it = ib.iface();
    const cl = it.MakeClass(classusr.GROUPGCLASS, classusr.GADGETCLASS, null, @sizeOf(Data)) orelse return null;
    cl.dispatcher.entry = &dispatch;
    cl.user_data = @intFromPtr(ib);
    it.AddClass(cl);
    return cl;
}

fn own(cl: *Class, o: *Object) *Data {
    return classes.instData(Data, cl, o);
}

/// A group's list of members, to be walked with `NextObject`; null for
/// anything that is not a group.
pub fn memberList(ib: *IntuitionBase, o: *Object) ?*exec.MinList {
    var cl: ?*Class = classes.objectClass(o);
    while (cl) |c| : (cl = c.super) {
        if (c == ib.group_class) return &own(c, o).members;
    }
    return null;
}

/// The member of a group that has the input - the one under the point of
/// the last hit test, until it is done - or null, and null for anything
/// that is not a group. A hit test while a member has the input does not
/// change it.
pub fn activeMember(ib: *IntuitionBase, o: *Object) ?*Object {
    var cl: ?*Class = classes.objectClass(o);
    while (cl) |c| : (cl = c.super) {
        if (c == ib.group_class) return own(c, o).active;
    }
    return null;
}

/// The member of a group under the point of its last hit test - the one
/// the pointer hovers, whichever member has the input - or null, and null
/// for anything that is not a group.
pub fn memberUnder(ib: *IntuitionBase, o: *Object) ?*Object {
    var cl: ?*Class = classes.objectClass(o);
    while (cl) |c| : (cl = c.super) {
        if (c == ib.group_class) return own(c, o).under;
    }
    return null;
}

/// Where a gadget is, with `GA_Rel*` worked out against the room it is
/// measured in - which is the window's, since a member is a gadget of the
/// window once it has joined. Without the GadgetInfo there is no room to
/// measure against and the raw edges are all there is.
fn cornerOf(ib: *IntuitionBase, o: *Object, gi: ?*classusr.GadgetInfo) _gadget.Box {
    const g = gadgetclass.gadgetOf(ib, o);
    if (gi) |info| return _gadget.boxIn(g, info.domain_width, info.domain_height);
    return .{ .left = g.left, .top = g.top, .width = g.width, .height = g.height };
}

/// Whether a member's box reaches into what its GadgetInfo lets it draw
/// on - all of the room, unless the drawing is of part of it.
fn reaches(ib: *IntuitionBase, o: *Object, gi: *classusr.GadgetInfo) bool {
    const b = cornerOf(ib, o, gi);
    const clip = gi.clip;
    return b.left < clip.max_x and b.left + b.width > clip.min_x and b.top < clip.max_y and b.top + b.height > clip.min_y;
}

/// A member put somewhere else. The GadgetInfo goes with it, because that
/// is what tells the member which window it is in - without one it changes
/// where it thinks it is and never draws itself there.
fn moveTo(ib: *IntuitionBase, o: *Object, gi: ?*classusr.GadgetInfo, left: i32, top: i32) void {
    const tags = [_]TagItem{
        .{ .tag = gc.GA_Left, .data = @bitCast(@as(isize, left)) },
        .{ .tag = gc.GA_Top, .data = @bitCast(@as(isize, top)) },
        .{},
    };
    var set = classusr.OpSet{ .method_id = classusr.OM_SET, .attr_list = &tags, .gadget_info = gi };
    _ = ib.iface().SendMessage(o, @ptrCast(&set));
}

/// Every member clipped as the group is.
fn clipMembers(ib: *IntuitionBase, cl: *Class, o: *Object) void {
    const clip = &gadgetclass.gadgetOf(ib, o).clip;
    var walk = Walk.over(ib, own(cl, o));
    while (walk.next()) |member| clipOne(ib, member, clip);
}

fn clipOne(ib: *IntuitionBase, member: *Object, clip: *const graphics.Rect) void {
    const tags = [_]TagItem{ .{ .tag = gc.GA_ClipRect, .data = @intFromPtr(clip) }, .{} };
    _ = ib.iface().SetAttrsTagList(member, &tags);
}

/// The member a point in the group is over. The point comes in relative
/// to the group. It is the member under the point from now on, and the
/// member with the input unless one has it already; a point over none
/// leaves none: nothing stays from an earlier hit test.
fn propagateHit(ib: *IntuitionBase, cl: *Class, o: *Object, gi: ?*classusr.GadgetInfo, x: i32, y: i32) ?*Object {
    const p = own(cl, o);
    const found = memberAt(ib, p, o, gi, x, y);
    p.under = found;
    if (p.holding == 0) p.active = found;
    return found;
}

/// The enabled member a point in the group is over, asked in its own
/// coordinates; null over none, or over a disabled one.
fn memberAt(ib: *IntuitionBase, p: *Data, o: *Object, gi: ?*classusr.GadgetInfo, x: i32, y: i32) ?*Object {
    const it = ib.iface();
    const group = cornerOf(ib, o, gi);
    // Back to the window's coordinates, which is what a member's own left
    // and top are counted in once it has joined.
    const at_x = x + group.left;
    const at_y = y + group.top;
    var walk = Walk.over(ib, p);
    while (walk.next()) |member| {
        const b = cornerOf(ib, member, gi);
        const in_x = at_x - b.left;
        const in_y = at_y - b.top;
        if (in_x < 0 or in_y < 0 or in_x >= b.width or in_y >= b.height) continue;
        var ht = gc.GpHitTest{ .gadget_info = gi, .mouse = .{ .x = in_x, .y = in_y } };
        if (it.SendMessage(member, @ptrCast(&ht)) == 0) continue;
        if (gadgetclass.gadgetOf(ib, member).flags & gadgetclass.GFLG_DISABLED != 0) return null;
        return member;
    }
    return null;
}

/// A member's mouse: the group's, less how far the member is from the
/// group's own corner.
fn translate(ib: *IntuitionBase, o: *Object, member: *Object, gi: ?*classusr.GadgetInfo, mouse: graphics.Point) graphics.Point {
    const group = cornerOf(ib, o, gi);
    const b = cornerOf(ib, member, gi);
    return .{ .x = mouse.x - (b.left - group.left), .y = mouse.y - (b.top - group.top) };
}

fn dispatch(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const cl: *Class = @ptrCast(hook);
    const ib: *IntuitionBase = @ptrFromInt(cl.user_data);
    const it = ib.iface();
    const msg: *classusr.Msg = @ptrCast(@alignCast(message orelse return 0));
    const o: ?*Object = @ptrCast(object);

    switch (msg.method_id) {
        classusr.OM_NEW => {
            const made = it.SendSuperMessage(cl, o, msg);
            if (made == 0) return 0;
            const p = own(cl, @ptrFromInt(made));
            p.* = .{};
            // A list has to be told it is empty: its head points at its own
            // tail until something joins.
            p.members.init();
            // A group is as big as its members make it, and starts with
            // none: not gadgetclass's default box, which would stand round
            // members smaller than it as room nothing is in. A size it is
            // given - its own, or the window's less some (`GA_RelWidth`) -
            // it keeps.
            const new: *classusr.OpSet = @ptrCast(@alignCast(msg));
            const ub = ib.utility_base;
            const g = gadgetclass.gadgetOf(ib, @ptrFromInt(made));
            if (ub.FindTagItem(gc.GA_Width, new.attr_list) == null and ub.FindTagItem(gc.GA_RelWidth, new.attr_list) == null) g.width = 0;
            if (ub.FindTagItem(gc.GA_Height, new.attr_list) == null and ub.FindTagItem(gc.GA_RelHeight, new.attr_list) == null) g.height = 0;
            return made;
        },
        classusr.OM_DISPOSE => {
            const p = own(cl, o orelse return 0);
            // Off the list before it is freed: the node being walked is in
            // the object about to go.
            while (true) {
                var state: ?*exec.MinNode = p.members.head;
                const member = it.NextObject(&state) orelse break;
                var off = classusr.Msg{ .method_id = classusr.OM_REMOVE };
                _ = it.SendMessage(member, &off);
                it.DisposeObject(member);
            }
            return it.SendSuperMessage(cl, o, msg);
        },
        classusr.OM_SET, classusr.OM_UPDATE => {
            // Moving the group moves what is in it by the same amount.
            const set: *classusr.OpSet = @ptrCast(@alignCast(msg));
            const was = cornerOf(ib, o.?, set.gadget_info);
            const changed = it.SendSuperMessage(cl, o, msg);
            const now = cornerOf(ib, o.?, set.gadget_info);
            const dx = now.left - was.left;
            const dy = now.top - was.top;
            if (dx != 0 or dy != 0) {
                const p = own(cl, o.?);
                var walk = Walk.over(ib, p);
                while (walk.next()) |member| {
                    const b = cornerOf(ib, member, set.gadget_info);
                    moveTo(ib, member, set.gadget_info, b.left + dx, b.top + dy);
                }
            }
            if (ib.utility_base.FindTagItem(gc.GA_ClipRect, set.attr_list) != null) clipMembers(ib, cl, o.?);
            return changed;
        },
        classusr.OM_ADDMEMBER => {
            const m: *classusr.OpMember = @ptrCast(@alignCast(msg));
            const p = own(cl, o.?);
            const member = m.object;
            var tail = classusr.OpAddTail{ .method_id = classusr.OM_ADDTAIL, .list = @ptrCast(&p.members) };
            if (it.SendMessage(member, @ptrCast(&tail)) == 0) return 0;
            // Where it says it is, is where it is in the group: the group
            // grows to hold it, and then it is put there in the window,
            // which is where a member's own left and top count from
            // thereafter.
            const b = cornerOf(ib, member, null);
            const group = gadgetclass.gadgetOf(ib, o.?);
            // A group sized by its window (`GA_RelWidth`, `GA_RelHeight`)
            // keeps that size: its width and height are then what it is
            // less than the window's room, not a size to grow - a layout
            // filling a window, a child of it shown again.
            if (group.flags & gadgetclass.GFLG_RELWIDTH == 0) group.width = @max(group.width, b.left + b.width);
            if (group.flags & gadgetclass.GFLG_RELHEIGHT == 0) group.height = @max(group.height, b.top + b.height);
            moveTo(ib, member, null, group.left + b.left, group.top + b.top);
            clipOne(ib, member, &group.clip);
            // A group already in a window or a requester takes the member
            // there with it, as adding the group took the ones it had.
            _gadget.claim(ib, member, group.window, group.requester);
            return 1;
        },
        classusr.OM_REMMEMBER => {
            const m: *classusr.OpMember = @ptrCast(@alignCast(msg));
            const p = own(cl, o.?);
            var walk = Walk.over(ib, p);
            while (walk.next()) |member| {
                if (member != m.object) continue;
                // Put back where it said it was when it joined, so that a
                // member handed to another group is placed once and not
                // twice. The reference leaves it moved and says so
                // (ggclass.c:204, "not recalculating gadget box"); a member
                // that cannot be moved between groups is worth the two
                // lines it takes to fix.
                const group = cornerOf(ib, o.?, null);
                const b = cornerOf(ib, member, null);
                moveTo(ib, member, null, b.left - group.left, b.top - group.top);
                // Nor is it cut to a group it is no longer in.
                const unclip = [_]TagItem{ .{ .tag = gc.GA_ClipRect, .data = 0 }, .{} };
                _ = it.SetAttrsTagList(member, &unclip);
                var off = classusr.Msg{ .method_id = classusr.OM_REMOVE };
                _ = it.SendMessage(member, &off);
                _gadget.claim(ib, member, null, null);
                if (p.active == m.object) p.active = null;
                if (p.under == m.object) p.under = null;
                return 1;
            }
            return 0;
        },
        // It is the size its members make it, and no other.
        gc.GM_DOMAIN => {
            const ask: *gc.GpDomain = @ptrCast(@alignCast(msg));
            const g = gadgetclass.gadgetOf(ib, o.?);
            ask.domain = .{ .width = g.width, .height = g.height };
            return 1;
        },
        gc.GM_HITTEST => {
            const ht: *gc.GpHitTest = @ptrCast(@alignCast(msg));
            return if (propagateHit(ib, cl, o.?, ht.gadget_info, ht.mouse.x, ht.mouse.y) != null) gc.GMR_GADGETHIT else 0;
        },
        // Only the window's own gadgets hear that the room changed, so a
        // group tells its members - a layout among them lays itself out.
        gc.GM_LAYOUT => {
            const p = own(cl, o.?);
            var walk = Walk.over(ib, p);
            while (walk.next()) |member| _ = it.SendMessage(member, @ptrCast(msg));
            return 0;
        },
        gc.GM_RENDER => {
            // A member is a gadget of the window with a box of its own, so
            // it needs nothing said to it but the message as it came - and
            // nothing at all when its box is outside what is being drawn
            // (`GadgetInfo.clip`): a room drawn a band at a time draws each
            // member only in the bands it reaches into.
            const r: *gc.GpRender = @ptrCast(@alignCast(msg));
            const p = own(cl, o.?);
            var walk = Walk.over(ib, p);
            while (walk.next()) |member| {
                if (r.gadget_info) |info| if (!reaches(ib, member, info)) continue;
                _ = it.SendMessage(member, @ptrCast(msg));
            }
            return 0;
        },
        // Each member in turn until one takes the key. The first to take
        // it names itself, so that a group inside a group hands back the
        // gadget that did the work rather than the group it is in.
        gc.GM_KEY => {
            const k: *gc.GpKey = @ptrCast(@alignCast(msg));
            const p = own(cl, o.?);
            var walk = Walk.over(ib, p);
            while (walk.next()) |member| {
                const answer = it.SendMessage(member, @ptrCast(msg));
                if (answer != gc.GMKR_NOTHING) {
                    if (k.gadget == null) k.gadget = member;
                    return answer;
                }
            }
            return gc.GMKR_NOTHING;
        },
        // To the member under the pointer, found by its box alone - a hit
        // test would mark it as the member with the input - with the point
        // in its own coordinates.
        gc.GM_WHEEL => {
            const wh: *gc.GpWheel = @ptrCast(@alignCast(msg));
            const p = own(cl, o.?);
            const group = cornerOf(ib, o.?, wh.gadget_info);
            const at_x = wh.mouse.x + group.left;
            const at_y = wh.mouse.y + group.top;
            var walk = Walk.over(ib, p);
            while (walk.next()) |member| {
                const b = cornerOf(ib, member, wh.gadget_info);
                const in_x = at_x - b.left;
                const in_y = at_y - b.top;
                if (in_x < 0 or in_y < 0 or in_x >= b.width or in_y >= b.height) continue;
                if (gadgetclass.gadgetOf(ib, member).flags & gadgetclass.GFLG_DISABLED != 0) return 0;
                var one = wh.*;
                one.mouse = .{ .x = in_x, .y = in_y };
                const answer = it.SendMessage(member, @ptrCast(&one));
                // The gadget that took it, named as GM_KEY names it: the
                // innermost, which a group inside this one has named.
                if (answer != gc.GMWR_NOTHING and wh.gadget == null) wh.gadget = one.gadget orelse member;
                return answer;
            }
            return 0;
        },
        gc.GM_GOACTIVE => {
            const in: *gc.GpInput = @ptrCast(@alignCast(msg));
            const p = own(cl, o.?);
            // Nothing under the press to hand it to: the group refuses it
            // rather than swallowing it, so the press can be reconsidered.
            const member = p.active orelse return gc.GMR_REUSE;
            var one = gc.GpInput{
                .method_id = gc.GM_GOACTIVE,
                .gadget_info = in.gadget_info,
                .event = in.event,
                .termination = in.termination,
                .mouse = translate(ib, o.?, member, in.gadget_info, in.mouse),
            };
            // Which member has the input is let go of in GM_GOINACTIVE and
            // nowhere else: that is the message telling the member it is
            // done, and it cannot be sent to a member already forgotten.
            // Until then a hit test - the pointer hovering another member
            // - does not change it.
            const result = it.SendMessage(member, @ptrCast(&one));
            if (result == gc.GMR_MEACTIVE) p.holding = 1;
            return result;
        },
        gc.GM_HANDLEINPUT => {
            const in: *gc.GpInput = @ptrCast(@alignCast(msg));
            const p = own(cl, o.?);
            const member = p.active orelse return gc.GMR_NOREUSE;
            var one = gc.GpInput{
                .method_id = gc.GM_HANDLEINPUT,
                .gadget_info = in.gadget_info,
                .event = in.event,
                .termination = in.termination,
                .mouse = translate(ib, o.?, member, in.gadget_info, in.mouse),
            };
            return it.SendMessage(member, @ptrCast(&one));
        },
        gc.GM_GOINACTIVE => {
            const gi: *gc.GpGoInactive = @ptrCast(@alignCast(msg));
            const p = own(cl, o.?);
            p.holding = 0;
            const member = p.active orelse return 0;
            var one = gc.GpGoInactive{ .gadget_info = gi.gadget_info, .abort = gi.abort };
            _ = it.SendMessage(member, @ptrCast(&one));
            p.active = null;
            return 0;
        },
        else => return it.SendSuperMessage(cl, o, msg),
    }
}
