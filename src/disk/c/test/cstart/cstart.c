/* SPDX-License-Identifier: MIT */
/*
 * cstart: what a C program gets before main and after it, checked from
 * inside one - the SDK's start (sdk/libc/start.zig) and what is linked
 * into every C program beside it.
 *
 *     cstart [arguments]     checks everything, prints its arguments
 *     cstart return <n>      main returns n
 *     cstart exit <n>        exit(n), from a few calls down
 *     cstart _Exit <n>       _Exit(n): no atexit handler runs
 *     cstart abort           abort(): a line on stderr, return code 20
 *     cstart assert          a failed assert: a line on stderr, 20
 *
 * The plain run checks argc and argv, the stack main runs on (the 512 KiB
 * this file asks for with __stack_size), ctype.h, errno, malloc and free,
 * setjmp and longjmp - the registers a function keeps for its caller,
 * floating point among them, and a volatile local -, and atexit: 32
 * handlers taken, a 33rd refused, and all of them run last first when
 * exit is called from a nested call. The last handler to run prints the
 * summary, and the return code is the number of failed checks.
 */
#include <assert.h>
#include <ctype.h>
#include <errno.h>
#include <setjmp.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "../ccheck/check.h"

/* More stack for main than the default of 256 KiB: stack_use() below
 * goes deeper than that. */
unsigned long __stack_size = 512 * 1024;

/* Read through a volatile, so that the compiler knows nothing about a
 * value and must keep it somewhere. */
static volatile long opaque_long = 1;
static volatile double opaque_double = 1.0;

/* --- argc and argv ------------------------------------------------- */

static void arguments(int argc, char **argv)
{
    int i;

    CHECK(argc >= 1);
    CHECK(argv != NULL);
    CHECK(argv[0] != NULL);
    CHECK(argv[argc] == NULL);
    for (i = 0; i < argc; i++) {
        fputs("argv[", stdout);
        check_put_number((unsigned long)i);
        fputs("] = \"", stdout);
        fputs(argv[i], stdout);
        fputs("\"\n", stdout);
    }
}

/* --- the stack ------------------------------------------------------ */

/* Uses a kilobyte of stack at each level and writes all of it; answers
 * the sum of what it wrote, which the caller knows. */
__attribute__((noinline))
static unsigned long stack_use(int levels)
{
    volatile unsigned char block[1024];
    unsigned long sum = 0;
    unsigned i;

    for (i = 0; i < sizeof block; i++) block[i] = (unsigned char)(levels + (int)i);
    if (levels > 1) sum = stack_use(levels - 1);
    for (i = 0; i < sizeof block; i++) sum += block[i];
    return sum;
}

static void stack(void)
{
    /* 384 levels of a kilobyte and more: past the default stack, within
     * the one asked for. Each level's bytes are (level + i) & 255. */
    unsigned long wanted = 0;
    int level;
    unsigned i;

    for (level = 1; level <= 384; level++) {
        for (i = 0; i < 1024; i++) wanted += (unsigned char)(level + (int)i);
    }
    CHECK(stack_use(384) == wanted);
}

/* --- ctype.h -------------------------------------------------------- */

static void characters(void)
{
    int counts[12] = { 0 };
    int c, i;
    static const int wanted[12] = { 62, 52, 2, 33, 10, 94, 26, 95, 32, 6, 26, 22 };
    int folds = 1;

    /* Every value a char can have, and EOF. */
    for (c = -1; c <= 255; c++) {
        counts[0] += isalnum(c) != 0;
        counts[1] += isalpha(c) != 0;
        counts[2] += isblank(c) != 0;
        counts[3] += iscntrl(c) != 0;
        counts[4] += isdigit(c) != 0;
        counts[5] += isgraph(c) != 0;
        counts[6] += islower(c) != 0;
        counts[7] += isprint(c) != 0;
        counts[8] += ispunct(c) != 0;
        counts[9] += isspace(c) != 0;
        counts[10] += isupper(c) != 0;
        counts[11] += isxdigit(c) != 0;
        /* Only letters change, and they change back. */
        if (isupper(c)) folds &= tolower(c) == c + 32 && toupper(tolower(c)) == c;
        else folds &= tolower(c) == c;
        if (islower(c)) folds &= toupper(c) == c - 32;
        else folds &= toupper(c) == c;
    }
    for (i = 0; i < 12; i++) CHECK(counts[i] == wanted[i]);
    CHECK(folds);
    CHECK(isalpha('A') && isalpha('z') && !isalpha('0') && !isalpha('@') && !isalpha('['));
    CHECK(isdigit('0') && isdigit('9') && !isdigit('/') && !isdigit(':'));
    CHECK(isxdigit('f') && isxdigit('F') && !isxdigit('g') && !isxdigit('G'));
    CHECK(isspace(' ') && isspace('\t') && isspace('\n') && isspace('\v') && isspace('\f') && isspace('\r'));
    CHECK(isblank(' ') && isblank('\t') && !isblank('\n'));
    CHECK(iscntrl(0) && iscntrl(31) && iscntrl(127) && !iscntrl(32));
    CHECK(isprint(' ') && !isgraph(' ') && isprint('~') && isgraph('~') && !isprint(127));
    CHECK(ispunct('!') && ispunct('~') && !ispunct('a') && !ispunct(' '));
    CHECK(!isalpha(0xE4) && !isprint(0xE4) && !isalnum(EOF) && !isspace(EOF));
    CHECK(tolower('Q') == 'q' && toupper('q') == 'Q' && tolower('1') == '1');
    CHECK(tolower(EOF) == EOF && toupper(EOF) == EOF);
}

/* --- errno ---------------------------------------------------------- */

static void error_number(void)
{
    int *where = &errno;

    CHECK(errno == 0);
    errno = ERANGE;
    CHECK(errno == ERANGE);
    CHECK(*where == ERANGE);
    errno = 0;
    CHECK(&errno == where);
    /* A call that fails says why, and one that succeeds says nothing. */
    CHECK(malloc(SIZE_MAX - 4096) == NULL);
    CHECK(errno == ENOMEM);
    errno = 0;
    free(malloc(16));
    CHECK(errno == 0);
}

/* --- malloc, calloc, realloc, free ---------------------------------- */

static void memory(void)
{
    enum { count = 64 };
    unsigned char *blocks[count];
    unsigned char *block;
    int i, j, intact = 1, aligned = 1, clear = 1;

    for (i = 0; i < count; i++) {
        blocks[i] = malloc((size_t)(i * 7 + 1));
        if (blocks[i] == NULL) break;
        aligned &= ((uintptr_t)blocks[i] & 15) == 0;
        memset(blocks[i], i + 1, (size_t)(i * 7 + 1));
    }
    CHECK(i == count);
    CHECK(aligned);
    /* Every other block freed, and the rest still as they were written. */
    for (i = 0; i < count; i += 2) free(blocks[i]);
    for (i = 1; i < count; i += 2) {
        for (j = 0; j < i * 7 + 1; j++) intact &= blocks[i][j] == i + 1;
    }
    CHECK(intact);
    for (i = 1; i < count; i += 2) free(blocks[i]);

    block = calloc(100, 10);
    CHECK(block != NULL);
    for (i = 0; block != NULL && i < 1000; i++) clear &= block[i] == 0;
    CHECK(clear);
    CHECK(calloc(SIZE_MAX / 2, 4) == NULL);

    /* A block grown keeps what it held; shrunk, what still fits. */
    for (i = 0; block != NULL && i < 1000; i++) block[i] = (unsigned char)i;
    block = realloc(block, 100000);
    CHECK(block != NULL);
    intact = 1;
    for (i = 0; block != NULL && i < 1000; i++) intact &= block[i] == (unsigned char)i;
    CHECK(intact);
    block = realloc(block, 10);
    CHECK(block != NULL);
    intact = 1;
    for (i = 0; block != NULL && i < 10; i++) intact &= block[i] == (unsigned char)i;
    CHECK(intact);
    free(block);

    block = realloc(NULL, 32);
    CHECK(block != NULL);
    free(block);
    free(NULL);
}

/* --- setjmp and longjmp --------------------------------------------- */

static jmp_buf place;

/* Called through volatile pointers: the compiler cannot look into the
 * calls, so whatever is alive across one is in a register a function
 * keeps for its caller, or on the stack. */
__attribute__((noinline))
static long same_long(long got, long wanted)
{
    return got == wanted * opaque_long;
}

__attribute__((noinline))
static long same_double(double got, double wanted)
{
    return got == wanted * opaque_double;
}

static long (*volatile is_long)(long, long) = same_long;
static long (*volatile is_double)(double, double) = same_double;

/* Fills the registers a function must preserve with numbers of its own -
 * twelve integers and twelve doubles, each alive across many calls - and
 * then leaves by longjmp without restoring any: that is longjmp's work. */
__attribute__((noinline))
static void spoil_and_jump(int value)
{
    long a = opaque_long * 101, b = opaque_long * 102, c = opaque_long * 103, d = opaque_long * 104;
    long e = opaque_long * 105, f = opaque_long * 106, g = opaque_long * 107, h = opaque_long * 108;
    long i = opaque_long * 109, j = opaque_long * 110, k = opaque_long * 111, l = opaque_long * 112;
    double p = opaque_double * 201, q = opaque_double * 202, r = opaque_double * 203, s = opaque_double * 204;
    double t = opaque_double * 205, u = opaque_double * 206, v = opaque_double * 207, w = opaque_double * 208;
    double x = opaque_double * 209, y = opaque_double * 210, z = opaque_double * 211, o = opaque_double * 212;
    long all;

    all = is_long(a, 101) & is_long(b, 102) & is_long(c, 103) & is_long(d, 104);
    all &= is_long(e, 105) & is_long(f, 106) & is_long(g, 107) & is_long(h, 108);
    all &= is_long(i, 109) & is_long(j, 110) & is_long(k, 111) & is_long(l, 112);
    all &= is_double(p, 201) & is_double(q, 202) & is_double(r, 203) & is_double(s, 204);
    all &= is_double(t, 205) & is_double(u, 206) & is_double(v, 207) & is_double(w, 208);
    all &= is_double(x, 209) & is_double(y, 210) & is_double(z, 211) & is_double(o, 212);
    if (all) longjmp(place, value);
}

/* Keeps the place and has the registers spoiled below it. Small, so that
 * it saves few registers itself and leaves the rest to longjmp. */
__attribute__((noinline))
static int keep_and_jump(int value)
{
    int came_back = setjmp(place);

    if (came_back == 0) spoil_and_jump(value);
    return came_back;
}

/* Has twelve integers and twelve doubles alive across the jump, in the
 * registers a function keeps for its caller as far as those go, and
 * finds out whether they are still what they were. */
__attribute__((noinline))
static int registers_kept(int value, int *came_back)
{
    long a = opaque_long * 1, b = opaque_long * 2, c = opaque_long * 3, d = opaque_long * 4;
    long e = opaque_long * 5, f = opaque_long * 6, g = opaque_long * 7, h = opaque_long * 8;
    long i = opaque_long * 9, j = opaque_long * 10, k = opaque_long * 11, l = opaque_long * 12;
    double p = opaque_double * 1.5, q = opaque_double * 2.5, r = opaque_double * 3.5, s = opaque_double * 4.5;
    double t = opaque_double * 5.5, u = opaque_double * 6.5, v = opaque_double * 7.5, w = opaque_double * 8.5;
    double x = opaque_double * 9.5, y = opaque_double * 10.5, z = opaque_double * 11.5, o = opaque_double * 12.5;
    long all;

    *came_back = keep_and_jump(value);
    all = is_long(a, 1) & is_long(b, 2) & is_long(c, 3) & is_long(d, 4);
    all &= is_long(e, 5) & is_long(f, 6) & is_long(g, 7) & is_long(h, 8);
    all &= is_long(i, 9) & is_long(j, 10) & is_long(k, 11) & is_long(l, 12);
    all &= is_double(p, 1.5) & is_double(q, 2.5) & is_double(r, 3.5) & is_double(s, 4.5);
    all &= is_double(t, 5.5) & is_double(u, 6.5) & is_double(v, 7.5) & is_double(w, 8.5);
    all &= is_double(x, 9.5) & is_double(y, 10.5) & is_double(z, 11.5) & is_double(o, 12.5);
    return all != 0;
}

/* Jumps from `depth` calls down. */
__attribute__((noinline))
static void jump_from(int depth, jmp_buf to, int value)
{
    volatile char frame[64];

    frame[0] = (char)depth;
    if (depth > 0) jump_from(depth - 1, to, value);
    else longjmp(to, value);
    frame[1] = frame[0];
}

static void jumps(void)
{
    jmp_buf here;
    volatile int changed = 1;
    volatile int passes = 0;
    int came_back;

    /* The value handed to longjmp arrives, and 0 arrives as 1. */
    came_back = setjmp(here);
    if (came_back == 0) jump_from(0, here, 7);
    CHECK(came_back == 7);
    came_back = setjmp(here);
    if (came_back == 0) jump_from(0, here, 0);
    CHECK(came_back == 1);
    came_back = setjmp(here);
    if (came_back == 0) jump_from(50, here, -3);
    CHECK(came_back == -3);

    /* A volatile local changed after setjmp keeps the change. */
    came_back = setjmp(here);
    if (came_back == 0) {
        changed = 2;
        jump_from(3, here, 1);
    }
    CHECK(changed == 2);

    /* The same place gone back to more than once. */
    came_back = setjmp(here);
    passes = passes + 1;
    if (came_back < 5) jump_from(2, here, came_back + 1);
    CHECK(came_back == 5 && passes == 6);

    /* What a caller has in registers is still there afterwards. */
    CHECK(registers_kept(9, &came_back));
    CHECK(came_back == 9);
    CHECK(registers_kept(0, &came_back));
    CHECK(came_back == 1);
}

/* --- atexit and exit ------------------------------------------------ */

enum { handlers = 32 };

/* The order the handlers ran in: each writes its number. */
static int ran[handlers];
static int ran_count;

static void ran_as(int number)
{
    if (ran_count < handlers) ran[ran_count] = number;
    ran_count++;
}

/* The first handler registered, so the last to run: it sees what the
 * others did, prints the summary, and makes the number of failed checks
 * the return code. */
static void last(void)
{
    int i, in_order = 1;

    ran_as(0);
    for (i = 0; i < handlers; i++) in_order &= ran[i] == handlers - 1 - i;
    CHECK(ran_count == handlers);
    CHECK(in_order);
    if (check_summary("cstart") != 0) _Exit(check_failed);
}

/* Thirty-one more, each with a number of its own. */
#define HANDLER(n) static void handler_##n(void) { ran_as(n); }
HANDLER(1) HANDLER(2) HANDLER(3) HANDLER(4) HANDLER(5) HANDLER(6) HANDLER(7) HANDLER(8)
HANDLER(9) HANDLER(10) HANDLER(11) HANDLER(12) HANDLER(13) HANDLER(14) HANDLER(15) HANDLER(16)
HANDLER(17) HANDLER(18) HANDLER(19) HANDLER(20) HANDLER(21) HANDLER(22) HANDLER(23) HANDLER(24)
HANDLER(25) HANDLER(26) HANDLER(27) HANDLER(28) HANDLER(29) HANDLER(30) HANDLER(31)

static void (*const numbered[handlers - 1])(void) = {
    handler_1, handler_2, handler_3, handler_4, handler_5, handler_6, handler_7, handler_8,
    handler_9, handler_10, handler_11, handler_12, handler_13, handler_14, handler_15, handler_16,
    handler_17, handler_18, handler_19, handler_20, handler_21, handler_22, handler_23, handler_24,
    handler_25, handler_26, handler_27, handler_28, handler_29, handler_30, handler_31,
};

static void never(void)
{
    /* Refused by atexit, so never run: counted as a handler too many. */
    ran_as(-1);
}

static void said_at_exit(void)
{
    fputs("cstart: an atexit handler ran\n", stdout);
}

/* exit from `depth` calls below main. */
__attribute__((noinline))
static void exit_from(int depth, int code)
{
    volatile char frame[128];

    frame[0] = (char)depth;
    if (depth > 0) exit_from(depth - 1, code);
    else exit(code);
    frame[1] = frame[0];
}

/* --- main ----------------------------------------------------------- */

int main(int argc, char **argv)
{
    int i, taken = 0;

    if (argc >= 2 && strcmp(argv[1], "abort") == 0) {
        atexit(said_at_exit);
        abort();
    }
    if (argc >= 2 && strcmp(argv[1], "assert") == 0) {
        atexit(said_at_exit);
        assert(argc == 0 && "a failed assert");
        return 0;
    }
    if (argc >= 3 && strcmp(argv[1], "return") == 0) return atoi(argv[2]);
    if (argc >= 3 && strcmp(argv[1], "exit") == 0) {
        atexit(said_at_exit);
        exit_from(8, atoi(argv[2]));
    }
    if (argc >= 3 && strcmp(argv[1], "_Exit") == 0) {
        atexit(said_at_exit);
        _Exit(atoi(argv[2]));
    }

    arguments(argc, argv);
    stack();
    characters();
    error_number();
    memory();
    jumps();
    assert(argc >= 1);

    /* Room for 32 handlers and no more. */
    taken += atexit(last) == 0;
    for (i = 0; i < handlers - 1; i++) taken += atexit(numbered[i]) == 0;
    CHECK(taken == handlers);
    CHECK(atexit(never) != 0);

    /* The summary is the last handler's. */
    exit_from(8, 0);
    return 1;
}
