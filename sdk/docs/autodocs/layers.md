# layers.library

layers.library's functions: windows that share one display buffer.
A layer is a rectangle of a display that something draws into without
having to know what is in front of it. This library works out which
pieces of each layer are visible and hands the answer to
graphics.library as a clip target list on the layer's RastPort, so a
layer draws in its own coordinates and graphics.library never learns
what a window is. Open it with OpenLibrary("layers.library", 0).

Generated from the source by `./zig build autodoc`.

## Index

- [BeginUpdate](#beginupdate) - Narrows a layer to what it owes a redraw.
- [BehindLayer](#behindlayer) - Puts a layer behind every other ordinary one.
- [CreateLayerTagList](#createlayertaglist) - Makes a new layer on a display.
- [DamageLayer](#damagelayer) - Says that part of a layer has to be drawn again.
- [DeleteLayer](#deletelayer) - Takes a layer away.
- [DisposeLayerInfo](#disposelayerinfo) - Throws a LayerInfo away, and every layer still in it.
- [DoHookClipRects](#dohookcliprects) - Calls a hook once for each piece of a RastPort that may be drawn on.
- [EndUpdate](#endupdate) - Puts back what `BeginUpdate` narrowed.
- [FlyLayer](#flylayer) - Shows a hidden layer's picture on the display, stretched into a rectangle of its own.
- [GetLayerAttrs](#getlayerattrs) - Reads a layer.
- [HideLayer](#hidelayer) - Takes a layer out of what is shown, without taking it away.
- [InstallClipRegion](#installclipregion) - Narrows a layer to a region of the caller's own.
- [InstallLayerHook](#installlayerhook) - Changes what paints a part of a layer that has nothing in it yet.
- [LayersErrorText](#layerserrortext) - Says what an `LERR_` code means, in words.
- [LockLayer](#locklayer) - Holds one layer still.
- [LockLayerInfo](#locklayerinfo) - Holds the list of layers still: which there are, and in what order.
- [LockLayers](#locklayers) - Holds every layer of a display still.
- [MoveLayer](#movelayer) - Moves a layer.
- [MoveLayerInFrontOf](#movelayerinfrontof) - Puts one layer directly in front of another.
- [MoveSizeLayer](#movesizelayer) - Moves a layer and changes its size together.
- [NewLayerInfo](#newlayerinfo) - Makes the LayerInfo of one display, with no layers on it yet.
- [NewLayerInfoTagList](#newlayerinfotaglist) - Makes the LayerInfo of one display, with no layers on it yet, the way the tags say.
- [RefillLayer](#refilllayer) - Paints part of a layer again with its backfill.
- [RehomeLayerInfo](#rehomelayerinfo) - Puts every layer of a display on another display.
- [ScrollLayer](#scrolllayer) - Moves the window a `LAYERSUPER` layer shows of its own bitmap.
- [SetLayerAttrsTagList](#setlayerattrstaglist) - Changes what a composed layer looks like.
- [ShowLayer](#showlayer) - Puts a hidden layer back into what is shown.
- [ShowLayerPicture](#showlayerpicture) - Shows a picture over part of a composed layer, in place of what the layer holds there.
- [SizeLayer](#sizelayer) - Changes a layer's size, its top-left staying where it is.
- [UnlockLayer](#unlocklayer) - Lets a layer go again.
- [UnlockLayerInfo](#unlocklayerinfo) - Lets the list of layers go again.
- [UnlockLayers](#unlocklayers) - Lets every layer of a display go again.
- [UpfrontLayer](#upfrontlayer) - Puts a layer in front of every other one.
- [WhichLayer](#whichlayer) - Tells which layer a point of the display is in.

## BeginUpdate

Narrows a layer to what it owes a redraw.

**SYNOPSIS**

```zig
fn BeginUpdate(lb: *LayersBase, layer: *Layer) bool
```

**SINCE**

0.1. LVO -60.

**INPUTS**

- `layer` - the layer.

**RESULT**

True if the layer is now narrowed to its damage. False if an update was
already on, or with `LERR_NO_MEMORY` in the layer if there was no
memory.

**BEHAVIOR**

Between this and `EndUpdate` a program can draw all of itself and touch
only the parts that were uncovered: the rest of the layer is clipped
away. A layer that owes nothing is narrowed to nothing, so a program
asked to refresh after its damage has gone draws nothing over what is
shown. The whole clip list is put aside rather than freed, since it is
what the layer goes back to and working it out again could fail for want
of memory just when there is none.

Begun, the layer stays held - as `LockLayer` holds it - until
`EndUpdate`: nothing moves over it or uncovers more of it meanwhile,
which would add damage that `EndUpdate` then cleared without its having
been drawn. What is drawn reaches the display together at the end.

**CONTEXT**

- Waits: yes, while another task holds the layer.
- Interrupts: no. It may wait, and it allocates.
- Locks: no spinlock may be held: it waits for a lock. Begun, the
  layer's lock is held until `EndUpdate`: between the two, only draw.
  Anything that moves, opens or closes a layer of the display waits
  for it, so a call that waits on such a thing waits for ever.
- Process: a Task will do; `EndUpdate` must be called by the same.

**OWNERSHIP**

Nothing the caller has to free.

**BUGS**

None known.

**SEE ALSO**

`EndUpdate`, `GetLayerAttrs`

**EXAMPLES**

```zig
if (lb.BeginUpdate(layer)) {
    drawWholeWindow(rp); // only the damage lands
    lb.EndUpdate(layer, true);
}
```

## BehindLayer

Puts a layer behind every other ordinary one.

**SYNOPSIS**

```zig
fn BehindLayer(lb: *LayersBase, layer: *Layer) bool
```

**SINCE**

0.1. LVO -40.

**INPUTS**

- `layer` - the layer.

**RESULT**

True, or false with `LERR_NO_MEMORY` in the layer if the tiling could
not be worked out.

**BEHAVIOR**

Behind the ordinary layers, but still in front of the backdrop ones -
which is what makes them backdrops. What it now covers is lost to those layers, and what it uncovers is
given back to them - as damage for a simple layer, out of its keeping
for a smart or super one.

**CONTEXT**

- Waits: yes, while another task holds the display's layers.
- Interrupts: no. It may wait, and it allocates.
- Locks: no spinlock may be held: it waits for locks.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated that outlives the call.

**BUGS**

None known.

**SEE ALSO**

`UpfrontLayer`, `MoveLayerInFrontOf`

**EXAMPLES**

```zig
_ = lb.BehindLayer(layer);
```

## CreateLayerTagList

Makes a new layer on a display.

**SYNOPSIS**

```zig
fn CreateLayerTagList(lb: *LayersBase, info: *LayerInfo, tags: ?[*]const TagItem) ?*Layer
```

**SINCE**

0.1. LVO -28.

**INPUTS**

- `info` - the display it belongs to.
- `tags` - the `LATAG_` options:
  - `LATAG_Bounds` - required: a `*const Rect` in the display's
    coordinates, with something in it.
  - `LATAG_Refresh` - `LAYERSIMPLE` (the default), `LAYERSMART` or
    `LAYERSUPER`.
  - `LATAG_SuperBitMap` - for `LAYERSUPER`: the `*Surface` it draws
    into, at least as big as the layer.
  - `LATAG_Behind` - non-zero puts it behind the ordinary layers instead
    of in front.
  - `LATAG_Backdrop` - non-zero keeps it behind every ordinary layer.
  - `LATAG_BackFill` - what paints its empty parts: 0 for its background
    pen, `LAYERS_NOBACKFILL` for nothing, or a `*Hook`.
  - `LATAG_MovesWith` - a `*Layer` of the same display it moves and
    sizes with.
  - `LATAG_NoBuffer` - non-zero, composed: no buffer, only its
    backfill, painted where it is seen.
  - `LATAG_ErrorPtr` - an `*i32` that gets the reason if it fails.

**RESULT**

The layer, or null. `LATAG_ErrorPtr` then holds why: `LERR_BAD_BOUNDS`
for no rectangle or an empty one, `LERR_NO_SUPERBITMAP` for a
`LAYERSUPER` layer without a bitmap big enough, `LERR_NOT_DONE` for a
`LATAG_MovesWith` layer of another display, `LERR_NO_RASTPORT`, or
`LERR_NO_MEMORY`.

**BEHAVIOR**

The layer gets a RastPort of its own whose coordinates start at the
layer's corner, so its program draws at `(0,0)` and means the layer's
top-left. Every layer's visible area is worked out again, and a layer
this one now covers loses those pixels. The new layer is painted with
its backfill before anyone can see it, since what is on the display
there belongs to whoever had it before; coming into view is not damage.

The refresh modes differ in what happens to a covered piece:
`LAYERSIMPLE` loses it and is owed it back as damage, `LAYERSMART`
keeps it in a surface of its own and puts it back, and `LAYERSUPER`
keeps it in the program's own bitmap. In a composed LayerInfo nothing
is lost by any of them: a layer draws into a buffer of its own, the
whole layer - for `LAYERSUPER`, its bitmap - and what of it can be seen
is copied on to the display. A layer with `LAYERS_NOBACKFILL` starts as
what the display showed where it lies. A simple one with a backfill can
do without the buffer (`LATAG_NoBuffer`): it is then what its backfill
paints on to the display wherever it is seen, covers all of what is
behind it, and nothing drawn through its RastPort lands anywhere.

**CONTEXT**

- Waits: yes, while another task holds the display's layers.
- Interrupts: no. It may wait, and it allocates.
- Locks: no spinlock may be held: it waits for locks.
- Process: a Task will do.

**OWNERSHIP**

The layer and its RastPort are the library's; `DeleteLayer` gives them
back, and the caller must not free the RastPort itself. A `LAYERSUPER`
bitmap stays the caller's, and must outlive the layer.

**NOTES**

A layer made while every layer of the display is held with `LockLayers`
is held as well, so that the release gives back what it took.

**BUGS**

None known.

**SEE ALSO**

`DeleteLayer`, `GetLayerAttrs`, `NewLayerInfo`

**EXAMPLES**

```zig
const where = graphics.Rect{ .min_x = 40, .min_y = 30, .max_x = 240, .max_y = 150 };
var err: i32 = 0;
const tags = [_]TagItem{
    .{ .tag = layers.LATAG_Bounds, .data = @intFromPtr(&where) },
    .{ .tag = layers.LATAG_ErrorPtr, .data = @intFromPtr(&err) },
    .{},
};
const layer = lb.CreateLayerTagList(info, &tags) orelse return error.NoLayer;
```

## DamageLayer

Says that part of a layer has to be drawn again.

**SYNOPSIS**

```zig
fn DamageLayer(lb: *LayersBase, layer: *Layer, area: *const graphics.Rect) bool
```

**SINCE**

0.4. LVO -120.

**INPUTS**

- `layer` - the layer.
- `area` - what has to be drawn again, in the **layer's** coordinates.

**RESULT**

True, or false with `LERR_NO_MEMORY` in the layer if there was no
memory to add it.

**BEHAVIOR**

The area is cut to the layer and joins its damage, and the layer is
owed a refresh (`LAYERREFRESH`) - what `BeginUpdate` then narrows it to.
On a simple layer the area is cut to what of the layer can be seen as
well: a covered part keeps nothing, and becomes damage of its own when
it is uncovered. A smart layer keeps its covered parts, so there they
stay in the damage, to be drawn into what is kept. Nothing is painted:
what is on the display in the area stays until it is drawn again.

**CONTEXT**

- Waits: yes, while another task holds the layer.
- Interrupts: no. It may wait.
- Locks: no spinlock may be held: it waits for a lock.
- Process: a Task will do.

**OWNERSHIP**

`area` stays the caller's and is only read.

**NOTES**

- Called between the caller's own `BeginUpdate` and `EndUpdate`, the
  area is not part of what that update draws, and an `EndUpdate` that
  says it is done clears it with the rest. Damage a layer after its
  update.

**BUGS**

None known.

**SEE ALSO**

`BeginUpdate`, `EndUpdate`, `GetLayerAttrs` (`LATAG_GetDamage`)

**EXAMPLES**

```zig
// Where the old right border was is inside the window now, painted
// over: its program draws it again on the refresh this asks for.
_ = lb.DamageLayer(layer, &.{ .min_x = old_width - border, .min_y = top, .max_x = old_width, .max_y = bottom });
```

## DeleteLayer

Takes a layer away.

**SYNOPSIS**

```zig
fn DeleteLayer(lb: *LayersBase, layer: ?*Layer) void
```

**SINCE**

0.1. LVO -32.

**INPUTS**

- `layer` - the layer. Null does nothing.

**RESULT**

Nothing.

**BEHAVIOR**

Its RastPort, its regions and everything it kept go back. What was
behind it is uncovered: a simple layer there is owed the pixels as
damage, a smart or super one gets them back from its keeping - and in
a composed LayerInfo every one of them is copied out of its buffer, so
none is owed anything. A layer that moved with it (`LATAG_MovesWith`)
stays, and moves on its own.

**CONTEXT**

- Waits: yes, while another task holds the display's layers.
- Interrupts: no. It may wait, and it frees memory.
- Locks: no spinlock may be held: it waits for locks.
- Process: a Task will do.

**OWNERSHIP**

The layer and its RastPort are gone. A `LAYERSUPER` bitmap stays the
caller's.

**BUGS**

None known.

**SEE ALSO**

`CreateLayerTagList`, `DisposeLayerInfo`

**EXAMPLES**

```zig
lb.DeleteLayer(layer);
```

## DisposeLayerInfo

Throws a LayerInfo away, and every layer still in it.

**SYNOPSIS**

```zig
fn DisposeLayerInfo(lb: *LayersBase, info: ?*LayerInfo) void
```

**SINCE**

0.1. LVO -24.

**INPUTS**

- `info` - the LayerInfo. Null does nothing.

**RESULT**

Nothing.

**BEHAVIOR**

Each layer is taken away with `DeleteLayer`, so no RastPort or region
is left behind, and then the pool that held every clip target goes back
in one call. Nothing has to have been taken away first.

**CONTEXT**

- Waits: yes, while another task holds the display's layers.
- Interrupts: no. It may wait, and it frees memory.
- Locks: no spinlock may be held: it waits for locks.
- Process: a Task will do.

**OWNERSHIP**

The LayerInfo and every layer in it are gone, with their RastPorts.
The display's own RastPort, which `NewLayerInfo` was given, stays the
caller's.

**BUGS**

None known.

**SEE ALSO**

`NewLayerInfo`, `DeleteLayer`

**EXAMPLES**

```zig
lb.DisposeLayerInfo(info);
```

## DoHookClipRects

Calls a hook once for each piece of a RastPort that may be drawn on.

**SYNOPSIS**

```zig
fn DoHookClipRects(lb: *LayersBase, hook: *utility.Hook, rp: *graphics.RastPort, area: *const graphics.Rect) void
```

**SINCE**

0.1. LVO -112.

**INPUTS**

- `hook` - called with the RastPort as the object and a `BackFillMsg` as
  the message, whose `area` is the part of `area` that piece covers, in
  the RastPort's own coordinates.
- `rp` - the RastPort. It need not be a layer's: one rectangle, a clip
  region's several, and a layer's pieces are all walked the same way.
- `area` - what to work over, in the RastPort's coordinates.

**RESULT**

Nothing.

**BEHAVIOR**

What a layer can draw on is several rectangles, and once it is covered
they are not all in the same surface. This hands them over one at a
time, so that something working piece by piece - measuring, counting,
painting a pattern that has to be anchored - does not have to know any
of that. The hook draws through the RastPort, whose clipping confines
it. `BackFillMsg.layer` is null: a RastPort does not say which layer it
belongs to, and a caller that has one already knows.

**CONTEXT**

- Waits: only if the hook does.
- Interrupts: no. It may allocate.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is kept. The hook and the RastPort stay the caller's.

**BUGS**

None known.

**SEE ALSO**

`InstallLayerHook`

**EXAMPLES**

```zig
lb.DoHookClipRects(&count_hook, rp, &whole);
```

## EndUpdate

Puts back what `BeginUpdate` narrowed.

**SYNOPSIS**

```zig
fn EndUpdate(lb: *LayersBase, layer: *Layer, done: bool) void
```

**SINCE**

0.1. LVO -64.

**INPUTS**

- `layer` - the layer.
- `done` - true if all of the damage was drawn, which clears it. False
  keeps it, so the layer still owes a redraw and the next `BeginUpdate`
  offers the same again.

**RESULT**

Nothing. Without an update on, nothing happens.

**BEHAVIOR**

The clip list `BeginUpdate` put aside comes back, and the narrowed one
is freed. The layer's lock that `BeginUpdate` kept is given back, and
what was drawn goes to the display.

**CONTEXT**

- Waits: yes, while another task holds the layer.
- Interrupts: no. It may wait.
- Locks: no spinlock may be held: it waits for a lock.
- Process: a Task will do: the one that called `BeginUpdate`.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`BeginUpdate`

**EXAMPLES**

```zig
lb.EndUpdate(layer, true);
```

## FlyLayer

Shows a hidden layer's picture on the display, stretched into a rectangle of its own.

**SYNOPSIS**

```zig
fn FlyLayer(lb: *LayersBase, layer: *Layer, area: *const graphics.Rect) bool
```

**SINCE**

0.16. LVO -148.

**INPUTS**

- `layer` - the layer: composed, hidden (`HideLayer`) and not a super
  one.
- `area` - where on the display, in its coordinates; an empty
  rectangle ends the flight.

**RESULT**

True when the picture is where it was asked for, or with an empty
rectangle when none is shown any longer. False, and nothing shown, for
a layer that is not composed (`LATAG_GetComposed`), a super layer, or
a layer that is not hidden.

**BEHAVIOR**

What the layer was last drawn with - its buffer, all of it, border and
interior - is stretched on to the display at `area`, smoothly: every
pixel the mean of what it covers, by the board's engine where it takes
the job. A layer that moves with it (`LATAG_MovesWith`), a
GimmeZeroZero window's interior, is stretched inside it at the same
scale, so the whole window flies as one picture. Where the last
flight was is shown again first, from the layers, so nothing of the
picture is left behind it.

It is a picture on the display and no part of the arrangement: it
covers nothing, is hit by nothing, casts no shadow and has no corners
cut. Whatever is shown over it - a window drawing there, a layer
moving - covers it, and the next call draws it again, which is all an
animation of a fifth of a second needs. The layer itself stays hidden
and stays where it is: this says nothing about where it will be shown
when it is shown again (`ShowLayer`).

An empty rectangle ends it: the display is shown again where the
picture was, and the layer is a plain hidden layer. So is deleting the
layer (`DeleteLayer`).

**CONTEXT**

- Waits: yes, while another task holds the display's layers.
- Interrupts: no. It may wait, and the engine may.
- Locks: every layer of the display, taken here; no spinlock may be
  held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. `area` is only read.

**NOTES**

A picture shown over part of the layer (`ShowLayerPicture`) is not in
the flight: what flies is the buffer, which holds what the layer was
drawn with under that picture.

**BUGS**

None known.

**SEE ALSO**

`HideLayer`, `ShowLayer`, `SetLayerAttrsTagList`

**EXAMPLES**

```zig
// A window shrinking into the dock, a step at a time.
_ = lb.HideLayer(layer);
_ = lb.FlyLayer(layer, &box);
// ...
_ = lb.FlyLayer(layer, &.{});
```

## GetLayerAttrs

Reads a layer.

**SYNOPSIS**

```zig
fn GetLayerAttrs(lb: *LayersBase, layer: *Layer, tags: ?[*]const TagItem) void
```

**SINCE**

0.1. LVO -52.

**INPUTS**

- `layer` - the layer.
- `tags` - the `LATAG_Get` names, each `ti_Data` a pointer to where the
  value goes: `LATAG_GetBounds` a `*Rect`, `LATAG_GetFlags` a `*u32`,
  `LATAG_GetRastPort`, `LATAG_GetDamage` and `LATAG_GetInFront` a
  `*usize`, `LATAG_GetScroll` a `*Point`, `LATAG_GetLastError` an
  `*i32`, `LATAG_GetComposed` a `*u32`, `LATAG_GetBitMap` (0.20) a
  `*usize`.

**RESULT**

Nothing; the values are where the tags point.

**BEHAVIOR**

A tag with a null pointer is passed over, and one the library does not
know is ignored, so a program built against a later SDK still works.
`LATAG_GetInFront` answers 0 for the frontmost layer, and passes over
a ghost (`LATAG_Ghost`). `LATAG_GetBitMap` answers the buffer a
composed layer draws into - the whole layer, covered or not, so a
window can be read back whole (rtg.library's `RTGCA_BitMap`) - and 0
for a layer not composed, one with no buffer of its own and a super
layer.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. What comes back is the library's: the RastPort is
the one to draw with, and the damage region is to be read, not kept or
disposed of. The buffer is the layer's for as long as the layer keeps
its size: sized, it draws into another and the old one is freed, so a
reader holds the layers (`LockLayers`) while it reads one, or asks
again each time.

**BUGS**

None known.

**SEE ALSO**

`CreateLayerTagList`, `BeginUpdate`

**EXAMPLES**

```zig
var rp: usize = 0;
const ask = [_]TagItem{ .{ .tag = layers.LATAG_GetRastPort, .data = @intFromPtr(&rp) }, .{} };
lb.GetLayerAttrs(layer, &ask);
```

## HideLayer

Takes a layer out of what is shown, without taking it away.

**SYNOPSIS**

```zig
fn HideLayer(lb: *LayersBase, layer: *Layer) bool
```

**SINCE**

0.15. LVO -140.

**INPUTS**

- `layer` - the layer.

**RESULT**

True, or false with `LERR_NO_MEMORY` in the layer if the tiling could
not be worked out. A layer that is hidden already answers true.

**BEHAVIOR**

The layer covers nothing, is hit by nothing (`WhichLayer`) and nothing
of it reaches the display, while its RastPort, its regions, its damage
and its lock stay as they are: it is still a layer, and still in the
order it was in. What was behind it is uncovered as if it had gone -
a simple layer there is owed the pixels as damage, a smart or super
one gets them back from its keeping, and in a composed LayerInfo each
is copied out of its buffer.

Its own pixels are kept where its kind keeps them: in its buffer when
it is composed, in its keeping when it is smart or super. A simple
layer keeps nothing, so it is owed all of itself as damage when it is
shown again.

Drawing into a hidden layer is allowed and goes where its pixels go,
never on to the display: a composed layer's buffer takes it, and so
does a smart or super layer's keeping, as it does for a layer that is
covered - such a layer comes back as it was last drawn. A simple
layer keeps nothing, so what is drawn into it while it is away is
lost, and it is owed all of itself when it comes back.

**CONTEXT**

- Waits: yes, while another task holds the display's layers.
- Interrupts: no. It may wait, and it allocates.
- Locks: no spinlock may be held: it waits for locks.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated that outlives the call. The layer stays the
caller's, to show again or to delete.

**BUGS**

None known.

**SEE ALSO**

`ShowLayer`, `DeleteLayer`, `GetLayerAttrs`

**EXAMPLES**

```zig
_ = lb.HideLayer(layer);
```

## InstallClipRegion

Narrows a layer to a region of the caller's own.

**SYNOPSIS**

```zig
fn InstallClipRegion(lb: *LayersBase, layer: *Layer, region: ?*graphics.Region) ?*graphics.Region
```

**SINCE**

0.1. LVO -56.

**INPUTS**

- `layer` - the layer.
- `region` - the region, in the **layer's** coordinates, or null to take
  one off again.

**RESULT**

What was installed before, for the caller to dispose of, or null.
`LERR_NO_MEMORY` in the layer if the clipping could not be rebuilt.

**BEHAVIOR**

It is folded together with what the layer can actually see, which only
this library knows. While `BeginUpdate` is on, it narrows the damage
being drawn through as well, and stays when `EndUpdate` ends the
update.

**CONTEXT**

- Waits: yes, while another task holds the layer.
- Interrupts: no. It may wait.
- Locks: no spinlock may be held: it waits for a lock.
- Process: a Task will do.

**OWNERSHIP**

The region stays the caller's and is only read. It must not be disposed
of or changed while it is installed.

**BUGS**

None known.

**SEE ALSO**

`BeginUpdate`, `EndUpdate`

**EXAMPLES**

```zig
const old = lb.InstallClipRegion(layer, inner);
defer _ = lb.InstallClipRegion(layer, old);
```

## InstallLayerHook

Changes what paints a part of a layer that has nothing in it yet.

**SYNOPSIS**

```zig
fn InstallLayerHook(lb: *LayersBase, layer: *Layer, hook: usize) usize
```

**SINCE**

0.1. LVO -108.

**INPUTS**

- `layer` - the layer.
- `hook` - a `*Hook`, or 0 for the layer's own background pen, or
  `LAYERS_NOBACKFILL` for nothing at all: what `LATAG_BackFill` takes.

**RESULT**

What was there before, to be put back or thrown away.

**BEHAVIOR**

It paints nothing by itself; it says what the next painting will use - a
layer made bigger, uncovered, or created after this. The layer's
RastPort carries it too, so anything handed the RastPort alone paints
the ground the same way.

A layer with no buffer (`LATAG_NoBuffer`) is nothing but what its
backfill paints, so it is shown again at once, painted by the new one -
how a screen's ground takes new pens, with the same hook installed
again. It cannot show nothing: `LAYERS_NOBACKFILL` is its background
pen instead, and 0 is what is given back for it after.

**CONTEXT**

- Waits: for a layer with no buffer, while another task holds any of
  the display's layers; otherwise no.
- Interrupts: no.
- Locks: none needed; for a layer with no buffer, every layer of the
  display, taken here.
- Process: a Task will do.

**OWNERSHIP**

The hook stays the caller's and must outlive its use by the layer.

**BUGS**

None known.

**SEE ALSO**

`DoHookClipRects`, `CreateLayerTagList`

**EXAMPLES**

```zig
const old = lb.InstallLayerHook(layer, @intFromPtr(&pattern_hook));
```

## LayersErrorText

Says what an `LERR_` code means, in words.

**SYNOPSIS**

```zig
fn LayersErrorText(_: *LayersBase, code: i32) [*:0]const u8
```

**SINCE**

0.1. LVO -116.

**INPUTS**

- `code` - an `LERR_` code, as `LATAG_ErrorPtr` or `LATAG_GetLastError`
  gives it.

**RESULT**

The text, which is the library's and not the caller's, so a program
built against an older SDK still prints something true about a code
that arrived after it. A code the library does not know is "unknown
error" rather than null, so the answer can be printed unchecked.

**BEHAVIOR**

A table of the codes the library returns.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The text is read-only and lives as long as the
library.

**BUGS**

None known.

**SEE ALSO**

`CreateLayerTagList`, `GetLayerAttrs`

**EXAMPLES**

```zig
print("layer: %s\n", .{lb.LayersErrorText(err)});
```

## LockLayer

Holds one layer still.

**SYNOPSIS**

```zig
fn LockLayer(lb: *LayersBase, layer: *Layer) void
```

**SINCE**

0.1. LVO -68.

**INPUTS**

- `layer` - the layer.

**RESULT**

Nothing.

**BEHAVIOR**

Its clipping cannot change while it is held, so a drawing call cannot
have the ground move under it. It nests: the same task may take it again
and must let it go as often.

**CONTEXT**

- Waits: yes, while another task holds it.
- Interrupts: no. It waits.
- Locks: no spinlock may be held: it waits.
- Process: a Task will do.

**OWNERSHIP**

The caller holds the layer until `UnlockLayer`.

**NOTES**

Every drawing call through the layer's RastPort holds it by itself for
as long as that call draws - the RastPort carries it, as `RPTAG_Lock` -
so no retile frees the clipping, nor a size change the buffer, under
one call. A task holds it across several calls that belong together:
the layer neither moves nor changes size between them, and what they
draw goes to the display at once, never half done.

Be brief: anything that would move or resize the layer waits for it.

**BUGS**

None known.

**SEE ALSO**

`UnlockLayer`, `LockLayers`

**EXAMPLES**

```zig
lb.LockLayer(layer);
defer lb.UnlockLayer(layer);
gb.RectFill(rp, &area);
```

## LockLayerInfo

Holds the list of layers still: which there are, and in what order.

**SYNOPSIS**

```zig
fn LockLayerInfo(lb: *LayersBase, info: *LayerInfo) void
```

**SINCE**

0.1. LVO -84.

**INPUTS**

- `info` - the display's layers.

**RESULT**

Nothing.

**BEHAVIOR**

What it protects is the order, not any one layer's pixels. Anything
walking the layers - `WhichLayer` over several points, say - wants it.
It nests.

**CONTEXT**

- Waits: yes, while another task holds it.
- Interrupts: no. It waits.
- Locks: no spinlock may be held: it waits.
- Process: a Task will do.

**OWNERSHIP**

The caller holds the list until `UnlockLayerInfo`.

**BUGS**

None known.

**SEE ALSO**

`UnlockLayerInfo`, `LockLayers`

**EXAMPLES**

```zig
lb.LockLayerInfo(info);
defer lb.UnlockLayerInfo(info);
```

## LockLayers

Holds every layer of a display still.

**SYNOPSIS**

```zig
fn LockLayers(lb: *LayersBase, info: *LayerInfo) void
```

**SINCE**

0.1. LVO -76.

**INPUTS**

- `info` - the display's layers.

**RESULT**

Nothing.

**BEHAVIOR**

The list is taken first, then all of the layers at once. Taking them one
at a time would let two callers going opposite ways each hold what the
other waits for; one call over the whole list cannot. A layer made while
they are held is held as well. It nests.

**CONTEXT**

- Waits: yes, while another task holds the list or a layer.
- Interrupts: no. It waits.
- Locks: no spinlock may be held: it waits.
- Process: a Task will do.

**OWNERSHIP**

The caller holds the list and every layer until `UnlockLayers`.

**BUGS**

None known.

**SEE ALSO**

`UnlockLayers`, `LockLayer`, `LockLayerInfo`

**EXAMPLES**

```zig
lb.LockLayers(info);
defer lb.UnlockLayers(info);
```

## MoveLayer

Moves a layer.

**SYNOPSIS**

```zig
fn MoveLayer(lb: *LayersBase, layer: *Layer, dx: i32, dy: i32) bool
```

**SINCE**

0.1. LVO -92.

**INPUTS**

- `layer` - the layer.
- `dx` - how far across, in the display's coordinates.
- `dy` - how far down.

**RESULT**

True, or false with the reason in the layer: `LERR_BAD_BOUNDS` or
`LERR_NO_MEMORY`, as for `MoveSizeLayer`.

**BEHAVIOR**

`MoveSizeLayer` with no change of size. A simple layer carries the
pixels that stay visible and is owed the rest; a smart layer is owed
nothing.

**CONTEXT**

- Waits: yes, while another task holds the display's layers.
- Interrupts: no. It may wait, it allocates, and it draws.
- Locks: no spinlock may be held: it waits for locks.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated that outlives the call.

**BUGS**

None known.

**SEE ALSO**

`MoveSizeLayer`, `SizeLayer`

**EXAMPLES**

```zig
_ = lb.MoveLayer(layer, 16, -8);
```

## MoveLayerInFrontOf

Puts one layer directly in front of another.

**SYNOPSIS**

```zig
fn MoveLayerInFrontOf(lb: *LayersBase, layer: *Layer, other: *Layer) bool
```

**SINCE**

0.1. LVO -44.

**INPUTS**

- `layer` - the layer to move.
- `other` - the layer it goes in front of. Both are of one LayerInfo.

**RESULT**

True, or false with `LERR_NO_MEMORY` in the layer if the tiling could
not be worked out. A layer put in front of itself stays and answers
true.

**BEHAVIOR**

What it now covers is lost to those layers, and what it uncovers is
given back to them - as damage for a simple layer, out of its keeping
for a smart or super one.

**CONTEXT**

- Waits: yes, while another task holds the display's layers.
- Interrupts: no. It may wait, and it allocates.
- Locks: no spinlock may be held: it waits for locks.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated that outlives the call.

**BUGS**

None known.

**SEE ALSO**

`UpfrontLayer`, `BehindLayer`

**EXAMPLES**

```zig
_ = lb.MoveLayerInFrontOf(dialog, parent);
```

## MoveSizeLayer

Moves a layer and changes its size together.

**SYNOPSIS**

```zig
fn MoveSizeLayer(lb: *LayersBase, layer: *Layer, dx: i32, dy: i32, dw: i32, dh: i32) bool
```

**SINCE**

0.1. LVO -100.

**INPUTS**

- `layer` - the layer.
- `dx` - how far its top-left moves across, in the display's coordinates.
- `dy` - how far it moves down.
- `dw` - how much wider it gets; negative makes it narrower.
- `dh` - how much taller it gets; negative makes it shorter.

**RESULT**

True, or false with the reason in the layer: `LERR_BAD_BOUNDS` if it
would be left with nothing in it, `LERR_NO_MEMORY` if the tiling could
not be worked out. All four 0 does nothing and answers true.

**BEHAVIOR**

One retile and one pass over the pixels, where a move and then a resize
would be two of each and would put the layer somewhere it was never
asked to be in between. A layer draws at its own corner, so nothing it
has drawn moves in its own coordinates. A simple layer keeps the pixels
that are visible before and after - they are copied across the display -
and is owed the rest as damage; a smart layer is owed nothing. What a
growing layer gains has never held anything and is painted with its
backfill.

Every layer made to move with this one (`LATAG_MovesWith`) moves and
sizes by the same amounts in the same pass. Where one of them covered
another before, it covers it after, so none is uncovered by another on
the way and none owes a redraw for it.

In a composed LayerInfo every layer has all of its pixels in its own
buffer, so none is owed anything for the move, a smart layer as little
as a simple one: where each was and where each is are copied on to the
display again. One that changes size takes a buffer of the new size
with as much of the old as fits; what it gains is painted, and a simple
layer is owed it as damage. Its buffer stays the one its RastPort
draws into, so a batch open on it (graphics.library's `BeginDraw`)
goes on across the size - and then the display goes on showing the
layer as it was until the batch's last `EndDraw`, which shows the new
size with what was drawn at it: all of the move, where the layer was
and its shadow too, when the task ending the batch holds the display's
layers (`LockLayers`); otherwise the layer, and the rest when the
layers are next let go of.

**CONTEXT**

- Waits: yes, while another task holds the display's layers.
- Interrupts: no. It may wait, it allocates, and it draws.
- Locks: no spinlock may be held: it waits for locks.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated that outlives the call.

**BUGS**

None known.

**SEE ALSO**

`MoveLayer`, `SizeLayer`

**EXAMPLES**

```zig
_ = lb.MoveSizeLayer(layer, 10, 0, 40, 20);
```

## NewLayerInfo

Makes the LayerInfo of one display, with no layers on it yet.

**SYNOPSIS**

```zig
fn NewLayerInfo(lb: *LayersBase, rp: *graphics.RastPort) ?*LayerInfo
```

**SINCE**

0.1. LVO -20.

**INPUTS**

- `rp` - the RastPort the display is drawn on, as `CreateRastPortTagList`
  answers it with no tags. It says how big the display is and where its
  pixels are. It is read, not taken over.

**RESULT**

The LayerInfo, or null: no memory, or nothing behind `rp` to draw on -
which is what a machine with no display gives.

**BEHAVIOR**

`NewLayerInfoTagList` with no tags: the layers share the display's
buffer.

**CONTEXT**

- Waits: no.
- Interrupts: no. It allocates.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The caller owns the LayerInfo until `DisposeLayerInfo`, which also takes
away every layer still in it. `rp` stays the caller's.

**BUGS**

None known.

**SEE ALSO**

`NewLayerInfoTagList`, `DisposeLayerInfo`, `CreateLayerTagList`

**EXAMPLES**

```zig
const info = lb.NewLayerInfo(screen_rp) orelse return error.NoDisplay;
defer lb.DisposeLayerInfo(info);
```

## NewLayerInfoTagList

Makes the LayerInfo of one display, with no layers on it yet, the way the tags say.

**SYNOPSIS**

```zig
fn NewLayerInfoTagList(lb: *LayersBase, rp: *graphics.RastPort, tags: ?[*]const TagItem) ?*LayerInfo
```

**SINCE**

0.6. LVO -124.

**INPUTS**

- `rp` - the RastPort the display is drawn on, as `CreateRastPortTagList`
  answers it with no tags. It says how big the display is and where its
  pixels are. It is read, not taken over.
- `tags` - `LATAG_Compose`, or null for none.

**RESULT**

The LayerInfo, or null: no memory, or nothing behind `rp` to draw on -
which is what a machine with no display gives.

**BEHAVIOR**

Everything about the display comes out of the RastPort, so the library
never reaches past graphics.library to ask what the machine has. The
LayerInfo keeps a RastPort of its own on the same buffer, for putting a
covered piece of a layer back, and a memory pool for the clip targets a
retile makes by the hundred.

With `LATAG_Compose` each layer made in it draws into a buffer of its
own, the whole of the layer, and what of it can be seen is copied on
to the display as it is drawn and as the layers move. That needs a
display that is a board's buffer, so that the layers' buffers can be
the board's too and its engine draws in them; on plain memory, and on
a machine the composing is not built for (the 32-bit ones), the tag is
passed over and the layers share the display's buffer.

**CONTEXT**

- Waits: no.
- Interrupts: no. It allocates.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The caller owns the LayerInfo until `DisposeLayerInfo`, which also takes
away every layer still in it. `rp` and the tags stay the caller's.

**BUGS**

None known.

**SEE ALSO**

`NewLayerInfo`, `DisposeLayerInfo`, `CreateLayerTagList`

**EXAMPLES**

```zig
const composed = [_]TagItem{ .{ .tag = layers.LATAG_Compose, .data = 1 }, .{} };
const info = lb.NewLayerInfoTagList(screen_rp, &composed) orelse return error.NoDisplay;
defer lb.DisposeLayerInfo(info);
```

## RefillLayer

Paints part of a layer again with its backfill.

**SYNOPSIS**

```zig
fn RefillLayer(lb: *LayersBase, layer: *Layer, area: *const graphics.Rect) void
```

**SINCE**

0.13. LVO -136.

**INPUTS**

- `layer` - the layer.
- `area` - what to paint, in the **layer's** coordinates.

**BEHAVIOR**

For a program whose backfill hook paints what it shows - a desktop's
ground with its icons on it - and which has changed what the hook
paints in `area`. The area is cut to the layer.

A layer with no buffer (`LATAG_NoBuffer`) is shown again over the
area: its hook paints it where it can be seen, and whatever is in front
of it - a shadow, a window seen through - is laid over that as always.
Any other layer has the hook called through its RastPort, as when it
is uncovered: into its buffer when it is composed, which is then
shown; on the display where it can be seen when it is not, and into
what it keeps of its covered parts when it is a smart one.

Nothing is painted with `LAYERS_NOBACKFILL`; with no hook, the layer's
background pen.

**CONTEXT**

- Waits: yes, while another task holds the layer - for a layer with no
  buffer, any layer of its display.
- Interrupts: no. It may wait.
- Locks: the layer, or for a layer with no buffer every layer of the
  display, taken here. Never called from a backfill hook, nor while
  holding anything such a hook waits for: the hook runs with the
  layers held, on whichever task shows the layer.
- Process: a Task will do.

**OWNERSHIP**

`area` stays the caller's and is only read.

**BUGS**

None known.

**SEE ALSO**

`InstallLayerHook`, `DamageLayer`, `CreateLayerTagList` (`LATAG_NoBuffer`)

**EXAMPLES**

```zig
// An icon picked: the hook paints it on its plate from now on.
lb.RefillLayer(ground, &icon_box);
```

## RehomeLayerInfo

Puts every layer of a display on another display.

**SYNOPSIS**

```zig
fn RehomeLayerInfo(lb: *LayersBase, info: *LayerInfo, rp: *graphics.RastPort) bool
```

**SINCE**

0.19. LVO -152.

**INPUTS**

- `info` - the LayerInfo.
- `rp` - a RastPort on the new display, as `NewLayerInfo` takes one:
  it says how big the display is and where its pixels are.

**RESULT**

True. False, with the LayerInfo as it was, for a display of no size,
one in another pixel format than the old one, and - composed - one
with no board's buffer behind it, or without memory for what a layer
with no buffer paints through (`LATAG_NoBuffer`), or a board that
takes no layer's buffer (rtg.library's `RehomeBitMap`).

**BEHAVIOR**

The layers stay where they are, in the display's coordinates, in
their order and at their sizes; what of a layer is off the new
display is off it, as with any layer that hangs over an edge. What
each shows and keeps comes along, and each layer's RastPort draws on
the new display from then on (graphics.library's `SetRPAttrs`,
`RPTAG_BitMap`), its clip cut to it:

- Sharing the display, every layer's pixels are kept as a covered
  part of it is - a smart layer's in its keeping, a super layer's in
  its bitmap - and put back where it can be seen on the new display.
  A simple layer keeps nothing: what it can see there is painted by
  its backfill and owed to it (`LAYERREFRESH`), as when a layer is
  uncovered.
- Composed, each layer's buffer goes to the new display's board as
  it is, a layer with no buffer paints through the new display's
  memory, and the new display is composed again, all of it. Nothing
  is owed.

What no layer covers on the new display is left as it is: the one
who made the display covers it with a layer (a screen's ground).
A batch of drawing open on the old display (graphics.library's
`BeginDraw`) is handed on there, and goes on on the new one.

**CONTEXT**

- Waits: for every layer (`LockLayers`), which it holds throughout.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The old display stays its owner's, and once this answers true this
library draws on it no more: it may go. `rp` stays the caller's; its
buffer must last as long as the LayerInfo is on it.

**NOTES**

- A layer that has no memory to keep its pixels in is owed them
  instead (`LAYERREFRESH`), and the layers move all the same.
- The pixel formats must be the same: what is kept, and a composed
  layer's buffer, is in the old display's format.

**BUGS**

None known.

**SEE ALSO**

`NewLayerInfo`, `NewLayerInfoTagList`, `LockLayers`,
graphics.library's `SetRPAttrs`, rtg.library's `RehomeBitMap`

**EXAMPLES**

```zig
// A screen's display made again in another buffer: the screen's
// RastPort put on it first, then its layers.
const on_new = [_]TagItem{ .{ .tag = graphics.RPTAG_BitMap, .data = @intFromPtr(fresh) }, .{} };
gb.SetRPAttrs(screen_rp, &on_new);
if (!lb.RehomeLayerInfo(info, screen_rp)) return error.NotMoved;
rb.FreeBitMap(old);
```

## ScrollLayer

Moves the window a `LAYERSUPER` layer shows of its own bitmap.

**SYNOPSIS**

```zig
fn ScrollLayer(lb: *LayersBase, layer: *Layer, dx: i32, dy: i32) bool
```

**SINCE**

0.1. LVO -104.

**INPUTS**

- `layer` - a layer made with `LAYERSUPER`.
- `dx` - how far across the bitmap; positive shows more of the right.
- `dy` - how far down; positive shows more of the bottom.

**RESULT**

True, or false with the reason in the layer: `LERR_NO_SUPERBITMAP` for a
layer without a bitmap of its own, `LERR_NO_MEMORY` if the clipping
could not be worked out. Scrolling past the bitmap's edge stops at it,
which is not a failure.

**BEHAVIOR**

What is on the display is put back into the bitmap first: while a part
of the layer is visible its pixels are on the display and the bitmap
does not have them, so scrolling without that would lose whatever was
drawn while it showed. Then the window moves, and the part it has moved
on to is copied out of the bitmap. In a composed LayerInfo the bitmap
has every pixel already, and what shows is copied out of it afresh.

**CONTEXT**

- Waits: yes, while another task holds the layer.
- Interrupts: no. It may wait, it allocates, and it draws.
- Locks: no spinlock may be held: it waits for a lock.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated that outlives the call. The bitmap stays the
caller's.

**BUGS**

None known.

**SEE ALSO**

`CreateLayerTagList`, `GetLayerAttrs`

**EXAMPLES**

```zig
_ = lb.ScrollLayer(layer, 0, 16);
```

## SetLayerAttrsTagList

Changes what a composed layer looks like.

**SYNOPSIS**

```zig
fn SetLayerAttrsTagList(lb: *LayersBase, layer: *Layer, tags: ?[*]const TagItem) bool
```

**SINCE**

0.8. LVO -132.

**INPUTS**

- `layer` - the layer.
- `tags` - any of `LATAG_Corners`, `LATAG_Shadow`, `LATAG_Opacity` and
  `LATAG_Ghost`, as `CreateLayerTagList` takes them. The last two are
  set on the layers that move with it (`LATAG_MovesWith`) too: a
  window's inside comes and goes with its border.

**RESULT**

True when the layer is as asked. False for a layer that is not
composed, which has none of them, and without the memory for a
shadow's picture or the tiling: then the layer has no shadow, and
`LERR_NO_MEMORY` in it.

**BEHAVIOR**

The display is shown again wherever the layer and its shadow were and
are: a layer seen through laid over what is behind it at its new
opacity, what it uncovers or covers anew copied. A tag not given
leaves that as it was, and one this library does not know is ignored.
A layer with no buffer (`LATAG_NoBuffer`) is always opaque: its
`LATAG_Opacity` is ignored. Set once a frame, it is how a layer fades in or out: from 0 to 255 as
it comes, the other way round as it goes, a ghost (`LATAG_Ghost`) so
that nothing is meant for it meanwhile, then deleted.

**CONTEXT**

- Waits: yes, while another task holds any of the display's layers.
- Interrupts: no. It may wait, and it allocates.
- Locks: every layer of the display, taken here; no spinlock may be
  held.
- Process: a Task will do.

**OWNERSHIP**

A shadow's picture is the LayerInfo's, kept for every layer that has
a shadow of that size until the LayerInfo goes.

**BUGS**

None known.

**SEE ALSO**

`CreateLayerTagList`, `GetLayerAttrs`

**EXAMPLES**

```zig
// One step of a window fading in.
const step = [_]TagItem{ .{ .tag = layers.LATAG_Opacity, .data = value }, .{} };
_ = lb.SetLayerAttrsTagList(layer, &step);
```

## ShowLayer

Puts a hidden layer back into what is shown.

**SYNOPSIS**

```zig
fn ShowLayer(lb: *LayersBase, layer: *Layer) bool
```

**SINCE**

0.15. LVO -144.

**INPUTS**

- `layer` - the layer.

**RESULT**

True, or false with `LERR_NO_MEMORY` in the layer if the tiling could
not be worked out. A layer that was not hidden answers true.

**BEHAVIOR**

It is seen again where it was and as far in front as it was: it covers
what it covered, and what it covers loses those pixels as it would to
any other layer coming in front. Its own pixels come back from where
its kind keeps them - its buffer when it is composed, its keeping when
it is smart or super. A simple layer is owed all of itself as damage,
`LAYERREFRESH` is set and its program is told (`IDCMP_REFRESHWINDOW`,
where intuition owns the layer).

**CONTEXT**

- Waits: yes, while another task holds the display's layers.
- Interrupts: no. It may wait, and it allocates.
- Locks: no spinlock may be held: it waits for locks.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated that outlives the call.

**BUGS**

None known.

**SEE ALSO**

`HideLayer`, `BeginUpdate`

**EXAMPLES**

```zig
_ = lb.ShowLayer(layer);
```

## ShowLayerPicture

Shows a picture over part of a composed layer, in place of what the layer holds there.

**SYNOPSIS**

```zig
fn ShowLayerPicture(lb: *LayersBase, layer: *Layer, picture: ?*const rtg.Surface, area: ?*const graphics.Rect) bool
```

**SINCE**

0.7. LVO -128.

**INPUTS**

- `layer` - the layer.
- `picture` - the picture, in the display's pixels; null to stop
  showing one.
- `area` - where in the layer, in the **layer's** coordinates; the
  picture's top-left lands on the area's. Cut to the picture's size.
  Unused with no picture.

**RESULT**

True when the picture is shown, or with null when none is any longer.
False, and nothing shown, for a layer that is not composed
(`LATAG_GetComposed`), a super layer, a picture not in the display's
pixels, or an area it does not reach.

**BEHAVIOR**

What of the area can be seen is copied from the picture on to the
display at once, and again whenever that part of the layer is shown -
uncovered, moved, brought forward - for as long as the picture is
shown. Nothing is copied into the layer: what is drawn into the layer
under the area goes into its buffer and stays hidden under the
picture. Another picture, or another area, takes the place of the one
before. Null puts the picture shown until then into the layer's
buffer, where it stays: the display shows the same, now from the
layer.

**CONTEXT**

- Waits: yes, while another task holds the layer.
- Interrupts: no. It may wait.
- Locks: the layer's, taken here; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The picture stays the caller's, and is read by whichever task shows
the layer for as long as it is shown: it is not to be drawn into while
it is, and not to be freed before this has been called with null, or
the layer has been deleted. `area` is only read.

**NOTES**

- A picture drawn into while it is shown can be copied to the display
  half drawn. A swapchain shows one picture while the next is drawn in
  another.

**BUGS**

None known.

**SEE ALSO**

`GetLayerAttrs` (`LATAG_GetComposed`), `NewLayerInfoTagList`
(`LATAG_Compose`)

**EXAMPLES**

```zig
// The next image of a swapchain shown inside the window's border,
// then, as the swapchain goes, left in the window.
const inside = graphics.Rect{ .min_x = left, .min_y = top, .max_x = left + width, .max_y = top + height };
if (!lb.ShowLayerPicture(layer, &image, &inside)) copyIntoWindow(&image);
// ...
_ = lb.ShowLayerPicture(layer, null, null);
```

## SizeLayer

Changes a layer's size, its top-left staying where it is.

**SYNOPSIS**

```zig
fn SizeLayer(lb: *LayersBase, layer: *Layer, dw: i32, dh: i32) bool
```

**SINCE**

0.1. LVO -96.

**INPUTS**

- `layer` - the layer.
- `dw` - how much wider; negative makes it narrower.
- `dh` - how much taller; negative makes it shorter.

**RESULT**

True, or false with the reason in the layer: `LERR_BAD_BOUNDS` or
`LERR_NO_MEMORY`, as for `MoveSizeLayer`.

**BEHAVIOR**

`MoveSizeLayer` without moving. What is still inside the layer is kept;
what it gains has nothing in it, so a simple layer is owed it as damage
and a smart one has it painted.

**CONTEXT**

- Waits: yes, while another task holds the display's layers.
- Interrupts: no. It may wait, it allocates, and it draws.
- Locks: no spinlock may be held: it waits for locks.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated that outlives the call.

**BUGS**

None known.

**SEE ALSO**

`MoveSizeLayer`, `MoveLayer`

**EXAMPLES**

```zig
_ = lb.SizeLayer(layer, 100, 50);
```

## UnlockLayer

Lets a layer go again.

**SYNOPSIS**

```zig
fn UnlockLayer(lb: *LayersBase, layer: *Layer) void
```

**SINCE**

0.1. LVO -72.

**INPUTS**

- `layer` - a layer the caller holds.

**RESULT**

Nothing.

**BEHAVIOR**

One `LockLayer` given back; the layer is free when every one has been.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: the task that took it.

**OWNERSHIP**

The caller no longer holds it.

**BUGS**

None known.

**SEE ALSO**

`LockLayer`

**EXAMPLES**

```zig
lb.UnlockLayer(layer);
```

## UnlockLayerInfo

Lets the list of layers go again.

**SYNOPSIS**

```zig
fn UnlockLayerInfo(lb: *LayersBase, info: *LayerInfo) void
```

**SINCE**

0.1. LVO -88.

**INPUTS**

- `info` - the display's layers, held with `LockLayerInfo`.

**RESULT**

Nothing.

**BEHAVIOR**

One `LockLayerInfo` given back.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: the task that took it.

**OWNERSHIP**

The caller no longer holds it.

**BUGS**

None known.

**SEE ALSO**

`LockLayerInfo`

**EXAMPLES**

```zig
lb.UnlockLayerInfo(info);
```

## UnlockLayers

Lets every layer of a display go again.

**SYNOPSIS**

```zig
fn UnlockLayers(lb: *LayersBase, info: *LayerInfo) void
```

**SINCE**

0.1. LVO -80.

**INPUTS**

- `info` - the display's layers, held with `LockLayers`.

**RESULT**

Nothing.

**BEHAVIOR**

The layers first, then the list: the reverse of `LockLayers`.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: the task that took them.

**OWNERSHIP**

The caller no longer holds them.

**BUGS**

None known.

**SEE ALSO**

`LockLayers`

**EXAMPLES**

```zig
lb.UnlockLayers(info);
```

## UpfrontLayer

Puts a layer in front of every other one.

**SYNOPSIS**

```zig
fn UpfrontLayer(lb: *LayersBase, layer: *Layer) bool
```

**SINCE**

0.1. LVO -36.

**INPUTS**

- `layer` - the layer.

**RESULT**

True, or false with `LERR_NO_MEMORY` in the layer if the tiling could
not be worked out - the layer has still moved, and what each layer can
see may be out of date.

**BEHAVIOR**

What it now covers is lost to those layers, and what it uncovers is
given back to them - as damage for a simple layer, out of its keeping
for a smart or super one. A backdrop layer stays behind every ordinary one.

**CONTEXT**

- Waits: yes, while another task holds the display's layers.
- Interrupts: no. It may wait, and it allocates.
- Locks: no spinlock may be held: it waits for locks.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated that outlives the call.

**BUGS**

None known.

**SEE ALSO**

`BehindLayer`, `MoveLayerInFrontOf`

**EXAMPLES**

```zig
_ = lb.UpfrontLayer(layer);
```

## WhichLayer

Tells which layer a point of the display is in.

**SYNOPSIS**

```zig
fn WhichLayer(lb: *LayersBase, info: *LayerInfo, x: i32, y: i32) ?*Layer
```

**SINCE**

0.1. LVO -48.

**INPUTS**

- `info` - the display's layers.
- `x` - the point's column, in the display's coordinates.
- `y` - its row.

**RESULT**

The frontmost layer that can be seen at the point, or null if none can.

**BEHAVIOR**

Front to back, by what each layer can **see** rather than by what its
rectangle covers - so the answer is the layer that would be drawn on
there. A point no layer can see is nobody's, which is not the same as
the rectangles' answer for a layer hanging off the display. A ghost
(`LATAG_Ghost`) is passed over: a point on it is the first layer's
behind it whose shape holds it. A round corner (`LATAG_Corners`) is
not the layer's.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken, though the list must not change meanwhile:
  `LockLayerInfo` is how to be sure.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The layer stays the library's.

**BUGS**

None known.

**SEE ALSO**

`LockLayerInfo`

**EXAMPLES**

```zig
lb.LockLayerInfo(info);
defer lb.UnlockLayerInfo(info);
const hit = lb.WhichLayer(info, mouse_x, mouse_y);
```
