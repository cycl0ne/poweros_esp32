// SPDX-License-Identifier: MIT
//! `zoom` (CSS Viewport 1's §5, as Blink has it since Chrome 128; 1.33):
//! an element's lengths multiplied by its effective zoom - its `zoom`
//! times its parent's effective zoom, on up to the root.
//!
//! A style is worked out unzoomed, as CSS Viewport computes it and
//! getComputedStyle answers it: an `em` is the font's size before the
//! zoom, a `vw` the viewport's hundredth, `inherit` and what is
//! inherited the parent's value before its zoom (`scaledStyle`, the
//! parent's style with its lengths divided by its effective zoom). Once
//! worked out, every length of it is multiplied by the element's own
//! effective zoom (`scaleBuilder`), as Blink keeps them in its computed
//! style: what the layout and the painting take. Percentages, numbers
//! and angles are as they are; a calculation's lengths are multiplied
//! inside it. A border's, an outline's and a column rule's width are
//! snapped once zoomed, as Blink snaps them (`computed.borderWidth`
//! snaps the zoomed width and keeps it divided by the zoom).
//!
//! Not here: what is not a length of the style - a picture's natural
//! size, an inline SVG's own units, `path()`'s coordinates -, which the
//! layout multiplies by the effective zoom itself.

const std = @import("std");
const css = @import("sdk").css;
const computed = @import("computed.zig");
const calc = @import("calc.zig");
const properties = @import("properties.zig");
const Memory = @import("memory.zig").Memory;
const Error = computed.Error;

/// Every length of a group multiplied by `factor`: the lists and the
/// calculations it points to made again in the cascade's memory - kept
/// once where the cascade keeps values once (`computed.Kept`).
pub const Scale = struct {
    factor: f64,
    context: *const computed.Context,
    /// Widths of borders, outlines and column rules snapped as Blink
    /// snaps them, once zoomed: not where a style is unzoomed.
    snap: bool = false,

    fn px(s: *const Scale, v: f32) f32 {
        return @floatCast(@as(f64, v) * s.factor);
    }

    /// A border's width: snapped where zoomed, the float's error of
    /// zooming back what was snapped zoomed taken off first.
    fn width(s: *const Scale, v: f32) f32 {
        if (!s.snap) return s.px(v);
        if (v <= 0) return 0;
        return @floatCast(computed.snapBorder(@as(f64, v) * s.factor + 1e-3));
    }

    fn lp(s: *const Scale, v: *css.LengthPercentage) Error!void {
        v.px = s.px(v.px);
        if (v.kind == .expression) if (v.expression) |e| {
            v.expression = try s.expression(e);
        };
    }

    fn size(s: *const Scale, v: *css.Size) Error!void {
        try s.lp(&v.value);
    }

    fn radius(s: *const Scale, v: *css.Radius) Error!void {
        try s.lp(&v.horizontal);
        try s.lp(&v.vertical);
    }

    fn pair(s: *const Scale, v: *css.LengthPair) Error!void {
        try s.lp(&v.x);
        try s.lp(&v.y);
    }

    /// A calculation's lengths multiplied: its tree copied, each length
    /// in it (in pixels once simplified) scaled. Min, max, clamp, round
    /// and the rest scale with their lengths; a length over a length is
    /// the same number.
    fn expression(s: *const Scale, e: *const css.Calc) Error!*const css.Calc {
        const from: *const computed.Expression = @ptrCast(@alignCast(e));
        const memory = s.context.memory;
        var tree: calc.Tree = .{};
        errdefer tree.deinit(memory);
        if (!tree.nodes.appendSlice(memory, from.tree.nodes.items())) return error.OutOfMemory;
        if (!tree.kids.appendSlice(memory, from.tree.kids.items())) return error.OutOfMemory;
        for (tree.nodes.items()) |*n| {
            if (n.op == .value and n.unit == .px) n.number *= s.factor;
        }
        return @ptrCast(try computed.keepTreeIn(s.context, &tree, from.root));
    }

    /// A list of `count` items each scaled by `each`, kept as the
    /// style's lists are.
    fn list(s: *const Scale, comptime T: type, items: ?[*]const T, count: u32, comptime each: fn (*const Scale, *T) Error!void) Error!?[*]const T {
        const p = items orelse return null;
        if (count == 0) return items;
        const memory = s.context.memory;
        const copy = memory.alloc(T, count) orelse return error.OutOfMemory;
        defer memory.free(T, copy);
        @memcpy(copy, p[0..count]);
        for (copy) |*x| try each(s, x);
        return try computed.keepSliceIn(s.context, T, copy);
    }

    fn lpItem(s: *const Scale, v: *css.LengthPercentage) Error!void {
        try s.lp(v);
    }

    fn filter(s: *const Scale, f: *css.Filter) Error!void {
        switch (f.kind) {
            .blur => f.amount = s.px(f.amount),
            .drop_shadow => {
                f.x = s.px(f.x);
                f.y = s.px(f.y);
                f.blur = s.px(f.blur);
            },
            else => {},
        }
    }

    /// A transform's lengths: a translation's, `perspective()`'s, a
    /// matrix's translation - and `matrix3d()`'s perspective divided -,
    /// as Blink zooms a transform (`TransformationMatrix::Zoom`).
    fn transform(s: *const Scale, t: *css.Transform) Error!void {
        switch (t.kind) {
            .translate => {
                try s.lp(&t.x);
                try s.lp(&t.y);
            },
            .translate3d => {
                try s.lp(&t.x);
                try s.lp(&t.y);
                t.values[0] = s.px(t.values[0]);
            },
            .perspective => if (std.math.isFinite(t.values[0])) {
                t.values[0] = s.px(t.values[0]);
            },
            .matrix => {
                t.values[4] = s.px(t.values[4]);
                t.values[5] = s.px(t.values[5]);
            },
            .matrix3d => {
                for ([_]usize{ 12, 13, 14 }) |k| t.values[k] = s.px(t.values[k]);
                for ([_]usize{ 3, 7, 11 }) |k| t.values[k] = @floatCast(@as(f64, t.values[k]) / s.factor);
            },
            else => {},
        }
    }

    fn shadow(s: *const Scale, sh: *css.Shadow) Error!void {
        sh.x = s.px(sh.x);
        sh.y = s.px(sh.y);
        sh.blur = s.px(sh.blur);
        sh.spread = s.px(sh.spread);
    }

    fn backgroundSize(s: *const Scale, v: *css.BackgroundSize) Error!void {
        try s.size(&v.width);
        try s.size(&v.height);
    }

    fn command(s: *const Scale, c: *css.ShapeCommand) Error!void {
        for (&c.point) |*v| try s.lp(v);
        for (&c.control) |*v| try s.lp(v);
        for (&c.radius) |*v| try s.lp(v);
    }

    fn shape(s: *const Scale, v: *css.ShapeOutside) Error!void {
        for (&v.lengths) |*x| try s.lp(x);
        for (&v.at) |*x| try s.lp(x);
        for (&v.round) |*x| try s.radius(x);
        // Two lengths a point.
        v.points = try s.list(css.LengthPercentage, v.points, v.point_count * 2, lpItem);
        v.commands = try s.list(css.ShapeCommand, v.commands, v.command_count, command);
    }

    fn stop(s: *const Scale, v: *css.ColourStop) Error!void {
        try s.lp(&v.position);
    }

    fn gradient(s: *const Scale, g: *css.Gradient) Error!void {
        for (&g.size) |*x| try s.lp(x);
        for (&g.at) |*x| try s.lp(x);
        g.stops = try s.list(css.ColourStop, g.stops, g.stop_count, stop);
    }

    /// A picture's gradient, or `image-set()`'s choices, made again.
    fn image(s: *const Scale, v: *css.Image) Error!void {
        switch (v.kind) {
            .gradient => if (v.gradient) |g| {
                var copy = g.*;
                try s.gradient(&copy);
                v.gradient = &(try computed.keepSliceIn(s.context, css.Gradient, &.{copy}))[0];
            },
            .image_set, .cross_fade => v.options = try s.list(css.ImageOption, v.options, v.option_count, option),
            else => {},
        }
    }

    fn option(s: *const Scale, v: *css.ImageOption) Error!void {
        try s.image(&v.image);
    }

    fn breadth(s: *const Scale, v: *css.TrackBreadth) Error!void {
        try s.lp(&v.value);
    }

    fn trackSize(s: *const Scale, v: *css.TrackSize) Error!void {
        try s.breadth(&v.min);
        try s.breadth(&v.max);
    }

    fn trackItem(s: *const Scale, v: *css.TrackItem) Error!void {
        try s.trackSize(&v.size);
    }

    fn trackList(s: *const Scale, v: *css.TrackList) Error!void {
        v.items = try s.list(css.TrackItem, v.items, v.count, trackItem);
    }

    fn viewInset(s: *const Scale, v: *css.ViewInset) Error!void {
        try s.lp(&v.start.length);
        try s.lp(&v.end.length);
    }

    fn timeline(s: *const Scale, v: *css.Timeline) Error!void {
        try s.viewInset(&v.inset);
    }

    fn rangeEdge(s: *const Scale, v: *css.RangeEdge) Error!void {
        try s.lp(&v.offset);
    }

    // --- the groups ----------------------------------------------------------------

    pub fn font(s: *const Scale, f: *css.Font) Error!void {
        // No more than Blink keeps (`css.Font.size`).
        f.size = @min(s.px(f.size), 10000);
        if (f.line_height.kind == .length) f.line_height.value = s.px(f.line_height.value);
    }

    pub fn text(s: *const Scale, t: *css.Text) Error!void {
        try s.lp(&t.text_indent.value);
        try s.lp(&t.letter_spacing.value);
        try s.lp(&t.word_spacing);
        if (t.tab_size.is_length) t.tab_size.value = s.px(t.tab_size.value);
        try s.lp(&t.text_underline_offset.value);
    }

    pub fn painting(s: *const Scale, p: *css.Painting) Error!void {
        try s.lp(&p.stroke_width);
        p.stroke_dasharray = try s.list(css.LengthPercentage, p.stroke_dasharray, p.dash_count, lpItem);
        try s.lp(&p.stroke_dashoffset);
    }

    pub fn box(s: *const Scale, b: *css.Box) Error!void {
        try s.size(&b.width);
        try s.size(&b.height);
        try s.size(&b.min_width);
        try s.size(&b.min_height);
        try s.size(&b.max_width);
        try s.size(&b.max_height);
        try s.lp(&b.vertical_align.value);
        try s.lp(&b.text_decoration_thickness.value);
        try s.lp(&b.text_decoration_inset.start);
        try s.lp(&b.text_decoration_inset.end);
        try s.lp(&b.transform_origin.x);
        try s.lp(&b.transform_origin.y);
        b.transform_origin.z = s.px(b.transform_origin.z);
        b.filters = try s.list(css.Filter, b.filters, b.filter_count, filter);
        b.transforms = try s.list(css.Transform, b.transforms, b.transform_count, transform);
    }

    pub fn edges(s: *const Scale, e: *css.Edges) Error!void {
        for (&e.margin) |*v| try s.size(v);
        for (&e.padding) |*v| try s.lp(v);
        for (&e.border_width) |*v| v.* = s.width(v.*);
        for (&e.radius) |*v| try s.radius(v);
    }

    pub fn position(s: *const Scale, p: *css.Position) Error!void {
        for (&p.inset) |*v| try s.size(v);
    }

    pub fn background(s: *const Scale, b: *css.Background) Error!void {
        b.positions_x = try s.list(css.LengthPercentage, b.positions_x, b.position_x_count, lpItem);
        b.positions_y = try s.list(css.LengthPercentage, b.positions_y, b.position_y_count, lpItem);
        b.sizes = try s.list(css.BackgroundSize, b.sizes, b.size_count, backgroundSize);
    }

    pub fn shapeGroup(s: *const Scale, sh: *css.Shape) Error!void {
        try s.lp(&sh.baseline_shift_value);
        // The geometry properties (1.49); `d`'s path data is the
        // layout's to zoom, as `path()`'s are.
        inline for (.{ "x", "y", "cx", "cy", "r", "rx", "ry" }) |name| try s.lp(&@field(sh, name));
    }

    pub fn layout(s: *const Scale, l: *css.Layout) Error!void {
        for (&l.border_spacing) |*v| v.* = s.px(v.*);
        try s.size(&l.flex_basis);
        try s.lp(&l.row_gap.value);
        try s.lp(&l.column_gap.value);
        l.overflow_clip_margin = s.px(l.overflow_clip_margin);
        try s.shape(&l.shape_outside);
        try s.lp(&l.shape_margin);
    }

    pub fn effectsGroup(s: *const Scale, e: *css.Effects) Error!void {
        e.background_images = try s.list(css.Image, e.background_images, e.background_image_count, image);
        try s.image(&e.list_style_image);
        e.content_images = try s.list(css.Image, e.content_images, e.content_image_count, image);
        try s.image(&e.shape_outside_image);
        e.box_shadows = try s.list(css.Shadow, e.box_shadows, e.box_shadow_count, shadow);
        e.text_shadows = try s.list(css.Shadow, e.text_shadows, e.text_shadow_count, shadow);
        e.outline_width = s.width(e.outline_width);
        e.outline_offset = s.px(e.outline_offset);
        try s.image(&e.border_image.source);
        for (&e.border_image.width) |*w| try s.lp(&w.value);
        for (&e.border_image.outset) |*o| if (o.length) {
            o.value = s.px(o.value);
        };
        try s.pair(&e.object_position);
        e.backdrop_filters = try s.list(css.Filter, e.backdrop_filters, e.backdrop_filter_count, filter);
        try s.shape(&e.clip_path.shape);
        for (&e.border_shape.shapes) |*one| try s.shape(&one.shape);
        e.mask_images = try s.list(css.Image, e.mask_images, e.mask_image_count, image);
        e.mask_positions = try s.list(css.LengthPair, e.mask_positions, e.mask_position_count, pair);
        e.mask_sizes = try s.list(css.BackgroundSize, e.mask_sizes, e.mask_size_count, backgroundSize);
        try s.lp(&e.translate.x);
        try s.lp(&e.translate.y);
        e.translate.z = s.px(e.translate.z);
        try s.shape(&e.offset_path.shape);
        for (&e.offset_path.ray_at) |*v| try s.lp(v);
        try s.lp(&e.offset_distance);
        try s.lp(&e.offset_position.x);
        try s.lp(&e.offset_position.y);
        try s.lp(&e.offset_anchor.x);
        try s.lp(&e.offset_anchor.y);
        e.text_stroke_width = s.px(e.text_stroke_width);
        if (!e.perspective.none) e.perspective.length = s.px(e.perspective.length);
        try s.pair(&e.perspective_origin);
        // `clip`'s edges (1.42).
        for (&e.clip.edges) |*v| v.* = s.px(v.*);
        // `object-view-box`'s insets (1.47), of the zoomed natural size
        // the layout takes, as Chrome 159 zooms them
        // (object-view-box-zoom).
        for (&e.object_view_box.inset) |*v| try s.lp(v);
        for (&e.object_view_box.round) |*v| try s.radius(v);
    }

    pub fn gridGroup(s: *const Scale, g: *css.Grid) Error!void {
        try s.trackList(&g.template_columns);
        try s.trackList(&g.template_rows);
        g.auto_columns = try s.list(css.TrackSize, g.auto_columns, g.auto_column_count, trackSize);
        g.auto_rows = try s.list(css.TrackSize, g.auto_rows, g.auto_row_count, trackSize);
    }

    pub fn uiGroup(s: *const Scale, u: *css.UI) Error!void {
        for (&u.scroll_padding) |*v| try s.lp(v);
        for (&u.scroll_margin) |*v| v.* = s.px(v.*);
    }

    pub fn containmentGroup(s: *const Scale, c: *css.Containment) Error!void {
        c.intrinsic_width.length = s.px(c.intrinsic_width.length);
        c.intrinsic_height.length = s.px(c.intrinsic_height.length);
    }

    pub fn columnsGroup(s: *const Scale, c: *css.Columns) Error!void {
        c.width = s.px(c.width);
        c.height = s.px(c.height);
        c.rule_width = s.width(c.rule_width);
    }

    /// The rules' widths, snapped as a border's, and their ends' insets
    /// (1.42).
    pub fn gapsGroup(s: *const Scale, g: *css.Gaps) Error!void {
        for ([_]*css.GapRules{ &g.column, &g.row }) |r| {
            r.widths.items = try s.list(f32, r.widths.items, r.widths.count, gapWidth);
            for (&r.cap) |*inset| try s.lp(&inset.value);
            for (&r.junction) |*inset| try s.lp(&inset.value);
        }
    }

    fn gapWidth(s: *const Scale, v: *f32) Error!void {
        v.* = s.width(v.*);
    }

    pub fn animationsGroup(s: *const Scale, a: *css.Animations) Error!void {
        a.timelines = try s.list(css.Timeline, a.timelines, a.timeline_count, timeline);
        a.range_starts = try s.list(css.RangeEdge, a.range_starts, a.range_start_count, rangeEdge);
        a.range_ends = try s.list(css.RangeEdge, a.range_ends, a.range_end_count, rangeEdge);
        a.view_timeline_insets = try s.list(css.ViewInset, a.view_timeline_insets, a.view_timeline_inset_count, viewInset);
    }
};

/// The builder's lengths multiplied by its effective zoom (`Builder.zoom`)
/// once its values are worked out: what the cascade keeps.
pub fn zoomBuilder(b: *computed.Builder) Error!void {
    if (b.zoom == 1) return;
    try scaleBuilder(b, b.zoom, true);
}

/// The builder's lengths multiplied by `factor`; widths snapped where
/// `snap`.
pub fn scaleBuilder(b: *computed.Builder, factor: f64, snap: bool) Error!void {
    const s = Scale{ .factor = factor, .context = b.context, .snap = snap };
    try s.font(&b.font);
    try s.text(&b.text);
    try s.painting(&b.painting);
    try s.box(&b.box);
    try s.edges(&b.edges);
    try s.position(&b.position);
    try s.background(&b.background);
    try s.shapeGroup(&b.shape);
    try s.layout(&b.layout);
    try s.effectsGroup(&b.effects);
    try s.gridGroup(&b.grid);
    try s.uiGroup(&b.ui);
    try s.containmentGroup(&b.containment);
    try s.columnsGroup(&b.columns);
    try s.animationsGroup(&b.animations);
    try s.gapsGroup(&b.gaps);
}

/// The groups of a style unzoomed: `style` with its lengths multiplied
/// by `factor` (one over its effective zoom), in `context`'s memory -
/// what an element of another zoom inherits and works its values out
/// against (`computed.Context.parent`). The groups without lengths are
/// the style's own.
pub fn scaledStyle(context: *const computed.Context, style: *const css.Style, factor: f64) Error!*const css.Style {
    const memory = context.memory;
    const s = Scale{ .factor = factor, .context = context };
    const out = memory.create(css.Style) orelse return error.OutOfMemory;
    out.* = style.*;
    out.font = try scaledGroup(memory, &s, css.Font, style.font, Scale.font);
    out.text = try scaledGroup(memory, &s, css.Text, style.text, Scale.text);
    out.painting = try scaledGroup(memory, &s, css.Painting, style.painting, Scale.painting);
    out.box = try scaledGroup(memory, &s, css.Box, style.box, Scale.box);
    out.edges = try scaledGroup(memory, &s, css.Edges, style.edges, Scale.edges);
    out.position = try scaledGroup(memory, &s, css.Position, style.position, Scale.position);
    out.background = try scaledGroup(memory, &s, css.Background, style.background, Scale.background);
    out.shape = try scaledGroup(memory, &s, css.Shape, style.shape, Scale.shapeGroup);
    out.layout = try scaledGroup(memory, &s, css.Layout, style.layout, Scale.layout);
    out.effects = try scaledGroup(memory, &s, css.Effects, style.effects, Scale.effectsGroup);
    out.grid = try scaledGroup(memory, &s, css.Grid, style.grid, Scale.gridGroup);
    out.ui = try scaledGroup(memory, &s, css.UI, style.ui, Scale.uiGroup);
    out.containment = try scaledGroup(memory, &s, css.Containment, style.containment, Scale.containmentGroup);
    out.columns = try scaledGroup(memory, &s, css.Columns, style.columns, Scale.columnsGroup);
    out.animations = try scaledGroup(memory, &s, css.Animations, style.animations, Scale.animationsGroup);
    out.gaps = try scaledGroup(memory, &s, css.Gaps, style.gaps, Scale.gapsGroup);
    return out;
}

fn scaledGroup(memory: Memory, s: *const Scale, comptime T: type, group: *const T, comptime each: fn (*const Scale, *T) Error!void) Error!*const T {
    const copy = memory.create(T) orelse return error.OutOfMemory;
    copy.* = group.*;
    try each(s, copy);
    return copy;
}

/// One property's value in the builder scaled by `factor`: a
/// transition's, mixed of two styles' zoomed values, unzoomed
/// (`cascade.zig`'s `animate`).
pub fn scaleProperty(b: *computed.Builder, property: properties.Id, factor: f64) Error!void {
    const slot = computed.slotOf(property) orelse return;
    try scaleSlot(b, slot.group, slot.offset, slot.size, factor);
    if (slot.also) |also| try scaleSlot(b, also.group, also.offset, also.size, factor);
}

/// The bytes of a slot, `offset` and `bytes` of `group`, scaled by
/// `factor`.
fn scaleSlot(b: *computed.Builder, group: computed.Group, offset: usize, bytes: usize, factor: f64) Error!void {
    const s = Scale{ .factor = factor, .context = b.context };
    switch (group) {
        inline else => |g| {
            const T = @TypeOf(@field(b, @tagName(g)));
            const each: ?fn (*const Scale, *T) Error!void = switch (T) {
                css.Font => Scale.font,
                css.Text => Scale.text,
                css.Painting => Scale.painting,
                css.Box => Scale.box,
                css.Edges => Scale.edges,
                css.Position => Scale.position,
                css.Background => Scale.background,
                css.Shape => Scale.shapeGroup,
                css.Layout => Scale.layout,
                css.Effects => Scale.effectsGroup,
                css.Grid => Scale.gridGroup,
                css.UI => Scale.uiGroup,
                css.Containment => Scale.containmentGroup,
                css.Columns => Scale.columnsGroup,
                css.Animations => Scale.animationsGroup,
                css.Gaps => Scale.gapsGroup,
                else => null,
            };
            if (each) |f| {
                const memory = b.context.memory;
                const copy = memory.create(T) orelse return error.OutOfMemory;
                defer memory.destroy(T, copy);
                copy.* = @field(b, @tagName(g));
                try f(&s, copy);
                const to = std.mem.asBytes(&@field(b, @tagName(g)));
                @memcpy(to[offset..][0..bytes], std.mem.asBytes(copy)[offset..][0..bytes]);
            }
        },
    }
}
