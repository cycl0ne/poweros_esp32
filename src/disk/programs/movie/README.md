# Movie

Movie plays films in a window: MP4, QuickTime's MOV and Matroska's MKV,
their pictures in H.264, H.265, VP8, VP9, AV1 or Motion JPEG and their
sound in AAC, AC-3, Opus or DTS - or, in an MKV, MP3, FLAC, Vorbis or
E-AC-3 too - with their subtitles. H.264 and H.265 are decoded by the
machine's video decoder where it has one - the VisionFive 2's, or an AMD
graphics device's, which takes VP9 and AV1 too - and by the processor
where it has none or the film is one the decoder refuses; VP8, and VP9
and AV1 elsewhere, by the processor, on every core; Motion JPEG by the
processor too, which is enough for small pictures. On the ESP32 boards
Motion JPEG alone: they have neither the room nor the speed for the
others.

Its menus and requesters are in the language chosen on Prefs' Region
page when there is a catalog for it - German is on the disk, in
`LOCALE:Catalogs/deutsch/programs/Movie.catalog` - and in English
otherwise.

## Starting it

Double-click a `.mp4`, `.m4v`, `.mov`, `.mkv` or `.webm` file, or type in a shell:

```
Movie FILE,VOLUME/K/N,FULL/S
```

- `FILE` is the film. Without one - Movie's icon double-clicked - a file
  requester asks for it first.
- `VOLUME` is in percent of as recorded: 100, as it is, unless given.
- `FULL` starts with the film over the whole screen.

A film that cannot be played says why in the shell: one whose pictures
nothing here decodes - MPEG-4 Part 2 - and one that is not a film. A film
whose sound nothing decodes plays without it: an MKV's DTS or Opus.

## The window

The picture, over a row of controls. The picture keeps its shape in
whatever size the window is given, black where it does not reach; the
window opens with the picture at its own size, or two thirds of the
screen when it is larger. The window's title is the file's name.

- **The tape deck**: back ten seconds, play and pause, on ten seconds,
  stop - back to the start.
- **The slider** is the place in the film. Dragged, the picture follows
  the knob: the film is held where it is taken hold of, and the place
  under the knob is shown - without sound, which a drag would only make
  noise of - a few times a second, as fast as the machine decodes a key
  frame; a mouse move in between moves the time beside the slider alone.
  Let go, the film goes there, and plays on from there if it was playing.
- **The time**: where the film is, and how long it lasts.
- **The volume**, in percent.

A click on the picture pauses the film, and a click on it paused plays
it on. A double-click on the picture shows the film over the whole
screen, without a pointer, playing or paused as it was: its two clicks
pause and go on again. F, Esc or a click goes back to the window.

| Key | Does |
|---|---|
| Space | pause, and go on |
| Left, Right | ten seconds back, and on |
| Up, Down | the volume, in steps of five |
| F | the whole screen |

The keys work over the whole screen too.

**Project > Open...** plays another film. **Frame rate**, ticked, shows
over the picture's top left how many pictures were shown in the last
second of playing, beside the film's own rate - "23.9 / 24.0 fps" - and
how many were left out for coming too late, when any were. Movie keeps
the tick in `ENV:Movie.prefs` and `ENVARC:Movie.prefs` (`FRAMERATE=YES`),
and starts with it as it was left. **Film
information...** says what the film is: its file, title and container,
its length, its pictures - codec, size and rate, whether the machine's
video decoder or the processor decodes them and by which codec module,
the colours of the one shown, and whether the display's video layer
shows them or the processor puts them into the window - its sound, and
how many sound and subtitle tracks it has. **About** says what Movie is; **Quit**, or the close
gadget, ends it.

## Sound and subtitles

**Sound** lists the film's sound tracks by name and language - "Kommentar
(deu)" - the one playing ticked; one nothing here decodes, DTS or Opus,
is there but cannot be picked. Another goes on from where the film is.
**Subtitles** lists its subtitles, and **Off**. A film starts with the
tracks it marks: in an MKV its default sound, and the subtitles marked
forced and default - or default; an MP4 starts with none shown.

Subtitles as text - SubRip's, SubStation Alpha's, an MP4's timed text -
are white with a black edge at the foot of the picture, sized with it,
in italics where the film says. Of SubStation Alpha only the dialogue is
shown: signs placed on the picture and drawings are left out. A
Blu-ray's subtitles (PGS) are pictures, laid where the disc places them.
After a move, a line that began more than five seconds before the place
landed on is not shown.

## How it keeps time

The sound sets the time: the picture shown is the one whose time has
come in what is heard. A picture that is late by more than a frame is
left out - a few in a row at most, so a film too much for the machine
still moves. A film without sound, or whose sound ends before its
pictures, keeps time by the clock.

Moving - the slider, the keys, the deck - goes to the key frame at or
before the time asked for, where a decoder can start: in most films
they are a second or two apart. That is as near as a drag can show
too, so the picture under the knob can stand a moment behind it.

## How the picture is shown

Where the screen's display has a video layer - the VisionFive 2's does -
the film is shown on it: the display reads each picture as the decoder
made it, scales it and turns it into colours itself, so the processor
does none of that. The layer lies under the screen and is seen through
the picture's place in the window, which is filled with a colour of its
own, a black with a touch of purple; a window, a menu or a requester in
front of the film hides it as it would hide anything. The film follows
the window when it is moved or sized, and while the window is put away
into the dock the layer shows nothing - the sound plays on - until the
window is back.

Elsewhere - or for a film the layer cannot take: one scaled more than
three times up or ten times down, Motion JPEG whose rows are not laid
out for it - the processor puts each picture into the window itself.

## Notes

- On the VisionFive 2 a 1080p film takes its video decoder about 7 ms a
  picture. On the layer that is all it costs; put into the window by the
  processor at another size it takes about as long again.
- The pictures are decoded three frames ahead of the one shown, on a
  process of their own. A key frame that takes the decoder longer than a
  frame's time - up to 40 ms for 4K AV1 on an AMD graphics device, where
  a 60-frame film has 16 ms a frame - is made up for by the frames around
  it, which take a few. It costs the decoder three frames more: about
  37 MiB for a 4K film.
- The film keeps time by its sound: audio.device's position, which an HD
  Audio output moves in steps of 10.67 ms. Between two steps the time is
  carried on by the machine's clock, so a 60-frame film's pictures come
  every 16.7 ms rather than by the steps.
- While a window is being dragged the film stays where it was, and
  follows once the window is let go.
- A film read from the network plays as one from a disk does, as fast as
  it can be read.
