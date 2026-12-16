# diskfont.library

diskfont.library's functions: fonts from FONTS:, any size of them,
and since 1.4 a family's outline itself. A font opened here is closed
with graphics' CloseFont. Open it with
OpenLibrary("diskfont.library", 1).

Generated from the source by `./zig build autodoc`.

## Index

- [AddFontData](#addfontdata) - A font from memory, added for `DFA_FontData` to name in place of a family's files.
- [AvailFonts](#availfonts) - Every font in memory and in FONTS:, described.
- [CloseOutlineFont](#closeoutlinefont) - What OpenOutlineFont gave, given back.
- [DisposeFontContents](#disposefontcontents) - Frees what NewFontContents made.
- [FallbackFamily](#fallbackfamily) - A family a character is looked for in that a font has no glyph for: one of those `font.prefs` names under FALLBACK.
- [FindFamily](#findfamily) - The family a name stands for: what its fonts call themselves, or its contents file's name.
- [GenericFamily](#genericfamily) - The family a generic family is.
- [NewFontContents](#newfontcontents) - A family's contents file, made from its directory.
- [NewScaledDiskFont](#newscaleddiskfont) - A font of another height, made from one there is.
- [OpenDiskFont](#opendiskfont) - The nearest font to what is asked for, loaded or scaled as needed.
- [OpenOutlineFont](#openoutlinefont) - A family's outline, for drawing it at any size and angle with truetype.library.
- [OpenOutlineFontTagList](#openoutlinefonttaglist) - A family's outline in the face nearest the weight, width and slant asked.
- [RemFontData](#remfontdata) - What `AddFontData` added, removed: freed with the last font made of it.

## AddFontData

A font from memory, added for `DFA_FontData` to name in place of a family's files.

**SYNOPSIS**

```zig
fn AddFontData(dfb: *DiskfontBase, data: [*]const u8, length: u32, tags: ?[*]const utility.TagItem) ?*diskfont.FontData
```

**SINCE**

1.19. LVO -64.

**INPUTS**

- `data` - the font's file as it came: TrueType, OpenType (`OTTO`),
  a collection (`ttcf`), WOFF or WOFF2.
- `length` - its length in bytes.
- `tags` - none are read yet; null.

**RESULT**

The font, for `DFA_FontData` in the tags of `OpenDiskFont` and
`OpenOutlineFontTagList`; null for bytes of none of the five kinds,
a file that is not sound or whose first font truetype.library does
not open, one that unpacks past 64 MiB, or without the memory or the
libraries it takes.

**BEHAVIOR**

The library keeps a copy of the file, in memory of the system's: a
TrueType or OpenType file and a collection as they are; a WOFF file
with each table unpacked by zlib where it was packed; a WOFF2 file's
stream unpacked by Brotli and its transformed tables written out
again - the glyphs of a transformed `glyf` as TrueType glyphs with
`loca` made for them, a transformed `hmtx` with the side bearings it
left out read from the glyphs' boxes -, a collection of WOFF2 as a
collection. compression.library unpacks them (1.2 for Brotli),
opened with the first such font and kept. A file's metadata and its
private block are not read. The first font of the file is opened
once, to know it is one; a collection is taken as its first font.

A font named by `DFA_FontData` is the one face there is: no family
is read, and the face is the font moved on its axes to the weight and
width asked, as a family's face is. The sizes and the outlines made
of it read the copy in place.

**CONTEXT**

- Waits: yes: for another task loading a font, and while
  truetype.library and compression.library are loaded the first
  time.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Process, the first time, for the libraries; a Task will
  do after.

**OWNERSHIP**

`data` is the caller's again when the call returns. The font is the
library's; the caller gives it back with `RemFontData`, once and only
once.

**NOTES**

Of what was removed, what nobody holds is freed at each call.

**BUGS**

A font of a collection other than the first cannot be named. On a
machine of 32 bits compression.library has no Brotli (it keeps the
dictionary on 64 bits only), and a WOFF2 font is not added.

**SEE ALSO**

`RemFontData`, `OpenDiskFont`, `OpenOutlineFontTagList`

**EXAMPLES**

```zig
const font = dfb.AddFontData(bytes.ptr, @intCast(bytes.len), null) orelse return error.NotAFont;
defer dfb.RemFontData(font);
const tags = [_]utility.TagItem{
    .{ .tag = diskfont.DFA_FontData, .data = @intFromPtr(font) },
    .{ .tag = diskfont.DFA_Em, .data = 16 * 64 },
    .{ .tag = utility.TAG_DONE, .data = 0 },
};
const size = dfb.OpenDiskFont(&.{ .name = "Page Sans", .y_size = 16, .tags = &tags }) orelse return;
defer gb.CloseFont(size);
```

## AvailFonts

Every font in memory and in FONTS:, described.

**SYNOPSIS**

```zig
fn AvailFonts(dfb: *DiskfontBase, buffer: *anyopaque, buffer_size: u32, flags: u32) u32
```

**SINCE**

1.0. LVO -24.

**INPUTS**

- `buffer` - where the answer goes, four-byte aligned.
- `buffer_size` - how many bytes it has.
- `flags` - where to look: `AFF_MEMORY` for the fonts on graphics'
  list, `AFF_DISK` for every size every contents file in `FONTS:`
  lists, `AFF_SCALED` to count memory fonts made by scaling as well.

**RESULT**

0 when everything fitted: the buffer holds an `AvailFontsHeader`, its
`count` `AvailFonts` entries (`diskfont.availEntries`), and the names
they point at. Otherwise
how many bytes more it needed; the buffer is then not filled, and a
caller tries again with that much more.

**BEHAVIOR**

Each entry is the `TextAttr` that opens the font - with `OpenFont` for
one in memory, `OpenDiskFont` for one on a disk - and where it was:
`AFF_MEMORY`, `AFF_MEMORY | AFF_SCALED`, `AFF_DISK`, or
`AFF_DISK | AFF_SCALABLE` with a height of 0 for an outline, which
comes at any height - one entry for each style the family lists an
outline in, as a variable font does. A font loaded
from a disk is listed under both, once for each place. A disk entry
says what its contents file says; whether the size file itself is
sound is only known when it is opened. Every directory of a `FONTS:`
assign of several is looked in.

**CONTEXT**

- Waits: yes: for the disk, and for graphics' font list.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Process, since it reads files.

**OWNERSHIP**

The buffer is the caller's; the names in it point into it.

**BUGS**

None known.

**SEE ALSO**

`OpenDiskFont`, `graphics.library/NextFont`

**EXAMPLES**

```zig
var size: u32 = 1024;
while (true) {
    const buffer = sys.AllocVec(size, exec.MEMF_ANY) orelse return;
    const more = dfb.AvailFonts(buffer, size, diskfont.AFF_MEMORY | diskfont.AFF_DISK);
    if (more == 0) break use(buffer);
    sys.FreeVec(buffer);
    size += more;
}
```

## CloseOutlineFont

What OpenOutlineFont gave, given back.

**SYNOPSIS**

```zig
fn CloseOutlineFont(dfb: *DiskfontBase, font: ?*diskfont.OutlineFont) void
```

**SINCE**

1.4. LVO -44.

**INPUTS**

- `font` - what `OpenOutlineFont` answered, or null.

**RESULT**

Nothing.

**BEHAVIOR**

One holder fewer; null does nothing. The last one's close leaves the
outline loaded, for the next to ask for it, until memory runs short.

**CONTEXT**

- Waits: yes: for another task loading a font.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The outline is no longer the caller's to read.

**BUGS**

None known.

**SEE ALSO**

`OpenOutlineFont`

**EXAMPLES**

```zig
dfb.CloseOutlineFont(face);
```

## DisposeFontContents

Frees what NewFontContents made.

**SYNOPSIS**

```zig
fn DisposeFontContents(dfb: *DiskfontBase, contents: ?*fontfile.ContentsHeader) void
```

**SINCE**

1.0. LVO -32.

**INPUTS**

- `contents` - what `NewFontContents` answered, or null.

**RESULT**

Nothing.

**BEHAVIOR**

The image goes back to the system; null does nothing.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The image is gone; nothing may read it after.

**BUGS**

None known.

**SEE ALSO**

`NewFontContents`

**EXAMPLES**

```zig
dfb.DisposeFontContents(made);
```

## FallbackFamily

A family a character is looked for in that a font has no glyph for: one of those `font.prefs` names under FALLBACK.

**SYNOPSIS**

```zig
fn FallbackFamily(dfb: *DiskfontBase, index: u32, name: [*]u8, size: u32) bool
```

**SINCE**

1.16. LVO -48.

**INPUTS**

- `index` - which of them, from 0, in the list's order.
- `name` - where its name goes: "cjk-jp.font", a NUL after it.
- `size` - how many bytes `name` holds.

**RESULT**

True, the name in `name`. False past the end of the list, with no
list, or for a name and its NUL that `size` cannot hold; `name` is
then left as it was.

**BEHAVIOR**

The list is read from ENV:Sys/font.prefs again when `index` is 0, so
a program that walks it from the start has it as the prefs are now,
and then kept: the same list the fonts `OpenDiskFont` makes fall back
to, in the same order. A program that draws a family's outline itself -
`OpenOutlineFont` - looks for a character the family lacks in
these, one after another.

**CONTEXT**

- Waits: yes: for another task loading a font, and for the disk.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Process, since it reads a file.

**OWNERSHIP**

`name` is the caller's.

**BUGS**

None known.

**SEE ALSO**

`OpenOutlineFont`, `OpenDiskFont`

**EXAMPLES**

```zig
var family: [32]u8 = undefined;
var index: u32 = 0;
while (dfb.FallbackFamily(index, &family, family.len)) : (index += 1) {
    const face = dfb.OpenOutlineFont(@ptrCast(&family), sdk.graphics.FS_NORMAL) orelse continue;
    defer dfb.CloseOutlineFont(face);
    // Look for the character in face.outline.
}
```

## FindFamily

The family a name stands for: what its fonts call themselves, or its contents file's name.

**SYNOPSIS**

```zig
fn FindFamily(dfb: *DiskfontBase, name: [*:0]const u8, into: [*]u8, size: u32) bool
```

**SINCE**

1.16. LVO -52.

**INPUTS**

- `name` - the family as a document names it: "Noto Sans", "noto
  sans", or a contents file's name without ".font", "sans". UTF-8.
- `into` - where the family's contents file's name goes:
  "noto-sans.font", a NUL after it.
- `size` - how many bytes `into` holds.

**RESULT**

True, the name in `into`. False when FONTS: has no such family, or
for a name and its NUL that `size` cannot hold; `into` is then left
as it was.

**BEHAVIOR**

A family is found by the name its contents file says its fonts give
themselves - a TrueType or OpenType file's typographic family, as
`NewFontContents` reads it - compared without regard to the case of
ASCII letters. The faces of a family give the same name: of
several, the family that is no face of another one (`sans.font`
before `sans-bold.font`) is the answer, else the first found. Failing
that, a contents file of the name and ".font", in any case. Every
directory FONTS: is assigned to is looked in, in the assign's order.

The name answered is what `OpenOutlineFont`,
`OpenOutlineFontTagList` and `OpenDiskFont` take.

**CONTEXT**

- Waits: yes: for the disk.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Process, since it reads files.

**OWNERSHIP**

`name` and `into` are the caller's.

**NOTES**

It reads the header of every contents file in FONTS: each time; a
program that looks up the same names often keeps the answers.

**BUGS**

None known.

**SEE ALSO**

GenericFamily, OpenOutlineFontTagList, NewFontContents, AvailFonts

**EXAMPLES**

```zig
var family: [64]u8 = undefined;
if (dfb.FindFamily("Noto Sans", &family, family.len)) {
    const font = dfb.OpenOutlineFontTagList(@ptrCast(&family), null);
    defer dfb.CloseOutlineFont(font);
}
```

## GenericFamily

The family a generic family is.

**SYNOPSIS**

```zig
fn GenericFamily(dfb: *DiskfontBase, generic: u32, into: [*]u8, size: u32) bool
```

**SINCE**

1.16. LVO -56.

**INPUTS**

- `generic` - which: `GENERIC_SERIF`, `GENERIC_SANS`, `GENERIC_MONO`,
  `GENERIC_CURSIVE`, `GENERIC_FANTASY` or, since 1.23, `GENERIC_MATH`.
- `into` - where the family's name goes: "serif.font", a NUL after it.
- `size` - how many bytes `into` holds.

**RESULT**

True, the name in `into`. False for a `generic` that is none of
them, one font.prefs names no family for and that has no default,
or a name and its NUL that `size` cannot hold; `into` is then left as
it was.

**BEHAVIOR**

font.prefs names them under SERIF, SANS, MONO, CURSIVE, FANTASY and
MATH. One it leaves out - or all, with no file or a line that cannot
be read - is `serif.font`, `sans.font` and `mono.font` for the first
three, `math.font` for MATH, and none for CURSIVE and FANTASY. The
file is read at each call, so the answer is what the prefs say now.
Whether the family is in FONTS: is not looked at: the caller finds
that out by opening it - the 64-bit disks have `math.font`, STIX Two
Math, and an ESP32's has not.

**CONTEXT**

- Waits: yes: for the disk.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Process, since it reads a file.

**OWNERSHIP**

`into` is the caller's.

**BUGS**

None known.

**SEE ALSO**

FindFamily, FallbackFamily, OpenOutlineFontTagList

**EXAMPLES**

```zig
var family: [64]u8 = undefined;
if (dfb.GenericFamily(diskfont.GENERIC_CURSIVE, &family, family.len)) {
    // A handwriting font is set: draw in it.
}
```

## NewFontContents

A family's contents file, made from its directory.

**SYNOPSIS**

```zig
fn NewFontContents(dfb: *DiskfontBase, lock: ?*dos.FileLock, name: [*:0]const u8) ?*fontfile.ContentsHeader
```

**SINCE**

1.0, a file of outlines of up to 64 MiB since 1.12, a
variable font listed a style since 1.13, a collection as its first
font since 1.14, the family's name and each outline's weight and
width since 1.16. LVO -28.

**INPUTS**

- `lock` - the directory the family is in: `FONTS:`, or wherever its
  contents file is to go.
- `name` - the family's name, ending in ".font": "spleen.font". Its
  sizes are in the directory of that name without ".font".

**RESULT**

The contents file's image, sealed and ready to be written as
`<name>`; null if the name does not end in ".font" or is too long, the
directory cannot be read, it holds no font, or there is no memory.

**BEHAVIOR**

Every file in the family's directory that is a whole font - its image
checks and its sum is sound - becomes an entry: its path from `lock`
("spleen/16"), height, drawn styles, flags, kind and width, as its own
header says. A TrueType or OpenType file of one font becomes an
outline entry of the family, of height 0, in the styles the file
says it is drawn in - bold for a bold face - and a collection is
listed as its first font. Anything else there is
passed over, and so is a file that is too large: a size of more than
4 MiB, a file of outlines of more than 64 MiB or than there is
memory to read it into. The entries are in order of height. At most
64 entries are listed.

**The family's name** is the one its first file of outlines gives -
its typographic family, or its family where it gives none - and each
outline entry says how heavy and how wide it is drawn, as
truetype.library's `FontMetrics` says of the file at the entry's
place: what the family is found by and its faces chosen by
(`FindFamily`, `OpenOutlineFontTagList`). A family of sizes alone
has no name. truetype.library is opened for the first file of
outlines found; without it the entries say neither.

**A variable font becomes an entry for each style it has**: the
file's own, then with bold, with italic and with both, all naming
the one file, each with its place on the file's axes - the axes
away from their default, at most `fontfile.MAXFONTAXES` of them. A
style is at the place of the instance the file names for it
("Regular", "Bold", "Italic", "Bold Italic"; the first of a name).
Where the file names none, the place is made from what the axes
mean: regular is `wght` at 400, bold `wght` at 700, italic `ital`
at 1 or, without that axis, `slnt` at the end of its range away
from 0, each held to the axis' range; a style the axes cannot give
is left out and drawn by the soft styles (`fontfile.variableEntries`).
A variable font of more than 32 axes, or one truetype.library does
not open, is listed once, at its default. truetype.library is opened
for the first variable font found.

**CONTEXT**

- Waits: yes, for the disk.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Process, since it reads files.

**OWNERSHIP**

The image is the caller's, freed with `DisposeFontContents`. Its size
is `fontfile.contentsSize(header.count)`. `lock` stays the caller's.

**BUGS**

None known.

**SEE ALSO**

`DisposeFontContents`, `AvailFonts`

**EXAMPLES**

```zig
const made = dfb.NewFontContents(fonts_lock, "spleen.font") orelse return;
defer dfb.DisposeFontContents(made);
_ = dl.Write(fh, made, @intCast(fontfile.contentsSize(made.count)));
```

## NewScaledDiskFont

A font of another height, made from one there is.

**SYNOPSIS**

```zig
fn NewScaledDiskFont(dfb: *DiskfontBase, font: *TextFont, text_attr: *const TextAttr) ?*TextFont
```

**SINCE**

1.0. LVO -36.

**INPUTS**

- `font` - the font to scale from: any kind, ink, coverage or colour.
- `text_attr` - the height wanted (`y_size`); the rest is not used.

**RESULT**

The new font, on no list and open to nobody, or null for a height of
0, a height at which a glyph's box, row or advance is more than a
font image holds (32767 pixels, 65535 bytes a row), or no memory.

**BEHAVIOR**

Every glyph is scaled by the ratio of the heights, across as much as
down, so a fixed-width font stays fixed-width and letters keep their
shape. Each pixel of the new glyph takes the value of the pixel of the
old one under its middle - nearest, not blended, so ink stays ink,
coverage keeps its steps, palette entries stay palette entries and a
pixel of 32-bit colour keeps its colour and coverage. The boxes, the
advances, the width and the baseline scale with them, rounded. Glyphs
several characters share are scaled once.

The new font has the old one's name, styles and palette, and is not
`FPF_DESIGNED`: it was made, not drawn.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The caller's: one allocation, freed with `FreeVec(font)` - after
`RemFont` if the caller put it on graphics' list with `AddFont`.
`font` is only read.

**BUGS**

None known.

**SEE ALSO**

`OpenDiskFont`, `graphics.library/AddFont`

**EXAMPLES**

```zig
const big = dfb.NewScaledDiskFont(font, &.{ .name = "", .y_size = 48 }) orelse return;
defer sys.FreeVec(big);
```

## OpenDiskFont

The nearest font to what is asked for, loaded or scaled as needed.

**SYNOPSIS**

```zig
fn OpenDiskFont(dfb: *DiskfontBase, text_attr: *const TextAttr) ?*TextFont
```

**SINCE**

1.0, fallback fonts since 1.8, an outline's glyphs made when
wanted since 1.9, a variable font's own bold and italic since 1.13,
a face by its tags and a size at an em since 1.17, a face's glyphs
all made when wanted since 1.18, its features, language and palette
since 1.19, a face drawn bolder than its outline since 1.25, its
fallbacks asked at the weight and with the synthesis asked since
1.26. LVO -20.

**INPUTS**

- `text_attr` - the font's name ("spleen.font", or a path to its
  contents file), height - in rows, or in points with `FPF_POINTS` -
  style and flags. A height of 0 is 1. Its `tags` may ask for a face
  (since 1.17):
  - `DFA_Weight`, `DFA_Stretch`, `DFA_Italic`, `DFA_Axes` and
    `DFA_AxisCount` - the face, as `OpenOutlineFontTagList` takes
    them; the weight is 700 where it is not given and `FSF_BOLD` is
    asked, italic where `FSF_ITALIC` is;
  - `DFA_Em` (u32) - the size as the em in 64ths of a pixel, in
    place of the height;
  - `DFA_Features` (`[*]const truetypeshaping.Feature`) and
    `DFA_FeatureCount` (u32) - features its texts are shaped with
    (since 1.19);
  - `DFA_Language` (`[*:0]const u8`) - the language they are shaped
    in, as BCP 47 writes it (since 1.19);
  - `DFA_Palette` (u32), `DFA_PaletteColours` and
    `DFA_PaletteColourCount` - the palette its outline is opened in,
    as `OpenOutlineFontTagList` takes them (since 1.19);
  - `DFA_Embolden` (bool) - the face drawn bolder than its outline,
    as Chrome makes a bold the family has no face for (since 1.25);
  - `DFA_FallbackWeight` (u32) and `DFA_FallbackSynthesis` (u32) -
    the weight its fallbacks are asked at, `DFA_Weight`'s where it is
    not given, and the styles (`FSF_BOLD`, `FSF_ITALIC`) that may be
    made for them, both where it is not given (since 1.26).

**RESULT**

The font, open: close it with graphics' `CloseFont`. Null if there is
no font of the name, or none that will do - `FPF_DESIGNED` asked for
and no size drawn.

**BEHAVIOR**

**A face asked by its tags** - any of the `DFA_` tags - is the face
`OpenOutlineFontTagList` takes for them: of the outline entries of
the family and of its faces' families, the nearest width, then the
slant, then the nearest weight, a variable font moved on its axes.
It is made at the height in rows, or with `DFA_Em` at that em: the
outline rendered so that its em is that many pixels, its ascender
and its descender each rounded to whole pixels and the line the two
together, as a browser lays out text, so the font's height is the
line and not the em. A face made already at that size is the one
answered. The font is called by the family's name and described by
the `DFA_` tags as it is drawn - its weight, width and slant, its
em, its place on its axes, its features, language and palette
(`TextFont.tags`), which `AskFont` answers and which open it again,
here and with graphics' `OpenFont`. What
was asked and is not drawn - a bold the family has no face for - a
program draws itself with the soft styles, if it will. A face's
image holds no glyph but its missing one (since 1.18): every glyph
is made the first time a text draws or measures it, and kept with
the face (`TextFont.render`) - a page asks for faces at many sizes
and draws a few dozen characters in each. A face's texts are shaped
with its features and in its language where its outline has layout
tables (since 1.19): its `shape` hook passes them to
truetypeshaping.library's `ShapeText`, the features as a face keeps
them - of two for one tag and the same characters the later, at most
32 - and the language as the four letters fonts list it under
(`languageOf`), so "de" and "de-AT" ask for the one face. A face
asked again with features, a language or a palette is the one made
with the same ones: the features in the same order with the same
values, the palette's colours too. A face asked with `DFA_Embolden`
(since 1.25) has each glyph's outline grown outward by half the
width of Skia's fake-bold pen at its em - a 24th of the em at 9
pixels or less, a 32nd at 36 or more, in between the share between
the two -, mitred, as its glyphs are made, and filled as
truetype.library fills one: its advances, its line and its measures
are the face's own. It is a face of its own, described by the tag
and found again only by a request with it, and its image says it is
bold (since 1.26); a font of pictures is drawn as it is. A face falls
back to the families' regular faces - those nearest 400, as
fontconfig gives Chrome a family's face for a character (since
1.27; the faces nearest the weight asked in 1.26) -, each drawn
bolder where the weight its text was asked at (`DFA_FallbackWeight`,
since 1.26) is 600 or more, bold may be made (`DFA_FallbackSynthesis`)
and the face taken is lighter than 600, as Chrome falls back; a fallback says
it is drawn in the styles it is asked in that may not be made for it,
so graphics draws neither bold nor italic of the line's over it. A
face asked with a fallback weight or synthesis is described by them
where they are not the defaults, and found again only by a request
that asks the same. graphics' text calls draw
a face like any font; a program that reads a font's image itself
asks without tags, and is given a size whose image is whole. A
family with no outline at all is opened as below, its bold and
italic asked as styles - a weight of 600 or more is bold - and at
the em's whole pixels in rows, and drawn as it is where it is asked
bolder. Other tags are not read.

**A font in memory that matches perfectly is answered at once**,
unless it is a face made by its tags: a request without them is never
answered with one.

**Bold and italic are the family's own faces where it has them.**
Asked for `FSF_BOLD` or `FSF_ITALIC`, the faces installed beside the
family - `go-bolditalic.font`, `go-bold.font`, `go-italic.font` beside
`go.font`, each only for styles asked - are tried first, the one
drawing the most of them first, and opened as the families they are.
A face is drawn in its styles, so graphics' soft styles draw only what
it lacks: bold-italic asked of a family with only a bold face is that
face, leaned.

Otherwise the family's contents file is read - `FONTS:<name>`, or the
name as given when it has a ':' - and:

- **A family with an outline** (a TrueType or OpenType file) takes a
  size drawn at exactly the height and style asked when it has one,
  then a size
  of the outline already in memory at that height, and otherwise has
  truetype.library render the outline at that height - at any height,
  and with `FPF_DESIGNED` too, since it is drawn and not scaled. Of
  several outline entries - a variable font is listed once for each
  style it has, each a place on its axes, and a directory may hold a
  file a style - the one nearest the bold and italic asked is taken:
  one drawn in no style that was not asked, then the one drawn in the
  most of what was. A size rendered is in the styles its entry says,
  so the soft styles draw only what the entry lacks: bold asked of a
  variable font is the font at its bold weight, not the regular one
  thickened. Its image holds Latin, Greek, Cyrillic, punctuation, currency,
  the letterlike symbols and box drawing; any other character the
  outline has a glyph for is rendered the first time it is drawn or
  measured, and kept with the size (`TextFont.render`).
- **Without `FPF_DESIGNED`**, a source is looked for at the height
  asked, then twice it, then half it (when even), in memory first and
  then among the family's sizes, the style asked for or one with
  underline, then bold, then italic let go, since the soft styles can
  draw those. Failing all of that, the nearest size by `WeighTAMatch`.
  A source of another height is scaled to the height asked
  (`NewScaledDiskFont`), and the scaled font kept like a loaded one.
- **With `FPF_DESIGNED`**, the nearest size drawn, by `WeighTAMatch`,
  whether in memory or on the disk: never a scaled one.

A size read from the disk must be a whole font file (checked and
sound); one that is not is passed over for the next best. Fonts are
loaded one at a time, whoever asks.

**A font made here is given its fallback fonts** (`TextFont.fallback`):
the families `ENV:Sys/font.prefs` names under `FALLBACK`, each opened
at the font's own height as this call opens a family without
`FPF_DESIGNED` - loaded, rendered or scaled - and chained in the
order written, so graphics' text calls take a character the font has
no glyph for from the first of them that has one. A family of the
list is itself given the families after it. A face's fallbacks are
faces at its size, with its features and language. A family that is not
installed, cannot be had at the height, or is in memory as a font a
program added, is passed over; a font of the ROM's at the height is
taken as it is, and ends the chain. The file is read at each call
that makes a font, and a font in memory keeps the chain it was made
with: a changed list is seen in fonts made after it.

**CONTEXT**

- Waits: yes: for the disk, and for another task loading.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Process, since it reads files.

**OWNERSHIP**

The font is the library's; the caller holds it open until
`CloseFont`. Once nobody holds it, it stays loaded for the next caller
until memory runs short. A font another one falls back to stays
loaded for as long as that one, opened by anybody or not. A size
rendered from an outline keeps the outline open - its font file
in memory, one for all the sizes made from it and for every style
of a variable font - for as long as the size is loaded. The tags are
read during the call only; the font's own are the library's, for as
long as the font is open.

**BUGS**

None known.

**SEE ALSO**

`graphics.library/OpenFont`, `graphics.library/WeighTAMatch`,
`graphics.library/Text`, `AvailFonts`, `NewScaledDiskFont`

**EXAMPLES**

```zig
const want = sdk.graphics.TextAttr{ .name = "spleen.font", .y_size = 16 };
const font = dfb.OpenDiskFont(&want) orelse return error.NoFont;
defer gb.CloseFont(font);
```

## OpenOutlineFont

A family's outline, for drawing it at any size and angle with truetype.library.

**SYNOPSIS**

```zig
fn OpenOutlineFont(dfb: *DiskfontBase, name: [*:0]const u8, style: graphics.FontStyle) ?*diskfont.OutlineFont
```

**SINCE**

1.4, a variable font at the place of the styles asked since
1.13, a font of a collection since 1.14. LVO -40.

**INPUTS**

- `name` - the family's name, "sans.font", or a path to its contents
  file.
- `style` - the styles wanted: `FSF_BOLD` and `FSF_ITALIC` count,
  the others are a program's own to draw.

**RESULT**

The outline, open: its `outline` for truetype.library's calls, and the
styles its face is drawn in. Null if the family is not there, has no
outline (a family of bitmap sizes only), or its file cannot be read
or is no font truetype.library reads, or there is no memory.

**BEHAVIOR**

**The family's own face for the styles asked**, where one is
installed beside it, as `OpenDiskFont` finds them: `sans-bolditalic.font`,
`sans-bold.font`, `sans-italic.font` beside `sans.font`, each only for
styles asked, the one drawing the most of them first; the family's
own outline otherwise. `style` in the result says which styles the
face is drawn in, so a program can draw the rest - lean it for an
italic the family has no face of.

**Of several outlines the family lists, the one nearest the styles
asked**: an entry drawn in no style that was not asked, then the one
drawn in the most of what was. A variable font is listed once for
each style it has, every entry a place on its axes
(`NewFontContents`), and the outline is opened at the entry's place:
its bold is the font at its bold weight, with the measures and the
glyphs of that weight.

The face's font file is read whole and opened once: everyone who
asks for it is given the same, until the last has closed it. It then
stays, for the next to ask, until memory runs short. The places of a
variable font are an outline each, and all of them read the one copy
of the file. truetype.library is opened the first time an outline
is.

**CONTEXT**

- Waits: yes: for the disk, and for another task loading a font.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Process, since it reads files.

**OWNERSHIP**

The outline is the library's, shared; the caller holds it open until
`CloseOutlineFont`, and keeps diskfont.library open as long. It does
not call truetype.library's `CloseOutline` on it. The calls that read
it - `GlyphSegments` and the rest - change nothing in it, so any
number of tasks may read it at once.

**BUGS**

None known.

**SEE ALSO**

`CloseOutlineFont`, `OpenDiskFont`, `truetype.library/GlyphSegments`

**EXAMPLES**

```zig
const face = dfb.OpenOutlineFont("serif.font", sdk.graphics.FSF_ITALIC) orelse return error.NoFont;
defer dfb.CloseOutlineFont(face);
const glyph = tb.GlyphIndex(face.outline, 'g');
```

## OpenOutlineFontTagList

A family's outline in the face nearest the weight, width and slant asked.

**SYNOPSIS**

```zig
fn OpenOutlineFontTagList(dfb: *DiskfontBase, name: [*:0]const u8, tags: ?[*]const utility.TagItem) ?*diskfont.OutlineFont
```

**SINCE**

1.16, the palette since 1.19. LVO -60.

**INPUTS**

- `name` - the family, "sans.font", as `OpenOutlineFont` takes it.
- `tags` - what is asked, `DFA_` tags; null asks for regular:
  - `DFA_Weight` (u32) - how heavy, 1 to 1000; default 400.
  - `DFA_Stretch` (u32) - how wide, in tenths of a percent; default
    1000.
  - `DFA_Italic` (bool) - an italic face; default false.
  - `DFA_Axes` (`[*]const truetype.AxisValue`) and `DFA_AxisCount`
    (u32) - values on a variable font's axes; default none.
  - `DFA_Palette` (u32) - the palette of the font's `CPAL` table its
    glyphs in colour are painted in (truetype.library's
    `GlyphPaints`): a number, or `truetype.PALETTE_LIGHT` or
    `truetype.PALETTE_DARK`; default 0 (since 1.19).
  - `DFA_PaletteColours` (`[*]const truetype.PaletteColour`) and
    `DFA_PaletteColourCount` (u32) - colours of it replaced, at most
    256; default none (since 1.19).

  `DFA_Features` and `DFA_Language` are not read: an outline is
  shaped by its caller.

**RESULT**

The outline, for truetype.library's calls, given back with
`CloseOutlineFont`; null when the family has no outline, or its file
cannot be read or opened.

**BEHAVIOR**

The faces looked at are the family's outline entries and those of
its faces' families, `name` with "-bold", "-italic" and
"-bolditalic" before its ".font". Each entry says how heavy and how
wide it is drawn (`NewFontContents`). Of them, as CSS chooses:

1. the nearest width: the width asked, else for a width at or below
   normal the nearest narrower one, then the nearest wider; for a
   wider one the other way round;
2. of those, an italic face for italic, a plain one for plain, the
   other where there is none;
3. of those, the nearest weight: for 400 to 500 the weight asked or
   the nearest heavier up to 500, then the nearest lighter, then the
   nearest heavier past 500; below 400 the nearest lighter, then the
   nearest heavier; above 500 the nearest heavier, then the nearest
   lighter.

A face that is a variable font is then opened where the asked
weight and width are on its `wght` and `wdth`, held to their
ranges, and then where `DFA_Axes` puts it - so a value it names wins
over the weight and the width, and the later of two for one axis
over the earlier. An axis the font has not is passed over.

The outline is opened in the palette asked, its colours replaced as
asked (truetype.library's `TTA_Palette` and `TTA_PaletteColours`):
an outline of the face in another palette, or with other colours, is
another outline of the one file in memory. One asked in the same -
the same colours in the same order - is the one answered.

The outline's `style` says it is bold when it is drawn at 600 or
heavier, and italic for an italic face or one leaned on its `slnt`
or `ital`; truetype.library's
`FontMetrics` says the weight and width it is drawn at. What was
asked and is not drawn a program draws itself, if it will.

**CONTEXT**

- Waits: yes: for another task loading a font, and for the disk.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Process, since it reads files.

**OWNERSHIP**

The outline is the library's, shared by everyone who opened it at
that place; the caller holds it until `CloseOutlineFont`. `tags` and
what they point to are the caller's, read during the call only.

**NOTES**

diskfont.library opens truetype.library for the first outline it
opens. `OpenDiskFont` makes a size of the same face, asked by the same
tags in `TextAttr.tags` (since 1.17).

**BUGS**

None known.

**SEE ALSO**

OpenOutlineFont, CloseOutlineFont, OpenDiskFont, FindFamily,
GenericFamily, truetype.library/FontMetrics

**EXAMPLES**

```zig
const tags = [_]utility.TagItem{
    .{ .tag = diskfont.DFA_Weight, .data = 600 },
    .{ .tag = diskfont.DFA_Italic, .data = 1 },
    .{ .tag = utility.TAG_DONE, .data = 0 },
};
const font = dfb.OpenOutlineFontTagList("sans.font", &tags) orelse return;
defer dfb.CloseOutlineFont(font);
```

## RemFontData

What `AddFontData` added, removed: freed with the last font made of it.

**SYNOPSIS**

```zig
fn RemFontData(dfb: *DiskfontBase, font: ?*diskfont.FontData) void
```

**SINCE**

1.19. LVO -68.

**INPUTS**

- `font` - what `AddFontData` answered, or null.

**RESULT**

Nothing.

**BEHAVIOR**

The font is named by `DFA_FontData` no more: a call that names it
after this opens nothing. Every size made of it and every outline of
it that nobody holds is freed at once, and the copy of its file with
the last of them; a size or an outline still held keeps the copy
until it goes - closed, and then freed when memory runs short or at
the next `AddFontData` or `RemFontData`. Null, and a font the library
does not have or has removed, do nothing.

**CONTEXT**

- Waits: yes: for another task loading a font.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The font is no longer the caller's to name.

**BUGS**

None known.

**SEE ALSO**

`AddFontData`

**EXAMPLES**

```zig
dfb.RemFontData(font);
```
