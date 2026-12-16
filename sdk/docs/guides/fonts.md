# Fonts

How text gets onto a surface: what a font is, how one is chosen and opened,
where fonts come from, and what a program has to do to use them. The calls
themselves are in the reference: [graphics](../autodocs/graphics.md),
[diskfont](../autodocs/diskfont.md), [truetype](../autodocs/truetype.md),
[truetypeshaping](../autodocs/truetypeshaping.md),
[intuition](../autodocs/intuition.md).

- [The font image](#the-font-image)
- [Drawing text](#drawing-text)
- [Text from a description](#text-from-a-description)
- [Choosing and opening a font](#choosing-and-opening-a-font)
- [Sizes in points](#sizes-in-points)
- [Fonts on the disk](#fonts-on-the-disk)
- [diskfont.library](#diskfontlibrary)
- [Outline fonts](#outline-fonts)
- [The system's fonts](#the-systems-fonts)
- [Fallback fonts](#fallback-fonts)
- [Making a font yourself](#making-a-font-yourself)
- [Tools](#tools)

## The font image

Every font is one block of memory, a `FontImage`
(`sdk/libs/graphics/fontimage.zig`). The two fonts in the ROM, a size read
from a file, a size scaled from another and one rendered from an outline
are all the same kind of block. Nothing in it is a pointer: every table is
an offset from the block's own start, so the block means the same wherever
it lies - in the ROM, in a file, or read from one into memory.

```
+------------------+  offset 0
| FontImage header |  height, baseline, x_size, kind, default_char, ...
+------------------+  .ranges
| Range[]          |  first code, last code, first glyph - sorted
+------------------+  .glyphs
| Glyph[]          |  data offset, box, top, left, advance, pitch
+------------------+  .palette (fonts of palette entries only)
| u32[] ARGB       |
+------------------+  .data
| pixels           |  each glyph's rows, one after another
+------------------+  .size
```

The header's measures:

| Field | Meaning |
|---|---|
| `height` | rows in a line of text |
| `baseline` | rows from the top of the line down to the baseline |
| `x_size` | the nominal width: every advance of a fixed-width font, a typical one of a proportional font |
| `max_width` | the widest glyph box |
| `style` | the `FSF_` styles the font was drawn with, which are not added again |
| `flags` | `FPF_PROPORTIONAL` when advances differ, `FPF_DESIGNED` when the size was drawn rather than scaled |
| `kind` | what a pixel is (below) |
| `bold_smear` | how far right bold draws a glyph again |
| `default_char` | the code drawn for a code the font has no glyph for, nor a base letter of |
| `checksum` | makes the longwords of the whole block add up to zero |

**Characters are found through ranges.** A range says "codes `first` to
`last` are glyphs `glyph` onwards". Codes are Unicode code points, and a
font may start and stop anywhere and leave gaps. A code in no range that
is a Latin, Greek or Cyrillic letter with marks is drawn as its base
letter when the font has that - `Ā` as `A`, `Ǻ` as `Å` or else `A`, `ἀ`
as `α` (unicode.library's `BaseLetter`) - and anything else as `default_char`,
which every image must have. A font whose stand-in is no character of
its own, a box or the outline's missing glyph, gives it the code
`fontimage.MISSING`, one past the last code point, so no text names it.

**A glyph is a box of ink.** Its box holds only the pixels it draws: a
space has none, an `x` only the rows the x fills. `top` is how far down
the line the box starts, `left` how far right of the point (less than
zero reaches back under the character before), `advance` how far the
point moves after it.

**A pixel is one of four kinds**, the same for the whole font:

| `kind` | A pixel | 0 means |
|---|---|---|
| `mono1` | one bit, the leftmost in a byte's highest | no ink |
| `alpha4` | four bits, two to a byte, the left one high; 15 is full ink | no ink |
| `indexed8` | one byte, an entry of the palette | transparent |
| `rgba32` | four bytes: red, green, blue, and how much of the pixel the colour covers, 0 to 255 | - |

A font of `indexed8` may name one palette entry `pen_index`: that entry is
drawn in the RastPort's foreground pen with the entry's own alpha, so a
font with a coloured shadow still takes the caller's text colour for its
body.

A font of `rgba32` is a picture of each character: every pixel has its
own colour, laid over what is there by its coverage, and the colour is
stored as it is, not multiplied by the coverage. It has no palette and
nothing of it is the pen's.

`fontimage.check(block, size)` says whether a block holds together (every
table inside it, ranges sorted, the default character there);
`fontimage.sound(block, size)` whether its checksum is right.
`fontimage.find` looks a code up, `glyphFor` the glyph it is drawn with
(its own, a base letter's by the unicode.library it is given, or the
default); `pixelsOf` finds a glyph's rows.

## Drawing text

Text is drawn through a RastPort. Put a font on it, set the pens, move to
where the text starts, and draw:

```zig
const font = gb.OpenFont(&.{ .name = sdk.graphics.POSPAZNAME, .y_size = 16 }) orelse return;
defer gb.CloseFont(font);
sdk.graphics.SetFont(gb, rp, font);
gb.Move(rp, 20, 40);            // the left end of the baseline
gb.Text(rp, "Hello", 5);
```

- **The point is the left end of the baseline.** Letters sit above it,
  tails hang below. After `Text` the point is just past the last letter,
  so one `Text` follows another.
- **Text is UTF-8, and its counts are bytes.** `Text(rp, "Grüße", 7)`
  draws five characters. A byte that is no UTF-8 is drawn as the
  character it reads as (`utility.utf8.read`).
- **A character the font lacks comes from its fallback fonts.** A font
  may name another (`TextFont.fallback`), and that one the next: a
  character is the font's own glyph, or the first fallback's that has
  one, or - a letter with marks none of them has - its base letter's,
  looked for the same way, and else the font's own default. A glyph from
  a fallback stands on the line of the RastPort's font: baseline on
  baseline, in the pens and the styles of the text, rows that reach
  past the line cut off. Its advance is its own. See
  [Fallback fonts](#fallback-fonts).
- **A letter and a mark written as two characters are drawn as the
  one they make**, where no font's layout tables shape them: `e` and
  U+0301 are the font's `é` - before a fallback that has the two is
  asked - and in a font without `é` its `e`, where the mark by itself
  would be the default character (unicode.library's `ComposeChars`,
  Unicode's canonical pairs - on the ESP32s those of the BMP -, a letter
  with two marks made a mark at a time). The text keeps its bytes: a place inside such a letter is
  behind it, and `TextFit` cuts before or after it.
- **A font may hold more glyphs than its image.** A font with a
  `render` hook - every size diskfont makes from an outline - is asked
  for a character its image lacks the first time the character is drawn
  or measured, and graphics keeps the glyph with the font: the first
  text with a new character takes the time to render it, every later
  one finds it. The image is looked in first and the hook asked second,
  for the font and then for each fallback. See
  [Glyphs made when wanted](#glyphs-made-when-wanted).
- **A font may shape its text.** A font with a `shape` hook - every
  size diskfont makes from an outline that has layout tables - is asked
  for each text which glyphs it is drawn with and where each goes: a
  pair of letters moved together, a mark set on its letter, several
  characters drawn as one glyph. `Text`, `TextLength`, `TextExtent` and
  `TextFit` all go through it, so what is measured is what is drawn -
  for the text as a whole. A text measured in pieces and added up is
  not the text drawn in one, and a piece drawn by itself is shaped by
  itself. A font keeps the texts last laid out in it, so a label
  measured and drawn again and again is shaped once. See
  [Text a font shapes](#text-a-font-shapes).
- **Where a byte of a text is drawn** is `TextOffsetToX`'s to answer,
  and which byte a column is nearest `TextXToOffset`'s: a cursor, the
  edges of a selection, an underline under part of a text, a click
  turned into a place. Both lay the whole text out as `Text` draws it
  and answer places between clusters - a letter with the marks that
  follow it is one, as are the consonants a virama joins with their
  vowel sign, a flag's two characters and the pictographs a joiner
  makes one (unicode.library's `ClusterEnd` cuts a text into them) - so
  a cursor never stands between a letter and its mark or inside a
  conjunct. They work with every font.
- **The glyphs a text is drawn with** are `TextGlyphs`' to tell (since
  0.64): each with the font of the chain it comes from, what it is in
  that font - a character, or with `GLYPHREQ_NUMBER` a number of the
  font's own - and where its origin is from the point, as `Text` lays
  the text out with the RastPort's spacing and direction. A program
  draws them itself on those places: a font `OpenDiskFont` made of an
  outline is opened as the outline with its name and its `tags`
  (`OpenOutlineFontTagList`), and truetype.library's `GlyphSegments`
  gives each glyph's outline to stroke - a page's text outlined, over
  or under the text `Text` draws.
- **Each character has its own width.** `TextLength` adds the advances up;
  `TextExtent` also says where the ink goes (a kern back makes
  `extent.min_x` negative, bold and italic can carry it past `width`);
  `TextFit` says how many bytes fit a width, from the start or from the
  end - whole characters, never part of one, and of a text its font
  shapes whole clusters.
- **The draw mode is the draw mode.** `DRMD_JAM1` puts ink down,
  `DRMD_JAM2` lays the background pen behind each character's cell first,
  `DRMD_COMPLEMENT` inverts. A font of coverage lays the pen over what is
  there by how much of each pixel the letter covers, so its edges are
  smooth on any ground; under `DRMD_COMPLEMENT` a pixel half covered or
  more is inverted. A font of 32-bit colour is drawn in its own colours
  in every mode: the pens colour only the paper under `DRMD_JAM2`, and
  `DRMD_INVERSVID` changes which pen that is.
- **Styles are drawn, not stored.** `FSF_BOLD` draws each glyph again
  `bold_smear` to the right, `FSF_ITALIC` leans the rows, `FSF_UNDERLINED`
  draws a line under the run, `FSF_EXTENDED` sets the letters a pixel
  further apart. Bold widens every advance by one as well, for the glyph
  drawn again, so a run in either is longer than the plain one. Where the
  two drawings of a glyph of 32-bit colour meet, the pixel covering more
  is the one drawn. A style the
  font was drawn with (its `style`) is not added again - a family's own
  bold face, which diskfont.library answers for `FSF_BOLD` where one is
  installed, is drawn as it is.
- `GetRPAttrs` with `RPTAG_FontHeight`, `RPTAG_FontBaseline`,
  `RPTAG_FontWidth` (the nominal width) and `RPTAG_FontProportional`
  answers what a layout needs without touching the font.
- **Text in a column** (since 0.65): `RPTAG_TextOrientation` sets a
  RastPort's text down a column of vertical text - Japanese or Chinese
  read from the top down, a Latin word in it turned a quarter. The
  point is on the column's middle line (`TEXTORIENT_MIXED`,
  `TEXTORIENT_UPRIGHT`) or on the turned baseline (`TEXTORIENT_SIDEWAYS`,
  and `TEXTORIENT_SIDEWAYS_LEFT`, which reads up), and `Text` moves it
  down the column. In a mixed column each cluster stands as Unicode's
  vertical orientation has it (UAX #50, unicode.library's
  `CharOrientation`):
  ideographs, kana and Hangul upright, shaped by the font's hook down
  the column (`TEXTDIR_TOP_TO_BOTTOM`; diskfont 1.20's sizes give the
  font's forms for a column and its advances down it), a bracket or the
  long vowel mark upright where the font has a form of it for a column,
  Latin and the like turned with the line, the middle of the line on the
  column's middle line. A font without a hook stands each cluster in a
  cell as tall as the font. `TextLength`, `TextExtent`, `TextFit`,
  `TextOffsetToX`, `TextXToOffset` and `TextGlyphs` count along the
  column; `TextExtent`'s box and `TextGlyphs`' places are in the
  RastPort's own directions, and a glyph the column turns says so
  (`GLYPHREQ_TURNED_RIGHT`, `GLYPHREQ_TURNED_LEFT`).

```zig
// A column of Japanese with its middle line at x, from y down.
gb.SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextOrientation, .data = graphics.TEXTORIENT_MIXED }, .{} });
gb.Move(rp, x, y);
gb.Text(rp, line.ptr, @intCast(line.len));
```

## Text from a description

Where a program hands words to something else to draw - a gadget's label,
a menu item, a requester's message, an image - it hands an **IntuiText**:
a tag list that says what the words are and how they look, so whoever
draws them needs nothing else. intuition.library's `PrintIText` draws
one, and `IntuiTextLength` measures it.

```zig
const intuition = sdk.intuition;
const TagItem = sdk.utility.TagItem;

const advice = [_]TagItem{
    .{ .tag = intuition.IT_Text, .data = @intFromPtr("Check that it is on and has paper.") },
    .{ .tag = intuition.IT_Top, .data = 20 },
    .{},
};
const heading = [_]TagItem{
    .{ .tag = intuition.IT_Text, .data = @intFromPtr("The printer is not answering.") },
    .{ .tag = intuition.IT_Style, .data = sdk.graphics.FSF_BOLD },
    .{ .tag = intuition.IT_Next, .data = @intFromPtr(&advice) },
    .{},
};
ib.PrintIText(rp, &heading, 10, 20);
```

| Tag | Data |
|---|---|
| `IT_Text` | the words, `[*:0]const u8` |
| `IT_FrontPen`, `IT_BackPen` | the pens, 0xAARRGGBB |
| `IT_DrawMode` | `DRMD_JAM1` or `DRMD_JAM2` |
| `IT_Left`, `IT_Top` | where the run goes, from the corner it is drawn at |
| `IT_Font` | an open `TextFont`; null names none |
| `IT_Style` | `FSF_BOLD`, `FSF_ITALIC`, `FSF_UNDERLINED` |
| `IT_Next` | the next run, another IntuiText |

- **A run is placed by its top left corner,** not by its baseline: (`left`
  + `IT_Left`, `top` + `IT_Top`) is the top of the letters whatever the
  font, so runs in two fonts line up by their tops.
- **What a run does not name is the RastPort's own.** A run without
  `IT_FrontPen` is drawn in the pen the caller set, one without `IT_Font`
  in the RastPort's font. Each run starts from the RastPort as the caller
  gave it - nothing one run names carries over to the next - and the
  RastPort gets its pens, mode, font and style back when the call ends.
- **Runs chain with `IT_Next`.** Several lines, or a word in another
  colour or style, are one IntuiText drawn by one call. A run with no
  words is passed over and the runs after it are still drawn.
- **`IntuiTextLength` measures one run,** in its `IT_Font` and `IT_Style`,
  or in the system's default font (`SYSFONT_DEFAULT`) when it names
  none. The runs after
  it are not added: each goes where it says. `intuition.text.plainRun(words,
  font)` makes the run to measure a word with.
- **The font stays the caller's,** and open, for as long as the run is
  used.

Where intuition takes an IntuiText:

- **A gadget's label**, `GA_IntuiText` in place of `GA_Text`: centred in
  the gadget, in what its runs name.
- **itexticlass**, `IA_Data`: an image whose shape is the words, all its
  runs drawn in the image's `IA_FGPen` in JAM1, so a label takes its
  colour from where it is shown.
- **A menu item's words**, its `item_fill` with `ITEMTEXT`. `CreateMenusA`
  makes them, and `LayoutMenusA` writes each run's place, pen and font
  into its `IT_Left`, `IT_FrontPen` and `IT_Font` - a strip built by hand
  and laid out that way needs writable runs with those tags.
- **A requester's message and buttons**, `SYSREQ_Body`, `SYSREQ_Positive`
  and `SYSREQ_Negative` for `AutoRequestTagList` and
  `BuildSysRequestTagList`: each body run is a line, and only the words
  are taken - the requester has its own look.

## Choosing and opening a font

A font is asked for by a `TextAttr`: a name, a height, the styles it
should look like, flags.

```zig
const want = sdk.graphics.TextAttr{ .name = "spleen.font", .y_size = 16 };
```

`graphics.library/OpenFont` opens the font on graphics' list that matches
it best, weighed by `WeighTAMatch`. A perfect match weighs
`MAXFONTMATCHWEIGHT`; the weight falls:

- by 32 for each row the font is shorter than asked, and by 128 for each
  row it is taller - text short of its box reads better than text
  spilling out of it;
- a little for a style asked for that the font lacks (italic 16, bold 8,
  underlined 4), since the soft styles can draw it; a lot for a style the
  font has and was not asked for (italic 1024, bold 512, underlined
  2048), since nothing can take it away;
- to nothing when `FPF_DESIGNED` is asked and the font was scaled.

`OpenFont` only finds what is already in memory - the ROM's fonts and
whatever has been loaded. To have a font read from the disk, scaled or
rendered, ask `diskfont.library/OpenDiskFont` instead: it answers from
memory too when the match there is perfect, so a program can ask it for
every font.

Every open is matched by one `graphics.library/CloseFont`, whichever call
opened it. `AskFont` describes a RastPort's font as a TextAttr, which opens
the same font again.

## Sizes in points

A height in rows means something different on every panel. With
`FPF_POINTS` in its flags, a TextAttr's `y_size` is in points, 72 to the
inch, and the screen's DPI makes it rows:

```zig
const want = sdk.graphics.TextAttr{ .name = "go.font", .y_size = 10, .flags = sdk.graphics.FPF_POINTS };
```

The DPI is the board's (`SYSTAG_ScreenDPI` in its system tags): 170 on the
7-inch 1024x600 board, 165 on the 3.5-inch 480x320 board, 170 in QEMU,
which stands in for the 7-inch board. Ten points is then 24 rows on one
and 23 on the other - the same height on the glass. `FontRows(textAttr)`
answers the rows a TextAttr asks for; `OpenFont`, `WeighTAMatch` and
`OpenDiskFont` all go through it. Without a DPI a point is a row.

## Fonts on the disk

`FONTS:` is `SYS:fonts`. A font family there is a contents file and a
directory of its sizes:

```
FONTS:spleen.font        the contents file: which sizes there are
FONTS:spleen/8           a size file, 8 rows
FONTS:spleen/16          a size file, 16 rows
FONTS:go.font            a contents file listing an outline
FONTS:go/Go-Regular.ttf  the outline, rendered at any height
FONTS:go-bold.font       the same family's bold face, a family of its own
FONTS:go-bold/Go-Bold.ttf
FONTS:sans.font          Liberation Sans, and its faces sans-bold, -italic
FONTS:sans/LiberationSans-Regular.ttf   and -bolditalic; serif and mono the same
FONTS:devanagari.font    Noto Sans Devanagari, and its bold face devanagari-bold
FONTS:devanagari/NotoSansDevanagari-Regular.ttf
FONTS:arabic.font        Noto Sans Arabic, and its bold face arabic-bold
FONTS:arabic/NotoSansArabic-Regular.ttf
FONTS:armenian.font      Noto Sans Armenian, and its bold face armenian-bold
FONTS:armenian/NotoSansArmenian-Regular.ttf
FONTS:cjk-jp.font        Noto Sans CJK in Japan's forms: the first font of a collection
FONTS:cjk-jp/NotoSansCJK-Regular.ttc
FONTS:cjk-kr.font        another font of that file: a contents file alone
FONTS:emoji.font         Noto Color Emoji: glyphs that are pictures in their own colours
FONTS:emoji/NotoColorEmoji.ttf
FONTS:math.font          STIX Two Math: a font of mathematics, with its MATH table
FONTS:math/STIXTwoMath-Regular.ttf
FONTS:source.font        a variable font: an entry a style, all of one file
FONTS:source/SourceSans3VF-Upright.ttf
```

The 64-bit machines' disks also carry the Liberation families - `sans`,
`serif` and `mono`, drawn to the widths of Arial, Times New Roman and
Courier New, under the SIL Open Font License (`FONTS:liberation.licence`) -
for the text of SVG pictures, which names those fonts more than any.
They carry Noto Sans Devanagari too, as the families `devanagari` and
`devanagari-bold`, under the same licence (`FONTS:devanagari.licence`):
the letters and signs of Hindi, Marathi and Nepali with their conjuncts
and half forms, the Vedic signs, and `₹`. It has no Latin letters, and
the disk's `font.prefs` names it as a [fallback](#fallback-fonts), so
a text in any font draws these characters from it. Noto Sans Arabic is
there the same way, as `arabic` and `arabic-bold`
(`FONTS:arabic.licence`): the letters of Arabic, Persian and Urdu, the
forms truetypeshaping.library joins them by, the Arabic-Indic digits
and the marks of the vowels, and a fallback after Devanagari's. Its
files carry no hinting, whose programs are not run: the same glyphs in
40 % less room. Noto Sans Armenian is there the same way, as
`armenian` and `armenian-bold` (`FONTS:armenian.licence`), without the
hinting too, 18 KB a face: the letters of Armenian, its punctuation, the
dram sign `֏` and the ligatures `ﬓ` to `ﬗ`, and a fallback after
Arabic's - a web page's Armenian text and its `armenian`,
`lower-armenian` and `upper-armenian` list markers are drawn in it, as
Chrome draws them on a Linux whose fontconfig gives it for Armenian
(one with DejaVu Sans installed gives that first).

Noto Sans CJK Regular (`FONTS:cjk.licence`, the same licence) is kana,
Hangul and the Han characters of Japanese, Chinese and Korean, with
Latin letters of its own: one file of 19.5 MB, a collection whose fonts
draw the characters the three languages share in one region's forms
each. Five of them are families - `cjk-jp` Japan's, `cjk-kr` Korea's,
`cjk-sc` China's, `cjk-tc` Taiwan's, `cjk-hk` Hong Kong's - and
`font.prefs` names `cjk-jp.font` as a fallback after Armenian's. It
is on every 64-bit machine's disk, the image one starts from out of RAM
among them.

Noto Color Emoji (`FONTS:emoji.licence`, the same licence) is the
emoji as pictures in their own colours: one file of 10.7 MB, 4046
glyphs of 136 by 128 pixels, scaled to the height a text is drawn in,
with a glyph for each sequence - a family, a skin tone, a flag, a
keycap. It is the family `emoji`, the last fallback `font.prefs`
names, so an emoji in a text of any font, a window's title or a file's
name is drawn from it (see [Fallback fonts](#fallback-fonts) for which
font an emoji goes to). Like Noto Sans CJK it is on every 64-bit
machine's disk.

STIX Two Math (`FONTS:math.licence`, the same licence) is a font of
mathematics: Latin and Greek in the styles a formula's letters take,
the operators, and the OpenType `MATH` table - the constants a fraction,
a root and a script are placed by, each glyph's larger variants and the
parts a stretched bracket is built of. It is the family `math`, the
generic family `math` (`GENERIC_MATH`) when `font.prefs` names no other,
which html.library sets a page's MathML in. It is on every 64-bit
machine's disk; an ESP32's has none, and a page's mathematics is drawn
in its serif there.

**What a font holds is what its source has**, under each character's
code point: Spleen's sizes from 16 rows up have Latin with its
extensions, Greek, Cyrillic, box drawing, blocks and Braille, close to
a thousand characters, its 8 and 12 rows a few hundred; the Go faces
Latin-1 and Latin Extended-A, Greek and Cyrillic, about 600 characters;
Liberation's nearly three times that; Noto Sans Devanagari its script
alone. A size rendered from an outline
has every character of its font file: most of them in its image
from the start, the others rendered when they are first drawn (see
[Outline fonts](#outline-fonts)). A character a font lacks is drawn
from its [fallback fonts](#fallback-fonts); where they lack it too, a
letter with marks is drawn as its base letter and anything else as the
font's stand-in.

**A size file is a FontImage, byte for byte.** It is read with one `Read`
into one allocation, checked (`check` and `sound`), and drawn from where
it lies; nothing in it is fixed up.

**A contents file** (`sdk/libs/diskfont/fontfile.zig`) is a
`ContentsHeader` - magic `PFCT`, version 3, count, checksum, and the
name the family's fonts give themselves (`family`, the typographic
family of its first file of outlines: "Noto Sans") - and one 144-byte
`FontContents` per entry: the file's path from `FONTS:`, its height,
drawn styles, flags, kind of pixels, nominal width, `outline` set for
an entry that is a TrueType or OpenType file (whose height is then 0,
and its styles the ones the file says it is drawn in), `face` for which
font of a collection that is, from 0, how heavy (`weight`, 1 to 1000)
and how wide (`stretch`, in tenths of a percent) an outline entry is
drawn, and the entry's place on a variable font's axes: `axis_count`
and up to `MAXFONTAXES` (8) `AxisValue`, an axis' tag and its value. Its
longwords add up to zero too. `fontfile.sound` checks one, `seal` sets
its checksum, `entryFor` and `outlineEntry` make entries. A contents
file of another version is refused: `C:FixFonts` writes it again.

**A variable font is a family with an entry a style.** Its one file is
listed up to four times - regular, bold, italic, bold italic - each
entry with the place on the axes where the font is that style, so
`OpenDiskFont` asked for bold renders the font at its bold weight and
does not thicken the regular one. A style is where the file's own
named instance of that name is ("Regular", "Bold", "Italic", "Bold
Italic"); where the file names none, `fontfile.variableEntries` makes
the place from what the axes mean - regular `wght` 400, bold `wght`
700, italic `ital` 1 or the far end of `slnt`, each held to the axis'
range - and a style the axes cannot give has no entry and is drawn by
the soft styles. An entry names the axes away from their default, at
most eight: the five every font means the same by (weight, width,
slant, italic, optical size) and three of a font's own. Dropping the
`.ttf` into a directory of `FONTS:` and running `C:FixFonts` is all
it takes; the host's `tools/fontconv` lists a variable file the same
way.

**A collection's fonts are families of one file** (diskfont.library
1.14). A collection is a file of several fonts, and each is a family
of its own: the file is on the disk once, in the first family's
directory, and that family's contents file lists it with `face` 0. The
others are contents files alone, with no directory, whose one entry
names the file where it is (`cjk-jp/NotoSansCJK-Regular.ttc`) and the
font by `face`. diskfont.library opens an entry's font of the file
(truetype.library's `TTA_FontIndex`) and reads the file once for all
of them: families whose contents files are in one directory and whose
entries name the same file render from the same bytes, which leave
memory with the last of their fonts. A collection dropped into a
directory of `FONTS:` is listed by `NewFontContents`, and so by
`C:FixFonts`, as its first font; the contents files of the others are
written on the host, `tools/fontconv <out> <family> --face N --in
<first family> <file>`.

A size dropped into a family's directory is found only through the
contents file: `C:FixFonts` writes every family's contents file again
from what is in its directory. A contents file with no directory is
removed, unless it is sound and every file it lists is there - a
family of another's collection - which is left as it is.

## diskfont.library

```zig
const df_lib = sys.OpenLibrary(sdk.diskfont.DISKFONTNAME, sdk.diskfont.DISKFONT_VERSION) orelse return;
defer sys.CloseLibrary(df_lib);
const dfb: *sdk.interface.diskfont.DiskfontBase = @ptrCast(df_lib);
const font = dfb.OpenDiskFont(&.{ .name = "spleen.font", .y_size = 20 }) orelse return;
defer gb.CloseFont(font);
```

**`OpenDiskFont`** answers a perfect match in memory at once.

**Bold and italic are a family's own faces where it has them**: asked for
`FSF_BOLD` or `FSF_ITALIC`, it tries the faces installed beside the family
first - `go-bolditalic.font`, `go-bold.font`, `go-italic.font` beside
`go.font`, each only for styles asked, the one drawing the most of them
first. A face is drawn in its styles, so the soft styles draw only what it
lacks: bold italic asked of a family with only a bold face is that face,
leaned. A family is installed as its own faces by naming them so.

Otherwise it reads the family's contents file - `FONTS:<name>`, or the
name as given when it holds a `:` - and:

- for a family with an outline, loads a size drawn at exactly that height
  and style if there is one, then takes a size of the outline already in
  memory at that height, and otherwise renders the outline at that
  height - in the styles its entry says it is drawn in, so a bold
  face renders as bold. Of several outline entries (a variable font's
  styles, since 1.13) the one nearest the bold and italic asked is
  rendered: one drawn in no style that was not asked, then the one
  drawn in the most of what was;
- without `FPF_DESIGNED`, looks for a source at the height asked, then at
  twice it, then at half it, in memory first and then on the disk,
  letting go of underline, then bold, then italic if none is found, and
  failing all of that takes the nearest size by `WeighTAMatch`; a source
  of another height is scaled to the height asked;
- with `FPF_DESIGNED`, takes the nearest size drawn, never a scaled one.

A size that fails its checks is passed over for the next best. Fonts are
loaded one at a time, whoever asks.

**A font it made is kept.** Once nobody holds it, it stays in memory for
the next caller, until memory runs short; then diskfont.library's own
low-memory handler frees such fonts one at a time.

**`AvailFonts(buffer, size, flags)`** lists what there is: fonts in memory
(`AFF_MEMORY`, with `AFF_SCALED` to count scaled ones too) and every entry
of every contents file in every directory of `FONTS:` (`AFF_DISK`). The
buffer holds an `AvailFontsHeader`, its entries from `avail_entries_at`
(`diskfont.availEntries` finds them), and the names they point at. It
answers 0, or how many bytes more it needed:

```zig
var size: u32 = 2048;
while (true) {
    const buffer = sys.AllocVec(size, exec.MEMF_ANY) orelse return;
    defer sys.FreeVec(buffer);
    const more = dfb.AvailFonts(buffer, size, diskfont.AFF_MEMORY | diskfont.AFF_DISK);
    if (more != 0) { size += more; continue; }
    const header: *const diskfont.AvailFontsHeader = @ptrCast(@alignCast(buffer));
    for (diskfont.availEntries(header)) |entry| use(entry.type, entry.attr);
    break;
}
```

Each entry is the TextAttr that opens the font and where it is:
`AFF_MEMORY`, `AFF_MEMORY | AFF_SCALED`, `AFF_DISK`, or
`AFF_DISK | AFF_SCALABLE` with a height of 0 for an outline - one entry
for each style a variable font is listed in.

**`NewScaledDiskFont(font, textAttr)`** makes a new size from any font:
every glyph scaled by the ratio of the heights, across and down alike,
each pixel the value of the old pixel under its middle - so ink stays ink,
coverage keeps its steps, colour keeps its entries. The result is the
caller's, one allocation freed with `FreeVec(font)` (after `RemFont` if
it was added).

**`NewFontContents(lock, "name.font")`** makes a contents file's image from
the family's directory; `DisposeFontContents` frees it. A variable font
there is read with truetype.library - its axes and named instances -
and listed an entry a style (since 1.13). Since 1.16 the file holds the
name the family's fonts give themselves, and each outline entry how
heavy and how wide it is drawn - its `OS/2` weight and width classes,
or its `wght` and `wdth` at the entry's place.

### A family by name, and the face nearest a weight

A program that names fonts as a document does - CSS's `font-family`,
`font-weight`, `font-stretch` and `font-style`, as svg.datatype reads
them - finds and opens a face with three calls (since 1.16):

- **`FindFamily(name, into, size)`** finds the family the name stands
  for: the one whose fonts call themselves that ("Noto Sans", in any
  case), else the contents file of the name with ".font" ("sans"). It
  answers the contents file's name, "noto-sans.font". Of a family and
  its faces, which give the same name, the family is the answer.
- **`GenericFamily(generic, into, size)`** names the family a generic
  one is: `GENERIC_SERIF`, `GENERIC_SANS`, `GENERIC_MONO`,
  `GENERIC_CURSIVE`, `GENERIC_FANTASY`, `GENERIC_MATH` (since 1.23), as
  `font.prefs` sets them (see [The system's fonts](#the-systems-fonts)).
  Left out, the first three are `serif.font`, `sans.font` and
  `mono.font`, `GENERIC_MATH` is `math.font`; the other two are none.
- **`OpenOutlineFontTagList(name, tags)`** opens the face of a family
  nearest what the tags ask - `DFA_Weight` (1 to 1000), `DFA_Stretch`
  (tenths of a percent), `DFA_Italic` - from the family's own outline
  entries and those of its faces (`-bold`, `-italic`, `-bolditalic`),
  as CSS chooses: the nearest width, then the slant, then the nearest
  weight in the order CSS gives. A variable face is then set on its
  `wght` and `wdth` to what was asked, and to the values `DFA_Axes`
  names after that - the later of two for an axis winning, so a
  document's own settings come last. The outline is closed with
  `CloseOutlineFont`; truetype.library's `FontMetrics` says the weight
  and width it is drawn at. `DFA_Palette` and `DFA_PaletteColours`
  (diskfont.library 1.19) open it in another palette of its `CPAL`
  table, colours of it replaced - CSS's `font-palette` and
  `@font-palette-values` -, for a program that paints its glyphs in
  colour (`GlyphPaints`): another outline of the one file in memory.

**A font from memory** (diskfont.library 1.19). `AddFontData(data,
length, tags)` adds a font a program has in memory - a page's
`@font-face`, as TrueType, OpenType, a collection, WOFF or WOFF2 - and
answers a handle, a `FontData`; `DFA_FontData` names it in the tags of
`OpenDiskFont` and `OpenOutlineFontTagList` in place of a family's
files, and the name asked only names the font made of it. The library
keeps its own copy: WOFF's tables unpacked by zlib, WOFF2's stream by
Brotli (compression.library 1.2) and its transformed glyphs and widths
written out again as TrueType has them. `RemFontData` removes it: what
nobody holds of it is freed at once, and the copy with the last size or
outline of it.

```zig
const font = dfb.AddFontData(woff2.ptr, @intCast(woff2.len), null) orelse return error.NotAFont;
defer dfb.RemFontData(font);
const tags = [_]utility.TagItem{
    .{ .tag = diskfont.DFA_FontData, .data = @intFromPtr(font) },
    .{ .tag = diskfont.DFA_Weight, .data = 700 },
    .{ .tag = diskfont.DFA_Em, .data = 16 * 64 },
    .{ .tag = utility.TAG_DONE, .data = 0 },
};
const size = dfb.OpenDiskFont(&.{ .name = "Page Sans", .y_size = 16, .tags = &tags }) orelse return;
defer gb.CloseFont(size);
```

`OpenDiskFont` makes a size of the same face from the same tags in
`TextAttr.tags`, and since 1.19 shapes its texts as CSS asks:
`DFA_Features` and `DFA_FeatureCount` switch the font's features on or
off (`font-feature-settings`, `font-variant-*`, `font-kerning`), and
`DFA_Language` names the language as BCP 47 writes it (`lang`), for the
forms a font has for it. Its `shape` hook passes both to
truetypeshaping.library's `ShapeText`, and its fallbacks are shaped the
same. A face asked again with the same features in the same order, a
language of the same four letters and the same palette is the face made
before; the face's own tags say what it was made with.

```zig
var family: [64]u8 = undefined;
if (!dfb.FindFamily("Noto Sans", &family, family.len) and
    !dfb.GenericFamily(diskfont.GENERIC_SANS, &family, family.len)) return;
const tags = [_]utility.TagItem{
    .{ .tag = diskfont.DFA_Weight, .data = 600 },
    .{ .tag = utility.TAG_DONE, .data = 0 },
};
const font = dfb.OpenOutlineFontTagList(@ptrCast(&family), &tags) orelse return;
defer dfb.CloseOutlineFont(font);
```

**A page's own fonts** (html.library 1.7) are made of these calls. The
faces a page's `@font-face` rules name (css.library 1.12's `FontFace`)
come before the system's families of the same name: of a family's faces
those CSS takes for a font group - the nearest width, slant and weight -
make one font, each character drawn in the first face whose
`unicode-range` holds it and the rest in the families after it in the
list. A face's file is fetched through the page's `html.FetchHook` the
first time a text has a character of its range, once for every face
that names the same address, added with `AddFontData` and removed when
the page is disposed of; `local()` names a family on FONTS:. A face is
opened at the em times its `size-adjust`, at its weight and width held
to its ranges, its `ascent-override`, `descent-override` and
`line-gap-override` the measures of its line. Every face, the system's
too, is opened with the features `font-kerning`, `font-variant-*`,
`font-variant-alternates` and `font-feature-settings` ask for - in CSS's
order, the face's own `font-feature-settings` first -, the language of
`font-language-override`, the palette of `font-palette` (a
`@font-palette-values` rule's for the faces of its families alone), and
on its axes where it varies (`DFA_Axes`): the optical size at the font's
size in pixels unless `font-optical-sizing` is `none`, then the face's
own `font-variation-settings`, then the property's. Where
a font has no small capitals of its own (`smcp`, `c2sc`, `pcap`, `c2pc`
in its `GSUB`), they are made of its capitals at 70% of the size, unless
`font-synthesis-small-caps` is `none`. Where a family has no face as
heavy or as slanted as asked, graphics' soft styles draw the rest over
the face it has (html.library 1.7), as Blink makes them: a bold where
the face is more than 200 lighter than asked - a page's own font where
600 or more is asked of a rule under 600 -, an italic where the face is
upright and a slant is asked, unless `font-synthesis-weight` or
`font-synthesis-style` is `none`. A bold made is a pixel wider a
character. A font with glyphs in colour
(`COLR`) has them painted from `GlyphPaints` by vector.library, in the
palette it was opened in.

## Outline fonts

`truetype.library` reads a TrueType or OpenType file and renders a size
of it into a FontImage of coverage - of colour, for a font of colour
pictures: `OpenOutline(bytes, size, tags)` checks the file
and keeps what rendering needs, `RenderFontImage(outline, rows, ranges,
count)` makes a size of the characters it has in the ranges asked for,
`CloseOutline` gives the outline back. The file's bytes stay
the caller's until then. The line is the font's ascender to its
descender, scaled to `rows`; each glyph's curves are flattened and the
area of each pixel inside the outline measured, kept in four bits. The
image has the characters of the ranges the font has a
glyph for - one it lacks is left out, so that graphics looks for it in
the font's fallbacks, and then for its base letter - and the font's
missing glyph as its default character, under
`fontimage.MISSING`, and the styles the file says it is drawn
in - `truetype.styleOf` reads them, bold and italic, from its `head`
table.

**Heights on whole rows** (truetype.library 1.10). Scaled to a size, a
letter's foot and top fall anywhere within a row, and an edge that
crosses a row shows as two rows half covered - a line of text looks
soft, and softer at one size than at the next. So three heights are
fitted to the rows of the size: the baseline lies on the row the image's
`baseline` names, the x height a whole number of rows above it and the
cap height a whole number above that, each the nearest to where the
scale puts it, the x height one row at least and the cap height one
more. A point between two of them keeps its share of the way from one
to the other; below the baseline and above the cap height it keeps its
distance. An `H` is then whole rows from its top to its foot at 9 rows
as at 40, and so is the flat of an `x`. Only heights move: the columns
and every advance are the outline's own, so a text is as wide as before
and a shaped run's positions hold.

The heights are the font's (`FontMetrics`' `x_height` and `cap_height`);
a font that says none has the top of its `x` and of its `H` taken, and
one without those letters, or a variable font away from its default
that says none, has its baseline on a row and no more. A font of
pictures has no heights to fit. Three heights are all that is fitted:
an upright stem may still fall between two columns, and a flat stroke
at another height - the bar of an `e` - between two rows; a font's own
hinting program is not run. `TTA_Plain` at `OpenOutline` opens an
outline that is rendered scaled and no more, for a program that holds
the rendering against the outline itself; `GlyphSegments` always gives
the outline as it is drawn.

diskfont.library does all of this for a family whose contents file lists
an outline: a program only asks `OpenDiskFont` for a height. It renders
what the font has of Latin (with IPA, the spacing modifiers and the
combining marks), Greek,
Cyrillic, general punctuation, currency, the letterlike symbols, box
drawing and blocks, and U+FFFD. A size costs a glyph rendered for each of
those the font has, once; the result is kept like a loaded font.

**Any other character the outline has is rendered when it is first
drawn** (diskfont.library 1.9): arrows, mathematical signs, another
script. The size has a `render` hook that has truetype.library render
the one glyph (`RenderGlyph`) at the size's height, and graphics keeps
it with the size until the size leaves memory. For that the size keeps
its outline open: the font file stays in memory, once for all the
sizes made from it, for as long as one of them is loaded - a few
hundred KiB for a face of Liberation, some 11 MiB for a font of every
emoji as colour pictures. A family's font file may have up to 64 MiB
(diskfont.library 1.12; 4 MiB before): it is read whole, so what a
machine opens is a matter of its memory, and `NewFontContents` passes
over a file there is no memory to read. A character the outline has no
glyph for goes on to the fallbacks as before.

**A text is shaped by the outline's layout tables** (diskfont.library
1.10). A size of an outline that has a `GSUB`, `GPOS` or `kern` table
has a `shape` hook, which has truetypeshaping.library lay each text out
(`ShapeText`, in the default language with the features that are on by
default): Liberation's pairs are kerned and a combining mark sits on
its letter, where the letter and the mark have no glyph of their own
together. The advances and offsets are the outline's, scaled to the
size and rounded a glyph at a time, so a glyph nothing moved keeps the
advance of its image. A glyph that is the one its character has by
itself is drawn from the image; any other - a ligature, another form
of a letter - is rendered by its number when it is first drawn, and
kept. The library is opened with the first such size and stays open
with diskfont; on a disk without it, and for an outline without those
tables (Go, Go Mono), text is drawn a character after the other.

**Glyphs as outlines** (truetype.library 1.2): a program that draws text
itself - at any size, turned, filled with a gradient - takes the glyphs
as shapes. `GlyphIndex(outline, code)` is a character's glyph, 0 for the
font's missing one; `GlyphMetrics` its advance, left side bearing and
box; `GlyphSegments` its outline as vector.library's verbs and points, in
the font's units with y up, ready for `AddSegments` through a matrix that
scales them and turns them over; `FontMetrics` the font's units per em,
ascender, descender, line gap, x and cap height, underline and strikeout
lines, and the most verbs and points one glyph takes; `Kerning(outline,
left, right)` what the `kern` table says of a pair.

**A glyph standing upright in a column** (truetype.library 1.17):
`GlyphVerticalMetrics(outline, glyph, &metrics)` is how far it moves the
point down the column (`advance`) and its vertical origin, the point of
the glyph set on the column's point: across, the middle of its
horizontal advance (`origin_x`); up, the top of its place
(`origin_y`). A font with vertical metrics (`vhea`, `vmtx`, `VORG`, and
a variable one's `VVAR`) gives them; in one without, the advance is the
line's height, ascender less descender, and the glyph's box is set in
its middle. A glyph turned sideways with the line takes its horizontal
measures instead.

**Fonts of cubic curves** (truetype.library 1.6). A font file keeps its
glyphs in one of two ways: as contours of quadratic curves (its `glyf`
table), or as programs that draw lines and cubic curves (its `CFF `
table; such a file starts with `OTTO` and is usually named `.otf`).
Both open, map, measure and render alike, a family's outline may be
either, and so may the fonts of a collection - Noto Sans CJK is ten
fonts of cubic curves over one table of 65535 glyphs. A font with both
tables is read by its `glyf`. `GlyphSegments` gives a glyph of cubic
curves as its program draws it: `SEG_MOVE`, then `SEG_LINE` and
`SEG_CUBIC` (two control points and the point the curve ends at), and
`SEG_CLOSE`. Its box in `GlyphMetrics` is that of its points, the
control points among them. Such a font does not say how large its
largest glyph is: `FontMetrics` gives `most_verbs` and `most_points` as
1283 and 2179 for it, and a glyph that takes more answers
`TRUETYPEERR_ROOM` with what it needs in `verb_count` and `point_count`,
to be asked for again with that room. `RenderGlyph` and
`RenderFontImage` take a glyph of any size. A program that cannot be
run - a number missing, an operator the format does not have, a
subroutine that is not there - is a glyph without ink that keeps its
advance. The programs' hints and the table's font matrix are passed
over. A variable font of cubic curves keeps them in a `CFF2` table,
which is read the same way (truetype.library 1.9, see below); a font
with both tables is read by its `CFF `.

**Fonts of pictures** (truetype.library 1.7). A font file may have no
outlines at all and keep each glyph as pictures drawn at one or more
sizes, its strikes: a bitmap font in an OpenType file (`.otb`: the
tables `EBLC` and `EBDT`, pictures of 1, 2, 4 or 8 bits a pixel), or an
emoji font (`CBLC` and `CBDT`: PNG files in strikes of 32 bits a
pixel). Such a font opens, maps, measures and renders like any other,
and a family's outline may be one. A font of coverage pictures renders
into `alpha4`, as an outline does; a font of colour pictures into
`rgba32`, each pixel its own red, green, blue and coverage - `image.kind`
of a `RenderGlyph` and the FontImage's `kind` say which, and graphics
draws either. A font with both pairs of tables is read by the colour
one, and a font that has outlines is drawn from those at every size:
its pictures are not read.

For a line of some height, the strike is taken whose em is the fewest
pixels no smaller than the line's em, among those that have a picture
of the glyph - the largest, when all are smaller. The picture is then
scaled by the line's em over the strike's, with its baseline on a whole
row: each pixel of the glyph is the mean of the picture over that
pixel's area, colour weighted by its coverage. At a strike's own size a
picture comes out pixel for pixel, so a bitmap font is as sharp as it
was drawn; smaller it is averaged, larger its pixels are spread, and
nothing is sharpened. A glyph's box is its scaled picture's, not cut to
its ink, so the bytes it takes follow from its measures alone:
`RenderGlyph` answers `TRUETYPEERR_ROOM` without reading the picture. A
picture that cannot be read - data cut short, a damaged PNG file, one
not the size its measures say - is its box with nothing in it, and a
glyph no strike has a picture of is one without ink that keeps its
advance. `GlyphMetrics` gives such a glyph the box of its largest
picture, in the font's units; the advance is the `hmtx` table's, as
any glyph's. `GlyphSegments` gives no verbs.

`OpenOutline` opens `compression.library` for a font of colour pictures -
it unpacks the PNG files - and holds it until `CloseOutline`; without
the library such a font does not open. Not rendered: pictures in
`sbix` (`GlyphPicture` hands them out, below), in `bloc` and `bdat`,
the formats 3 and 4 of a picture, and strikes of other bits a pixel
than their pair of tables has.

**Glyphs in colour** (truetype.library 1.17). A font that has outlines
may draw some of its glyphs in colour as well, in one of three ways,
and hands out how - for a program that draws vector shapes, as
svg.datatype does; `RenderGlyph` draws the outline.

- `GlyphPaints`: the glyph's layers of the `COLR` table, coloured from
  a palette of `CPAL` - the first, or the one `OpenOutline` was given
  (`TTA_Palette`, 1.19: a number, or the first the font marks for a
  light or a dark ground, `PALETTE_LIGHT` and `PALETTE_DARK`), with
  colours of it replaced (`TTA_PaletteColours`) as CSS's
  `@font-palette-values` replaces them -, as steps (`STEP_*`, a `PaintStep` each)
  in the font's units, y up: other glyphs' outlines filled with a
  colour or a linear, radial or sweeping gradient, inside clips of
  outlines and of boxes, through transforms, on layers put down in one
  of Porter and Duff's operators or a blend mode - what vector.library
  1.5 draws (`PAINT_SWEEP`, `BLEND_CLEAR` to `BLEND_XOR`). A gradient's
  stops follow it, sorted and spread from 0 to 1, and a colour the
  palette lacks is the text's own (`STEPF_FOREGROUND`). Both versions of
  the table are read, the second's variable paints at the outline's
  place on its axes; a graph deeper than 64 paints, of more than 16384
  or that reaches itself is no drawing.
- `GlyphDocument`: the SVG document of the `SVG ` table that draws the
  glyph - whole for one glyph, its element `glyph<n>` for a range - in
  the font's units from the glyph's point, y down; packed with gzip or
  not, as the table has it.
- `GlyphPicture`: the glyph's largest picture in colour, of `sbix` or of
  `CBDT` - a PNG file, or of `sbix` a JPEG or TIFF one - and where it
  goes in the font's units, a pixel's width and height with it.

A program draws a glyph by the first of the three the font has, and its
outline when it has none.

**Variable fonts** (truetype.library 1.8, those of cubic curves 1.9).
One file may hold a whole
family: its glyphs drawn once, and with them how far each point moves
along an axis - the weight (`wght`), the width (`wdth`), the slant
(`slnt`), the optical size (`opsz`), or one the font makes up. An
outline is such a font at one place on its axes, its instance, and
reads from then on as a font of that face: `OpenOutline`'s tags
`TTA_Axes` and `TTA_AxisCount` hand it a list of `AxisValue` - an axis'
tag and a value in the axis' own units, 650 for a weight between
Semibold and Bold. An axis the list does not name is at its default, a
value outside the axis' range is cut to it, and without the tags the
font is opened at its default. Two outlines of one file at two places
are two fonts; the file's bytes are shared, and neither is written.
diskfont.library does this for a family: a variable font in `FONTS:` is
listed with the place of each of its styles (see
[Fonts on the disk](#fonts-on-the-disk)), and `OpenDiskFont` and
`OpenOutlineFont` open it at the place of the styles asked.

`FontAxes(outline, axes, room)` answers how many axes the font has and
writes each one's tag, least, default and largest value, the value the
outline is at, the number of its name for `FontName`, and whether the
font would rather not have it shown to the user. `FontInstance(outline,
number, values, room)` lists the places the font's designer named -
Light, Regular, Black - by the number of the name and the values in the
form `TTA_Axes` takes, counted from 0 until the answer is 0.
`FontCoordinates(outline, coordinates, room)` gives the place as the
font's tables count it: an axis' distance from its default as a part of
the range on that side, bent by the font's `avar` table, in 14 bits of
fraction - what truetypeshaping.library takes for a font's positioning
at an instance.

At an instance a glyph's points are where the font's deltas put them
(`gvar`), a point no delta names moved along with its neighbours on the
contour; they are kept as fractions of a unit and not rounded, so that
a size rendered of them is the outline's and not that of a font
rounded first. The advances change by the font's `HVAR` table, or in a
font without it by the two side points of each glyph; the x height,
the cap height, the underline and the strikeout by `MVAR`. The
ascender, the descender and the line gap stay as they are, so that a
line of mixed weights keeps its height. `GlyphAdvance(outline, glyph)`
is a glyph's advance alone, at the outline's instance, read without
its outline: the call to measure a line with. `GlyphMetrics` reads a
varied glyph's points for its box and takes memory for that while it
runs.

Other tables of a variable font keep their numbers for the default and
name, beside a number, an item of a store of deltas: the data it is in
and its row there. `VariationDelta(outline, store, size, item, regions)`
(since 1.11) answers what such an item adds at the outline's place, in
the font's units and rounded once, a half upward - by the rule and the
code the advances and the measures are varied with, so a number is the
same wherever it is asked for. The store is any bytes, read within
`size` and nowhere else: the call is for the tables `FontTable` hands
out and the library does not read itself, `GDEF`'s store before all,
which a font's kerning and anchors name their items in.
`variationItem(data, row)` puts an item's two numbers together, and
`regions`, when it is not null, gets how many deltas the row has - what
the call read. At the default, for an item the store lacks and for a
store that is for another number of axes the answer is 0.

```zig
// What GDEF's store adds for item 3 of its first data.
var length: u32 = 0;
const gdef = tb.FontTable(outline, sdk.truetype.tableTag("GDEF"), &length) orelse return;
if (length < 18) return;
const at = @as(u32, gdef[14]) << 24 | @as(u32, gdef[15]) << 16 | @as(u32, gdef[16]) << 8 | gdef[17];
if (at == 0 or at >= length) return;
const more = tb.VariationDelta(outline, gdef + at, length - at, sdk.truetype.variationItem(0, 3), null);
```

A variable font of cubic curves (a `CFF2` table) has its deltas in the
glyphs' programs: a number is followed by one delta for each region of
the table's store, and becomes itself plus each delta as far as its
region counts at the outline's place. Such a font opens, lists its axes
and renders as the other kind does. Its advances change by `HVAR` and,
in a font without it, stay the same at every instance. A glyph is drawn
from where its program starts at every instance, so away from the
default its left side bearing in `GlyphMetrics` is the left of its box
there; the call runs the program and takes no memory. A program that
blends numbers the store has no deltas for is a glyph without ink that
keeps its advance.

```zig
// The font at a weight of 650.
const place = [_]sdk.truetype.AxisValue{.{ .tag = sdk.truetype.tableTag("wght"), .value = 650 }};
const tags = [_]sdk.utility.TagItem{
    .{ .tag = sdk.truetype.TTA_Axes, .data = @intFromPtr(&place) },
    .{ .tag = sdk.truetype.TTA_AxisCount, .data = place.len },
    .{},
};
const outline = tb.OpenOutline(bytes.ptr, size, &tags) orelse return;
defer tb.CloseOutline(outline);

// Its axes, and where the outline is on each.
var axes: [8]sdk.truetype.Axis = undefined;
const count = @min(tb.FontAxes(outline, &axes, axes.len), axes.len);
for (axes[0..count]) |axis| {
    // axis.tag, axis.minimum <= axis.value <= axis.maximum
}
```

`C:test/Axes <file>` lists a font's axes and draws a line at each place
it names.

Not read: an `avar` table of version 2, the `HVAR` table's own deltas
for the left side, and the deltas a `CFF2` table has for its hints. A
font of more than 32 axes is opened at its default. The
fonts a family lists (`diskfont.library`) are opened at their default
too: a family does not yet name an instance.

**The file** (truetype.library 1.4). A file is one font or a collection
of several (`ttcf`): `truetype.fontCount(bytes)` says how many, and
`OpenOutline`'s tag `TTA_FontIndex` which of them is opened - the first
without it. An outline is not written once it is opened, and each call
keeps what it works with to itself, so any number of tasks use one
outline at once.

Of a font's character maps a Unicode one is read, the one that reaches
furthest: formats 12, 13, 10, 4, 6 and 0. A symbol font is read by its
own map, with its characters where the font puts them (U+F020 to U+F0FF
mostly). `GlyphVariant(outline, code, selector)` is the glyph a character
is drawn with when a variation selector follows it (the map's format
14): the sequence's own glyph, the character's where the font says the
two look the same, 0 where it has no such sequence - U+FE0F after a
symbol asks for its picture in colour, U+FE0E for its form as text.

`FontName(outline, name, buffer, room)` writes one of the font's names -
`TTNAME_FAMILY`, `TTNAME_STYLE`, `TTNAME_FULL`, `TTNAME_VERSION` and the
others of the `name` table, by number - in UTF-8, in English where the
font has it, and answers the bytes the whole name takes: `room` or more
says the buffer holds only its start. `FontTable(outline, tag, &length)`
hands out a table of the font as it lies in the file, for a reader of
what the library does not read itself:
`truetype.tableTag("GSUB")` names it, and the table's place and size are
checked against the file, nothing within it.

```zig
const tags = [_]sdk.utility.TagItem{
    .{ .tag = sdk.truetype.TTA_FontIndex, .data = 1 },
    .{ .tag = sdk.utility.TAG_DONE, .data = 0 },
};
const outline = tb.OpenOutline(bytes.ptr, size, &tags) orelse return;
defer tb.CloseOutline(outline);
var family: [64]u8 = undefined;
_ = tb.FontName(outline, sdk.truetype.TTNAME_FAMILY, &family, family.len);
const heart = tb.GlyphVariant(outline, 0x2764, 0xFE0F);
var length: u32 = 0;
const gsub = tb.FontTable(outline, sdk.truetype.tableTag("GSUB"), &length);
```

```zig
const of = dfb.OpenOutlineFont("sans.font", sdk.graphics.FSF_BOLD) orelse return;
defer dfb.CloseOutlineFont(of);
var fm: sdk.truetype.FontMetrics = .{};
tb.FontMetrics(of.outline, &fm);
const glyph = tb.GlyphIndex(of.outline, 'A');
var segments = sdk.truetype.Segments{ .verbs = &verbs, .points = &points, .verb_room = verbs.len, .point_room = points.len };
if (tb.GlyphSegments(of.outline, glyph, &segments) == sdk.truetype.TRUETYPE_OK) {
    _ = vb.AddSegments(path, &verbs, segments.verb_count, &points, segments.point_count);
}
```

**`OpenOutlineFont(name, style)`** (diskfont.library 1.4) finds the
outline as `OpenDiskFont` finds a size: the family's faces for the styles
asked, then the family. Its `style` says which of them the face draws -
what it does not, the program draws itself. The outline is read once and
shared by everyone who opens it; `CloseOutlineFont` gives it back, and
it is freed when memory runs low and nobody holds it.

**Shaping** (truetypeshaping.library 1.0). A font says more than which
glyph a character has: its `GSUB` table replaces glyphs - two letters by
their ligature, a letter by the form it has beside its neighbours - and
its `GPOS` table sets them: a pair closer or apart, a mark onto the
glyph it belongs to, the letters of a joined script so that they meet.
`ShapeGlyphs(outline, script, direction, language, features, run)`
applies both to a run of glyphs. The run is an array of `ShapedGlyph`,
each with its `glyph` and its `cluster` - the place in the text it
stands for - and comes back with the glyphs it is drawn with, each with
its `advance` and its `x_offset` and `y_offset` in the font's units, in
the order they are drawn from left to right. A ligature has the lowest
cluster of its parts, so a caret or a selection still finds the text a
glyph stands for.

What each character of a text is - its script, how it joins its
neighbours, its class in the bidirectional algorithm, the bracket it
pairs with, the characters it is made of - the library asks
unicode.library, whose tables for these only the 64-bit machines' ROMs
carry: truetypeshaping.library is on their disks alone (since 1.13).

The script and the language are the font's four-letter names
(`scriptTag("latn")`, `languageTag("TRK ")`), or the defaults. The
features are a list ended by a tag of 0: each with its tag, a `value` -
0 switches it off, a number from 1 picks one of the forms a feature
offers - and the clusters `first` to `last` it holds for, the whole run
when they are left alone. The call applies what it is given and nothing
else: `liga` and `kern` are features like any other. A font without the
tables, or without the feature, gives the run back with the advances the
font has for its glyphs.

```zig
const tts = sdk.truetypeshaping;
var glyphs: [16]tts.ShapedGlyph = undefined;
for ("office", 0..) |letter, place| {
    glyphs[place] = .{ .glyph = tb.GlyphIndex(outline, letter), .cluster = @intCast(place) };
}
var run: tts.ShapedRun = .{ .glyphs = &glyphs, .room = glyphs.len, .count = 6 };
const features = [_]tts.Feature{
    .{ .tag = tts.featureTag("liga") },
    .{ .tag = tts.featureTag("kern") },
    .{},
};
if (sb.ShapeGlyphs(outline, tts.scriptTag("latn"), tts.TTS_LEFT_TO_RIGHT, tts.TTS_LANGUAGE_DEFAULT, &features, &run) == tts.TTS_OK) {
    var x: i32 = 0;
    for (glyphs[0..run.count]) |shaped| {
        // Draw shaped.glyph at x + shaped.x_offset, shaped.y_offset.
        x += shaped.advance;
    }
}
```

`TTSERR_ROOM` says the shaped run has more glyphs than the array holds,
and `count` how many. What a font can ask for is bounded - a sequence of
64 glyphs, lookups calling each other 8 deep, a run growing to 64 times
its length, and each table's work on a run: 65536 pieces a glyph, a
million for a short run, where a piece is a subtable looked at for a
glyph, a rule tried, a glyph compared - so that a call's time follows
the run's length and not what a table's numbers say. Tables that are
not sound shape to something or to nothing, and are never read past
their end.

A variable font opened at an instance (`TTA_Axes`) is shaped there
(since 1.3): each glyph has that instance's advance, a kerning and the
point a mark is attached at are the default's plus what the font's
store of deltas (in `GDEF`) adds at that place, and where a font
replaces a feature's lookups under conditions on its axes - another
form of a letter from some weight on - the instance decides. The
library asks truetype.library for the place (`FontCoordinates`), for
the advances (`GlyphAdvance`) and, since 1.4, for what an item of the
store adds (`VariationDelta`; the library does not open without
truetype.library 1.11). So a caller names the instance once, to
`OpenOutline`, and a kerning is varied by the code an advance is. Not
read: vertical advances, and the adjustments a font
makes for single sizes in pixels. `C:test/Axes <file> SHAPED` prints
and draws a line shaped at each place a font names.

**A text** (since 1.1). `ShapeText(outline, text, length, direction,
language, features, run)` takes the text itself, in UTF-8, and does what
a caller of `ShapeGlyphs` would do by hand. It cuts the text into
stretches of one script (unicode.library's `CharScript`, a code point
of none read as its neighbours) - a space, a digit, a comma and a mark
belong to the stretch before them - and shapes each by what the font
lists for that script. A stretch is first made the characters the font draws it
with: a letter and a mark behind it become the one character there is
for the two where the font has its glyph, a character the font lacks
becomes its parts where it has those, and the marks on a letter are put
in the order of their combining classes - so a text draws the same
however it spells a letter, and a font's lookups find the marks in one
order. A space of a set width the font lacks (U+2000 to U+200A, U+202F,
U+205F, U+3000) is its space with the width the character says, and the
non-breaking hyphen its hyphen (since 1.2). Each character becomes its
glyph, and a character with a variation selector the glyph the font has
for the two. The features a
text is set with are applied without being asked for: `rvrn`, `ccmp`,
`locl`, `rlig`, `liga`, `clig`, `calt` and `rclt` replace; `kern`,
`mark`, `mkmk`, `curs`, `dist`, `abvm` and `blwm` place; and where
`GPOS` has no kerning the font's `kern` table is asked. The characters
a text does not show - the soft hyphen, the joiners, the marks of
direction - are taken out once the glyphs are replaced, and a mark's
advance becomes 0.

Devanagari is shaped by its syllables (since 1.5). A syllable is a
consonant or a vowel letter with what is written on it: the consonants
a halant joins to it, a nukta, vowel signs, the signs above. In each
the base is found - the last consonant the font has no form of below or
behind another - and the forms are asked for in the order a font's
rules are written for: `nukt`, `akhn`, `rphf`, `rkrf`, `pref`, `blwf`,
`abvf`, `half`, `pstf`, `vatu`, `cjct`, each within its syllable, the
half forms for the consonants before the base, the reph for a ra with a
halant at the start. Then the vowel sign written to the left of its
consonants and the reph go to where they are drawn, and `init`, `pres`,
`abvs`, `blws`, `psts` and `haln` are applied with the features of any
text, but for `liga`. A joiner (U+200D) behind a halant asks for the
half form, a non-joiner (U+200C) for the consonant with its halant. A
letter with a nukta draws the same written as one character or as two.
A font that lists the script under the older tag `deva` is given the
halant behind the consonants, as its rules expect it.

A cluster is the byte of the text a glyph's character starts at, and a
feature's `first` and `last` count bytes too. `features` lists what is
wanted besides: a tag with the value 0 leaves one of the usual features
out - for the whole text, or for the bytes named - and any other tag
adds its feature. `run` needs its array and `room` only.

```zig
const text = "Waffle, 1/2";
var glyphs: [32]tts.ShapedGlyph = undefined;
var run: tts.ShapedRun = .{ .glyphs = &glyphs, .room = glyphs.len };
// Without the usual ligatures, with old-style figures for the "1/2".
const features = [_]tts.Feature{
    .{ .tag = tts.featureTag("liga"), .value = 0 },
    .{ .tag = tts.featureTag("onum"), .first = 8, .last = 10 },
    .{},
};
if (sb.ShapeText(outline, text.ptr, text.len, tts.TTS_LEFT_TO_RIGHT, tts.TTS_LANGUAGE_DEFAULT, &features, &run) == tts.TTS_OK) {
    var x: i32 = 0;
    for (glyphs[0..run.count]) |shaped| {
        // Draw shaped.glyph at x + shaped.x_offset, shaped.y_offset;
        // it stands for the text from byte shaped.cluster on.
        x += shaped.advance;
    }
}
```

The whole text is read in the one `direction`, and one read from right
to left comes back turned around, its last stretch first, a bracket and
the other characters Unicode mirrors drawn as their mirror images
(since 1.11). Since 1.11 a stretch of Arabic, Syriac, N'Ko, Mongolian
or another script whose letters join is shaped with its joined forms:
each letter takes `isol`, `init`, `medi` or `fina` by its neighbours'
joining types (`CharJoining`), the marks between them passed over, Syriac's Alaph also
`fin2`, `fin3` and `med2`, and each form's lookups are applied before
the next form's and before the ligatures. The marks of Arabic that
change their letter - the hamza above and below, the small high seen
and their kind - go before the other marks on their side of it. Syriac's
abbreviation mark, cut into pieces by the font's `stch`, is drawn over
the whole word behind it: the pieces repeated to its width, in the
middle of it. A text of Arabic in a font without the joining forms'
features - an older font made of the presentation forms - is drawn with
the glyphs it has for those characters: each letter in its form, then
66 ligatures of the forms put together, lam with alef among them. The syllables of the
scripts of India other than Devanagari are not made. A syllable that is not
whole is drawn as written, with no dotted circle for the letter it
lacks. A character the font has no form of is the missing glyph.

**A text of both directions** (truetypeshaping.library 1.11) is cut by
`BidiLevels(text, length, direction, levels)`: Unicode's bidirectional
algorithm gives each character of the UTF-8 text a level - even read
from left to right, odd from right to left - written to `levels`, a
byte for each byte of the text. `direction` is the paragraphs' own:
`TTS_LEFT_TO_RIGHT`, `TTS_RIGHT_TO_LEFT`, or `TTS_FIRST_STRONG` for
each by its first letter that has one. Embeddings, overrides and
isolates (U+202A to U+202E, U+2066 to U+2069) are followed 125 deep, and
paired brackets take the direction of what they hold. The caller
shapes each stretch of one level in its direction and orders the
stretches: from the highest level down to the lowest odd one, each row
at that level or above is turned around.

```zig
const text = "Hello, \xd7\xa9\xd7\x9c\xd7\x95\xd7\x9d!";
var levels: [text.len]u8 = undefined;
if (sb.BidiLevels(text, text.len, tts.TTS_LEFT_TO_RIGHT, &levels) == tts.TTS_OK) {
    // The Hebrew word's bytes are at 1, the rest at 0.
}
``` Where a font
has no `GPOS`, a mark left on its letter moves back onto it by its
advance and is not set by its outline's box. svg.datatype lays its text
out with this call.

**A glyph by its number** (truetype.library 1.5). A shaped run names
glyphs, and many of them - a ligature, the form a letter has at the end
of a word - have no character a font image could list them under.
`RenderGlyph(outline, glyph, rows, image)` renders one glyph for a line
`rows` tall into the caller's bytes, the way a font image has a glyph:
`image.glyph` is its box and advance (a `fontimage.Glyph`: `left` from
the point, `top` down from the top of the line, `pitch` bytes from one
row to the next), `image.kind` says what the bytes are (`alpha4`, or
`rgba32` of a font of colour pictures), and `image.size` how many of them were written. The glyph comes out byte for
byte as `RenderFontImage` renders it at that height, its heights on the
same rows, so text drawn from
an image and glyphs drawn by number are one font. `TRUETYPEERR_ROOM`
says the bytes were too few: `size` and the box are set and nothing is
written. A glyph with no ink is `TRUETYPE_OK` with no bytes and its
advance; a font with neither outlines nor pictures has none to render
(`TRUETYPEERR_GLYPH`). A shaped run's advances and offsets are in the
font's units, and `rows` over the font's ascender less its descender
makes them pixels of this line.

```zig
var fm: sdk.truetype.FontMetrics = .{};
tb.FontMetrics(outline, &fm);
const line = fm.ascender - fm.descender;
var bytes: [4096]u8 = undefined;
var image = sdk.truetype.GlyphImage{ .pixels = &bytes, .room = bytes.len };
var x: i32 = 0;
for (glyphs[0..run.count]) |shaped| {
    if (tb.RenderGlyph(outline, shaped.glyph, 24, &image) == sdk.truetype.TRUETYPE_OK) {
        const left = @divFloor((x + shaped.x_offset) * 24, line) + image.glyph.left;
        const top = image.glyph.top - @divFloor(shaped.y_offset * 24, line);
        // image.glyph.width by image.glyph.rows pixels of coverage in
        // bytes[0..image.size], drawn at left, top of the line.
    }
    x += shaped.advance;
}
```

## The system's fonts

intuition.library holds three fonts, by `SYSFONT_*`:

| | Used for |
|---|---|
| `SYSFONT_SCREEN` | screens' title bars and menus |
| `SYSFONT_DEFAULT` | text in windows and gadgets that name no font |
| `SYSFONT_FIXED` | consoles; always a fixed-width font |

Each is pospaz from the ROM until set. Pospaz has ASCII, Latin-1 and
what code page 1252 adds to it - `€`, the curly quotes, dashes, `…`,
`™`, `Œ œ Š š Ž ž Ÿ` and a few more; another letter with marks is drawn as
its base letter, and anything else as a box. `SetSystemFonts(screen, default,
fixed)` sets them for everything opened from then on (a proportional fixed
font is refused); `OpenSystemFont(which)` opens one for a program that
wants to match them. A screen takes the screen font unless given
`SA_Font` or `SA_SysFont`; a window's text takes the default font unless
`WA_SysFont` names another - a console asks for `SYSFONT_FIXED`. A title
bar is always in its screen's font. Screens and windows already open keep
the fonts they were made with.

`C:SetPrefs` sets them at boot from `ENV:Sys/font.prefs`, one line - on
the disk the Go faces at the height of the ROM's pospaz, so a window laid
out for one fits in the other:

```
SCREEN=go.font/16 DEFAULT=go.font/16 FIXED=go-mono.font/16
```

A size is in rows, or in points with `P` after it. A fourth,
`ICON=family/size`, is the font of the names under the desktop's icons;
left out, the desktop takes `DEFAULT`'s, and `C:SetPrefs` leaves it to
the desktop. Two more are a document's: `DOCUMENT=family/size` is what
text.datatype sets a document's text in - a Markdown file in MultiView -
and `CODE=family/size` the code in it and a plain text file; left out,
they are `DEFAULT`'s and `FIXED`'s. text.datatype reads them itself as
it opens a document, sizes its headings from `DOCUMENT`'s size, and
finds a family's bold and italic by name - `go-bold.font`,
`go-italic.font`, `go-bolditalic.font` beside `go.font` - drawing the
style over the nearest face it has where there is none. The disk's line:

```
SCREEN=go.font/16 DEFAULT=go.font/16 FIXED=go-mono.font/16 DOCUMENT=go.font/18 CODE=go-mono.font/15
```

The line may also name what CSS's generic families are for a document
that asks for them - an SVG picture's text, a web page's mathematics -
each a family without a size: `SERIF=`, `SANS=`, `MONO=`, `CURSIVE=`,
`FANTASY=` and `MATH=`. Left out, the first three are `serif.font`,
`sans.font` and `mono.font`, `MATH` is `math.font`, and a document that
asks for a handwriting or a decorative font gets none - svg.datatype
then draws it in a serif. diskfont.library's `GenericFamily` reads them
as they are now. The disk's line names the first three.

Prefs' Fonts page sets all six, and the generic families. `SetPrefs SHOW` prints the three in use; a program reads and sets them with `GetPrefs` and
`SetPrefs` (`IPREFS_ScreenFont`, `IPREFS_DefaultFont`,
`IPREFS_FixedFont`). The boot shell's window opens after `C:SetPrefs`,
so it is in the fonts the file names.

## Fallback fonts

No font has every character. The line of `font.prefs` may end with the
families to look in for one a text's font lacks:

```
SCREEN=go.font/16 DEFAULT=go.font/16 FIXED=go-mono.font/16 FALLBACK=sans.font,spleen.font
```

The line the disk carries ends with
`FALLBACK=devanagari.font,arabic.font,armenian.font,cjk-jp.font,emoji.font`:
Devanagari, Arabic, Armenian, then kana, Hangul and Han characters in Japan's forms - `cjk-sc.font`,
`cjk-tc.font`, `cjk-hk.font` or `cjk-kr.font` in its place draws them
in China's, Taiwan's, Hong Kong's or Korea's - and last the emoji as
pictures in their own colours. A family a disk does not have is passed
over.

`FALLBACK` is family names with commas between and no blanks, at most
eight (`graphics.FONT_FALLBACKS`), each once, and no sizes: a fallback
is always as tall as the font it stands in for. Prefs' Fonts page has a
field for the list.

diskfont.library reads the key from `ENV:Sys/font.prefs` whenever
`OpenDiskFont` makes a font - loads, renders or scales one - and gives
the font its chain before anyone can draw with it: each family of the
list opened at the font's height, as `OpenDiskFont` opens a family asked
for without `FPF_DESIGNED`, so a bitmap family without that size is
scaled to it and an outline rendered at it. The chain is in the order
written. graphics' `Text`, `TextLength`, `TextExtent` and `TextFit` then
take a character the font has no glyph for from the first font of the
chain that has one, and draw it on the text's own line (see
[Drawing text](#drawing-text)): no line grows taller for a fallback, and
a program measures and draws as it does without one.

What to know:

- **A family of the list falls back to the families after it**, whether
  it is opened as a fallback or by its own name, so no font comes back
  to itself. With the list above, a text in `sans.font` looks in
  `spleen.font`, and one in `spleen.font` in neither.
- **An emoji goes by its form before the order** (graphics.library
  0.44): a picture to the first font of the chain that draws it in its
  own colours, text to the first that draws it in the pen, wherever in
  the list the fonts stand - see
  [Text a font shapes](#text-a-font-shapes).
- **A font keeps the chain it was made with.** A changed list is seen in
  fonts made after it; a font in memory - the system's fonts are, from
  boot - keeps its own until it has left memory, which for those is the
  next start.
- **What cannot be had is passed over**: a family that is not
  installed, one that cannot be made at the height, a font a program
  added to graphics' list under a listed name. A font of the ROM's
  (`pospaz.font` at 8 or 16 rows) is taken as it is and ends the chain,
  so name it last.
- **A fallback stays in memory as long as the font that names it**, with
  nobody holding it open; when memory runs short the font goes first and
  then what it fell back to.
- **Each fallback is a whole font at that height**: a text in three
  sizes with two fallback families has six more fonts in memory, an
  outline family's rendered with every character diskfont renders into
  a size's image.
- **An outline fallback's file is in memory from the first font on.**
  An outline is read whole when its family is first opened, and every
  font made opens its fallbacks: with `cjk-jp.font` on the list the
  system holds the collection's 19.5 MB from its start - once, for
  every size and for each of the file's families - and with
  `emoji.font` Noto Color Emoji's 10.7 MB. Their characters are
  rendered as they are first drawn, an emoji's picture unpacked and
  scaled once for a size and kept with it.
- **A fallback is asked for by its name and the height alone**, not in
  the style of the text: a bold or italic text takes the characters it
  lacks from the family as the list names it, `devanagari.font`'s
  upright in a text of `go-bold.font`.
- **A console keeps its cells.** A character from a fallback whose
  advance is not the console font's is drawn in the middle of its cell;
  one that is wider reaches into the cells beside it - in a row's first
  and last cell only into the one beside it -, so a fallback for
  `FIXED` is best a fixed-width family of about that font's width. With
  a font that shapes its text - the console's or a fallback - a run of
  cells that would not come out a cell a character is drawn a cell at
  a time, each character set by itself. A cell that keeps marks is
  drawn the same way, its character and the marks as one text, so they
  stand where the font's mark tables put them; in a font that does not
  shape its text they are drawn behind the character, and a mark none
  of the fonts has is drawn as the default character.
- **An emoji in a console is its characters, each in its own cells**
  (console.device 0.11). A picture by default takes two cells and is
  drawn in its colours in the middle of them; the joiner, a selector
  and a keycap's mark take none and stay in the cell of the character
  before them, so a copy gives back every byte. A family of three is
  its three people over six cells, a thumb with a skin tone the thumb
  and the tone over four, a flag its two letters, a cell each. A
  character one cell wide that U+FE0F asks the picture of - a keycap's
  digit, `☀️` - is drawn in its text form, since a cell has no room
  for the picture: the digit from the console's font, `☀` from the
  first font of the chain that draws it in the pen. Where no such font
  has the character (`❤`) the picture is drawn for it and reaches
  into the cells beside it. A flag's two letters are a picture each,
  two cells wide in its one cell, so they lie over one another.
- A font a program makes itself (`AddFont`) has no fallback unless the
  program sets `fallback` before adding it, to a font it keeps open for
  as long; graphics walks at most eight fonts of a chain.

## Making a font yourself

A program or library can put a font of its own on graphics' list. Build a
FontImage (at compile time with `fontimage.build`, or by hand at run time
with its checksum from `fontimage.checksumOf`), put a `TextFont` in front
of it in the same allocation, name it, and add it:

```zig
/// The font first, the image right after it: one allocation.
const MyFont = extern struct { font: sdk.graphics.TextFont };

const memory = sys.AllocVec(@sizeOf(MyFont) + image_size, exec.MEMF_ANY) orelse return;
const mine: *MyFont = @ptrCast(@alignCast(memory));
const image: [*]align(4) u8 = @ptrCast(@alignCast(@as([*]u8, @ptrCast(memory)) + @sizeOf(MyFont)));
// ... fill image[0..image_size] ...
mine.* = .{ .font = .{ .node = .{ .name = "my.font" }, .image = @ptrCast(image) } };
if (!gb.AddFont(&mine.font)) return;          // the image did not hold together
// ... later, when done:
if (gb.RemFont(&mine.font)) sys.FreeVec(mine); // true once nobody holds it
```

- The `TextFont`, its name and its image stay yours; graphics only holds
  the font on its list and counts who has it open.
- `AddFont` refuses an image that does not hold together.
- `RemFont` answers false while anything has the font open, and true once
  it is off the list - also when it was not on it - so true means it is
  safe to free.
- Where waiting is not allowed (a low-memory handler),
  `AttemptRemFont` does the same without waiting, and answers false when
  the list is busy.
- `LockFonts`, `NextFont` and `UnlockFonts` walk the list to read what is
  on it.

### Glyphs made when wanted

A font need not hold every glyph in its image (graphics.library 0.41).
Set `TextFont.render` to a hook before `AddFont`, and graphics calls it
for a character the image has no glyph for, the first time a text with
it is drawn or measured - with the font as the hook's object and a
`GlyphRequest` as its message:

```zig
/// One glyph the image lacks, written where graphics keeps it.
fn makeGlyph(hook: *sdk.utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    _ = hook;
    const mine: *MyFont = @ptrCast(@alignCast(object.?));
    const request: *sdk.graphics.GlyphRequest = @ptrCast(@alignCast(message.?));
    if (request.flags & sdk.graphics.GLYPHREQ_NUMBER != 0) return sdk.graphics.GLYPH_NONE;
    const shape = shapeOf(mine, request.which) orelse return sdk.graphics.GLYPH_NONE;
    const kind = mine.font.image.kind;
    const pitch = sdk.graphics.fontimage.pitchOf(kind, shape.width);
    request.kind = kind;
    request.size = pitch * shape.rows;
    request.glyph = .{
        .width = shape.width,
        .rows = shape.rows,
        .top = shape.top,
        .advance = shape.advance,
        .pitch = @intCast(pitch),
    };
    if (request.size > request.room) return sdk.graphics.GLYPH_ROOM;
    paint(shape, request.pixels, pitch);
    return sdk.graphics.GLYPH_OK;
}

mine.hook = .{ .entry = &makeGlyph };
mine.font.render = &mine.hook; // before AddFont, and never again
```

- **The request** names a character (`which` a code point) or, with
  `GLYPHREQ_NUMBER` in `flags`, a glyph by the font's own number - what
  a shaped text asks for. A font that has no numbers answers
  `GLYPH_NONE` to those.
- **The hook writes the pixels where they stay**: `room` bytes at
  `pixels`, rows of `glyph.pitch` bytes one after another, of the
  image's own kind. It sets `size`, `kind` and `glyph` (its `data` is
  not read) and answers `GLYPH_OK`. A glyph without ink - a blank - has
  a width or rows of 0 and only its advance.
- **`GLYPH_ROOM`** with the bytes needed in `size` when they are more
  than `room`: graphics makes the room and asks a second time.
  **`GLYPH_NONE`** for a character the font has nothing for: graphics
  keeps that too and does not ask again, and the character goes to the
  fallbacks. **`GLYPH_LATER`** when it could not be made this time - no
  memory: nothing is kept, the text is drawn without the glyph, and the
  next text asks again.
- **What comes back is checked**: a glyph of another kind than the
  image's, with rows shorter than its width needs, or with more rows
  than bytes written, is kept as no glyph.
- **The hook runs on the task that draws**, on its stack, while
  graphics holds the lock of the font's kept glyphs: one glyph is made
  once, and a second task wanting a glyph made waits for the first. So
  the hook waits for nothing itself - no file, no lock a drawing task
  could hold - and draws no text.
- **The glyphs are graphics' own**, in system memory, kept from
  `AddFont` until the font leaves the list (`RemFont`, `AttemptRemFont`)
  and freed there. They only grow in between: a font that is always
  open holds every glyph it was ever asked for. A font never added to
  the list has no place to keep them, and draws from its image alone.
- `TextLength`, `TextExtent` and `TextFit` make glyphs as `Text` does,
  so with such a font they may wait for another task, and no spinlock
  may be held around them.

### Text a font shapes

A font may say how a whole text is set, not only what each character
looks like (graphics.library 0.42). Set `TextFont.shape` to a hook
before `AddFont`, and graphics calls it for a text drawn or measured
with the font - with the font as the hook's object and a
`ShapeRequest` as its message:

```zig
/// The glyphs of one text and where each goes.
fn shapeText(hook: *sdk.utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    _ = hook;
    const mine: *MyFont = @ptrCast(@alignCast(object.?));
    const request: *sdk.graphics.ShapeRequest = @ptrCast(@alignCast(message.?));
    const text = request.text[0..request.length];
    var made: u32 = 0;
    var at: usize = 0;
    while (at < text.len) {
        const start = at;
        const char = sdk.utility.utf8.next(text, &at);
        if (made < request.room) {
            request.glyphs[made] = .{
                .which = char,
                .cluster = @intCast(start),
                // A pair this font sets closer: the first gives way.
                .advance = advanceOf(mine, char) - tighter(mine, char, text[at..]),
            };
        }
        made += 1;
    }
    request.count = made;
    return if (made > request.room) sdk.graphics.SHAPE_ROOM else sdk.graphics.SHAPE_OK;
}

mine.shaper = .{ .entry = &shapeText };
mine.font.shape = &mine.shaper; // before AddFont, and never again
```

- **The answer is the glyphs in the order they are drawn**, left to
  right, each a `PlacedGlyph`: `which` a character - the glyph the font
  draws that character with when it stands alone - or, with
  `GLYPHREQ_NUMBER` in `flags`, a glyph by the font's own number, which
  the font's `render` hook makes; `advance`, how far the point moves
  past it, none for a mark set on its letter; `x` and `y`, where it is
  drawn from the point, right and up; all in pixels at the image's
  height.
- **`cluster`** is the byte of the text the glyph came of - of several
  characters drawn as one glyph, the first. graphics cuts the text
  into its own clusters (unicode.library's `ClusterEnd`: a letter with
  its marks, a conjunct with its vowel sign, a flag, pictographs a
  joiner makes one) and takes a glyph for the cluster the byte it
  names lies in: a cluster is drawn from one font, fits or does not
  fit as a whole, and has a place before and after it and none inside.
  Glyphs that name one byte for several clusters - a ligature - have
  their width split evenly among those, unless the hook says where
  the characters part: it then gives the glyph its first character's
  share as its `advance` and puts a glyph of `GLYPHREQ_SPACE` behind
  it for each further character - nothing drawn, the character's byte
  as its `cluster`, its share as its `advance`. diskfont.library's
  hook does so where the font names the places inside the glyph
  (truetypeshaping.library's `LigatureCarets`, `GDEF`'s list of
  ligature carets), so the cursor in `fi` stands where the font puts
  it.
- **`SHAPE_ROOM`** with the glyphs needed in `count` when they are more
  than `room`: graphics makes the room and asks a second time.
  **`SHAPE_LATER`** when the text could not be shaped this time - no
  memory: it is drawn a character at a time, as a font without the
  hook draws it.
- **The hook runs on the task that draws or measures**, on its stack,
  and several tasks may be in it at once. It keeps what it works with
  to itself, waits for no file and no lock a drawing task could hold,
  and draws no text. What it answers for a text is kept (below), so it
  answers a text the same way every time.
- **A cluster the font lacks goes to the fallbacks.** Each cluster is
  drawn by the first font of the chain that has a glyph for each of
  its characters - or, a letter with marks that none has whole, by the
  first whose hook shapes it without a missing glyph. The clusters one
  font draws, one after another, are shaped together by that font's
  hook; a font without a hook places a glyph for each character.
  Nothing is moved or joined across a change of font.
- **An emoji is drawn in the form it asks for** (graphics.library
  0.44). A cluster that starts with an emoji is a picture - the
  character is one by default (`😀`), U+FE0F follows it (`❤️`), it is
  a keycap, a flag, or has a skin tone - or text: a character that is
  text by default (`❤`, `☀`), or one U+FE0E follows. A picture goes to
  the first font of the chain, the text's own included, that draws the
  cluster with a glyph in its own colours, and text to the first that
  draws it in the pen alone. What decides is the glyphs a font draws
  the cluster with, each asked by itself, and not what kind of font it
  is. An emoji no font draws in its form goes by the chain's order
  like any other cluster: where no text font has `❤`, the colour
  font's picture is drawn for it. This holds in a text one of the
  chain's fonts shapes; where none has a hook, each character is the
  first font's that has it.
- **The styles are drawn as for any text**: bold widens every glyph
  that has an advance, a glyph without one - a mark - stays on its
  letter.
- **A text laid out is kept with the font** (graphics.library 0.55).
  `Text`, `TextLength`, `TextExtent`, `TextFit`, `TextOffsetToX` and
  `TextXToOffset` lay a text out - or take it from the texts the font
  last laid out, and then no hook is asked - and allocate the glyphs
  for the length of the call. A font on the list keeps up to 128 texts
  of up to 256 bytes each, 128 KiB at most; the ones used again stay
  longest, and all of them go when the font leaves the list. A text
  laid out while a hook could not answer for lack of memory is not
  kept, and is laid out again by the next call. So a window whose
  layout measures every label at each step of a sizing shapes each
  label once. No spinlock may be held around these calls, and a
  caller that needs several places in one text asks for each.
- **A font that falls back to one that shapes is shaped too**, for the
  characters the fallback draws. `TextFont.shapes()` says whether a
  font's text may be: the font or one of its fallbacks has the hook. A
  program that adds up the widths of single characters asks it, and
  takes the places from graphics when it answers yes.
- **A direction** is passed on from the RastPort (`RPTAG_TextDirection`,
  `TEXTDIR_LEFT_TO_RIGHT` or `TEXTDIR_RIGHT_TO_LEFT`). The glyphs are
  drawn from the starting point to the right either way. A stretch that
  stands upright in a column is asked for with `TEXTDIR_TOP_TO_BOTTOM`
  (graphics 0.65): the glyphs from the top down, each advance down the
  column, each place from the point on the column's middle line at the
  top of the glyph's place - for diskfont's sizes since 1.20.

A program that places things in a text asks for the places and draws
the text in one:

```zig
// A line with a cursor before byte `cursor`, and a click turned into one.
gb.Move(rp, left, baseline);
gb.Text(rp, line.ptr, @intCast(line.len));
const x = left + gb.TextOffsetToX(rp, line.ptr, @intCast(line.len), cursor);
gb.RectFill(rp, &.{ .min_x = x, .min_y = top, .max_x = x + 1, .max_y = bottom });

cursor = gb.TextXToOffset(rp, line.ptr, @intCast(line.len), mouse_x - left);
```

## Tools

| | |
|---|---|
| `tools/fontconv` | on the host: BDF, bitmap fonts kept as load files (a contents file and one file a size, colour too) and TrueType and OpenType files into size files and a contents file; `--alpha N` for coverage from a larger drawing, `--shadow` for a shadowed colour font, `--rgba` to write a colour font with 32-bit pixels, `--face N` for a font of a collection and `--in <family>` for the family whose directory holds the file |
| `scripts/fetch-fonts.sh` | fetches the fonts the disk carries - Spleen (BDF), the Go faces, Liberation's, Noto Sans Devanagari's, Arabic's and Armenian's (TrueType) and Noto Sans CJK (a collection), pinned and checked - into `toolchain/fonts/`, which the build converts into `SYS:fonts` on the disks that hold the `fonts` set - the 64-bit machines', not an ESP32's flash; Liberation, Noto Sans Devanagari, Arabic and Armenian, Noto Sans CJK and Noto Color Emoji (a font of colour pictures, which the host tests read too) only onto the 64-bit machines' disks. With them a font only the host tests read, which goes on no disk: Source Sans 3, as a font of one weight and as variable fonts |
| `scripts/font-reference.py` | on the host: writes what fontTools reads from the fetched fonts - tables, measures, character maps, variation sequences, names, each glyph's measures, of a variable font the same at places on its axes with every glyph's points there (worked out in the library's order and held against fontTools' instancer, or for a font of cubic curves against fontTools' drawing of it at the place), of a font of cubic curves each glyph's outline and what libfreetype renders of a part of them, and of a font of pictures every picture's measures and pixels (a PNG file's as Pillow reads them) and a part of them scaled to another size - as the Zig files `truetype.library`'s host tests compare its answers with (`src/disk/libs/truetype/tests/reference/`), each headed by its font's file name and SHA-256. Run again when a font's pin changes; the tests need neither Python nor fontTools, and one that needs a font not fetched is skipped |
| `scripts/shape-reference.py` | on the host: applies the fetched fonts' `GSUB` and `GPOS` lookups to runs of glyphs - every glyph of a font, and sequences its lookups have rules for - with an applier of its own on fontTools' reading of the tables, and writes what comes out, a digest for each script, language and feature list, as the Zig files `truetypeshaping.library`'s host tests compare its shaping with (`src/disk/libs/truetypeshaping/tests/reference/`). `--check` says whether the files are the ones it would write, `--show <font> <case>` prints a case's runs |
| `scripts/shape-text-reference.py` | on the host: shapes texts with libharfbuzz - in the fetched fonts Latin with its kerning and marks, letters and marks spelled apart and together, Greek, Cyrillic, Hebrew read from right to left, Devanagari in words and in syllables drawn by lot, emoji, features switched for a part of a text; and in a font made of a rule, which is told the characters it lacks, texts whose characters are taken apart, sorted and put together - and writes the glyphs, clusters, advances and offsets as the Zig files `truetypeshaping.library`'s host tests compare `ShapeText`'s answers with (`src/disk/libs/truetypeshaping/tests/text_reference/`); `--check` says whether they are up to date |
| `C:ListFonts` | every font by family, size and where it is; `SAMPLE` draws them, a variable font in each of its styles |
| `C:FixFonts` | writes every family's contents file again, and removes one that has neither a directory nor the files it lists |
| `C:SetPrefs` | sets the system's fonts, with the rest of its settings, from `ENV:Sys`; `SHOW` prints them |
| `SYS:Programs/Prefs` | picks the system's fonts, the desktop icons' and the fallback families in a window and writes `font.prefs` |
| `SYS:Programs/FontView` | fonts and sizes in a window, the one chosen drawn |
| `C:test/DiskFont`, `C:test/Fonts` | test programs: open sizes and time them, or with `GLYPHS` render every glyph of an outline by its number and compare with a font image, with `TEXT` draw a line of one's own and with `FIT` print what `TextFit` lets into each width; draw a size file |
| `C:test/Axes` | test program: `Axes <file>` prints a variable font's axes and, at each place the font names - or the ends and the default of its first axis - its coordinates, x height, cap height and the advance of `n`, and draws a line at each place, `SIZE` rows tall, with `TEXT` one's own; `NOWINDOW` prints only; `SHAPED` lays the line out with truetypeshaping.library at each place, prints each glyph with its advance and offsets and draws the line glyph by glyph - kerned pairs and marks on letters as that place has them |
