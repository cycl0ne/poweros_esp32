#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""sqlite.library's calls under SQLite's names (1.1), written from SQLite.

    scripts/sqlite-api.py

Run from anywhere, after scripts/fetch-sqlite.sh, when the amalgamation in
toolchain/sqlite changes or a call of the library's own is added to the
.fd. It reads toolchain/sqlite/sqlite3.h - as `zig translate-c` reads it,
and its CAPI3REF blocks for each function's title and page - and which
functions the library's build of sqlite3.c defines (the options of
src/disk/build.zig's `sqlite_flags`, the object read with `nm`), and
writes:

  - sdk/fd/sqlite_lib.fd: everything from the line "// SQLite's C API
    under its own names (1.1)" on, a call for each function, then the
    library's `sqlite_v...` calls for C's `...` and va_list;
  - src/disk/libs/sqlite/_api.zig: SQLite's functions as the library
    declares them, with the types of its calls;
  - src/disk/libs/sqlite/api/<area>/<name>.zig: a call each with its
    contract (api/library/variadic.zig is written by hand and kept);
  - sdk/include/sqlite3.h: SQLite's header without its comments and
    without what the library does not have;
  - src/disk/libs/sqlite/sqlite_lvo.zig: the jump table, from the .fd.

Then `cd sdk && ../zig build fd` and `./zig fmt src/disk/libs/sqlite`,
which it runs itself. The calls above the marker in the .fd - the
library's own, with PowerOS's names - are written by hand.
"""
import os, re, subprocess, sys, tempfile

tree = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
zig = os.path.join(tree, "zig")
work = tempfile.mkdtemp(prefix="sqlite-api-")
hzig = os.path.join(work, "h.zig")
with open(hzig, "w") as out:
    subprocess.run([zig, "translate-c", "-target", "riscv64-freestanding-none", "-DSQLITE_OMIT_LOAD_EXTENSION=1", "-DSQLITE_OMIT_WAL=1",
                    os.path.join(tree, "toolchain/sqlite/sqlite3.h")], stdout=out, check=True)
# The options of src/disk/build.zig's sqlite_flags.
flags = re.findall(r'"(-D[^"]+)"', re.search(r"pub const sqlite_flags = \[_\]\[\]const u8\{(.*?)\};", open(os.path.join(tree, "src/disk/build.zig")).read(), re.S).group(1))
obj = os.path.join(work, "sqlite3.o")
subprocess.run([zig, "cc", "-c", "-O1", "-target", "x86_64-linux-musl", *flags, os.path.join(tree, "toolchain/sqlite/sqlite3.c"), "-o", obj], check=True)
symbols = subprocess.run(["nm", "-g", "--defined-only", obj], capture_output=True, text=True, check=True).stdout
DEFINED = {line.split()[2] for line in symbols.splitlines() if len(line.split()) == 3 and line.split()[1] == "T"}
H = open(hzig).read()
HEADER = open(os.path.join(tree, "toolchain/sqlite/sqlite3.h")).read()

# Left out: SQLite's own system layer, which the library is; what changes
# SQLite for every program at once with code of one of them (the VFS list,
# auto extensions); the test hook; and the calls of `...` or a va_list,
# which C has from the SDK's sqlite3.c over the library's `sqlite_v...`.
LEFT_OUT = {
    "sqlite3_os_init", "sqlite3_os_end",
    "sqlite3_vfs_find", "sqlite3_vfs_register", "sqlite3_vfs_unregister",
    "sqlite3_auto_extension", "sqlite3_cancel_auto_extension", "sqlite3_reset_auto_extension",
    "sqlite3_test_control",
    "sqlite3_config", "sqlite3_db_config", "sqlite3_vtab_config", "sqlite3_log",
    "sqlite3_mprintf", "sqlite3_vmprintf", "sqlite3_snprintf", "sqlite3_vsnprintf",
    "sqlite3_str_appendf", "sqlite3_str_vappendf",
}
# Written by hand below: opening makes the library's block; the start and
# end of SQLite are the library's; the library's own client data is
# guarded.
SPECIAL = {"sqlite3_open", "sqlite3_open16", "sqlite3_open_v2", "sqlite3_initialize", "sqlite3_shutdown", "sqlite3_set_clientdata"}
# With a database, but never waiting for it: called from another task to
# stop one that is busy, or asking what needs no lock.
DIRECT = {"sqlite3_interrupt", "sqlite3_is_interrupted", "sqlite3_db_mutex", "sqlite3_get_clientdata"}

TYPES = [
    (r"\bsqlite3_stmt\b", "sqlite.Statement"),
    (r"\bsqlite3_value\b", "sqlite.Value"),
    (r"\bsqlite3_context\b", "sqlite.Context"),
    (r"\bsqlite3_blob\b", "sqlite.Blob"),
    (r"\bsqlite3_backup\b", "sqlite.Backup"),
    (r"\bsqlite3_str\b", "sqlite.Str"),
    (r"\bsqlite3_mutex\b", "sqlite.Mutex"),
    (r"\bsqlite3_vfs\b", "sqlite.Vfs"),
    (r"\bsqlite3_file\b", "sqlite.File"),
    (r"\bsqlite3_int64\b", "i64"), (r"\bsqlite_int64\b", "i64"),
    (r"\bsqlite3_uint64\b", "u64"), (r"\bsqlite_uint64\b", "u64"),
    (r"\bsqlite3_filename\b", "[*c]const u8"),
    (r"\bsqlite3_destructor_type\b", "?*const fn (?*anyopaque) callconv(.c) void"),
    (r"\bsqlite3\b", "sqlite.Database"),
]

def zig_type(t):
    t = t.strip()
    t = re.sub(r"\[\*c\]const sqlite3_module\b", "?*const anyopaque", t)
    t = re.sub(r"\[\*c\]sqlite3_index_info\b", "?*anyopaque", t)
    t = re.sub(r"\[\*c\](const )?(sqlite3_file|sqlite3_vfs)\b", r"?*\1\2", t)
    for pattern, repl in TYPES:
        t = re.sub(pattern, repl, t)
    return t

def split_params(text):
    out, depth, start = [], 0, 0
    for i, ch in enumerate(text + ","):
        if ch in "([":
            depth += 1
        elif ch in ")]":
            depth -= 1
        elif ch == "," and depth == 0:
            piece = text[start:i].strip()
            if piece:
                out.append(piece)
            start = i + 1
    return out

def parse_param(p):
    # `name: type` or a bare type; a type may hold `:` only inside parens.
    depth = 0
    for i, ch in enumerate(p):
        if ch in "([":
            depth += 1
        elif ch in ")]":
            depth -= 1
        elif ch == ":" and depth == 0:
            return p[:i].strip(), p[i + 1:].strip()
    return None, p.strip()

FUNCS = {}
for m in re.finditer(r"^pub extern fn (sqlite3_\w+)\((.*)\) (.+);$", H, re.M):
    name, params, ret = m.group(1), m.group(2), m.group(3)
    FUNCS[name] = ([parse_param(p) for p in split_params(params)], ret)

# The CAPI3REF block each function is documented in.
DOC = {}
blocks = re.split(r"\n/\*\n\*\* CAPI3REF: ", HEADER)
for block in blocks[1:]:
    title = block.split("\n", 1)[0].strip()
    method = None
    mm = re.search(r"^\*\* METHOD: (\w+)", block, re.M)
    if mm:
        method = mm.group(1)
    body = block.split("*/", 1)[1] if "*/" in block else ""
    names = []
    for d in re.finditer(r"SQLITE_API[^;]*?\b(sqlite3_\w+)\s*\(", body):
        if d.group(1) not in names:
            names.append(d.group(1))
    for n in names:
        DOC.setdefault(n, (title, method, names))

# Names for the parameters translate-c has none for: by type, then by the
# function's kind.
BY_TYPE = {
    "?*sqlite3": "db", "?*sqlite3_stmt": "statement", "?*sqlite3_context": "context",
    "?*sqlite3_value": "value", "?*const sqlite3_value": "value", "[*c]?*sqlite3_value": "values",
    "?*sqlite3_blob": "blob", "?*sqlite3_backup": "backup", "?*sqlite3_str": "str",
    "?*sqlite3_mutex": "mutex", "?*const fn (?*anyopaque) callconv(.c) void": "destructor",
    "sqlite3_filename": "filename",
}
RESERVED = {"c", "api", "std", "sdk", "sqlite", "base", "type", "error", "fn", "_database", "SQLiteBase", "test", "and", "or", "align", "const", "var", "anyopaque"}

def param_names(name, params):
    names = []
    for i, (pn, pt) in enumerate(params):
        if not pn:
            pn = BY_TYPE.get(pt)
            if not pn:
                if name.startswith(("sqlite3_bind_", "sqlite3_column_")) and i == 1 and pt == "c_int":
                    pn = "index" if "bind" in name else "column"
                elif name.startswith("sqlite3_bind_") and i == 2:
                    pn = "data"
                elif name.startswith(("sqlite3_bind_", "sqlite3_result_")) and pt in ("c_int", "u64", "sqlite3_uint64") and i >= 2:
                    pn = "length"
                elif name.startswith("sqlite3_result_") and i == 1:
                    pn = "data" if "*" in pt else "number"
                elif pt.startswith("?*const fn") or pt.startswith("?*fn"):
                    pn = "callback"
                elif pt in ("?*anyopaque", "?*const anyopaque"):
                    pn = "data"
                elif pt == "[*c]const u8":
                    pn = "text"
                elif pt == "[*c]u8":
                    pn = "buffer"
                elif pt in ("c_int", "c_uint"):
                    pn = "n"
                elif pt in ("sqlite3_int64", "sqlite3_uint64", "sqlite_int64"):
                    pn = "number"
                else:
                    pn = "arg%d" % (i + 1)
        if pn in RESERVED:
            pn = pn + "_"
        base_name, k = pn, 2
        while pn in names:
            pn = "%s%d" % (base_name, k)
            k += 1
        names.append(pn)
    return names

AREA = {
    "sqlite3": "connection", "sqlite3_stmt": "statement", "sqlite3_context": "function",
    "sqlite3_value": "value", "sqlite3_blob": "blob", "sqlite3_backup": "backup",
    "sqlite3_str": "string", "sqlite3_mutex": "mutex",
}

OWN_AREA = {"sqlite3_open": "connection", "sqlite3_open16": "connection", "sqlite3_open_v2": "connection", "sqlite3_mutex_alloc": "mutex"}

def area_of(name, params):
    if name in OWN_AREA:
        return OWN_AREA[name]
    if name.startswith("sqlite3_vtab_") or name in ("sqlite3_create_module", "sqlite3_create_module_v2", "sqlite3_drop_modules", "sqlite3_declare_vtab", "sqlite3_overload_function"):
        return "vtab"
    doc = DOC.get(name)
    method = doc[1] if doc else None
    if method in AREA:
        return AREA[method]
    first = params[0][1] if params else ""
    for k, v in (("?*sqlite3_stmt", "statement"), ("?*sqlite3_context", "function"), ("?*sqlite3_value", "value"), ("?*sqlite3_blob", "blob"), ("?*sqlite3_backup", "backup"), ("?*sqlite3_str", "string"), ("?*sqlite3_mutex", "mutex"), ("?*sqlite3", "connection")):
        if first == k:
            return v
    return "library"

def kind_of(name, params):
    if name in DIRECT:
        return "direct"
    first = params[0][1] if params else ""
    if first == "?*sqlite3":
        return "db"
    if first == "?*sqlite3_stmt":
        return "statement"
    return "direct"

def page_of(name):
    doc = DOC.get(name)
    first = doc[2][0] if doc else name
    return first[len("sqlite3_"):]

def short(title):
    t = title.rstrip(".")
    return t[0].upper() + t[1:] + "."

calls = []
for name in sorted(FUNCS):
    if name not in DEFINED or name in LEFT_OUT:
        continue
    params, ret = FUNCS[name]
    calls.append(name)

# The order of the slots: as the header declares them.
order = [m.group(1) for m in re.finditer(r"^pub extern fn (sqlite3_\w+)\(", H, re.M)]
calls.sort(key=order.index)

# --- the library's own helpers, for C's `...` and va_list ---------------
HELPERS = [
    ("sqlite_vmprintf", [("format", "[*c]const u8"), ("arguments", "*anyopaque")], "[*c]u8",
     "Text written by `format` and the arguments a `va_list` holds, in memory of `sqlite3_malloc`'s; for `sqlite3_mprintf` and `sqlite3_vmprintf`."),
    ("sqlite_vsnprintf", [("size", "c_int"), ("buffer", "[*c]u8"), ("format", "[*c]const u8"), ("arguments", "*anyopaque")], "[*c]u8",
     "Text written by `format` and a `va_list` into `buffer`, `size` bytes with its NUL; for `sqlite3_snprintf` and `sqlite3_vsnprintf`."),
    ("sqlite_str_vappendf", [("str", "?*sqlite.Str"), ("format", "[*c]const u8"), ("arguments", "*anyopaque")], "void",
     "Text written by `format` and a `va_list` onto the end of a string; for `sqlite3_str_appendf` and `sqlite3_str_vappendf`."),
    ("sqlite_vlog", [("code", "c_int"), ("format", "[*c]const u8"), ("arguments", "*anyopaque")], "void",
     "A line written by `format` and a `va_list` to SQLite's log; for `sqlite3_log`."),
    ("sqlite_db_vconfig", [("db", "?*sqlite.Database"), ("op", "c_int"), ("arguments", "*anyopaque")], "c_int",
     "A setting of a database, its values in a `va_list` as `op` wants them; for `sqlite3_db_config`."),
    ("sqlite_vtab_vconfig", [("db", "?*sqlite.Database"), ("op", "c_int"), ("arguments", "*anyopaque")], "c_int",
     "A setting of the virtual table being made, its values in a `va_list`; for `sqlite3_vtab_config`."),
    ("sqlite_config", [("op", "c_int")], "c_int",
     "SQLITE_MISUSE: SQLite is configured once, by the library, for every program; for `sqlite3_config`."),
]

# --- the .fd ---------------------------------------------------------------
fd_lines = []
fd_lines.append("// SQLite's C API under its own names (1.1): the same handles as above, each call the function of SQLite's it is named after")
last_area = None
for name in calls:
    params, ret = FUNCS[name]
    names = param_names(name, params)
    area = area_of(name, params)
    title = DOC.get(name, (name, None, [name]))[0]
    zparams = ", ".join("%s %s" % (zig_type(t), n) for n, (_, t) in zip(names, params))
    fd_lines.append("/// SQLite's %s: %s" % (name, short(title)))
    fd_lines.append("%s %s(%s)" % (zig_type(ret), name, zparams))
fd_lines.append("// What C's `...` and va_list go through (1.1): the SDK's sqlite3.c calls them, C programs do not")
for name, params, ret, doc in HELPERS:
    fd_lines.append("/// " + doc)
    fd_lines.append("%s %s(%s)" % (ret, name, ", ".join("%s %s" % (t, n) for n, t in params)))

fd_path = os.path.join(tree, "sdk/fd/sqlite_lib.fd")
fd = open(fd_path).read()
marker = "// SQLite's C API under its own names (1.1)"
if marker in fd:
    fd = fd[:fd.index(marker)]
fd = fd.rstrip("\n") + "\n" + "\n".join(fd_lines) + "\n"
open(fd_path, "w").write(fd)

# --- _api.zig ------------------------------------------------------------------
api = ['''// SPDX-License-Identifier: MIT
//! SQLite's C API as the library calls it: every function of `sqlite3.c`
//! the library has a call of the same name for, each declared with the
//! types of that call (sdk/fd/sqlite_lib.fd), so a call hands its
//! arguments on as they came. Written by the generator of 1.1 from
//! `sqlite3.h` 3.49.1, as zig translate-c reads it.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
''']
for name in calls:
    params, ret = FUNCS[name]
    names = param_names(name, params)
    zparams = ", ".join("%s: %s" % (n, zig_type(t)) for n, (_, t) in zip(names, params))
    api.append("pub extern fn %s(%s) %s;" % (name, zparams, zig_type(ret)))
open(os.path.join(tree, "src/disk/libs/sqlite/_api.zig"), "w").write("\n".join(api) + "\n")

# --- one file a call ---------------------------------------------------------------
CONTEXT = {
    "db": """/// CONTEXT:
/// - Waits: yes: for another task in a call on the same database, and
///   where SQLite does - for the file's handler, a lock another database
///   holds on the file while the busy time lasts.
/// - Interrupts: not from an interrupt.
/// - Locks: the database's semaphore, taken and given back; none may be
///   held around it that another caller of the database waits for.
/// - Process: a Task will do; a Process for a name relative to its
///   current directory.""",
    "statement": """/// CONTEXT:
/// - Waits: yes: for another task in a call on the statement's database,
///   and where SQLite does - for the file's handler, a lock another
///   database holds on the file while the busy time lasts.
/// - Interrupts: not from an interrupt.
/// - Locks: the database's semaphore, taken and given back; none may be
///   held around it that another caller of the database waits for.
/// - Process: a Task will do.""",
    "direct": """/// CONTEXT:
/// - Waits: only where SQLite does: for one of its mutexes, held as
///   briefly as SQLite holds them.
/// - Interrupts: not from an interrupt.
/// - Locks: none of the library's.
/// - Process: a Task will do.""",
}
WHERE = {
    "db": "It runs on the database's own stack, the database held for the caller meanwhile: a callback it calls runs there too, and may call the library again with the same database.",
    "statement": "It runs on the stack of the statement's database, the database held for the caller meanwhile: a callback it calls runs there too, and may call the library again with the same database.",
    "direct": "It runs where the caller is, on the caller's stack, and takes no database's semaphore.",
}
NOTE = {
    "sqlite3_interrupt": "Called from any task, while another is in a call on the database: that call stops, with SQLITE_INTERRUPT, at its next chance.",
    "sqlite3_close": "The library's block of the database - its stack and semaphore - goes with the connection, once the call is off the stack.",
    "sqlite3_close_v2": "The library's block of the database - its stack and semaphore - goes with the connection, when SQLite closes it: here, or when the last statement, blob or backup is done.",
    "sqlite3_soft_heap_limit64": "The limit is the library's: it holds for every database of every program.",
    "sqlite3_hard_heap_limit64": "The limit is the library's: it holds for every database of every program.",
    "sqlite3_soft_heap_limit": "The limit is the library's: it holds for every database of every program.",
    "sqlite3_enable_shared_cache": "The setting is the library's: it holds for every database opened after it, of every program.",
    "sqlite3_release_memory": "Memory of every database of every program may be given back.",
    "sqlite3_memory_used": "The memory of every database of every program.",
    "sqlite3_memory_highwater": "The memory of every database of every program.",
    "sqlite3_status": "The counts are the library's: every database of every program.",
    "sqlite3_status64": "The counts are the library's: every database of every program.",
    "sqlite3_sleep": "dos's `Delay`: in ticks of 20 milliseconds, rounded up.",
    "sqlite3_malloc": "exec's memory, as all of SQLite's is here: the block belongs to the task that called, and is given back by `sqlite3_free`.",
    "sqlite3_malloc64": "exec's memory, as all of SQLite's is here: the block belongs to the task that called, and is given back by `sqlite3_free`.",
    "sqlite3_threadsafe": "1: serialized. Any task may use any database.",
}

def doc_text(name, kind, zsig, names, params, ret, slot):
    title, method, group = DOC.get(name, (name, None, [name]))
    lines = []
    lines.append("/// %s" % short(title))
    lines.append("///")
    lines.append("/// SYNOPSIS:")
    lines.append("/// ```zig")
    lines.append("/// %s" % zsig)
    lines.append("/// ```")
    lines.append("///")
    lines.append("/// SINCE: 1.1. LVO -%d." % ((slot + 1) * 4))
    if params:
        lines.append("///")
        lines.append("/// INPUTS:")
        for n, (_, t) in zip(names, params):
            lines.append("/// - `%s`: as SQLite's `%s` has it." % (n, name))
    lines.append("///")
    lines.append("/// RESULT:")
    if ret.strip() == "void":
        lines.append("/// None.")
    else:
        lines.append("/// SQLite's, as https://sqlite.org/c3ref/%s.html says." % page_of(name))
    lines.append("///")
    lines.append("/// BEHAVIOR:")
    lines.append("/// SQLite's `%s`, unchanged: what https://sqlite.org/c3ref/%s.html" % (name, page_of(name)))
    lines.append("/// says of it holds here. " + WHERE[kind])
    if name in NOTE:
        lines.append("/// " + NOTE[name])
    lines.append("///")
    lines.extend(CONTEXT[kind].split("\n"))
    others = [g for g in group if g != name and g in calls][:6]
    lines.append("///")
    lines.append("/// SEE ALSO:")
    lines.append("/// " + (", ".join("`%s`" % g for g in others) if others else "https://sqlite.org/c3ref/funclist.html"))
    # wrap long lines at 76 columns for the prose ones
    out = []
    for l in lines:
        if len(l) <= 78 or l.startswith("/// fn ") or l.startswith("/// ```"):
            out.append(l)
            continue
        words = l[4:].split(" ")
        cur = "///"
        for w in words:
            if len(cur) + 1 + len(w) > 76 and cur != "///":
                out.append(cur)
                cur = "/// " + w
            else:
                cur = cur + " " + w
        out.append(cur)
    return "\n".join(out)

slot_base = None
def write_calls(first_slot):
    files = []
    for i, name in enumerate(calls):
        params, ret = FUNCS[name]
        names = param_names(name, params)
        kind = kind_of(name, params)
        area = area_of(name, params)
        zret = zig_type(ret)
        zp = ", ".join("%s: %s" % (n, zig_type(t)) for n, (_, t) in zip(names, params))
        zsig = "fn %s(base: *SQLiteBase%s) %s" % (name, (", " + zp) if zp else "", zret)
        args = ", ".join(names)
        title = DOC.get(name, (name,))[0]
        head = '''// SPDX-License-Identifier: MIT
//! %s: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");
''' % name
        if kind != "direct":
            head += 'const _database = @import("../../_database.zig");\n'
        doc = doc_text(name, kind, zsig, names, params, ret, first_slot + i)
        if name in SPECIAL:
            body = SPECIAL_BODY[name]
        elif kind == "db":
            body = "    return _database.run(_database.raw(%s), api.%s, .{%s});" % (names[0], name, " " + args + " " if len(names) > 1 else args)
        elif kind == "statement":
            body = "    return _database.runStatement(_database.rawStatement(%s), api.%s, .{%s});" % (names[0], name, " " + args + " " if len(names) > 1 else args)
        else:
            body = "    return api.%s(%s);" % (name, args)
        if name in SPECIAL and "_database" in body and "_database = @import" not in head:
            head += 'const _database = @import("../../_database.zig");\n'
        if name in SPECIAL and "std." in body:
            head = head.replace('const sdk = @import("sdk");', 'const std = @import("std");\nconst sdk = @import("sdk");')
        src = head + "\n" + doc + "\npub fn %s(base: *SQLiteBase%s) %s {\n    _ = base;\n%s\n}\n" % (name, (", " + zp) if zp else "", zret, body)
        path = os.path.join("api", area, name[len("sqlite3_"):] + ".zig")
        full = os.path.join(tree, "src/disk/libs/sqlite", path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        open(full, "w").write(src)
        files.append((name, path))
    return files

SPECIAL_BODY = {
    "sqlite3_open": "    if (ppDb == null) return sqlite.SQLITE_MISUSE;\n    return _database.open(@ptrCast(ppDb), api.sqlite3_open, .{ filename, ppDb });",
    "sqlite3_open16": "    if (ppDb == null) return sqlite.SQLITE_MISUSE;\n    return _database.open(@ptrCast(ppDb), api.sqlite3_open16, .{ filename, ppDb });",
    "sqlite3_open_v2": "    if (ppDb == null) return sqlite.SQLITE_MISUSE;\n    return _database.open(@ptrCast(ppDb), api.sqlite3_open_v2, .{ filename, ppDb, flags, zVfs });",
    "sqlite3_initialize": "    // The library started SQLite in its init; this answers as SQLite\n    // does when it has been.\n    return api.sqlite3_initialize();",
    "sqlite3_shutdown": "    // SQLite is the library's, for every program: it ends with the\n    // library's expunge, not when one program asks.\n    return sqlite.SQLITE_OK;",
    "sqlite3_set_clientdata": "    // The library's own name is the library's: a caller may not take it.\n    if (text != null and std.mem.orderZ(u8, @ptrCast(text), _database.key) == .eq) return sqlite.SQLITE_MISUSE;\n    return api.sqlite3_set_clientdata(db, text, data, destructor);",
}


# --- sdk/include/sqlite3.h ------------------------------------------------------
def write_header():
    provided = set(calls) | {"sqlite3_mprintf", "sqlite3_vmprintf", "sqlite3_snprintf", "sqlite3_vsnprintf",
                             "sqlite3_str_appendf", "sqlite3_str_vappendf", "sqlite3_log",
                             "sqlite3_db_config", "sqlite3_vtab_config", "sqlite3_config"}
    text = HEADER
    # SQLite's blessing, the file's first comment, stays; the others go.
    first_end = text.index("*/") + 2
    blessing, rest = text[:first_end], text[first_end:]
    rest = re.sub(r"/\*.*?\*/", "", rest, flags=re.S)
    out, left_out, i = [], [], 0
    lines = rest.split("\n")
    while i < len(lines):
        line = lines[i]
        if line.lstrip().startswith(("SQLITE_API", "SQLITE_EXTERN")):
            stmt = [line]
            depth = line.count("(") - line.count(")")
            while not (depth <= 0 and stmt[-1].rstrip().endswith(";")):
                i += 1
                stmt.append(lines[i])
                depth += lines[i].count("(") - lines[i].count(")")
            joined = " ".join(stmt)
            m = re.search(r"\b(sqlite3_\w+)\s*\(", joined)
            name = m.group(1) if m else None
            if "SQLITE_EXTERN" in joined and not (m and joined.index(m.group(0)) < joined.index("SQLITE_EXTERN")):
                # A variable: sqlite3_version[], sqlite3_temp_directory,
                # sqlite3_data_directory, which the library does not
                # export.
                vm = re.search(r"\b(sqlite3_\w+)\s*(\[|;)", joined)
                left_out.append(vm.group(1) if vm else joined.strip())
            elif name and name not in provided:
                left_out.append(name)
            else:
                out.extend(stmt)
            i += 1
            continue
        out.append(line)
        i += 1
    body = "\n".join(out)
    body = re.sub(r"[ \t]+\n", "\n", body)
    body = re.sub(r"\n{3,}", "\n\n", body)
    note = """/*
** sqlite.library's sqlite3.h, for a C program on PowerOS: SQLite 3.49.1's
** own header with its comments taken out - SQLite's documentation of each
** function is at https://sqlite.org/c3ref/ - and without what the library
** does not have. Every function declared here is a call of sqlite.library
** 1.1 (sdk/fd/sqlite_lib.fd), made by the SDK's stubs under SQLite's name;
** the library is opened by the program's first call of one. Written by
** scripts/sqlite-api.py.
**
** Not here, as the library is built: %s.
*/""" % ", ".join(sorted(set(left_out)))
    # wrap the note's list
    words, lines2, cur = note.split(" "), [], ""
    out_note = []
    for para in note.split("\n"):
        if len(para) <= 76:
            out_note.append(para)
            continue
        cur = ""
        for w in para.split(" "):
            if len(cur) + len(w) + 1 > 76:
                out_note.append(cur)
                cur = "**" + " " + w if not w.startswith("**") else w
            else:
                cur = (cur + " " + w) if cur else w
        out_note.append(cur)
    header = blessing + "\n" + "\n".join(out_note) + "\n" + body.lstrip("\n")
    open(os.path.join(tree, "sdk/include/sqlite3.h"), "w").write(header)
    return left_out



# --- the slots: the four standard vectors and the calls above the marker ---
fd_text = open(os.path.join(tree, "sdk/fd/sqlite_lib.fd")).read()
marker = "// SQLite's C API under its own names (1.1)"
above = fd_text[:fd_text.index(marker)] if marker in fd_text else fd_text
own_calls = [l for l in above.split("\n") if l.strip() and not l.lstrip().startswith(("//", "##"))]
first_slot = 4 + len(own_calls)

# A function gone from SQLite leaves no file behind.
api_root = os.path.join(tree, "src/disk/libs/sqlite/api")
for d, _, files in os.walk(api_root):
    for f in files:
        if f.endswith(".zig") and not (os.path.basename(d) == "library" and f == "variadic.zig"):
            os.remove(os.path.join(d, f))
written = write_calls(first_slot)
left = write_header()
print(len(calls), "calls of SQLite's from slot", first_slot, "-", len(set(left)), "functions left out of sqlite3.h")

# --- sqlite_lvo.zig ---------------------------------------------------------
fd = open(os.path.join(tree, "sdk/fd/sqlite_lib.fd")).read()
root = os.path.join(tree, "src/disk/libs/sqlite")

def split_params(text):
    out, depth, start = [], 0, 0
    for i, ch in enumerate(text + ","):
        if ch in "([":
            depth += 1
        elif ch in ")]":
            depth -= 1
        elif ch == "," and depth == 0:
            piece = text[start:i].strip()
            if piece:
                out.append(piece)
            start = i + 1
    return out

calls = []
for line in fd.split("\n"):
    line = line.strip()
    if not line or line.startswith(("//", "##")):
        continue
    open_ = line.index("(")
    close = line.rindex(")")
    head = line[:open_].strip()
    cut = max(head.rfind(" "), head.rfind("\t"))
    ret, name = head[:cut].strip(), head[cut + 1:]
    params = []
    for p in split_params(line[open_ + 1:close]):
        c = max(p.rfind(" "), p.rfind("\t"))
        params.append((p[:c].strip(), p[c + 1:]))
    calls.append((name, ret, params))

# Where each call is: the file with `pub fn <Name>(`.
where = {}
for d, _, files in os.walk(root):
    if "tests" in d.split(os.sep):
        continue
    for f in files:
        if not f.endswith(".zig"):
            continue
        path = os.path.join(d, f)
        for m in re.finditer(r"^pub fn (\w+)\(", open(path).read(), re.M):
            where.setdefault(m.group(1), os.path.relpath(path, root))
missing = [n for n, _, _ in calls if n not in where]
if missing:
    sys.exit("no file for: " + " ".join(missing))

out = ['''// SPDX-License-Identifier: MIT
//! sqlite.library's jump table: every `lvo<Name>` wrapper, the table of
//! them in slot order, and the checks that hold the table to the SDK's
//! contract - the signatures and the documented LVOs at compile time, the
//! slots in the tests at the end. Written from sdk/fd/sqlite_lib.fd.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const sqlite = sdk.sqlite;
const utility = sdk.utility;
const vec = exec.vec;
const SQLiteBase = @import("sqlite_base.zig").SQLiteBase;
const sqlite_init = @import("sqlite_init.zig");
''']
for name, _, _ in calls:
    out.append('const %s = @import("%s").%s;' % (name, where[name], name))
out.append('''
/// sqlite.library's interface, as the SDK generates it from
/// sdk/fd/sqlite_lib.fd.
const interface = sdk.interface.sqlite;
const LVO = interface.LVO;

comptime {
    @setEvalBranchQuota(100_000);
    for (@typeInfo(LVO).@"struct".decls) |d| {
        const f = @field(@This(), "lvo" ++ d.name);
        if (!exec.libraries.sameSignature(@TypeOf(&f), @field(interface.Fn, d.name))) {
            @compileError("sqlite.library: lvo" ++ d.name ++ " does not match the SDK's type");
        }
    }
}

// Every call's contract is in the list, once, and documents the LVO the
// .fd gives it.
comptime {
    @setEvalBranchQuota(100_000_000);
    exec.libraries.checkContractFiles(&contract_files, LVO, "sqlite.library", "pub fn ");
}

/// The files whose call carries its contract, above `pub fn <Name>`.
const contract_files = [_][]const u8{''')
seen = []
for name, _, _ in calls:
    if where[name] not in seen:
        seen.append(where[name])
for path in seen:
    out.append('    @embedFile("%s"),' % path)
out.append("};\n")
for name, ret, params in calls:
    sig = ", ".join("%s: %s" % (n, t) for t, n in params)
    args = ", ".join(n for _, n in params)
    out.append("fn lvo%s(base: *SQLiteBase%s) callconv(.c) %s {\n    return %s(base%s);\n}" % (name, (", " + sig) if sig else "", ret, name, (", " + args) if args else ""))
out.append('''
/// The jump table, in slot order: the standard vectors, then one
/// `lvo<Name>` per `.fd` line.
pub const vectors = [_]*const anyopaque{
    vec(exec.libOpen),
    vec(exec.libClose),
    vec(sqlite_init.expungeVector),
    vec(exec.libExtFunc),''')
for name, _, _ in calls:
    out.append("    vec(lvo%s)," % name)
out.append('''};

// --- tests (host: ./zig build test) -----------------------------------------

const testing = std.testing;

test "the jump table: the standard four, then this library's own" {
    try testing.expectEqual(@as(usize, 4 + @typeInfo(LVO).@"struct".decls.len), vectors.len);
}
''')
open(os.path.join(root, "sqlite_lvo.zig"), "w").write("\n".join(out))
print(len(calls), "calls,", len(seen), "files")

subprocess.run([zig, "build", "fd"], cwd=os.path.join(tree, "sdk"), check=True)
subprocess.run([zig, "fmt", os.path.join(tree, "src/disk/libs/sqlite"), os.path.join(tree, "sdk/libs/sqlite")], check=True, stdout=subprocess.DEVNULL)
