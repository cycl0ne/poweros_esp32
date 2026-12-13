/* SPDX-License-Identifier: MIT */
/* words.c: cparts' table of words - data that holds addresses of code
 * and of text, defined here and read in main.c. */
#include <string.h>

#include "parts.h"

int words_measured;

int word_length(const char *text)
{
    words_measured++;
    return (int)strlen(text);
}

int word_vowels(const char *text)
{
    int count = 0;

    words_measured++;
    for (; *text != 0; text++) {
        if (strchr("aeiou", *text) != NULL) count++;
    }
    return count;
}

const struct word words[] = {
    { "kernel", word_length },
    { "library", word_vowels },
    { "handler", word_length },
    { "resident", word_vowels },
};
const size_t word_count = sizeof words / sizeof words[0];

const char *longest_word(void)
{
    const char *longest = "";
    size_t i;

    for (i = 0; i < word_count; i++) {
        if (strlen(words[i].text) > strlen(longest)) longest = words[i].text;
    }
    return longest;
}
