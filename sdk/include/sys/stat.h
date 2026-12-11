/* SPDX-License-Identifier: MIT */
/*
 * sys/stat.h: what a file is, and its protection.
 *
 * What dos keeps of a file is less than POSIX asks, and stat says what
 * there is:
 * - One set of protection bits. A mode has r for all when reading is
 *   allowed, w for the user when writing is, x for all when executing
 *   is (always for a directory): a file as dos makes it is 0755. chmod
 *   and the mode of open and mkdir look at the user's three bits; w
 *   also says whether the file may be deleted.
 * - One date, when the file was last changed: st_mtime, st_atime and
 *   st_ctime are the same, in seconds from 1.1.1970 UTC.
 * - No inode numbers: st_ino and st_dev are made from the file's whole
 *   name and its volume's. Two names for one file through an assign
 *   answer the same; a file renamed answers another.
 * - dos follows a soft link whenever a name is looked up: lstat is stat.
 * - A console and NIL: are character devices (S_IFCHR), a socket is
 *   S_IFSOCK.
 *
 * All of it is libc.library 1.2's. The layout and the numbers are
 * sdk/libs/libc/libc.zig's.
 */
#ifndef _SYS_STAT_H
#define _SYS_STAT_H

#include <sys/types.h>

#ifdef __cplusplus
extern "C" {
#endif

#define S_IFMT          0170000
#define S_IFIFO         0010000
#define S_IFCHR         0020000
#define S_IFDIR         0040000
#define S_IFBLK         0060000
#define S_IFREG         0100000
#define S_IFLNK         0120000
#define S_IFSOCK        0140000

#define S_ISUID         04000
#define S_ISGID         02000
#define S_ISVTX         01000

#define S_IRWXU         0700
#define S_IRUSR         0400
#define S_IWUSR         0200
#define S_IXUSR         0100
#define S_IRWXG         0070
#define S_IRGRP         0040
#define S_IWGRP         0020
#define S_IXGRP         0010
#define S_IRWXO         0007
#define S_IROTH         0004
#define S_IWOTH         0002
#define S_IXOTH         0001

#define S_ISFIFO(mode)  (((mode) & S_IFMT) == S_IFIFO)
#define S_ISCHR(mode)   (((mode) & S_IFMT) == S_IFCHR)
#define S_ISDIR(mode)   (((mode) & S_IFMT) == S_IFDIR)
#define S_ISBLK(mode)   (((mode) & S_IFMT) == S_IFBLK)
#define S_ISREG(mode)   (((mode) & S_IFMT) == S_IFREG)
#define S_ISLNK(mode)   (((mode) & S_IFMT) == S_IFLNK)
#define S_ISSOCK(mode)  (((mode) & S_IFMT) == S_IFSOCK)

struct stat {
    dev_t st_dev;
    ino_t st_ino;
    mode_t st_mode;
    nlink_t st_nlink;       /* 1 */
    uid_t st_uid;
    gid_t st_gid;
    dev_t st_rdev;
    off_t st_size;
    blksize_t st_blksize;   /* 4096 */
    blkcnt_t st_blocks;     /* in units of 512 bytes */
    struct timespec st_atim;
    struct timespec st_mtim;
    struct timespec st_ctim;
};

#define st_atime        st_atim.tv_sec
#define st_mtime        st_mtim.tv_sec
#define st_ctime        st_ctim.tv_sec

int stat(const char *__restrict path, struct stat *__restrict info);
int lstat(const char *__restrict path, struct stat *__restrict info);
int fstat(int fd, struct stat *info);
int mkdir(const char *path, mode_t mode);
int chmod(const char *path, mode_t mode);
int fchmod(int fd, mode_t mode);
mode_t umask(mode_t mask);

#ifdef __cplusplus
}
#endif

#endif /* _SYS_STAT_H */
