/* SPDX-License-Identifier: MIT */
/*
 * parts.h: what cparts' files know of each other - a program in several
 * files, two of them an archive, as a Makefile builds one.
 */
#ifndef PARTS_H
#define PARTS_H

#include <stddef.h>

/* words.c */
struct word { const char *text; int (*measure)(const char *text); };
extern const struct word words[];
extern const size_t word_count;
extern int words_measured;
int word_length(const char *text);
int word_vowels(const char *text);
const char *longest_word(void);

/* numbers.c */
extern long numbers_total;
extern const char *const number_names[];
void sort_numbers(long *numbers, size_t count);
long add_numbers(const char *text);
double mean_of(const long *numbers, size_t count);

#endif
