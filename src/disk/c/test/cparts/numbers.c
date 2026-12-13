/* SPDX-License-Identifier: MIT */
/* numbers.c: cparts' numbers - a variable of this file that main.c
 * reads and writes, a function handed to the library, and floating
 * point across two files. */
#include <stdlib.h>

#include "parts.h"

long numbers_total = 1000;
const char *const number_names[] = { "zero", "one", "two", "three" };

static int by_value(const void *left, const void *right)
{
    long a = *(const long *)left, b = *(const long *)right;

    return (a > b) - (a < b);
}

void sort_numbers(long *numbers, size_t count)
{
    qsort(numbers, count, sizeof numbers[0], by_value);
}

/* The numbers in `text` added up, and added to numbers_total. */
long add_numbers(const char *text)
{
    long sum = 0;
    char *end;

    for (;;) {
        long number = strtol(text, &end, 0);

        if (end == text) break;
        sum += number;
        text = end;
    }
    numbers_total += sum;
    return sum;
}

double mean_of(const long *numbers, size_t count)
{
    double sum = 0;
    size_t i;

    for (i = 0; i < count; i++) sum += (double)numbers[i];
    return count == 0 ? 0 : sum / (double)count;
}
