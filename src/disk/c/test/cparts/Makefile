# SPDX-License-Identifier: MIT
#
# cparts by make: the same program the build makes of these sources, built
# the way a program that comes with a Makefile is - objects, an archive, a
# link line with -lm - with poweros-cc as the compiler (sdk/tools/cc;
# `zig build cc` in the SDK installs it):
#
#     make CC=poweros-rv64-cc AR=poweros-ar RANLIB=poweros-ranlib
#
# `cparts` is then the load file: copy it to the disk and run it. To keep
# the objects out of the sources, build elsewhere:
#
#     make -C <folder> -f <here>/Makefile VPATH=<here> CC=...

CC = cc
AR = ar
RANLIB = ranlib
CFLAGS = -O2 -Wall -Wextra
CPPFLAGS = -DBUILT_BY='"make"'
LIBS = -lm

cparts: main.o libparts.a
	$(CC) $(LDFLAGS) -o $@ main.o libparts.a $(LIBS)

libparts.a: words.o numbers.o
	$(AR) rc $@ words.o numbers.o
	$(RANLIB) $@

main.o: main.c parts.h ../ccheck/check.h
words.o: words.c parts.h
numbers.o: numbers.c parts.h

.c.o:
	$(CC) $(CFLAGS) $(CPPFLAGS) -c -o $@ $<

clean:
	rm -f cparts libparts.a main.o words.o numbers.o

.PHONY: clean
