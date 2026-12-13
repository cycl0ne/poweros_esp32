/* SPDX-License-Identifier: MIT */
/*
 * cextra: what libc.library 1.1 added to string.h, strings.h, stdio.h
 * and stdlib.h, as a C program calls it - BSD's and POSIX's strings,
 * freopen, the temporary files, setbuf, fgetpos, fopen's "x", a stream
 * moved past its end, the program's variables, system, and memory at an
 * address of the caller's choosing. Its files are T:cextra.tmp and
 * T:cextra2.tmp, gone again when it ends. One line for each check that
 * fails, a summary, and the number of failed checks as the return code.
 *
 *     cextra          checks everything
 *     cextra quick    leaves by quick_exit(7), its one handler saying so
 */
#include <errno.h>
#include <limits.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>

#include "../ccheck/check.h"

static const char *const name = "T:cextra.tmp";
static const char *const other_name = "T:cextra2.tmp";

/* What a file holds, as a string; at most `size` - 1 bytes of it. */
static const char *contents(const char *file_name, char *buffer, size_t size)
{
    FILE *file = fopen(file_name, "r");
    size_t length = 0;

    if (file != NULL) {
        length = fread(buffer, 1, size - 1, file);
        fclose(file);
    }
    buffer[length] = 0;
    return buffer;
}

static void strings(void)
{
    char buffer[32];
    char *copy, *place, *field;
    static const char hay[] = "one\0two\0three";

    CHECK(strcasecmp("Hello", "hELLO") == 0);
    CHECK(strcasecmp("abc", "ABD") < 0);
    CHECK(strcasecmp("abd", "ABC") > 0);
    CHECK(strcasecmp("ab", "ABC") < 0);
    CHECK(strncasecmp("HelloX", "helloY", 5) == 0);
    CHECK(strncasecmp("HelloX", "helloY", 6) < 0);
    CHECK(strncasecmp("a", "B", 0) == 0);

    copy = strndup("hello world", 5);
    CHECK(copy != NULL);
    CHECK_TEXT(copy, "hello");
    free(copy);
    copy = strndup("hi", 10);
    CHECK_TEXT(copy, "hi");
    free(copy);

    CHECK(stpcpy(buffer, "abc") == buffer + 3);
    CHECK_TEXT(buffer, "abc");
    memset(buffer, '#', sizeof buffer);
    CHECK(stpncpy(buffer, "ab", 5) == buffer + 2);
    CHECK(memcmp(buffer, "ab\0\0\0#", 6) == 0);
    CHECK(stpncpy(buffer, "abcdef", 3) == buffer + 3);

    memset(buffer, '#', sizeof buffer);
    CHECK(memccpy(buffer, "key=value", '=', 9) == buffer + 4);
    CHECK(memcmp(buffer, "key=#", 5) == 0);
    CHECK(memccpy(buffer, "key", '=', 3) == NULL);
    CHECK(memmem(hay, sizeof hay, "two", 3) == hay + 4);
    CHECK(memmem(hay, sizeof hay, "\0three", 6) == hay + 7);
    CHECK(memmem(hay, sizeof hay, "four", 4) == NULL);
    CHECK(memmem(hay, sizeof hay, "", 0) == hay);
    CHECK(strcasestr("The Quick Fox", "quick") != NULL);
    CHECK_TEXT(strcasestr("The Quick Fox", "QUICK"), "Quick Fox");
    CHECK(strcasestr("The Quick Fox", "slow") == NULL);

    strcpy(buffer, "a,b;;c");
    place = buffer;
    field = strsep(&place, ",;");
    CHECK_TEXT(field, "a");
    field = strsep(&place, ",;");
    CHECK_TEXT(field, "b");
    field = strsep(&place, ",;");
    CHECK_TEXT(field, "");
    field = strsep(&place, ",;");
    CHECK_TEXT(field, "c");
    CHECK(place == NULL);
    CHECK(strsep(&place, ",;") == NULL);

    CHECK(strlcpy(buffer, "hello", sizeof buffer) == 5);
    CHECK_TEXT(buffer, "hello");
    CHECK(strlcpy(buffer, "hello", 3) == 5);
    CHECK_TEXT(buffer, "he");
    CHECK(strlcat(buffer, "llo", sizeof buffer) == 5);
    CHECK_TEXT(buffer, "hello");
    CHECK(strlcat(buffer, " world", 8) == 11);
    CHECK_TEXT(buffer, "hello w");

    CHECK(strerror_r(ENOENT, buffer, sizeof buffer) == 0);
    CHECK_TEXT(buffer, strerror(ENOENT));
    CHECK(strerror_r(ENOENT, buffer, 4) == ERANGE);
    CHECK(strlen(buffer) == 3);
    CHECK(strerror_r(99999, buffer, sizeof buffer) == EINVAL);

    memset(buffer, '#', 8);
    bzero(buffer + 1, 3);
    CHECK(memcmp(buffer, "#\0\0\0#", 5) == 0);
    bcopy("abcdef", buffer, 6);
    bcopy(buffer, buffer + 2, 4);
    CHECK(memcmp(buffer, "ababcd", 6) == 0);
    CHECK(bcmp("abc", "abc", 3) == 0);
    CHECK(bcmp("abc", "abd", 3) != 0);
    CHECK(ffs(0) == 0);
    CHECK(ffs(1) == 1);
    CHECK(ffs(0x50) == 5);
    CHECK(ffs(INT_MIN) == 32);
    CHECK(index("hello", 'l') == strchr("hello", 'l'));
    CHECK_TEXT(rindex("hello", 'l'), "lo");
}

static void streams(void)
{
    char buffer[64];
    static char own_buffer[BUFSIZ];
    FILE *file, *again;
    fpos_t start, middle;
    char first_name[L_tmpnam], second_name[L_tmpnam];

    /* "x": only a file that is not there. */
    remove(name);
    file = fopen(name, "wx");
    CHECK(file != NULL);
    if (file == NULL) return;
    CHECK(fputs("first", file) >= 0);
    CHECK(fclose(file) == 0);
    errno = 0;
    CHECK(fopen(name, "wx") == NULL);
    CHECK(errno == EEXIST);
    CHECK(fopen(name, "rx") == NULL);
    CHECK(errno == EINVAL);
    errno = 0;
    CHECK_TEXT(contents(name, buffer, sizeof buffer), "first");

    /* A place past the end: the gap is zeros. */
    file = fopen(name, "r+");
    CHECK(file != NULL);
    if (file == NULL) return;
    CHECK(fseek(file, 8, SEEK_SET) == 0);
    CHECK(ftell(file) == 8);
    CHECK(fputc('!', file) == '!');
    CHECK(fseeko(file, 0, SEEK_END) == 0);
    CHECK(ftello(file) == 9);
    CHECK(fclose(file) == 0);
    file = fopen(name, "r");
    if (file == NULL) return;
    CHECK(fread(buffer, 1, sizeof buffer, file) == 9);
    CHECK(memcmp(buffer, "first\0\0\0!", 9) == 0);
    /* One that may only be read stays within its file. */
    errno = 0;
    CHECK(fseek(file, 20, SEEK_SET) == -1);
    CHECK(errno == EINVAL);
    errno = 0;

    /* fgetpos and fsetpos. */
    rewind(file);
    CHECK(fgetpos(file, &start) == 0);
    CHECK(fgetc(file) == 'f');
    CHECK(getc_unlocked(file) == 'i');
    CHECK(fgetpos(file, &middle) == 0);
    CHECK(fgetc(file) == 'r');
    CHECK(fsetpos(file, &start) == 0);
    CHECK(fgetc(file) == 'f');
    CHECK(fsetpos(file, &middle) == 0);
    CHECK(fgetc(file) == 'r');

    /* freopen: the same FILE on another file, and on its own by another
     * mode. */
    again = freopen(other_name, "w", file);
    CHECK(again == file);
    if (again == NULL) return;
    setbuf(file, own_buffer);
    flockfile(file);
    CHECK(ftrylockfile(file) == 0);
    CHECK(fputs("second file", file) >= 0);
    CHECK(putc_unlocked('.', file) == '.');
    funlockfile(file);
    funlockfile(file);
    CHECK(memcmp(own_buffer, "second file.", 12) == 0);
    CHECK(freopen(NULL, "r", file) == file);
    CHECK(fgets(buffer, sizeof buffer, file) == buffer);
    CHECK_TEXT(buffer, "second file.");
    CHECK(freopen(NULL, "a", file) == file);
    setbuf(file, NULL);
    CHECK(fputs(" More.", file) >= 0);
    CHECK_TEXT(contents(other_name, buffer, sizeof buffer), "second file. More.");
    /* A file that is not there closes the stream. */
    errno = 0;
    CHECK(freopen("T:cextra.no-such-file", "r", file) == NULL);
    CHECK(errno == ENOENT);
    errno = 0;
    CHECK(remove(name) == 0);
    CHECK(remove(other_name) == 0);

    /* stderr made a file: what the program says there is in it. ("a",
     * since a file opened by "w" is the stream's alone until it closes.) */
    CHECK(freopen(name, "a", stderr) == stderr);
    fputs("to the file", stderr);
    fprintf(stderr, ", %d", 42);
    CHECK_TEXT(contents(name, buffer, sizeof buffer), "to the file, 42");
    CHECK(fclose(stderr) == 0);
    CHECK(remove(name) == 0);

    /* Temporary names and files. */
    CHECK(tmpnam(first_name) == first_name);
    CHECK(tmpnam(second_name) == second_name);
    CHECK(strncmp(first_name, "T:", 2) == 0);
    CHECK(strlen(first_name) < L_tmpnam);
    CHECK(strcmp(first_name, second_name) != 0);
    CHECK(fopen(first_name, "r") == NULL);
    CHECK(tmpnam(NULL) != NULL);
    errno = 0;
    file = tmpfile();
    CHECK(file != NULL);
    if (file == NULL) return;
    CHECK(fputs("for a while", file) >= 0);
    rewind(file);
    CHECK(fgets(buffer, sizeof buffer, file) == buffer);
    CHECK_TEXT(buffer, "for a while");
    CHECK(fclose(file) == 0);
    /* One left open goes when the program ends. */
    file = tmpfile();
    CHECK(file != NULL);
    if (file != NULL) fputs("left open", file);
}

static void environment(void)
{
    char buffer[64];
    static char put[] = "cextra_put=by putenv";
    static char put_away[] = "cextra_put";

    CHECK(getenv("cextra_var") == NULL);
    CHECK(setenv("cextra_var", "first", 1) == 0);
    CHECK_TEXT(getenv("cextra_var"), "first");
    CHECK(setenv("cextra_var", "second", 0) == 0);
    CHECK_TEXT(getenv("cextra_var"), "first");
    CHECK(setenv("CEXTRA_VAR", "second", 1) == 0);
    CHECK_TEXT(getenv("cextra_var"), "second");
    CHECK(putenv(put) == 0);
    CHECK_TEXT(getenv("cextra_put"), "by putenv");
    errno = 0;
    CHECK(setenv("", "x", 1) == -1);
    CHECK(errno == EINVAL);
    CHECK(setenv("a=b", "x", 1) == -1);
    CHECK(unsetenv("a=b") == -1);
    errno = 0;

    /* system: a shell is there, a command's return code is the answer,
     * and the command is handed the program's variables (in braces: the
     * shell ends a bare name at the underscore). */
    CHECK(system(NULL) != 0);
    remove(name);
    CHECK(system("Echo \"from a command\" >T:cextra.tmp") == 0);
    CHECK_TEXT(contents(name, buffer, sizeof buffer), "from a command\n");
    CHECK(system("Echo ${cextra_var} and ${cextra_put} >T:cextra.tmp") == 0);
    CHECK_TEXT(contents(name, buffer, sizeof buffer), "second and by putenv\n");
    CHECK(system("cextra-no-such-command >NIL:") != 0);
    CHECK(remove(name) == 0);

    CHECK(unsetenv("cextra_var") == 0);
    CHECK(getenv("cextra_var") == NULL);
    CHECK(unsetenv("cextra_var") == 0);
    CHECK(putenv(put_away) == 0);
    CHECK(getenv("cextra_put") == NULL);
    /* Left set: the library takes it away again when the program ends,
     * and `Echo $cextra_left` in the shell says so. */
    CHECK(setenv("cextra_left", "still here", 1) == 0);
}

static void memory(void)
{
    void *blocks[8];
    void *block = NULL;
    size_t alignment = 16;
    int i, good = 1;

    for (i = 0; i < 8; i++, alignment *= 2) {
        blocks[i] = aligned_alloc(alignment, 100 + (size_t)i);
        if (blocks[i] == NULL || (uintptr_t)blocks[i] % alignment != 0) good = 0;
        if (blocks[i] != NULL) memset(blocks[i], 0x40 + i, 100 + (size_t)i);
    }
    CHECK(good);
    for (i = 0; i < 8; i++) {
        unsigned char *bytes = blocks[i];

        if (bytes == NULL || bytes[0] != 0x40 + i || bytes[99 + i] != 0x40 + i) good = 0;
    }
    CHECK(good);
    block = realloc(blocks[5], 2000);
    CHECK(block != NULL && ((unsigned char *)block)[99] == 0x45);
    blocks[5] = block;
    for (i = 0; i < 8; i++) free(blocks[i]);

    errno = 0;
    CHECK(aligned_alloc(24, 100) == NULL);
    CHECK(errno == EINVAL);
    errno = 0;
    block = &i;
    CHECK(posix_memalign(&block, 3, 100) == EINVAL);
    CHECK(block == (void *)&i);
    CHECK(posix_memalign(&block, 4096, 100) == 0);
    CHECK(block != NULL && (uintptr_t)block % 4096 == 0);
    free(block);
    CHECK(errno == 0);
}

static void quick_handler(void)
{
    fputs("cextra: the handler of at_quick_exit\n", stdout);
}

static void exit_handler(void)
{
    fputs("cextra: atexit's handler, which quick_exit does not call\n", stdout);
}

int main(int argc, char **argv)
{
    if (argc > 1 && strcmp(argv[1], "quick") == 0) {
        atexit(exit_handler);
        if (at_quick_exit(quick_handler) != 0) return 1;
        fputs("cextra: leaving by quick_exit(7)\n", stdout);
        quick_exit(7);
    }
    strings();
    streams();
    environment();
    memory();
    CHECK(at_quick_exit(quick_handler) == 0);
    CHECK(errno == 0);
    return check_summary("cextra");
}
