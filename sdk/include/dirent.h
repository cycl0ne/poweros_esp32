/* SPDX-License-Identifier: MIT */
/*
 * dirent.h: a directory's names, read one at a time.
 *
 * opendir locks the directory, and the first readdir has dos list all
 * of it (ExAll) into the program's heap: what is made or deleted in it
 * afterwards is not seen until rewinddir, and a program may delete
 * every name it is handed. "." and ".." are not among the names - dos
 * has neither. d_type says a directory (DT_DIR), a file (DT_REG) or a
 * soft link (DT_LNK); d_ino is 1 for every entry, since dos lists names
 * without a number.
 *
 * All of it is libc.library 1.2's. The layout and the numbers are
 * sdk/libs/libc/libc.zig's.
 */
#ifndef _DIRENT_H
#define _DIRENT_H

#include <sys/types.h>

#ifdef __cplusplus
extern "C" {
#endif

/* An open directory. What is in it is the library's. */
typedef struct __libc_dir DIR;

#define DT_UNKNOWN      0
#define DT_FIFO         1
#define DT_CHR          2
#define DT_DIR          4
#define DT_BLK          6
#define DT_REG          8
#define DT_LNK          10
#define DT_SOCK         12

struct dirent {
    ino_t d_ino;            /* 1 */
    unsigned char d_type;   /* DT_* */
    char d_name[256];
};

DIR *opendir(const char *path);
struct dirent *readdir(DIR *dir);
void rewinddir(DIR *dir);
int closedir(DIR *dir);
int dirfd(DIR *dir);

#ifdef __cplusplus
}
#endif

#endif /* _DIRENT_H */
