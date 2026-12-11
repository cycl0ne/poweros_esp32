/* SPDX-License-Identifier: MIT */
/*
 * fcntl.h: a file opened as a descriptor, and what a descriptor is
 * asked and told.
 *
 * open and fcntl take `...` and are in the program
 * (sdk/libc/variadic.c), a few lines each over libc.library's
 * libc_open and libc_fcntl. open's third argument is read when O_CREAT
 * is among the flags.
 *
 * - A file is shared: it can be opened again while it is open. O_EXCL
 *   looks and then makes, which is not one step.
 * - Of a mode dos keeps the user's r, w and x.
 * - O_APPEND looks for the end and then writes. O_NONBLOCK matters for
 *   a console and a socket; a file is never waited for. O_SYNC, O_DSYNC,
 *   O_NOCTTY and O_NOFOLLOW are taken and change nothing; FD_CLOEXEC is
 *   kept and answered, and there is no exec.
 * - The record locks (F_GETLK, F_SETLK, F_SETLKW) are dos's LockRecord:
 *   they keep out other locks, not reads and writes, and F_GETLK cannot
 *   say who holds the lock in the way (l_pid is 0).
 *
 * All of it is libc.library 1.2's. The numbers are
 * sdk/libs/libc/libc.zig's.
 */
#ifndef _FCNTL_H
#define _FCNTL_H

#include <sys/types.h>
#include <sys/stat.h>

#ifdef __cplusplus
extern "C" {
#endif

#define O_RDONLY        0
#define O_WRONLY        1
#define O_RDWR          2
#define O_ACCMODE       3
#define O_CREAT         0100
#define O_EXCL          0200
#define O_NOCTTY        0400
#define O_TRUNC         01000
#define O_APPEND        02000
#define O_NONBLOCK      04000
#define O_NDELAY        O_NONBLOCK
#define O_DSYNC         010000
#define O_SYNC          04010000
#define O_DIRECTORY     0200000
#define O_NOFOLLOW      0400000
#define O_CLOEXEC       02000000
#define O_BINARY        0   /* every file is bytes */

#define F_DUPFD         0
#define F_GETFD         1
#define F_SETFD         2
#define F_GETFL         3
#define F_SETFL         4
#define F_GETLK         5
#define F_SETLK         6
#define F_SETLKW        7
#define F_DUPFD_CLOEXEC 1030

#define FD_CLOEXEC      1

#define F_RDLCK         0
#define F_WRLCK         1
#define F_UNLCK         2

#ifndef SEEK_SET
#define SEEK_SET        0
#define SEEK_CUR        1
#define SEEK_END        2
#endif

/* A range of a file to lock: l_len bytes from l_start, counted from
 * l_whence (SEEK_SET, SEEK_CUR, SEEK_END); l_len 0 is to the end. */
struct flock {
    short l_type;       /* F_RDLCK, F_WRLCK or F_UNLCK */
    short l_whence;
    off_t l_start;
    off_t l_len;
    pid_t l_pid;        /* F_GETLK: always 0 */
};

int open(const char *path, int flags, ...);
int creat(const char *path, mode_t mode);
int fcntl(int fd, int command, ...);

#ifdef __cplusplus
}
#endif

#endif /* _FCNTL_H */
