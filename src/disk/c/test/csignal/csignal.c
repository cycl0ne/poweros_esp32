/* SPDX-License-Identifier: MIT */
/*
 * csignal: signal.h as a C program sees it.
 *
 *     csignal            what signal keeps and raise calls: checks, a
 *                        summary, the number of failed checks
 *
 * The default action ends the program, so each way of ending is a run
 * of its own, told by what it prints and by its return code:
 *
 *     csignal abort      abort(): "csignal: aborted" on stderr, 20
 *     csignal raise <n>  raise(n) with the default action: for 2
 *                        "***Break" and 5, for the others a line and 20
 *     csignal caught     abort() with a handler for SIGABRT: the handler
 *                        runs, and the program is aborted all the same
 *     csignal atexit     raise(SIGTERM) with an atexit handler: the
 *                        handler does not run, the output is written out
 *     csignal sleep      waits 20 s in nanosleep: Ctrl-C ends it
 *     csignal busy       computes for 6 s, then writes: a Ctrl-C pressed
 *                        meanwhile ends it at the write
 *     csignal handled    the same with a handler for SIGINT: the handler
 *                        runs at the write, and the program goes on
 *     csignal ignored    the same with SIGINT ignored
 *     csignal nap        waits 20 s with a handler: Ctrl-C calls it,
 *                        and nanosleep answers EINTR and what was left
 *     csignal line       waits at fgets for a line: Ctrl-C ends it at
 *                        once, without the line
 *     csignal linekept   the same with a handler: it runs at once, and
 *                        fgets goes on waiting for the line
 *     csignal fd         waits at read(0): Ctrl-C ends it at once
 */
#include <errno.h>
#include <setjmp.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#include "../ccheck/check.h"

static volatile sig_atomic_t seen;
static volatile sig_atomic_t count;
static jmp_buf out;

static void note(int number)
{
    seen = number;
    count++;
}

static void leave(int number)
{
    seen = number;
    longjmp(out, number);
}

/* A handler that raises another signal: handlers nest. */
static void pass_on(int number)
{
    count += 10;
    if (number == SIGFPE) raise(SIGILL);
}

static void say(int number)
{
    fputs("handler ran: ", stdout);
    check_put_number((unsigned long)number);
    fputc('\n', stdout);
}

static void at_exit(void)
{
    fputs("the atexit handler ran\n", stdout);
}

static int checks(void)
{
    static const int six[] = { SIGINT, SIGILL, SIGABRT, SIGFPE, SIGSEGV, SIGTERM };
    unsigned i;
    int came_back;

    CHECK(SIGINT == 2 && SIGILL == 4 && SIGABRT == 6 && SIGFPE == 8 && SIGSEGV == 11 && SIGTERM == 15);
    CHECK(SIG_DFL != SIG_IGN && SIG_DFL != SIG_ERR && SIG_IGN != SIG_ERR && SIG_DFL != note);
    CHECK(sizeof(sig_atomic_t) == sizeof(int));

    for (i = 0; i < sizeof six / sizeof six[0]; i++) {
        int number = six[i];

        /* The default at first; what was set before, after. */
        CHECK(signal(number, note) == SIG_DFL);
        CHECK(signal(number, note) == note);
        /* The handler is called with the number, before raise is back,
         * and stays. */
        seen = 0;
        count = 0;
        CHECK(raise(number) == 0 && seen == number && count == 1);
        CHECK(raise(number) == 0 && count == 2);
        /* Ignored. */
        CHECK(signal(number, SIG_IGN) == note);
        CHECK(raise(number) == 0 && count == 2);
        CHECK(signal(number, note) == SIG_IGN);
    }

    /* What is no signal. */
    errno = 0;
    CHECK(signal(0, note) == SIG_ERR && errno == EINVAL);
    errno = 0;
    CHECK(signal(99, note) == SIG_ERR && errno == EINVAL);
    errno = 0;
    CHECK(raise(99) != 0 && errno == EINVAL);
    errno = 0;

    /* A handler may leave by longjmp. */
    CHECK(signal(SIGTERM, leave) == note);
    seen = 0;
    came_back = setjmp(out);
    if (came_back == 0) {
        raise(SIGTERM);
        CHECK(0 && "raise came back from a handler that jumped");
    }
    CHECK(came_back == SIGTERM && seen == SIGTERM);
    /* And still is the handler after it. */
    came_back = setjmp(out);
    if (came_back == 0) raise(SIGTERM);
    CHECK(came_back == SIGTERM);

    /* A handler may raise: SIGFPE's raises SIGILL. */
    signal(SIGFPE, pass_on);
    signal(SIGILL, pass_on);
    count = 0;
    CHECK(raise(SIGFPE) == 0 && count == 20);

    /* A handler for SIGINT is called by raise as by Ctrl-C. */
    signal(SIGINT, note);
    seen = 0;
    CHECK(raise(SIGINT) == 0 && seen == SIGINT);

    for (i = 0; i < sizeof six / sizeof six[0]; i++) signal(six[i], SIG_DFL);
    return check_summary("csignal");
}

/* Six seconds of work that calls nothing but the clock. */
static void compute(void)
{
    clock_t start = clock();

    while (clock() - start < 6 * CLOCKS_PER_SEC) {
    }
}

int main(int argc, char **argv)
{
    struct timespec wait = { 20, 0 }, left = { 0, 0 };

    if (argc < 2) return checks();
    if (strcmp(argv[1], "abort") == 0) {
        fputs("before abort\n", stdout);
        abort();
    }
    if (strcmp(argv[1], "raise") == 0 && argc > 2) {
        fputs("before raise\n", stdout);
        raise(atoi(argv[2]));
        fputs("raise came back\n", stdout);
        return 1;
    }
    if (strcmp(argv[1], "caught") == 0) {
        signal(SIGABRT, say);
        abort();
    }
    if (strcmp(argv[1], "atexit") == 0) {
        atexit(at_exit);
        /* No newline, and nothing that writes it out but the end. */
        fputs("written before the signal", stdout);
        raise(SIGTERM);
        return 1;
    }
    if (strcmp(argv[1], "sleep") == 0) {
        fputs("sleeping\n", stdout);
        nanosleep(&wait, NULL);
        fputs("slept it all\n", stdout);
        return 1;
    }
    if (strcmp(argv[1], "nap") == 0) {
        signal(SIGINT, say);
        fputs("napping\n", stdout);
        errno = 0;
        if (nanosleep(&wait, &left) == -1 && errno == EINTR && left.tv_sec >= 5 && left.tv_sec < 20) {
            fputs("nanosleep was broken off with time left\n", stdout);
            return 0;
        }
        fputs("nanosleep was not broken off\n", stdout);
        return 1;
    }
    if (strcmp(argv[1], "busy") == 0 || strcmp(argv[1], "handled") == 0 || strcmp(argv[1], "ignored") == 0) {
        if (argv[1][0] == 'h') signal(SIGINT, say);
        if (argv[1][0] == 'i') signal(SIGINT, SIG_IGN);
        fputs("computing\n", stdout);
        compute();
        fputs("computed, and went on\n", stdout);
        return 0;
    }
    if (strcmp(argv[1], "line") == 0 || strcmp(argv[1], "linekept") == 0) {
        char line[64];

        if (argv[1][4] == 'k') signal(SIGINT, say);
        fputs("waiting for a line\n", stdout);
        if (fgets(line, sizeof line, stdin) == NULL) {
            fputs("no line\n", stdout);
            return 1;
        }
        fputs("read: ", stdout);
        fputs(line, stdout);
        return 0;
    }
    if (strcmp(argv[1], "fd") == 0) {
        char bytes[64];

        fputs("waiting at read(0)\n", stdout);
        fflush(stdout);
        if (read(0, bytes, sizeof bytes) < 0) {
            fputs("read failed\n", stdout);
            return 1;
        }
        fputs("read came back\n", stdout);
        return 0;
    }
    fputs("csignal: abort, raise <n>, caught, atexit, sleep, nap, busy, handled, ignored, line, linekept or fd\n", stderr);
    return 10;
}
