/* SPDX-License-Identifier: MIT */
/*
 * cusage: sys/resource.h as a C program sees it, on a machine whose
 * clock moves - getrusage's user time is the time gone by, as clock()'s
 * is, and the rest is 0 - and memory.h, the old name of string.h. One
 * line for each check that fails, a summary, and the number of failed
 * checks as the return code.
 */
#include <errno.h>
#include <memory.h>
#include <sys/resource.h>
#include <time.h>

#include "../ccheck/check.h"

static long long micros(const struct timeval *tv)
{
    return (long long)tv->tv_sec * 1000000LL + tv->tv_usec;
}

int main(void)
{
    struct rusage usage, later;
    struct timespec nap = { 0, 30 * 1000 * 1000 };
    unsigned char bytes[sizeof usage];
    clock_t before, after;
    size_t i;
    int zeros = 1;

    /* BSD's layout: two timevals, fourteen longs. */
    CHECK(sizeof(struct rusage) == 144);
    CHECK(RUSAGE_SELF == 0 && RUSAGE_CHILDREN == -1);

    /* The user time lies between two readings of clock(). */
    memset(&usage, 0x55, sizeof usage);
    before = clock();
    CHECK(getrusage(RUSAGE_SELF, &usage) == 0);
    after = clock();
    CHECK(usage.ru_utime.tv_usec >= 0 && usage.ru_utime.tv_usec < 1000000);
    CHECK(micros(&usage.ru_utime) >= before && micros(&usage.ru_utime) <= after);
    CHECK(usage.ru_stime.tv_sec == 0 && usage.ru_stime.tv_usec == 0);
    CHECK(usage.ru_maxrss == 0 && usage.ru_nivcsw == 0);

    /* It is the time on the wall: a wait is counted in. */
    CHECK(nanosleep(&nap, NULL) == 0);
    CHECK(getrusage(RUSAGE_SELF, &later) == 0);
    CHECK(micros(&later.ru_utime) - micros(&usage.ru_utime) >= 30000);
    CHECK(micros(&later.ru_utime) - micros(&usage.ru_utime) < 5000000);

    /* The programs waited for: zeros throughout. */
    memset(&usage, 0x55, sizeof usage);
    CHECK(getrusage(RUSAGE_CHILDREN, &usage) == 0);
    memcpy(bytes, &usage, sizeof usage);
    for (i = 0; i < sizeof bytes; i++) zeros = zeros && bytes[i] == 0;
    CHECK(zeros);

    /* Nobody else: EINVAL, and nothing written. */
    memset(&usage, 0x55, sizeof usage);
    errno = 0;
    CHECK(getrusage(7, &usage) == -1);
    CHECK(errno == EINVAL);
    CHECK(usage.ru_utime.tv_sec == 0x5555555555555555L);

    /* memory.h declared memset, memcpy and their kin. */
    CHECK(memcmp("abc", "abd", 3) < 0);
    CHECK(memchr("abc", 'c', 3) != NULL);

    return check_summary("cusage");
}
