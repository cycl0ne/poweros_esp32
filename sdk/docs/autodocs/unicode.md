# unicode.library

unicode.library's functions: what each character is by Unicode's
tables - its case, its class, its width, the clusters, compositions
and breaks of a text - for every part of the system that reads text
(sdk.unicode). Open it with OpenLibrary("unicode.library", 1).

Generated from the source by `./zig build autodoc`.

## Index

- [BaseLetter](#baseletter) - The letter a letter with marks is written on.
- [BracketPair](#bracketpair) - Whether a character opens or closes a pair of brackets, and the one it pairs with.
- [CharBidi](#charbidi) - A character's class in the bidirectional algorithm.
- [CharClass](#charclass) - What a character is.
- [CharEmoji](#charemoji) - How a character stands to the emoji.
- [CharJoining](#charjoining) - How a character joins its neighbours.
- [CharOrientation](#charorientation) - How a character stands in a column of vertical text.
- [CharScript](#charscript) - The script a character is written in.
- [CharWidth](#charwidth) - The cells of a console a character takes.
- [ClusterEnd](#clusterend) - Where a cluster ends.
- [ClusterStart](#clusterstart) - Where the cluster a byte is in starts.
- [CombiningClass](#combiningclass) - The order a mark is sorted in among the marks of a letter.
- [CompareFolded](#comparefolded) - Two texts compared by their folded characters.
- [ComposeChars](#composechars) - The character two characters compose to.
- [DecomposeChar](#decomposechar) - The one or two characters a character is canonically, a step of its decomposition.
- [FoldChar](#foldchar) - A character's simple case folding.
- [FoldCharSet](#foldcharset) - A set's image under the simple case folding or the upper case, as ranges.
- [FullCase](#fullcase) - A character's full upper, lower or title case, or its full case folding.
- [FullWidthChar](#fullwidthchar) - A character's full-width form.
- [GetCharSet](#getcharset) - The characters a property has, or that have a property's value, as ranges.
- [GetCharStrings](#getcharstrings) - The strings of two characters or more a property of strings has.
- [IsCaseIgnorable](#iscaseignorable) - Whether a character is passed over in finding a word's end.
- [IsCased](#iscased) - Whether a character is cased.
- [IsFinalSigma](#isfinalsigma) - Whether a capital sigma ends a word.
- [IsIdContinue](#isidcontinue) - Whether a character may go on in an identifier.
- [IsIdStart](#isidstart) - Whether a character may start an identifier.
- [IsNormalized](#isnormalized) - Whether a text is in one of Unicode's normal forms.
- [IsPictured](#ispictured) - Whether a cluster is drawn as a picture.
- [IsSoftDotted](#issoftdotted) - Whether a character's dot goes when a mark is put above it.
- [IsSpace](#isspace) - Whether a character is white space.
- [LowerChar](#lowerchar) - A character's simple lower case.
- [MirrorChar](#mirrorchar) - The character a character is mirrored to.
- [NextLineBreak](#nextlinebreak) - The next place a line may break at.
- [NextWordBreak](#nextwordbreak) - The next place a word begins or ends at.
- [NormalizeText](#normalizetext) - A text in one of Unicode's four normal forms.
- [TitleChar](#titlechar) - A character's simple title case.
- [UpperChar](#upperchar) - A character's simple upper case.

## BaseLetter

The letter a letter with marks is written on.

**SYNOPSIS**

```zig
fn BaseLetter(ub: *UnicodeBase, char: u32) u32
```

**SINCE**

1.0. LVO -68.

**INPUTS**

- `char`: a code point; one past U+10FFFF is no character.

**RESULT**

The letter `char` is with its marks taken off - `A` for `Ā`, `α` for
`ἀ`, `Å` for `Ǻ` -, or 0 for a character that is no Latin, Greek or
Cyrillic letter of the BMP with marks.

**BEHAVIOR**

One step: the first code point of the canonical decomposition, or for
a letter with none, the letter its name is followed by " WITH ..."
(`Ħ`, `ł`, `Ґ`). Asked again of the answer, it goes on to the bare
letter.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and nothing else.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

What a font that lacks a letter draws instead.

**BUGS**

None known.

**SEE ALSO**

`ComposeChars`

**EXAMPLES**

```zig
var letter = char;
while (letter != 0 and !has(font, letter)) letter = ub.BaseLetter(letter);
```

## BracketPair

Whether a character opens or closes a pair of brackets, and the one it pairs with.

**SYNOPSIS**

```zig
fn BracketPair(ub: *UnicodeBase, char: u32, other: *u32) u32
```

**SINCE**

1.6. LVO -156.

**INPUTS**

- `char`: a code point; one past U+10FFFF is no character.
- `other`: where the bracket it pairs with goes.

**RESULT**

`UNICODE_BRACKET_OPEN` for one that opens a pair, `other` the one
that closes it (`)` for `(`); `UNICODE_BRACKET_CLOSE` for one that
closes, `other` the one that opens it; `UNICODE_BRACKET_NONE`, and
`other` 0, for any other character.

**BEHAVIOR**

BidiBrackets.txt's Bidi_Paired_Bracket and Bidi_Paired_Bracket_Type:
the opening ones found by halves, a closing one among them in turn.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and nothing else.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated; `other` is the caller's.

**NOTES**

The bidirectional algorithm gives the brackets of a pair one
direction (its rule N0). `U+2329` and `U+232A` pair as `U+3008` and
`U+3009` do, which they are canonically: the algorithm compares a
pair's two in that form. On the ESP32s, whose ROM has no property
tables, it is `UNICODE_BRACKET_NONE`.

**BUGS**

None known.

**SEE ALSO**

`CharBidi`, `MirrorChar`

**EXAMPLES**

```zig
var closing: u32 = undefined;
if (ub.BracketPair('[', &closing) == sdk.unicode.UNICODE_BRACKET_OPEN) { ... } // closing is ']'
```

## CharBidi

A character's class in the bidirectional algorithm.

**SYNOPSIS**

```zig
fn CharBidi(ub: *UnicodeBase, char: u32) u32
```

**SINCE**

1.6. LVO -152.

**INPUTS**

- `char`: a code point; one past U+10FFFF is no character.

**RESULT**

Its Bidi_Class, `UNICODE_BIDI_L` to `UNICODE_BIDI_PDI`: strong left
to right (`L`), right to left (`R`) and Arabic (`AL`); European
numbers (`EN`), their separators (`ES`) and terminators (`ET`);
Arabic numbers (`AN`); the separators numbers share (`CS`); marks
(`NSM`); what the algorithm passes over (`BN`); paragraph and segment
separators (`B`, `S`); white space (`WS`); the other neutrals
(`ON`); the embeddings, overrides and isolates and their ends.

**BEHAVIOR**

DerivedBidiClass.txt, its defaults for the code points no line names
among them - `R` in the blocks of Hebrew and the other scripts read
from right to left, `AL` in Arabic's, `ET` in the currency symbols'
block, `L` everywhere else -, found by halves among the places the
class changes.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and nothing else.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

truetypeshaping.library's `BidiLevels` runs Unicode's bidirectional
algorithm (UAX #9) on these classes; a program that wants the levels
of a text asks it, not this. On the ESP32s, whose ROM has no
property tables, it is `UNICODE_BIDI_L`.

**BUGS**

None known.

**SEE ALSO**

`BracketPair`, `MirrorChar`, `CharScript`

**EXAMPLES**

```zig
const hebrew = ub.CharBidi(0x5D0) == sdk.unicode.UNICODE_BIDI_R; // alef
```

## CharClass

What a character is.

**SYNOPSIS**

```zig
fn CharClass(ub: *UnicodeBase, char: u32) unicode.Class
```

**SINCE**

1.0. LVO -52.

**INPUTS**

- `char`: a code point; one past U+10FFFF is no character.

**RESULT**

Its class by its general category: a letter of a case or of none, a
mark, a digit, another number, punctuation - opening, a dash, other -,
a symbol, a space, a line or paragraph separator, a control, a format
character, one for private use; `.unassigned` for a code point Unicode
gives no character, for half of a UTF-16 pair and past U+10FFFF.

**BEHAVIOR**

The code points where the class changes, sorted, searched for the last
at or before `char`; the capitals and small letters that alternate
(`Ā ā Ă ă ...`) are one entry.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and nothing else.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

locale.library's `IsAlpha`, `IsUpper` and the rest are made from it.

**BUGS**

None known.

**SEE ALSO**

`CharWidth`, `CharEmoji`

**EXAMPLES**

```zig
if (ub.CharClass(char) == .mark) continue;
```

## CharEmoji

How a character stands to the emoji.

**SYNOPSIS**

```zig
fn CharEmoji(ub: *UnicodeBase, char: u32) unicode.Emoji
```

**SINCE**

1.0. LVO -60.

**INPUTS**

- `char`: a code point; one past U+10FFFF is no character.

**RESULT**

`.none` for no emoji; `.text` for one drawn as text until U+FE0F asks
for its picture (a heart, a digit); `.picture` for one drawn as a
picture until U+FE0E asks for its text (a face); `.toned_text` and
`.toned_picture` for the same that a skin tone may follow.

**BEHAVIOR**

The code points where that changes, from emoji-data.txt's
Emoji_Presentation and Emoji_Modifier_Base, searched by halves.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and nothing else.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

What a cluster is drawn as is `IsPictured`'s answer, which reads the
selectors and the tones behind the first character.

**BUGS**

None known.

**SEE ALSO**

`IsPictured`

**EXAMPLES**

```zig
if (ub.CharEmoji(char) != .none) return emojiFont(gb);
```

## CharJoining

How a character joins its neighbours.

**SYNOPSIS**

```zig
fn CharJoining(ub: *UnicodeBase, char: u32) u32
```

**SINCE**

1.6. LVO -148.

**INPUTS**

- `char`: a code point; one past U+10FFFF is no character.

**RESULT**

`UNICODE_JOIN_NONE`; `_RIGHT`, joining the character before it (on
the right, in a script read from right to left); `_LEFT`, the one
after it; `_DUAL`, both; `_CAUSING`, making the ones round it join,
without forms of its own (the zero width joiner, tatweel);
`_TRANSPARENT`, passed over as a mark on a letter is. And Syriac's
letters that join on the right and take forms of their own by what
comes before them: `_ALAPH`, `_DALATH_RISH`.

**BEHAVIOR**

ArabicShaping.txt's Joining_Type, its Joining_Group for Alaph,
Dalath and Rish, found by halves among the places it changes. A
character the file leaves out is transparent where it is a mark
(Mn, Me) or a format character (Cf), and joins none otherwise.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and nothing else.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

The letters of Arabic, Syriac, N'Ko, Mongolian and the other scripts
that join take an initial, medial, final or isolated form by how they
and their neighbours join: truetypeshaping.library gives each letter
its form by it. On the ESP32s, whose ROM has no property tables, it
is `UNICODE_JOIN_NONE`.

**BUGS**

None known.

**SEE ALSO**

`CharScript`, `CharClass`

**EXAMPLES**

```zig
const both = ub.CharJoining(0x628) == sdk.unicode.UNICODE_JOIN_DUAL; // beh
```

## CharOrientation

How a character stands in a column of vertical text.

**SYNOPSIS**

```zig
fn CharOrientation(ub: *UnicodeBase, char: u32) unicode.VerticalOrientation
```

**SINCE**

1.8. LVO -164.

**INPUTS**

- `char`: a code point; one past U+10FFFF is no character.

**RESULT**

`.rotated`, turned a quarter with the line, as Latin letters are;
`.upright`, standing as it does in a line, as ideographs, kana and
Hangul do; `.transformed_rotated`, in the font's form for a column
where it has one, else turned (brackets, the long vowel mark);
`.transformed_upright`, in that form where the font has it, else
upright (the ideographic comma and full stop, the small kana).

**BEHAVIOR**

VerticalOrientation.txt's Vertical_Orientation (UAX #50), found by
halves among the places it changes. A code point the file names no
value for, and one past U+10FFFF, is `.rotated`, as the file's
@missing line has it.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads a constant table and nothing else.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

graphics.library cuts a text set in a column of CSS's `mixed`
orientation (`RPTAG_TextOrientation`, `TEXTORIENT_MIXED`) into its
upright and turned stretches by the first character of each cluster;
whether a font has a form for a column (its `vert` feature) is the
font's to say.

**BUGS**

None known.

**SEE ALSO**

`CharWidth`, `CharScript`, `ClusterEnd`

**EXAMPLES**

```zig
const upright = ub.CharOrientation(0x65E5) == .upright; // 日
```

## CharScript

The script a character is written in.

**SYNOPSIS**

```zig
fn CharScript(ub: *UnicodeBase, char: u32, how: u32) u32
```

**SINCE**

1.6. LVO -144.

**INPUTS**

- `char`: a code point; one past U+10FFFF is no character.
- `how`: `UNICODE_SCRIPT`, or `UNICODE_SCRIPT_NEIGHBOURS` for a code
  point of no script known read as its neighbours are.

**RESULT**

The script's four letters of ISO 15924 in a u32, the first in the
top byte: 0x4C61746E (`Latn`) for `a`, `Arab`, `Deva`. Three are no
writing system's: `SCRIPT_COMMON` (`Zyyy`) for what every script uses
- digits, punctuation, spaces -, `SCRIPT_INHERITED` (`Zinh`) for the
marks that take the script of the letter they sit on, and
`SCRIPT_UNKNOWN` (`Zzzz`) for a code point Unicode gives no script.

**BEHAVIOR**

Scripts.txt's Script property, found by halves among the places it
changes. With `UNICODE_SCRIPT_NEIGHBOURS` a code point of no script -
the private use areas, what is not assigned yet - has the script of
the characters on both sides of its stretch where that is one
script, and `Zyyy` where it is not: a character a later version of
Unicode adds to a block is read as its neighbours are. Any other
`how` is `UNICODE_SCRIPT`.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and nothing else.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

What splits a text into the stretches a font's lookups of one script
are applied to: truetypeshaping.library asks with
`UNICODE_SCRIPT_NEIGHBOURS`, a mark (`Zinh`) and what every script
uses (`Zyyy`) going with the stretch they are in. A font lists a
script under the letters in small type (`latn`), some under tags of
their own. The characters a script uses besides its own (Script_
Extensions) are `GetCharSet("scx", ...)`'s. On the ESP32s, whose ROM
has no property tables, it is `Zzzz`, or `Zyyy` with
`UNICODE_SCRIPT_NEIGHBOURS`.

**BUGS**

None known.

**SEE ALSO**

`CharJoining`, `CharBidi`, `GetCharSet`

**EXAMPLES**

```zig
const arabic = ub.CharScript(0x627, sdk.unicode.UNICODE_SCRIPT) == 0x41726162; // "Arab"
```

## CharWidth

The cells of a console a character takes.

**SYNOPSIS**

```zig
fn CharWidth(ub: *UnicodeBase, char: u32) u32
```

**SINCE**

1.0. LVO -56.

**INPUTS**

- `char`: a code point; one past U+10FFFF is no character.

**RESULT**

0 for a mark written on the character before (Mn, Me), a format
character but the soft hyphen, and the Hangul vowels and finals that
join the syllable before them; 2 for what EastAsianWidth.txt calls wide
or full width, emoji among them; 1 for the rest.

**BEHAVIOR**

Two lists of sorted ranges, those of no width and the wide ones,
searched by halves; below the first range of no width nothing is
searched.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and nothing else.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

An emoji drawn as a picture takes two cells whatever its first
character's width (`IsPictured`).

**BUGS**

None known.

**SEE ALSO**

`IsPictured`, `ClusterEnd`

**EXAMPLES**

```zig
column += ub.CharWidth(char);
```

## ClusterEnd

Where a cluster ends.

**SYNOPSIS**

```zig
fn ClusterEnd(ub: *UnicodeBase, text: [*]const u8, length: usize, start: usize) usize
```

**SINCE**

1.0. LVO -80.

**INPUTS**

- `text`: UTF-8, `length` bytes.
- `start`: where a cluster starts - 0, or what this or `ClusterStart`
  answered.

**RESULT**

The byte behind the last of the cluster that starts at `start`;
`length` for the last cluster and for a `start` at or past the end.

**BEHAVIOR**

Unicode's extended grapheme clusters (UAX #29): a letter with its
marks, a carriage return with its line feed, a Hangul syllable written
as its parts, consonants a virama joins, two regional indicators that
are a flag, pictographs a joiner makes one. A byte that is no UTF-8 is
read as U+FFFD.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads the text and constant tables only.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

Nothing is drawn, moved over or cut inside a cluster: a cursor steps
from one end to the next.

**BUGS**

None known.

**SEE ALSO**

`ClusterStart`, `IsPictured`

**EXAMPLES**

```zig
var at: usize = 0;
while (at < text.len) : (at = ub.ClusterEnd(text.ptr, text.len, at)) count += 1;
```

## ClusterStart

Where the cluster a byte is in starts.

**SYNOPSIS**

```zig
fn ClusterStart(ub: *UnicodeBase, text: [*]const u8, length: usize, at: usize) usize
```

**SINCE**

1.0. LVO -84.

**INPUTS**

- `text`: UTF-8, `length` bytes.
- `at`: any byte of it.

**RESULT**

Where the cluster that holds the byte `at` starts: `at` itself when
one starts there; `length` for an `at` at or past the end.

**BEHAVIOR**

Back over the character `at` is in, then back while the character
before can join the one after it, to a place a cluster starts whatever
stands before; forward from there by `ClusterEnd` to the cluster that
holds `at`.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads the text and constant tables only.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

A cursor moved back steps to the cluster that holds the byte before
it.

**BUGS**

None known.

**SEE ALSO**

`ClusterEnd`

**EXAMPLES**

```zig
cursor = ub.ClusterStart(text.ptr, text.len, cursor - 1);
```

## CombiningClass

The order a mark is sorted in among the marks of a letter.

**SYNOPSIS**

```zig
fn CombiningClass(ub: *UnicodeBase, char: u32) u32
```

**SINCE**

1.3. LVO -132.

**INPUTS**

- `char`: a code point; one past U+10FFFF is no character.

**RESULT**

Unicode's Canonical_Combining_Class, 0 to 254: 0 for a character
that starts a cluster of its own and for most marks written beside a
letter; 220 for a mark below, 230 for one above, 1 for one drawn
through, 9 for a virama, and the numbers of their own of Hebrew's and
Arabic's points.

**BEHAVIOR**

UnicodeData.txt's fourth field, the classes found by halves among
the places they change.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and nothing else.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

Two marks whose classes are not 0 and differ are put in the order of
their classes when a text is brought to a normal form; marks of one
class keep theirs, so a mark above that comes first stays nearest
the letter. On the ESP32s, whose ROM has no property tables, it is 0.

**BUGS**

None known.

**SEE ALSO**

`ComposeChars`, `CharClass`

**EXAMPLES**

```zig
const above = ub.CombiningClass(0x301) == 230; // the acute accent
```

## CompareFolded

Two texts compared by their folded characters.

**SYNOPSIS**

```zig
fn CompareFolded(ub: *UnicodeBase, one: [*]const u8, one_length: usize, other: [*]const u8, other_length: usize) i32
```

**SINCE**

1.0. LVO -92.

**INPUTS**

- `one`: UTF-8, `one_length` bytes.
- `other`: UTF-8, `other_length` bytes.

**RESULT**

0 when both are the same characters once folded (`FoldChar`); else
the difference of the first two characters that differ once folded,
the end of a text counting as 0: below 0 when `one` comes first.

**BEHAVIOR**

Character by character, each folded; a byte that is no UTF-8 is read
as U+FFFD.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads the texts and constant tables only.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

What every name is compared by - files, volumes, keymaps, a shortcut's
letter. An order for people to read is locale.library's `StrnCmp`.

**BUGS**

None known.

**SEE ALSO**

`FoldChar`

**EXAMPLES**

```zig
if (ub.CompareFolded(name.ptr, name.len, wanted.ptr, wanted.len) == 0) return node;
```

## ComposeChars

The character two characters compose to.

**SYNOPSIS**

```zig
fn ComposeChars(ub: *UnicodeBase, first: u32, second: u32) u32
```

**SINCE**

1.0, every pair on the 64-bit machines since 1.6. LVO -76.

**INPUTS**

- `first`: a character.
- `second`: the mark or the character after it.

**RESULT**

The one character the two are put together as - `é` for `e` and
U+0301, `が` for `か` and U+3099 -, or 0 for two that make none.

**BEHAVIOR**

Unicode's canonical pairs, without the exclusions and without a pair
whose character or first has a combining class, searched by halves:
on the 64-bit machines every pair - those past the BMP, and Hangul's
syllables of two and three jamo, counted out -, the pairs the normal
forms are made with; on the ESP32s the pairs of the BMP. A letter
with two marks is made a mark at a time: the answer asked again with
the next.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and nothing else.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

A keymap's dead keys, a font that lacks the mark and the shaping of
a text in a font that has the one character are what ask.

**BUGS**

None known.

**SEE ALSO**

`DecomposeChar`, `BaseLetter`, `NormalizeText`

**EXAMPLES**

```zig
const one = ub.ComposeChars(letter, mark);
if (one != 0) letter = one;
```

## DecomposeChar

The one or two characters a character is canonically, a step of its decomposition.

**SYNOPSIS**

```zig
fn DecomposeChar(ub: *UnicodeBase, char: u32, into: *[2]u32) u32
```

**SINCE**

1.6. LVO -160.

**INPUTS**

- `char`: a code point; one past U+10FFFF is no character.
- `into`: where the characters go.

**RESULT**

How many characters `char` is: 2 - `e` and U+0301 for `é`, `ç` and
U+0301 for `ḉ` -; 1 for one that is another alone (`K` for the
Kelvin sign, U+212A), `into[1]` 0; 0 for a character that is no
others, `into` as it was.

**BEHAVIOR**

UnicodeData.txt's canonical decomposition, one step: a part may be
taken apart again, asked in turn. A syllable of Hangul is counted
out: one of three jamo is the syllable of the first two and the
last, one of two its two jamo. Searched by halves.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and nothing else.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated; `into` is the caller's.

**NOTES**

A step at a time is what a font asks for: the shaping draws `ḉ` as
`ç` and the acute where the font has those, and takes `ç` apart too
only where it has not. A text brought to a normal form whole is
`NormalizeText`'s. On the ESP32s, whose ROM has no property tables,
it is 0.

**BUGS**

None known.

**SEE ALSO**

`ComposeChars`, `NormalizeText`, `CombiningClass`, `BaseLetter`

**EXAMPLES**

```zig
var parts: [2]u32 = undefined;
const count = ub.DecomposeChar(0xE9, &parts); // 2: 'e', 0x301
```

## FoldChar

A character's simple case folding.

**SYNOPSIS**

```zig
fn FoldChar(ub: *UnicodeBase, char: u32) u32
```

**SINCE**

1.0. LVO -20.

**INPUTS**

- `char`: a code point; one past U+10FFFF is no character.

**RESULT**

The character Unicode's simple case folding makes of `char`: `ä` for
`Ä`, `ß` for `ẞ`, `σ` for `Σ` and `ς`; `char` itself where it folds to
none.

**BEHAVIOR**

One code point to one, the same whatever language is set - the C and
S lines of CaseFolding.txt. The case table is runs of code points that
move by the same amount, searched by halves; ASCII needs no search.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and nothing else.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

What names are compared by (`CompareFolded`). A character whose full
folding is more than one (`ß` to `ss`) keeps its simple one, so
`Straße` and `STRASSE` are two names.

**BUGS**

None known.

**SEE ALSO**

`CompareFolded`, `UpperChar`, `LowerChar`

**EXAMPLES**

```zig
if (ub.FoldChar(typed) == ub.FoldChar(shortcut)) return item;
```

## FoldCharSet

A set's image under the simple case folding or the upper case, as ranges.

**SYNOPSIS**

```zig
fn FoldCharSet(ub: *UnicodeBase, set: [*]const [2]u32, count: u32, how: u32, into: ?[*][2]u32, capacity: u32) u32
```

**SINCE**

1.2. LVO -112.

**INPUTS**

- `set`: ranges `{ first, last }`, both in, sorted, none overlapping
  another - as `GetCharSet` writes them.
- `count`: how many ranges `set` is.
- `how`: `CHARSET_FOLD`, the simple case folding (CaseFolding.txt's
  C and S lines); `CHARSET_UPPER`, the simple upper case where the
  full one is that one character too, and never from above ASCII
  into it.
- `into`: where the ranges go; null to count them. Not `set`, nor
  any part of it.
- `capacity`: how many ranges `into` holds.

**RESULT**

How many ranges the image is, all of them written when `capacity` is
that many or more, the first `capacity` of them when it is fewer;
`CHARSET_UNKNOWN` for a `how` that is neither, `CHARSET_NOMEMORY`
when there was no memory to work in, `CHARSET_ABSENT` where the ROM
has no sets.

**BEHAVIOR**

The image is what each member of the set is mapped to: a member the
mapping leaves as it is stays, one it moves is the character it
moves to instead. A text's character, mapped the same way, is in
the image when some member of the set is that character mapped - a
match that ignores case. The ranges are sorted, and none overlaps or
touches another.

**CONTEXT**

- Waits: no.
- Interrupts: no - it allocates.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

A block of up to 12 KB is allocated and freed before it returns;
`into` is the caller's.

**NOTES**

`CHARSET_FOLD` is the regular expressions' case without care when
they read Unicode, `CHARSET_UPPER` when they read code units alone.
The sets are in the ROM of the 64-bit machines only.

**BUGS**

None known.

**SEE ALSO**

`GetCharSet`, `FoldChar`, `UpperChar`

**EXAMPLES**

```zig
// [A-Z] without care for case: a-z, which `K` (U+212A) and `ſ` fold into too.
const letters = [_][2]u32{.{ 'A', 'Z' }};
var folded: [8][2]u32 = undefined;
const count = ub.FoldCharSet(&letters, 1, sdk.unicode.CHARSET_FOLD, &folded, folded.len);
```

## FullCase

A character's full upper, lower or title case, or its full case folding.

**SYNOPSIS**

```zig
fn FullCase(ub: *UnicodeBase, char: u32, how: u32, into: *[3]u32) u32
```

**SINCE**

1.0. LVO -36.

**INPUTS**

- `char`: a code point; one past U+10FFFF is no character.
- `how`: `UNICODE_UPPER`, `UNICODE_LOWER`, `UNICODE_LOWER_FINAL` (a
  capital sigma that ends a word, as `IsFinalSigma` says),
  `UNICODE_TITLE` or `UNICODE_FOLD`.
- `into`: where the characters go.

**RESULT**

How many characters were written to `into`, one to three: `SS` for
`ß` in capitals, `FFI` for `ﬃ`, `Ss` for `ß` in title case, `i` with a
dot above for `İ` in small letters, `ς` for `Σ` with
`UNICODE_LOWER_FINAL`, `ss` for `ß` and `ẞ` folded. A `how` that is
none of the five writes `char` itself, one character.

**BEHAVIOR**

SpecialCasing.txt's mappings that hold in every language first, the
simple case where a character has none of them. The folding is
CaseFolding.txt's full one (its C and F lines): what two texts are
compared by when `STRASSE` and `Straße` are to be one.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and writes `into` only.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

The rules of one language - Turkish's dotted and dotless i,
Lithuanian's dots - are not kept. `UNICODE_FOLD` is there since 1.3.
On the ESP32s, whose ROM has no full case, it is the simple one, one
character - and the final sigma still `ς`.

**BUGS**

None known.

**SEE ALSO**

`UpperChar`, `LowerChar`, `TitleChar`, `FoldChar`, `IsFinalSigma`

**EXAMPLES**

```zig
var written: [3]u32 = undefined;
const count = ub.FullCase(char, sdk.unicode.UNICODE_UPPER, &written);
```

## FullWidthChar

A character's full-width form.

**SYNOPSIS**

```zig
fn FullWidthChar(ub: *UnicodeBase, char: u32) u32
```

**SINCE**

1.0. LVO -64.

**INPUTS**

- `char`: a code point; one past U+10FFFF is no character.

**RESULT**

Its full-width form - `Ａ` for `A`, U+3000 for the space, `￥` for `¥`,
`カ` for the half-width `ｶ` -, or `char` itself where it has none.

**BEHAVIOR**

The character whose `<wide>` decomposition `char` is, or `char`'s own
`<narrow>` one, as CSS's `text-transform: full-width` asks.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and nothing else.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CharWidth`

**EXAMPLES**

```zig
out[at] = ub.FullWidthChar(char);
```

## GetCharSet

The characters a property has, or that have a property's value, as ranges.

**SYNOPSIS**

```zig
fn GetCharSet(ub: *UnicodeBase, name: [*:0]const u8, value: ?[*:0]const u8, flags: u32, into: ?[*][2]u32, capacity: u32) u32
```

**SINCE**

1.2. LVO -104.

**INPUTS**

- `name`: with a `value`, the property: `General_Category` (`gc`),
  `Script` (`sc`) or `Script_Extensions` (`scx`). Without one, a
  general category or a group of them (`Lu`, `Uppercase_Letter`, `L`,
  `LC`, `P`, ...), a binary property (`Alphabetic`, `Alpha`,
  `White_Space`, `Emoji`, ... - the 50 a regular expression may name,
  and `Any`, `ASCII`, `Assigned`), or a property of strings
  (`RGI_Emoji`, `Basic_Emoji`, ...), whose single characters it
  answers.
- `value`: the category or the script (`Greek`, `Grek`), or null.
- `flags`: `CHARSET_LOOSE` to compare names as Unicode's loose
  matching does; 0 to take them as they are written.
- `into`: where the ranges go, `{ first, last }` each, both in; null
  to count them.
- `capacity`: how many ranges `into` holds.

**RESULT**

How many ranges the set is, all of them written when `capacity` is
that many or more, the first `capacity` of them when it is fewer;
`CHARSET_UNKNOWN` for a name or value there is none of,
`CHARSET_ABSENT` where the ROM has no sets.

**BEHAVIOR**

The ranges are sorted, and none overlaps or touches another. A
general category is UnicodeData.txt's, `Cn` for every code point it
leaves out; a script is Scripts.txt's, `Zzzz` (`Unknown`) for the
rest; a script's extensions hold a character whose
ScriptExtensions.txt list names it, and one with no list whose script
it is. `Assigned` is every code point but `Cn`'s. The names are
PropertyAliases.txt's and PropertyValueAliases.txt's, long, short and
alias.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and writes `into` only.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated; `into` is the caller's.

**NOTES**

Asked once with `into` null for the count, then with an array that
size. The largest sets - `Assigned`, `L`, `Alphabetic` - are 700 to
800 ranges. The sets are in the ROM of the 64-bit machines only.

**BUGS**

None known.

**SEE ALSO**

`GetCharStrings`, `FoldCharSet`, `CharClass`

**EXAMPLES**

```zig
const count = ub.GetCharSet("Script_Extensions", "Greek", 0, null, 0);
if (count >= sdk.unicode.CHARSET_NOMEMORY) return error.NoSet;
const ranges: [*][2]u32 = @ptrCast(@alignCast(sys.AllocVec(count * 8, sdk.exec.MEMF_ANY) orelse return error.NoMemory));
_ = ub.GetCharSet("Script_Extensions", "Greek", 0, ranges, count);
```

## GetCharStrings

The strings of two characters or more a property of strings has.

**SYNOPSIS**

```zig
fn GetCharStrings(ub: *UnicodeBase, name: [*:0]const u8, flags: u32, into: ?[*]u8, size: u32) u32
```

**SINCE**

1.2. LVO -108.

**INPUTS**

- `name`: the property: `Basic_Emoji`, `Emoji_Keycap_Sequence`,
  `RGI_Emoji_Modifier_Sequence`, `RGI_Emoji_Flag_Sequence`,
  `RGI_Emoji_Tag_Sequence`, `RGI_Emoji_ZWJ_Sequence`, or
  `RGI_Emoji`, all six.
- `flags`: `CHARSET_LOOSE` to compare the name as Unicode's loose
  matching does; 0 to take it as it is written.
- `into`: where the strings go; null to measure them.
- `size`: the bytes `into` holds.

**RESULT**

The bytes the strings take: each in UTF-8 ended by a NUL, one after
another, and a NUL more after the last. They are written when `size`
is that many or more, and nothing is when it is fewer.
`CHARSET_UNKNOWN` for a name that is no property of strings,
`CHARSET_ABSENT` where the ROM has no sets.

**BEHAVIOR**

The strings are emoji-sequences.txt's and emoji-zwj-sequences.txt's,
in their order. A member of one character is no string here:
`GetCharSet` answers those of the same property.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and writes `into` only.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated; `into` is the caller's.

**NOTES**

`RGI_Emoji` takes some 43 KB. The sets are in the ROM of the 64-bit
machines only.

**BUGS**

None known.

**SEE ALSO**

`GetCharSet`

**EXAMPLES**

```zig
const size = ub.GetCharStrings("RGI_Emoji_Flag_Sequence", 0, null, 0);
if (size >= sdk.unicode.CHARSET_NOMEMORY) return error.NoStrings;
const strings: [*]u8 = @ptrCast(sys.AllocVec(size, sdk.exec.MEMF_ANY) orelse return error.NoMemory);
_ = ub.GetCharStrings("RGI_Emoji_Flag_Sequence", 0, strings, size);
```

## IsCaseIgnorable

Whether a character is passed over in finding a word's end.

**SYNOPSIS**

```zig
fn IsCaseIgnorable(ub: *UnicodeBase, char: u32) bool
```

**SINCE**

1.0. LVO -44.

**INPUTS**

- `char`: a code point; one past U+10FFFF is no character.

**RESULT**

True for a character passed over between cased ones in finding the end
of a word: a mark, a format character, a modifier, the apostrophe, the
full stop, the colon; false for the rest.

**BEHAVIOR**

Unicode's Case_Ignorable property (DerivedCoreProperties.txt), as
sorted ranges searched by halves.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and nothing else.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

On the ESP32s, whose ROM has not the property, it is the marks and the
format characters (`CharClass`).

**BUGS**

None known.

**SEE ALSO**

`IsCased`, `IsFinalSigma`

**EXAMPLES**

```zig
while (at > 0 and ub.IsCaseIgnorable(before[at - 1])) at -= 1;
```

## IsCased

Whether a character is cased.

**SYNOPSIS**

```zig
fn IsCased(ub: *UnicodeBase, char: u32) bool
```

**SINCE**

1.0. LVO -40.

**INPUTS**

- `char`: a code point; one past U+10FFFF is no character.

**RESULT**

True for a letter of upper, lower or title case, and for one written
as one - `ª`, `ⓐ`, the modifier letter `ʰ`; false for the rest.

**BEHAVIOR**

Unicode's Cased property (DerivedCoreProperties.txt), as sorted
ranges searched by halves.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and nothing else.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

With `IsCaseIgnorable`, what tells where a word's last letter is - the
end of a word a capital sigma is lowered at. On the ESP32s, whose ROM
has not the property, it is the letters of upper, lower and title
case (`CharClass`).

**BUGS**

None known.

**SEE ALSO**

`IsCaseIgnorable`, `IsFinalSigma`

**EXAMPLES**

```zig
if (!ub.IsCased(char)) return false;
```

## IsFinalSigma

Whether a capital sigma ends a word.

**SYNOPSIS**

```zig
fn IsFinalSigma(ub: *UnicodeBase, before: [*]const u8, before_length: usize, after: [*]const u8, after_length: usize) bool
```

**SINCE**

1.0. LVO -48.

**INPUTS**

- `before`: the text before the sigma, UTF-8, `before_length` bytes.
- `after`: the text after it, `after_length` bytes.

**RESULT**

True when the sigma between them ends a word and is lowered to `ς`:
a cased character before it, none after it, the case-ignorable ones
between passed over on both sides.

**BEHAVIOR**

Unicode's Final_Sigma condition. A byte that is no UTF-8 is read as
U+FFFD.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and nothing else.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

A caller with the text round the sigma in more than one piece gives the
pieces nearest it. On the ESP32s, whose ROM has not the properties
it reads, the answer is always false.

**BUGS**

None known.

**SEE ALSO**

`FullCase`, `IsCased`, `IsCaseIgnorable`

**EXAMPLES**

```zig
const final = ub.IsFinalSigma(text.ptr, at, text[at + 2 ..].ptr, text.len - at - 2);
```

## IsIdContinue

Whether a character may go on in an identifier.

**SYNOPSIS**

```zig
fn IsIdContinue(ub: *UnicodeBase, char: u32) bool
```

**SINCE**

1.3. LVO -120.

**INPUTS**

- `char`: a code point; one past U+10FFFF is no character.

**RESULT**

True for a character Unicode's ID_Continue holds: ID_Start's, and
the marks, the decimal digits and the connecting punctuation (`_`).

**BEHAVIOR**

DerivedCoreProperties.txt's ID_Continue, which keeps every character
it holds in every later version.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and nothing else.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

On the ESP32s, whose ROM has no property tables, it is a letter, a
mark or a digit of `CharClass`, or `_`.

**BUGS**

None known.

**SEE ALSO**

`IsIdStart`, `CharClass`, `GetCharSet`

**EXAMPLES**

```zig
while (at < length and ub.IsIdContinue(chars[at])) at += 1;
```

## IsIdStart

Whether a character may start an identifier.

**SYNOPSIS**

```zig
fn IsIdStart(ub: *UnicodeBase, char: u32) bool
```

**SINCE**

1.3. LVO -116.

**INPUTS**

- `char`: a code point; one past U+10FFFF is no character.

**RESULT**

True for a character Unicode's ID_Start holds: the letters, the
letter numbers (`Ⅻ`), and the few kept for what they were before.

**BEHAVIOR**

DerivedCoreProperties.txt's ID_Start, which keeps every character it
holds in every later version.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and nothing else.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

A pattern's group names and a script's names are made of them. On
the ESP32s, whose ROM has no property tables, it is a letter of
`CharClass` (of a case or of none).

**BUGS**

None known.

**SEE ALSO**

`IsIdContinue`, `CharClass`, `GetCharSet`

**EXAMPLES**

```zig
if (!ub.IsIdStart(first)) return error.NoName;
```

## IsNormalized

Whether a text is in one of Unicode's normal forms.

**SYNOPSIS**

```zig
fn IsNormalized(ub: *UnicodeBase, text: [*]const u8, length: usize, form: u32) bool
```

**SINCE**

1.4. LVO -140.

**INPUTS**

- `text`, `length`: the text, UTF-8.
- `form`: `UNICODE_NFC`, `UNICODE_NFD`, `UNICODE_NFKC` or
  `UNICODE_NFKD`.

**RESULT**

True when `NormalizeText` would give the text back as it is; false
when it would not, for a text that is no UTF-8, and for a `form`
that is none of the four.

**BEHAVIOR**

Unicode's quick check first: a mark out of the order of its class,
or a character the form never holds (NFD_QC, NFC_QC, NFKD_QC,
NFKC_QC of No), answers false at once; a text with none that the
form may not hold (Maybe) answers true. Otherwise the text is walked
to its form and compared as it comes, nothing copied.

**CONTEXT**

- Waits: no.
- Interrupts: no - a run of more than 32 marks allocates.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is kept.

**NOTES**

A text of ASCII alone is in every form. On the ESP32s, whose ROM has
no normal forms, the answer is true for such a text and false for
any other.

**BUGS**

None known.

**SEE ALSO**

`NormalizeText`

**EXAMPLES**

```zig
if (!ub.IsNormalized(name.ptr, name.len, sdk.unicode.UNICODE_NFC)) return error.NotComposed;
```

## IsPictured

Whether a cluster is drawn as a picture.

**SYNOPSIS**

```zig
fn IsPictured(ub: *UnicodeBase, cluster: [*]const u8, length: usize) bool
```

**SINCE**

1.0. LVO -88.

**INPUTS**

- `cluster`: one cluster as `ClusterEnd` cuts them, UTF-8, `length`
  bytes.

**RESULT**

True for an emoji drawn as a picture: its first character one by
default (a face, a flag's regional indicator, a skin tone), one a skin
tone stands behind, or one U+FE0F asks the picture of (`❤️`, the digit
of a keycap) - and none U+FE0E asks the text of. False for an empty
cluster and one whose first character is no emoji.

**BEHAVIOR**

The first character's `CharEmoji`, then the selectors and tones behind
it.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads the cluster and constant tables only.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

Who chooses the font a cluster is drawn in asks, and the console for
the two cells such a cluster takes.

**BUGS**

None known.

**SEE ALSO**

`CharEmoji`, `ClusterEnd`, `CharWidth`

**EXAMPLES**

```zig
const end = ub.ClusterEnd(text.ptr, text.len, at);
if (ub.IsPictured(text[at..end].ptr, end - at)) cells = 2;
```

## IsSoftDotted

Whether a character's dot goes when a mark is put above it.

**SYNOPSIS**

```zig
fn IsSoftDotted(ub: *UnicodeBase, char: u32) bool
```

**SINCE**

1.3. LVO -128.

**INPUTS**

- `char`: a code point; one past U+10FFFF is no character.

**RESULT**

True for a character Unicode's Soft_Dotted holds: `i`, `j`, and the
letters written with their dot (`į`, `ɨ`, `ⅈ`).

**BEHAVIOR**

PropList.txt's Soft_Dotted.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and nothing else.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

An `i` with an accent above is drawn without its dot. On the ESP32s,
whose ROM has no property tables, it is `i` and `j`.

**BUGS**

None known.

**SEE ALSO**

`CombiningClass`, `GetCharSet`

**EXAMPLES**

```zig
const dotless = ub.IsSoftDotted(letter) and ub.CombiningClass(mark) == 230;
```

## IsSpace

Whether a character is white space.

**SYNOPSIS**

```zig
fn IsSpace(ub: *UnicodeBase, char: u32) bool
```

**SINCE**

1.3. LVO -124.

**INPUTS**

- `char`: a code point; one past U+10FFFF is no character.

**RESULT**

True for a character Unicode's White_Space holds: TAB to CR, the
space, U+0085, the no-break space, the spaces of U+2000 to U+200A,
the line and paragraph separators and the ideographic space among
them.

**BEHAVIOR**

PropList.txt's White_Space. The joiners and the zero-width space are
none: they are format characters.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and nothing else.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

On the ESP32s, whose ROM has no property tables, it is a space or a
separator of `CharClass`, or TAB to CR.

**BUGS**

None known.

**SEE ALSO**

`CharClass`, `GetCharSet`

**EXAMPLES**

```zig
while (at < length and ub.IsSpace(chars[at])) at += 1;
```

## LowerChar

A character's simple lower case.

**SYNOPSIS**

```zig
fn LowerChar(ub: *UnicodeBase, char: u32) u32
```

**SINCE**

1.0. LVO -28.

**INPUTS**

- `char`: a code point; one past U+10FFFF is no character.

**RESULT**

Its lower case, one character - `ä` for `Ä`, `i` for `İ`, `σ` for
`Σ`; `char` itself where it has none.

**BEHAVIOR**

UnicodeData.txt's simple lower case mapping, from the same runs as
`FoldChar`.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and nothing else.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

A capital sigma is always `σ` here; the one that ends a word is
`FullCase`'s `UNICODE_LOWER_FINAL`.

**BUGS**

None known.

**SEE ALSO**

`FullCase`, `UpperChar`, `FoldChar`

**EXAMPLES**

```zig
const small = ub.LowerChar(letter);
```

## MirrorChar

The character a character is mirrored to.

**SYNOPSIS**

```zig
fn MirrorChar(ub: *UnicodeBase, char: u32) u32
```

**SINCE**

1.0. LVO -72.

**INPUTS**

- `char`: a code point; one past U+10FFFF is no character.

**RESULT**

The character `char` is drawn as in a text read from right to left -
`)` for `(`, `»` for `«` -, or 0 for one Unicode does not mirror to
another.

**BEHAVIOR**

BidiMirroring.txt's pairs, sorted, searched by halves.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and nothing else.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

A character Unicode mirrors without a pair is drawn as itself turned
round by whoever draws it.

**BUGS**

None known.

**SEE ALSO**

`CharClass`

**EXAMPLES**

```zig
const mirrored = ub.MirrorChar(char);
const drawn = if (right_to_left and mirrored != 0) mirrored else char;
```

## NextLineBreak

The next place a line may break at.

**SYNOPSIS**

```zig
fn NextLineBreak(ub: *UnicodeBase, breaker: *unicode.LineBreaker, place: *unicode.LineBreak) bool
```

**SINCE**

1.0. LVO -96.

**INPUTS**

- `breaker`: where the walk is: `text` and `tailoring` set by the
  caller, every other field left as it starts.
- `place`: where the answer goes.

**RESULT**

True with `place` set: the byte the next line would start at, and
whether it must start there - after a line feed, a carriage return, a
next line, a line or paragraph separator, a form feed or a vertical
tab, and at the end of the text. False after the end.

**BEHAVIOR**

As the browsers break lines - Chrome's rules, measured in Chrome 158 -,
tailored as CSS asks: `line-break`'s strictness, `word-break`, whether
a soft hyphen breaks (`hyphens`). That is Unicode's line breaking
algorithm (UAX #14) as ICU 78 has it, with Blink's own answers before
it: after a run of spaces, tabs and line feeds a line may always break
(before `)` or `!` too), before one never; between two ASCII
characters by Blink's table (after a hyphen or a question mark, before
an opening bracket after punctuation; not after `/`, not in `-3` at a
word's start); between two characters up to U+00FF by the rules for
the two alone; `word-break: break-all` and `keep-all` by Blink's
tables and general categories; never right after a soft hyphen with
`hyphens: none`. Since 1.9; UAX #14 alone before.
Text tailored for Chinese and Japanese (`LineTailoring.cjk`) is broken
by ICU's rules for the two, breaking normally or loosely: `〜` and `゠`
may start a line, `“` and `”` open and close; loosely also the
hyphens after an ideograph, the marks in the middle of a cell
(`・ ！ ？ ： ； ‼`), before a wide suffix (`° ‰ ％`) and after a wide
prefix (`€ № ￥`). Since 1.10; before, `〜` and `゠` started a line
in every language unless breaking strictly.
Each call reads on from where the last stopped. A byte that is no UTF-8
is read as U+FFFD.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads the text and constant tables and writes
  `breaker` and `place`.
- Locks: none needed; one walk is one task's.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated; `breaker` and `place` are the caller's.

**NOTES**

The text is read where it is: it stays the caller's and unchanged
until the walk is done.
Chrome starts its rules afresh at each line's start; here the rules
read from the text's start. Which text is Chinese or Japanese is the
caller's to say: Chrome asks ICU for those rules by the text's
language - Chinese with `line-break: auto`, `normal` and `loose`,
Japanese and Korean with `normal` and `loose`.
On the ESP32s, whose ROM has not the line break tables, it answers
false at once.

**BUGS**

None known.

**SEE ALSO**

`NextWordBreak`, `ClusterEnd`

**EXAMPLES**

```zig
var breaker: sdk.unicode.LineBreaker = .{ .text = text, .tailoring = .{} };
var place: sdk.unicode.LineBreak = undefined;
while (ub.NextLineBreak(&breaker, &place)) { ... } // 2, 8, 12 of "A dog's day."
```

## NextWordBreak

The next place a word begins or ends at.

**SYNOPSIS**

```zig
fn NextWordBreak(ub: *UnicodeBase, breaker: *unicode.WordBreaker, at: *usize) bool
```

**SINCE**

1.0. LVO -100.

**INPUTS**

- `breaker`: where the walk is: `text` set by the caller, every other
  field left as it starts.
- `at`: where the answer goes.

**RESULT**

True with `at` set to the next place a word begins or ends at, the
end of the text the last; false after the end.

**BEHAVIOR**

Unicode's word boundaries (UAX #29): a word of letters with the
apostrophes and points inside it, a number with its separators, a run
of katakana, pictographs a joiner makes one, each space and each
punctuation mark a piece of its own. Each call reads on from where the
last stopped. A byte that is no UTF-8 is read as U+FFFD.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads the text and constant tables and writes
  `breaker` and `at`.
- Locks: none needed; one walk is one task's.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated; `breaker` and `at` are the caller's.

**NOTES**

What a double click selects, and where a word for capitalizing
begins.
On the ESP32s, whose ROM has not the word break tables, it answers
false at once.

**BUGS**

None known.

**SEE ALSO**

`NextLineBreak`

**EXAMPLES**

```zig
var breaker: sdk.unicode.WordBreaker = .{ .text = text };
var at: usize = undefined;
while (ub.NextWordBreak(&breaker, &at)) { ... } // 5, 6, 10, 11 of "Don't stop."
```

## NormalizeText

A text in one of Unicode's four normal forms.

**SYNOPSIS**

```zig
fn NormalizeText(ub: *UnicodeBase, text: [*]const u8, length: usize, form: u32, into: ?[*]u8, size: usize) usize
```

**SINCE**

1.4. LVO -136.

**INPUTS**

- `text`, `length`: the text, UTF-8.
- `form`: `UNICODE_NFC` (composed), `UNICODE_NFD` (taken apart),
  `UNICODE_NFKC` or `UNICODE_NFKD` (the same with the compatibility
  decompositions: `ﬁ` is `fi`, `²` is `2`, a full-width letter the
  letter).
- `into`: where the text in its form goes; null to measure it. Not
  `text`, nor any part of it.
- `size`: the bytes `into` holds.

**RESULT**

The bytes the text takes in its form, all of them written when
`size` is that many or more; with fewer, the whole characters that
fit. `NORMAL_UNKNOWN` for a `form` that is none of the four,
`NORMAL_NOMEMORY` when a run of marks found no memory,
`NORMAL_ABSENT` where the ROM has no normal forms.

**BEHAVIOR**

Unicode's normalization (UAX #15): every character taken apart -
canonically, and for NFKC and NFKD by its compatibility
decomposition too -, Hangul's syllables by their arithmetic; the
marks after a starter sorted by `CombiningClass`, marks of one class
in their order; for NFC and NFKC each part put together again where
a composition exists and the composition exclusions allow it. A
byte that is no UTF-8 is read as U+FFFD.

**CONTEXT**

- Waits: no.
- Interrupts: no - a run of more than 32 marks allocates.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is kept: memory a long run of marks takes is freed before it
returns. `into` is the caller's.

**NOTES**

Two texts are canonically the same - `é` and `e` with U+0301 - when
their NFC (or NFD) is; NFKC makes `ﬁ`, `fi` and `ｆｉ` one. A text
grows by up to three times in NFD, and one character by up to 18 in
NFKD (U+FDFA). `IsNormalized` answers whether a text already is in a
form, mostly without walking it. The normal forms are in the ROM of
the 64-bit machines only.

**BUGS**

None known.

**SEE ALSO**

`IsNormalized`, `CombiningClass`, `ComposeChars`

**EXAMPLES**

```zig
const size = ub.NormalizeText(text.ptr, text.len, sdk.unicode.UNICODE_NFC, null, 0);
if (size >= sdk.unicode.NORMAL_NOMEMORY) return error.NoForm;
const composed: [*]u8 = @ptrCast(sys.AllocVec(size, sdk.exec.MEMF_ANY) orelse return error.NoMemory);
_ = ub.NormalizeText(text.ptr, text.len, sdk.unicode.UNICODE_NFC, composed, size);
```

## TitleChar

A character's simple title case.

**SYNOPSIS**

```zig
fn TitleChar(ub: *UnicodeBase, char: u32) u32
```

**SINCE**

1.0. LVO -32.

**INPUTS**

- `char`: a code point; one past U+10FFFF is no character.

**RESULT**

Its title case, one character: `ǅ` for `ǆ` and `Ǆ`, the upper case for
the letters that are one letter; `char` itself where it has none.

**BEHAVIOR**

UnicodeData.txt's simple title case mapping, from the same runs as
`FoldChar`.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and nothing else.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

What the first letter of a word is written as when only that one is
capital.

**BUGS**

None known.

**SEE ALSO**

`FullCase`, `UpperChar`

**EXAMPLES**

```zig
into[0] = ub.TitleChar(first);
```

## UpperChar

A character's simple upper case.

**SYNOPSIS**

```zig
fn UpperChar(ub: *UnicodeBase, char: u32) u32
```

**SINCE**

1.0. LVO -24.

**INPUTS**

- `char`: a code point; one past U+10FFFF is no character.

**RESULT**

Its upper case, one character - `Ä` for `ä`, `Σ` for `ς`; `char`
itself where it has none, `ß` among them, whose upper case is two
characters.

**BEHAVIOR**

UnicodeData.txt's simple upper case mapping, from the same runs as
`FoldChar`.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads constant tables and nothing else.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

A text written in capitals takes the full case (`FullCase`), which
makes `SS` of `ß`.

**BUGS**

None known.

**SEE ALSO**

`FullCase`, `LowerChar`, `TitleChar`, `FoldChar`

**EXAMPLES**

```zig
const capital = ub.UpperChar(letter);
```
