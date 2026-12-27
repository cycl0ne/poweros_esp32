# graphics.library

graphics.library's functions: the layer that draws. What it draws into
is rtg.library's - a board's display memory, handed out as RtgBitMaps -
and it opens rtg itself, so a caller that only wants to draw on the
display never touches it. Ask for a RastPort with no tags and one comes
back on the display; ask with RPTAG_BitMap or RPTAG_Surface and it is
on that buffer instead. Open it with OpenLibrary("graphics.library", 0).

Generated from the source by `./zig build autodoc`.

## Index

- [AddFont](#addfont) - Puts a font on the library's list.
- [AllocBitMapTagList](#allocbitmaptaglist) - A bitmap of one's own to draw into.
- [AndRectRegion](#andrectregion) - Cuts a region down to what is also inside a rectangle.
- [AndRegionRegion](#andregionregion) - Cuts `dest` down to what is also in `source`.
- [AreaArc](#areaarc) - A wedge: out from the middle, round the arc, and back.
- [AreaCircle](#areacircle) - A whole circle as a shape of its own.
- [AreaDraw](#areadraw) - The next corner of the shape being collected.
- [AreaEllipse](#areaellipse) - A whole ellipse as a shape of its own.
- [AreaEnd](#areaend) - Fills everything collected and begins again.
- [AreaMove](#areamove) - Begins a shape.
- [AskFont](#askfont) - The RastPort's font, described.
- [AskSoftStyle](#asksoftstyle) - Which styles can still be asked for.
- [AttemptRemFont](#attemptremfont) - RemFont that never waits.
- [BeginDraw](#begindraw) - The drawing from here to the matching `EndDraw` is one piece of work.
- [BitMapScale](#bitmapscale) - Stretches a rectangle to fill another.
- [BlendBitMapPixels](#blendbitmappixels) - Lays pixels of the caller's own over a rectangle of a buffer, each by its coverage, at a strength.
- [BlendBitMapRect](#blendbitmaprect) - Lays a colour over a rectangle of a buffer by the colour's alpha.
- [BlendPixelArray](#blendpixelarray) - Puts a rectangle of one's own pixels down over what is already there, mixing each with the pixel under it by its own coverage.
- [BltBitMap](#bltbitmap) - Moves a rectangle of pixels from one surface to another.
- [BltBitMapRastPort](#bltbitmaprastport) - Moves a rectangle of pixels into a RastPort.
- [BltBitMapRects](#bltbitmaprects) - Moves several rectangles of pixels from a surface to a buffer as one job.
- [BltCoverBitMapRastPort](#bltcoverbitmaprastport) - A rectangle of a surface laid over what is there, each pixel mixed with the one under it by how much of it the cover says lands.
- [BltMaskBitMapRastPort](#bltmaskbitmaprastport) - The same, leaving alone the pixels the mask does not cover.
- [BltMaskRastPort](#bltmaskrastport) - Moves a rectangle, leaving alone the pixels the mask does not cover.
- [BltPattern](#bltpattern) - Fills a rectangle with a tile, repeated.
- [BltRastPort](#bltrastport) - Moves a rectangle from one RastPort to another.
- [BltTemplate](#blttemplate) - Stencils a shape onto the surface in the pens.
- [BlurCoverage](#blurcoverage) - Blurs a coverage surface in place.
- [ClearRectRegion](#clearrectregion) - Takes a rectangle out of a region.
- [ClearRegion](#clearregion) - Empties a region, keeping the region itself.
- [CloseFont](#closefont) - Gives a font back.
- [CreateRastPortTagList](#createrastporttaglist) - A surface to draw into and the state to draw it with.
- [DisposeRegion](#disposeregion) - Gives a region back, with every rectangle in it.
- [Draw](#draw) - Draws a line from the current point, which then moves to the end of it.
- [DrawArc](#drawarc) - Part of a circle's outline.
- [DrawCircle](#drawcircle) - A circle's outline.
- [DrawEllipse](#drawellipse) - An ellipse's outline.
- [DrawHLine](#drawhline) - A run of pixels rightward.
- [DrawPoly](#drawpoly) - A line through each of a list of points.
- [DrawRect](#drawrect) - The outline of a rectangle.
- [DrawRoundBevel](#drawroundbevel) - Draws the outline of a rectangle whose corners are rounded as a bevel: one colour on the top and the left, another on the bottom and the right.
- [DrawRoundRect](#drawroundrect) - The outline of a rectangle whose corners are rounded.
- [DrawVLine](#drawvline) - A run of pixels downward. `DrawHLine` turned on its side.
- [EndDraw](#enddraw) - What was gathered since `BeginDraw` handed to the display, in one.
- [EraseRect](#eraserect) - Paints part of a RastPort the way its empty parts are meant to look.
- [FillArc](#fillarc) - Fills a wedge of a circle with the RastPort's pen: a pie, or a ring where the arc gives an inner radius.
- [FillRoundRect](#fillroundrect) - Fills a rectangle whose corners are rounded, with the RastPort's pen.
- [FontExtent](#fontextent) - What a font is.
- [FontRows](#fontrows) - How many rows a TextAttr asks for.
- [FreeBitMap](#freebitmap) - Gives a bitmap back.
- [FreeRastPort](#freerastport) - Gives a RastPort back.
- [GetRPAttrs](#getrpattrs) - Reads a RastPort.
- [GraphicsErrorText](#graphicserrortext) - What a GERR_ code means, in words.
- [InitArea](#initarea) - Room to collect a filled shape in.
- [LockFonts](#lockfonts) - Holds the font list still, for a walk with NextFont.
- [Move](#move) - Puts the current point somewhere, drawing nothing.
- [NewRegion](#newregion) - An empty region.
- [NextFont](#nextfont) - The fonts on the list, one after another.
- [OffsetRegion](#offsetregion) - Moves a whole region.
- [OpenFont](#openfont) - The nearest font of a name to what is asked for.
- [OrRectRegion](#orrectregion) - Adds a rectangle to a region.
- [OrRegionRegion](#orregionregion) - Adds everything in `source` to `dest`.
- [PointInRegion](#pointinregion) - Whether a point is inside a region.
- [ReadPixel](#readpixel) - The colour of one pixel.
- [RectFill](#rectfill) - Fills a rectangle with the RastPort's pen.
- [RegionRectangles](#regionrectangles) - Reads out the rectangles a region is made of.
- [RemFont](#remfont) - Takes a font off the list.
- [ScalePixelArray](#scalepixelarray) - Puts a rectangle of one's own pixels down at another size.
- [ScaleYUVPixelArray](#scaleyuvpixelarray) - Puts a YUV picture down as colours at another size.
- [ScrollRaster](#scrollraster) - Moves a rectangle of a RastPort within the RastPort itself.
- [SetRPAttrs](#setrpattrs) - Changes a RastPort.
- [SetSoftStyle](#setsoftstyle) - Sets the styles, keeping only what will make a difference.
- [SubRegionRegion](#subregionregion) - Takes everything in `source` out of `dest`.
- [Text](#text) - Draws text at the current point.
- [TextExtent](#textextent) - How much room some text would take.
- [TextFit](#textfit) - How much of a text fits in the room given.
- [TextFitted](#textfitted) - Draws as much of a string as fits in a width, and dots where it had to stop.
- [TextGlyphs](#textglyphs) - The glyphs `Text` would draw a text with, each with its font and its place.
- [TextLength](#textlength) - How wide some text would be, without drawing it.
- [TextLength64](#textlength64) - How far some text moves the point, in 64ths of a pixel, without drawing it: what its advances come to before the end is rounded.
- [TextOffsetToX](#textoffsettox) - Where in a drawn text the place before one of its bytes is.
- [TextXToOffset](#textxtooffset) - Which byte of a drawn text the place nearest a column is before.
- [TilePixelArray](#tilepixelarray) - Puts a picture down again and again across a rectangle.
- [UnlockFonts](#unlockfonts) - Lets the font list go again.
- [WeighTAMatch](#weightamatch) - How well a font matches what is asked for.
- [WriteLUTPixelArray](#writelutpixelarray) - Puts a rectangle of 8-bit colour numbers down through a table of 256 pens.
- [WritePixel](#writepixel) - One pixel in the foreground pen.
- [WritePixelArray](#writepixelarray) - Puts a rectangle of one's own pixels down, converted to the surface's format.
- [WriteYUVPixelArray](#writeyuvpixelarray) - Puts a YUV picture down as colours, converted to the surface's format.
- [XorRectRegion](#xorrectregion) - What is in the region or the rectangle, but not in both.
- [XorRegionRegion](#xorregionregion) - Leaves in `dest` what is in one of the two regions but not in both.

## AddFont

Puts a font on the library's list.

**SYNOPSIS**

```zig
fn AddFont(gb: *GraphicsBase, font: *TextFont) bool
```

**SINCE**

0.15. LVO -176.

**INPUTS**

- `font` - a font somebody built: `node.name` its name, `image` its
  glyphs, `fallback` the font with the characters it lacks, `render`
  the hook that makes the glyphs the image does not hold, `tags` more
  that describes it (since 0.59). The name, height, style, flags and
  tags are what `OpenFont` weighs.

**RESULT**

False if it is already on the list, if its image does not hold
together (`fontimage.check`): a table or a glyph's pixels outside the
block, ranges out of order, or no default character - or, for a font
with a `render` hook, without the memory to keep its glyphs in.

**BEHAVIOR**

This is the way in for fonts that are not in this ROM. Something that
reads a font out of a file builds a `TextFont` and calls this, and a
later plain `OpenFont` finds it - which is why `OpenFont` walks a list.
The count of who has it open starts at 0.

A font with a `render` hook draws more than its image holds (since
0.41). A character the image has no glyph for is asked of the hook,
with a `GlyphRequest`, on the task that draws it and the first time
it is drawn or measured; the glyph the hook writes is kept with the
font until `RemFont`, and so is the answer that the font has none,
so each is asked for once. Two tasks that want the same glyph at the
same moment get one rendering: the second waits for the first. A
font that was never added draws from its image alone.
The library itself never reads files, for the same reason rtg.library
does not read the board file and ramlib exists rather than exec loading
libraries itself: each layer keeps to what it can do on its own.

**CONTEXT**

- Waits: yes, while another task holds the font list.
- Interrupts: no.
- Locks: no spinlock may be held: it waits for the font list's semaphore.
- Process: a Task will do.

**OWNERSHIP**

The font, its name, its image, its hooks and its tags stay the
caller's. The library only holds it on a list, and `RemFont` takes it
off again; the caller frees it after that, never before. The glyphs
the hook made are the library's, in memory of the system's, and
`RemFont` frees them; `TextFont.cache` is the library's to write.

**NOTES**

The hook runs on the stack of whatever task draws the text, and
under the lock of the font's kept glyphs: it reads no file and waits
for nothing a drawing task may hold.

**BUGS**

The glyphs a font has made stay until the font leaves the list: a
font that is always open only ever holds more.

**SEE ALSO**

`RemFont`, `OpenFont`

**EXAMPLES**

```zig
if (!gb.AddFont(loaded)) return error.AlreadyThere;
```

## AllocBitMapTagList

A bitmap of one's own to draw into.

**SYNOPSIS**

```zig
fn AllocBitMapTagList(gb: *GraphicsBase, tags: ?[*]const TagItem) ?*Surface
```

**SINCE**

0.5, `BMTAG_Alpha` since 0.63. LVO -40.

**INPUTS**

- `tag_list` - what to make:
  - `BMTAG_Width`, `BMTAG_Height` (u32) - required, and neither may be 0.
  - `BMTAG_Format` (`PixelFormat`) - what a pixel looks like.
  - `BMTAG_Friend` (`*RastPort`) - take the format from that RastPort's
    surface, so the two can be moved between without converting. How a
    caller says what the bitmap is for without knowing what the display
    is.
  - `BMTAG_Clear` (bool) - zero it. Otherwise its contents are whatever
    the memory held.
  - `BMTAG_Alpha` (bool, since 0.63) - a layer that keeps its alpha
    (`PIXMAPF_ALPHA`), cleared to nothing: `bgra32`, or `rgba32` where
    `BMTAG_Format` asks for it. A Friend's format does not count for
    it.

  With neither Format nor Friend it is rgb565.

**RESULT**

A `Surface` to make a RastPort on with `RPTAG_Surface`, or null: no
memory, a zero width or height, or a format no pen can be packed for -
which is refused here rather than handed back to fail at the first
drawing call. `BMTAG_Alpha` with a format other than `bgra32` or
`rgba32` is refused too (`GERR_BAD_FORMAT`).

**BEHAVIOR**

The memory is the machine's, not the board's. A board's display memory
is where what is *shown* lives, and on this machine there is exactly one
framebuffer's worth of it and none spare. So what comes back is a
`Surface` and not an `RtgBitMap`: a surface is all that drawing needs,
and what an RtgBitMap adds is a board.

The header and the pixels are one allocation, the pixels on a cache-line
boundary behind the header - so there is no second pointer and no flag
saying who owns what.

A bitmap made with `BMTAG_Alpha` starts with every pixel 0: nothing
there. What is drawn on it lands as one layer over another (see
`PIXMAPF_ALPHA`), so where nothing was drawn it stays clear, and
`BlendPixelArray` lays it over a window afterwards as it is - the
layer a page draws a group with opacity or a shadow into.

**CONTEXT**

- Waits: no.
- Interrupts: no; it allocates.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The caller's until `FreeBitMap`, which takes exactly what this returned.
A RastPort made on it must go first, or it will be drawing into freed
memory.

**NOTES**

- A caller that already has the memory does not need this call: fill in
  a `Surface` and pass `RPTAG_Surface`.
- This is the half of SMART_REFRESH and SUPERBITMAP that keeps what is
  covered, or what a window draws into; `BltRastPort` is the other half.

**BUGS**

None known.

**SEE ALSO**

`FreeBitMap`, `BltRastPort`, `CreateRastPortTagList`

**EXAMPLES**

```zig
// Somewhere to draw that is not the screen, in the screen's format.
const tags = [_]TagItem{
    .{ .tag = sdk.graphics.BMTAG_Width, .data = 320 },
    .{ .tag = sdk.graphics.BMTAG_Height, .data = 200 },
    .{ .tag = sdk.graphics.BMTAG_Friend, .data = @intFromPtr(screen_rp) },
    .{ .tag = sdk.graphics.BMTAG_Clear, .data = 1 },
    .{},
};
const bm = gb.AllocBitMapTagList(&tags) orelse return;
defer gb.FreeBitMap(bm);
```

## AndRectRegion

Cuts a region down to what is also inside a rectangle.

**SYNOPSIS**

```zig
fn AndRectRegion(gb: *GraphicsBase, region: *Region, rect: *const Rect) bool
```

**SINCE**

0.8. LVO -224.

**INPUTS**

- `region` - the region to change.
- `rect` - what to keep.

**RESULT**

False if a rectangle could not be allocated. The region is then as it
was: the new list is built beside the old one and only swapped in when
all of it succeeded.

**BEHAVIOR**

Each rectangle of the region is cut to the rectangle; what does not meet
it goes.

**CONTEXT**

- Waits: no.
- Interrupts: no. Rectangles come from the region pool.
- Locks: none taken; keeping others off the region is the caller's.
- Process: a Task will do.

**OWNERSHIP**

The region keeps its rectangles in the region pool.

**BUGS**

None known.

**SEE ALSO**

`AndRegionRegion`, `OrRectRegion`

**EXAMPLES**

```zig
_ = gb.AndRectRegion(region, &window_bounds);
```

## AndRegionRegion

Cuts `dest` down to what is also in `source`.

**SYNOPSIS**

```zig
fn AndRegionRegion(gb: *GraphicsBase, source: *const Region, dest: *Region) bool
```

**SINCE**

0.8. LVO -240.

**INPUTS**

- `source` - the region to keep inside. Read and not changed.
- `dest` - the region that is cut down.

**RESULT**

False without memory for the rectangles; `dest` is then as it was.

**BEHAVIOR**

Each rectangle of `dest` is kept where it meets a rectangle of
`source`. The answer is built beside `dest` and swapped in at the end, so
no rectangle of `source` can undo what another added.

**CONTEXT**

- Waits: no.
- Interrupts: no. Rectangles come from the region pool.
- Locks: none taken; keeping others off the region is the caller's.
- Process: a Task will do.

**OWNERSHIP**

`dest` keeps its rectangles in the region pool; `source` is untouched.

**BUGS**

None known.

**SEE ALSO**

`AndRectRegion`, `SubRegionRegion`

**EXAMPLES**

```zig
_ = gb.AndRegionRegion(clip, visible);
```

## AreaArc

A wedge: out from the middle, round the arc, and back.

**SYNOPSIS**

```zig
fn AreaArc(gb: *GraphicsBase, rp: *RastPort, cx: i32, cy: i32, radius: i32, from: i32, to: i32) bool
```

**SINCE**

0.10. LVO -116.

**INPUTS**

- `rp` - the RastPort, with room from `InitArea`.
- `cx` - the centre's column.
- `cy` - the centre's row.
- `radius` - in pixels; below 0 adds nothing.
- `from` - where the wedge starts, in degrees, 0 to the right and 90
  upward, as `DrawArc` has them.
- `to` - where it ends. Equal to `from` adds nothing.

**RESULT**

False, with the error in the RastPort, if the room ran out part way.

**BEHAVIOR**

A wedge: a shape begun at the centre, out along `from`, round the arc
and back - so what is filled is the slice a person means by one.

**CONTEXT**

- Waits: no.
- Interrupts: no. It changes the caller's RastPort.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The corners go into the room `InitArea` gave.

**BUGS**

None known.

**SEE ALSO**

`DrawArc`, `AreaEllipse`

**EXAMPLES**

```zig
_ = gb.AreaArc(rp, 100, 100, 50, 0, 90);
```

## AreaCircle

A whole circle as a shape of its own.

**SYNOPSIS**

```zig
fn AreaCircle(gb: *GraphicsBase, rp: *RastPort, cx: i32, cy: i32, radius: i32) bool
```

**SINCE**

0.10. LVO -112.

**INPUTS**

- `rp` - the RastPort, with room from `InitArea`.
- `cx` - the centre's column.
- `cy` - the centre's row.
- `radius` - in pixels; below 0 adds nothing.

**RESULT**

False, with the error in the RastPort, if the room ran out part way.

**BEHAVIOR**

`AreaEllipse` with both radii the same.

**CONTEXT**

- Waits: no.
- Interrupts: no. It changes the caller's RastPort.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The corners go into the room `InitArea` gave.

**BUGS**

None known.

**SEE ALSO**

`AreaEllipse`, `DrawCircle`

**EXAMPLES**

```zig
_ = gb.AreaCircle(rp, 35, 35, 12);
```

## AreaDraw

The next corner of the shape being collected.

**SYNOPSIS**

```zig
fn AreaDraw(gb: *GraphicsBase, rp: *RastPort, x: i32, y: i32) bool
```

**SINCE**

0.10. LVO -104.

**INPUTS**

- `rp` - the RastPort, with a shape begun.
- `x` - the next corner, across.
- `y` - the next corner, down.

**RESULT**

False with `GERR_BAD_SIZE` if no shape has been begun. A corner with no
shape is the caller's slip rather than a new shape, and saying so is
more use than quietly starting one.

**BEHAVIOR**

The corner joins the shape begun last. The edge back from the last
corner to the first is implied: `AreaEnd` closes every shape.

**CONTEXT**

- Waits: no.
- Interrupts: no. It changes the caller's RastPort.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The corner goes into the room `InitArea` gave.

**BUGS**

None known.

**SEE ALSO**

`AreaMove`, `AreaEnd`

**EXAMPLES**

```zig
_ = gb.AreaDraw(rp, 60, 10);
```

## AreaEllipse

A whole ellipse as a shape of its own.

**SYNOPSIS**

```zig
fn AreaEllipse(gb: *GraphicsBase, rp: *RastPort, cx: i32, cy: i32, rx: i32, ry: i32) bool
```

**SINCE**

0.10. LVO -108.

**INPUTS**

- `rp` - the RastPort, with room from `InitArea`.
- `cx` - the centre's column.
- `cy` - the centre's row.
- `rx` - the radius across.
- `ry` - the radius up and down. Either below 0 adds nothing.

**RESULT**

False, with the error in the RastPort, if the room ran out part way;
the shape is then only part of an ellipse.

**BEHAVIOR**

It arrives as corners rather than as a curve: cut into pieces short
enough that each is about a pixel long, off the same quarter-turn table
the outline calls use. So there is one fill in the library and not one
per kind of shape.

**CONTEXT**

- Waits: no.
- Interrupts: no. It changes the caller's RastPort.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The corners go into the room `InitArea` gave.

**BUGS**

None known.

**SEE ALSO**

`AreaCircle`, `AreaArc`, `DrawEllipse`

**EXAMPLES**

```zig
_ = gb.AreaEllipse(rp, 100, 60, 40, 20);
```

## AreaEnd

Fills everything collected and begins again.

**SYNOPSIS**

```zig
fn AreaEnd(gb: *GraphicsBase, rp: *RastPort) bool
```

**SINCE**

0.10. LVO -120.

**INPUTS**

- `rp` - the RastPort with the collected shapes.

**RESULT**

True with nothing drawn when nothing was collected, or when what was
collected is fewer than three corners. That is not a failure: an empty
shape has no inside.

**BEHAVIOR**

Even-odd, a row at a time: every shape's edges are crossed against the
row, the crossings are sorted, and what lies between the first and
second, the third and fourth and so on is inside. A corner shared by two
edges is counted once - the test is half-open in y - so the crossings
stay even and a shape never leaks along a row.

The fill is solid. A line pattern belongs to a line, and the inside of a
shape is not one; the pens and the draw mode apply as everywhere else,
so a shape can be filled by inverting what is under it.

A row takes the columns from one crossing up to and including the
next: a square from corner 10 to corner 60 fills columns 10 to 60 and
rows 10 to 59.

With `RPTAG_Smooth` the edges are smooth. Each row is asked four times,
a quarter of a pixel apart, and each of its pixels at four points
across, so an edge pixel is laid over what is there by how many of its
sixteen points are inside - as a smooth `FillArc` lays its edge. The
shape is the same one: a row still reaches the column of its right
crossing, so the same corners fill the same box either way, and an edge
along a row or a column is exactly as hard. Pixels wholly inside go
down as the hard fill puts them, through the pen or the fill style; an
edge pixel takes its colour from the fill style too, and is laid over
whatever the draw mode.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no. The work is unbounded, and it hands the rows it wrote on
  to the display at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The room stays for the next shapes; `InitArea` with 0 or `FreeRastPort`
gives it back.

**BUGS**

None known.

**SEE ALSO**

`InitArea`, `AreaMove`, `AreaDraw`

**EXAMPLES**

```zig
_ = gb.InitArea(rp, 64);
_ = gb.AreaMove(rp, 10, 10);   // a square
_ = gb.AreaDraw(rp, 60, 10);
_ = gb.AreaDraw(rp, 60, 60);
_ = gb.AreaDraw(rp, 10, 60);
_ = gb.AreaCircle(rp, 35, 35, 12); // with a round hole in it
_ = gb.AreaEnd(rp);
```

## AreaMove

Begins a shape.

**SYNOPSIS**

```zig
fn AreaMove(gb: *GraphicsBase, rp: *RastPort, x: i32, y: i32) bool
```

**SINCE**

0.10. LVO -100.

**INPUTS**

- `rp` - the RastPort, with room from `InitArea`.
- `x` - the shape's first corner, across.
- `y` - its first corner, down.

**RESULT**

False with `GERR_NO_MEMORY` if `InitArea` was never called, or
`GERR_BAD_SIZE` if there is no room for another corner.

**BEHAVIOR**

A shape already begun is kept, to be filled along with this one. That is
what gives holes: the fill is even-odd, so a shape inside another leaves
the middle empty, and neither has to be wound any particular way.

**CONTEXT**

- Waits: no.
- Interrupts: no. It changes the caller's RastPort.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The corner goes into the room `InitArea` gave.

**BUGS**

None known.

**SEE ALSO**

`AreaDraw`, `AreaEnd`, `InitArea`

**EXAMPLES**

```zig
_ = gb.AreaMove(rp, 10, 10);
```

## AskFont

The RastPort's font, described.

**SYNOPSIS**

```zig
fn AskFont(_: *GraphicsBase, rp: *RastPort, text_attr: *graphics.TextAttr) void
```

**SINCE**

0.19, the font's tags since 0.59. LVO -284.

**INPUTS**

- `rp` - the RastPort.
- `text_attr` - where the answer goes: the font's name, its height,
  the styles it was drawn with, its flags - how it was made and
  where it came from - and the tags it was built with
  (`TextFont.tags`).

**RESULT**

Nothing; the answer is in `text_attr`. With no font set, the name is
"", the rest 0, and the error is `GERR_NO_FONT`.

**BEHAVIOR**

What comes back is what `OpenFont` needs to open the same font again,
so a font can be handed on as a description - to a window opened
later, or another RastPort - rather than as a pointer someone must
keep open. The name and the tags point into the font; copy them if
the font may close first.

**CONTEXT**

- Waits: no.
- Interrupts: no. It reads the caller's RastPort, which an interrupt
  does not share.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The name and the tags are the font's, for as
long as the font is open.

**BUGS**

None known.

**SEE ALSO**

`OpenFont`, `WeighTAMatch`, `RPTAG_Font`

**EXAMPLES**

```zig
var same: sdk.graphics.TextAttr = undefined;
gb.AskFont(rp, &same);
const again = gb.OpenFont(&same);
```

## AskSoftStyle

Which styles can still be asked for.

**SYNOPSIS**

```zig
fn AskSoftStyle(_: *GraphicsBase, rp: *const RastPort) u32
```

**SINCE**

0.15. LVO -188.

**INPUTS**

- `rp` - the RastPort, whose font is asked about.

**RESULT**

The styles the RastPort's font was **not** already drawn with, so a
caller can offer only what will make a difference. 0 with no font.

**BEHAVIOR**

A style the font was already drawn with cannot be applied again: a
font drawn extended would be widened twice.

**CONTEXT**

- Waits: no.
- Interrupts: no. It reads the caller's RastPort, which an interrupt does
  not share.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`SetSoftStyle`, `FontExtent`

**EXAMPLES**

```zig
const can = gb.AskSoftStyle(rp);
```

## AttemptRemFont

RemFont that never waits.

**SYNOPSIS**

```zig
fn AttemptRemFont(gb: *GraphicsBase, font: *TextFont) bool
```

**SINCE**

0.19. LVO -300.

**INPUTS**

- `font` - a font, on the list or not.

**RESULT**

True once the font is off the list, as `RemFont`. False while
anything has it open, and false when another task holds the font
list just now - where `RemFont` would wait for it.

**BEHAVIOR**

The one way to take a font off from where waiting is not allowed: a
low-memory handler runs inside AllocMem, whose caller may hold
anything, and a font loader freeing the fonts nobody holds there calls
this, skipping any it cannot have. The glyphs the font's `render`
hook made are freed with it, as by `RemFont` (since 0.41).

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: any may be held: it only tries the font list's lock, which is what
  it is for.
- Process: a Task will do.

**OWNERSHIP**

As `RemFont`: on true the font is the caller's to free.

**BUGS**

None known.

**SEE ALSO**

`RemFont`, `AddFont`

**EXAMPLES**

```zig
if (gb.AttemptRemFont(font)) sys.FreeVec(record);
```

## BeginDraw

The drawing from here to the matching `EndDraw` is one piece of work.

**SYNOPSIS**

```zig
fn BeginDraw(gb: *GraphicsBase, rp: *RastPort) void
```

**SINCE**

1.0. LVO -272.

**INPUTS**

- `gb` - the library's base.
- `rp` - the RastPort the piece of work is drawn with.

**RESULT**

Nothing.

**BEHAVIOR**

Every drawing call hands what it wrote to the display as it
finishes, so a thing drawn in two calls - rubbed out, then drawn
again - can be seen half done: the display is given the picture
between the two. Between `BeginDraw` and `EndDraw` what is written is
gathered instead, into one rectangle, and `EndDraw` hands the lot on
at once, so no half-finished state is ever shown. Pieces so far apart
that the box around them would be mostly untouched go on one after
the other instead - rows apart, or, on a board told rectangles, the
sides of a window's frame; what is rubbed out and drawn again in one
place always goes together.

The batch is held on the **buffer**, not on this RastPort, so drawing
through another RastPort onto the same buffer is gathered into it
too. That is what lets whoever manages windows open one around a
window's whole redraw while the drawing itself goes through a
RastPort of its own.

They nest. Each `BeginDraw` needs its own `EndDraw`, and nothing is
handed on until the last.

A window's layer sized meanwhile on a composed display (layers'
`MoveSizeLayer`) keeps its buffer, and the batch with it: the new size
reaches the display at the last `EndDraw`, with what was drawn at it,
and until then the window is shown as it was. The whole of the move -
where the window was, its shadow - goes with it when the layers are
held (`LockLayers`) around that `EndDraw`.

A RastPort drawing into plain memory has nothing to hand rows to, and
this does nothing for it.

**CONTEXT**

Waits: while another task holds the RastPort's lock (`RPTAG_Lock`).
Interrupts: only on a RastPort without one. Locks: the RastPort's,
taken here; no spinlock may be held. Process: no.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

None.

**BUGS**

A `BeginDraw` whose `EndDraw` never comes leaves the buffer gathering
for ever and nothing more reaches the display from it. Pair them on
every path out, an error return included.

**SEE ALSO**

`EndDraw`, `rtg.RefreshRect`

**EXAMPLES**

```zig
gb.BeginDraw(rp);
gb.WritePixelArray(rp, ...); // the old pointer rubbed out
gb.WritePixelArray(rp, ...); // the new one drawn
gb.EndDraw(rp); // both reach the display together
```

## BitMapScale

Stretches a rectangle to fill another.

**SYNOPSIS**

```zig
fn BitMapScale(gb: *GraphicsBase, src: *const rtg.Surface, src_area: *const Rect, dest: *RastPort, dest_area: *const Rect) void
```

**SINCE**

0.13. LVO -164.

**INPUTS**

- `src` - the surface to stretch from.
- `src_area` - what of it to stretch, cut to what the surface has.
- `dest` - where it goes. Its clip decides what lands.
- `dest_area` - how big it becomes, and where.

**RESULT**

Nothing. `GERR_BAD_FORMAT` if the formats differ, `GERR_BAD_SIZE` if
either rectangle is empty.

**BEHAVIOR**

The nearest pixel for each, stepped with whole numbers - no smoothing.
It keeps a scaled-up shape's edges where they were rather than
blurring them across the pixels either side. Scaling down drops pixels
rather than averaging them. A RastPort that wants it smooth
(`RPTAG_Smooth`) gets each pixel mixed from the four round its place
instead where the picture is made larger, and the mean of all the
source it covers where it is made smaller, every pixel by how much of
it is covered - each way by itself. A smooth scale whose destination
is one whole piece of a board's buffer goes to the board's engine
(`rtg.ScalePixels`, each pixel stored - `RTGPIXF_STORE`) where it
takes the job. Between two surfaces of
32 bits a pixel (`bgra32` or `rgba32`) a smooth scale is drawn by
every core at once, on the machines whose displays read their picture
out of RAM.

Which source pixel a destination pixel comes from is worked out from the
destination rectangle's own corner and not from the clipped one, so a
stretch that is partly off the screen shows the right part of the
picture rather than sliding.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no. The work is unbounded, and it hands the rows it wrote on
  to the display at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The surface stays the caller's.

**BUGS**

None known.

**SEE ALSO**

`BltBitMapRastPort`

**EXAMPLES**

```zig
gb.BitMapScale(thumb, &.{ .max_x = 32, .max_y = 32 }, rp, &.{ .min_x = 10, .min_y = 10, .max_x = 138, .max_y = 138 });
```

## BlendBitMapPixels

Lays pixels of the caller's own over a rectangle of a buffer, each by its coverage, at a strength.

**SYNOPSIS**

```zig
fn BlendBitMapPixels(gb: *GraphicsBase, dest: *rtg.RtgBitMap, area: *const rtg.RtgRect, pixels: *const rtg.RtgPixels, alpha: u32) i32
```

**SINCE**

0.52. LVO -364.

**INPUTS**

- `dest` - the buffer: a board's, or an `RtgBitMap` of the caller's
  own that describes plain memory and names no board.
- `area` - the rectangle.
- `pixels` - the picture: its first byte, pitch and format, and the
  pixel that lands on the rectangle's top left corner. The rectangle's
  size is how much of it is read. A pitch of 0 lays its one row over
  every row of the rectangle.
- `alpha` - 0 to 255, the strength: multiplied into every pixel's
  coverage; 255 leaves the coverage as it is, 0 lays nothing.

**RESULT**

`GERR_OK` - also when none of the rectangle is inside the buffer;
`GERR_BAD_FORMAT` for a format without colours on either side,
`GERR_BAD_SIZE` for a side with no pixels or a picture's corner below
0. Nothing is laid then.

**BEHAVIOR**

**The buffer has no drawing state**, as `BltBitMap`'s sides have
none: the rectangle is cut to the buffer, the picture's corner moving
with whatever was cut off its top and left, and nothing is handed on
to a display - the caller does that (`rtg.RefreshRect`).

Each pixel is mixed with the one under it by its coverage: fully
covered goes down as it is, uncovered leaves the buffer alone. Below
full strength the coverage is taken times `alpha` / 256. A format
without coverage - `rgb565`, `rgb24` - covers by `alpha` alone, and so
does a picture with `RTGPIXF_OPAQUE` in its flags, whatever its
pixels' top byte holds: a window's buffer laid over the display as it
fades.

Where `dest` is a board's and the board has an engine that takes the
job, the engine lays it (`rtg.BlendPixels`). Otherwise the rows are
cut into bands and every core lays its share at once; a rectangle of
few pixels is laid by the caller alone, and so is a picture that lies
in the rows it is laid over.

**CONTEXT**

- Waits: for exec's workers, where the rows are shared; for the
  board's engine, where it takes the job.
- Interrupts: no. The work is unbounded.
- Locks: none taken. No spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The picture stays the caller's and is only
read.

**BUGS**

None known.

**SEE ALSO**

`BlendBitMapRect`, `BltBitMapRects`, `BlendPixelArray`

**EXAMPLES**

```zig
// A window's buffer over the display, half faded in.
const picture: rtg.RtgPixels = .{ .pixels = window.pixels, .pitch = window.pitch, .format = window.format, .flags = rtg.RTGPIXF_OPAQUE };
_ = gb.BlendBitMapPixels(display, &.{ .x = 40, .y = 30, .width = 320, .height = 200 }, &picture, 128);
```

## BlendBitMapRect

Lays a colour over a rectangle of a buffer by the colour's alpha.

**SYNOPSIS**

```zig
fn BlendBitMapRect(gb: *GraphicsBase, dest: *rtg.RtgBitMap, area: *const rtg.RtgRect, pen: graphics.Pen) i32
```

**SINCE**

0.52. LVO -368.

**INPUTS**

- `dest` - the buffer: a board's, or an `RtgBitMap` of the caller's
  own that describes plain memory and names no board.
- `area` - the rectangle.
- `pen` - the colour, 0xAARRGGBB: its alpha is how much of it lands.

**RESULT**

`GERR_OK` - also when none of the rectangle is inside the buffer;
`GERR_BAD_FORMAT` for a buffer in a format without colours,
`GERR_BAD_SIZE` for one with no pixels. Nothing is laid then.

**BEHAVIOR**

**The buffer has no drawing state**, as `BltBitMap`'s sides have
none: the rectangle is cut to the buffer, and nothing is handed on to
a display - the caller does that (`rtg.RefreshRect`).

Every pixel of the rectangle is mixed with the colour by the colour's
alpha, as `RectFill` lays a pen under `DRMD_BLEND`: none of it for an
alpha of 0, the colour itself for 255, and black at an alpha is a
shade.

Where `dest` is a board's and the board has an engine that takes the
job, the engine lays it (`rtg.BlendRect`). Otherwise the rows are cut
into bands and every core lays its share at once; a rectangle of few
pixels is laid by the caller alone.

**CONTEXT**

- Waits: for exec's workers, where the rows are shared; for the
  board's engine, where it takes the job.
- Interrupts: no. The work is unbounded.
- Locks: none taken. No spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`BlendBitMapPixels`, `BltBitMapRects`, `RectFill`

**EXAMPLES**

```zig
// What is there, a third darker.
_ = gb.BlendBitMapRect(display, &.{ .x = 0, .y = 0, .width = 640, .height = 480 }, 0x5500_0000);
```

## BlendPixelArray

Puts a rectangle of one's own pixels down over what is already there, mixing each with the pixel under it by its own coverage.

**SYNOPSIS**

```zig
fn BlendPixelArray(gb: *GraphicsBase, rp: *RastPort, pixels: [*]const u8, pitch: u32, format: u32, src_x: i32, src_y: i32, area: *const Rect) void
```

**SINCE**

0.20. LVO -308.

**INPUTS**

- `rp` - the RastPort. Its clip decides where the pixels land.
- `pixels` - the picture: rows of `pitch` bytes, each pixel in
  `format`.
- `pitch` - bytes from one row of it to the next.
- `format` - a `rtg.bitmaps.PixelFormat` with colours. One that
  carries coverage - `rgba32`, `bgra32`, `argb1555` - is what this
  call is for; one that does not covers what is under it outright,
  and then this is `WritePixelArray` at greater cost.
- `src_x` - where in the picture to start, across.
- `src_y` - where in it to start, down.
- `area` - where it lands, half-open. Its size is how much is taken.

**RESULT**

Nothing. `RPTAG_LastError` says `GERR_BAD_FORMAT` for a format with
no colours in it - `indexed8`, `mono1` - on either side, and then
nothing was written. `gray8` is taken on either side as a coverage:
read, it is the grey it stands for; written, a colour becomes its
brightness.

**BEHAVIOR**

Each pixel is mixed with the one under it, channel by channel, by its
own coverage: fully covered goes down as it is, not covered at all
leaves the surface alone, and between the two the colours are mixed
in that proportion. The pens and the draw mode are not used.

The surface keeps no coverage of its own: what is written is opaque,
because it is what the display will show. Blending a picture onto a
window twice therefore is not the same as blending it once.

When the clip cuts the front off, the picture starts that much
further in, so a clipped picture is cut rather than slid.

A piece that lies in a board's buffer goes to the board's blend
(`rtg.BlendPixels`) where it takes the job; the rest is mixed here.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no. The work is unbounded, and it hands the rows it
  wrote on to the display at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The picture stays the caller's.

**NOTES**

Every pixel is read back from the surface before it is written, so
this costs more than `WritePixelArray` and is worth using only for a
picture that really has soft or clear places in it.

**BUGS**

None known.

**SEE ALSO**

`WritePixelArray`, `ScalePixelArray`, `BltMaskRastPort`

**EXAMPLES**

```zig
gb.BlendPixelArray(rp, icon.ptr, 32 * 4, @intFromEnum(PixelFormat.rgba32), 0, 0, &.{ .min_x = x, .min_y = y, .max_x = x + 32, .max_y = y + 32 });
```

## BltBitMap

Moves a rectangle of pixels from one surface to another.

**SYNOPSIS**

```zig
fn BltBitMap(gb: *GraphicsBase, src: *const rtg.Surface, src_x: i32, src_y: i32, dest: *rtg.Surface, dest_x: i32, dest_y: i32, width: i32, height: i32) i32
```

**SINCE**

0.13. LVO -152.

**INPUTS**

- `src` - the surface to take from. An `RtgBitMap` is one by pointer.
- `src_x` - the rectangle's left edge in the source.
- `src_y` - its top edge.
- `dest` - the surface to put it in, in the same format.
- `dest_x` - where its left edge lands.
- `dest_y` - where its top edge lands.
- `width` - how wide the rectangle is.
- `height` - how tall.

**RESULT**

`GERR_OK`, or `GERR_BAD_FORMAT` for surfaces of two formats, which are
left alone: there is no RastPort to hold the error, so it is the
answer. What falls outside either surface is simply not moved, and is
no error.

**BEHAVIOR**

**Neither side has any drawing state**, so nothing is clipped, no draw
mode applies and nothing is handed on to a display - this is the move
itself, for a caller that has two pieces of memory and wants one in the
other. `BltBitMapRastPort` is the same move landing somewhere that does
have state.

The two may be the same surface and may overlap: rows are taken from
the end when moving down and bytes from the end when moving right.

A rectangle of many pixels is moved by every core at once on the
machines whose displays read their picture out of RAM: its rows in
bands, or, within one surface, in chains of rows that do not meet.

**CONTEXT**

- Waits: for exec's workers, where the rows are shared between the
  cores.
- Interrupts: no. The work is unbounded.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. Both surfaces stay the caller's.

**BUGS**

None known.

**SEE ALSO**

`BltBitMapRastPort`, `BltRastPort`

**EXAMPLES**

```zig
if (gb.BltBitMap(sheet, 32, 0, buffer, 0, 0, 16, 16) != graphics.GERR_OK) return;
```

## BltBitMapRastPort

Moves a rectangle of pixels into a RastPort.

**SYNOPSIS**

```zig
fn BltBitMapRastPort(gb: *GraphicsBase, src: *const rtg.Surface, src_x: i32, src_y: i32, dest: *RastPort, dest_x: i32, dest_y: i32, width: i32, height: i32) void
```

**SINCE**

0.13. LVO -156.

**INPUTS**

- `src` - where the pixels come from. A surface and not a RastPort: the
  source of a blit has no clip, no pens and no draw mode.
- `src_x` - the rectangle's left edge in the source.
- `src_y` - its top edge.
- `dest` - where they go. Its clip decides what lands, and the rows are
  handed on.
- `dest_x` - where the left edge lands.
- `dest_y` - where the top edge lands.
- `width` - how wide the rectangle is.
- `height` - how tall.

**RESULT**

Nothing. `GERR_BAD_FORMAT` if the two formats differ - converting is a
different operation and will be a different call.

**BEHAVIOR**

The destination's clip cuts it, and the board's engine moves it when
the destination is a board's buffer and the engine can.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no. The work is unbounded, and it hands the rows it wrote on
  to the display at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The surface stays the caller's.

**BUGS**

None known.

**SEE ALSO**

`BltMaskBitMapRastPort`, `BitMapScale`

**EXAMPLES**

```zig
gb.BltBitMapRastPort(picture, 0, 0, rp, 20, 20, 64, 48);
```

## BltBitMapRects

Moves several rectangles of pixels from a surface to a buffer as one job.

**SYNOPSIS**

```zig
fn BltBitMapRects(gb: *GraphicsBase, src: *const rtg.Surface, dest: *rtg.RtgBitMap, copies: [*]const rtg.RtgCopy, count: u32) i32
```

**SINCE**

0.52. LVO -360.

**INPUTS**

- `src` - the surface to take from. An `RtgBitMap` is one by pointer.
- `dest` - the buffer to put them in, in the same format: a board's
  (`AllocBitMap`, `AttachBitMap`), or an `RtgBitMap` of the caller's
  own that describes plain memory and names no board.
- `copies` - where from, where to and how big, one for each rectangle.
- `count` - how many there are.

**RESULT**

`GERR_OK`; `GERR_BAD_FORMAT` for two formats, `GERR_BAD_SIZE` for a
side with no pixels. Nothing is moved then. What falls outside either
side is not moved, and is no error.

**BEHAVIOR**

**Neither side has any drawing state**, as with `BltBitMap`: nothing
is clipped but to the two sides, no draw mode applies, and nothing is
handed on to a display - the caller does that (`rtg.RefreshRect`).

The rectangles are one job. Where `dest` is a board's and the board
has an engine that takes them, the engine copies them
(`rtg.CopyRects`). Otherwise the rows of all of them together are cut
into parts and every core copies its share at once, so the pieces of
a window seen between others cost one waking of the cores and not
one a piece; a job of few pixels is copied by the caller alone.

The rectangles must not overlap where they land: they are copied in
no order. Where the two sides share memory they are moved one after
another instead, each as `BltBitMap` moves it, so a rectangle may
overlap the place it came from.

On a board that is flipped between frames no picture is made of its
buffers while the rectangles land (`rtg.LockBitMap`): a window's
next frame copied whole is on the glass whole.

**CONTEXT**

- Waits: for exec's workers, where the rows are shared; for the
  board's engine, where it takes the job; and while a flipped board
  makes a picture.
- Interrupts: no. The work is unbounded.
- Locks: a flipped board's read lock, taken and given back here. No
  spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. Both sides and the list stay the caller's.

**BUGS**

None known.

**SEE ALSO**

`BltBitMap`, `BlendBitMapPixels`, `BlendBitMapRect`

**EXAMPLES**

```zig
const pieces = [_]rtg.RtgCopy{
    .{ .src_x = 0, .src_y = 0, .width = 200, .height = 40, .dest_x = 100, .dest_y = 80 },
    .{ .src_x = 0, .src_y = 40, .width = 60, .height = 100, .dest_x = 100, .dest_y = 120 },
};
if (gb.BltBitMapRects(window, display, &pieces, pieces.len) != graphics.GERR_OK) return;
_ = rb.RefreshRect(display, &.{ .x = 100, .y = 80, .width = 200, .height = 140 });
```

## BltCoverBitMapRastPort

A rectangle of a surface laid over what is there, each pixel mixed with the one under it by how much of it the cover says lands.

**SYNOPSIS**

```zig
fn BltCoverBitMapRastPort(gb: *GraphicsBase, src: *const rtg.Surface,
    src_area: *const Rect, dest: *RastPort, dest_x: i32, dest_y: i32,
    cover: *const Cover) void
```

**SINCE**

0.21. LVO -328.

**INPUTS**

- `src` - the surface the pixels come from.
- `src_area` - the rectangle of it to take, half-open, cut to the
  surface.
- `dest` - the RastPort they go to. Its clip decides what lands.
- `dest_x` - where the rectangle's left edge goes.
- `dest_y` - where its top edge goes.
- `cover` - how much of it lands: `alpha` for the whole blit, `bits`
  for a byte a pixel, or both, which multiply.

**RESULT**

Nothing. `RPTAG_LastError` says why nothing was drawn: `GERR_BAD_SIZE`
for a surface with no pixels.

**BEHAVIOR**

What `BltMaskBitMapRastPort` does with one bit a pixel, done with 256
steps. Every pixel is read from the source, taken apart into its
colour, given the coverage as its alpha, and mixed with the pixel
under it - the same mixing a picture with an alpha channel gets from
`BlendPixelArray`, so a shape drawn the two ways matches.

The coverage of a pixel is the source's own alpha, times `bits` where
there are bits, times `alpha`. A source in a format that carries no
alpha counts as covering fully, so `rgb565` through a `bits` plane is
the ordinary case: a shape with soft edges.

`bits` is read at the source rectangle's own corner, so the coverage
travels with the shape rather than with where it lands.

The source may be in another format than the destination, because
every pixel goes through a colour on the way. It is slower than
`BltBitMapRastPort`, which moves whole rows of one format, and that is
the call to use when nothing has to be mixed.

Coverage 0 writes nothing at all - not the pixel it would have
written, and not a read of what is under it.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The `bits` plane belongs to the caller and is
only read.

**NOTES**

- A shadow is `BlurCoverage` on a `gray8` surface and then this call
  with that surface as `bits` and a one-colour source.
- A window dimmed behind a requester is this call with `alpha` alone.

**BUGS**

None known.

**SEE ALSO**

`BltMaskBitMapRastPort`, `BltBitMapRastPort`, `BlendPixelArray`,
`BlurCoverage`

**EXAMPLES**

```zig
// A picture faded half in.
gb.BltCoverBitMapRastPort(picture, &whole, rp, 20, 20, &.{ .alpha = 128 });

// A shape with soft edges: its coverage is a gray8 plane.
gb.BltCoverBitMapRastPort(shape, &whole, rp, 20, 20,
    &.{ .bits = soft.pixels.?, .pitch = soft.pitch });
```

## BltMaskBitMapRastPort

The same, leaving alone the pixels the mask does not cover.

**SYNOPSIS**

```zig
fn BltMaskBitMapRastPort(gb: *GraphicsBase, src: *const rtg.Surface, src_x: i32, src_y: i32, dest: *RastPort, dest_x: i32, dest_y: i32, width: i32, height: i32, mask: [*]const u8, mask_pitch: u32) void
```

**SINCE**

0.13. LVO -160.

**INPUTS**

- `src` - where the pixels come from.
- `src_x` - the rectangle's left edge in the source.
- `src_y` - its top edge.
- `dest` - where they go. Its clip decides what lands.
- `dest_x` - where the left edge lands.
- `dest_y` - where the top edge lands.
- `width` - how wide the rectangle is.
- `height` - how tall.
- `mask` - one bit to a pixel, read from the source's corner, so it
  travels with the shape. `DRMD_INVERSVID` swaps which bit means copy.
- `mask_pitch` - bytes from one row of the mask to the next.

**RESULT**

Nothing. `GERR_BAD_FORMAT` in `dest` if the formats differ.

**BEHAVIOR**

This is the blit an icon wants: a shape moved over a background it does
not cover. No engine is asked - an engine copies rectangles, and this is
a rectangle with holes in it.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no. The work is unbounded, and it hands the rows it wrote on
  to the display at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The surface and the mask stay the caller's.

**BUGS**

None known.

**SEE ALSO**

`BltBitMapRastPort`, `BltMaskRastPort`

**EXAMPLES**

```zig
gb.BltMaskBitMapRastPort(icon, 0, 0, rp, x, y, 32, 32, &icon_mask, 4);
```

## BltMaskRastPort

Moves a rectangle, leaving alone the pixels the mask does not cover.

**SYNOPSIS**

```zig
fn BltMaskRastPort(gb: *GraphicsBase, src: *RastPort, dest: *RastPort, area: *const Rect, dest_x: i32, dest_y: i32, mask: [*]const u8, mask_pitch: u32) void
```

**SINCE**

0.12. LVO -148.

**INPUTS**

- `src` - where the pixels come from. A layer's is read through its
  targets, as `BltRastPort` reads it.
- `dest` - where they go. Both must be in one format.
- `area` - what to take, in the source's coordinates.
- `dest_x` - where its top-left lands, across.
- `dest_y` - where it lands, down.
- `mask` - one bit to a pixel, the same shape as `area`, read where the
  source is read, so it travels with the shape.
- `mask_pitch` - bytes from one row of the mask to the next.

**RESULT**

Nothing. `GERR_BAD_FORMAT` in `dest` if the formats differ.

**BEHAVIOR**

A set bit is copied and a clear bit is left alone, and
`DRMD_INVERSVID` swaps that. This is the blit an icon wants: a shape
moved over a background it does not cover.

No engine: an engine copies rectangles, and this is a rectangle with
holes in it.

A layer read in pieces reads the mask at each piece's place in it, so
the shape stays whole wherever its parts are kept (since 0.34).

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no. The work is unbounded, and it hands the rows it wrote on
  to the display at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The mask stays the caller's.

**BUGS**

None known.

**SEE ALSO**

`BltRastPort`, `BltTemplate`

**EXAMPLES**

```zig
gb.BltMaskRastPort(icons, rp, &icon_area, x, y, &icon_mask, 4);
```

## BltPattern

Fills a rectangle with a tile, repeated.

**SYNOPSIS**

```zig
fn BltPattern(gb: *GraphicsBase, rp: *RastPort, bits: [*]const u8, pitch: u32, width: u32, height: u32, area: *const Rect) void
```

**SINCE**

0.12. LVO -144.

**INPUTS**

- `rp` - the RastPort. Its pens, draw mode and clip decide the result.
- `bits` - the tile, one bit to a pixel, as a template's shape is.
- `pitch` - bytes from one row of the tile to the next.
- `width` - how wide the tile is before it repeats.
- `height` - how tall. 0 either way is `GERR_BAD_SIZE`.
- `area` - what to fill, half-open.

**RESULT**

Nothing. `GERR_BAD_SIZE` in the RastPort for a tile of no size.

**BEHAVIOR**

**The tile is anchored to the surface, not to the rectangle.** So two
rectangles filled with one pattern line up where they meet, and a
desktop repainted in pieces looks like one desktop rather than a grid
of them. That is the whole reason a pattern is a call of its own rather
than a loop in the caller.

Clear bits and the engine work as for a template.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no. The work is unbounded, and it hands the rows it wrote on
  to the display at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The tile stays the caller's.

**BUGS**

None known.

**SEE ALSO**

`BltTemplate`, `RectFill`

**EXAMPLES**

```zig
gb.BltPattern(rp, &checker, 1, 8, 8, &desktop);
```

## BltRastPort

Moves a rectangle from one RastPort to another.

**SYNOPSIS**

```zig
fn BltRastPort(gb: *GraphicsBase, src: *RastPort, dest: *RastPort, area: *const Rect, dest_x: i32, dest_y: i32) void
```

**SINCE**

0.5. LVO -48.

**INPUTS**

- `src` - where the pixels come from. Its clip is not consulted: a clip
  says what may be *written*. A RastPort with targets - a layer's - is
  read through them, as it is written.
- `dest` - where they go. Its clip decides what lands.
- `area` - what to take, in the source's coordinates, half-open.
- `dest_x`, `dest_y` - where `area`'s top left lands in the
  destination.

**RESULT**

Nothing. Nothing lands if the two are in different formats, if the area
is outside the source, or if where it would land is outside the
destination's clip - none of which is an error.

**BEHAVIOR**

The area is first cut to what the source actually has, then moved to
where it would land and clipped there, and only then copied - which is
the only order that gets a partly-clipped copy right.

A layer's RastPort keeps its pixels where its targets say: each part of
the area is read from wherever that part is kept - the display where
the layer shows, a keeping surface where it is covered - at the target's
offset, so a layer reads in its own coordinates. A part no target
covers is kept nowhere and nothing lands for it. Before 0.34 the
RastPort's surface was read at the layer's coordinates, which, where
the layers share the display's buffer, is the display's corner and not
the layer.

The two RastPorts may be the same one and the rectangles may overlap:
rows are taken from the end when moving down and bytes from the end
when moving right, so a rectangle can be moved over itself.

Both must be in the same format. Moving between formats means unpacking
and repacking every pixel, which is a different operation and will be a
different call.

What was written in the destination is handed on to the display before
it returns, as every drawing call does.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no. The work is unbounded and it hands rows on at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The destination's surface is written.

**NOTES**

- This is the other half of SMART_REFRESH: what was covered is kept in
  a bitmap of its own and put back with this.
- The pen and the draw mode are not consulted. A blit moves pixels; it
  does not compose them.

**BUGS**

None known.

**SEE ALSO**

`AllocBitMapTagList`, `RectFill`, `rtg.CopyRect`

**EXAMPLES**

```zig
// Keep what is under a box, then put it back.
gb.BltRastPort(screen_rp, saved_rp, &box, 0, 0);
// ... draw over the screen ...
gb.BltRastPort(saved_rp, screen_rp, &.{
    .min_x = 0, .min_y = 0,
    .max_x = box.width(), .max_y = box.height(),
}, box.min_x, box.min_y);
```

## BltTemplate

Stencils a shape onto the surface in the pens.

**SYNOPSIS**

```zig
fn BltTemplate(gb: *GraphicsBase, rp: *RastPort, bits: [*]const u8, pitch: u32, src_x: i32, src_y: i32, area: *const Rect) void
```

**SINCE**

0.12. LVO -140.

**INPUTS**

- `rp` - the RastPort. Its pens, draw mode and clip decide the result.
- `bits` - the shape, one bit to a pixel, the leftmost pixel of a row in
  the highest bit of its first byte.
- `pitch` - bytes from one row of the shape to the next.
- `src_x` - where in the shape to start, across. So one sheet of glyphs or
  icons can be drawn from without cutting it up.
- `src_y` - where in the shape to start, down.
- `area` - where it lands, half-open. Its size is how much is taken.

**RESULT**

Nothing.

**BEHAVIOR**

**The draw mode says what a clear bit means**, so there are no flags to
pass: `DRMD_JAM1` leaves the surface alone where the shape is clear,
`DRMD_JAM2` puts the background pen there, and `DRMD_INVERSVID` swaps
set and clear. That is the rule the line pattern already follows - a
shape and a dotted line are the same idea at different sizes.

The board's engine does it when it can. It writes the two colours it is
given and nothing else, so a mode that inverts the destination or a pen
that is not opaque comes back here instead.

When the clip cuts the front off, the shape starts that much further
in - otherwise a clipped shape would slide rather than be cut.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no. The work is unbounded, and it hands the rows it wrote on
  to the display at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The shape stays the caller's.

**BUGS**

None known.

**SEE ALSO**

`BltPattern`, `BltMaskRastPort`, `Text`

**EXAMPLES**

```zig
gb.BltTemplate(rp, &arrow_bits, 2, 0, 0, &.{ .min_x = x, .min_y = y, .max_x = x + 16, .max_y = y + 16 });
```

## BlurCoverage

Blurs a coverage surface in place.

**SYNOPSIS**

```zig
fn BlurCoverage(gb: *GraphicsBase, cover: *rtg.Surface,
    area: *const Rect, radius: u32) void
```

**SINCE**

0.21. LVO -332.

**INPUTS**

- `cover` - a `gray8` surface: a byte a pixel, 0 for none of it and
  255 for all of it. It is read and written.
- `area` - the part of it to blur, half-open and cut to the surface.
- `radius` - how far the blur reaches, at most 64. 0 does nothing.

**RESULT**

Nothing. A surface in any other format is left alone.

**BEHAVIOR**

A box blur: every pixel becomes the average of the ones within
`radius` of it, done across and then down, three times over. Three
passes of a box are close enough to a Gaussian that the difference
cannot be seen in a shadow, and each pass keeps a running sum - a
value added as it comes into the window and taken off as it leaves -
so the work is the same whatever the radius.

Outside `area` reads as nothing, so a shape blurred near the edge of
its surface fades out there rather than repeating itself.

The surface is a coverage and not a picture: it is what
`BltCoverBitMapRastPort` takes as `bits`. Nothing is handed to a
display, because a coverage is not something a display shows.

**CONTEXT**

- Waits: no.
- Interrupts: no. A large area is a great deal of work.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated: the window of original values is on the stack,
which is what bounds the radius.

**NOTES**

A shadow is drawn once and kept. Blurring one every time a window
redraws is the one thing in this library that is too slow to do per
frame on this machine.

**BUGS**

None known.

**SEE ALSO**

`BltCoverBitMapRastPort`, `AllocBitMapTagList`

**EXAMPLES**

```zig
// A soft shadow: a filled shape on a gray8 surface, blurred, then
// laid down in the shadow's colour.
const tags = [_]TagItem{
    .{ .tag = graphics.BMTAG_Width, .data = 120 },
    .{ .tag = graphics.BMTAG_Height, .data = 60 },
    .{ .tag = graphics.BMTAG_Format, .data = @intFromEnum(rtg.PixelFormat.gray8) },
    .{},
};
const soft = gb.AllocBitMapTagList(&tags) orelse return;
defer gb.FreeBitMap(soft);
// ... fill the shape into `soft` at full coverage ...
gb.BlurCoverage(soft, &.{ .max_x = 120, .max_y = 60 }, 6);
```

## ClearRectRegion

Takes a rectangle out of a region.

**SYNOPSIS**

```zig
fn ClearRectRegion(gb: *GraphicsBase, region: *Region, rect: *const Rect) bool
```

**SINCE**

0.8. LVO -228.

**INPUTS**

- `region` - the region to change.
- `rect` - the rectangle to take out. An empty one takes nothing.

**RESULT**

False if a rectangle could not be allocated. The region is then as it
was: the new list is built beside the old one and only swapped in when
all of it succeeded.

**BEHAVIOR**

Every rectangle of the region that meets it is cut into the up to four
pieces that lie around it. This one cut is the geometry every other
region call rests on. A rectangle it does not meet stays as it is, so
the call costs what it cuts, not what the region holds; and nothing
changes until every piece has been had, so a call that runs out of
memory leaves the region as it was.

**CONTEXT**

- Waits: no.
- Interrupts: no. Rectangles come from the region pool.
- Locks: none taken; keeping others off the region is the caller's.
- Process: a Task will do.

**OWNERSHIP**

The region keeps its rectangles in the region pool.

**BUGS**

None known.

**SEE ALSO**

`SubRegionRegion`, `OrRectRegion`

**EXAMPLES**

```zig
_ = gb.ClearRectRegion(visible, &covering_window);
```

## ClearRegion

Empties a region, keeping the region itself.

**SYNOPSIS**

```zig
fn ClearRegion(gb: *GraphicsBase, region: *Region) void
```

**SINCE**

0.8. LVO -208.

**INPUTS**

- `region` - the region.

**RESULT**

Nothing.

**BEHAVIOR**

Every rectangle goes back to the pool and the bounds become empty, so
the region can be filled again without a new one.

**CONTEXT**

- Waits: no.
- Interrupts: no. It frees memory.
- Locks: none taken; keeping others off the region is the caller's.
- Process: a Task will do.

**OWNERSHIP**

The rectangles are gone; the region stays the caller's.

**BUGS**

None known.

**SEE ALSO**

`DisposeRegion`, `NewRegion`

**EXAMPLES**

```zig
gb.ClearRegion(region);
```

## CloseFont

Gives a font back.

**SYNOPSIS**

```zig
fn CloseFont(gb: *GraphicsBase, font: ?*TextFont) void
```

**SINCE**

0.11. LVO -128.

**INPUTS**

- `font` - the font, or null, which does nothing.

**RESULT**

Nothing.

**BEHAVIOR**

One open given back. A font in the ROM stays whatever the count says.

**CONTEXT**

- Waits: yes, while another task holds the font list.
- Interrupts: no.
- Locks: no spinlock may be held: it waits for the font list's semaphore.
- Process: a Task will do.

**OWNERSHIP**

The caller's open is gone.

**NOTES**

- A RastPort still drawing with it should be given another font first.
  Nothing goes wrong today, since a font in the ROM stays, but that is
  the ROM's doing rather than this call's.

**BUGS**

None known.

**SEE ALSO**

`OpenFont`, `RemFont`

**EXAMPLES**

```zig
gb.CloseFont(font);
```

## CreateRastPortTagList

A surface to draw into and the state to draw it with.

**SYNOPSIS**

```zig
fn CreateRastPortTagList(gb: *GraphicsBase, tags: ?[*]const TagItem) ?*RastPort
```

**SINCE**

0.2, `RPTAG_TextDirection` since 0.42, `RPTAG_LetterSpacing`
and `RPTAG_WordSpacing` since 0.58, `RPTAG_TextOrientation` since
0.65, `RPTAG_FractionalText` and `RPTAG_TextFraction` since 0.67,
`RPTAG_TextContext` and `RPTAG_InkOverflow` since 0.68. LVO -20.

**INPUTS**

- `tag_list` - what to make it on and what state to give it, or null
  for a RastPort on the display with its default pens.
  - `RPTAG_Surface` (`*Surface`) - plain memory. No board is behind it,
    so everything is drawn in software and nothing is refreshed.
  - `RPTAG_BitMap` (`*RtgBitMap`) - a buffer of a board's. The board's
    engine is then available.
  - `RPTAG_Board` (`*RtgBoard`) - the buffer that board is displaying.
  - `RPTAG_APen`, `RPTAG_BPen` (u32, 0xAARRGGBB) - the pens. Default
    white on black, so that a RastPort nobody configured still draws
    something a person can see.
  - `RPTAG_DrMd` (`DrawMode`) - default `.copy`.
  - `RPTAG_TextDirection` - how its text reads, default
    `TEXTDIR_LEFT_TO_RIGHT`; from right to left, drawn from the
    point leftwards since 0.61 (`Text`).
  - `RPTAG_LetterSpacing`, `RPTAG_WordSpacing` (`i32`, 64ths of a
    pixel) - what its text calls put after each cluster and after
    each word separator; default 0.
  - `RPTAG_TextOrientation` - along a line or down a column, default
    `TEXTORIENT_HORIZONTAL`; a value it does not know is that.
  - `RPTAG_FractionalText` (`bool`) - its text set from advances in
    64ths of a pixel; default not.
  - `RPTAG_TextFraction` (`i32`, 0 to 63) - the 64ths of a pixel its
    point stands past the cursor; default 0, as any other value.
  - `RPTAG_TextContext` (`*const TextContext`) - the text before and
    after the one drawn, which it is shaped with; a copy is kept,
    the texts are the caller's to keep. Default none.
  - `RPTAG_InkOverflow` (`bool`) - `Text` draws the ink of coverage
    and colour above and below the line's rows, and `TextExtent` and
    `TextFit` count it; default not.

  The first of Surface, BitMap and Board that is present wins; with
  none of them the View is used.

**RESULT**

The RastPort, or null. Null means one of three things, and none of them
sets an error code yet - the call that reports one arrives with the
drawing calls:
- there was no memory for it;
- nothing was named and there is no display, or the board named is
  showing nothing;
- the surface's format is one no pen can be packed for (`indexed8`,
  `mono1`). It is refused here rather than handed back to fail at every
  drawing call. A `gray8` surface is a coverage and is taken: a pen is
  written as its brightness, so white is all of it and black none.

**BEHAVIOR**

The pens are packed into the surface's format once, here, and kept
packed, so the drawing path never converts a colour.

With no tags the buffer is the View's: the first board rtg.library
lists, and the buffer it is displaying. Both are asked for afresh each
time - a board's displayed buffer can be swapped, and a board can be
deleted - and the base is left holding the board that answered.

A RastPort holds the buffer it was made on. Showing another buffer on
the board afterwards does not move it, which is what double buffering
wants: the RastPort is where the drawing goes, not where the eye is.

**CONTEXT**

- Waits: no.
- Interrupts: no. It allocates, and finding the View takes rtg's board
  list.
- Locks: none needed; the View is looked up under rtg's board list.
- Process: a Task will do.

**OWNERSHIP**

The RastPort is the caller's until `FreeRastPort`. The buffer is not
touched and not claimed: a board's belongs to rtg.library and memory to
whoever lent it, and both must outlive the RastPort.

**NOTES**

- A pen is a colour, `0xAARRGGBB`, never an index. There is no palette
  on this hardware, and a colour already packed for one surface would
  be the wrong bits for the next.
- Only an opaque pen (`AA` = `0xFF`) can be handed to a board's engine,
  which takes one colour word and writes it. Anything less has to be
  composed pixel by pixel, in software.

**BUGS**

None known.

**SEE ALSO**

`FreeRastPort`, `rtg.AllocBitMap`, `rtg.BoardDisplayBitMap`,
`rtg.RefreshRect`

**EXAMPLES**

```zig
// The display, in one call.
const gb: *GraphicsBase = @ptrCast(
    sys.OpenLibrary(sdk.graphics.GRAPHICSNAME, 0) orelse return);
defer sys.CloseLibrary(@ptrCast(gb));

const rp = gb.CreateRastPortTagList(null) orelse {
    // No display on this machine, or no memory.
    return;
};
defer gb.FreeRastPort(rp);

// A buffer of one's own, in red, composed over what is there.
const tags = [_]TagItem{
    .{ .tag = sdk.graphics.RPTAG_BitMap, .data = @intFromPtr(bm) },
    .{ .tag = sdk.graphics.RPTAG_APen, .data = 0x80FF0000 },
    .{ .tag = sdk.graphics.RPTAG_DrMd, .data = @intFromEnum(
        sdk.graphics.DRMD_BLEND) },
    .{ .tag = sdk.utility.TAG_DONE, .data = 0 },
};
const off = gb.CreateRastPortTagList(&tags) orelse return;
defer gb.FreeRastPort(off);
```

## DisposeRegion

Gives a region back, with every rectangle in it.

**SYNOPSIS**

```zig
fn DisposeRegion(gb: *GraphicsBase, region: ?*Region) void
```

**SINCE**

0.8. LVO -204.

**INPUTS**

- `region` - the region. Null does nothing.

**RESULT**

Nothing.

**BEHAVIOR**

Every rectangle goes back to the region pool, then the region itself.

**CONTEXT**

- Waits: no.
- Interrupts: no. It frees memory.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The region and its rectangles are gone.

**NOTES**

- A RastPort still using it as its clip region must be given another
  clip first, or it will be reading freed memory.

**BUGS**

None known.

**SEE ALSO**

`NewRegion`, `ClearRegion`

**EXAMPLES**

```zig
gb.DisposeRegion(region);
```

## Draw

Draws a line from the current point, which then moves to the end of it.

**SYNOPSIS**

```zig
fn Draw(gb: *GraphicsBase, rp: *RastPort, x: i32, y: i32) void
```

**SINCE**

0.6. LVO -56.

**INPUTS**

- `rp` - the RastPort, whose pen, draw mode and clip decide the result.
- `x`, `y` - where the line ends. Either end may be outside the
  surface.

**RESULT**

Nothing. A line entirely outside the clip draws nothing, which is an
answer and not an error.

**BEHAVIOR**

Both ends are drawn, so a Move followed by a Draw to the same place puts
down one pixel.

**The current point moves whether or not anything was drawn.** It is
where the next Draw starts from, not where the last one reached, so a
run of Draws traces the shape that was asked for even while part of it
is off the surface.

The line is cut to the clip before any of it is walked, rather than
walked with every pixel tested - so a line mostly off the surface costs
almost nothing, which is what a window dragged half off the screen will
ask for constantly.

There is no engine call: a board's engine fills and copies rectangles,
and this is neither. A pen that is not opaque composes under
`.src_over`, as everywhere else.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no. The work is unbounded and it hands rows on at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

- The rows written, across the box of the two ends, are handed on to
  the display before it returns, as every drawing call does. A run of Draws therefore costs a refresh
  each; that is the same bargain RectFill makes, and the place to
  change it if it is ever measured to matter is `handOn`.

**BUGS**

None known.

**SEE ALSO**

`Move`, `RectFill`

**EXAMPLES**

```zig
// A box, drawn as four lines.
gb.Move(rp, 10, 10);
gb.Draw(rp, 100, 10);
gb.Draw(rp, 100, 60);
gb.Draw(rp, 10, 60);
gb.Draw(rp, 10, 10);
```

## DrawArc

Part of a circle's outline.

**SYNOPSIS**

```zig
fn DrawArc(gb: *GraphicsBase, rp: *RastPort, cx: i32, cy: i32, radius: i32, from: i32, to: i32) void
```

**SINCE**

0.9. LVO -88.

**INPUTS**

- `rp` - the RastPort. Its pen, draw mode, line pattern and clip decide
  the result.
- `cx` - the centre's column.
- `cy` - the centre's row.
- `radius` - in pixels; below 0 draws nothing.
- `from` - where the arc starts, in degrees, with 0 to the right and 90
  upward.
- `to` - where it ends, the way the numbers increase. Equal to `from`
  draws nothing; `DrawCircle` draws all of it.

**RESULT**

Nothing.

**BEHAVIOR**

The circle is walked as usual and each point is asked whether it lies in
the sweep. That question is answered with two cross products against
the sweep's edges, so no angle is ever computed for a point - the only
trigonometry is the two edges, and it comes from a table of a quarter
turn the compiler worked out. Nothing here needs floating point at run
time.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no. The work is unbounded, and it hands the rows it wrote on
  to the display at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`DrawCircle`, `AreaArc`

**EXAMPLES**

```zig
gb.DrawArc(rp, 160, 100, 40, 0, 90); // the upper right quarter
```

## DrawCircle

A circle's outline.

**SYNOPSIS**

```zig
fn DrawCircle(gb: *GraphicsBase, rp: *RastPort, cx: i32, cy: i32, radius: i32) void
```

**SINCE**

0.9. LVO -80.

**INPUTS**

- `rp` - the RastPort. Its pen, draw mode, line pattern and clip decide
  the result.
- `cx` - the centre's column.
- `cy` - the centre's row.
- `radius` - in pixels. 0 is one pixel; less draws nothing.

**RESULT**

Nothing.

**BEHAVIOR**

The midpoint algorithm: one eighth of it is walked with whole numbers
only and the other seven come from its symmetry, so there is no
rounding to drift and no arithmetic a small machine minds.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no. The work is unbounded, and it hands the rows it wrote on
  to the display at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`DrawEllipse`, `DrawArc`, `AreaCircle`

**EXAMPLES**

```zig
gb.DrawCircle(rp, 160, 100, 40);
```

## DrawEllipse

An ellipse's outline.

**SYNOPSIS**

```zig
fn DrawEllipse(gb: *GraphicsBase, rp: *RastPort, cx: i32, cy: i32, rx: i32, ry: i32) void
```

**SINCE**

0.9. LVO -84.

**INPUTS**

- `rp` - the RastPort. Its pen, draw mode, line pattern and clip decide
  the result.
- `cx` - the centre's column.
- `cy` - the centre's row.
- `rx` - the radius across.
- `ry` - the radius up and down. Either below 0 draws nothing.

**RESULT**

Nothing.

**BEHAVIOR**

Walked in two halves - where it runs mostly sideways, and where it runs
mostly up and down - because one decision variable cannot serve both.
A radius of 0 in either direction is a straight run rather than a
curve, and is drawn as one.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no. The work is unbounded, and it hands the rows it wrote on
  to the display at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`DrawCircle`, `AreaEllipse`

**EXAMPLES**

```zig
gb.DrawEllipse(rp, 160, 100, 60, 30);
```

## DrawHLine

A run of pixels rightward.

**SYNOPSIS**

```zig
fn DrawHLine(gb: *GraphicsBase, rp: *RastPort, x: i32, y: i32, length: i32) void
```

**SINCE**

0.9. LVO -68.

**INPUTS**

- `rp` - the RastPort. Its pen, draw mode, line pattern and clip decide
  the result.
- `x` - where the run starts, across.
- `y` - its row.
- `length` - how many pixels. 0 or less draws nothing.

**RESULT**

Nothing. What the clip keeps out is not drawn, which is not an error.

**BEHAVIOR**

Patterned like a line, and the pattern counts from the start of the run
rather than from where the clip let it begin - so a run cut in two by
the clip is dotted as though it had not been.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no. The work is unbounded, and it hands the rows it wrote on
  to the display at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`DrawVLine`, `DrawRect`, `RectFill`

**EXAMPLES**

```zig
gb.DrawHLine(rp, 10, 20, 100);
```

## DrawPoly

A line through each of a list of points.

**SYNOPSIS**

```zig
fn DrawPoly(gb: *GraphicsBase, rp: *RastPort, count: u32, points: [*]const graphics.Point) void
```

**SINCE**

0.9. LVO -92.

**INPUTS**

- `rp` - the RastPort. Its pen, draw mode, line pattern and clip decide
  the result, and its current point is where the first leg starts.
- `count` - how many points.
- `points` - where to go, in turn. A closed shape repeats its first point
  at the end.

**RESULT**

Nothing. The current point is left at the last point.

**BEHAVIOR**

Each leg is an ordinary `Draw`, so the current point follows it, the
clipping is the same clipping, and the line pattern runs on round the
corners rather than starting again at each.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no. The work is unbounded, and it hands the rows it wrote on
  to the display at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`Draw`, `Move`, `AreaDraw`

**EXAMPLES**

```zig
const corners = [_]graphics.Point{ .{ .x = 60, .y = 10 }, .{ .x = 60, .y = 60 }, .{ .x = 10, .y = 10 } };
gb.Move(rp, 10, 10);
gb.DrawPoly(rp, corners.len, &corners);
```

## DrawRect

The outline of a rectangle.

**SYNOPSIS**

```zig
fn DrawRect(gb: *GraphicsBase, rp: *RastPort, area: *const Rect) void
```

**SINCE**

0.9. LVO -76.

**INPUTS**

- `rp` - the RastPort. Its pen, draw mode, line pattern and clip decide
  the result.
- `area` - half-open, as every rectangle here is: the outline is drawn
  just inside `max_x` and `max_y`. An empty one draws nothing.

**RESULT**

Nothing.

**BEHAVIOR**

Four runs, with the corners belonging to the two horizontal ones so
that **no pixel is drawn twice**. That is not tidiness: under
`DRMD_COMPLEMENT` a pixel drawn twice is a pixel put back, and the
corners would be holes.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no. The work is unbounded, and it hands the rows it wrote on
  to the display at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`RectFill`, `DrawHLine`

**EXAMPLES**

```zig
gb.DrawRect(rp, &.{ .min_x = 10, .min_y = 10, .max_x = 110, .max_y = 60 });
```

## DrawRoundBevel

Draws the outline of a rectangle whose corners are rounded as a bevel: one colour on the top and the left, another on the bottom and the right.

**SYNOPSIS**

```zig
fn DrawRoundBevel(gb: *GraphicsBase, rp: *RastPort, area: *const Rect,
    radius: u32, light: Pen, dark: Pen) void
```

**SINCE**

0.25. LVO -340.

**INPUTS**

- `rp` - the RastPort. Its line width, its smooth edges, its draw mode
  and its clip decide the result; its pen is left as it was.
- `area` - the rectangle the outline sits in, half-open.
- `radius` - how far the corners are rounded. 0 is a square bevel.
- `light` - the colour of the top and the left: the shine of a raised
  bevel, the shadow of a recessed one.
- `dark` - the colour of the bottom and the right.

**RESULT**

Nothing.

**BEHAVIOR**

The outline is the one `DrawRoundRect` draws with the same line width:
`RPTAG_LineWidth` thick, growing inward, its inner edge the same shape
with a radius that much smaller, with smooth edges under
`RPTAG_Smooth`.

A pixel of it is light when it is nearer the top or the left edge than
the bottom or the right one, and dark otherwise. The two colours meet
on the diagonal through the top-right and the bottom-left corner, which
runs through the middle of a rounded corner's quarter circle - where a
square bevel's angled joins meet too - however long or short the box
is. The change is hard: each pixel is wholly one colour, decided at its
middle. A pixel exactly on the diagonal is light in the box's left half
and dark in its right one, so the two corners mirror each other.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

- The line pattern is not used: a bevel is solid.
- A ridge or a groove is two of these, the inner one in the box the
  outer one leaves, with its colours the other way round.

**BUGS**

None known.

**SEE ALSO**

`DrawRoundRect`, `FillRoundRect`, `RPTAG_LineWidth`, `RPTAG_Smooth`

**EXAMPLES**

```zig
// A raised button two pixels deep with rounded corners.
gb.SetRPAttrs(rp, &[_]TagItem{
    .{ .tag = graphics.RPTAG_LineWidth, .data = 2 },
    .{ .tag = graphics.RPTAG_Smooth, .data = 1 },
    .{},
});
gb.DrawRoundBevel(rp, &box, 6, shine, shadow);
```

## DrawRoundRect

The outline of a rectangle whose corners are rounded.

**SYNOPSIS**

```zig
fn DrawRoundRect(gb: *GraphicsBase, rp: *RastPort, area: *const Rect,
    radius: u32) void
```

**SINCE**

0.21. LVO -320.

**INPUTS**

- `rp` - the RastPort. Its pen, its line pattern, its draw mode and
  its clip decide the result.
- `area` - the rectangle the outline sits in, half-open: the line is
  drawn on the rows `min_y` and `max_y - 1` and the columns `min_x`
  and `max_x - 1`.
- `radius` - how far the corners are rounded. 0 is `DrawRect`.

**RESULT**

Nothing.

**BEHAVIOR**

Four straight edges, shortened by the radius at each end, and a
quarter circle in each corner. The corners come off the same table of
insets `FillRoundRect` fills from, so an outline drawn round a fill of
the same radius and rectangle meets it exactly with no gap and no
doubled line.

A `radius` larger than half the shorter side is taken down to it, and
to 256 in any case.

The line pattern runs along the straight edges and round the corners
as one walk, so a dashed outline keeps its rhythm through a corner.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated; the corner's table is on the stack.

**NOTES**

A radius of 1 rounds by a single pixel at each corner, which is what a
frame that should not look sharp usually wants.

**BUGS**

None known.

**SEE ALSO**

`FillRoundRect`, `DrawRect`, `RPTAG_LinePattern`

**EXAMPLES**

```zig
// A field, drawn round a fill of the same shape.
const box = graphics.Rect{ .min_x = 8, .min_y = 8, .max_x = 160, .max_y = 34 };
gb.FillRoundRect(rp, &box, 6);
gb.SetRPAttrs(rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = ink }, .{} });
gb.DrawRoundRect(rp, &box, 6);
```

## DrawVLine

A run of pixels downward. `DrawHLine` turned on its side.

**SYNOPSIS**

```zig
fn DrawVLine(gb: *GraphicsBase, rp: *RastPort, x: i32, y: i32, length: i32) void
```

**SINCE**

0.9. LVO -72.

**INPUTS**

- `rp` - the RastPort. Its pen, draw mode, line pattern and clip decide
  the result.
- `x` - its column.
- `y` - where the run starts, down.
- `length` - how many pixels. 0 or less draws nothing.

**RESULT**

Nothing. What the clip keeps out is not drawn, which is not an error.

**BEHAVIOR**

`DrawHLine` turned on its side: patterned like a line, the pattern
counting from the start of the run.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no. The work is unbounded, and it hands the rows it wrote on
  to the display at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`DrawHLine`, `DrawRect`

**EXAMPLES**

```zig
gb.DrawVLine(rp, 10, 20, 50);
```

## EndDraw

What was gathered since `BeginDraw` handed to the display, in one.

**SYNOPSIS**

```zig
fn EndDraw(gb: *GraphicsBase, rp: *RastPort) void
```

**SINCE**

1.0. LVO -276.

**INPUTS**

- `gb` - the library's base.
- `rp` - the RastPort the piece of work was drawn with.

**RESULT**

Nothing.

**BEHAVIOR**

What was written since the matching `BeginDraw` goes to the display as
one rectangle, from the first row written to the last and across every
column written - what lies between is sent as well, since a rectangle
is what a display is told (rtg's RefreshRect). Nothing was drawn,
nothing is sent.

With batches nested, this closes one of them; the rows go when the
last one closes. Without a `BeginDraw` to match, it does nothing.

**CONTEXT**

Waits: while another task holds the RastPort's lock (`RPTAG_Lock`).
Interrupts: only on a RastPort without one. Locks: the RastPort's,
taken here; no spinlock may be held. Process: no.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

The rows go to the buffer `BeginDraw` remembered, not to whatever the
RastPort's clip targets point at now: a window moved or resized in
between rebuilds those, and the rows belong to the buffer they were
written into.

**BUGS**

None known.

**SEE ALSO**

`BeginDraw`, `rtg.RefreshRect`

**EXAMPLES**

```zig
gb.BeginDraw(rp);
defer gb.EndDraw(rp);
```

## EraseRect

Paints part of a RastPort the way its empty parts are meant to look.

**SYNOPSIS**

```zig
fn EraseRect(gb: *GraphicsBase, rp: *RastPort, area: *const graphics.Rect) void
```

**SINCE**

0.17. LVO -260.

**INPUTS**

- `rp` - the RastPort to paint in.
- `area` - what to paint, in its coordinates, half-open as every
  rectangle here is.

**RESULT**

Nothing.

**BEHAVIOR**

What to paint with is what `RPTAG_BackFill` says:

- a **`*utility.Hook`**: called once with the RastPort as its object and
  a `BackFillMsg` carrying `area`. The hook draws through that same
  RastPort, so what it puts down is clipped exactly as anything else
  drawn through it - it need not know what it can be seen through, or
  whether it can be seen at all.
- **`BACKFILL_NONE`**: nothing is written.
- **0**, which is what a RastPort has until something says otherwise:
  the area is filled with the RastPort's own background pen.

The pen and the draw mode are put back as they were, and the fill is
plain whatever mode was set - a caller that left COMPLEMENT on does not
get it applied to the ground.

This library does not know what a window or a layer is. It knows that a
RastPort may carry a hook saying how its empty parts look, and it calls
it. Whatever manages windows is what sets that hook.

**CONTEXT**

- Waits: while another task holds the RastPort's lock (`RPTAG_Lock`),
  and if the hook does.
- Interrupts: no. It draws, and it may call a hook.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The hook is the caller's; this call neither keeps nor frees it.

**BUGS**

None known.

**SEE ALSO**

`RectFill`, `SetRPAttrs`

**EXAMPLES**

```zig
gb.EraseRect(rp, &.{ .min_x = 0, .min_y = 0, .max_x = 200, .max_y = 100 });
```

## FillArc

Fills a wedge of a circle with the RastPort's pen: a pie, or a ring where the arc gives an inner radius.

**SYNOPSIS**

```zig
fn FillArc(gb: *GraphicsBase, rp: *RastPort, arc: *const Arc) void
```

**SINCE**

0.21. LVO -324.

**INPUTS**

- `rp` - the RastPort. Its pen, its draw mode and its clip decide the
  result.
- `arc` - the centre, the outer radius, the inner radius for a ring,
  and the sweep in whole degrees. 0 degrees is to the right and the
  numbers increase the way they do on paper, up the screen.

**RESULT**

Nothing.

**BEHAVIOR**

Each row of the circle is walked, and the pixels of it that are within
the outer radius, outside the inner one and inside the sweep are
filled. Whether a pixel is in the sweep is two multiplications and a
comparison - the same test `DrawArc` uses - so an arc costs no
trigonometry per pixel.

The common shapes come out of the same walk: `inner` 0 and a sweep of
360 is a filled disc, `inner` 0 with a shorter sweep is a pie, and an
`inner` less than `radius` is a ring or a part of one. A sweep of no
degrees draws nothing, which is what a gauge at zero asks for.

A row is filled as runs rather than pixel by pixel wherever it can
be: a full circle's row is one run, a ring's is two, and only the rows
the sweep's edges cross are walked a pixel at a time.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

- The edge is hard, as every shape here is.
- `radius` 0 or less draws nothing. An `inner` at or past `radius`
  also draws nothing: a ring with no width.

**BUGS**

None known.

**SEE ALSO**

`DrawArc`, `DrawCircle`, `FillRoundRect`

**EXAMPLES**

```zig
// A gauge three quarters of the way round, as a ring 10 pixels wide.
gb.FillArc(rp, &.{ .cx = 100, .cy = 100, .radius = 40, .inner = 30,
    .from = 270, .to = 180 });

// A filled disc.
gb.FillArc(rp, &.{ .cx = 20, .cy = 20, .radius = 8 });
```

## FillRoundRect

Fills a rectangle whose corners are rounded, with the RastPort's pen.

**SYNOPSIS**

```zig
fn FillRoundRect(gb: *GraphicsBase, rp: *RastPort, area: *const Rect,
    radius: u32) void
```

**SINCE**

0.21. LVO -316.

**INPUTS**

- `rp` - the RastPort. Its pen, its draw mode and its clip decide the
  result, exactly as for `RectFill`.
- `area` - what to fill, half-open: the row `max_y` and the column
  `max_x` are not written. It may lie partly or wholly outside the
  surface.
- `radius` - how far the corners are rounded. 0 fills the rectangle
  itself.

**RESULT**

Nothing. A rectangle outside the clip draws nothing, which is an
answer and not an error.

**BEHAVIOR**

The middle of the shape is filled row by row, each row as wide as the
corners leave it: the full width between the corners, and less at the
top and bottom where a corner cuts in. Every row goes through the same
span fill the area calls use, so the clip, the pen's alpha and the
draw mode all behave as they do everywhere else.

A `radius` larger than half the shorter side is taken down to it. A
square filled that way is a disc and a long box is a stadium, which is
what asking for a radius that large means. A radius is also taken down
to 256, which on either of this machine's displays is already a corner
half the height of the screen.

What was written is handed on to the display before it returns, so
drawing is immediate: the rows written, across the shape's box.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no. The work is unbounded and it hands rows on to
  rtg.library at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated: the corner's shape is worked out into a table on
the stack. The surface is written and nothing else is touched.

**NOTES**

- The corners are hard-edged, as every shape here is. What makes them
  smooth is coverage on a shape's edge, which is a change inside the
  span fill rather than in this call.
- The fill and `DrawRoundRect`'s outline are worked out from one
  table, so an outline drawn round a fill of the same radius meets it
  exactly.

**BUGS**

None known.

**SEE ALSO**

`DrawRoundRect`, `RectFill`, `FillArc`

**EXAMPLES**

```zig
// The body of a button.
gb.FillRoundRect(rp, &.{ .min_x = 10, .min_y = 10, .max_x = 130, .max_y = 42 }, 8);
```

## FontExtent

What a font is.

**SYNOPSIS**

```zig
fn FontExtent(_: *GraphicsBase, font: *const TextFont, out: *graphics.FontExtent) void
```

**SINCE**

0.15. LVO -184.

**INPUTS**

- `font` - the font.
- `out` - where the answer goes: the nominal width and the height, the
  baseline, the styles it was **drawn** with, and where any
  character's ink can land relative to the point.

**RESULT**

Nothing; the answer is in `out`.

**BEHAVIOR**

The style is the part worth reading. On a font drawn extended,
asking for `FSF_EXTENDED` does nothing - `AskSoftStyle` says as much, and widening it twice is the sort of thing nobody notices until a
column of text fails to line up.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads the font and nothing else.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`AskSoftStyle`, `TextExtent`

**EXAMPLES**

```zig
var about: graphics.FontExtent = .{};
gb.FontExtent(font, &about);
```

## FontRows

How many rows a TextAttr asks for.

**SYNOPSIS**

```zig
fn FontRows(gb: *GraphicsBase, text_attr: *const graphics.TextAttr) u32
```

**SINCE**

0.19. LVO -304.

**INPUTS**

- `text_attr` - a request; its `y_size` and `FPF_POINTS` are read.

**RESULT**

`y_size` as it is, or with `FPF_POINTS` that many points in rows:
`points * dpi / 72`, to the nearest row, at least 1 for a size above 0.

**BEHAVIOR**

The DPI is the screen's, from the board's system tags
(`SYSTAG_ScreenDPI`), read once when the library starts; without one
it is 72 and a point is a row. So 10 points is 24 rows on a screen of
170 DPI and 23 on one of 165: the same size on the glass on either.
`OpenFont` and `WeighTAMatch` go through this, and diskfont.library
does too, so a size in points means one thing everywhere.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads its argument and the DPI.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`OpenFont`, `WeighTAMatch`

**EXAMPLES**

```zig
const rows = gb.FontRows(&.{ .name = "spleen.font", .y_size = 10, .flags = sdk.graphics.FPF_POINTS });
```

## FreeBitMap

Gives a bitmap back.

**SYNOPSIS**

```zig
fn FreeBitMap(gb: *GraphicsBase, bitmap: ?*Surface) void
```

**SINCE**

0.5. LVO -44.

**INPUTS**

- `bitmap` - what `AllocBitMapTagList` returned, or null, which does
  nothing. A surface this library did not allocate must not be passed:
  it frees the block the header is the front of.

**RESULT**

Nothing. It cannot fail.

**BEHAVIOR**

The header and its pixels were one allocation, so one `FreeVec` gives
both back.

**CONTEXT**

- Waits: no.
- Interrupts: no; it frees memory.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The header and its pixels, which were one allocation.

**BUGS**

None known.

**SEE ALSO**

`AllocBitMapTagList`

**EXAMPLES**

```zig
gb.FreeBitMap(buffer);
```

## FreeRastPort

Gives a RastPort back.

**SYNOPSIS**

```zig
fn FreeRastPort(gb: *GraphicsBase, rp: ?*RastPort) void
```

**SINCE**

0.2. LVO -24.

**INPUTS**

- `rp` - the RastPort, or null, which does nothing. Passing one twice
  is the caller's bug and is not caught.

**RESULT**

Nothing. It cannot fail.

**BEHAVIOR**

The buffer it drew into is not touched. A board's buffer belongs to
rtg.library and is given back with `FreeBitMap`; plain memory belongs
to whoever lent it. What is drawn stays drawn - nothing is cleared and
nothing is refreshed.

**CONTEXT**

- Waits: no.
- Interrupts: no; it frees memory.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The RastPort's own memory, and nothing else.

**NOTES**

- It does not wait for a board's engine: every drawing call is done
  when it returns, so none is in flight once the caller has stopped
  drawing.

**BUGS**

None known.

**SEE ALSO**

`CreateRastPortTagList`, `rtg.FreeBitMap`

**EXAMPLES**

```zig
const rp = gb.CreateRastPortTagList(null) orelse return;
defer gb.FreeRastPort(rp);
```

## GetRPAttrs

Reads a RastPort.

**SYNOPSIS**

```zig
fn GetRPAttrs(gb: *GraphicsBase, rp: *RastPort, tags: ?[*]const TagItem) void
```

**SINCE**

0.4, `RPTAG_TextDirection` since 0.42, `RPTAG_LetterSpacing`
and `RPTAG_WordSpacing` since 0.58, `RPTAG_TextOrientation` since
0.65, `RPTAG_FractionalText` and `RPTAG_TextFraction` since 0.67,
`RPTAG_TextContext` and `RPTAG_InkOverflow` since 0.68. LVO -36.

**INPUTS**

- `rp` - the RastPort to read.
- `tag_list` - what to read. **Each `ti_Data` is a pointer to where that
  value goes**, not the value:
  - `RPTAG_APen`, `RPTAG_BPen`, `RPTAG_DrMd`, `RPTAG_Format`,
    `RPTAG_TextDirection`, `RPTAG_TextOrientation` - `*u32`
  - `RPTAG_FractionalText` - `*u32`, 1 where it is set, else 0
  - `RPTAG_TextFraction` - `*i32`, 0 to 63
  - `RPTAG_TextContext` - `*TextContext`, all null and 0 for none
  - `RPTAG_InkOverflow` - `*u32`, 1 where it is set, else 0
  - `RPTAG_LetterSpacing`, `RPTAG_WordSpacing` - `*i32`, 64ths of a
    pixel
  - `RPTAG_ClipRect`, `RPTAG_Bounds` - `*Rect`
  - `RPTAG_Surface`, `RPTAG_BitMap` - `*usize`, and `BitMap` is 0 for a
    surface that is plain memory

**RESULT**

Nothing. What was asked for has been written where the tags pointed. A
tag this library does not know, or one whose `ti_Data` is null, is
passed over and nothing is written for it.

**BEHAVIOR**

`RPTAG_Bounds` is the whole of the surface, 0,0 to its width and height,
and is the way to find out how big a display is - there is nothing else
that says. It is also what to fill to cover everything.

The surface's own properties - the bounds and the format - can be read
and not set, because they are the buffer's rather than the RastPort's.

**CONTEXT**

- Waits: no.
- Interrupts: no; it calls utility.library to walk the list.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated and nothing is kept. The pointers are the
caller's and are written to during the call only.

**NOTES**

- The clip that comes back is the one in force, already clamped to the
  surface - not what was asked for when it was set.

**BUGS**

None known.

**SEE ALSO**

`SetRPAttrs`, `RectFill`

**EXAMPLES**

```zig
// Clear the whole display, whatever size it turns out to be.
var bounds: sdk.graphics.Rect = .{};
const ask = [_]TagItem{
    .{ .tag = sdk.graphics.RPTAG_Bounds, .data = @intFromPtr(&bounds) },
    .{},
};
gb.GetRPAttrs(rp, &ask);
gb.RectFill(rp, &bounds);
```

## GraphicsErrorText

What a GERR_ code means, in words.

**SYNOPSIS**

```zig
fn GraphicsErrorText(_: *GraphicsBase, code: i32) [*:0]const u8
```

**SINCE**

0.7. LVO -196.

**INPUTS**

- `code` - a `GERR_` code, as `RPTAG_LastError`, `RPTAG_ErrorPtr` or
  `BMTAG_ErrorPtr` gave it.

**RESULT**

A NUL-terminated string in the ROM, never null. A code this library
does not know is "unknown error" rather than nothing, so a caller can
print the answer without checking it first.

**BEHAVIOR**

The text is the library's rather than the caller's, because the codes
grow with the library: a program built against an older SDK still
prints something true about a code that arrived after it.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It is a lookup in the ROM and touches nothing.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The string is the ROM's and lasts for ever. It is not to be freed.

**BUGS**

None known.

**SEE ALSO**

`GetRPAttrs`, `CreateRastPortTagList`, `AllocBitMapTagList`

**EXAMPLES**

```zig
// Why a RastPort could not be had.
var why: i32 = 0;
const tags = [_]TagItem{
    .{ .tag = sdk.graphics.RPTAG_ErrorPtr, .data = @intFromPtr(&why) },
    .{},
};
const rp = gb.CreateRastPortTagList(&tags) orelse {
    Printf(dl, "no RastPort: %s\n", .{gb.GraphicsErrorText(why)});
    return;
};

// And why a drawing call did nothing.
gb.BltRastPort(src, rp, &area, 0, 0);
var err: i32 = 0;
const ask = [_]TagItem{
    .{ .tag = sdk.graphics.RPTAG_LastError, .data = @intFromPtr(&err) },
    .{},
};
gb.GetRPAttrs(rp, &ask);
```

## InitArea

Room to collect a filled shape in.

**SYNOPSIS**

```zig
fn InitArea(gb: *GraphicsBase, rp: *RastPort, max_points: u32) bool
```

**SINCE**

0.10. LVO -96.

**INPUTS**

- `rp` - the RastPort the shapes will be filled on.
- `max_points` - as many corners as will be needed. A curve becomes
  corners too, about one for each degree of a small one and fewer as it
  grows, so an ellipse wants up to 360. 0 gives the room back.

**RESULT**

False with `GERR_NO_MEMORY` if the room could not be had.

**BEHAVIOR**

Room already there is given back first, with anything collected in it,
so the call can be made again to grow the room.

**CONTEXT**

- Waits: no.
- Interrupts: no. It allocates.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The room is the library's and goes with the RastPort: `FreeRastPort`
gives it back, so a shape collected and never ended leaves nothing
behind. The RastPort is opaque, so there is nowhere for a caller to keep
it.

**BUGS**

None known.

**SEE ALSO**

`AreaMove`, `AreaEnd`

**EXAMPLES**

```zig
if (!gb.InitArea(rp, 360)) return error.NoMemory;
```

## LockFonts

Holds the font list still, for a walk with NextFont.

**SYNOPSIS**

```zig
fn LockFonts(gb: *GraphicsBase) void
```

**SINCE**

0.19. LVO -288.

**INPUTS**

None.

**RESULT**

Nothing. The list cannot change until `UnlockFonts`.

**BEHAVIOR**

The lock is shared: any number of tasks may walk the list at once,
and a task that adds, removes, opens or closes a font waits until the
last of them lets go. That includes the task holding it, so between
`LockFonts` and `UnlockFonts` the only font call is `NextFont`.

**CONTEXT**

- Waits: yes, while a task changes the list.
- Interrupts: no.
- Locks: no spinlock may be held: it may wait.
- Process: a Task will do.

**OWNERSHIP**

The lock is the caller's until `UnlockFonts`.

**BUGS**

None known.

**SEE ALSO**

`NextFont`, `UnlockFonts`

**EXAMPLES**

```zig
gb.LockFonts();
var font = gb.NextFont(null);
while (font) |f| : (font = gb.NextFont(f)) count += 1;
gb.UnlockFonts();
```

## Move

Puts the current point somewhere, drawing nothing.

**SYNOPSIS**

```zig
fn Move(_: *GraphicsBase, rp: *RastPort, x: i32, y: i32) void
```

**SINCE**

0.6, the point's fraction set to 0 since 0.67. LVO -52.

**INPUTS**

- `rp` - the RastPort.
- `x` - where the next `Draw` starts, across. It may be outside the
  surface: the clipping sorts that out.
- `y` - where it starts, down.

**RESULT**

Nothing, and nothing is drawn.

**BEHAVIOR**

The current point is where the next `Draw` starts. Nothing is clipped
or handed on, and `last_error` is left alone: a call that cannot fail
saying so would clear what the call before it found. The 64ths of a
pixel a text's point stands past it (`RPTAG_TextFraction`, since
0.67) are set to 0: the point is the cursor, on its whole pixel.

**CONTEXT**

- Waits: no.
- Interrupts: no. It changes the caller's RastPort, which an interrupt
  does not share.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

- `RPTAG_Cursor` does the same thing and reads it back.

**BUGS**

None known.

**SEE ALSO**

`Draw`, `GetRPAttrs`

**EXAMPLES**

```zig
gb.Move(rp, 10, 10);
gb.Draw(rp, 100, 60);
```

## NewRegion

An empty region.

**SYNOPSIS**

```zig
fn NewRegion(gb: *GraphicsBase) ?*Region
```

**SINCE**

0.8. LVO -200.

**INPUTS**

None.

**RESULT**

A region with nothing in it, or null if there was no memory. An empty
region contains no point and meets no rectangle, so it is a safe thing
to hold before anything has been put in it.

**BEHAVIOR**

The region is the library's own structure behind an opaque pointer: a
list of rectangles that never overlap, and their bounds. Nothing is in it
until something is added.

**CONTEXT**

- Waits: no.
- Interrupts: no. It allocates.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The caller's until `DisposeRegion`, which also frees every rectangle
that was put in it.

**BUGS**

None known.

**SEE ALSO**

`DisposeRegion`, `OrRectRegion`

**EXAMPLES**

```zig
const region = gb.NewRegion() orelse return error.NoMemory;
defer gb.DisposeRegion(region);
```

## NextFont

The fonts on the list, one after another.

**SYNOPSIS**

```zig
fn NextFont(gb: *GraphicsBase, previous: ?*TextFont) ?*TextFont
```

**SINCE**

0.19. LVO -292.

**INPUTS**

- `previous` - the font `NextFont` answered last, or null to start.

**RESULT**

The next font on the list, or null after the last.

**BEHAVIOR**

A font answered is not opened: it is there to be read - its name,
its image's measures, its flags - while `LockFonts` holds the list,
and to be opened by what it says with `OpenFont` after.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do; it must hold `LockFonts`.

**OWNERSHIP**

Nothing changes hands; the font is the list's.

**BUGS**

None known.

**SEE ALSO**

`LockFonts`, `UnlockFonts`, `OpenFont`

**EXAMPLES**

```zig
gb.LockFonts();
defer gb.UnlockFonts();
var font = gb.NextFont(null);
while (font) |f| : (font = gb.NextFont(f)) show(f.node.name.?, f.image.height);
```

## OffsetRegion

Moves a whole region.

**SYNOPSIS**

```zig
fn OffsetRegion(_: *GraphicsBase, region: *Region, dx: i32, dy: i32) void
```

**SINCE**

0.8. LVO -216.

**INPUTS**

- `region` - the region.
- `dx` - how far across.
- `dy` - how far down.

**RESULT**

Nothing. It cannot fail.

**BEHAVIOR**

Every rectangle moves, since they are kept in absolute coordinates.
Keeping them relative to the region's bounds would make this free and
cost an addition in each of the other twelve calls; the region is
opaque, so that trade can be made again later without anything noticing.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken; keeping others off the region is the caller's.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`NewRegion`, `DisposeRegion`, `RegionRectangles`

**EXAMPLES**

```zig
gb.OffsetRegion(region, -layer_x, -layer_y);
```

## OpenFont

The nearest font of a name to what is asked for.

**SYNOPSIS**

```zig
fn OpenFont(gb: *GraphicsBase, text_attr: *const graphics.TextAttr) ?*TextFont
```

**SINCE**

0.11, a font's tags weighed since 0.59. LVO -124.

**INPUTS**

- `text_attr` - the name, the height - in rows, or in points with
  `FPF_POINTS` - the styles, the flags and the tags asked for. This
  ROM has `POSPAZNAME` at 8 and 16 rows.

**RESULT**

The font, opened, or null if no font on the list has the name, the
height asked for is 0, or every font of the name weighs 0 against the
request (`FPF_DESIGNED` asked for and all of them scaled).

**BEHAVIOR**

Every font of the name is weighed with `WeighTAMatch`, its own `tags`
with it, and the heaviest is opened; a perfect match ends the search,
and of two alike the first on the list is taken. So a height that is
not there gets the nearest that is - a smaller one before a larger
one the same distance off, since text short of its box reads better
than text spilling out of it - a style asked for is found drawn if a
font of that style exists, or left for the soft styles to make, and
a font described by tags - a face of a family at an em - is found by
the same tags, while a request without them takes a font without
them first.

A font is not made here: asking for 12 rows of pospaz answers pospaz
8. diskfont.library, asked the same, can load or scale one.

Pospaz 16 has the same columns as Pospaz 8, each row drawn twice: text
laid out in one lines up in the other, only twice as tall.

**CONTEXT**

- Waits: yes, while another task holds the font list.
- Interrupts: no.
- Locks: no spinlock may be held: it waits for the font list's semaphore.
- Process: a Task will do.

**OWNERSHIP**

The font is open until `CloseFont`. A font in the ROM lasts for ever
and `CloseFont` only counts; closing it is still right, since the font
found may be one that is not in the ROM.

**BUGS**

None known.

**SEE ALSO**

`CloseFont`, `WeighTAMatch`, `AskFont`, `Text`, `RPTAG_Font`

**EXAMPLES**

```zig
const want = sdk.graphics.TextAttr{ .name = sdk.graphics.POSPAZNAME, .y_size = 8 };
const font = gb.OpenFont(&want) orelse return;
defer gb.CloseFont(font);
const use = [_]TagItem{ .{ .tag = sdk.graphics.RPTAG_Font, .data = @intFromPtr(font) }, .{} };
gb.SetRPAttrs(rp, &use);
```

## OrRectRegion

Adds a rectangle to a region.

**SYNOPSIS**

```zig
fn OrRectRegion(gb: *GraphicsBase, region: *Region, rect: *const Rect) bool
```

**SINCE**

0.8. LVO -220.

**INPUTS**

- `region` - the region to change.
- `rect` - the rectangle to add. An empty one adds nothing.

**RESULT**

False if a rectangle could not be allocated, and the region is then as
it was - the new shape is built beside the old one and only swapped in
when all of it succeeded, so a region is never left half changed.

**BEHAVIOR**

The rectangle is cut out of everything already there before it is
added, so nothing in a region ever overlaps and no tidying pass is
needed. Then it is joined with every rectangle it lines up with - one
sharing a whole edge with it - so a region built up a piece at a time,
strips side by side, stays as few rectangles as its shape needs rather
than one per piece.

**CONTEXT**

- Waits: no.
- Interrupts: no. Rectangles come from the region pool.
- Locks: none taken; keeping others off the region is the caller's.
- Process: a Task will do.

**OWNERSHIP**

The region keeps its rectangles in the region pool; `DisposeRegion`
gives them back.

**BUGS**

None known.

**SEE ALSO**

`OrRegionRegion`, `ClearRectRegion`

**EXAMPLES**

```zig
const box = graphics.Rect{ .min_x = 0, .min_y = 0, .max_x = 100, .max_y = 50 };
if (!gb.OrRectRegion(region, &box)) return error.NoMemory;
```

## OrRegionRegion

Adds everything in `source` to `dest`.

**SYNOPSIS**

```zig
fn OrRegionRegion(gb: *GraphicsBase, source: *const Region, dest: *Region) bool
```

**SINCE**

0.8. LVO -236.

**INPUTS**

- `source` - the region to add. Read and not changed.
- `dest` - the region that grows.

**RESULT**

False without memory for the rectangles; `dest` may then hold part of
`source`.

**BEHAVIOR**

Each rectangle of `source` is added as `OrRectRegion` would add it.

**CONTEXT**

- Waits: no.
- Interrupts: no. Rectangles come from the region pool.
- Locks: none taken; keeping others off the region is the caller's.
- Process: a Task will do.

**OWNERSHIP**

`dest` keeps its rectangles in the region pool; `source` is untouched.

**BUGS**

None known.

**SEE ALSO**

`OrRectRegion`, `AndRegionRegion`

**EXAMPLES**

```zig
_ = gb.OrRegionRegion(damage, total);
```

## PointInRegion

Whether a point is inside a region.

**SYNOPSIS**

```zig
fn PointInRegion(_: *GraphicsBase, region: *const Region, x: i32, y: i32) bool
```

**SINCE**

0.8. LVO -212.

**INPUTS**

- `region` - the region.
- `x` - the point's column.
- `y` - its row.

**RESULT**

True if the point is in any of the region's rectangles. The region's
own bounds are checked first, so a point nowhere near it costs two
comparisons rather than a walk.

**BEHAVIOR**

A rectangle holds its minimum edges and not its maximum ones, as every
rectangle here does.

**CONTEXT**

- Waits: no.
- Interrupts: safe in itself: it only reads the region.
- Locks: none taken; keeping others off the region is the caller's.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`NewRegion`, `DisposeRegion`, `RegionRectangles`

**EXAMPLES**

```zig
if (gb.PointInRegion(region, mouse_x, mouse_y)) hit();
```

## ReadPixel

The colour of one pixel.

**SYNOPSIS**

```zig
fn ReadPixel(_: *GraphicsBase, rp: *RastPort, x: i32, y: i32, out: *graphics.Pen) bool
```

**SINCE**

0.9. LVO -64.

**INPUTS**

- `rp` - the RastPort.
- `x` - the pixel's column.
- `y` - its row.
- `out` - where the colour goes, as 0xAARRGGBB. Untouched on false.

**RESULT**

False if the point is outside the surface. **The clip is not
consulted**: a clip says what may be written, and reading a pixel it
would have kept out of is a fair question - a program restoring what it
covered needs exactly that.

**BEHAVIOR**

The surface's format is undone to give a colour back, so a format with
fewer bits a channel answers with the colour it can hold rather than
the one that was written. A pixel read out and written back is
unchanged.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no. It reads the caller's RastPort, which an interrupt does
  not share.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`WritePixel`, `BltRastPort`

**EXAMPLES**

```zig
var colour: graphics.Pen = 0;
if (gb.ReadPixel(rp, 10, 10, &colour)) keep(colour);
```

## RectFill

Fills a rectangle with the RastPort's pen.

**SYNOPSIS**

```zig
fn RectFill(gb: *GraphicsBase, rp: *RastPort, area: *const Rect) void
```

**SINCE**

0.3. LVO -28.

**INPUTS**

- `rp` - the RastPort. Its pen, its draw mode and its clip are what
  decide the result.
- `area` - what to fill, in the surface's coordinates, half-open: the
  row `max_y` and the column `max_x` are not written. It may lie partly
  or wholly outside the surface.

**RESULT**

Nothing. There is no way for it to fail: a rectangle outside the clip
draws nothing, which is an answer and not an error, and a pen that
could not be packed was refused when the RastPort was made.

**BEHAVIOR**

The rectangle is clipped to the RastPort's clip, which is itself inside
the surface, and what is left is filled. The pen's alpha decides how:

- **Opaque** (`AA` = `0xFF`) and the surface is a board's buffer: the
  board's engine is asked to do it. An engine it has not got, or one
  that will not take this format, answers RTGERR_NOT_SUPPORTED and it
  falls to software - which is what both of this machine's displays do
  today.
- **Anything less**, or plain memory: composed here, a pixel at a time,
  reading what is under it. A board's engine takes one colour word and
  has nowhere to put a coverage, so this cannot be given to it.

`DRMD_JAM1` alone writes the pen whatever its alpha, so a pen that is not
opaque is only composed under `.src_over`.

What was written is handed on to the display before it returns, so
drawing is immediate. Only the rectangle touched goes: a small fill
costs a small refresh. A surface in plain memory has nobody to hand it
to.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no. The work is unbounded - a full-screen fill is a
  million pixels - and it hands rows on to rtg.library at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The surface is written and nothing else is
touched.

**NOTES**

- The rectangle is half-open, as every rectangle here is: `max_x` is
  one past the last pixel. Filling 0,0 to 8,4 writes 32 pixels.
- Every drawing call takes the same path through the clip, which today
  hands back one rectangle and will hand back a region's several. A
  caller never sees the difference.

**BUGS**

None known.

**SEE ALSO**

`CreateRastPortTagList`, `rtg.FillRect`, `rtg.RefreshRect`

**EXAMPLES**

```zig
// A red box on the display.
const tags = [_]TagItem{
    .{ .tag = sdk.graphics.RPTAG_APen, .data = sdk.graphics.penRGB(255, 0, 0) },
    .{},
};
const rp = gb.CreateRastPortTagList(&tags) orelse return;
defer gb.FreeRastPort(rp);
gb.RectFill(rp, &.{ .min_x = 10, .min_y = 10, .max_x = 110, .max_y = 60 });

// Half-covering green over it, which is composed rather than written.
const shade = [_]TagItem{
    .{ .tag = sdk.graphics.RPTAG_APen, .data = sdk.graphics.penARGB(128, 0, 255, 0) },
    .{ .tag = sdk.graphics.RPTAG_DrMd, .data = sdk.graphics.DRMD_BLEND },
    .{},
};
const over = gb.CreateRastPortTagList(&shade) orelse return;
defer gb.FreeRastPort(over);
gb.RectFill(over, &.{ .min_x = 60, .min_y = 10, .max_x = 160, .max_y = 60 });
```

## RegionRectangles

Reads out the rectangles a region is made of.

**SYNOPSIS**

```zig
fn RegionRectangles(_: *GraphicsBase, region: *const Region, into: ?[*]Rect, max: u32) u32
```

**SINCE**

0.8. LVO -252.

**INPUTS**

- `region` - the region.
- `into` - where to write them, or null to only count.
- `max` - how many `into` has room for.

**RESULT**

How many rectangles the region has, whatever `max` was. Up to `max` of
them are written. 0 means the region is empty.

**BEHAVIOR**

They do not overlap - that is the invariant a region keeps - and they
are in order of `min_y`, then `min_x`. The order matters to a caller
moving pixels over the surface they are already on, which has to work
through them in the order they lie in to read before it writes.

**CONTEXT**

- Waits: no.
- Interrupts: safe in itself: it only reads the region.
- Locks: none taken; keeping others off the region is the caller's.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The rectangles are copied into the caller's room.

**NOTES**

This is how anything outside this library sees the shape of a region,
which is otherwise opaque. Asking with `into` null and `max` 0 is how
to find out how much room is needed.

**BUGS**

None known.

**SEE ALSO**

`NewRegion`, `PointInRegion`

**EXAMPLES**

```zig
const n = gb.RegionRectangles(region, null, 0);
// ... room for n ...
_ = gb.RegionRectangles(region, buffer.ptr, n);
```

## RemFont

Takes a font off the list.

**SYNOPSIS**

```zig
fn RemFont(gb: *GraphicsBase, font: *TextFont) bool
```

**SINCE**

0.15. LVO -180.

**INPUTS**

- `font` - a font on the list.

**RESULT**

False while anything still has it open. Taking it off then would leave
a RastPort drawing out of memory that is about to go, so it is refused
rather than trusted. True once it is off the list - also when it was
not on it - so true means nobody holds it and nobody can open it: the
one test a builder needs before freeing it.

**BEHAVIOR**

The font leaves the list, so `OpenFont` no longer finds it; a font
still open is refused. The count and the list are read and changed
under the font list's lock, so no `OpenFont` can open it between the
test and the removal.

The glyphs the font's `render` hook made are freed as it leaves the
list (since 0.41). A font another one falls back to is drawn from
without being open, so its builder takes it off only once every font
that names it is off.

**CONTEXT**

- Waits: yes, while another task holds the font list.
- Interrupts: no.
- Locks: no spinlock may be held: it waits for the font list's semaphore.
- Process: a Task will do.

**OWNERSHIP**

The font is the caller's again, to free. The glyphs kept for it were
the library's and are gone.

**BUGS**

None known.

**SEE ALSO**

`AddFont`, `CloseFont`

**EXAMPLES**

```zig
if (gb.RemFont(loaded)) freeFont(loaded);
```

## ScalePixelArray

Puts a rectangle of one's own pixels down at another size.

**SYNOPSIS**

```zig
fn ScalePixelArray(gb: *GraphicsBase, rp: *RastPort, pixels: [*]const u8, pitch: u32, format: u32, src_area: *const Rect, dest_area: *const Rect) void
```

**SINCE**

0.20. LVO -312.

**INPUTS**

- `rp` - the RastPort. Its clip decides where the pixels land.
- `pixels` - the picture: rows of `pitch` bytes, each pixel in
  `format`.
- `pitch` - bytes from one row of it to the next.
- `format` - a `rtg.bitmaps.PixelFormat` with colours.
- `src_area` - the part of the picture to take, half-open, measured
  in the picture's own pixels.
- `dest_area` - where it lands and how big, half-open.

**RESULT**

Nothing. `RPTAG_LastError` says `GERR_BAD_FORMAT` for a format with
no colours in it on either side, and nothing was written; an empty
`src_area` or `dest_area` writes nothing and is not an error.

**BEHAVIOR**

Every pixel of the destination is the nearest pixel of the source: no
two are mixed, so a picture made larger has square pixels and one
made smaller drops rows and columns whole. That is what a picture
wants - a screenshot or a drawing scaled this way stays sharp and
stays itself - and it is what makes the work one pass with no memory
of its own. A RastPort that wants it smooth (`RPTAG_Smooth`) gets a
photograph's look instead: made larger, each pixel mixed from the four
of the source round its place; made smaller, each the mean of all the
source it covers, every pixel of it by how much of it is covered - so
nothing is left out, and a cover shrunk to a thumbnail keeps its fine
lines as their share of the colour. Each way is taken by itself: a
picture made narrower and taller is averaged across and mixed down.

Coverage is honoured where the format carries it, exactly as
`BlendPixelArray` does, so a picture with soft edges scales without
losing them.

A smooth scale of a `bgra32` or `rgba32` picture on to a surface of
either format is drawn by every core at once, on the machines whose
displays read their picture out of RAM.

The clip cuts the destination, and each piece of it still takes the
pixels that belong at that place, so a picture drawn in pieces is the
same picture as one drawn in a single call.

A smooth scale whose destination is one whole piece of a board's
buffer goes to the board's engine (`rtg.ScalePixels`) where it takes
the job - for an engine that scales in fixed steps, a size those steps
reach exactly; everything else is done here.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no. The work is unbounded, and it hands the rows it
  wrote on to the display at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The picture stays the caller's.

**NOTES**

`BitMapScale` does the same for a surface that is already in memory
as a bitmap; this is for pixels a program holds itself - a decoded
picture, a frame that came over the network.

**BUGS**

None known.

**SEE ALSO**

`WritePixelArray`, `BlendPixelArray`, `BitMapScale`

**EXAMPLES**

```zig
// A 640 by 400 picture into whatever room the gadget has.
gb.ScalePixelArray(rp, picture.ptr, 640 * 3, @intFromEnum(PixelFormat.rgb24),
    &.{ .min_x = 0, .min_y = 0, .max_x = 640, .max_y = 400 }, &box);
```

## ScaleYUVPixelArray

Puts a YUV picture down as colours at another size.

**SYNOPSIS**

```zig
fn ScaleYUVPixelArray(gb: *GraphicsBase, rp: *RastPort, picture: *const RtgYuv, src_area: *const Rect, dest_area: *const Rect) void
```

**SINCE**

0.36. LVO -348.

**INPUTS**

- `rp` - the RastPort. Its clip decides where the pixels land.
- `picture` - the picture, as for `WriteYUVPixelArray`.
- `src_area` - the part of the picture to take, half-open, measured
  in its luma pixels.
- `dest_area` - where it lands and how big, half-open.

**RESULT**

Nothing. `RPTAG_LastError` says `GERR_BAD_FORMAT` as for
`WriteYUVPixelArray`, and nothing was written; an empty `src_area` or
`dest_area` writes nothing and is not an error.

**BEHAVIOR**

As `ScalePixelArray` scales a picture, with the colours worked out as
`WriteYUVPixelArray` works them out. Every pixel of the destination is
the nearest pixel of the source, taken from the edges: pixel `k` of
`dest_area` is pixel `k * source / destination` of `src_area`, each
way. A RastPort that wants it smooth (`RPTAG_Smooth`) has each plane
sampled first - made larger, mixed from the nearest pixels by how near
each is; made smaller, the mean of all it covers - and the colour
worked out from what that gives. Each way is taken by itself.

The clip cuts the destination, and each piece of it still takes the
pixels that belong at that place, so a picture drawn in pieces is the
same picture as one drawn in a single call.

A piece of many pixels is cut into bands of rows, one for each core
(`ShareWork`). The nearest pixel costs about what
`WriteYUVPixelArray` costs a pixel; smooth costs several times that,
most where the picture is made much smaller.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one, and for the cores that share the
  work.
- Interrupts: no. The work is unbounded, and it hands the rows it wrote
  on to the display at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The picture stays the caller's, and is only read
until the call returns.

**NOTES**

What a video player calls for a frame in a window of any size. No
board's engine scales YUV, so this is done here every time.

**BUGS**

None known.

**SEE ALSO**

`WriteYUVPixelArray`, `ScalePixelArray`

**EXAMPLES**

```zig
// A decoded frame into whatever room the window has.
gb.ScaleYUVPixelArray(rp, &picture, &.{ .min_x = 0, .min_y = 0,
    .max_x = @intCast(frame.width), .max_y = @intCast(frame.height) }, &box);
```

## ScrollRaster

Moves a rectangle of a RastPort within the RastPort itself.

**SYNOPSIS**

```zig
fn ScrollRaster(gb: *GraphicsBase, rp: *RastPort, dx: i32, dy: i32, area: *const Rect) bool
```

**SINCE**

0.16. LVO -256.

**INPUTS**

- `rp` - what is scrolled, and what the pixels are read through.
- `dx`, `dy` - how far the contents move left and up. A terminal that
  scrolls its text up by one row asks for a `dy` of one row's pixels.
- `area` - what moves, in the RastPort's coordinates, half-open. It is
  cut to the RastPort's clip first.

**RESULT**

True when all of it moved. False when part of what was to be read is
not kept anywhere - the part of a simple window another window covers -
and then **nothing** moved: half a scrolled window is worse than one
the caller draws again. False as well when the area is in more pieces
than this can move at once, which answers the same way and wants the
same thing of the caller.

**BEHAVIOR**

The pixels are read through the same clip they are written through, so
each part of them comes from wherever that part is kept - the display
where the RastPort is visible, a keeping surface where it is covered.
A blit would instead read the surface at those coordinates, which for a
window's RastPort is whatever is on the display there.

What the move vacates is left as it was: whoever scrolled is about to
draw there, and a fill would be drawn over.

What was written is handed on to the display before it returns, as
every drawing call does.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no. The work is unbounded and it hands rows on at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

- This is what makes a scrolling terminal cost one row of drawing
  rather than a windowful.

**BUGS**

None known.

**SEE ALSO**

`BltRastPort`, `RectFill`

**EXAMPLES**

```zig
// The text moves up by a row; the row it leaves is drawn by the caller.
if (!gb.ScrollRaster(rp, 0, cell_height, &text_area)) drawEverything();
```

## SetRPAttrs

Changes a RastPort.

**SYNOPSIS**

```zig
fn SetRPAttrs(gb: *GraphicsBase, rp: *RastPort, tags: ?[*]const TagItem) void
```

**SINCE**

0.4, `RPTAG_TextDirection` since 0.42 (drawing by it since
0.61), `RPTAG_LetterSpacing` and `RPTAG_WordSpacing` since 0.58,
`RPTAG_BitMap` and `RPTAG_Surface` since 0.62 (main's 0.58),
`RPTAG_TextOrientation` since 0.65, `RPTAG_FractionalText` and
`RPTAG_TextFraction` since 0.67, `RPTAG_TextContext` and
`RPTAG_InkOverflow` since 0.68.
LVO -32.

**INPUTS**

- `rp` - the RastPort to change.
- `tag_list` - what to change, or null for nothing:
  - `RPTAG_APen`, `RPTAG_BPen` (u32, 0xAARRGGBB)
  - `RPTAG_DrMd` (`DrawMode`)
  - `RPTAG_ClipRect` (`*const Rect`), clamped to the surface
  - `RPTAG_TextDirection` (`TEXTDIR_LEFT_TO_RIGHT` or
    `TEXTDIR_RIGHT_TO_LEFT`; any other value is passed over) - how
    the text drawn through the RastPort reads: since 0.61 a text
    read from right to left is shaped so and drawn from the point to
    the left (`Text`), and measured so.
  - `RPTAG_LetterSpacing`, `RPTAG_WordSpacing` (`i32`, 64ths of a
    pixel) - what the text calls put after each cluster, and after
    each word separator as well; since 0.68 no letter spacing after
    a cluster of a cursive script (`RPTAG_LetterSpacing`).
  - `RPTAG_TextOrientation` (a `TEXTORIENT_` value; any other is
    passed over) - whether the text drawn through the RastPort runs
    along a line or down a column, and how its glyphs stand there.
  - `RPTAG_FractionalText` (`bool`) - whether its text is set from
    advances in 64ths of a pixel, each glyph at the whole pixel its
    place rounds to.
  - `RPTAG_TextFraction` (`i32`, 0 to 63; any other is passed over) -
    the 64ths of a pixel the point stands past the cursor, for text
    set from advances in 64ths. `RPTAG_Cursor` sets it to 0, so a
    fraction for a new cursor comes after it in the list.
  - `RPTAG_TextContext` (`*const TextContext`, 0 for none) - the text
    before and after the one drawn, which it is shaped with; a copy
    is kept, the texts it points to are the caller's to keep. One
    whose text of some bytes has no address is taken as none.
  - `RPTAG_InkOverflow` (`bool`) - whether `Text` draws the ink of
    coverage and colour above and below the line's rows, and
    `TextExtent` and `TextFit` count it.
  - `RPTAG_BitMap` (`*RtgBitMap`), `RPTAG_Surface` (`*Surface`) - the
    buffer it draws into from then on: a board's, or plain memory.
    Null is passed over.

  These are the same tags that make a RastPort, so what can be set at
  birth can be changed afterwards and is spelled the same way.

**RESULT**

Nothing. A tag this library does not know is passed over: a tag list is
often shared between calls, and refusing one would make sharing it an
error.

**BEHAVIOR**

A pen is packed into the surface's format here, once, so that the
drawing path never converts a colour - which is the whole reason a pen
is set through a call rather than written into a field.

Another buffer (`RPTAG_BitMap`, `RPTAG_Surface`) is for a RastPort
that others hold and that has to follow what it draws on to a new
buffer - a window's, when its screen moves to another display. Its
pens are packed again in the new buffer's format, its clip is the
whole of the new buffer - an `RPTAG_ClipRect` after it in the same
list narrows that - and a batch open on its own buffer (`BeginDraw`)
goes along: what the batch gathered in the old buffer is handed on
now, and the new one is held until its `EndDraw`. A list of clip
targets stays as it is: it is whoever made it's to change. Where the
pens cannot be packed in the new buffer's format, nothing changes and
the RastPort's error is `GERR_BAD_FORMAT`. `RPTAG_Board` is passed
over: for a buffer of one's own, a RastPort of its own is cheap, and
it is what double buffering wants.

**CONTEXT**

- Waits: for the RastPort's lock (`RPTAG_Lock`), with `RPTAG_BitMap`
  or `RPTAG_Surface`; else no.
- Interrupts: no; it calls utility.library to walk the list.
- Locks: none needed; no spinlock may be held for another buffer.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. A `Rect` passed in is copied, so the caller's may
be on its stack.

**NOTES**

- A clip is clamped to the surface, so it can only ever narrow. Setting
  one bigger than the surface sets the surface.
- A pen that cannot be packed for this surface is not applied, rather
  than applied half way. It cannot happen through this call: a surface
  whose format has no pen mapping never got a RastPort.

**BUGS**

None known.

**SEE ALSO**

`GetRPAttrs`, `CreateRastPortTagList`, `RectFill`

**EXAMPLES**

```zig
// Draw two boxes in different colours with one RastPort.
gb.RectFill(rp, &first);
const change = [_]TagItem{
    .{ .tag = sdk.graphics.RPTAG_APen, .data = sdk.graphics.penRGB(0, 0, 255) },
    .{},
};
gb.SetRPAttrs(rp, &change);
gb.RectFill(rp, &second);
```

## SetSoftStyle

Sets the styles, keeping only what will make a difference.

**SYNOPSIS**

```zig
fn SetSoftStyle(_: *GraphicsBase, rp: *RastPort, style: u32, enable: u32) u32
```

**SINCE**

0.15. LVO -192.

**INPUTS**

- `rp` - the RastPort.
- `style` - what is wanted.
- `enable` - which of those the caller will allow, so a menu can offer
  bold and italic and refuse the rest without knowing the font.

**RESULT**

What the style became: `style & enable`, less anything the font already
has. `RPTAG_TextStyle` sets it without the masking, for a caller that
has already asked.

**BEHAVIOR**

The style is drawn, not stored in the font: bold, italic, underlined
and extended are applied as each character is drawn.

**CONTEXT**

- Waits: no.
- Interrupts: no. It changes the caller's RastPort, which an interrupt
  does not share.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`AskSoftStyle`, `Text`

**EXAMPLES**

```zig
_ = gb.SetSoftStyle(rp, graphics.FSF_BOLD, gb.AskSoftStyle(rp));
```

## SubRegionRegion

Takes everything in `source` out of `dest`.

**SYNOPSIS**

```zig
fn SubRegionRegion(gb: *GraphicsBase, source: *const Region, dest: *Region) bool
```

**SINCE**

0.8. LVO -244.

**INPUTS**

- `source` - what to take out. Read and not changed.
- `dest` - the region that loses it.

**RESULT**

False without memory for the rectangles; `dest` may then have lost
part of `source`.

**BEHAVIOR**

Each rectangle of `source` is taken out as `ClearRectRegion` would.

**CONTEXT**

- Waits: no.
- Interrupts: no. Rectangles come from the region pool.
- Locks: none taken; keeping others off the region is the caller's.
- Process: a Task will do.

**OWNERSHIP**

`dest` keeps its rectangles in the region pool; `source` is untouched.

**NOTES**

- This is what a window covered by another is left with.

**BUGS**

None known.

**SEE ALSO**

`ClearRectRegion`, `AndRegionRegion`

**EXAMPLES**

```zig
_ = gb.SubRegionRegion(in_front, visible);
```

## Text

Draws text at the current point.

**SYNOPSIS**

```zig
fn Text(gb: *GraphicsBase, rp: *RastPort, string: [*]const u8, count: u32) void
```

**SINCE**

0.11, UTF-8 since 0.38, fonts of 32-bit colour since 0.39,
fallback fonts since 0.40, glyphs made when wanted since 0.41, text
a font shapes since 0.42, letter and word spacing since 0.58, text
read from right to left since 0.61, text in a column since 0.65,
text set from advances in 64ths since 0.67. LVO -132.

**INPUTS**

- `rp` - the RastPort. Its font, pens, draw mode, style, clip, text
  direction and text orientation decide the result, and its current
  point is where the text starts: its left end, or its right end for
  a text read from right to left - in a column, its top on the
  column's middle line or its turned baseline, or its lower end for a
  text read up the column.
- `string` - the text, UTF-8; a byte that is no UTF-8 is drawn as the
  character it reads as (`utility.utf8.read`). A character the font
  has no glyph for - in its image or made by its hook - is drawn
  from the first of its fallback fonts that
  has one (`TextFont.fallback`); when none has, as its base letter -
  `Ā` as `A` - when it is a letter with marks and the font or one of
  its fallbacks has that letter, and otherwise as the font's default
  character.
- `count` - its length in bytes.

**RESULT**

Nothing. With no font set nothing is drawn and the error is
`GERR_NO_FONT`: being asked to draw and drawing nothing is a failure,
not an answer, and `OpenFont` does not put a font on a RastPort -
`RPTAG_Font` does. A text in a column that could not be laid out is
not drawn either, and the error is `GERR_NO_MEMORY`.

**BEHAVIOR**

**The point is the left of the baseline**, so
letters sit above it and a tail hangs below. Each character moves the
point by its own advance, and the point ends just past the last one,
so one `Text` follows another. A character's ink may reach back under
the one before it, where the font says so.

**A text read from right to left** (`RPTAG_TextDirection` set to
`TEXTDIR_RIGHT_TO_LEFT`, since 0.61) has the point at its right end:
its first character is drawn at the right, the next to the left of
it, and the point ends at the text's left end, so one `Text` follows
another leftwards. It is laid out as a font that shapes lays one out,
in any font: a font with a shape hook shapes it right to left
(`ShapeRequest.direction`) and mirrors what Unicode mirrors; in one
without, each character has its glyph, a bracket or another character
Unicode mirrors drawn as the one it mirrors to where the font has it
(unicode.library's `MirrorChar`) - `(` as `)`. The characters are not
put in order by their own directions: that is the caller's, which
hands each run of one direction over by itself (truetypeshaping's
`BidiLevels`). The underline runs under the whole text, and the
measuring calls count the same glyphs, from the right end.

**A text set from its advances in 64ths of a pixel**
(`RPTAG_FractionalText`, since 0.67) adds them up unrounded, with the
letter and word spacing, from where the point is: the cursor, and the
64ths past it `RPTAG_TextFraction` says. Each glyph is drawn on the
whole pixel its place rounds to, the half up, and the point ends
exactly at the text's end - the cursor on the whole pixel at or
before it, the fraction the rest -, so one `Text` goes on where the
other ended, as one text would. A font's advances are finer than a
pixel where its `shape` hook answers in 64ths (`SHAPEREQ_IN_64THS`);
any other glyph has its whole pixels.

**A text in a column** (`RPTAG_TextOrientation`, since 0.65) is the
line it would be turned a quarter - clockwise, read down, or for
`TEXTORIENT_SIDEWAYS_LEFT` counter-clockwise, read up -, and the
point moves along the column by what the line's would move across.
It is cut first into the stretches that stand upright and those
turned with the line, by the orientation: `TEXTORIENT_MIXED` by each
cluster's first character's vertical orientation (UAX #50:
ideographs, kana, Hangul and the like upright, Latin and the like
turned, and a character marked Tr - a bracket, the long vowel mark -
upright where the font that draws it has a form of it for a column,
else turned), `TEXTORIENT_UPRIGHT` all upright, the sideways ones all
turned. A turned stretch is shaped and drawn as across, each glyph
turned with the line; in a `TEXTORIENT_MIXED` or `TEXTORIENT_UPRIGHT`
column it stands with the middle of the line's ascent and descent on
the column's middle line - half a pixel right of it where the
difference is odd -, in a sideways one with its baseline on the
point, its ascent to the right (to the left read up). An upright
stretch is shaped by its font's hook down the column
(`TEXTDIR_TOP_TO_BOTTOM`), each glyph where the font sets it from the
middle line; in a font without a hook, or one whose hook does not
shape columns, each cluster stands in a cell as tall as its font,
the middle of its advance on the middle line. A fallback is chosen
for each cluster as across. Read from right to left
(`RPTAG_TextDirection`), a column is read up from the point, its
first cluster at the bottom. The styles are drawn in each glyph's own
frame - bold to its right, italic leaning its rows - so an upright
glyph is widened across the column, not along it; underlined is not
drawn in a column. What falls outside the line's rows turned - a
fallback's glyph taller than the line, or an upright one wider than
it - is cut. Every kind of font is drawn so, one bit a pixel
included, a pixel at a time.

The draw mode is the draw mode: `DRMD_JAM1` puts ink down and leaves
the paper alone, `DRMD_JAM2` lays the background pen behind the
letters, `DRMD_INVERSVID` swaps them, and `DRMD_COMPLEMENT` inverts
whatever is underneath. A console wants JAM2 and gets it for nothing,
because text goes through the same plot as every other primitive.

A font of coverage lays the pen over what is there by how much of each
pixel the letter covers, so its edges are smooth on any paper. A font
of palette entries lays each pixel's own colour, and draws the entry
it names as the pen's in the pen. A font of 32-bit colour lays each
pixel's colour by how much of the pixel it covers, and nothing of it
is the pen's: it looks the same whatever the pens are, and
`DRMD_INVERSVID` changes only the paper under it. All three lay the
paper first under `DRMD_JAM2`, and under `DRMD_COMPLEMENT` invert
where a pixel is half covered or more.

The styles are drawn rather than stored: **bold** is the glyph over
itself one pixel right (or as far as the font says), *italic* leans each row further right as it
goes up, and underlined is a run along the bottom of the whole string.
Bold and extended each widen a character by one.

**A glyph from a fallback font stands on the same line.** Its
baseline is put on the font's, and the rows of it above or below the
line's are cut, so a line is as tall as the RastPort's font whatever
it draws from. Where `RPTAG_InkOverflow` is set (since 0.68), the ink
a glyph of coverage or colour has above or below the line's rows - a
fallback's taller than the line, a mark its font puts under or over a
letter - is drawn there, as the ink of a letter that leans or kerns
is drawn past its advance, while the paper under `DRMD_JAM2` is the
line's rows alone; a glyph of one bit a pixel is cut to them even
so. A fallback's
glyph moves the point by its own advance, is drawn the way its own
font's pixels are (ink, coverage or colour) and gets the styles of
the line: the ones set and the ones the RastPort's font is drawn
with, less the ones the fallback is already drawn with. The
underline is the line's. Under `DRMD_JAM2` the paper of the glyphs
of one font is laid before their ink, so the part of a leaning or
kerned letter that reaches into a neighbour from another font is
covered by that one's paper.

**A font may hold more glyphs than its image.** A character the
image has no glyph for is asked of the font's hook (`TextFont.render`,
a font `AddFont` took) the first time it is drawn or measured, here,
on the caller's task; the glyph is kept with the font, and every text
after draws from what was kept. So the first text with a new
character takes the time its glyph takes to make. A glyph the hook
could not make this time - there was no memory - is drawn as a
character the font lacks, and asked for again by the next text.

**A font may shape its text.** A font with a shape hook
(`TextFont.shape`) is handed the text and answers the glyphs it is
drawn with, in the order drawn, each with its advance and where it
goes from the point: two letters closer than their advances put them
(a kerned pair), several characters as one glyph (a ligature), one
character as several, a mark put on its letter and moving the point
no further. What is drawn, and where the point ends, is that - not
the characters' glyphs side by side. `TextLength`, `TextExtent` and
`TextFit` count the same glyphs, and `TextOffsetToX` says where in
the text a character's place is.

The text is taken a cluster at a time - what a reader takes for one
character: a letter with its marks, consonants a virama joins and
their vowel sign, the two characters of a flag, pictographs a joiner
makes one (unicode.library's `ClusterEnd`) - and each cluster is drawn
whole by one font: the first of the RastPort's font and its
fallbacks that has every character of it, or else the first whose
hook has another form of it. Neighbouring clusters of one font are
shaped together, so nothing is kerned or joined across a change of
font. A cluster of several characters no font draws whole is drawn
by the RastPort's font where that one shapes, with the glyph of each
character it lacks, as Chrome draws it (since 0.70); any other
cluster no font draws whole is drawn a character at a time, as in a
font that does not shape. The bold and extended styles
widen each glyph that moves the point, and no other. Without memory
for the glyphs, or when the hook cannot shape this time, this one
text is drawn a glyph a character.

**Letter and word spacing** (`RPTAG_LetterSpacing`,
`RPTAG_WordSpacing`): what the RastPort puts after each cluster, and
after each word separator as well, in 64ths of a pixel, is added up
along the text, and each cluster moves the point on by the whole
pixels its share comes to - so half a pixel is a pixel after every
second letter, and the measuring calls count the same pixels. The
underline runs under the spacing too. A text with spacing is laid
out as a font that shapes lays one out, in any font: a glyph for each
character where the font has no hook. Without the memory to lay it
out, and for a text of more than a megabyte, the text is drawn
without its spacing, a glyph a character.

**A text laid out is kept.** A font on the list keeps the texts last
laid out in it, the ones used again the longest: a text drawn or
measured again is taken from there, and the hooks are not asked
again. So a window that measures and draws its labels at every step
of a sizing shapes each of them once. A text laid out while a hook
could not answer for lack of memory is not kept.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one, while another task makes a glyph of
  the same font, and for a moment while one takes a laid-out text
  from the font or keeps one with it.
- Interrupts: no. The work is unbounded, it may allocate, and it
  hands the rows it wrote on to the display at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing the caller has to free: the string is only read. A glyph
made for the text is the library's, kept with the font. The glyphs a
text is shaped into are allocated and freed within the call; a font
on the list keeps a copy of them for the next call with the same
text (since 0.55).

**NOTES**

- A font's hooks run on the caller's stack.
- A text of a font that shapes is drawn in one call where its
  letters are to stand as they do in the whole: a piece drawn by
  itself is shaped by itself.
- Without the memory to lay it out, and for a text of more than a
  megabyte, a text read from right to left is drawn as its
  characters come, from its left end.
- A text of more than a megabyte is not shaped - nor drawn at all in
  a column (`GERR_NO_MEMORY`).

**BUGS**

A mark its font puts above or below the line's rows is cut there,
as a fallback font's glyph is - but for a glyph of coverage or
colour under `RPTAG_InkOverflow`.

**SEE ALSO**

`TextLength`, `TextOffsetToX`, `OpenFont`, `AddFont`,
`RPTAG_TextStyle`

**EXAMPLES**

```zig
gb.Move(rp, 10, 30);
gb.Text(rp, "Hello", 5);
```

## TextExtent

How much room some text would take.

**SYNOPSIS**

```zig
fn TextExtent(_: *GraphicsBase, rp: *RastPort, string: [*]const u8, count: u32, out: *graphics.TextExtent) void
```

**SINCE**

0.14, UTF-8 since 0.38, fallback fonts since 0.40, glyphs made
when wanted since 0.41, text a font shapes since 0.42, letter and
word spacing since 0.58 (counted as `Text` puts it), text read from
right to left since 0.61, text in a column since 0.65, text set from
advances in 64ths since 0.67. LVO -168.

**INPUTS**

- `rp` - the RastPort. Its font, text style, text direction and text
  orientation decide the answer.
- `string` - the text, UTF-8, as `Text` takes it.
- `count` - its length in bytes.
- `out` - where the answer goes. All zeroes with no font set, and the
  error is then `GERR_NO_FONT`; all zeroes too for a text in a column
  that could not be laid out, and `GERR_NO_MEMORY`.

**RESULT**

Nothing; the answer is in `out`.

**BEHAVIOR**

`width` is how far `Text` would move the point - the same number
`TextLength` answers - and `extent` is where the ink lands **relative
to the current point**: above the line by the font's baseline and below
it by what is left, and across from the leftmost to past the rightmost
column the text touches: a character that kerns back starts it left of
the point, and bold or italic can carry it past `width`. So a caller
that wants to clear behind a line of text moves the extent to where
the text will go and fills that.

A character drawn from a fallback font is measured as that glyph
across, and not at all up and down: its rows outside the line are not
drawn, so the extent is as tall as the RastPort's font whatever the
text holds. Where `RPTAG_InkOverflow` is set (since 0.68), `Text`
draws the ink a glyph of coverage or colour has above or below the
line's rows - a fallback's taller than the line, a mark under or
over a letter -, and the extent's `min_y` and `max_y` take those rows
in; `height` stays the font's. A glyph the font's hook makes
(`TextFont.render`) is made here when this is the first call to want
it, as `Text` makes it.

A text its font shapes (`TextFont.shape`) is laid out as `Text` lays
it out and measured as those glyphs, each where the font put it: a
mark counts across where it stands on its letter.

A text read from right to left (`RPTAG_TextDirection`) is laid out
as `Text` draws it, and its point is its right end: the extent lies
left of the point, from `-width` on, and `width` is how far the
point moves to the left.

A text in a column (`RPTAG_TextOrientation`, since 0.65) is laid out
as `Text` sets it there. `width` is how far the point moves along
the column - what `TextLength` answers -, `height` the font's height,
which is how broad the column is, and `extent` the box `Text` draws
in, from the point in the RastPort's own directions: across, the
line's rows turned - from half the line left of the middle line to
half right for `TEXTORIENT_MIXED` and `TEXTORIENT_UPRIGHT`, the
ascent right of the point for `TEXTORIENT_SIDEWAYS` and left of it
for `TEXTORIENT_SIDEWAYS_LEFT` -; along, the advances and the ink,
below the point or, for a text read up the column, above it. A glyph
of a fallback taller than the line, or upright and wider than it, is
cut to that box as `Text` cuts it.

A text set from advances in 64ths (`RPTAG_FractionalText`, since
0.67) is measured as `Text` draws it from where its point stands:
`width` the whole pixels from the column its start rounds to to the
one its end rounds to, and `extent` from the cursor, past which the
point stands by its fraction (`RPTAG_TextFraction`).

Half-open like every rectangle here, so the height is `max_y - min_y`
and there is no `+ 1` anywhere.

**CONTEXT**

- Waits: only for a font that makes glyphs or shapes its text: while
  another task makes a glyph of the same font, and for a moment while
  one takes a laid-out text from the font or keeps one with it.
- Interrupts: no. It reads the caller's RastPort, which an interrupt does
  not share, and allocates for a font that shapes its text.
- Locks: none needed; no spinlock may be held with a font that makes
  glyphs or shapes its text.
- Process: a Task will do.

**OWNERSHIP**

Nothing the caller has to free. A glyph made for the measuring is
the library's, kept with the font. The glyphs a text is shaped into
are allocated and freed within the call; a font on the list keeps a
copy of them for the next call with the same text (since 0.55).

**BUGS**

None known.

**SEE ALSO**

`TextFit`, `TextLength`, `Text`

**EXAMPLES**

```zig
// Clear the ground a line of text is about to go on.
var room: sdk.graphics.TextExtent = .{};
gb.TextExtent(rp, msg.ptr, msg.len, &room);
gb.RectFill(rp, &.{
    .min_x = x + room.extent.min_x, .min_y = y + room.extent.min_y,
    .max_x = x + room.extent.max_x, .max_y = y + room.extent.max_y,
});
gb.Move(rp, x, y);
gb.Text(rp, msg.ptr, msg.len);
```

## TextFit

How much of a text fits in the room given.

**SYNOPSIS**

```zig
fn TextFit(gb: *GraphicsBase, rp: *RastPort, string: [*]const u8, count: u32, out: *graphics.TextExtent, constraining: ?*const graphics.TextExtent, direction: i32, width: i32, height: i32) u32
```

**SINCE**

0.14, UTF-8 since 0.38, fallback fonts since 0.40, glyphs made
when wanted since 0.41, text a font shapes since 0.42, letter and
word spacing since 0.58 (a piece's own, from its start, as `Text`
would put it), text read from right to left since 0.61, text in a
column since 0.65, text set from advances in 64ths since 0.67.
LVO -172.

**INPUTS**

- `rp` - the RastPort. Its font, text style, text direction and text
  orientation decide the answer.
- `string` - the text, UTF-8, as `Text` takes it; with
  `TEXT_BACKWARD`, its **last** byte.
- `count` - its length in bytes.
- `out` - the room the part that fits takes, as `TextExtent` gives
  it.
- `constraining` - a box to fit inside, or null.
- `direction` - `TEXT_FORWARD`, or `TEXT_BACKWARD`, which is how a line
  is trimmed from its end.
- `width` - above 0, overrides the box's width: in a column, the
  room along it.
- `height` - above 0, overrides the box's height: in a column, the
  room across it.

**RESULT**

How many bytes fit - whole characters, never part of one - and `out`
filled for those. 0 when the font is
taller than the room - a character cut off across the middle is not a
character that fits - and 0 with no font set, where the error is
`GERR_NO_FONT`; 0 too for a text in a column that could not be laid
out, and `GERR_NO_MEMORY`.

**BEHAVIOR**

The text is walked a character at a time, from its start forward or
from its end back (a byte that is no UTF-8 a character of its own, as
`Text` draws it), and a character fits while everything up to it -
ink and paper, as `TextExtent` measures it - is no wider than the
room. Backward, what fits is the tail of the string, and `out` is the
extent of that tail. A character drawn from a fallback font takes the
room of that glyph. A glyph the font's hook makes (`TextFont.render`)
is made here when this is the first call to want it, as `Text` makes
it.

Of a text its font shapes (`TextFont.shape`) what fits is whole
clusters - a letter is not parted from its marks, a conjunct not
cut at its virama, a flag not between its two characters - and it
is the piece that fits **shaped by itself**, as a `Text` of just those
bytes draws it: a letter that is narrower before its neighbour in
the whole text counts at the width it has as the piece's last. The
text is laid out a part at a time, from the end the piece is taken
from, so a long text of which little fits costs little.

A text read from right to left (`RPTAG_TextDirection`) is fitted as
`Text` lays it out, in any font, from its start the way it reads -
its first character the rightmost -, and `out` is that piece's extent
as `TextExtent` gives it, from the piece's right end.

A text in a column (`RPTAG_TextOrientation`, since 0.65) is fitted
as `Text` sets it there, in any font: the room's width is along the
column and its height across, which the font's height - the
column's breadth - must fit in; what fits is whole clusters the way
the text reads, and `out` is the piece's extent as `TextExtent`
gives it for a column.

A text set from advances in 64ths (`RPTAG_FractionalText`, since
0.67) is fitted as `Text` draws it from where its point stands -
the cursor and its fraction (`RPTAG_TextFraction`) -, and `out` is
the piece's extent as `TextExtent` gives it, from the cursor.

Under `RPTAG_InkOverflow` (since 0.68) `out`'s `min_y` and `max_y`
take in the rows the piece's ink of coverage or colour has above and
below the line's, as `TextExtent` gives them; what fits is still
what the line's height fits in.

This is what a label does when its box is too small for it: ask how
much fits, draw that, and put an ellipsis after it.

**CONTEXT**

- Waits: only for a font that makes glyphs or shapes its text: while
  another task makes a glyph of the same font, and for a moment while
  one takes a laid-out text from the font or keeps one with it.
- Interrupts: no. It reads the caller's RastPort, which an interrupt does
  not share, and allocates for a font that shapes its text.
- Locks: none needed; no spinlock may be held with a font that makes
  glyphs or shapes its text.
- Process: a Task will do.

**OWNERSHIP**

Nothing the caller has to free. A glyph made for the measuring is
the library's, kept with the font. The glyphs a text is shaped into
are allocated and freed within the call; a font on the list keeps a
copy of them for the next call with the same text (since 0.55).

**NOTES**

What is asked is how much of a text can be drawn in a room. Where
in a drawn text a column is - a click turned into a cursor's place -
is `TextXToOffset`'s to answer.

**BUGS**

None known.

**SEE ALSO**

`TextExtent`, `TextXToOffset`, `Text`

**EXAMPLES**

```zig
var room: graphics.TextExtent = .{};
const fits = gb.TextFit(rp, label.ptr, label.len, &room, null, graphics.TEXT_FORWARD, box_width, 0);
gb.Text(rp, label.ptr, fits);
```

## TextFitted

Draws as much of a string as fits in a width, and dots where it had to stop.

**SYNOPSIS**

```zig
fn TextFitted(gb: *GraphicsBase, rp: *RastPort, string: [*]const u8,
    count: u32, width: i32) u32
```

**SINCE**

0.21, UTF-8 since 0.38. LVO -336.

**INPUTS**

- `rp` - the RastPort. It draws from the current point, in its font,
  its pens and its draw mode, and leaves the point after what it drew.
- `string` - the text, UTF-8, as `Text` takes it.
- `count` - its length in bytes.
- `width` - how much room there is, in pixels.

**RESULT**

How many bytes of `string` were drawn - whole characters, not
counting the dots. `count` means all of it fitted and nothing was
added.

**BEHAVIOR**

All of it fits: all of it is drawn, and nothing is added. It does not:
as many characters as fit in what is left when the dots are taken off
the width, and then the dots. Room for the dots but for no characters:
only the dots. Not even room for those: nothing at all, and 0.

What fits is worked out by `TextFit`, so the answer is the one every
other measuring call would give for the same string, font and style.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

- A label, a list cell and a button all want this: a name too long for
  its box should say that it was cut, not run into its neighbour or
  stop mid-letter with no sign.
- `width` 0 or less draws nothing.

**BUGS**

None known.

**SEE ALSO**

`TextFit`, `TextLength`, `Text`

**EXAMPLES**

```zig
// A file's name in a column 120 pixels wide.
gb.Move(rp, cell.min_x, baseline);
_ = gb.TextFitted(rp, name, len, 120);
```

## TextGlyphs

The glyphs `Text` would draw a text with, each with its font and its place.

**SYNOPSIS**

```zig
fn TextGlyphs(gb: *GraphicsBase, rp: *RastPort, string: [*]const u8,
    count: u32, glyphs: ?[*]graphics.TextGlyph, room: u32) u32
```

**SINCE**

0.64, a text in a column since 0.65, from the point's
fraction since 0.67. LVO -376.

**INPUTS**

- `rp` - the RastPort. Its font, text style, letter and word spacing,
  text direction and text orientation decide the answer, as they
  decide what `Text` draws.
- `string` - the text as `Text` is given it, UTF-8.
- `count` - its length in bytes.
- `glyphs` - where they go, in the order `Text` draws them, from
  left to right - in a column, the way the line it is turned from
  runs. Null with `room` 0 to ask how many there are.
- `room` - how many `glyphs` holds.

**RESULT**

How many glyphs the text is drawn with; of them, the first `room` are
in `glyphs`. More than `room` says how much to ask with again. 0 for
a text of no bytes, and with no font set, when the error is
`GERR_NO_FONT`; 0 for a text in a column that could not be laid out,
and `GERR_NO_MEMORY`.

**BEHAVIOR**

The text is laid out as `Text` lays it out - shaped by its font's
hook, a character the font has no glyph for taken from the first of
its fallbacks that has one, the spacing put after each cluster - and
each glyph is told as `TextGlyph`: the font of the chain it is of,
the character it is that font's glyph of (a letter with marks the
font lacks is its base letter, a character no font of the chain has
the font's default) or, with `GLYPHREQ_NUMBER`, its number in the
font, the byte its cluster starts at, and where its origin is: the
pixels right of the point and the rows above the line's baseline.
What a shaped text moves the point by without a glyph
(`GLYPHREQ_SPACE`) is not one.

A text set from advances in 64ths (`RPTAG_FractionalText`, since
0.67) is told as `Text` draws it: each glyph on the whole pixel its
place rounds to, counted from the cursor where the point stands past
it (`RPTAG_TextFraction`), so the places are the cursor's.

A text read from right to left (`RPTAG_TextDirection`) is drawn
leftwards from the point: its glyphs are told from its left end, at
the point less its width, so the first one's `x` is less than 0.

A text in a column (`RPTAG_TextOrientation`, since 0.65) is laid out
as `Text` sets it there, and each glyph's origin is told in the
RastPort's own directions: `x` the rows below the point - less than
0 above it, as the whole text is for a column read up -, `y` the
pixels right of the point - less than 0 left of it. A glyph that
stands upright is drawn upright with its origin there; one the
column turns has `GLYPHREQ_TURNED_RIGHT` - its baseline down the
column, its top to the right - or, for `TEXTORIENT_SIDEWAYS_LEFT`,
`GLYPHREQ_TURNED_LEFT`, and is drawn turned so about its origin.

**CONTEXT**

- Waits: only for a font that makes glyphs or shapes its text: while
  another task makes a glyph of the same font, and for a moment while
  one takes a laid-out text from the font or keeps one with it.
- Interrupts: no. It may allocate.
- Locks: none needed; no spinlock may be held with a font that makes
  glyphs or shapes its text.
- Process: a Task will do.

**OWNERSHIP**

The fonts named in `glyphs` are the RastPort's font and its
fallbacks: the caller's for as long as it has that font open. The
laid-out glyphs are allocated and freed within the call; a font on
the list keeps a copy of them for the next call with the same text.

**NOTES**

- For a program that draws a text's glyphs itself on the places
  `Text` puts them - their outlines from the fonts' outlines
  (diskfont.library's `OpenOutlineFontTagList` with a font's name
  and `tags`, truetype.library's `GlyphSegments`), stroked, filled
  in a gradient - over or under what `Text` draws.
- What a style draws - bold drawn again a pixel to the right, italic
  leaned - is not in a glyph's place: only the advance bold adds.
- Without the memory to lay a text out, its glyphs are told as `Text`
  then draws them: a glyph for each character, without the spacing -
  none for a text in a column, which `Text` then does not draw.

**SEE ALSO**

`Text`, `TextOffsetToX`, `TextLength`, `RPTAG_LetterSpacing`,
`RPTAG_TextDirection`

**EXAMPLES**

```zig
var room: [64]graphics.TextGlyph = undefined;
const n = @min(gb.TextGlyphs(rp, text.ptr, text.len, &room, room.len), room.len);
for (room[0..n]) |g| outline(g.font, g.which, g.flags, x + g.x, baseline - g.y);
```

## TextLength

How wide some text would be, without drawing it.

**SYNOPSIS**

```zig
fn TextLength(_: *GraphicsBase, rp: *RastPort, string: [*]const u8, count: u32) i32
```

**SINCE**

0.11, UTF-8 since 0.38, fallback fonts since 0.40, glyphs made
when wanted since 0.41, text a font shapes since 0.42, letter and
word spacing since 0.58 (counted as `Text` puts it), text read from
right to left since 0.61, text in a column since 0.65, text set from
advances in 64ths since 0.67. LVO -136.

**INPUTS**

- `rp` - the RastPort. Its font, text style, text direction and text
  orientation decide the answer.
- `string` - the text, UTF-8, as `Text` takes it.
- `count` - its length in bytes.

**RESULT**

The pixels `Text` would move the point along. The style counts: bold
and extended each widen a character. With no font set the answer is 0
and the error is `GERR_NO_FONT`; for a text in a column that could
not be laid out, 0 and `GERR_NO_MEMORY`.

**BEHAVIOR**

The characters' advances added up, each as its glyph gives it, so a
proportional font measures as it draws. A character the font has no
glyph for counts as the glyph it is drawn as: a fallback font's, with
that font's advance and the line's styles, its base letter's or the
default character's. Ink a kern
or a lean puts outside that is not counted: `TextExtent` says where
the ink goes.

A glyph the font's hook makes (`TextFont.render`) is made here, the
first time a character is measured, as `Text` makes it when it is
the first to want it: the text is measured as it will be drawn.

A text its font shapes (`TextFont.shape`) is laid out as `Text` lays
it out, and the answer is the advances of those glyphs: a kerned
pair is narrower than its two letters measured apart, a mark adds
nothing. So the lengths of a text's pieces do not add up to the
length of the text; `TextOffsetToX` says where in it a piece starts.

A text read from right to left (`RPTAG_TextDirection`) is laid out
as `Text` draws it - shaped so, its mirrored characters as their
mirror images - and the answer is how far the point moves to the
left.

A text in a column (`RPTAG_TextOrientation`, since 0.65) is laid out
as `Text` sets it there, and the answer is how far the point moves
along the column: down it, or up it for a text read from right to
left or `TEXTORIENT_SIDEWAYS_LEFT`. An upright glyph counts its
advance down the column, and bold and extended widen it across, not
along.

A text set from advances in 64ths (`RPTAG_FractionalText`, since
0.67) is as wide as `Text` draws it from where its point stands: the
whole pixels from the column its start rounds to to the one its end
rounds to, which with the point's fraction (`RPTAG_TextFraction`) may
be one more or less than the same text from a whole pixel.
`TextLength64` answers how far the point moves, exactly.

**CONTEXT**

- Waits: only for a font that makes glyphs or shapes its text: while
  another task makes a glyph of the same font, and for a moment while
  one takes a laid-out text from the font or keeps one with it.
- Interrupts: no. It reads the caller's RastPort, which an interrupt does
  not share, and allocates for a font that shapes its text.
- Locks: none needed; no spinlock may be held with a font that makes
  glyphs or shapes its text.
- Process: a Task will do.

**OWNERSHIP**

Nothing the caller has to free. A glyph made for the measuring is
the library's, kept with the font. The glyphs a text is shaped into
are allocated and freed within the call; a font on the list keeps a
copy of them for the next call with the same text (since 0.55).

**BUGS**

A text in a column of more than a megabyte, which is not laid out,
is measured as 0 (`GERR_NO_MEMORY`).

**SEE ALSO**

`TextExtent`, `TextFit`, `TextOffsetToX`, `Text`

**EXAMPLES**

```zig
const w = gb.TextLength(rp, label.ptr, label.len);
```

## TextLength64

How far some text moves the point, in 64ths of a pixel, without drawing it: what its advances come to before the end is rounded.

**SYNOPSIS**

```zig
fn TextLength64(_: *GraphicsBase, rp: *RastPort, string: [*]const u8, count: u32) i32
```

**SINCE**

0.67. LVO -380.

**INPUTS**

- `rp` - the RastPort. Its font, text style, letter and word spacing,
  text direction, text orientation and `RPTAG_FractionalText` decide
  the answer.
- `string` - the text, UTF-8, as `Text` takes it.
- `count` - its length in bytes.

**RESULT**

The 64ths of a pixel the text's advances and spacing come to, laid
out as `TextLength` lays it out. With `RPTAG_FractionalText` that is
the advances as the font has them, added up unrounded - `TextLength`
is this rounded to whole pixels, the half up, from where the point's
fraction (`RPTAG_TextFraction`) puts it -; without it, it is
`TextLength` times 64. With no font set the answer is 0 and the error
is `GERR_NO_FONT`; for a text in a column that could not be laid
out, 0 and `GERR_NO_MEMORY`.

**BEHAVIOR**

As `TextLength`: the text is laid out as `Text` draws it, shaped by
its fonts' hooks, in a column along the column, read from right to
left as far as the point moves to the left. Only a font that shapes
its text and whose hook answers in 64ths (`SHAPEREQ_IN_64THS`) has
advances finer than a pixel; a glyph of any other font counts its
whole pixels. Bold and extended add whole pixels.

A program that lays text out itself measures its pieces with this
and adds them up as 64ths: a line of several pieces then comes out
as wide as one text of them would, where whole pixels rounded piece
by piece would not.

**CONTEXT**

- Waits: as `TextLength`.
- Interrupts: no.
- Locks: none needed; no spinlock may be held with a font that makes
  glyphs or shapes its text.
- Process: a Task will do.

**OWNERSHIP**

Nothing the caller has to free.

**SEE ALSO**

`TextLength`, `SetRPAttrs` (`RPTAG_FractionalText`), `Text`

**EXAMPLES**

```zig
gb.SetRPAttrs(rp, &tags(.{ .{ graphics.RPTAG_FractionalText, 1 } }));
const sixty_fourths = gb.TextLength64(rp, word.ptr, word.len);
```

## TextOffsetToX

Where in a drawn text the place before one of its bytes is.

**SYNOPSIS**

```zig
fn TextOffsetToX(gb: *GraphicsBase, rp: *RastPort, string: [*]const u8,
    count: u32, offset: u32) i32
```

**SINCE**

0.42, letter and word spacing since 0.58: a place lies past
the spacing of the clusters before it; a text read from right to left
since 0.61, a text in a column since 0.65, a text set from advances
in 64ths since 0.67. LVO -352.

**INPUTS**

- `rp` - the RastPort. Its font, text style, text direction and text
  orientation decide the answer.
- `string` - the whole text as `Text` is given it, UTF-8.
- `count` - its length in bytes.
- `offset` - the byte the place is before: where a character starts.
  At `count` or past it, the place after the text.

**RESULT**

How many pixels the place is from the text's starting point, the way
the text reads: right of its left end, or left of its right end for a
text read from right to left; in a column, along it from the point.
0 before the first character, what `TextLength` answers after the
last. With no font set the answer is 0 and the error is
`GERR_NO_FONT`; for a text in a column that could not be laid out, 0
and `GERR_NO_MEMORY`.

**BEHAVIOR**

The text is laid out as `Text` draws it, the whole of it, and the
place is taken from that: a kerned pair, a ligature and a letter with
its marks are where they are drawn, which the lengths of the text's
pieces added up are not.

A place is between two clusters, as `Text` takes a text by them: a
letter with its marks, consonants a virama joins and their vowel
sign, pictographs a joiner makes one. An offset inside a cluster -
before a mark, before the second consonant of a conjunct - is the
place after the cluster. Clusters drawn as one glyph, or as several
that do not stand for one each - a ligature - have the width split
evenly among them, so there is a place before each.

In a font that does not shape its text every character is a cluster
of its own and the place is the advances before it added up.

A text set from advances in 64ths (`RPTAG_FractionalText`, since
0.67) is laid out as `Text` draws it from where its point stands,
and the place is told from the cursor - past which the point stands
by its fraction (`RPTAG_TextFraction`) - in the whole pixels it is
drawn at, the way the text reads: before the first character, the
pixel the point rounds to.

**CONTEXT**

- Waits: only for a font that makes glyphs or shapes its text: while
  another task makes a glyph of the same font, and for a moment while
  one takes a laid-out text from the font or keeps one with it.
- Interrupts: no. It reads the caller's RastPort, which an interrupt
  does not share, and may allocate.
- Locks: none needed; no spinlock may be held with a font that makes
  glyphs or shapes its text.
- Process: a Task will do.

**OWNERSHIP**

Nothing the caller has to free. For a font that shapes its text the
laid-out glyphs are allocated and freed within the call; a font on
the list keeps a copy of them for the next call with the same text
(since 0.55).

**NOTES**

- A cursor, a selection's edges and an underline under part of a text
  are placed with this, and the text is drawn in one `Text` call. A
  piece drawn by itself at the place answered here is shaped by
  itself: its first letter is not kerned against the one before.
- A text read from right to left (`RPTAG_TextDirection`, since 0.61)
  is laid out as `Text` draws it, from its right end, and the place
  counted leftwards from there: a cursor in it stands at the point
  less the answer.
- A text in a column (`RPTAG_TextOrientation`, since 0.65) is laid
  out as `Text` sets it there and the place counted along the column
  the way the text reads: a cursor in a column read down stands the
  answer below the point, in one read up the answer above it.
- Without memory for the glyphs the answer is the one of a font that
  does not shape.

**BUGS**

The places inside a ligature are an even split of its width, not the
ones its font may name.

**SEE ALSO**

`TextXToOffset`, `TextLength`, `Text`

**EXAMPLES**

```zig
// A cursor before byte `cursor` of a line drawn at (left, baseline).
const x = left + gb.TextOffsetToX(rp, line.ptr, line.len, cursor);
gb.RectFill(rp, &.{ .min_x = x, .min_y = top, .max_x = x + 1, .max_y = bottom });
```

## TextXToOffset

Which byte of a drawn text the place nearest a column is before.

**SYNOPSIS**

```zig
fn TextXToOffset(gb: *GraphicsBase, rp: *RastPort, string: [*]const u8,
    count: u32, x: i32) u32
```

**SINCE**

0.42, letter and word spacing since 0.58: a cluster's room
takes in the spacing after it; a text read from right to left since
0.61, a text in a column since 0.65, a text set from advances in
64ths since 0.67. LVO -356.

**INPUTS**

- `rp` - the RastPort. Its font, text style, text direction and text
  orientation decide the answer.
- `string` - the whole text as `Text` is given it, UTF-8.
- `count` - its length in bytes.
- `x` - the column, in pixels from the text's starting point the way
  it reads: right of its left end, or left of its right end for a
  text read from right to left (since 0.61); in a column, along it
  from the point the way the text reads (since 0.65).

**RESULT**

The byte a character starts at, or `count` for the place after the
text: the one whose place, as `TextOffsetToX` gives it, is nearest
`x`. Left of the text the answer is 0, right of it `count`. With no
font set the answer is 0 and the error is `GERR_NO_FONT`; for a text
in a column that could not be laid out, 0 and `GERR_NO_MEMORY`.

**BEHAVIOR**

The text is laid out as `Text` draws it, and the places between its
clusters - a letter with its marks, consonants a virama joins and
their vowel sign, pictographs a joiner makes one - are the ones to
choose from, with the places an even split puts between clusters
that are drawn as one glyph. A column in the left half of what is
between two places answers the left one, a column in the right half
the right one. A byte inside a cluster is not answered: no place is
between a letter and its mark, or inside a conjunct.

In a font that does not shape its text every character is a cluster
of its own, a mark too.

A text set from advances in 64ths (`RPTAG_FractionalText`, since
0.67) is laid out as `Text` draws it from where its point stands,
and `x` is counted from the cursor, as `TextOffsetToX` tells a
place: past it the point stands by its fraction
(`RPTAG_TextFraction`).

**CONTEXT**

- Waits: only for a font that makes glyphs or shapes its text: while
  another task makes a glyph of the same font, and for a moment while
  one takes a laid-out text from the font or keeps one with it.
- Interrupts: no. It reads the caller's RastPort, which an interrupt
  does not share, and may allocate.
- Locks: none needed; no spinlock may be held with a font that makes
  glyphs or shapes its text.
- Process: a Task will do.

**OWNERSHIP**

Nothing the caller has to free. For a font that shapes its text the
laid-out glyphs are allocated and freed within the call; a font on
the list keeps a copy of them for the next call with the same text
(since 0.55).

**NOTES**

- A click in a line of text is turned into a cursor's place with
  this: the column is the click's, less where the text starts - or,
  for a text read from right to left, its right end less the click's.
  In a column (`RPTAG_TextOrientation`) it is the click's row less
  the point's for a column read down, the point's less the click's
  for one read up.
- Without memory for the glyphs the answer is the one of a font that
  does not shape.

**BUGS**

The places inside a ligature are an even split of its width, not the
ones its font may name.

**SEE ALSO**

`TextOffsetToX`, `TextFit`, `Text`

**EXAMPLES**

```zig
// The cursor goes where the line drawn at `left` was clicked.
cursor = gb.TextXToOffset(rp, line.ptr, line.len, mouse_x - left);
```

## TilePixelArray

Puts a picture down again and again across a rectangle.

**SYNOPSIS**

```zig
fn TilePixelArray(gb: *GraphicsBase, rp: *RastPort, pixels: [*]const u8, pitch: u32, format: u32, src_area: *const Rect, tiling: *const Tiling, dest_area: *const Rect) void
```

**SINCE**

0.60. LVO -372.

**INPUTS**

- `rp` - the RastPort. Its clip and `RPTAG_Smooth` decide the result.
- `pixels` - the picture: rows of `pitch` bytes, each pixel in
  `format`.
- `pitch` - bytes from one row of it to the next.
- `format` - a `rtg.bitmaps.PixelFormat` with colours.
- `src_area` - the part of the picture each copy is made of,
  half-open, measured in the picture's own pixels.
- `tiling` - where the copies lie and how big each is, in 64ths of a
  pixel (`Tiling`).
- `dest_area` - what the copies cover, half-open: nothing outside it
  is written.

**RESULT**

Nothing. `RPTAG_LastError` says `GERR_BAD_FORMAT` for a format with
no colours in it on either side and `GERR_BAD_SIZE` for copies of no
size, and nothing was written; an empty `src_area` or `dest_area`
writes nothing and is not an error.

**BEHAVIOR**

**Every copy is drawn as `ScalePixelArray` draws a picture into the
copy's own rectangle** - the nearest pixel of the source, or under
`RPTAG_Smooth` the pixels round its place mixed, laid over what is
there by its coverage - and only what lies in `dest_area` is written.
A copy's edges are rounded to the nearest pixel, a half up, so copies
that meet leave no pixel between them and cover none twice; copies a
fraction of a pixel wide come to one pixel more or less than each
other, as their edges fall.

**Copies that meet are mixed across their seams** (since 0.71):
under `RPTAG_Smooth`, along a side whose copies follow each other
with no room between - a step no longer than a copy -, a copy made
larger mixes the pixels at its edge with those of the picture's
other edge, the next copy's, as a picture repeated is filtered (Skia's
repeat tile mode, which Chrome draws a repeated background with);
copies spaced along either side, a side along which one copy covers
the place, one alone and copies made smaller keep each copy's own
edge pixels, as `ScalePixelArray` does. Copies that meet both
ways are mixed in 16ths of a pixel, the place cut down to them, as
Chrome draws a background repeated both ways.

This is what a page asks of a background's picture - repeated,
spaced, rounded to fit - in one call rather than one a copy: a
picture of a few pixels across a whole window is thousands of copies.
Two copies or more of up to 16,384 pixels each are made once at each
size they come to - two widths and two heights at the most - and
laid row by row, the rows shared out to every core on the machines
whose displays read their picture out of RAM. Larger ones, or one
alone, are each drawn as `ScalePixelArray` draws one, by the board's
engine where it takes a copy whole.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no. The work is unbounded, and it hands the rows it
  wrote on to the display at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The copies made at their sizes are memory of the call's own, given
back before it returns; without it each copy is drawn as a large
one is. The picture stays the caller's.

**BUGS**

None known.

**SEE ALSO**

`ScalePixelArray`, `BltPattern`

**EXAMPLES**

```zig
// A 16 by 16 picture across a box, one copy's corner at (10, 20).
const tiling = graphics.Tiling{ .x = 10 * 64, .y = 20 * 64, .width = 16 * 64,
    .height = 16 * 64, .step_x = 16 * 64, .step_y = 16 * 64 };
gb.TilePixelArray(rp, tile.ptr, 16 * 4, @intFromEnum(PixelFormat.bgra32),
    &.{ .max_x = 16, .max_y = 16 }, &tiling, &box);
```

## UnlockFonts

Lets the font list go again.

**SYNOPSIS**

```zig
fn UnlockFonts(gb: *GraphicsBase) void
```

**SINCE**

0.19. LVO -296.

**INPUTS**

None.

**RESULT**

Nothing. A font `NextFont` answered may go from here on, so nothing
read from one is to be used past this but what was copied.

**BEHAVIOR**

Ends one `LockFonts`; the list may change once every walker has
ended theirs.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The lock goes back.

**BUGS**

None known.

**SEE ALSO**

`LockFonts`, `NextFont`

**EXAMPLES**

```zig
gb.LockFonts();
defer gb.UnlockFonts();
```

## WeighTAMatch

How well a font matches what is asked for.

**SYNOPSIS**

```zig
fn WeighTAMatch(gb: *GraphicsBase, req: *const graphics.TextAttr, target: *const graphics.TextAttr, target_tags: ?[*]const TagItem) i32
```

**SINCE**

0.19, tags weighed since 0.59. LVO -280.

**INPUTS**

- `req` - what is asked for: height, style, flags and tags.
- `target` - a font as it is: its height, the styles it was drawn
  with, and its flags (`FPF_ROMFONT`, `FPF_DISKFONT`, `FPF_DESIGNED`).
  Its `tags` are not read.
- `target_tags` - the font's own tags (`TextFont.tags`), or null for
  a font of none.

**RESULT**

`MAXFONTMATCHWEIGHT` for a perfect match, less the further off, and 0
for a font that will not do. Weights of one request against several
fonts compare; the names are not looked at, since only fonts of the
name are weighed at all.

**BEHAVIOR**

The weight starts at `MAXFONTMATCHWEIGHT` and loses:

- 32 for each row the font is shorter than asked, 128 for each row it
  is taller: text short of its box reads better than text spilling
  out of it;
- for a style asked for that the font was not drawn with - which the
  soft styles can add - italic 16, bold 8, underlined 4, extended 0;
- for a style the font was drawn with and not asked for - which
  nothing can take away - italic 1024, bold 512, underlined 2048,
  extended 0;
- 1024 for each tag of the request's that the font has not, or has
  with other data, and for each tag of the font's the request has
  not: a font described by more than its height and style - a face
  of a family at an em, which diskfont.library describes with its
  `DFA_` tags - matches perfectly only a request that describes it
  the same, and a request without tags takes a font without them
  before one with them;
- everything when `FPF_DESIGNED` is asked for and the font was scaled
  from another size. A font in the ROM or loaded from a disk counts
  as designed.

A height of 0 on either side will not do. What is left below 0 is 0.
A height in points (`FPF_POINTS`) on either side is weighed in the
rows it comes to.

The tags are walked as utility.library's `NextTagItem` walks them,
and a tag is found as `FindTagItem` finds it. Their data is compared
as it is: two tags that point to the same values in two places are
not alike.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads its arguments and nothing else, the
  tags through utility.library's calls, which are safe too.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated; the arguments are only read.

**NOTES**

diskfont.library weighs the sizes a font's contents file lists with
it, before loading any of them, the same way `OpenFont` weighs the
fonts on the list.

**BUGS**

None known.

**SEE ALSO**

`OpenFont`, `AskFont`

**EXAMPLES**

```zig
const want = sdk.graphics.TextAttr{ .name = "topaz.font", .y_size = 11 };
const have = sdk.graphics.TextAttr{ .name = "topaz.font", .y_size = 8, .flags = sdk.graphics.FPF_DISKFONT };
const weight = gb.WeighTAMatch(&want, &have, null); // 32767 - 3 * 32
```

## WriteLUTPixelArray

Puts a rectangle of 8-bit colour numbers down through a table of 256 pens.

**SYNOPSIS**

```zig
fn WriteLUTPixelArray(gb: *GraphicsBase, rp: *RastPort, pixels: [*]const u8, pitch: u32, table: [*]const Pen, src_x: i32, src_y: i32, area: *const Rect) void
```

**SINCE**

0.18. LVO -268.

**INPUTS**

- `rp` - the RastPort. Its clip decides where the pixels land.
- `pixels` - the picture: rows of `pitch` bytes, a colour number to a
  byte.
- `pitch` - bytes from one row of it to the next.
- `table` - 256 pens, 0xAARRGGBB: colour number n is `table[n]`.
- `src_x` - where in the picture to start, across.
- `src_y` - where in it to start, down.
- `area` - where it lands, half-open. Its size is how much is taken.

**RESULT**

Nothing. `RPTAG_LastError` says `GERR_BAD_FORMAT` for a surface with no
colours in it - `indexed8`, `mono1` - and `GERR_NO_MEMORY`
when there was no kilobyte for the packed table; then nothing was
written.

**BEHAVIOR**

The table is packed into the surface's format once, and each byte of
the picture then picks its packed colour - so a frame of a chunky game
or a decoder's indexed picture costs a load and a store a pixel,
whatever the surface. Changing the table between frames is how a palette
is cycled or faded. The pens, the draw mode and the table's alpha are
not used: each pixel goes down as its colour.

When the clip cuts the front off, the picture starts that much further
in, so a clipped picture is cut rather than slid.

**CONTEXT**

- Waits: while another task holds the RastPort's lock (`RPTAG_Lock`),
  if it has one; and it allocates.
- Interrupts: no. The work is unbounded, and it hands the rows it wrote
  on to the display at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The packed table is a kilobyte allocated for the call and given back
before it returns. The picture and the table stay the caller's; the
table is read before anything is written.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`WritePixelArray`, `BltBitMapRastPort`

**EXAMPLES**

```zig
gb.WriteLUTPixelArray(rp, chunky.ptr, 320, &palette, 0, 0, &.{ .max_x = 320, .max_y = 200 });
```

## WritePixel

One pixel in the foreground pen.

**SYNOPSIS**

```zig
fn WritePixel(gb: *GraphicsBase, rp: *RastPort, x: i32, y: i32) void
```

**SINCE**

0.9. LVO -60.

**INPUTS**

- `rp` - the RastPort. Its pen, draw mode and clip decide the result.
- `x` - the pixel's column. Outside the clip draws nothing, which is not
  an error.
- `y` - its row.

**RESULT**

Nothing.

**BEHAVIOR**

The line pattern is not consulted - one pixel is not a run, and a
caller that asked for a pixel meant a pixel.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no. The work is unbounded, and it hands the rows it wrote on
  to the display at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`ReadPixel`, `Draw`

**EXAMPLES**

```zig
gb.WritePixel(rp, 10, 10);
```

## WritePixelArray

Puts a rectangle of one's own pixels down, converted to the surface's format.

**SYNOPSIS**

```zig
fn WritePixelArray(gb: *GraphicsBase, rp: *RastPort, pixels: [*]const u8, pitch: u32, format: u32, src_x: i32, src_y: i32, area: *const Rect) void
```

**SINCE**

0.18. LVO -264.

**INPUTS**

- `rp` - the RastPort. Its clip decides where the pixels land.
- `pixels` - the picture: rows of `pitch` bytes, each pixel in `format`.
- `pitch` - bytes from one row of it to the next.
- `format` - a `rtg.bitmaps.PixelFormat` with colours: `rgba32`,
  `bgra32`, `rgb24`, `bgr24`, `rgb565` or `argb1555`.
- `src_x` - where in the picture to start, across.
- `src_y` - where in it to start, down.
- `area` - where it lands, half-open. Its size is how much is taken.

**RESULT**

Nothing. `RPTAG_LastError` says `GERR_BAD_FORMAT` for a format with no
colours in it - `indexed8`, `mono1` - on either side, and then nothing
was written. `gray8` is taken on either side as a coverage: read, it is
the grey it stands for; written, a colour becomes its brightness.

**BEHAVIOR**

Each pixel goes down as it is: the pens, the draw mode and any alpha in
the picture are not used, so this is how a decoded image, a captured
screen or a frame drawn elsewhere is put back. Where the picture's
format is the surface's, each row of a piece is one copy; otherwise
each pixel is converted, through the same colour a pen would be.

When the clip cuts the front off, the picture starts that much further
in, so a clipped picture is cut rather than slid.

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one.
- Interrupts: no. The work is unbounded, and it hands the rows it wrote
  on to the display at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The picture stays the caller's.

**NOTES**

A window's RastPort is drawn through with the window's layer held, as
for any drawing call.

**BUGS**

None known.

**SEE ALSO**

`WriteLUTPixelArray`, `BltBitMapRastPort`, `ReadPixel`

**EXAMPLES**

```zig
gb.WritePixelArray(rp, frame.ptr, 320 * 4, @intFromEnum(PixelFormat.rgba32), 0, 0, &.{ .min_x = 10, .min_y = 10, .max_x = 330, .max_y = 250 });
```

## WriteYUVPixelArray

Puts a YUV picture down as colours, converted to the surface's format.

**SYNOPSIS**

```zig
fn WriteYUVPixelArray(gb: *GraphicsBase, rp: *RastPort, picture: *const RtgYuv, src_x: i32, src_y: i32, area: *const Rect) void
```

**SINCE**

0.36. LVO -344.

**INPUTS**

- `rp` - the RastPort. Its clip decides where the pixels land.
- `picture` - the picture: its luma and chroma planes, their layout
  (`RTGYUV_NV12` or `RTGYUV_I420`), their depth (8 or 10 bits) and how
  its numbers stand for colours - the `matrix`, the `transfer`, the
  `primaries` and the `range`.
- `src_x` - where in the picture to start, across, in luma pixels.
- `src_y` - where in it to start, down.
- `area` - where it lands, half-open. Its size is how much is taken.

**RESULT**

Nothing. `RPTAG_LastError` says `GERR_BAD_FORMAT` for a layout or
colours this library does not know, an I420 picture with no Cr plane,
or a surface with no colours in it (`indexed8`, `mono1`); then nothing
was written.

**BEHAVIOR**

Each pixel's colour comes from its own Y and the Cb and Cr of the two
by two pixels it is in, through the picture's matrix and range, and
goes down opaque: the pens, the draw mode and what was there are not
used. Below black and above white are held to them. This is how a
frame from a video decoder is put on the display as it comes - no copy
of it in RGB first.

When the clip cuts the front off, the picture starts that much further
in, so a clipped picture is cut rather than slid; an odd `src_x` or
`src_y` takes the chroma of the pair it falls in.

A piece of many pixels - a frame of any size - is cut into bands of
rows, one for each core (`ShareWork`).

**CONTEXT**

- Waits: yes, while another task holds the RastPort's lock
  (`RPTAG_Lock`), if it has one, and for the cores that share the
  work.
- Interrupts: no. The work is unbounded, and it hands the rows it wrote
  on to the display at the end.
- Locks: the RastPort's own, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The picture stays the caller's, and is only read
until the call returns.

**NOTES**

A video decoder's frame is in memory its engine wrote: the caller
makes sure the cores see it (`CachePostDMA`, which video.resource's
`DecodeVideoFrame` has done) before handing it here.

**BUGS**

None known.

**SEE ALSO**

`ScaleYUVPixelArray`, `WritePixelArray`

**EXAMPLES**

```zig
const picture = rtg.RtgYuv{ .y = frame.y, .cb = frame.cbcr, .y_pitch = frame.pitch,
    .c_pitch = frame.pitch, .layout = rtg.RTGYUV_NV12, .colors = rtg.RTGYUV_BT709 };
gb.WriteYUVPixelArray(rp, &picture, 0, 0, &.{ .min_x = 10, .min_y = 10,
    .max_x = 10 + @as(i32, @intCast(frame.width)), .max_y = 10 + @as(i32, @intCast(frame.height)) });
```

## XorRectRegion

What is in the region or the rectangle, but not in both.

**SYNOPSIS**

```zig
fn XorRectRegion(gb: *GraphicsBase, region: *Region, rect: *const Rect) bool
```

**SINCE**

0.8. LVO -232.

**INPUTS**

- `region` - the region to change.
- `rect` - the rectangle.

**RESULT**

False without memory for the rectangles.

**BEHAVIOR**

The answer is built in a copy of the region: the part of the rectangle
the region does not already cover is worked out in a region of its
own, then the copy loses what the rectangle covers and gains that part.
Only a complete answer replaces the region, so a failure leaves it as
it was.

**CONTEXT**

- Waits: no.
- Interrupts: no. Rectangles come from the region pool.
- Locks: none taken; keeping others off the region is the caller's.
- Process: a Task will do.

**OWNERSHIP**

The region keeps its rectangles in the region pool.

**BUGS**

None known.

**SEE ALSO**

`XorRegionRegion`, `OrRectRegion`, `ClearRectRegion`

**EXAMPLES**

```zig
_ = gb.XorRectRegion(region, &toggled);
```

## XorRegionRegion

Leaves in `dest` what is in one of the two regions but not in both.

**SYNOPSIS**

```zig
fn XorRegionRegion(gb: *GraphicsBase, source: *const Region, dest: *Region) bool
```

**SINCE**

0.8. LVO -248.

**INPUTS**

- `source` - the other region. Read and not changed.
- `dest` - the region that changes.

**RESULT**

False without memory for the rectangles.

**BEHAVIOR**

Each rectangle of `source` is applied as `XorRectRegion` would apply it,
to a copy of `dest`; only a complete answer replaces `dest`, so a
failure leaves it as it was.

**CONTEXT**

- Waits: no.
- Interrupts: no. Rectangles come from the region pool.
- Locks: none taken; keeping others off the region is the caller's.
- Process: a Task will do.

**OWNERSHIP**

`dest` keeps its rectangles in the region pool; `source` is untouched.

**BUGS**

None known.

**SEE ALSO**

`XorRectRegion`, `OrRegionRegion`

**EXAMPLES**

```zig
_ = gb.XorRegionRegion(before, after); // what changed
```
