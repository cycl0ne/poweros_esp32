/* SPDX-License-Identifier: MIT */
/*
 * cstring: string.h as a C program sees it - libc.library's calls through
 * the SDK's stubs, the three exec gives every program (memcpy, memmove,
 * memset) and the ones kept in the program (strtok, strcoll, strxfrm).
 * One line for each check that fails, a summary, and the number of
 * failed checks as the return code.
 */
#include <errno.h>
#include <stdlib.h>
#include <string.h>

#include "../ccheck/check.h"

static int sign(int n)
{
    return (n > 0) - (n < 0);
}

static void blocks(void)
{
    unsigned char from[64], to[64];
    char text[] = "0123456789";
    int i, equal = 1;

    for (i = 0; i < 64; i++) from[i] = (unsigned char)(i * 3 + 1);
    CHECK(memset(to, 0xAA, sizeof to) == to);
    for (i = 0; i < 64; i++) equal &= to[i] == 0xAA;
    CHECK(equal);
    CHECK(memcpy(to, from, sizeof from) == to);
    CHECK(memcmp(to, from, sizeof from) == 0);
    /* Three bytes, less than a word: the short way through memcpy. */
    memset(to, 0, sizeof to);
    memcpy(to + 1, from, 3);
    CHECK(to[0] == 0 && to[1] == from[0] && to[3] == from[2] && to[4] == 0);

    /* Blocks that overlap, moved up and moved down. */
    CHECK(memmove(text + 2, text, 8) == text + 2);
    CHECK_TEXT(text, "0101234567");
    memmove(text, text + 2, 8);
    CHECK_TEXT(text, "0123456767");

    CHECK(memcmp("abc", "abd", 3) < 0);
    CHECK(memcmp("abd", "abc", 3) > 0);
    CHECK(memcmp("abc", "abd", 2) == 0);
    CHECK(memcmp("a\0b", "a\0c", 3) < 0);
    /* Bytes compare as unsigned: 0xFF is above 0x01. */
    CHECK(memcmp("\xFF", "\x01", 1) > 0);
    CHECK(memcmp("x", "y", 0) == 0);

    CHECK(memchr(from, 4, sizeof from) == from + 1);
    CHECK(memchr(from, 1, sizeof from) == from);
    CHECK(memchr(from, 2, sizeof from) == NULL);
    CHECK(memchr(from, 4, 1) == NULL);
    /* The byte is what is looked for, not the int. */
    CHECK(memchr(from, 0x104, sizeof from) == from + 1);
    CHECK(memchr("abc", 0, 4) != NULL);
}

static void lengths_and_copies(void)
{
    char buffer[32];
    char *copy;

    CHECK(strlen("") == 0);
    CHECK(strlen("hello") == 5);
    CHECK(strlen("a\0b") == 1);
    CHECK(strnlen("hello", 3) == 3);
    CHECK(strnlen("hello", 5) == 5);
    CHECK(strnlen("hello", 50) == 5);
    CHECK(strnlen("hello", 0) == 0);

    memset(buffer, 'x', sizeof buffer);
    CHECK(strcpy(buffer, "copy") == buffer);
    CHECK(memcmp(buffer, "copy\0x", 6) == 0);
    CHECK(strcpy(buffer, "") == buffer && buffer[0] == 0);

    /* strncpy fills the rest with NULs, and writes none when the string
     * does not fit. */
    memset(buffer, 'x', sizeof buffer);
    CHECK(strncpy(buffer, "ab", 5) == buffer);
    CHECK(memcmp(buffer, "ab\0\0\0x", 6) == 0);
    memset(buffer, 'x', sizeof buffer);
    strncpy(buffer, "abcdef", 3);
    CHECK(memcmp(buffer, "abcx", 4) == 0);
    strncpy(buffer, "zz", 0);
    CHECK(buffer[0] == 'a');

    strcpy(buffer, "one");
    CHECK(strcat(buffer, " two") == buffer);
    CHECK_TEXT(buffer, "one two");
    strcat(buffer, "");
    CHECK_TEXT(buffer, "one two");
    CHECK(strncat(buffer, " three", 3) == buffer);
    CHECK_TEXT(buffer, "one two th");
    strncat(buffer, "!", 10);
    CHECK_TEXT(buffer, "one two th!");
    strncat(buffer, "never", 0);
    CHECK_TEXT(buffer, "one two th!");

    copy = strdup("a copy on the heap");
    CHECK(copy != NULL);
    CHECK_TEXT(copy, "a copy on the heap");
    if (copy != NULL) copy[0] = 'A';
    CHECK_TEXT(copy, "A copy on the heap");
    free(copy);
    copy = strdup("");
    CHECK(copy != NULL && copy[0] == 0);
    free(copy);
}

static void comparisons(void)
{
    char buffer[16];

    CHECK(strcmp("", "") == 0);
    CHECK(strcmp("abc", "abc") == 0);
    CHECK(sign(strcmp("abc", "abd")) == -1);
    CHECK(sign(strcmp("abd", "abc")) == 1);
    CHECK(sign(strcmp("ab", "abc")) == -1);
    CHECK(sign(strcmp("abc", "ab")) == 1);
    CHECK(sign(strcmp("\xE4", "a")) == 1);

    CHECK(strncmp("abcdef", "abcxyz", 3) == 0);
    CHECK(sign(strncmp("abcdef", "abcxyz", 4)) == -1);
    CHECK(strncmp("abc", "abc", 10) == 0);
    CHECK(strncmp("abc", "xyz", 0) == 0);
    CHECK(sign(strncmp("\xE4", "a", 1)) == 1);

    /* The "C" locale: the order of the bytes. */
    CHECK(strcoll("abc", "abc") == 0);
    CHECK(sign(strcoll("abc", "abd")) == -1);
    CHECK(sign(strcoll("B", "a")) == -1);

    memset(buffer, 'x', sizeof buffer);
    CHECK(strxfrm(buffer, "hello", sizeof buffer) == 5);
    CHECK_TEXT(buffer, "hello");
    CHECK(strxfrm(NULL, "hello", 0) == 5);
    memset(buffer, 'x', sizeof buffer);
    CHECK(strxfrm(buffer, "hello", 3) == 5);
    CHECK(buffer[3] == 'x');
}

static void searches(void)
{
    const char *text = "one, two; three";

    CHECK(strchr(text, 'o') == text);
    CHECK(strchr(text, 't') == text + 5);
    CHECK(strchr(text, 'z') == NULL);
    CHECK(strchr(text, 0) == text + 15);
    CHECK(strchr(text, 'o' + 256) == text);
    CHECK(strrchr(text, 'o') == text + 7);
    CHECK(strrchr(text, 'e') == text + 14);
    CHECK(strrchr(text, 'z') == NULL);
    CHECK(strrchr(text, 0) == text + 15);

    CHECK(strstr(text, "two") == text + 5);
    CHECK(strstr(text, "") == text);
    CHECK(strstr(text, "one, two; three") == text);
    CHECK(strstr(text, "three!") == NULL);
    CHECK(strstr(text, "thrice") == NULL);
    CHECK(strstr("aaab", "aab") != NULL);
    CHECK(strstr("", "a") == NULL);
    CHECK(strstr("", "") != NULL);

    CHECK(strspn(text, "eno") == 3);
    CHECK(strspn(text, "") == 0);
    CHECK(strspn(text, "xyz") == 0);
    CHECK(strspn("aaa", "a") == 3);
    CHECK(strcspn(text, ",;") == 3);
    CHECK(strcspn(text, "") == 15);
    CHECK(strcspn(text, "o") == 0);
    CHECK(strcspn(text, "xyz") == 15);
    CHECK(strpbrk(text, ";,") == text + 3);
    CHECK(strpbrk(text, "h;") == text + 8);
    CHECK(strpbrk(text, "xyz") == NULL);
    CHECK(strpbrk(text, "") == NULL);
}

static void tokens(void)
{
    char line[] = "  alpha beta,,gamma  ";
    char other[] = "a=1;b=2";
    char empty[] = " , ";
    char *state = NULL, *inner = NULL;
    char *pair;

    CHECK_TEXT(strtok(line, " ,"), "alpha");
    CHECK_TEXT(strtok(NULL, " ,"), "beta");
    CHECK_TEXT(strtok(NULL, " ,"), "gamma");
    CHECK(strtok(NULL, " ,") == NULL);
    CHECK(strtok(NULL, " ,") == NULL);
    CHECK(strtok(empty, " ,") == NULL);

    /* Two strings cut at once, each with a place of its own. */
    pair = strtok_r(other, ";", &state);
    CHECK_TEXT(pair, "a=1");
    CHECK_TEXT(strtok_r(pair, "=", &inner), "a");
    CHECK_TEXT(strtok_r(NULL, "=", &inner), "1");
    CHECK(strtok_r(NULL, "=", &inner) == NULL);
    pair = strtok_r(NULL, ";", &state);
    CHECK_TEXT(pair, "b=2");
    CHECK_TEXT(strtok_r(pair, "=", &inner), "b");
    CHECK_TEXT(strtok_r(NULL, "=", &inner), "2");
    CHECK(strtok_r(NULL, ";", &state) == NULL);
}

static void errors(void)
{
    const char *none = strerror(0);
    const char *missing = strerror(ENOENT);
    const char *memory = strerror(ENOMEM);
    const char *unknown = strerror(9999);

    CHECK(none != NULL && missing != NULL && memory != NULL && unknown != NULL);
    CHECK(missing != NULL && strlen(missing) > 0);
    CHECK(memory != NULL && strlen(memory) > 0);
    CHECK(unknown != NULL && strlen(unknown) > 0);
    CHECK(missing != NULL && memory != NULL && strcmp(missing, memory) != 0);
    /* Asking what an error means is no error. */
    errno = 0;
    (void)strerror(ERANGE);
    CHECK(errno == 0);
}

int main(void)
{
    blocks();
    lengths_and_copies();
    comparisons();
    searches();
    tokens();
    errors();
    return check_summary("cstring");
}
