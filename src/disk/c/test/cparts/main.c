/* SPDX-License-Identifier: MIT */
/*
 * cparts: a program in several files - main.c, and words.c and numbers.c
 * - which is what tells whether one file's names reach another's: its
 * functions, its variables, its tables of addresses. The build makes it
 * of the three sources; the Makefile beside them makes the same program
 * with poweros-cc, the two as an archive, the way a program that comes
 * with a Makefile is built:
 *
 *     make CC=poweros-rv64-cc AR=poweros-ar RANLIB=poweros-ranlib
 *
 * One line for each check that fails, a summary, and the number of
 * failed checks as the return code. BUILT_BY says which of the two it
 * was.
 */
#include <stdio.h>
#include <string.h>

#include "../ccheck/check.h"
#include "parts.h"

#ifndef BUILT_BY
#define BUILT_BY "the build"
#endif

int main(int argc, char **argv)
{
    long numbers[] = { 40, -3, 1000000, 7, 0 };
    char line[64];
    size_t i;
    int sum = 0;

    for (i = 0; i < word_count; i++) sum += words[i].measure(words[i].text);
    CHECK(word_count == 4);
    CHECK(sum == 6 + 2 + 7 + 3);
    CHECK(words_measured == 4);
    CHECK(words[1].measure == word_vowels);
    CHECK_TEXT(longest_word(), "resident");

    CHECK(numbers_total == 1000);
    CHECK(add_numbers("1 2 0x10 -4") == 15);
    CHECK(numbers_total == 1015);
    numbers_total = 5;
    CHECK(add_numbers("") == 0 && numbers_total == 5);
    CHECK_TEXT(number_names[3], "three");
    sort_numbers(numbers, 5);
    CHECK(numbers[0] == -3 && numbers[1] == 0 && numbers[2] == 7 && numbers[3] == 40 && numbers[4] == 1000000);
    CHECK(mean_of(numbers, 4) == 11.0);

    snprintf(line, sizeof line, "%s has %d of %s, mean %.2f", argc > 0 ? "cparts" : "?", (int)word_count, longest_word(), mean_of(numbers, 4));
    CHECK_TEXT(line, "cparts has 4 of resident, mean 11.00");
    (void)argv;
    fputs("cparts: built by " BUILT_BY "\n", stdout);
    return check_summary("cparts");
}
