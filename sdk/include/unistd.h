/* SPDX-License-Identifier: MIT */
/*
 * unistd.h: POSIX's calls on descriptors, names and the process.
 *
 * A descriptor is a small number libc.library keeps for the program: a
 * file of dos's, a directory, or a socket. 0, 1 and 2 are the program's
 * Input(), Output() and ErrorOutput(), the handles stdin, stdout and
 * stderr are streams on; a descriptor and a stream on one handle share
 * the place in the file, and what one wrote the other sees. Whatever is
 * open when the program ends is closed for it.
 *
 * Paths are PowerOS's own ("Work:dir/file") unless the program asks for
 * POSIX's, by defining in one of its files
 *
 *     int __posix_paths = 1;
 *
 * or by calling __libc_posix_paths(1). Then "/Work/dir/file" is
 * "Work:dir/file", "/tmp/x" is "T:x", "/dev/null" is "NIL:", "." and
 * ".." mean what POSIX says, and getcwd and realpath answer in that
 * form. A path with a colon in it is still dos's own, from the name
 * that has the colon on: what a user typed as an argument works, also
 * after a program put its current directory in front of it.
 *
 * What PowerOS does not have is answered plainly: there is one user,
 * number 0 (getuid, geteuid, getgid, getegid); getpid is the CLI's
 * number; sleep and usleep count dos's ticks of 20 ms. There is no fork,
 * no exec, no pipe and no environ.
 *
 * All of it is libc.library 1.2's. The numbers are
 * sdk/libs/libc/libc.zig's.
 */
#ifndef _UNISTD_H
#define _UNISTD_H

#define __need_size_t
#define __need_NULL
#include <stddef.h>
#include <sys/types.h>

#ifdef __cplusplus
extern "C" {
#endif

#define STDIN_FILENO    0
#define STDOUT_FILENO   1
#define STDERR_FILENO   2

#ifndef SEEK_SET
#define SEEK_SET        0
#define SEEK_CUR        1
#define SEEK_END        2
#endif

/* access's questions. */
#define F_OK            0
#define X_OK            1
#define W_OK            2
#define R_OK            4

/* sysconf's names. */
#define _SC_ARG_MAX             0
#define _SC_CHILD_MAX           1
#define _SC_CLK_TCK             2
#define _SC_NGROUPS_MAX         3
#define _SC_OPEN_MAX            4
#define _SC_PAGESIZE            30
#define _SC_PAGE_SIZE           _SC_PAGESIZE
#define _SC_LINE_MAX            43
#define _SC_GETPW_R_SIZE_MAX    70
#define _SC_NPROCESSORS_CONF    83
#define _SC_NPROCESSORS_ONLN    84
#define _SC_PHYS_PAGES          85
#define _SC_AVPHYS_PAGES        86
#define _SC_HOST_NAME_MAX       180

/* Whether paths are POSIX's (not 0) or PowerOS's own; what they were. */
int __libc_posix_paths(int on);

ssize_t read(int fd, void *buffer, size_t count);
ssize_t write(int fd, const void *buffer, size_t count);
ssize_t pread(int fd, void *buffer, size_t count, off_t offset);
ssize_t pwrite(int fd, const void *buffer, size_t count, off_t offset);
off_t lseek(int fd, off_t offset, int whence);
int close(int fd);
int dup(int fd);
int dup2(int fd, int to);
int isatty(int fd);
int fsync(int fd);
int fdatasync(int fd);
int ftruncate(int fd, off_t length);
int truncate(const char *path, off_t length);
int chown(const char *path, uid_t owner, gid_t group);
int lchown(const char *path, uid_t owner, gid_t group);
int fchown(int fd, uid_t owner, gid_t group);

int access(const char *path, int mode);
int unlink(const char *path);
int rmdir(const char *path);
int chdir(const char *path);
int fchdir(int fd);
char *getcwd(char *buffer, size_t size);
int link(const char *from, const char *to);
int symlink(const char *target, const char *path);
ssize_t readlink(const char *__restrict path, char *__restrict buffer, size_t size);

pid_t getpid(void);
uid_t getuid(void);
uid_t geteuid(void);
gid_t getgid(void);
gid_t getegid(void);

unsigned int sleep(unsigned int seconds);
int usleep(useconds_t microseconds);
long sysconf(int name);

/* The machine's name on the network, as bsdsocket.library has it;
 * "localhost" on a machine without the library (libc.library 1.3). */
int gethostname(char *name, size_t size);

#ifdef __cplusplus
}
#endif

#endif /* _UNISTD_H */
