# Third-party notices

PowerOS is under the Mozilla Public License 2.0 (`LICENSE`). The works
below are by others and come under their own licences.

## Chromium's broken-image icon and media controls' icons

`src/disk/libs/html/engine/page/build.zig` (`broken_icon`) holds the
16-pixel icon html.library shows for a picture that cannot be had: the
pixels of Chromium's `broken_image.png`, as Chrome draws them.

`src/disk/libs/html/engine/page/controls.zig` (`icons`) holds the
outlines of the icons of Chromium's media controls - play, pause, the
volume's, full screen, the menu's, closed captions, back and the check
mark of its menu (`third_party/blink/renderer/modules/media_controls/
resources/ic_*.svg`) -, which html.library draws on a `<video>`'s and an
`<audio>`'s controls as Chrome draws them.

`src/disk/libs/css/style/counter_styles.zig` (`predefined`) holds the
predefined counter styles' rules as Blink writes them
(`third_party/blink/renderer/core/css/ua_counter_style_map.cc`) - CSS
Counter Styles 3's, and Blink's own `ethiopic-halehame*`, `hangul`,
`hangul-consonant` and `urdu` -, and
`src/disk/libs/html/engine/page/counters.zig` (`cjkTable`) the tables of
the Chinese and Korean longhand styles as Blink keeps them
(`counter_style.cc`), which css.library and html.library write a
counter in as Chrome writes it.

```
Copyright 2015 The Chromium Authors

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are
met:

   * Redistributions of source code must retain the above copyright
notice, this list of conditions and the following disclaimer.
   * Redistributions in binary form must reproduce the above
copyright notice, this list of conditions and the following disclaimer
in the documentation and/or other materials provided with the
distribution.
   * Neither the name of Google LLC nor the names of its
contributors may be used to endorse or promote products derived from
this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
"AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT
OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT
LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
(INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```

## Noto Serif CJK

The 64-bit machines' disks carry Noto Serif CJK Regular, version 2.003
(`notofonts/noto-cjk`, tag `Serif2.003`), which `scripts/fetch-fonts.sh`
fetches into `toolchain/fonts/noto/`: the file `NotoSerifCJK-Regular.ttc`
as it is, in `FONTS:cjk-serif-jp/`, and its five fonts - Japan's,
Korea's, China's, Taiwan's and Hong Kong's forms - as the families
`FONTS:cjk-serif-jp`, `-kr`, `-sc`, `-tc` and `-hk`. html.library draws a
page's `serif` in Japanese, Korean and Chinese in them. The licence
goes beside them on the disk, as `FONTS:cjk-serif.licence`.

```
© 2017-2024 Adobe (http://www.adobe.com/). Noto is a trademark of
Google Inc.

This Font Software is licensed under the SIL Open Font License,
Version 1.1. This license is copied in FONTS:cjk-serif.licence, and is
also available with a FAQ at: http://scripts.sil.org/OFL
```

## Noto Sans Armenian

The 64-bit machines' disks carry Noto Sans Armenian, Regular and Bold,
version 2.008 (`notofonts/armenian`, release `NotoSansArmenian-v2.008`),
which `scripts/fetch-fonts.sh` fetches into `toolchain/fonts/noto/`: the
files `NotoSansArmenian-Regular.ttf` and `NotoSansArmenian-Bold.ttf` of
the release's `unhinted/ttf/` as they are, as the families
`FONTS:armenian` and `FONTS:armenian-bold`. `font.prefs` names
`armenian.font` among the fonts a text falls back to, so the letters of
Armenian, its punctuation and its ligatures are drawn from it in a text
of any font - a web page's, and its `armenian`, `lower-armenian` and
`upper-armenian` list markers. The licence goes beside them on the
disk, as `FONTS:armenian.licence`.

```
Copyright 2022 The Noto Project Authors (https://github.com/notofonts/armenian)

This Font Software is licensed under the SIL Open Font License,
Version 1.1. This license is copied in FONTS:armenian.licence, and is
also available with a FAQ at: https://scripts.sil.org/OFL
```

## FreeType's autofitter

`src/disk/libs/truetype/render/_autohint.zig` is a port of the vertical
half of FreeType 2.15's Latin autofitter (`src/autofit/aflatin.c`,
`afhints.c`, `afglobal.c` and the script ranges of `afranges.c`) and of
the fixed-point arithmetic it uses (`src/base/ftcalc.c`): the
light hinting Chrome's text has on Linux, which truetype.library gives
a TrueType font's Latin glyphs. It is under the FreeType Project
License.

```
Portions of this software are copyright © 1996-2025 The FreeType
Project (www.freetype.org).  All rights reserved.

FreeType 2 is distributed under the FreeType Project License (FTL),
docs/FTL.TXT in its sources: use, modification and redistribution are
permitted provided that the credit above is given in the
documentation of products using it.
```
