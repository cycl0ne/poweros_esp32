# Prefs

Prefs holds the system's settings in one window: the style that gadgets,
windows and menus are drawn in, the colours of the screens, the fonts,
the desktop, the country and the language, the sound, the dock and a few
of the system's own settings.

## Starting it

Double-click its icon, or type `SYS:Programs/Prefs` in a shell.
`SYS:Programs/Prefs PAGE=DOCK` opens it on a page, named as its tab is -
which is what **Dock Settings...** in the dock's menu does.

## The pages

The settings are on eleven pages, under tabs:

- **Style:** the looks there are to choose from - one style file each in
  SYS:Prefs/Presets/Styles - and a few gadgets drawn in the one chosen.
  Choosing one makes it the style being edited, which the other pages
  can then change.
- **Advanced:** a part and a state chosen at the top, and that part's
  look in that state below: its border and the way a bevel's corners
  meet, its colours, its border's thickness, its corners' radius, its
  padding, its opacity and how long a change into the state takes. A
  field left empty is the system's default; a value that means nothing
  is refused, and the line at the bottom says why. Beside each colour a
  chooser picks the default, one of the screen's pens, or a colour of
  its own; the field beside it takes a pen's name, a blend of up to three
  pens (`BACKGROUND:8+SHINE:7+FILL`), `#RRGGBB`, `#AARRGGBB` or, for a
  background, two colours `#top..#bottom`.
- **Colours:** the system's twelve pens, which every screen without pens
  of its own is drawn in, each typed as `#RRGGBB` or picked on the colour
  wheel, and a button for the built-in ones.
- **Fonts:** the fonts of the screens, the windows, the consoles and the
  desktop's icons, and under them the two a document is read in - its
  text, and the code in it, which is also what a plain text file is
  shown in. MultiView reads a Markdown file in them. Below them the
  families a character no font of a text has is looked for in, and the
  families a document's generic fonts are drawn in - a serif, a
  sans-serif, a fixed-width, a handwriting, a decorative font and one
  of mathematics, which a web page's formulas are set in (`math.font`,
  STIX Two Math, when left empty).
- **Desktop:** the desktop's ground - one colour, or two shaded from top
  to bottom - a picture over it and how it is placed, how large icons are
  shown, whether an icon that is moved snaps into the nearest free cell
  of the grid (as the desktop's Window menu switches it too), how a
  drawer with no view of its own is shown, and whether each drawer opens
  in a window of its own (A window per drawer) or in the window of the
  drawer it is in - the default; a disk opens a window of its own either
  way - and whether each drawer's window has its ribbon of commands
  across the top (A ribbon in each drawer, the default; the desktop's
  Window menu switches it too).
- **System:** the double-click time, the height of a screen's font when
  it is given none, when the keyboard on the screen comes up, whether a
  window may be moved partly past the screen's edges, and whether the
  close, depth and zoom gadgets in the title bars are wide.
- **Region:** the country, whose dates, numbers and money the system
  writes; the languages wanted, the preferred first - a click on one
  in the list of those there are puts it on the preferred list after the
  ones there, one picked on that list moves up or down with Up and Down
  or comes off it with Remove, Clear empties it, and with none the
  country's own is used -
  texts are shown in the first of them a program has them in. Each
  country and language is listed by its own name, as its file gives it
  (Deutschland, 日本語), and a language no program is translated into
  is marked as giving its dates only: programs' texts then come from
  the languages after it on the list, else they are English. And the
  time zone, picked by the places that keep it or typed as a POSIX TZ
  rule (`CET-1CEST,M3.5.0,M10.5.0/3`), a rule that is none refused;
  and the keymap the keyboard types by, from the ones keymap.library
  has and the files of DEVS:Keymaps - or none kept, and the keymap
  stays as it is.
  Under them a date, a time, a number and an amount of money as the
  page's settings write them.
- **Sound:** the outputs and their volumes on the left - which one is
  preferred, played through whenever it is there and taking the sound
  over when it is plugged in, and a slider for each output that is
  there or that the settings name, heard at once while it moves; under
  them the equalizer of the output picked above it, a slider for each
  of ten bands from 31 Hz to 16 kHz, -12 to +12 dB, heard at once, a
  Preset chooser of curves by name (Classical, Rock, Techno, Speech, ...)
  and Flat - and the beep on the right: whether the screen flashes, and the sound
  played with it - none, a tone of a pitch and a length, or a sound
  file - at what volume. Test plays the beep as it is set; a line at
  the bottom says what came of it.
- **Dock:** the edge of the screen the dock lies along, the most pixels
  its pictures are shown at, when the entries' names are shown - never,
  by the one under the pointer, or always - whether the dock goes
  when the pointer leaves it, and whether the windows open are listed on
  it after its entries. On the 64-bit machines also whether the
  entries near the pointer grow, and to how many pixels - more than the
  icon size - and whether the dock starts with the desktop: Save moves
  it and its icon into SYS:WBStartup, or out into SYS:Programs, where
  it is started by hand; Use leaves it where it is. The entries
  themselves are changed on the dock.
- **Update:** where this machine looks for a newer system - a release
  package: a path (a stick, a share, a second disk) or an http address;
  empty, the one it was installed from - whether it looks once at every
  start, whether what is found is written without being asked for, and
  whether the files the firmware reads are written with it. The page
  writes `update.prefs` and nothing else: `C:Update AUTO` is what looks,
  from the start's own shell, and says what there is on the desktop.
- **Captions:** how the captions and subtitles over the films of web
  pages are shown, over what a page gives them, as a browser's caption
  settings are: the text's size in percent (25 to 400; 100 is the
  page's own), its font family, its colour and opacity, its edge -
  none, raised, depressed, uniform or a drop shadow -, the colour behind
  its lines and the colour behind the whole caption, each with its
  opacity. A colour is typed as `#RRGGBB` or picked on the colour
  wheel; left empty it is the page's own, and an opacity counts only
  with its colour. A line under them shows the sentence as a caption
  would be: over a film's grey, in the colours, the font family and
  with the edge's shadows. The page writes `captions.prefs`; pages
  opened from then on show it, and a page MultiView shows changes its
  captions at once as Use or Save is pressed. MultiView's list of a
  film's captions opens this page (`PAGE=CAPTIONS`).

The colour wheel opens in a window of its own over the editor: the wheel,
its brightness beside it, the colour shown on a button and typed in a
field, and OK and Cancel. Until it is closed the editor takes no input.

## Keeping the settings

- **Save** keeps the settings for good: they are written to ENV:Sys and
  ENVARC:Sys - the time zone to Sys/timezone, the country, the
  languages and the keymap to Sys/locale.prefs.
- **Use** keeps them until the machine starts again: they are written to
  ENV:Sys alone.
- **Cancel** leaves everything as it was; the volumes, the equalizers
  and the preferred output, which change while they are set, go back to
  what they were, as they do when the window is closed.

Save and Use hand the settings to the system at once. Every open window
takes the style, the colours and the title bars' gadgets straight away;
new fonts are used by what opens from then on, and so are the country and
the languages: dos writes its dates and messages in them at once, a
program that is running keeps the ones it started with.
