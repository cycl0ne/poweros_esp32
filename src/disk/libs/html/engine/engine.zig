// SPDX-License-Identifier: MIT
//! The `html` module: pages read as the HTML standard reads them, and
//! XML read into the same tree, without exec or dos - what html.library
//! is built from, tested on the host on its own.
//!
//! Memory comes from the caller (`memory.zig`). A page's bytes are
//! decoded to UTF-8 in the encoding the standard finds for them
//! (`encoding.zig`), tokenized (`tokenizer.zig`, with `entities.zig`)
//! and built into a tree (`builder.zig`, `tree.zig`); XML goes through
//! `xml.zig`. A tree is written out as the standard serializes it
//! (`serialize.zig`), and its text read as it reads (`text.zig`).

pub const memory = @import("memory.zig");
pub const tree = @import("tree.zig");
pub const entities = @import("entities.zig");
pub const tokenizer = @import("tokenizer.zig");
pub const encoding = @import("encoding.zig");
pub const builder = @import("builder.zig");
pub const selects = @import("selects.zig");
pub const pseudo = @import("pseudo.zig");
pub const serialize = @import("serialize.zig");
pub const xml = @import("xml.zig");
pub const flat = @import("flat.zig");
pub const text = @import("text.zig");
pub const xmlchar = @import("xmlchar.zig");
pub const parse = @import("parse.zig");
pub const dom = @import("dom.zig");
pub const states = @import("states.zig");
pub const query = @import("query.zig");
pub const walk = @import("walk.zig");
/// A `data:` address's bytes (html.library 1.4).
pub const data = @import("data.zig");
/// A page styled, laid out and painted (html.library 1.1).
pub const page = @import("page/page.zig");
pub const page_seam = @import("page/seam.zig");
pub const page_box = @import("page/box.zig");
pub const page_position = @import("page/position.zig");
pub const page_paint = @import("page/paint.zig");
pub const page_ink = @import("page/ink.zig");
pub const page_fx = @import("page/fx.zig");
pub const page_space = @import("page/space.zig");
/// WebVTT files read (since 1.58), a page's films and sounds, and the
/// cues shown over its videos.
pub const webvtt = @import("webvtt.zig");
pub const page_media = @import("page/media.zig");
pub const page_cues = @import("page/cues.zig");
/// The families of text in Japanese, Korean or Chinese (since 1.64).
pub const page_langfont = @import("page/langfont.zig");

test {
    _ = memory;
    _ = tree;
    _ = entities;
    _ = tokenizer;
    _ = encoding;
    _ = builder;
    _ = pseudo;
    _ = serialize;
    _ = xml;
    _ = flat;
    _ = walk;
    _ = text;
    _ = xmlchar;
    _ = selects;
    _ = parse;
    _ = dom;
    _ = states;
    _ = query;
    _ = data;
    _ = @import("tests/tokenizer.zig");
    _ = @import("tests/tree.zig");
    _ = @import("tests/encoding.zig");
    _ = @import("tests/xmlconf.zig");
    _ = @import("tests/query.zig");
    _ = @import("tests/webvtt.zig");
    _ = @import("page/seam.zig");
    _ = @import("page/hints.zig");
    _ = @import("page/counters.zig");
    _ = @import("page/wrap.zig");
    _ = @import("page/fx.zig");
    _ = @import("page/stopcolour.zig");
    _ = @import("page/inline_svg.zig");
    _ = @import("page/svg_space.zig");
    _ = @import("page/space.zig");
    _ = @import("page/sources.zig");
    _ = @import("page/build.zig");
    _ = @import("page/ruby.zig");
    _ = @import("page/emphasis.zig");
    _ = @import("page/langfont.zig");
    _ = @import("page/trim.zig");
    _ = @import("page/justify.zig");
    _ = @import("page/controls.zig");
    _ = @import("page/media.zig");
    _ = @import("tests/math_font.zig");
    _ = @import("tests/math_layout.zig");
    _ = @import("tests/linebreak_cjk.zig");
    _ = @import("tests/ruby_chrome.zig");
    _ = @import("tests/langfont_restyle.zig");
    _ = @import("tests/textalign_webkit.zig");
    _ = @import("tests/media.zig");
    _ = @import("tests/media_hover.zig");
    _ = @import("tests/media_menu.zig");
    _ = @import("tests/media_menu_out.zig");
    _ = @import("tests/media_menu_keys.zig");
    _ = @import("tests/media_hooks.zig");
    _ = @import("tests/cues.zig");
    _ = @import("tests/vttreg.zig");
    _ = @import("tests/cue_sheets.zig");
    _ = @import("tests/caption_prefs.zig");
    _ = @import("tests/text_joining.zig");
    _ = @import("tests/review34a.zig");
    _ = @import("tests/justify_block.zig");
    _ = @import("tests/flow_start.zig");
    _ = @import("tests/align_content_block.zig");
    _ = @import("tests/align_insets.zig");
    _ = @import("tests/grid_tables_r37.zig");
    _ = @import("tests/review37b.zig");
    _ = @import("tests/webkit_box.zig");
    _ = @import("tests/webkit_line_clamp.zig");
    _ = @import("tests/fieldset_chrome.zig");
    _ = @import("tests/fragment_columns.zig");
    _ = @import("tests/columns_breaks.zig");
    _ = @import("tests/columns_parallel.zig");
    _ = @import("tests/columns_wrap.zig");
    _ = @import("tests/columns_order.zig");
    _ = @import("tests/columns_leftovers.zig");
    _ = @import("tests/columns_pinned.zig");
    _ = @import("tests/columns_r32.zig");
    _ = @import("tests/fragmentation_r33.zig");
    _ = @import("tests/fragmentation_r36.zig");
    _ = @import("tests/fragmentation_r36c.zig");
    _ = @import("tests/fragmentation_r37.zig");
    _ = @import("tests/fragmentation_r37c.zig");
    _ = @import("tests/review33a.zig");
    _ = @import("tests/review33b.zig");
    _ = @import("tests/review33c.zig");
    _ = @import("tests/counter_styles.zig");
    _ = @import("tests/armenian_marker.zig");
    _ = @import("tests/huge_boxes.zig");
    _ = @import("tests/sticky_hit.zig");
    _ = @import("tests/paint_order.zig");
    _ = @import("tests/borders.zig");
    _ = @import("tests/style_ahead.zig");
    _ = @import("tests/svg_space.zig");
    _ = @import("tests/foreign_layout.zig");
    _ = @import("tests/foreign_paint.zig");
    _ = @import("tests/foscroll.zig");
    _ = @import("tests/fopaint.zig");
    _ = @import("tests/th_center.zig");
    _ = @import("tests/svg_natural.zig");
    _ = @import("tests/zoom.zig");
    _ = @import("tests/svg_hit.zig");
    _ = @import("tests/svg_hit_corner.zig");
    _ = @import("tests/svg_hit_spans.zig");
    _ = @import("tests/svg_transition.zig");
    _ = @import("tests/rt_em.zig");
    _ = @import("tests/ruby_overhang.zig");
    _ = @import("tests/ruby_rb.zig");
    _ = @import("tests/ruby_tabs.zig");
    _ = @import("tests/decor.zig");
    _ = @import("tests/justify_cjk.zig");
    _ = @import("tests/text_justify.zig");
    _ = @import("tests/text_box_trim.zig");
    _ = @import("tests/initial_letter.zig");
    _ = @import("tests/review34b.zig");
    _ = @import("tests/anchor_position.zig");
    _ = @import("tests/gap_decorations.zig");
    _ = @import("tests/boxtrim.zig");
    _ = @import("tests/review34c.zig");
    _ = @import("tests/text_around_unseen.zig");
    _ = @import("tests/shapes.zig");
    _ = @import("tests/review35a.zig");
    _ = @import("tests/review35b.zig");
    _ = @import("tests/review35c.zig");
    _ = @import("tests/review35d.zig");
    _ = @import("tests/review35e.zig");
    _ = @import("tests/review35f.zig");
    _ = @import("tests/review35g.zig");
    _ = @import("tests/review35h.zig");
    _ = @import("tests/margin_quirk.zig");
    _ = @import("tests/textfx_r36.zig");
    _ = @import("tests/text_r38.zig");
    _ = @import("tests/review36a.zig");
    _ = @import("tests/review36b.zig");
    _ = @import("tests/review36d.zig");
    _ = @import("tests/text_column_around.zig");
    _ = @import("tests/justify_order.zig");
    _ = @import("tests/justify_hyphen.zig");
    _ = @import("tests/zoomed_controls.zig");
    _ = @import("tests/raster_scale.zig");
    _ = @import("tests/prefs_changed.zig");
    _ = @import("tests/vwrite_r32.zig");
    _ = @import("tests/review32a.zig");
    _ = @import("tests/review32b.zig");
    _ = @import("tests/frames_r37.zig");
    _ = @import("tests/review_r37.zig");
    _ = @import("tests/sizing_r38.zig");
    _ = @import("tests/paint_r38.zig");
    _ = @import("tests/review38a.zig");
    _ = @import("tests/review38b.zig");
    _ = @import("tests/permission_r39.zig");
    _ = @import("tests/review39b.zig");
    _ = @import("tests/scroll_r39.zig");
    _ = @import("tests/review39a.zig");
    _ = @import("tests/review39c.zig");
    _ = @import("tests/page.zig");
}
