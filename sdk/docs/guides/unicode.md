# unicode.library

What each character is, by Unicode's tables: its case, its class, the
cells of a console it takes, how it stands to the emoji, the letter
under its marks, its mirror, what two characters compose to and what
one is taken apart into, the script it is written in, how it joins its
neighbours, its class in the bidirectional algorithm and the bracket it
pairs with - and of a text, where its clusters, lines and words break,
how two texts compare once folded, and its normal forms; and the sets
of characters a property names. Every call is in
[`autodocs/unicode.md`](../autodocs/unicode.md).

The library is in the ROM of every machine. Its tables are Unicode
18.0.0, written by `tools/foldgen` from the files
`scripts/fetch-unicode.sh` fetches. The calls keep no state: any task
may call them at once, and an interrupt may too.

The tables and the code that reads them are a module of their own,
`unicode_tables` (`src/rom/libs/unicode/tables`), which the library is
built with. A few build it in rather than call: exec's raw output, for
the cells a character takes, since it writes before any library is
there; the keymaps of the disk, which read what a dead key makes of a
letter and which letter is another's capital as they are compiled;
`C:test/UniBench`, which measures a call against it; and on the host
the tests, mkfs and htmlcompare. Every other program asks the library.
The kinds the library answers or keeps of a character - `Class`,
`Emoji`, and what a `LineBreaker` and a `WordBreaker` remember,
`LineClass` and `WordProperty` - are the SDK's (`sdk/libs/unicode`),
written by foldgen with the tables.

utility.library (made after it, for `ToUpper`, `ToLower`, `Stricmp`
and the patterns without case), graphics.library, intuition.library -
its string gadgets, and the key typed in a window, folded before the
gadgets are asked -, keymap.library, console.device, con-handler and
flashfs-handler ask it what a character is: each opens it at its start
and keeps it. So does every class library (`sdk.gadgets.Base`), a
volume's watchers (`dos.notify.Watchers`) and a sort's `locale.Order`.
On the disk, fat-handler and smb-handler compare names by it - and
smb-handler writes a user's name in capitals by it for NTLM -;
locale.library takes its classes, its case and an order's base letters
from it, anvil.library a drawer a drag goes into, textedit.gadget its
clusters and a search without case, html.library and markdown.datatype
what each character is, a text's case and where it breaks,
truetypeshaping.library a character's script, joining, class and
brackets, and the characters a font draws a text with; `More`,
`Mount`, `Hash`, `MountShare`, Shares and Sheet open it for what each
needs. A call goes through the
jump table; `C:test/UniBench` times it against the same look-up compiled
into a program - the width, class and folding of each character of a
text, the text's clusters, and two names compared once folded - and
says what the call costs on the machine it runs on; `UniBench CONSOLE`
writes the text into a console window instead and gives the time the
console's handler, console.device and graphics.library take for it.

What only text layout asks for - the places lines and words break, the
full case, Cased, Case_Ignorable and the final sigma - is in the ROM of
the 64-bit machines. On the ESP32s, whose disk holds nothing that lays
text out, those calls answer from what is there: `NextLineBreak` and
`NextWordBreak` find no place, `FullCase` gives the simple case,
`IsCased` and `IsCaseIgnorable` go by the character's class, and
`IsFinalSigma` says no. The sets and the properties behind them are in
the 64-bit ROMs only too: on the ESP32s the set calls answer
`CHARSET_ABSENT`, `IsIdStart` is a letter, `IsIdContinue` a letter, a
mark, a digit or `_`, `IsSpace` a space, a separator or TAB to CR,
`IsSoftDotted` `i` and `j`, `CombiningClass` 0, `UNICODE_FOLD` the
simple folding, `NormalizeText` `NORMAL_ABSENT`, `IsNormalized` is true
for a text of ASCII alone, `CharScript` is `Zzzz` (`Zyyy` with
`UNICODE_SCRIPT_NEIGHBOURS`), `CharJoining` none, `CharBidi` `L`,
`BracketPair` none, `DecomposeChar` 0, and `ComposeChars` knows the
pairs of the BMP.

```zig
const ub: *sdk.interface.unicode.UnicodeBase = @ptrCast(sys.OpenLibrary(sdk.unicode.UNICODENAME, 1) orelse return error.NoUnicode);
defer sys.CloseLibrary(ub.lib());
```

## Case

| Call | Answers |
| --- | --- |
| `FoldChar` | the simple case folding: `ä` for `Ä`, `ß` for `ẞ`, `σ` for `Σ` and `ς` |
| `UpperChar`, `LowerChar`, `TitleChar` | the simple case, one character; the character itself where it has none |
| `FullCase(char, how, into)` | the full case, one to three characters: `SS` for `ß` in capitals, `Ss` in title case, `ς` for a sigma that ends a word; with `UNICODE_FOLD` the full folding, `ss` for `ß` |
| `IsCased`, `IsCaseIgnorable` | Unicode's Cased and Case_Ignorable |
| `IsFinalSigma(before, after)` | whether a capital sigma between the two ends a word |

Folding is one code point to one, the same whatever language is set,
and it is what every name is compared by: files, volumes, keymaps, a
shortcut's letter. `ß` keeps its folding, so `Straße` and `STRASSE`
are two names. A text written in capitals takes `FullCase`; the rules
of one language - Turkish's dotted and dotless i - are not kept. Texts
that are to compare as one however they are written - `Straße` and
`STRASSE` - are compared by `FullCase`'s `UNICODE_FOLD`.

## Characters

| Call | Answers |
| --- | --- |
| `CharClass` | a letter of a case or of none, a mark, a digit, another number, punctuation, a symbol, a space, a separator, a control, a format character, private use, unassigned |
| `CharWidth` | 0 for the marks and format characters, 2 for wide and full-width ones, emoji among them, 1 for the rest |
| `CharEmoji` | none, drawn as text until U+FE0F follows, drawn as a picture until U+FE0E follows, and whether a skin tone may follow |
| `FullWidthChar` | `Ａ` for `A`, U+3000 for the space |
| `BaseLetter` | `A` for `Ā`, `α` for `ἀ`; 0 for no letter with marks |
| `MirrorChar` | `)` for `(` in text read from right to left; 0 for none |
| `ComposeChars` | `é` for `e` and U+0301, a Hangul syllable for its jamo; 0 for two that make none |
| `DecomposeChar(char, into)` | a step of the canonical decomposition: `e` and U+0301 for `é`, `K` for the Kelvin sign; how many, 0 for none |
| `IsIdStart`, `IsIdContinue` | whether a character may start an identifier, or go on in one: Unicode's ID_Start and ID_Continue |
| `IsSpace` | Unicode's White_Space: TAB to CR, the spaces, U+0085, the line and paragraph separators |
| `IsSoftDotted` | whether a letter's dot goes when a mark is put above it: `i`, `j`, `į` |
| `CombiningClass` | the order marks are sorted in: 0 for a letter, 220 for a mark below, 230 for one above |

## Writing systems

| Call | Answers |
| --- | --- |
| `CharScript(char, how)` | the script's four letters of ISO 15924 in a u32, the first in the top byte: `Latn`, `Arab`, `Deva`; `Zyyy` for what every script uses, `Zinh` for a mark that takes its letter's, `Zzzz` for none |
| `CharJoining` | how a letter joins its neighbours: none, on the right, on the left, on both sides, making them join, passed over; Syriac's Alaph and Dalath and Rish |
| `CharBidi` | the class in the bidirectional algorithm: `UNICODE_BIDI_L`, `_R`, `_AL`, `_EN`, ... `_PDI` |
| `BracketPair(char, other)` | whether it opens or closes a pair of brackets, and into `other` the one it pairs with |
| `CharOrientation` | how it stands in a column of vertical text (UAX #50): `.rotated` with the line as Latin, `.upright` as ideographs and kana, `.transformed_rotated` or `.transformed_upright` in the font's form for a column where it has one, else turned or upright |

`UNICODE_SCRIPT_NEIGHBOURS` reads a code point Unicode gives no script
- private use, what is not assigned yet - as the characters on both
sides of its stretch when they are one script, and as `Zyyy` when they
are not: a character a later version adds to a block goes with its
neighbours. A font lists a script under the letters in small type
(`latn`); a program that cuts a text into stretches of one script
lets a `Zyyy` or a `Zinh` go with the stretch it is in.

A font that lacks a letter draws its base letter, asked again until
there is one the font has; a mark it lacks is composed with the letter
before.

## Clusters

A cluster is what a reader takes for one character: a letter with its
marks, a carriage return with its line feed, a Hangul syllable written
as its parts, consonants a virama joins, two regional indicators that
are a flag, pictographs a joiner makes one. Nothing is drawn, moved
over or cut inside one.

```zig
// The cells of a console a text takes.
var cells: u32 = 0;
var at: usize = 0;
while (at < text.len) {
    const end = ub.ClusterEnd(text.ptr, text.len, at);
    const first = sdk.utility.utf8.decode(text[at..end]).char;
    cells += if (ub.IsPictured(text[at..end].ptr, end - at)) 2 else ub.CharWidth(first);
    at = end;
}
```

`ClusterStart` goes back from any byte to where its cluster starts - a
cursor moved left steps to `ClusterStart(text, length, cursor - 1)`.
`IsPictured` says whether a cluster is an emoji drawn as a picture.

## Comparing

`CompareFolded(one, one_length, other, other_length)` compares two
texts character by character once folded: 0 for the same name, below
0 when `one` comes first. An order for people to read - a language's
alphabet - is locale.library's `StrnCmp`.

## Breaks

The places a line may break at (Unicode's UAX #14, tailored as CSS
asks) and the places words begin and end at (UAX #29) are walked: the
caller keeps the state, sets the text, and asks for the next place
until there is none.

```zig
var breaker: sdk.unicode.LineBreaker = .{ .text = "A dog's day.", .tailoring = .{} };
var place: sdk.unicode.LineBreak = undefined;
while (ub.NextLineBreak(&breaker, &place)) { ... } // 2, 8, 12 - the last must be made

var words: sdk.unicode.WordBreaker = .{ .text = "Don't stop." };
var at: usize = undefined;
while (ub.NextWordBreak(&words, &at)) { ... } // 5, 6, 10, 11
```

`tailoring` holds CSS's `line-break` strictness, `word-break` and
whether a soft hyphen is a place to break at. A text stays the
caller's, unchanged until its walk is done.

## Normal forms

One text can be written in more than one way: `é` as one character or
as `e` and U+0301, a letter's marks in either order. `NormalizeText`
brings a text to one of Unicode's four normal forms, and texts that are
the same come out the same:

| Form | The text |
| --- | --- |
| `UNICODE_NFC` | composed: every letter with its marks one character where there is one |
| `UNICODE_NFD` | taken apart: a letter and its marks, the marks in the order of their classes |
| `UNICODE_NFKC`, `UNICODE_NFKD` | the same, with the compatibility characters made what they stand for: `ﬁ` is `fi`, `²` is `2`, `Ａ` is `A` |

```zig
const size = ub.NormalizeText(text.ptr, text.len, sdk.unicode.UNICODE_NFC, null, 0);
if (size >= sdk.unicode.NORMAL_NOMEMORY) return error.NoForm; // unknown, absent, no memory
const composed: [*]u8 = @ptrCast(sys.AllocVec(size, sdk.exec.MEMF_ANY) orelse return error.NoMemory);
defer sys.FreeVec(composed);
_ = ub.NormalizeText(text.ptr, text.len, sdk.unicode.UNICODE_NFC, composed, size);
```

With a smaller buffer the whole characters that fit are written and
the answer is still the size. `IsNormalized` says whether a text
already is in a form - mostly by Unicode's quick check alone, else by
walking it to the form and comparing as it goes, nothing copied. A run
of more than 32 marks on one letter takes memory of its own for as long
as the call lasts.

## Sets

The characters a property names - what a regular expression's `\p{...}`
stands for - come as a sorted list of ranges, `{ first, last }` each,
none overlapping or touching another:

| Asked | Answers |
| --- | --- |
| `GetCharSet("gc", "Lu", ...)`, `GetCharSet("Lu", null, ...)` | a general category, or a group of them: `L`, `LC`, `M`, `N`, `P`, `S`, `Z`, `C` |
| `GetCharSet("sc", "Greek", ...)` | the characters of a script |
| `GetCharSet("scx", "Greek", ...)` | the characters a script uses, those it shares with others among them |
| `GetCharSet("Alphabetic", null, ...)` | a binary property: the 50 of Unicode's a pattern may name, and `Any`, `ASCII`, `Assigned` |
| `GetCharSet("RGI_Emoji", null, ...)` | of a property of strings, the characters that are a member alone |
| `GetCharStrings("RGI_Emoji", ...)` | its strings of two characters or more, each in UTF-8 ended by a NUL, an empty one after the last |
| `FoldCharSet(set, count, how, ...)` | a set's image under the simple case folding (`CHARSET_FOLD`) or the upper case (`CHARSET_UPPER`) |

Every name has its long and short forms and its aliases
(`Uppercase_Letter`, `Lu`; `Alphabetic`, `Alpha`); `CHARSET_LOOSE`
compares them as Unicode's loose matching does (`general category`,
`isAlpha`). A call asked with `into` null answers how many ranges, or
how many bytes, it takes; with a smaller array it writes as many ranges
as fit and still answers the count, and `GetCharStrings` writes nothing.

```zig
const count = ub.GetCharSet("scx", "Greek", 0, null, 0);
if (count >= sdk.unicode.CHARSET_NOMEMORY) return error.NoSet; // unknown, absent
const ranges: [*][2]u32 = @ptrCast(@alignCast(sys.AllocVec(count * 8, sdk.exec.MEMF_ANY) orelse return error.NoMemory));
defer sys.FreeVec(ranges);
_ = ub.GetCharSet("scx", "Greek", 0, ranges, count);
```

A class matched without care for case is the set's image: what each
member is folded to. A character of the text, folded the same way, is
in the image when some member is. `FoldCharSet` works in a block of
its own of up to 12 KB.

Every call reads a byte that is no UTF-8 as U+FFFD.
