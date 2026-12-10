# numeral.library

numeral.library's functions: numbers written as text and read back,
exactly, in any radix from 2 to 36 (sdk.numeral).
Open it with OpenLibrary("numeral.library", 1).

Generated from the source by `./zig build autodoc`.

## Index

- [FormatDouble](#formatdouble) - Writes a double - or a float - as text: as few digits as read back as the same number, a number of significant digits, or a number of digits after the point.
- [FormatInteger](#formatinteger) - Writes a whole number of 64 bits, signed or not, as its digits.
- [ParseDouble](#parsedouble) - Reads the number a text starts with, as the double nearest it - or the float nearest it, widened to a double.

## FormatDouble

Writes a double - or a float - as text: as few digits as read back as the same number, a number of significant digits, or a number of digits after the point.

**SYNOPSIS**

```zig
fn FormatDouble(base: *NumeralBase, value: f64, radix: u32, digits: u32, flags: u32, into: ?[*]u8, size: usize) usize
```

**SINCE**

1.0. LVO -20.

**INPUTS**

- `value`: the number.
- `radix`: 2 to 36; 10 with `NUMERALF_PRECISION` and
  `NUMERALF_FRACTION`.
- `digits`: with `NUMERALF_PRECISION` the significant digits, 1 to
  `NUMERAL_MAXDIGITS` (101); with `NUMERALF_FRACTION` the digits after
  the point, 0 to 101; not looked at otherwise.
- `flags`: one of `NUMERALF_SHORTEST` (0), `NUMERALF_PRECISION` and
  `NUMERALF_FRACTION`; one of `NUMERALF_AUTOEXPONENT` (0),
  `NUMERALF_EXPONENT` and `NUMERALF_NOEXPONENT`; and
  `NUMERALF_MINUSZERO`, `NUMERALF_SINGLE` (since 1.3) and
  `NUMERALF_TIEEVEN` (since 1.3).
- `into`: where the text goes; null to ask only its length.
- `size`: the room at `into` in bytes, the NUL included.

**RESULT**

The length in bytes the whole text takes, the NUL not counted. It
fitted where that is below `size`. 0 when the arguments ask for
nothing it writes - a radix past 2 to 36, `digits` out of its range,
a radix other than 10 with `NUMERALF_PRECISION` or
`NUMERALF_FRACTION`, both exponent flags at once -, `into` then
holding an empty text.

**BEHAVIOR**

The digits are those of the number's exact value, rounded once:

- `NUMERALF_SHORTEST` writes as few digits as `ParseDouble` reads
  back as the same double, the nearest to the exact value where
  several such are as few, a tie to the even one. A whole number
  below 2^53 is its digits.
- `NUMERALF_PRECISION` writes `digits` significant digits, a tie
  rounded away from zero; trailing zeros stay.
- `NUMERALF_FRACTION` writes `digits` digits after the point - none,
  and no point, for 0 -, a tie rounded away from zero, every digit
  before the point written out and never an exponent.

`NUMERALF_TIEEVEN` rounds the tie of `NUMERALF_PRECISION` and
`NUMERALF_FRACTION` - a value exactly halfway between two numbers of
the digits asked for - to the one whose last digit is even, as C's
`printf` does: 0.125 to two places is `0.12`, 2.5 to none `2`, and
1234565 to six significant digits `1.23456e+6`; a value only near
halfway rounds to the nearer as before. `NUMERALF_SHORTEST` does not
look at it.

`NUMERALF_SINGLE` takes the value as a float (f32) widened to a
double - a double that is none is first rounded to the nearest
float, a tie to the even one, past the largest an infinity -, and
`NUMERALF_SHORTEST` writes as few digits as `ParseDouble` with
`NUMERALPF_SINGLE` reads back as the same float: the digits Ryu and
Zig's `{d}` and `{e}` write for an f32 (0.1 as a float is `0.1`, not
`0.10000000149011612`; the largest float `3.4028235e+38`). A whole
number below 2^24 is its digits; where an exponent is written stays
as without it. The other two formats write the float's exact value
as they write a double's.

The text is a `-` for a number below zero, the digits - `0`-`9`, then
`a`-`z` from 10 - and a point where there is a fraction:

- Without an exponent, a number below 1 starts `0.`, and a large one
  ends in zeros where its digits run out.
- With an exponent, one digit stands before the point, and after the
  digits `e` in radix 10, `p` in radix 2, 4, 8 and 16 - its exponent
  then of 2 -, `@` in any other, and the exponent with its sign:
  `1e+21`, `1.5e-7`, `1p-30`.
- `NUMERALF_AUTOEXPONENT` writes an exponent where the number is
  below radix^-6, or from radix^n on: n is 21 for `NUMERALF_SHORTEST`
  in radix 10, 4 past the most digits a double needs in another
  radix (58 in radix 2), and `digits` for `NUMERALF_PRECISION` - as
  ECMAScript's `toString`, `toPrecision` and `toFixed` write numbers.
  `NUMERALF_EXPONENT` always writes one, `NUMERALF_NOEXPONENT` never.

Zero is `0` (`-0` for minus zero with `NUMERALF_MINUSZERO`), with the
zeros its format asks for after it; NaN is `NaN`, the infinities
`Infinity` and `-Infinity`. As much as fits in `size - 1` bytes is
written into `into`, and a NUL after it.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it allocates nothing.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Everything is the caller's; nothing is kept.

**NOTES**

It takes up to 1 KiB of the caller's stack: 830 bytes on the
ESP32-P4, 880 on the ESP32-S3, 1040 on x86-64. The longest text is
written in radix 2 without an exponent: 1077 bytes and the NUL, for
minus the smallest double. In radix 10 `NUMERALF_SHORTEST` takes at most 25
bytes, and `NUMERALF_FRACTION` with 101 digits 412; a float's
fewest digits (`NUMERALF_SINGLE`) take at most 22 bytes, 48 with
`NUMERALF_NOEXPONENT`.

Before 1.3 the library knows neither `NUMERALF_SINGLE` nor
`NUMERALF_TIEEVEN` and passes them over: a caller that needs them
checks the library's revision.

**BUGS**

None known.

**SEE ALSO**

`ParseDouble`

**EXAMPLES**

```zig
var text: [32]u8 = undefined;
_ = nb.FormatDouble(0.1 + 0.2, 10, 0, numeral.NUMERALF_SHORTEST, &text, text.len);
// "0.30000000000000004"
_ = nb.FormatDouble(2.5, 10, 0, numeral.NUMERALF_FRACTION, &text, text.len);
// "3"
_ = nb.FormatDouble(255, 16, 0, 0, &text, text.len);
// "ff"
_ = nb.FormatDouble(@as(f32, 0.1), 10, 0, numeral.NUMERALF_SINGLE, &text, text.len);
// "0.1"
_ = nb.FormatDouble(0.125, 10, 2, numeral.NUMERALF_FRACTION | numeral.NUMERALF_TIEEVEN, &text, text.len);
// "0.12"
```

## FormatInteger

Writes a whole number of 64 bits, signed or not, as its digits.

**SYNOPSIS**

```zig
fn FormatInteger(base: *NumeralBase, value: u64, radix: u32, flags: u32, into: ?[*]u8, size: usize) usize
```

**SINCE**

1.1. LVO -28.

**INPUTS**

- `value`: the number; with `NUMERALIF_SIGNED` its bits are read as
  an `i64` - a signed number is handed over as `@bitCast` of it.
- `radix`: 2 to 36.
- `flags`: `NUMERALIF_SIGNED`, or 0 for an unsigned number.
- `into`: where the text goes; null to ask only its length.
- `size`: the room at `into` in bytes, the NUL included.

**RESULT**

The length in bytes the whole text takes, the NUL not counted - 1 at
the least. It fitted where that is below `size`. 0 for a radix past
2 to 36, `into` then holding an empty text.

**BEHAVIOR**

The text is a `-` for a signed number below zero, then the number's
digits from the highest, `0`-`9` and then `a`-`z` from 10, with no
leading zeros: `0` for zero, `-9223372036854775808` for the smallest
signed number. As much as fits in `size - 1` bytes is written into
`into`, and a NUL after it.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it allocates nothing.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Everything is the caller's; nothing is kept.

**NOTES**

The longest text is 64 binary digits and a sign, 66 bytes with the
NUL; every number in radix 10 fits 20 bytes, 21 with the NUL. It
takes up to 300 bytes of the caller's stack: 180 on the ESP32-P4, 300
on the ESP32-S3, its 64-bit division included. A number is cut into
pieces that fit 32 bits by at most two 64-bit divisions, so the
32-bit chips do the rest in their own arithmetic.

**BUGS**

None known.

**SEE ALSO**

`FormatDouble`

**EXAMPLES**

```zig
var text: [24]u8 = undefined;
_ = nb.FormatInteger(@bitCast(@as(i64, -42)), 10, numeral.NUMERALIF_SIGNED, &text, text.len);
// "-42"
_ = nb.FormatInteger(0xDEADBEEF, 16, 0, &text, text.len);
// "deadbeef"
_ = nb.FormatInteger(35, 36, 0, &text, text.len);
// "z"
```

## ParseDouble

Reads the number a text starts with, as the double nearest it - or the float nearest it, widened to a double.

**SYNOPSIS**

```zig
fn ParseDouble(base: *NumeralBase, text: [*]const u8, length: usize, radix: u32, flags: u32, used: ?*usize) f64
```

**SINCE**

1.0. LVO -24.

**INPUTS**

- `text`, `length`: the text; it needs no NUL at its end, and a NUL
  in it ends the number.
- `radix`: 2 to 36, or 0 for 10 with the prefixes `flags` allow.
- `flags`: `NUMERALPF_INTEGER`, `NUMERALPF_PREFIXES`,
  `NUMERALPF_LEGACYOCTAL`, `NUMERALPF_UNDERSCORES` and
  `NUMERALPF_SINGLE` (since 1.3).
- `used`: where the bytes the number takes are written; null where
  they are not wanted.

**RESULT**

The double nearest the number, a tie to the even one - with
`NUMERALPF_SINGLE` the float nearest it, a tie to the even one,
widened to a double; NaN, with 0 in `used`, when the text starts with
no number or `radix` is none of the above.

**BEHAVIOR**

The number is read from the first byte - white space before it is no
number:

- A sign, `+` or `-`.
- With a radix of 0, `0x` or `0X` before hex digits, and with
  `NUMERALPF_PREFIXES` `0o` before octal and `0b` before binary ones;
  `0x` is also passed over with a radix of 16. A prefix must be
  followed by a digit of its radix. With `NUMERALPF_LEGACYOCTAL` a
  0 before digits from 0 to 7 alone makes them octal.
- Digits of the radix - `0`-`9`, then `a`-`z` or `A`-`Z` from 10 -,
  with a point among them or before them; `5.` and `.5` are numbers,
  `.` alone is none. With `NUMERALPF_UNDERSCORES` a `_` between two
  digits is passed over.
- An exponent, in radix 10 after `e` or `E`, in another after `@`,
  and in radix 2, 4, 8 and 16 also after `p` or `P` as an exponent of
  2: an optional sign and decimal digits. Where no digit follows the
  letter and its sign, the number ends before the letter.
- Instead of all that, `Infinity`.

`NUMERALPF_INTEGER` reads no point, no exponent and no `Infinity`.
The number ends at the first byte that continues none of these, and
`used` says where. Past the largest double it is an infinity, below
half the smallest one zero, each with the number's sign.

The result is the double nearest the exact value of every digit, in
radix 10 and in the powers of two. In the other radices the digits
after the first 128 bits' worth only count as being there.

`NUMERALPF_SINGLE` reads the same text, and rounds its exact value
once to a float's 24 bits (fewer below 2^-126): not the double
nearest it rounded again, which goes wrong where that double lies
halfway between two floats and the text does not
(`3.4028235677973366e38`, just below halfway between the largest
float and 2^128, is the largest float, though the double nearest it
is that halfway point). From halfway past the largest float on - the
tie to the even one - it is an infinity, at half the smallest float
(2^-150) or below it zero. The float is handed back as the double it
widens to, which a cast to f32 takes as it is.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it allocates nothing.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Everything is the caller's; nothing is kept.

**NOTES**

It takes up to 1 KiB of the caller's stack: 640 bytes on the
ESP32-P4, 1000 on 64-bit RISC-V. A decimal number of more than 38
significant digits takes 800 bytes more: such a number is read a
second time, to 800 digits.

**BUGS**

None known.

**SEE ALSO**

`FormatDouble`

**EXAMPLES**

```zig
var used: usize = 0;
const width = nb.ParseDouble("12.5px", 6, 10, 0, &used);
// 12.5, used 4
const mask = nb.ParseDouble("0xff", 4, 0, 0, null);
// 255
const million = nb.ParseDouble("1_000_000", 9, 10, numeral.NUMERALPF_UNDERSCORES, null);
// 1000000
const tenth: f32 = @floatCast(nb.ParseDouble("0.1", 3, 10, numeral.NUMERALPF_SINGLE, null));
// 0.1 as a float: 0.100000001490116119384765625
```
