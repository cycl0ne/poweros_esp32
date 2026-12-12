/* SPDX-License-Identifier: MIT */
/*
 * pwd.h: who the user is.
 *
 * PowerOS has no users. So that a program that asks where its settings
 * go finds an answer, libc.library has one: number 0, named by the
 * variable USER ("root" without one), at home where the variable HOME
 * says (SYS: without one). Password, full name and shell are empty.
 * The answer is the library's own block, filled in anew by the next
 * call. libc.library 1.2's; the layout is sdk/libs/libc/libc.zig's.
 */
#ifndef _PWD_H
#define _PWD_H

#include <sys/types.h>

#ifdef __cplusplus
extern "C" {
#endif

struct passwd {
    char *pw_name;
    char *pw_passwd;
    uid_t pw_uid;
    gid_t pw_gid;
    char *pw_gecos;
    char *pw_dir;
    char *pw_shell;
};

struct passwd *getpwuid(uid_t uid);
struct passwd *getpwnam(const char *name);

#ifdef __cplusplus
}
#endif

#endif /* _PWD_H */
