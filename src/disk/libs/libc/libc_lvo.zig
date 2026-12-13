// SPDX-License-Identifier: MIT
//! libc.library's jump table: the calls in slot order, and the checks
//! that hold the table to the SDK's contract - the signatures and the
//! documented LVOs at compile time, the slots in the test at the end.
//!
//! A call here is its own vector: each is written with the C calling
//! convention and the opener's base in front, as the SDK's interface
//! calls it, so the table needs no wrappers. `vectors` is made from the
//! SDK's list of LVOs, which the `.fd` orders: a call added there and
//! not in `calls` stops the build.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const vec = exec.vec;
const libc_init = @import("libc_init.zig");

/// libc.library's interface, as the SDK generates it from
/// sdk/fd/libc_lib.fd.
const interface = sdk.interface.libc;
const LVO = interface.LVO;

/// Every call, by its name in the `.fd`.
pub const calls = struct {
    pub const libc_errno = @import("context/libc_errno.zig").libc_errno;
    pub const libc_stream = @import("context/libc_stream.zig").libc_stream;
    pub const libc_arguments = @import("context/libc_arguments.zig").libc_arguments;
    pub const atexit = @import("context/atexit.zig").atexit;
    pub const libc_exit_handlers = @import("context/libc_exit_handlers.zig").libc_exit_handlers;
    pub const libc_complain = @import("context/libc_complain.zig").libc_complain;
    pub const libc_assertion = @import("context/libc_assertion.zig").libc_assertion;
    pub const at_quick_exit = @import("context/at_quick_exit.zig").at_quick_exit;
    pub const libc_quick_exit_handlers = @import("context/libc_quick_exit_handlers.zig").libc_quick_exit_handlers;
    pub const malloc = @import("memory/malloc.zig").malloc;
    pub const calloc = @import("memory/calloc.zig").calloc;
    pub const realloc = @import("memory/realloc.zig").realloc;
    pub const free = @import("memory/free.zig").free;
    pub const aligned_alloc = @import("memory/aligned_alloc.zig").aligned_alloc;
    pub const posix_memalign = @import("memory/posix_memalign.zig").posix_memalign;
    pub const memchr = @import("string/memchr.zig").memchr;
    pub const memcmp = @import("string/memcmp.zig").memcmp;
    pub const strlen = @import("string/strlen.zig").strlen;
    pub const strnlen = @import("string/strnlen.zig").strnlen;
    pub const strcpy = @import("string/strcpy.zig").strcpy;
    pub const strncpy = @import("string/strncpy.zig").strncpy;
    pub const strcat = @import("string/strcat.zig").strcat;
    pub const strncat = @import("string/strncat.zig").strncat;
    pub const strcmp = @import("string/strcmp.zig").strcmp;
    pub const strncmp = @import("string/strncmp.zig").strncmp;
    pub const strchr = @import("string/strchr.zig").strchr;
    pub const strrchr = @import("string/strrchr.zig").strrchr;
    pub const strstr = @import("string/strstr.zig").strstr;
    pub const strspn = @import("string/strspn.zig").strspn;
    pub const strcspn = @import("string/strcspn.zig").strcspn;
    pub const strpbrk = @import("string/strpbrk.zig").strpbrk;
    pub const strtok_r = @import("string/strtok_r.zig").strtok_r;
    pub const strdup = @import("string/strdup.zig").strdup;
    pub const strerror = @import("string/strerror.zig").strerror;
    pub const strtok = @import("string/strtok.zig").strtok;
    pub const strxfrm = @import("string/strxfrm.zig").strxfrm;
    pub const strcasecmp = @import("string/strcasecmp.zig").strcasecmp;
    pub const strncasecmp = @import("string/strncasecmp.zig").strncasecmp;
    pub const strndup = @import("string/strndup.zig").strndup;
    pub const stpcpy = @import("string/stpcpy.zig").stpcpy;
    pub const stpncpy = @import("string/stpncpy.zig").stpncpy;
    pub const memccpy = @import("string/memccpy.zig").memccpy;
    pub const memmem = @import("string/memmem.zig").memmem;
    pub const strcasestr = @import("string/strcasestr.zig").strcasestr;
    pub const strsep = @import("string/strsep.zig").strsep;
    pub const strlcpy = @import("string/strlcpy.zig").strlcpy;
    pub const strlcat = @import("string/strlcat.zig").strlcat;
    pub const strerror_r = @import("string/strerror_r.zig").strerror_r;
    pub const bzero = @import("string/bzero.zig").bzero;
    pub const bcopy = @import("string/bcopy.zig").bcopy;
    pub const bcmp = @import("string/bcmp.zig").bcmp;
    pub const ffs = @import("string/ffs.zig").ffs;
    pub const isalnum = @import("ctype/isalnum.zig").isalnum;
    pub const isalpha = @import("ctype/isalpha.zig").isalpha;
    pub const isblank = @import("ctype/isblank.zig").isblank;
    pub const iscntrl = @import("ctype/iscntrl.zig").iscntrl;
    pub const isdigit = @import("ctype/isdigit.zig").isdigit;
    pub const isgraph = @import("ctype/isgraph.zig").isgraph;
    pub const islower = @import("ctype/islower.zig").islower;
    pub const isprint = @import("ctype/isprint.zig").isprint;
    pub const ispunct = @import("ctype/ispunct.zig").ispunct;
    pub const isspace = @import("ctype/isspace.zig").isspace;
    pub const isupper = @import("ctype/isupper.zig").isupper;
    pub const isxdigit = @import("ctype/isxdigit.zig").isxdigit;
    pub const tolower = @import("ctype/tolower.zig").tolower;
    pub const toupper = @import("ctype/toupper.zig").toupper;
    pub const strtol = @import("stdlib/strtol.zig").strtol;
    pub const strtoul = @import("stdlib/strtoul.zig").strtoul;
    pub const strtod = @import("stdlib/strtod.zig").strtod;
    pub const qsort = @import("stdlib/qsort.zig").qsort;
    pub const bsearch = @import("stdlib/bsearch.zig").bsearch;
    pub const rand = @import("stdlib/rand.zig").rand;
    pub const srand = @import("stdlib/srand.zig").srand;
    pub const getenv = @import("stdlib/getenv.zig").getenv;
    pub const abs = @import("stdlib/abs.zig").abs;
    pub const labs = @import("stdlib/labs.zig").labs;
    pub const div = @import("stdlib/div.zig").div;
    pub const ldiv = @import("stdlib/ldiv.zig").ldiv;
    pub const atoi = @import("stdlib/atoi.zig").atoi;
    pub const atol = @import("stdlib/atol.zig").atol;
    pub const atof = @import("stdlib/atof.zig").atof;
    pub const strtof = @import("stdlib/strtof.zig").strtof;
    pub const strtold = @import("stdlib/strtold.zig").strtold;
    pub const system = @import("stdlib/system.zig").system;
    pub const setenv = @import("stdlib/setenv.zig").setenv;
    pub const unsetenv = @import("stdlib/unsetenv.zig").unsetenv;
    pub const putenv = @import("stdlib/putenv.zig").putenv;
    pub const fopen = @import("stdio/fopen.zig").fopen;
    pub const fclose = @import("stdio/fclose.zig").fclose;
    pub const fflush = @import("stdio/fflush.zig").fflush;
    pub const fread = @import("stdio/fread.zig").fread;
    pub const fwrite = @import("stdio/fwrite.zig").fwrite;
    pub const fgetc = @import("stdio/fgetc.zig").fgetc;
    pub const fgets = @import("stdio/fgets.zig").fgets;
    pub const fputc = @import("stdio/fputc.zig").fputc;
    pub const fputs = @import("stdio/fputs.zig").fputs;
    pub const ungetc = @import("stdio/ungetc.zig").ungetc;
    pub const fseek = @import("stdio/fseek.zig").fseek;
    pub const ftell = @import("stdio/ftell.zig").ftell;
    pub const feof = @import("stdio/feof.zig").feof;
    pub const ferror = @import("stdio/ferror.zig").ferror;
    pub const clearerr = @import("stdio/clearerr.zig").clearerr;
    pub const setvbuf = @import("stdio/setvbuf.zig").setvbuf;
    pub const remove = @import("stdio/remove.zig").remove;
    pub const rename = @import("stdio/rename.zig").rename;
    pub const libc_print_stream = @import("stdio/libc_print_stream.zig").libc_print_stream;
    pub const libc_print_buffer = @import("stdio/libc_print_buffer.zig").libc_print_buffer;
    pub const puts = @import("stdio/puts.zig").puts;
    pub const putchar = @import("stdio/putchar.zig").putchar;
    pub const getchar = @import("stdio/getchar.zig").getchar;
    pub const rewind = @import("stdio/rewind.zig").rewind;
    pub const perror = @import("stdio/perror.zig").perror;
    pub const freopen = @import("stdio/freopen.zig").freopen;
    pub const tmpfile = @import("stdio/tmpfile.zig").tmpfile;
    pub const tmpnam = @import("stdio/tmpnam.zig").tmpnam;
    pub const setbuf = @import("stdio/setbuf.zig").setbuf;
    pub const fgetpos = @import("stdio/fgetpos.zig").fgetpos;
    pub const fsetpos = @import("stdio/fsetpos.zig").fsetpos;
    pub const flockfile = @import("stdio/flockfile.zig").flockfile;
    pub const ftrylockfile = @import("stdio/ftrylockfile.zig").ftrylockfile;
    pub const funlockfile = @import("stdio/funlockfile.zig").funlockfile;
    pub const libc_scan_buffer = @import("stdio/libc_scan_buffer.zig").libc_scan_buffer;
    pub const libc_scan_stream = @import("stdio/libc_scan_stream.zig").libc_scan_stream;
    pub const acos = @import("math/acos.zig").acos;
    pub const acosf = @import("math/acosf.zig").acosf;
    pub const acosl = @import("math/acosl.zig").acosl;
    pub const asin = @import("math/asin.zig").asin;
    pub const asinf = @import("math/asinf.zig").asinf;
    pub const asinl = @import("math/asinl.zig").asinl;
    pub const atan = @import("math/atan.zig").atan;
    pub const atanf = @import("math/atanf.zig").atanf;
    pub const atanl = @import("math/atanl.zig").atanl;
    pub const atan2 = @import("math/atan2.zig").atan2;
    pub const atan2f = @import("math/atan2f.zig").atan2f;
    pub const atan2l = @import("math/atan2l.zig").atan2l;
    pub const cos = @import("math/cos.zig").cos;
    pub const cosf = @import("math/cosf.zig").cosf;
    pub const cosl = @import("math/cosl.zig").cosl;
    pub const sin = @import("math/sin.zig").sin;
    pub const sinf = @import("math/sinf.zig").sinf;
    pub const sinl = @import("math/sinl.zig").sinl;
    pub const tan = @import("math/tan.zig").tan;
    pub const tanf = @import("math/tanf.zig").tanf;
    pub const tanl = @import("math/tanl.zig").tanl;
    pub const acosh = @import("math/acosh.zig").acosh;
    pub const acoshf = @import("math/acoshf.zig").acoshf;
    pub const acoshl = @import("math/acoshl.zig").acoshl;
    pub const asinh = @import("math/asinh.zig").asinh;
    pub const asinhf = @import("math/asinhf.zig").asinhf;
    pub const asinhl = @import("math/asinhl.zig").asinhl;
    pub const atanh = @import("math/atanh.zig").atanh;
    pub const atanhf = @import("math/atanhf.zig").atanhf;
    pub const atanhl = @import("math/atanhl.zig").atanhl;
    pub const cosh = @import("math/cosh.zig").cosh;
    pub const coshf = @import("math/coshf.zig").coshf;
    pub const coshl = @import("math/coshl.zig").coshl;
    pub const sinh = @import("math/sinh.zig").sinh;
    pub const sinhf = @import("math/sinhf.zig").sinhf;
    pub const sinhl = @import("math/sinhl.zig").sinhl;
    pub const tanh = @import("math/tanh.zig").tanh;
    pub const tanhf = @import("math/tanhf.zig").tanhf;
    pub const tanhl = @import("math/tanhl.zig").tanhl;
    pub const exp = @import("math/exp.zig").exp;
    pub const expf = @import("math/expf.zig").expf;
    pub const expl = @import("math/expl.zig").expl;
    pub const exp2 = @import("math/exp2.zig").exp2;
    pub const exp2f = @import("math/exp2f.zig").exp2f;
    pub const exp2l = @import("math/exp2l.zig").exp2l;
    pub const expm1 = @import("math/expm1.zig").expm1;
    pub const expm1f = @import("math/expm1f.zig").expm1f;
    pub const expm1l = @import("math/expm1l.zig").expm1l;
    pub const frexp = @import("math/frexp.zig").frexp;
    pub const frexpf = @import("math/frexpf.zig").frexpf;
    pub const frexpl = @import("math/frexpl.zig").frexpl;
    pub const ilogb = @import("math/ilogb.zig").ilogb;
    pub const ilogbf = @import("math/ilogbf.zig").ilogbf;
    pub const ilogbl = @import("math/ilogbl.zig").ilogbl;
    pub const log = @import("math/log.zig").log;
    pub const logf = @import("math/logf.zig").logf;
    pub const logl = @import("math/logl.zig").logl;
    pub const log10 = @import("math/log10.zig").log10;
    pub const log10f = @import("math/log10f.zig").log10f;
    pub const log10l = @import("math/log10l.zig").log10l;
    pub const log2 = @import("math/log2.zig").log2;
    pub const log2f = @import("math/log2f.zig").log2f;
    pub const log2l = @import("math/log2l.zig").log2l;
    pub const log1p = @import("math/log1p.zig").log1p;
    pub const log1pf = @import("math/log1pf.zig").log1pf;
    pub const log1pl = @import("math/log1pl.zig").log1pl;
    pub const logb = @import("math/logb.zig").logb;
    pub const logbf = @import("math/logbf.zig").logbf;
    pub const logbl = @import("math/logbl.zig").logbl;
    pub const modf = @import("math/modf.zig").modf;
    pub const modff = @import("math/modff.zig").modff;
    pub const modfl = @import("math/modfl.zig").modfl;
    pub const scalbn = @import("math/scalbn.zig").scalbn;
    pub const scalbnf = @import("math/scalbnf.zig").scalbnf;
    pub const scalbnl = @import("math/scalbnl.zig").scalbnl;
    pub const scalbln = @import("math/scalbln.zig").scalbln;
    pub const scalblnf = @import("math/scalblnf.zig").scalblnf;
    pub const scalblnl = @import("math/scalblnl.zig").scalblnl;
    pub const sqrt = @import("math/sqrt.zig").sqrt;
    pub const sqrtf = @import("math/sqrtf.zig").sqrtf;
    pub const sqrtl = @import("math/sqrtl.zig").sqrtl;
    pub const cbrt = @import("math/cbrt.zig").cbrt;
    pub const cbrtf = @import("math/cbrtf.zig").cbrtf;
    pub const cbrtl = @import("math/cbrtl.zig").cbrtl;
    pub const fabs = @import("math/fabs.zig").fabs;
    pub const fabsf = @import("math/fabsf.zig").fabsf;
    pub const fabsl = @import("math/fabsl.zig").fabsl;
    pub const hypot = @import("math/hypot.zig").hypot;
    pub const hypotf = @import("math/hypotf.zig").hypotf;
    pub const hypotl = @import("math/hypotl.zig").hypotl;
    pub const pow = @import("math/pow.zig").pow;
    pub const powf = @import("math/powf.zig").powf;
    pub const powl = @import("math/powl.zig").powl;
    pub const erf = @import("math/erf.zig").erf;
    pub const erff = @import("math/erff.zig").erff;
    pub const erfl = @import("math/erfl.zig").erfl;
    pub const erfc = @import("math/erfc.zig").erfc;
    pub const erfcf = @import("math/erfcf.zig").erfcf;
    pub const erfcl = @import("math/erfcl.zig").erfcl;
    pub const lgamma = @import("math/lgamma.zig").lgamma;
    pub const lgammaf = @import("math/lgammaf.zig").lgammaf;
    pub const lgammal = @import("math/lgammal.zig").lgammal;
    pub const tgamma = @import("math/tgamma.zig").tgamma;
    pub const tgammaf = @import("math/tgammaf.zig").tgammaf;
    pub const tgammal = @import("math/tgammal.zig").tgammal;
    pub const ceil = @import("math/ceil.zig").ceil;
    pub const ceilf = @import("math/ceilf.zig").ceilf;
    pub const ceill = @import("math/ceill.zig").ceill;
    pub const floor = @import("math/floor.zig").floor;
    pub const floorf = @import("math/floorf.zig").floorf;
    pub const floorl = @import("math/floorl.zig").floorl;
    pub const trunc = @import("math/trunc.zig").trunc;
    pub const truncf = @import("math/truncf.zig").truncf;
    pub const truncl = @import("math/truncl.zig").truncl;
    pub const round = @import("math/round.zig").round;
    pub const roundf = @import("math/roundf.zig").roundf;
    pub const roundl = @import("math/roundl.zig").roundl;
    pub const rint = @import("math/rint.zig").rint;
    pub const rintf = @import("math/rintf.zig").rintf;
    pub const rintl = @import("math/rintl.zig").rintl;
    pub const lrint = @import("math/lrint.zig").lrint;
    pub const lrintf = @import("math/lrintf.zig").lrintf;
    pub const lrintl = @import("math/lrintl.zig").lrintl;
    pub const lround = @import("math/lround.zig").lround;
    pub const lroundf = @import("math/lroundf.zig").lroundf;
    pub const lroundl = @import("math/lroundl.zig").lroundl;
    pub const fmod = @import("math/fmod.zig").fmod;
    pub const fmodf = @import("math/fmodf.zig").fmodf;
    pub const fmodl = @import("math/fmodl.zig").fmodl;
    pub const remainder = @import("math/remainder.zig").remainder;
    pub const remainderf = @import("math/remainderf.zig").remainderf;
    pub const remainderl = @import("math/remainderl.zig").remainderl;
    pub const remquo = @import("math/remquo.zig").remquo;
    pub const remquof = @import("math/remquof.zig").remquof;
    pub const remquol = @import("math/remquol.zig").remquol;
    pub const copysign = @import("math/copysign.zig").copysign;
    pub const copysignf = @import("math/copysignf.zig").copysignf;
    pub const copysignl = @import("math/copysignl.zig").copysignl;
    pub const nan = @import("math/nan.zig").nan;
    pub const nanf = @import("math/nanf.zig").nanf;
    pub const nanl = @import("math/nanl.zig").nanl;
    pub const nextafter = @import("math/nextafter.zig").nextafter;
    pub const nextafterf = @import("math/nextafterf.zig").nextafterf;
    pub const nextafterl = @import("math/nextafterl.zig").nextafterl;
    pub const nexttoward = @import("math/nexttoward.zig").nexttoward;
    pub const nexttowardf = @import("math/nexttowardf.zig").nexttowardf;
    pub const fdim = @import("math/fdim.zig").fdim;
    pub const fdimf = @import("math/fdimf.zig").fdimf;
    pub const fdiml = @import("math/fdiml.zig").fdiml;
    pub const fmax = @import("math/fmax.zig").fmax;
    pub const fmaxf = @import("math/fmaxf.zig").fmaxf;
    pub const fmaxl = @import("math/fmaxl.zig").fmaxl;
    pub const fmin = @import("math/fmin.zig").fmin;
    pub const fminf = @import("math/fminf.zig").fminf;
    pub const fminl = @import("math/fminl.zig").fminl;
    pub const fma = @import("math/fma.zig").fma;
    pub const fmaf = @import("math/fmaf.zig").fmaf;
    pub const fmal = @import("math/fmal.zig").fmal;
    pub const time = @import("time/time.zig").time;
    pub const clock = @import("time/clock.zig").clock;
    pub const difftime = @import("time/difftime.zig").difftime;
    pub const mktime = @import("time/mktime.zig").mktime;
    pub const gmtime = @import("time/gmtime.zig").gmtime;
    pub const localtime = @import("time/localtime.zig").localtime;
    pub const gmtime_r = @import("time/gmtime_r.zig").gmtime_r;
    pub const localtime_r = @import("time/localtime_r.zig").localtime_r;
    pub const asctime = @import("time/asctime.zig").asctime;
    pub const ctime = @import("time/ctime.zig").ctime;
    pub const asctime_r = @import("time/asctime_r.zig").asctime_r;
    pub const ctime_r = @import("time/ctime_r.zig").ctime_r;
    pub const strftime = @import("time/strftime.zig").strftime;
    pub const timegm = @import("time/timegm.zig").timegm;
    pub const tzset = @import("time/tzset.zig").tzset;
    pub const timespec_get = @import("time/timespec_get.zig").timespec_get;
    pub const clock_gettime = @import("time/clock_gettime.zig").clock_gettime;
    pub const clock_getres = @import("time/clock_getres.zig").clock_getres;
    pub const nanosleep = @import("time/nanosleep.zig").nanosleep;
    pub const gettimeofday = @import("time/gettimeofday.zig").gettimeofday;
    pub const libc_timezone = @import("time/libc_timezone.zig").libc_timezone;
    pub const setlocale = @import("locale/setlocale.zig").setlocale;
    pub const localeconv = @import("locale/localeconv.zig").localeconv;
    pub const signal = @import("signal/signal.zig").signal;
    pub const raise = @import("signal/raise.zig").raise;
    pub const libc_way_out = @import("signal/libc_way_out.zig").libc_way_out;
    pub const mblen = @import("wchar/mblen.zig").mblen;
    pub const mbtowc = @import("wchar/mbtowc.zig").mbtowc;
    pub const wctomb = @import("wchar/wctomb.zig").wctomb;
    pub const mbstowcs = @import("wchar/mbstowcs.zig").mbstowcs;
    pub const wcstombs = @import("wchar/wcstombs.zig").wcstombs;
    pub const btowc = @import("wchar/btowc.zig").btowc;
    pub const wctob = @import("wchar/wctob.zig").wctob;
    pub const mbsinit = @import("wchar/mbsinit.zig").mbsinit;
    pub const mbrlen = @import("wchar/mbrlen.zig").mbrlen;
    pub const mbrtowc = @import("wchar/mbrtowc.zig").mbrtowc;
    pub const wcrtomb = @import("wchar/wcrtomb.zig").wcrtomb;
    pub const mbsrtowcs = @import("wchar/mbsrtowcs.zig").mbsrtowcs;
    pub const wcsrtombs = @import("wchar/wcsrtombs.zig").wcsrtombs;
    pub const wcslen = @import("wchar/wcslen.zig").wcslen;
    pub const wcscpy = @import("wchar/wcscpy.zig").wcscpy;
    pub const wcsncpy = @import("wchar/wcsncpy.zig").wcsncpy;
    pub const wcscat = @import("wchar/wcscat.zig").wcscat;
    pub const wcsncat = @import("wchar/wcsncat.zig").wcsncat;
    pub const wcscmp = @import("wchar/wcscmp.zig").wcscmp;
    pub const wcsncmp = @import("wchar/wcsncmp.zig").wcsncmp;
    pub const wcsxfrm = @import("wchar/wcsxfrm.zig").wcsxfrm;
    pub const wcschr = @import("wchar/wcschr.zig").wcschr;
    pub const wcsrchr = @import("wchar/wcsrchr.zig").wcsrchr;
    pub const wcsstr = @import("wchar/wcsstr.zig").wcsstr;
    pub const wcsspn = @import("wchar/wcsspn.zig").wcsspn;
    pub const wcscspn = @import("wchar/wcscspn.zig").wcscspn;
    pub const wcspbrk = @import("wchar/wcspbrk.zig").wcspbrk;
    pub const wcstok = @import("wchar/wcstok.zig").wcstok;
    pub const wmemchr = @import("wchar/wmemchr.zig").wmemchr;
    pub const wmemcmp = @import("wchar/wmemcmp.zig").wmemcmp;
    pub const wmemcpy = @import("wchar/wmemcpy.zig").wmemcpy;
    pub const wmemmove = @import("wchar/wmemmove.zig").wmemmove;
    pub const wmemset = @import("wchar/wmemset.zig").wmemset;
    pub const wcstol = @import("wchar/wcstol.zig").wcstol;
    pub const wcstoul = @import("wchar/wcstoul.zig").wcstoul;
    pub const wcstod = @import("wchar/wcstod.zig").wcstod;
    pub const wcstof = @import("wchar/wcstof.zig").wcstof;
    pub const wcstold = @import("wchar/wcstold.zig").wcstold;
    pub const fgetwc = @import("wchar/fgetwc.zig").fgetwc;
    pub const getwchar = @import("wchar/getwchar.zig").getwchar;
    pub const fputwc = @import("wchar/fputwc.zig").fputwc;
    pub const putwchar = @import("wchar/putwchar.zig").putwchar;
    pub const fgetws = @import("wchar/fgetws.zig").fgetws;
    pub const fputws = @import("wchar/fputws.zig").fputws;
    pub const ungetwc = @import("wchar/ungetwc.zig").ungetwc;
    pub const fwide = @import("wchar/fwide.zig").fwide;
    pub const iswalnum = @import("wctype/iswalnum.zig").iswalnum;
    pub const iswalpha = @import("wctype/iswalpha.zig").iswalpha;
    pub const iswblank = @import("wctype/iswblank.zig").iswblank;
    pub const iswcntrl = @import("wctype/iswcntrl.zig").iswcntrl;
    pub const iswdigit = @import("wctype/iswdigit.zig").iswdigit;
    pub const iswgraph = @import("wctype/iswgraph.zig").iswgraph;
    pub const iswlower = @import("wctype/iswlower.zig").iswlower;
    pub const iswprint = @import("wctype/iswprint.zig").iswprint;
    pub const iswpunct = @import("wctype/iswpunct.zig").iswpunct;
    pub const iswspace = @import("wctype/iswspace.zig").iswspace;
    pub const iswupper = @import("wctype/iswupper.zig").iswupper;
    pub const iswxdigit = @import("wctype/iswxdigit.zig").iswxdigit;
    pub const towlower = @import("wctype/towlower.zig").towlower;
    pub const towupper = @import("wctype/towupper.zig").towupper;
    pub const wctype = @import("wctype/wctype.zig").wctype;
    pub const iswctype = @import("wctype/iswctype.zig").iswctype;
    pub const wctrans = @import("wctype/wctrans.zig").wctrans;
    pub const towctrans = @import("wctype/towctrans.zig").towctrans;
    pub const libc_posix_paths = @import("posix/libc_posix_paths.zig").libc_posix_paths;
    pub const libc_open = @import("posix/libc_open.zig").libc_open;
    pub const creat = @import("posix/creat.zig").creat;
    pub const close = @import("posix/close.zig").close;
    pub const read = @import("posix/read.zig").read;
    pub const write = @import("posix/write.zig").write;
    pub const lseek = @import("posix/lseek.zig").lseek;
    pub const pread = @import("posix/pread.zig").pread;
    pub const pwrite = @import("posix/pwrite.zig").pwrite;
    pub const dup = @import("posix/dup.zig").dup;
    pub const dup2 = @import("posix/dup2.zig").dup2;
    pub const libc_fcntl = @import("posix/libc_fcntl.zig").libc_fcntl;
    pub const isatty = @import("posix/isatty.zig").isatty;
    pub const fsync = @import("posix/fsync.zig").fsync;
    pub const ftruncate = @import("posix/ftruncate.zig").ftruncate;
    pub const truncate = @import("posix/truncate.zig").truncate;
    pub const fileno = @import("posix/fileno.zig").fileno;
    pub const fdopen = @import("posix/fdopen.zig").fdopen;
    pub const access = @import("posix/access.zig").access;
    pub const unlink = @import("posix/unlink.zig").unlink;
    pub const rmdir = @import("posix/rmdir.zig").rmdir;
    pub const mkdir = @import("posix/mkdir.zig").mkdir;
    pub const chdir = @import("posix/chdir.zig").chdir;
    pub const fchdir = @import("posix/fchdir.zig").fchdir;
    pub const getcwd = @import("posix/getcwd.zig").getcwd;
    pub const link = @import("posix/link.zig").link;
    pub const symlink = @import("posix/symlink.zig").symlink;
    pub const readlink = @import("posix/readlink.zig").readlink;
    pub const stat = @import("posix/stat.zig").stat;
    pub const fstat = @import("posix/fstat.zig").fstat;
    pub const chmod = @import("posix/chmod.zig").chmod;
    pub const fchmod = @import("posix/fchmod.zig").fchmod;
    pub const umask = @import("posix/umask.zig").umask;
    pub const utime = @import("posix/utime.zig").utime;
    pub const utimes = @import("posix/utimes.zig").utimes;
    pub const opendir = @import("posix/opendir.zig").opendir;
    pub const readdir = @import("posix/readdir.zig").readdir;
    pub const rewinddir = @import("posix/rewinddir.zig").rewinddir;
    pub const closedir = @import("posix/closedir.zig").closedir;
    pub const dirfd = @import("posix/dirfd.zig").dirfd;
    pub const mkstemp = @import("posix/mkstemp.zig").mkstemp;
    pub const realpath = @import("posix/realpath.zig").realpath;
    pub const getpwuid = @import("posix/getpwuid.zig").getpwuid;
    pub const getpwnam = @import("posix/getpwnam.zig").getpwnam;
    pub const getpid = @import("posix/getpid.zig").getpid;
    pub const getuid = @import("posix/getuid.zig").getuid;
    pub const sleep = @import("posix/sleep.zig").sleep;
    pub const usleep = @import("posix/usleep.zig").usleep;
    pub const sysconf = @import("posix/sysconf.zig").sysconf;
    pub const chown = @import("posix/chown.zig").chown;
    pub const fchown = @import("posix/fchown.zig").fchown;
    pub const socket = @import("socket/socket.zig").socket;
    pub const connect = @import("socket/connect.zig").connect;
    pub const bind = @import("socket/bind.zig").bind;
    pub const listen = @import("socket/listen.zig").listen;
    pub const accept = @import("socket/accept.zig").accept;
    pub const send = @import("socket/send.zig").send;
    pub const recv = @import("socket/recv.zig").recv;
    pub const sendto = @import("socket/sendto.zig").sendto;
    pub const recvfrom = @import("socket/recvfrom.zig").recvfrom;
    pub const shutdown = @import("socket/shutdown.zig").shutdown;
    pub const getsockopt = @import("socket/getsockopt.zig").getsockopt;
    pub const setsockopt = @import("socket/setsockopt.zig").setsockopt;
    pub const getsockname = @import("socket/getsockname.zig").getsockname;
    pub const getpeername = @import("socket/getpeername.zig").getpeername;
    pub const htonl = @import("socket/htonl.zig").htonl;
    pub const htons = @import("socket/htons.zig").htons;
    pub const inet_pton = @import("socket/inet_pton.zig").inet_pton;
    pub const inet_ntop = @import("socket/inet_ntop.zig").inet_ntop;
    pub const inet_addr = @import("socket/inet_addr.zig").inet_addr;
    pub const libc_inet_ntoa = @import("socket/libc_inet_ntoa.zig").libc_inet_ntoa;
    pub const getaddrinfo = @import("socket/getaddrinfo.zig").getaddrinfo;
    pub const freeaddrinfo = @import("socket/freeaddrinfo.zig").freeaddrinfo;
    pub const gai_strerror = @import("socket/gai_strerror.zig").gai_strerror;
    pub const getnameinfo = @import("socket/getnameinfo.zig").getnameinfo;
    pub const gethostbyname = @import("socket/gethostbyname.zig").gethostbyname;
    pub const libc_h_errno = @import("socket/libc_h_errno.zig").libc_h_errno;
    pub const gethostname = @import("socket/gethostname.zig").gethostname;
    pub const select = @import("socket/select.zig").select;
    pub const poll = @import("socket/poll.zig").poll;
    pub const libc_ioctl = @import("socket/libc_ioctl.zig").libc_ioctl;
    pub const getrusage = @import("time/getrusage.zig").getrusage;
};

/// The files whose call carries its contract, above `pub fn <name>`.
const contract_files = [_][]const u8{
    @embedFile("context/libc_errno.zig"),
    @embedFile("context/libc_stream.zig"),
    @embedFile("context/libc_arguments.zig"),
    @embedFile("context/atexit.zig"),
    @embedFile("context/libc_exit_handlers.zig"),
    @embedFile("context/libc_complain.zig"),
    @embedFile("context/libc_assertion.zig"),
    @embedFile("context/at_quick_exit.zig"),
    @embedFile("context/libc_quick_exit_handlers.zig"),
    @embedFile("memory/malloc.zig"),
    @embedFile("memory/calloc.zig"),
    @embedFile("memory/realloc.zig"),
    @embedFile("memory/free.zig"),
    @embedFile("memory/aligned_alloc.zig"),
    @embedFile("memory/posix_memalign.zig"),
    @embedFile("string/memchr.zig"),
    @embedFile("string/memcmp.zig"),
    @embedFile("string/strlen.zig"),
    @embedFile("string/strnlen.zig"),
    @embedFile("string/strcpy.zig"),
    @embedFile("string/strncpy.zig"),
    @embedFile("string/strcat.zig"),
    @embedFile("string/strncat.zig"),
    @embedFile("string/strcmp.zig"),
    @embedFile("string/strncmp.zig"),
    @embedFile("string/strchr.zig"),
    @embedFile("string/strrchr.zig"),
    @embedFile("string/strstr.zig"),
    @embedFile("string/strspn.zig"),
    @embedFile("string/strcspn.zig"),
    @embedFile("string/strpbrk.zig"),
    @embedFile("string/strtok_r.zig"),
    @embedFile("string/strdup.zig"),
    @embedFile("string/strerror.zig"),
    @embedFile("string/strtok.zig"),
    @embedFile("string/strxfrm.zig"),
    @embedFile("string/strcasecmp.zig"),
    @embedFile("string/strncasecmp.zig"),
    @embedFile("string/strndup.zig"),
    @embedFile("string/stpcpy.zig"),
    @embedFile("string/stpncpy.zig"),
    @embedFile("string/memccpy.zig"),
    @embedFile("string/memmem.zig"),
    @embedFile("string/strcasestr.zig"),
    @embedFile("string/strsep.zig"),
    @embedFile("string/strlcpy.zig"),
    @embedFile("string/strlcat.zig"),
    @embedFile("string/strerror_r.zig"),
    @embedFile("string/bzero.zig"),
    @embedFile("string/bcopy.zig"),
    @embedFile("string/bcmp.zig"),
    @embedFile("string/ffs.zig"),
    @embedFile("ctype/isalnum.zig"),
    @embedFile("ctype/isalpha.zig"),
    @embedFile("ctype/isblank.zig"),
    @embedFile("ctype/iscntrl.zig"),
    @embedFile("ctype/isdigit.zig"),
    @embedFile("ctype/isgraph.zig"),
    @embedFile("ctype/islower.zig"),
    @embedFile("ctype/isprint.zig"),
    @embedFile("ctype/ispunct.zig"),
    @embedFile("ctype/isspace.zig"),
    @embedFile("ctype/isupper.zig"),
    @embedFile("ctype/isxdigit.zig"),
    @embedFile("ctype/tolower.zig"),
    @embedFile("ctype/toupper.zig"),
    @embedFile("stdlib/strtol.zig"),
    @embedFile("stdlib/strtoul.zig"),
    @embedFile("stdlib/strtod.zig"),
    @embedFile("stdlib/qsort.zig"),
    @embedFile("stdlib/bsearch.zig"),
    @embedFile("stdlib/rand.zig"),
    @embedFile("stdlib/srand.zig"),
    @embedFile("stdlib/getenv.zig"),
    @embedFile("stdlib/abs.zig"),
    @embedFile("stdlib/labs.zig"),
    @embedFile("stdlib/div.zig"),
    @embedFile("stdlib/ldiv.zig"),
    @embedFile("stdlib/atoi.zig"),
    @embedFile("stdlib/atol.zig"),
    @embedFile("stdlib/atof.zig"),
    @embedFile("stdlib/strtof.zig"),
    @embedFile("stdlib/strtold.zig"),
    @embedFile("stdlib/system.zig"),
    @embedFile("stdlib/setenv.zig"),
    @embedFile("stdlib/unsetenv.zig"),
    @embedFile("stdlib/putenv.zig"),
    @embedFile("stdio/fopen.zig"),
    @embedFile("stdio/fclose.zig"),
    @embedFile("stdio/fflush.zig"),
    @embedFile("stdio/fread.zig"),
    @embedFile("stdio/fwrite.zig"),
    @embedFile("stdio/fgetc.zig"),
    @embedFile("stdio/fgets.zig"),
    @embedFile("stdio/fputc.zig"),
    @embedFile("stdio/fputs.zig"),
    @embedFile("stdio/ungetc.zig"),
    @embedFile("stdio/fseek.zig"),
    @embedFile("stdio/ftell.zig"),
    @embedFile("stdio/feof.zig"),
    @embedFile("stdio/ferror.zig"),
    @embedFile("stdio/clearerr.zig"),
    @embedFile("stdio/setvbuf.zig"),
    @embedFile("stdio/remove.zig"),
    @embedFile("stdio/rename.zig"),
    @embedFile("stdio/libc_print_stream.zig"),
    @embedFile("stdio/libc_print_buffer.zig"),
    @embedFile("stdio/puts.zig"),
    @embedFile("stdio/putchar.zig"),
    @embedFile("stdio/getchar.zig"),
    @embedFile("stdio/rewind.zig"),
    @embedFile("stdio/perror.zig"),
    @embedFile("stdio/freopen.zig"),
    @embedFile("stdio/tmpfile.zig"),
    @embedFile("stdio/tmpnam.zig"),
    @embedFile("stdio/setbuf.zig"),
    @embedFile("stdio/fgetpos.zig"),
    @embedFile("stdio/fsetpos.zig"),
    @embedFile("stdio/flockfile.zig"),
    @embedFile("stdio/ftrylockfile.zig"),
    @embedFile("stdio/funlockfile.zig"),
    @embedFile("stdio/libc_scan_buffer.zig"),
    @embedFile("stdio/libc_scan_stream.zig"),
    @embedFile("math/acos.zig"),
    @embedFile("math/acosf.zig"),
    @embedFile("math/acosl.zig"),
    @embedFile("math/asin.zig"),
    @embedFile("math/asinf.zig"),
    @embedFile("math/asinl.zig"),
    @embedFile("math/atan.zig"),
    @embedFile("math/atanf.zig"),
    @embedFile("math/atanl.zig"),
    @embedFile("math/atan2.zig"),
    @embedFile("math/atan2f.zig"),
    @embedFile("math/atan2l.zig"),
    @embedFile("math/cos.zig"),
    @embedFile("math/cosf.zig"),
    @embedFile("math/cosl.zig"),
    @embedFile("math/sin.zig"),
    @embedFile("math/sinf.zig"),
    @embedFile("math/sinl.zig"),
    @embedFile("math/tan.zig"),
    @embedFile("math/tanf.zig"),
    @embedFile("math/tanl.zig"),
    @embedFile("math/acosh.zig"),
    @embedFile("math/acoshf.zig"),
    @embedFile("math/acoshl.zig"),
    @embedFile("math/asinh.zig"),
    @embedFile("math/asinhf.zig"),
    @embedFile("math/asinhl.zig"),
    @embedFile("math/atanh.zig"),
    @embedFile("math/atanhf.zig"),
    @embedFile("math/atanhl.zig"),
    @embedFile("math/cosh.zig"),
    @embedFile("math/coshf.zig"),
    @embedFile("math/coshl.zig"),
    @embedFile("math/sinh.zig"),
    @embedFile("math/sinhf.zig"),
    @embedFile("math/sinhl.zig"),
    @embedFile("math/tanh.zig"),
    @embedFile("math/tanhf.zig"),
    @embedFile("math/tanhl.zig"),
    @embedFile("math/exp.zig"),
    @embedFile("math/expf.zig"),
    @embedFile("math/expl.zig"),
    @embedFile("math/exp2.zig"),
    @embedFile("math/exp2f.zig"),
    @embedFile("math/exp2l.zig"),
    @embedFile("math/expm1.zig"),
    @embedFile("math/expm1f.zig"),
    @embedFile("math/expm1l.zig"),
    @embedFile("math/frexp.zig"),
    @embedFile("math/frexpf.zig"),
    @embedFile("math/frexpl.zig"),
    @embedFile("math/ilogb.zig"),
    @embedFile("math/ilogbf.zig"),
    @embedFile("math/ilogbl.zig"),
    @embedFile("math/log.zig"),
    @embedFile("math/logf.zig"),
    @embedFile("math/logl.zig"),
    @embedFile("math/log10.zig"),
    @embedFile("math/log10f.zig"),
    @embedFile("math/log10l.zig"),
    @embedFile("math/log2.zig"),
    @embedFile("math/log2f.zig"),
    @embedFile("math/log2l.zig"),
    @embedFile("math/log1p.zig"),
    @embedFile("math/log1pf.zig"),
    @embedFile("math/log1pl.zig"),
    @embedFile("math/logb.zig"),
    @embedFile("math/logbf.zig"),
    @embedFile("math/logbl.zig"),
    @embedFile("math/modf.zig"),
    @embedFile("math/modff.zig"),
    @embedFile("math/modfl.zig"),
    @embedFile("math/scalbn.zig"),
    @embedFile("math/scalbnf.zig"),
    @embedFile("math/scalbnl.zig"),
    @embedFile("math/scalbln.zig"),
    @embedFile("math/scalblnf.zig"),
    @embedFile("math/scalblnl.zig"),
    @embedFile("math/sqrt.zig"),
    @embedFile("math/sqrtf.zig"),
    @embedFile("math/sqrtl.zig"),
    @embedFile("math/cbrt.zig"),
    @embedFile("math/cbrtf.zig"),
    @embedFile("math/cbrtl.zig"),
    @embedFile("math/fabs.zig"),
    @embedFile("math/fabsf.zig"),
    @embedFile("math/fabsl.zig"),
    @embedFile("math/hypot.zig"),
    @embedFile("math/hypotf.zig"),
    @embedFile("math/hypotl.zig"),
    @embedFile("math/pow.zig"),
    @embedFile("math/powf.zig"),
    @embedFile("math/powl.zig"),
    @embedFile("math/erf.zig"),
    @embedFile("math/erff.zig"),
    @embedFile("math/erfl.zig"),
    @embedFile("math/erfc.zig"),
    @embedFile("math/erfcf.zig"),
    @embedFile("math/erfcl.zig"),
    @embedFile("math/lgamma.zig"),
    @embedFile("math/lgammaf.zig"),
    @embedFile("math/lgammal.zig"),
    @embedFile("math/tgamma.zig"),
    @embedFile("math/tgammaf.zig"),
    @embedFile("math/tgammal.zig"),
    @embedFile("math/ceil.zig"),
    @embedFile("math/ceilf.zig"),
    @embedFile("math/ceill.zig"),
    @embedFile("math/floor.zig"),
    @embedFile("math/floorf.zig"),
    @embedFile("math/floorl.zig"),
    @embedFile("math/trunc.zig"),
    @embedFile("math/truncf.zig"),
    @embedFile("math/truncl.zig"),
    @embedFile("math/round.zig"),
    @embedFile("math/roundf.zig"),
    @embedFile("math/roundl.zig"),
    @embedFile("math/rint.zig"),
    @embedFile("math/rintf.zig"),
    @embedFile("math/rintl.zig"),
    @embedFile("math/lrint.zig"),
    @embedFile("math/lrintf.zig"),
    @embedFile("math/lrintl.zig"),
    @embedFile("math/lround.zig"),
    @embedFile("math/lroundf.zig"),
    @embedFile("math/lroundl.zig"),
    @embedFile("math/fmod.zig"),
    @embedFile("math/fmodf.zig"),
    @embedFile("math/fmodl.zig"),
    @embedFile("math/remainder.zig"),
    @embedFile("math/remainderf.zig"),
    @embedFile("math/remainderl.zig"),
    @embedFile("math/remquo.zig"),
    @embedFile("math/remquof.zig"),
    @embedFile("math/remquol.zig"),
    @embedFile("math/copysign.zig"),
    @embedFile("math/copysignf.zig"),
    @embedFile("math/copysignl.zig"),
    @embedFile("math/nan.zig"),
    @embedFile("math/nanf.zig"),
    @embedFile("math/nanl.zig"),
    @embedFile("math/nextafter.zig"),
    @embedFile("math/nextafterf.zig"),
    @embedFile("math/nextafterl.zig"),
    @embedFile("math/nexttoward.zig"),
    @embedFile("math/nexttowardf.zig"),
    @embedFile("math/fdim.zig"),
    @embedFile("math/fdimf.zig"),
    @embedFile("math/fdiml.zig"),
    @embedFile("math/fmax.zig"),
    @embedFile("math/fmaxf.zig"),
    @embedFile("math/fmaxl.zig"),
    @embedFile("math/fmin.zig"),
    @embedFile("math/fminf.zig"),
    @embedFile("math/fminl.zig"),
    @embedFile("math/fma.zig"),
    @embedFile("math/fmaf.zig"),
    @embedFile("math/fmal.zig"),
    @embedFile("time/time.zig"),
    @embedFile("time/clock.zig"),
    @embedFile("time/difftime.zig"),
    @embedFile("time/mktime.zig"),
    @embedFile("time/gmtime.zig"),
    @embedFile("time/localtime.zig"),
    @embedFile("time/gmtime_r.zig"),
    @embedFile("time/localtime_r.zig"),
    @embedFile("time/asctime.zig"),
    @embedFile("time/ctime.zig"),
    @embedFile("time/asctime_r.zig"),
    @embedFile("time/ctime_r.zig"),
    @embedFile("time/strftime.zig"),
    @embedFile("time/timegm.zig"),
    @embedFile("time/tzset.zig"),
    @embedFile("time/timespec_get.zig"),
    @embedFile("time/clock_gettime.zig"),
    @embedFile("time/clock_getres.zig"),
    @embedFile("time/nanosleep.zig"),
    @embedFile("time/gettimeofday.zig"),
    @embedFile("time/libc_timezone.zig"),
    @embedFile("locale/setlocale.zig"),
    @embedFile("locale/localeconv.zig"),
    @embedFile("signal/signal.zig"),
    @embedFile("signal/raise.zig"),
    @embedFile("signal/libc_way_out.zig"),
    @embedFile("wchar/mblen.zig"),
    @embedFile("wchar/mbtowc.zig"),
    @embedFile("wchar/wctomb.zig"),
    @embedFile("wchar/mbstowcs.zig"),
    @embedFile("wchar/wcstombs.zig"),
    @embedFile("wchar/btowc.zig"),
    @embedFile("wchar/wctob.zig"),
    @embedFile("wchar/mbsinit.zig"),
    @embedFile("wchar/mbrlen.zig"),
    @embedFile("wchar/mbrtowc.zig"),
    @embedFile("wchar/wcrtomb.zig"),
    @embedFile("wchar/mbsrtowcs.zig"),
    @embedFile("wchar/wcsrtombs.zig"),
    @embedFile("wchar/wcslen.zig"),
    @embedFile("wchar/wcscpy.zig"),
    @embedFile("wchar/wcsncpy.zig"),
    @embedFile("wchar/wcscat.zig"),
    @embedFile("wchar/wcsncat.zig"),
    @embedFile("wchar/wcscmp.zig"),
    @embedFile("wchar/wcsncmp.zig"),
    @embedFile("wchar/wcsxfrm.zig"),
    @embedFile("wchar/wcschr.zig"),
    @embedFile("wchar/wcsrchr.zig"),
    @embedFile("wchar/wcsstr.zig"),
    @embedFile("wchar/wcsspn.zig"),
    @embedFile("wchar/wcscspn.zig"),
    @embedFile("wchar/wcspbrk.zig"),
    @embedFile("wchar/wcstok.zig"),
    @embedFile("wchar/wmemchr.zig"),
    @embedFile("wchar/wmemcmp.zig"),
    @embedFile("wchar/wmemcpy.zig"),
    @embedFile("wchar/wmemmove.zig"),
    @embedFile("wchar/wmemset.zig"),
    @embedFile("wchar/wcstol.zig"),
    @embedFile("wchar/wcstoul.zig"),
    @embedFile("wchar/wcstod.zig"),
    @embedFile("wchar/wcstof.zig"),
    @embedFile("wchar/wcstold.zig"),
    @embedFile("wchar/fgetwc.zig"),
    @embedFile("wchar/getwchar.zig"),
    @embedFile("wchar/fputwc.zig"),
    @embedFile("wchar/putwchar.zig"),
    @embedFile("wchar/fgetws.zig"),
    @embedFile("wchar/fputws.zig"),
    @embedFile("wchar/ungetwc.zig"),
    @embedFile("wchar/fwide.zig"),
    @embedFile("wctype/iswalnum.zig"),
    @embedFile("wctype/iswalpha.zig"),
    @embedFile("wctype/iswblank.zig"),
    @embedFile("wctype/iswcntrl.zig"),
    @embedFile("wctype/iswdigit.zig"),
    @embedFile("wctype/iswgraph.zig"),
    @embedFile("wctype/iswlower.zig"),
    @embedFile("wctype/iswprint.zig"),
    @embedFile("wctype/iswpunct.zig"),
    @embedFile("wctype/iswspace.zig"),
    @embedFile("wctype/iswupper.zig"),
    @embedFile("wctype/iswxdigit.zig"),
    @embedFile("wctype/towlower.zig"),
    @embedFile("wctype/towupper.zig"),
    @embedFile("wctype/wctype.zig"),
    @embedFile("wctype/iswctype.zig"),
    @embedFile("wctype/wctrans.zig"),
    @embedFile("wctype/towctrans.zig"),
    @embedFile("posix/libc_posix_paths.zig"),
    @embedFile("posix/libc_open.zig"),
    @embedFile("posix/creat.zig"),
    @embedFile("posix/close.zig"),
    @embedFile("posix/read.zig"),
    @embedFile("posix/write.zig"),
    @embedFile("posix/lseek.zig"),
    @embedFile("posix/pread.zig"),
    @embedFile("posix/pwrite.zig"),
    @embedFile("posix/dup.zig"),
    @embedFile("posix/dup2.zig"),
    @embedFile("posix/libc_fcntl.zig"),
    @embedFile("posix/isatty.zig"),
    @embedFile("posix/fsync.zig"),
    @embedFile("posix/ftruncate.zig"),
    @embedFile("posix/truncate.zig"),
    @embedFile("posix/fileno.zig"),
    @embedFile("posix/fdopen.zig"),
    @embedFile("posix/access.zig"),
    @embedFile("posix/unlink.zig"),
    @embedFile("posix/rmdir.zig"),
    @embedFile("posix/mkdir.zig"),
    @embedFile("posix/chdir.zig"),
    @embedFile("posix/fchdir.zig"),
    @embedFile("posix/getcwd.zig"),
    @embedFile("posix/link.zig"),
    @embedFile("posix/symlink.zig"),
    @embedFile("posix/readlink.zig"),
    @embedFile("posix/stat.zig"),
    @embedFile("posix/fstat.zig"),
    @embedFile("posix/chmod.zig"),
    @embedFile("posix/fchmod.zig"),
    @embedFile("posix/umask.zig"),
    @embedFile("posix/utime.zig"),
    @embedFile("posix/utimes.zig"),
    @embedFile("posix/opendir.zig"),
    @embedFile("posix/readdir.zig"),
    @embedFile("posix/rewinddir.zig"),
    @embedFile("posix/closedir.zig"),
    @embedFile("posix/dirfd.zig"),
    @embedFile("posix/mkstemp.zig"),
    @embedFile("posix/realpath.zig"),
    @embedFile("posix/getpwuid.zig"),
    @embedFile("posix/getpwnam.zig"),
    @embedFile("posix/getpid.zig"),
    @embedFile("posix/getuid.zig"),
    @embedFile("posix/sleep.zig"),
    @embedFile("posix/usleep.zig"),
    @embedFile("posix/sysconf.zig"),
    @embedFile("posix/chown.zig"),
    @embedFile("posix/fchown.zig"),
    @embedFile("socket/socket.zig"),
    @embedFile("socket/connect.zig"),
    @embedFile("socket/bind.zig"),
    @embedFile("socket/listen.zig"),
    @embedFile("socket/accept.zig"),
    @embedFile("socket/send.zig"),
    @embedFile("socket/recv.zig"),
    @embedFile("socket/sendto.zig"),
    @embedFile("socket/recvfrom.zig"),
    @embedFile("socket/shutdown.zig"),
    @embedFile("socket/getsockopt.zig"),
    @embedFile("socket/setsockopt.zig"),
    @embedFile("socket/getsockname.zig"),
    @embedFile("socket/getpeername.zig"),
    @embedFile("socket/htonl.zig"),
    @embedFile("socket/htons.zig"),
    @embedFile("socket/inet_pton.zig"),
    @embedFile("socket/inet_ntop.zig"),
    @embedFile("socket/inet_addr.zig"),
    @embedFile("socket/libc_inet_ntoa.zig"),
    @embedFile("socket/getaddrinfo.zig"),
    @embedFile("socket/freeaddrinfo.zig"),
    @embedFile("socket/gai_strerror.zig"),
    @embedFile("socket/getnameinfo.zig"),
    @embedFile("socket/gethostbyname.zig"),
    @embedFile("socket/libc_h_errno.zig"),
    @embedFile("socket/gethostname.zig"),
    @embedFile("socket/select.zig"),
    @embedFile("socket/poll.zig"),
    @embedFile("socket/libc_ioctl.zig"),
    @embedFile("time/getrusage.zig"),
};

const call_names = @typeInfo(LVO).@"struct".decls;

comptime {
    @setEvalBranchQuota(1_000_000);
    for (call_names) |d| {
        const f = @field(calls, d.name);
        if (!exec.libraries.sameSignature(@TypeOf(&f), @field(interface.Fn, d.name))) {
            @compileError("libc.library: " ++ d.name ++ " does not match the SDK's type");
        }
    }
}

// Every call's contract is in the list, once, and documents the LVO the
// .fd gives it.
comptime {
    @setEvalBranchQuota(40_000_000);
    exec.libraries.checkContractFiles(&contract_files, LVO, "libc.library", "pub fn ");
}

/// The jump table, in slot order: Open, Close, Expunge and ExtFunc, then
/// one call for each `.fd` line.
pub const vectors = blk: {
    @setEvalBranchQuota(1_000_000);
    var table: [4 + call_names.len]*const anyopaque = undefined;
    table[0] = vec(libc_init.openVector);
    table[1] = vec(libc_init.closeVector);
    table[2] = vec(libc_init.expungeVector);
    table[3] = vec(exec.libExtFunc);
    var filled: [call_names.len]bool = @splat(false);
    for (call_names) |d| {
        const index: usize = @intCast(@divExact(-@field(LVO, d.name), exec.slot_size) - 1);
        table[index] = vec(@field(calls, d.name));
        filled[index - 4] = true;
    }
    for (filled) |one| if (!one) @compileError("libc.library: a slot of the .fd has no call");
    break :blk table;
};

// --- tests (host: ./zig build test-libc) --------------------------------------

const testing = std.testing;

test "the jump table: the standard four, then one call for each line of the .fd" {
    try testing.expectEqual(@as(usize, 4 + call_names.len), vectors.len);
    inline for (call_names) |d| {
        const index: usize = @intCast(@divExact(-@field(LVO, d.name), exec.slot_size) - 1);
        try testing.expectEqual(vec(@field(calls, d.name)), vectors[index]);
    }
}
