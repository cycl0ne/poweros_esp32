/* SPDX-License-Identifier: MIT */
#include <stdio.h>

static const char *const lines[] = { "hello from C", "a table of pointers, relocated" };
static int counter = 40;

struct pair { const char *name; int *where; };
static struct pair pairs[] = { { "counter", &counter } };

int main(int argc, char **argv)
{
    (void)argc; (void)argv;
    for (unsigned i = 0; i < sizeof lines / sizeof lines[0]; i++) puts(lines[i]);
    *pairs[0].where += 2;
    puts(counter == 42 ? pairs[0].name : "data relocation failed");
    return 0;
}
