/* SPDX-License-Identifier: MIT */
/*
 * assert.h: a check that ends the program when it fails.
 *
 * A failed assert says "file:line: function: assertion failed:
 * expression" on stderr and ends the program with EXIT_FAILURE, as
 * abort() does: __assert_fail, in the program's start
 * (sdk/libc/start.zig), has libc.library write the line and leaves the
 * program. With NDEBUG defined an assert is nothing, and its expression
 * is not evaluated.
 *
 * As C asks, this header may be included again with NDEBUG changed, and
 * assert changes with it: so no include guard around the macro.
 */
#ifndef _ASSERT_H
#define _ASSERT_H

#ifdef __cplusplus
extern "C" {
#endif

__attribute__((__noreturn__))
void __assert_fail(const char *expression, const char *file, unsigned int line, const char *function);

#ifdef __cplusplus
}
#endif

#if !defined(__cplusplus) && defined(__STDC_VERSION__) && __STDC_VERSION__ >= 201112L && __STDC_VERSION__ < 202311L
#define static_assert _Static_assert
#endif

#endif /* _ASSERT_H */

#undef assert
#ifdef NDEBUG
#define assert(expression) ((void)0)
#else
#define assert(expression) \
    ((expression) ? (void)0 : __assert_fail(#expression, __FILE__, __LINE__, __func__))
#endif
