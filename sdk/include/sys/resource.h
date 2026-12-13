/* SPDX-License-Identifier: MIT */
/*
 * sys/resource.h: what a program used of the machine.
 *
 * getrusage is libc.library's (since 1.4). PowerOS does not count the
 * processor time of a task: ru_utime is the time gone by since the
 * program began - clock()'s time, in seconds and microseconds -, and
 * ru_stime and every count after it are 0. RUSAGE_CHILDREN tells zeros
 * throughout. A program that prints "user" and "sys" times prints the
 * time on the wall and a 0.
 *
 * struct rusage has BSD's sixteen fields in BSD's order; the layout is
 * sdk/libs/libc/libc.zig's. struct timeval is bits/time.h's. Not here:
 * the limits (getrlimit, setrlimit) and the priorities (getpriority,
 * setpriority) - there is nothing they would set.
 */
#ifndef _SYS_RESOURCE_H
#define _SYS_RESOURCE_H

#include <bits/time.h>

#ifdef __cplusplus
extern "C" {
#endif

/* getrusage's who: the program, and the programs it waited for. */
#define RUSAGE_SELF 0
#define RUSAGE_CHILDREN (-1)

struct rusage {
    struct timeval ru_utime; /* the time gone by since the program began */
    struct timeval ru_stime; /* 0 */
    long ru_maxrss;          /* 0, as all that follow */
    long ru_ixrss;
    long ru_idrss;
    long ru_isrss;
    long ru_minflt;
    long ru_majflt;
    long ru_nswap;
    long ru_inblock;
    long ru_oublock;
    long ru_msgsnd;
    long ru_msgrcv;
    long ru_nsignals;
    long ru_nvcsw;
    long ru_nivcsw;
};

int getrusage(int who, struct rusage *usage);

#ifdef __cplusplus
}
#endif

#endif /* _SYS_RESOURCE_H */
