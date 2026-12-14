# MultiView

MultiView shows a file in a window: a picture, an animation, a film, a
sound, a text, a Markdown document like this one, a model - whatever
kind of file the system knows.

## Starting it

Double-click a file whose icon opens MultiView, double-click MultiView's
own icon for an empty window, or type in a shell:

```
MultiView [FILE] [CLIP/K/N] [SCALE/S] [PUBSCREEN/K]
```

- `FILE` is the file to show, or an address on the web. A place on the
  page after a `#` - `Work:Pages/book.html#chapter2` - is scrolled to
  once the page is laid out. Without a `FILE` the
  window is empty but for the address line and the Open button, and the
  cursor waits in the line.
- `CLIP` shows the contents of that clipboard unit instead of a file.
- `SCALE` shows a picture at the size of the window rather than its own.
- `PUBSCREEN` opens the window on that public screen rather than the
  default one.

## Using it

- The line at the top says where what is shown came from: a page's
  address on the web, or a file's whole name. Type another there -
  `https://example.com/`, `Work:Pages/index.html`, `#notes` for a place
  on the page shown - and press Return to go to it, as a link would;
  Backspace comes back. An address with no `https://` before it, like
  `example.com/news`, is on the web when no file has that name. Ctrl-L
  puts the cursor in the line, and Escape there puts back what it said.
- Open, beside the line, asks for a file with a file requester - in the
  drawer of the file shown - and shows it, as a link would.
- Whatever is gone to is shown in the same window, which stays where it
  is among the others and as large as it is.
- The scroll bars on the right and at the bottom move the view over what
  does not fit.
- A file dragged from the desktop and dropped on the window is shown in
  place of the one there.
- A picture too large to be held whole is kept smaller, and the window's
  title says so.
- A model in three dimensions turns as it is dragged, and the mouse
  wheel takes it nearer or further.
- Space pauses what is shown, or goes on with it, when it is something
  that can be: a model turns by itself until Space is pressed again.
- A film plays with its sound as soon as its window opens, keeps its
  shape in whatever size the window is given, and pauses on a click or
  on Space. `SYS:Programs/Movie` is the better place to watch one: it
  has a tape deck, a slider, the volume, the whole screen and the
  subtitles, and it hands the picture to the display itself where the
  machine has a video layer for it.
- A Markdown document is laid out as GitHub shows one - headings over
  rules, lists under their marks, tables, quotes, code on a ground of
  its own - in the fonts the Fonts page of Prefs gives documents.
- A web page (`.html`) is shown as a browser shows it, with its style
  sheets and its pictures, read from beside the file or fetched from the
  web; its title is the window's. Dragging over its text marks it. A
  link pressed is followed, Backspace goes back, and a link to a place
  on the page - `#faq`, or `/#faq` on the page at `/` - scrolls there;
  `#top` is the page's top, and a place the page does not have leaves
  it where it is, as a browser does. On the ESP32 boards a page is
  shown as text, its parts one under another.
- A film on a web page has a menu behind the three dots of its
  controls, as Chrome's. Picture in picture there plays it in a small
  window of its own, at the bottom right of the screen and in front of
  the others, in the film's shape - a fifth of the screen wide -, which
  can be moved and made larger or smaller and keeps that shape; the
  page says "Playing in picture-in-picture" where the film was. Exit
  picture-in-picture in the menu, or closing the small window - which
  pauses the film -, puts it back on the page. Download, there for a
  film fetched from the web or held in the page itself, saves it: a
  file requester asks where, the name the film had already in it, and
  the next download starts in the drawer the last went to. A small
  window shows how far a download has come, with Stop to end it - the
  part fetched is then deleted -; the page can be used meanwhile.
  Caption settings, in the list of a film's captions, opens Prefs on
  its Captions page, where the size, font, colours and edge of
  captions are set for the pages opened from then on.
- Something fetched from the web is what its server says it is, as a
  browser takes it: GitHub's page about a `README.md` is a web page.
  Where the server does not say - or says only that it is text - the
  end of the address decides, and then what it holds: a `README.md`
  from raw.githubusercontent.com is a Markdown document.

MultiView knows no formats itself. The datatypes classes in
SYS:classes/datatypes read the files, and the descriptors in
DEVS:DataTypes say which class reads which kind of file - so a new kind
of file needs a new class and a new descriptor, not a new MultiView.

## Ending it

The window's close gadget, or Ctrl-C in the shell it was started from.
