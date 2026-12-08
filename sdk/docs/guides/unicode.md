# unicode.library

What each character is, by Unicode's tables: its case, its class, the
cells of a console it takes, how it stands to the emoji, the letter
under its marks, its mirror, what two characters compose to - and of a
text, where its clusters, lines and words break, and how two texts
compare once folded. Every call is in
[`autodocs/unicode.md`](../autodocs/unicode.md).

The library is in the ROM of every machine. Its tables are Unicode
16.0.0, written by `tools/foldgen` from the files
`scripts/fetch-unicode.sh` fetches. The calls keep no state: any task
may call them at once, and an interrupt may too.

What only text layout asks for - the places lines and words break, the
full case, Cased, Case_Ignorable and the final sigma - is in the ROM of
the 64-bit machines. On the ESP32s, whose disk holds nothing that lays
text out, those calls answer from what is there: `NextLineBreak` and
`NextWordBreak` find no place, `FullCase` gives the simple case,
`IsCased` and `IsCaseIgnorable` go by the character's class, and
`IsFinalSigma` says no.

```zig
const ub: *sdk.interface.unicode.UnicodeBase = @ptrCast(sys.OpenLibrary(sdk.unicode.UNICODENAME, 1) orelse return error.NoUnicode);
defer sys.CloseLibrary(ub.lib());
```

## Case

| Call | Answers |
| --- | --- |
| `FoldChar` | the simple case folding: `ä` for `Ä`, `ß` for `ẞ`, `σ` for `Σ` and `ς` |
| `UpperChar`, `LowerChar`, `TitleChar` | the simple case, one character; the character itself where it has none |
| `FullCase(char, how, into)` | the full case, one to three characters: `SS` for `ß` in capitals, `Ss` in title case, `ς` for a sigma that ends a word |
| `IsCased`, `IsCaseIgnorable` | Unicode's Cased and Case_Ignorable |
| `IsFinalSigma(before, after)` | whether a capital sigma between the two ends a word |

Folding is one code point to one, the same whatever language is set,
and it is what every name is compared by: files, volumes, keymaps, a
shortcut's letter. `ß` keeps its folding, so `Straße` and `STRASSE`
are two names. A text written in capitals takes `FullCase`; the rules
of one language - Turkish's dotted and dotless i - are not kept.

## Characters

| Call | Answers |
| --- | --- |
| `CharClass` | a letter of a case or of none, a mark, a digit, another number, punctuation, a symbol, a space, a separator, a control, a format character, private use, unassigned |
| `CharWidth` | 0 for the marks and format characters, 2 for wide and full-width ones, emoji among them, 1 for the rest |
| `CharEmoji` | none, drawn as text until U+FE0F follows, drawn as a picture until U+FE0E follows, and whether a skin tone may follow |
| `FullWidthChar` | `Ａ` for `A`, U+3000 for the space |
| `BaseLetter` | `A` for `Ā`, `α` for `ἀ`; 0 for no letter with marks |
| `MirrorChar` | `)` for `(` in text read from right to left; 0 for none |
| `ComposeChars` | `é` for `e` and U+0301; 0 for two that make none |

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

Every call reads a byte that is no UTF-8 as U+FFFD.
