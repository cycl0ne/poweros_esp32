/* SPDX-License-Identifier: MIT */
/*
 * cstdio: stdio.h's streams as a C program sees them - files written,
 * read back, moved about in, renamed and deleted, and the standard
 * streams written to. (The printf family is cprintf's.) Its files are
 * T:cstdio.tmp and T:cstdio2.tmp, gone again when it ends. One line for
 * each check that fails, a summary, and the number of failed checks as
 * the return code.
 *
 *     cstdio                     checks everything but stdin, and reads
 *                                nothing: it runs from a script
 *     cstdio lines <line> ...    stdin's next lines are these
 *     cstdio whole <line> ...    and stdin ends after them
 *
 * The last two are for what a program started with arguments finds on
 * stdin: its input, and not the line of arguments, which dos hands a
 * command through that same stream's buffer and the SDK's start takes
 * out again.
 *
 *     Echo "first line" >T:cstdio.in
 *     Echo "second" >>T:cstdio.in
 *     cstdio <T:cstdio.in whole "first line" second
 */
#include <errno.h>
#include <stdio.h>
#include <string.h>

#include "../ccheck/check.h"

static const char *const name = "T:cstdio.tmp";
static const char *const other_name = "T:cstdio2.tmp";

/* A file made anew with `text` in it. */
static int file_with(const char *text)
{
    FILE *file = fopen(name, "w");
    int written;

    if (file == NULL) return 0;
    written = fputs(text, file) >= 0;
    return (fclose(file) == 0) && written;
}

/* What the file holds, as a string; at most `size` - 1 bytes of it. */
static const char *contents(char *buffer, size_t size)
{
    FILE *file = fopen(name, "r");
    size_t length = 0;

    if (file != NULL) {
        length = fread(buffer, 1, size - 1, file);
        fclose(file);
    }
    buffer[length] = 0;
    return buffer;
}

static void writing_and_reading(void)
{
    char buffer[128];
    FILE *file;

    file = fopen(name, "w");
    CHECK(file != NULL);
    if (file == NULL) return;
    CHECK(ftell(file) == 0);
    CHECK(fputs("first line\n", file) >= 0);
    CHECK(fputc('s', file) == 's');
    CHECK(putc('e', file) == 'e');
    CHECK(fwrite("cond line\n", 1, 10, file) == 10);
    CHECK(fwrite("abcdef", 2, 3, file) == 3);
    CHECK(fwrite("never", 1, 0, file) == 0);
    CHECK(fwrite("never", 0, 5, file) == 0);
    CHECK(ftell(file) == 29);
    CHECK(!ferror(file));
    CHECK(fflush(file) == 0);
    CHECK(fclose(file) == 0);

    file = fopen(name, "r");
    CHECK(file != NULL);
    if (file == NULL) return;
    CHECK(fgetc(file) == 'f');
    CHECK(getc(file) == 'i');
    CHECK(ftell(file) == 2);
    /* A byte pushed back is the next one read. */
    CHECK(ungetc('I', file) == 'I');
    CHECK(fgetc(file) == 'I');
    CHECK(ungetc(EOF, file) == EOF);
    CHECK(fgets(buffer, sizeof buffer, file) == buffer);
    CHECK_TEXT(buffer, "rst line\n");
    /* A buffer shorter than the line gets what fits, and the rest is
     * read next. */
    CHECK(fgets(buffer, 5, file) == buffer);
    CHECK_TEXT(buffer, "seco");
    CHECK(fgets(buffer, sizeof buffer, file) == buffer);
    CHECK_TEXT(buffer, "nd line\n");
    /* Whole items alone are counted. */
    memset(buffer, 0, sizeof buffer);
    CHECK(fread(buffer, 4, 2, file) == 1);
    CHECK(memcmp(buffer, "abcd", 4) == 0);
    CHECK(feof(file));
    CHECK(!ferror(file));
    CHECK(fgetc(file) == EOF);
    CHECK(fgets(buffer, sizeof buffer, file) == NULL);
    clearerr(file);
    CHECK(!feof(file));
    CHECK(fclose(file) == 0);

    /* A last line without a newline is a line all the same. */
    CHECK(file_with("one\ntwo"));
    file = fopen(name, "r");
    CHECK(file != NULL);
    if (file == NULL) return;
    CHECK(fgets(buffer, sizeof buffer, file) == buffer);
    CHECK_TEXT(buffer, "one\n");
    CHECK(fgets(buffer, sizeof buffer, file) == buffer);
    CHECK_TEXT(buffer, "two");
    CHECK(fgets(buffer, sizeof buffer, file) == NULL);
    CHECK(feof(file));
    fclose(file);
}

static void moving(void)
{
    char buffer[32];
    FILE *file;

    CHECK(file_with("0123456789abcdefghij"));
    file = fopen(name, "rb");
    CHECK(file != NULL);
    if (file == NULL) return;
    CHECK(fseek(file, 10, SEEK_SET) == 0);
    CHECK(ftell(file) == 10);
    CHECK(fgetc(file) == 'a');
    CHECK(fseek(file, 3, SEEK_CUR) == 0);
    CHECK(fgetc(file) == 'e');
    CHECK(fseek(file, -5, SEEK_CUR) == 0);
    CHECK(fgetc(file) == 'a');
    CHECK(fseek(file, -1, SEEK_END) == 0);
    CHECK(ftell(file) == 19);
    CHECK(fgetc(file) == 'j');
    CHECK(fgetc(file) == EOF);
    CHECK(feof(file));
    /* A seek clears the end mark, and drops a byte pushed back. */
    CHECK(fseek(file, 0, SEEK_END) == 0);
    CHECK(!feof(file));
    CHECK(ftell(file) == 20);
    CHECK(fseek(file, 5, SEEK_SET) == 0);
    CHECK(ungetc('X', file) == 'X');
    CHECK(fseek(file, 5, SEEK_SET) == 0);
    CHECK(fgetc(file) == '5');
    rewind(file);
    CHECK(ftell(file) == 0);
    CHECK(fread(buffer, 1, 4, file) == 4);
    CHECK(memcmp(buffer, "0123", 4) == 0);
    /* Before the start there is nothing to go to, nor past the end. */
    CHECK(fseek(file, -1, SEEK_SET) != 0);
    errno = 0;
    CHECK(fseek(file, 21, SEEK_SET) != 0 && errno == EINVAL);
    CHECK(fseek(file, 20, SEEK_SET) == 0);
    CHECK(fclose(file) == 0);
}

static void modes(void)
{
    char buffer[64];
    FILE *file;

    /* "a" writes at the end, wherever the file is. */
    CHECK(file_with("begin"));
    file = fopen(name, "a");
    CHECK(file != NULL);
    if (file != NULL) {
        CHECK(fputs(" end", file) >= 0);
        CHECK(fclose(file) == 0);
    }
    CHECK_TEXT(contents(buffer, sizeof buffer), "begin end");

    /* "r+" reads and writes what is there, a seek between the two. */
    file = fopen(name, "r+");
    CHECK(file != NULL);
    if (file != NULL) {
        CHECK(fgetc(file) == 'b');
        CHECK(fseek(file, 0, SEEK_SET) == 0);
        CHECK(fputs("BEG", file) >= 0);
        CHECK(fseek(file, 0, SEEK_CUR) == 0);
        CHECK(fgetc(file) == 'i');
        CHECK(fclose(file) == 0);
    }
    CHECK_TEXT(contents(buffer, sizeof buffer), "BEGin end");

    /* "w+" empties the file and reads back what was written. */
    file = fopen(name, "w+");
    CHECK(file != NULL);
    if (file != NULL) {
        CHECK(fgetc(file) == EOF);
        clearerr(file);
        CHECK(fputs("anew", file) >= 0);
        rewind(file);
        CHECK(fgets(buffer, sizeof buffer, file) == buffer);
        CHECK_TEXT(buffer, "anew");
        CHECK(fclose(file) == 0);
    }

    /* "a+" reads from the start and writes at the end. */
    file = fopen(name, "a+");
    CHECK(file != NULL);
    if (file != NULL) {
        CHECK(fputs("+more", file) >= 0);
        rewind(file);
        CHECK(fgets(buffer, sizeof buffer, file) == buffer);
        CHECK_TEXT(buffer, "anew+more");
        CHECK(fclose(file) == 0);
    }

    /* "w" on a file that is there empties it. */
    CHECK(file_with(""));
    CHECK_TEXT(contents(buffer, sizeof buffer), "");

    /* What is not there cannot be read, and errno says so. */
    errno = 0;
    CHECK(fopen("T:cstdio.no-such-file", "r") == NULL);
    CHECK(errno == ENOENT);
    errno = 0;
    CHECK(fopen("NoSuchVolume12345:file", "r") == NULL);
    CHECK(errno != 0);
    errno = 0;
    CHECK(fopen(name, "x") == NULL && errno == EINVAL);
    errno = 0;
    CHECK(fopen(name, "") == NULL && errno == EINVAL);

    /* A file being written can be read meanwhile (libc.library 1.5):
     * what was written out is there. */
    file = fopen(name, "w");
    CHECK(file != NULL);
    if (file != NULL) {
        FILE *reader;

        CHECK(fputs("written", file) >= 0 && fflush(file) == 0);
        reader = fopen(name, "r");
        CHECK(reader != NULL);
        if (reader != NULL) {
            CHECK(fgets(buffer, sizeof buffer, reader) == buffer);
            CHECK_TEXT(buffer, "written");
            CHECK(fclose(reader) == 0);
        }
        CHECK(fclose(file) == 0);
    }
}

static void buffers(void)
{
    static char own[BUFSIZ];
    char buffer[64];
    char big[3000];
    FILE *file;
    size_t i;
    int same = 1;

    /* A buffer of the program's own, and none at all. */
    file = fopen(name, "w");
    CHECK(file != NULL);
    if (file != NULL) {
        CHECK(setvbuf(file, own, _IOFBF, sizeof own) == 0);
        CHECK(fputs("through my buffer", file) >= 0);
        CHECK(fclose(file) == 0);
    }
    CHECK_TEXT(contents(buffer, sizeof buffer), "through my buffer");
    file = fopen(name, "w");
    CHECK(file != NULL);
    if (file != NULL) {
        CHECK(setvbuf(file, NULL, _IONBF, 0) == 0);
        CHECK(fputs("through none", file) >= 0);
        CHECK(fclose(file) == 0);
    }
    CHECK_TEXT(contents(buffer, sizeof buffer), "through none");
    file = fopen(name, "w");
    CHECK(file != NULL);
    if (file != NULL) {
        CHECK(setvbuf(file, NULL, _IOLBF, 256) == 0);
        CHECK(setvbuf(file, NULL, 99, 0) != 0);
        CHECK(fclose(file) == 0);
    }

    /* More than one buffer's worth, written in pieces and read in
     * others. */
    for (i = 0; i < sizeof big; i++) big[i] = (char)('a' + i % 26);
    file = fopen(name, "wb");
    CHECK(file != NULL);
    if (file != NULL) {
        for (i = 0; i < 10; i++) same &= fwrite(big, 1, sizeof big, file) == sizeof big;
        CHECK(same);
        CHECK(ftell(file) == 30000);
        CHECK(fclose(file) == 0);
    }
    file = fopen(name, "rb");
    CHECK(file != NULL);
    if (file != NULL) {
        long total = 0;
        size_t got;

        same = 1;
        while ((got = fread(big, 1, 777, file)) > 0) {
            for (i = 0; i < got; i++) same &= big[i] == (char)('a' + (total + (long)i) % 3000 % 26);
            total += (long)got;
        }
        CHECK(same);
        CHECK(total == 30000);
        CHECK(feof(file) && !ferror(file));
        CHECK(fclose(file) == 0);
    }
}

static void names(void)
{
    char buffer[32];
    FILE *file;

    remove(other_name);
    CHECK(file_with("to be renamed"));
    CHECK(rename(name, other_name) == 0);
    errno = 0;
    CHECK(fopen(name, "r") == NULL && errno == ENOENT);
    file = fopen(other_name, "r");
    CHECK(file != NULL);
    if (file != NULL) {
        CHECK(fgets(buffer, sizeof buffer, file) == buffer);
        CHECK_TEXT(buffer, "to be renamed");
        fclose(file);
    }
    errno = 0;
    CHECK(rename(name, other_name) != 0 && errno == ENOENT);
    CHECK(remove(other_name) == 0);
    errno = 0;
    CHECK(remove(other_name) != 0 && errno == ENOENT);
    CHECK(fopen(other_name, "r") == NULL);
}

static void standard_streams(void)
{
    CHECK(stdin != NULL && stdout != NULL && stderr != NULL);
    CHECK(stdin != stdout && stdout != stderr);
    CHECK(puts("cstdio: a line by puts") >= 0);
    CHECK(fputs("cstdio: a line by fputs, ", stdout) >= 0);
    CHECK(putchar('p') == 'p');
    CHECK(putc('u', stdout) == 'u');
    CHECK(fputc('t', stdout) == 't');
    CHECK(fwrite("char\n", 1, 5, stdout) == 5);
    CHECK(fflush(stdout) == 0);
    CHECK(fputs("cstdio: a line on stderr\n", stderr) >= 0);
    /* perror: the text, a colon, and what errno means. */
    errno = ENOENT;
    perror("cstdio: perror says");
    errno = 0;
    CHECK(!ferror(stdout) && !ferror(stderr));
    CHECK(fflush(NULL) == 0);
}

/* stdin's next lines are `lines`: the first read as a line, the others a
 * byte at a time; with `to_end`, nothing comes after them. */
static void standard_input(int count, char **lines, int to_end)
{
    char buffer[256];
    size_t length;
    int i, c;

    if (count > 0) {
        CHECK(fgets(buffer, sizeof buffer, stdin) == buffer);
        length = strlen(buffer);
        if (length > 0 && buffer[length - 1] == '\n') buffer[length - 1] = 0;
        CHECK_TEXT(buffer, lines[0]);
    }
    for (i = 1; i < count; i++) {
        length = 0;
        while ((c = getchar()) != EOF && c != '\n') {
            if (length < sizeof buffer - 1) buffer[length++] = (char)c;
        }
        buffer[length] = 0;
        CHECK_TEXT(buffer, lines[i]);
    }
    if (to_end) {
        CHECK(getc(stdin) == EOF);
        CHECK(feof(stdin) && !ferror(stdin));
        CHECK(fgets(buffer, sizeof buffer, stdin) == NULL);
    }
}

int main(int argc, char **argv)
{
    if (argc >= 2 && (strcmp(argv[1], "lines") == 0 || strcmp(argv[1], "whole") == 0)) {
        standard_input(argc - 2, argv + 2, strcmp(argv[1], "whole") == 0);
        return check_summary("cstdio");
    }

    remove(name);
    writing_and_reading();
    moving();
    modes();
    buffers();
    names();
    standard_streams();
    remove(name);
    return check_summary("cstdio");
}
