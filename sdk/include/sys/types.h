/* SPDX-License-Identifier: MIT */
/*
 * sys/types.h: the types POSIX's calls count and name things in.
 *
 * On the 64-bit machines, which are the ones libc.library is on: a
 * place in a file (off_t) and a size with a sign (ssize_t) are 64 bits
 * wide. PowerOS has no users, no groups and no inode numbers: uid_t,
 * gid_t, dev_t and ino_t are here for the structures that carry them.
 * The widths are sdk/libs/libc/libc.zig's.
 */
#ifndef _SYS_TYPES_H
#define _SYS_TYPES_H

#define __need_size_t
#include <stddef.h>
#include <bits/time.h>

typedef long ssize_t;
typedef long off_t;
typedef unsigned int mode_t;
typedef int pid_t;
typedef unsigned int uid_t;
typedef unsigned int gid_t;
typedef unsigned int id_t;
typedef unsigned long dev_t;
typedef unsigned long ino_t;
typedef unsigned long nlink_t;
typedef long blksize_t;
typedef long blkcnt_t;
typedef unsigned int useconds_t;
typedef int clockid_t;

#endif /* _SYS_TYPES_H */
