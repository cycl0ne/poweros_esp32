# Recorder

The Recorder records what is on the display as a film: the whole
display, one window or a part of the display, with the sound the machine
plays and the microphone.

## Starting it

Double-click its icon in SYS:Programs, or type `SYS:Programs/Recorder`
in a shell: a window opens with what to record and how. Typed with
arguments it records from the shell instead, without a window:

```
Recorder TO <file or drawer> [WINDOW <title or pattern>] [BOX <left,top,width,height>]
         [PICK WINDOW|BOX] [SECONDS <n>] [FPS <n>] [QUALITY <n>]
         [KIND MP4|MKV|WEBM] [CODEC H264|H265|AV1]
         [NOSOUND] [FLAT] [MIC] [MICLEVEL <percent>] [POINTER] [QUIET]
```

- `TO` is the film's file, or a drawer: then the film is named in it by
  the moment it started, as the window names them.
- `WINDOW` records the window with that title - the whole title, case not
  counted - or the frontmost one a pattern matches (`WINDOW "Shell#?"`),
  on any screen; `BOX` that part of the display, `PICK WINDOW` the window
  clicked and `PICK BOX` the part dragged out, as the window picks them.
  Without any of them the whole display is recorded.
- `SECONDS` ends the recording after that long; Ctrl-C ends it at any time.
- `FPS` is the most pictures a second, 1 to 60 (30); `QUALITY` 1 to 100
  (70).
- `KIND` is the kind of file: MP4, Matroska or WebM. Without it the name's
  ending says (`.mp4`, `.mkv`, `.webm`), and MP4 for any other. `CODEC` is
  the picture's codec: H.264 unless a WebM's, which is AV1.
- The sound the machine plays is recorded unless `NOSOUND`: as played,
  with the output's volume and equalizer in it as the listener hears it,
  or with `FLAT` as it is mixed, before them. `MIC` adds the microphone,
  at `MICLEVEL` percent of its level (100; up to 400).
- `POINTER` lays the pointer into the film.
- At the end the Recorder says what it wrote: the film's length, its
  pictures, its bytes, the sound, what kept the sound in step and how much
  of it is silent because it came late, the encoder and how busy the
  cores were. `QUIET` says nothing.

```
1.System:> SYS:Programs/Recorder TO Work:drag.mp4 SECONDS 20
1.System:> SYS:Programs/Recorder TO Work: WINDOW Clock MIC
1.System:> SYS:Programs/Recorder TO RAM:part.webm PICK BOX FPS 60
```

The film's sound is AAC in an MP4, Opus in a WebM and AAC in a Matroska.

## The window

- **Record**: the whole display, a window, or a part of the display.
- **Kind** and **Codec**: the kind of file and the picture's codec. The
  codecs listed are those the machine encodes, the chip's first, marked
  "by the chip"; the others are encoded by the processor. A WebM holds
  AV1 alone: picking one picks the other.
- **Quality** and **Pictures a second**: how good the pictures are, and
  how many a second at most.
- **The pointer**: whether it is laid into the film.
- **What the machine plays** and **The microphone**, with its **Level**:
  the sound recorded. These can be switched while it records. Beside
  the first, what the machine plays is taken **as played** - with the
  output's volume and equalizer, as the listener hears it - or **flat**,
  as it is mixed, before them; that holds for a whole recording.
- **Save into**: the drawer films go into - Work: until another is
  picked, or RAM: where there is no Work:.
- **Hot key**: the keys that start and stop a recording from anywhere,
  `ctrl alt r` until others are typed. Keys that are no hot key are said
  so, and the ones before stay.

**Record** - or the hot key - starts a recording, and **Stop** - or the
hot key again - ends it. For a window, the screen is shown without the
Recorder's window and the window clicked is recorded; for a part, the box
dragged out over the screen. Esc, or the menu button, gives up. While it
records the window says how long the film is, how large, and how many
pictures the last second had; at the end, the film's name, its length and
its size. Each film is named by the word "Recording", the date and the
time it started - `Recording 2026-12-12 14.03.25.mp4` - in the drawer
chosen.

The window stays where it is while the display is recorded, and is in the
film. Project/Hide puts it away, and the hot key still works; Exchange
shows it again, as does starting the Recorder a second time.

What the window was left with - its place, what to record, the kind,
codec, quality and pictures a second, the pointer, the sound as played
or flat, the microphone, the drawer
and the hot key - is written to `ENV:Recorder.prefs` and
`ENVARC:Recorder.prefs` when a recording starts and when the window
closes, and is there the next time.

## What is recorded

**The pictures** are what the display shows, read as often as the
pictures a second allow: a picture is written only when something changed
since the last, so a still display costs nearly nothing, and each picture
keeps the time it was read. The display recorded is the one the front
screen is on, as the monitor shows it; when its mode changes the
recording ends.

**A window** is read from its own picture: the whole window, even where
others lie over it or it is partly off the display. A window moved is
followed; a window sized is recorded at its new size within the film's,
which keeps the size the window had at the start; a window closed ends
the recording. Where the display's windows are not composed - each drawn
straight into the screen's picture, on a display whose device has
`COMPOSE=NO` in `display.prefs` - a window is read from the display where
it lies, and what covers it is in the film.

**The sound** is what the machine's output plays - every program's, after
the volume and the equalizer, or flat, before them - and the microphone,
mixed, as 48 kHz stereo. It is kept in step with the pictures by the
same clock: each source's sound is placed by when it was heard, and a
source that runs a little fast or slow against the clock has a frame
dropped or repeated now and then, at most one in a thousand; one that
stalled is put back in place in one step once two seconds have said so.
A source that has not handed its sound over by the time it is due - a
fifth of a second behind the clock - is silence there. A microphone
pulled out while it records leaves silence, and the film goes on. Where
the machine has no sound at all the film has none.

The film is written as it records: what was recorded is in it when the
recording ends, however it ends.
