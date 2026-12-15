/* SPDX-License-Identifier: MIT */
/*
 * csqlite: sqlite.library from C, through sqlite3.h and the SDK's stubs
 * (sqlite.library 1.1). Databases opened and asked as SQLite documents
 * it; callbacks of the program's - sqlite3_exec's, SQL functions and an
 * aggregate, a collation, hooks - called back on the database's stack,
 * and calling the library again from there; the calls that take `...`
 * and a va_list; blobs, a copy, closing with statements left.
 *
 *     csqlite [DIR]       the files in DIR, RAM: when none is given
 *
 * One line for each check that fails, a summary, and the number of
 * failed checks as the return code.
 */
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <sqlite3.h>

#include "../ccheck/check.h"

static char directory[256] = "RAM:";

/* DIR and a name: "RAM:" "x.db" is "RAM:x.db", "Work:t" "x.db" "Work:t/x.db". */
static const char *path(const char *name)
{
    static char made[2][320];
    static int which;
    size_t n = strlen(directory);
    char *out = made[which ^= 1];

    snprintf(out, sizeof made[0], "%s%s%s", directory, (n > 0 && directory[n - 1] != ':' && directory[n - 1] != '/') ? "/" : "", name);
    return out;
}

static void forget(const char *name)
{
    remove(path(name));
}

/* --- the library ------------------------------------------------------- */

static void library(void)
{
    CHECK_TEXT(sqlite3_libversion(), "3.49.1");
    CHECK(sqlite3_libversion_number() == 3049001);
    CHECK(strncmp(sqlite3_sourceid(), "2025-", 5) == 0);
    CHECK(sqlite3_threadsafe() == 1);
    CHECK(sqlite3_compileoption_used("OMIT_WAL") == 1);
    CHECK(sqlite3_compileoption_used("OMIT_LOAD_EXTENSION") == 1);
    /* SQLite is the library's: started once for every program. */
    CHECK(sqlite3_initialize() == SQLITE_OK);
    CHECK(sqlite3_config(SQLITE_CONFIG_SINGLETHREAD) == SQLITE_MISUSE);
    CHECK(sqlite3_shutdown() == SQLITE_OK);
    CHECK(sqlite3_complete("SELECT 1;") == 1);
    CHECK(sqlite3_complete("SELECT 'x") == 0);
    CHECK_TEXT(sqlite3_errstr(SQLITE_BUSY), "database is locked");
    CHECK(sqlite3_stricmp("Abc", "aBC") == 0);
    CHECK(sqlite3_strglob("*.db", "x.db") == 0);
    CHECK(sqlite3_strlike("a%", "ABC", 0) == 0);
    CHECK(sqlite3_keyword_check("SELECT", 6) != 0);

    void *block = sqlite3_malloc(100);
    CHECK(block != NULL);
    CHECK(sqlite3_msize(block) >= 100);
    block = sqlite3_realloc(block, 5000);
    CHECK(block != NULL && sqlite3_msize(block) >= 5000);
    CHECK(sqlite3_memory_used() > 0);
    sqlite3_free(block);
    sqlite3_free(NULL);

    unsigned char random[16] = { 0 }, zero[16] = { 0 };
    sqlite3_randomness(sizeof random, random);
    CHECK(memcmp(random, zero, sizeof random) != 0);
}

/* --- the printf family through `...` and a va_list --------------------- */

static char *formatted(const char *format, ...)
{
    va_list arguments;
    va_start(arguments, format);
    char *text = sqlite3_vmprintf(format, arguments);
    va_end(arguments);
    return text;
}

static void formats(void)
{
    char *text = sqlite3_mprintf("%d|%s|%q|%Q|%Q|%w|%lld|%.2f", 42, "plain", "it's", "o'k", (char *)NULL, "a\"b", -9000000000LL, 2.5);
    CHECK_TEXT(text, "42|plain|it''s|'o''k'|NULL|a\"\"b|-9000000000|2.50");
    sqlite3_free(text);
    text = formatted("%s-%d-%c", "v", 7, 'x');
    CHECK_TEXT(text, "v-7-x");
    sqlite3_free(text);

    char buffer[8];
    CHECK(sqlite3_snprintf(sizeof buffer, buffer, "%s", "0123456789") == buffer);
    CHECK_TEXT(buffer, "0123456");

    sqlite3_str *str = sqlite3_str_new(NULL);
    sqlite3_str_appendf(str, "%d+%d", 1, 2);
    sqlite3_str_appendall(str, "=");
    sqlite3_str_appendchar(str, 2, '3');
    CHECK(sqlite3_str_length(str) == 6);
    text = sqlite3_str_finish(str);
    CHECK_TEXT(text, "1+2=33");
    sqlite3_free(text);
    /* sqlite3_log goes nowhere, and says nothing. */
    sqlite3_log(SQLITE_NOTICE, "csqlite %d", 1);
}

/* --- sqlite3_exec and its callback ------------------------------------- */

struct rows {
    int count;
    long sum;
    char names[64];
};

static int row(void *data, int columns, char **values, char **names)
{
    struct rows *rows = data;
    rows->count++;
    if (columns >= 1 && values[0] != NULL) rows->sum += atol(values[0]);
    if (rows->count == 1 && columns >= 2) snprintf(rows->names, sizeof rows->names, "%s,%s", names[0], names[1]);
    return 0;
}

static int stop(void *data, int columns, char **values, char **names)
{
    (void)columns, (void)values, (void)names;
    return ++*(int *)data >= 3;
}

static void executes(sqlite3 *db)
{
    char *message = NULL;
    CHECK(sqlite3_exec(db,
        "CREATE TABLE t(n INTEGER PRIMARY KEY, word TEXT);"
        "WITH RECURSIVE c(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM c WHERE i<100) INSERT INTO t SELECT i, 'w' || i FROM c;",
        NULL, NULL, &message) == SQLITE_OK);
    CHECK(message == NULL);
    CHECK(sqlite3_changes(db) == 100);
    CHECK(sqlite3_total_changes(db) >= 100);
    CHECK(sqlite3_last_insert_rowid(db) == 100);

    struct rows rows = { 0, 0, "" };
    CHECK(sqlite3_exec(db, "SELECT n, word FROM t WHERE n <= 10", row, &rows, NULL) == SQLITE_OK);
    CHECK(rows.count == 10 && rows.sum == 55);
    CHECK_TEXT(rows.names, "n,word");

    int seen = 0;
    CHECK(sqlite3_exec(db, "SELECT n FROM t", stop, &seen, NULL) == SQLITE_ABORT);
    CHECK(seen == 3);

    CHECK(sqlite3_exec(db, "SELEKT 1", NULL, NULL, &message) == SQLITE_ERROR);
    CHECK(message != NULL && strstr(message, "syntax error") != NULL);
    sqlite3_free(message);
    CHECK(sqlite3_errcode(db) == SQLITE_ERROR);
    CHECK(strstr(sqlite3_errmsg(db), "syntax error") != NULL);
    CHECK(sqlite3_error_offset(db) == 0);

    char **table = NULL;
    int rows_got = 0, columns = 0;
    CHECK(sqlite3_get_table(db, "SELECT n, word FROM t WHERE n IN (3, 4) ORDER BY n", &table, &rows_got, &columns, NULL) == SQLITE_OK);
    CHECK(rows_got == 2 && columns == 2);
    if (table != NULL && rows_got == 2) {
        CHECK_TEXT(table[0], "n");
        CHECK_TEXT(table[3], "w3");
        CHECK_TEXT(table[5], "w4");
    }
    sqlite3_free_table(table);
}

/* --- statements, parameters, columns ----------------------------------- */

static void statements(sqlite3 *db)
{
    sqlite3_stmt *statement = NULL;
    const char *tail = NULL;
    const char *two = "INSERT INTO k VALUES (?1, ?2, :t, @b, $none); SELECT 1;";

    CHECK(sqlite3_exec(db, "CREATE TABLE k(i, r, t, b, n)", NULL, NULL, NULL) == SQLITE_OK);
    CHECK(sqlite3_prepare_v2(db, two, -1, &statement, &tail) == SQLITE_OK);
    if (statement == NULL) return;
    CHECK(tail == two + 45);
    CHECK(sqlite3_bind_parameter_count(statement) == 5);
    CHECK(sqlite3_bind_parameter_index(statement, ":t") == 3);
    CHECK_TEXT(sqlite3_bind_parameter_name(statement, 4), "@b");
    CHECK(sqlite3_bind_int64(statement, 1, -9223372036854775807LL - 1) == SQLITE_OK);
    CHECK(sqlite3_bind_double(statement, 2, 0.125) == SQLITE_OK);
    CHECK(sqlite3_bind_text(statement, 3, "a\0bc", 4, SQLITE_TRANSIENT) == SQLITE_OK);
    CHECK(sqlite3_bind_blob(statement, 4, "\x01\x00\xFF", 3, SQLITE_STATIC) == SQLITE_OK);
    CHECK(sqlite3_bind_null(statement, 5) == SQLITE_OK);
    CHECK(sqlite3_bind_int(statement, 6, 1) == SQLITE_RANGE);
    CHECK(sqlite3_stmt_readonly(statement) == 0);
    CHECK(sqlite3_step(statement) == SQLITE_DONE);
    CHECK(sqlite3_reset(statement) == SQLITE_OK);
    CHECK(sqlite3_clear_bindings(statement) == SQLITE_OK);
    CHECK(sqlite3_bind_zeroblob(statement, 4, 5) == SQLITE_OK);
    CHECK(sqlite3_step(statement) == SQLITE_DONE);
    char *expanded = sqlite3_expanded_sql(statement);
    CHECK(expanded != NULL && strstr(expanded, "zeroblob(5)") != NULL);
    sqlite3_free(expanded);
    CHECK(sqlite3_finalize(statement) == SQLITE_OK);

    CHECK(sqlite3_prepare_v3(db, "SELECT i, r, t, b, n AS none FROM k ORDER BY rowid", -1, SQLITE_PREPARE_PERSISTENT, &statement, NULL) == SQLITE_OK);
    if (statement == NULL) return;
    CHECK(sqlite3_column_count(statement) == 5);
    CHECK_TEXT(sqlite3_column_name(statement, 4), "none");
    CHECK(sqlite3_stmt_readonly(statement) == 1);
    CHECK(sqlite3_step(statement) == SQLITE_ROW);
    CHECK(sqlite3_data_count(statement) == 5);
    CHECK(sqlite3_column_type(statement, 0) == SQLITE_INTEGER);
    CHECK(sqlite3_column_int64(statement, 0) == -9223372036854775807LL - 1);
    CHECK(sqlite3_column_double(statement, 1) == 0.125);
    CHECK(sqlite3_column_bytes(statement, 2) == 4);
    CHECK(memcmp(sqlite3_column_text(statement, 2), "a\0bc", 4) == 0);
    CHECK(sqlite3_column_bytes(statement, 3) == 3);
    CHECK(memcmp(sqlite3_column_blob(statement, 3), "\x01\x00\xFF", 3) == 0);
    CHECK(sqlite3_column_type(statement, 4) == SQLITE_NULL);
    CHECK(sqlite3_stmt_busy(statement) == 1);
    CHECK(sqlite3_step(statement) == SQLITE_ROW);
    CHECK(sqlite3_column_type(statement, 2) == SQLITE_NULL);
    CHECK(sqlite3_column_bytes(statement, 3) == 5);
    CHECK(sqlite3_step(statement) == SQLITE_DONE);
    CHECK(sqlite3_db_handle(statement) == db);
    CHECK(sqlite3_next_stmt(db, NULL) == statement);
    CHECK(sqlite3_finalize(statement) == SQLITE_OK);
    CHECK(sqlite3_finalize(NULL) == SQLITE_OK);
}

/* --- the program's SQL functions, an aggregate, a collation ------------- */

static int calls_of_half;

static void half(sqlite3_context *context, int count, sqlite3_value **values)
{
    (void)count;
    calls_of_half++;
    if (sqlite3_value_type(values[0]) == SQLITE_NULL) {
        sqlite3_result_null(context);
        return;
    }
    sqlite3_result_double(context, sqlite3_value_double(values[0]) / 2);
}

/* A function that asks the database it was called from: the library
 * again, from the database's own stack. */
static void count_of(sqlite3_context *context, int count, sqlite3_value **values)
{
    (void)count;
    sqlite3 *db = sqlite3_context_db_handle(context);
    char *sql = sqlite3_mprintf("SELECT count(*) FROM %w", (const char *)sqlite3_value_text(values[0]));
    sqlite3_stmt *statement = NULL;
    if (sqlite3_prepare_v2(db, sql, -1, &statement, NULL) == SQLITE_OK && sqlite3_step(statement) == SQLITE_ROW) {
        sqlite3_result_int64(context, sqlite3_column_int64(statement, 0));
    } else {
        sqlite3_result_error(context, "count_of failed", -1);
    }
    sqlite3_finalize(statement);
    sqlite3_free(sql);
}

static void refuse(sqlite3_context *context, int count, sqlite3_value **values)
{
    (void)count, (void)values;
    sqlite3_result_error(context, "refused here", -1);
    sqlite3_result_error_code(context, SQLITE_CONSTRAINT);
}

struct product {
    double value;
    int rows;
};

static void product_step(sqlite3_context *context, int count, sqlite3_value **values)
{
    (void)count;
    struct product *p = sqlite3_aggregate_context(context, sizeof *p);
    if (p == NULL) return;
    if (p->rows++ == 0) p->value = 1;
    p->value *= sqlite3_value_double(values[0]);
}

static void product_final(sqlite3_context *context)
{
    struct product *p = sqlite3_aggregate_context(context, 0);
    if (p == NULL || p->rows == 0) {
        sqlite3_result_null(context);
        return;
    }
    sqlite3_result_double(context, p->value);
}

static int destroyed;

static void destroy(void *data)
{
    (void)data;
    destroyed++;
}

static int backwards(void *data, int a_length, const void *a, int b_length, const void *b)
{
    (void)data;
    int n = a_length < b_length ? a_length : b_length;
    int order = memcmp(a, b, (size_t)n);
    if (order == 0) order = a_length - b_length;
    return -order;
}

static void functions(sqlite3 *db)
{
    CHECK(sqlite3_create_function_v2(db, "half", 1, SQLITE_UTF8 | SQLITE_DETERMINISTIC, NULL, half, NULL, NULL, NULL) == SQLITE_OK);
    CHECK(sqlite3_create_function_v2(db, "count_of", 1, SQLITE_UTF8, NULL, count_of, NULL, NULL, destroy) == SQLITE_OK);
    CHECK(sqlite3_create_function(db, "refuse", 0, SQLITE_UTF8, NULL, refuse, NULL, NULL) == SQLITE_OK);
    CHECK(sqlite3_create_function(db, "product", 1, SQLITE_UTF8, NULL, NULL, product_step, product_final) == SQLITE_OK);
    CHECK(sqlite3_create_collation_v2(db, "backwards", SQLITE_UTF8, NULL, backwards, NULL) == SQLITE_OK);

    sqlite3_stmt *statement = NULL;
    CHECK(sqlite3_prepare_v2(db, "SELECT half(n), half(NULL), count_of('t') FROM t WHERE n = 9", -1, &statement, NULL) == SQLITE_OK);
    CHECK(sqlite3_step(statement) == SQLITE_ROW);
    CHECK(sqlite3_column_double(statement, 0) == 4.5);
    CHECK(sqlite3_column_type(statement, 1) == SQLITE_NULL);
    CHECK(sqlite3_column_int(statement, 2) == 100);
    sqlite3_finalize(statement);
    CHECK(calls_of_half == 2);

    CHECK(sqlite3_prepare_v2(db, "SELECT product(n) FROM t WHERE n <= 5", -1, &statement, NULL) == SQLITE_OK);
    CHECK(sqlite3_step(statement) == SQLITE_ROW);
    CHECK(sqlite3_column_double(statement, 0) == 120);
    sqlite3_finalize(statement);

    CHECK(sqlite3_prepare_v2(db, "SELECT group_concat(word, '') FROM (SELECT word FROM t WHERE n IN (1, 2, 3) ORDER BY word COLLATE backwards)", -1, &statement, NULL) == SQLITE_OK);
    CHECK(sqlite3_step(statement) == SQLITE_ROW);
    CHECK_TEXT((const char *)sqlite3_column_text(statement, 0), "w3w2w1");
    sqlite3_finalize(statement);

    CHECK(sqlite3_prepare_v2(db, "SELECT refuse()", -1, &statement, NULL) == SQLITE_OK);
    CHECK(sqlite3_step(statement) == SQLITE_CONSTRAINT);
    CHECK_TEXT(sqlite3_errmsg(db), "refused here");
    sqlite3_finalize(statement);

    /* A function replaced: the first one's destructor is called. */
    CHECK(sqlite3_create_function_v2(db, "count_of", 1, SQLITE_UTF8, NULL, NULL, NULL, NULL, NULL) == SQLITE_OK);
    CHECK(destroyed == 1);
}

/* --- an expression nested deep, from C's side -------------------------- */

static void depth(sqlite3 *db)
{
    static char sql[8192];
    size_t n = 0;
    int levels = 990;

    n += (size_t)snprintf(sql, sizeof sql, "SELECT ");
    for (int i = 0; i < levels; i++) {
        memcpy(sql + n, "1+(", 3);
        n += 3;
    }
    sql[n++] = '1';
    memset(sql + n, ')', (size_t)levels);
    n += (size_t)levels;
    sql[n] = 0;
    sqlite3_stmt *statement = NULL;
    CHECK(sqlite3_prepare_v2(db, sql, -1, &statement, NULL) == SQLITE_OK);
    CHECK(sqlite3_step(statement) == SQLITE_ROW);
    CHECK(sqlite3_column_int(statement, 0) == levels + 1);
    sqlite3_finalize(statement);
}

/* --- hooks -------------------------------------------------------------- */

static int commits, rollbacks, updates, traced, progress_calls;

static int on_commit(void *data)
{
    (void)data;
    commits++;
    return 0;
}

static void on_rollback(void *data)
{
    (void)data;
    rollbacks++;
}

static void on_update(void *data, int op, const char *schema, const char *table, sqlite3_int64 rowid)
{
    (void)data, (void)schema, (void)rowid;
    if (op == SQLITE_UPDATE && strcmp(table, "t") == 0) updates++;
}

static int on_trace(unsigned type, void *data, void *p, void *x)
{
    (void)data, (void)p, (void)x;
    if (type == SQLITE_TRACE_STMT) traced++;
    return 0;
}

static int on_progress(void *data)
{
    (void)data;
    return ++progress_calls > 5;
}

static int authorize(void *data, int action, const char *a, const char *b, const char *schema, const char *trigger)
{
    (void)data, (void)b, (void)schema, (void)trigger;
    if (action == SQLITE_DELETE && a != NULL && strcmp(a, "t") == 0) return SQLITE_DENY;
    return SQLITE_OK;
}

static void hooks(sqlite3 *db)
{
    sqlite3_commit_hook(db, on_commit, NULL);
    sqlite3_rollback_hook(db, on_rollback, NULL);
    sqlite3_update_hook(db, on_update, NULL);
    CHECK(sqlite3_trace_v2(db, SQLITE_TRACE_STMT, on_trace, NULL) == SQLITE_OK);
    CHECK(sqlite3_exec(db, "UPDATE t SET word = upper(word) WHERE n <= 4", NULL, NULL, NULL) == SQLITE_OK);
    CHECK(updates == 4);
    CHECK(commits == 1);
    CHECK(sqlite3_exec(db, "BEGIN; UPDATE t SET word = 'x' WHERE n = 5; ROLLBACK", NULL, NULL, NULL) == SQLITE_OK);
    CHECK(rollbacks == 1);
    CHECK(traced >= 4);
    CHECK(sqlite3_get_autocommit(db) == 1);
    sqlite3_commit_hook(db, NULL, NULL);
    sqlite3_rollback_hook(db, NULL, NULL);
    sqlite3_update_hook(db, NULL, NULL);
    sqlite3_trace_v2(db, 0, NULL, NULL);

    CHECK(sqlite3_set_authorizer(db, authorize, NULL) == SQLITE_OK);
    CHECK(sqlite3_exec(db, "DELETE FROM t", NULL, NULL, NULL) == SQLITE_AUTH);
    CHECK(sqlite3_set_authorizer(db, NULL, NULL) == SQLITE_OK);

    sqlite3_progress_handler(db, 1, on_progress, NULL);
    CHECK(sqlite3_exec(db, "WITH RECURSIVE c(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM c) SELECT count(*) FROM c", NULL, NULL, NULL) == SQLITE_INTERRUPT);
    sqlite3_progress_handler(db, 0, NULL, NULL);
    CHECK(sqlite3_is_interrupted(db) == 0);
}

/* --- settings: db_config through `...`, limits, client data -------------- */

static int client_destroyed;

static void client_destroy(void *data)
{
    (void)data;
    client_destroyed++;
}

static void settings(sqlite3 *db)
{
    int now = -1;
    CHECK(sqlite3_db_config(db, SQLITE_DBCONFIG_ENABLE_FKEY, 1, &now) == SQLITE_OK);
    CHECK(now == 1);
    CHECK(sqlite3_exec(db, "CREATE TABLE parent(id INTEGER PRIMARY KEY); CREATE TABLE child(p REFERENCES parent(id))", NULL, NULL, NULL) == SQLITE_OK);
    CHECK(sqlite3_exec(db, "INSERT INTO child VALUES (7)", NULL, NULL, NULL) == SQLITE_CONSTRAINT);
    CHECK(sqlite3_extended_errcode(db) == SQLITE_CONSTRAINT_FOREIGNKEY);
    now = -1;
    CHECK(sqlite3_db_config(db, SQLITE_DBCONFIG_DEFENSIVE, -1, &now) == SQLITE_OK);
    CHECK(now == 0);
    CHECK(sqlite3_db_config(db, SQLITE_DBCONFIG_MAINDBNAME, "main") == SQLITE_OK);

    CHECK(sqlite3_limit(db, SQLITE_LIMIT_LENGTH, -1) > 0);
    CHECK(sqlite3_extended_result_codes(db, 1) == SQLITE_OK);
    CHECK(sqlite3_busy_timeout(db, 100) == SQLITE_OK);
    CHECK_TEXT(sqlite3_db_name(db, 0), "main");
    CHECK(sqlite3_db_readonly(db, "main") == 0);
    CHECK(sqlite3_txn_state(db, NULL) == SQLITE_TXN_NONE);

    /* The library's own client data is the library's. */
    CHECK(sqlite3_set_clientdata(db, "sqlite.library", NULL, NULL) == SQLITE_MISUSE);
    CHECK(sqlite3_set_clientdata(db, "csqlite", &client_destroyed, client_destroy) == SQLITE_OK);
    CHECK(sqlite3_get_clientdata(db, "csqlite") == &client_destroyed);
}

/* --- blobs in place, a copy ------------------------------------------- */

static void blobs(sqlite3 *db)
{
    CHECK(sqlite3_exec(db, "CREATE TABLE pictures(id INTEGER PRIMARY KEY, data BLOB); INSERT INTO pictures VALUES (1, zeroblob(1000)), (2, x'0102')", NULL, NULL, NULL) == SQLITE_OK);
    sqlite3_blob *blob = NULL;
    CHECK(sqlite3_blob_open(db, "main", "pictures", "data", 1, 1, &blob) == SQLITE_OK);
    CHECK(sqlite3_blob_bytes(blob) == 1000);
    CHECK(sqlite3_blob_write(blob, "PowerOS", 7, 500) == SQLITE_OK);
    CHECK(sqlite3_blob_write(blob, "x", 1, 1000) == SQLITE_ERROR);
    char read[8] = { 0 };
    CHECK(sqlite3_blob_read(blob, read, 7, 500) == SQLITE_OK);
    CHECK_TEXT(read, "PowerOS");
    CHECK(sqlite3_blob_reopen(blob, 2) == SQLITE_OK);
    CHECK(sqlite3_blob_bytes(blob) == 2);
    CHECK(sqlite3_blob_close(blob) == SQLITE_OK);

    sqlite3_stmt *statement = NULL;
    CHECK(sqlite3_prepare_v2(db, "SELECT instr(data, CAST('PowerOS' AS BLOB)) FROM pictures WHERE id = 1", -1, &statement, NULL) == SQLITE_OK);
    CHECK(sqlite3_step(statement) == SQLITE_ROW);
    CHECK(sqlite3_column_int(statement, 0) == 501);
    sqlite3_finalize(statement);
}

static void copies(sqlite3 *db)
{
    sqlite3 *memory = NULL;
    CHECK(sqlite3_open(":memory:", &memory) == SQLITE_OK);
    sqlite3_backup *backup = sqlite3_backup_init(memory, "main", db, "main");
    CHECK(backup != NULL);
    int stepped;
    do {
        stepped = sqlite3_backup_step(backup, 2);
    } while (stepped == SQLITE_OK);
    CHECK(stepped == SQLITE_DONE);
    CHECK(sqlite3_backup_pagecount(backup) > 2);
    CHECK(sqlite3_backup_remaining(backup) == 0);
    CHECK(sqlite3_backup_finish(backup) == SQLITE_OK);
    struct rows rows = { 0, 0, "" };
    CHECK(sqlite3_exec(memory, "SELECT n FROM t", row, &rows, NULL) == SQLITE_OK);
    CHECK(rows.count == 100 && rows.sum == 5050);

    /* A database in memory written to a file whole, and serialized. */
    sqlite3_int64 size = 0;
    unsigned char *image = sqlite3_serialize(memory, "main", &size, 0);
    CHECK(image != NULL && size > 0 && size % 4096 == 0);
    if (image != NULL) CHECK(memcmp(image, "SQLite format 3", 16) == 0);
    sqlite3_free(image);
    CHECK(sqlite3_close(memory) == SQLITE_OK);
}

/* --- closing ------------------------------------------------------------- */

static void closing(void)
{
    sqlite3 *db = NULL;
    sqlite3_stmt *statement = NULL;

    forget("csqlite-close.db");
    CHECK(sqlite3_open_v2(path("csqlite-close.db"), &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, NULL) == SQLITE_OK);
    CHECK(sqlite3_prepare_v2(db, "SELECT 1", -1, &statement, NULL) == SQLITE_OK);
    /* A statement left: close refuses, close_v2 leaves the connection
     * until the statement is finalized. */
    CHECK(sqlite3_close(db) == SQLITE_BUSY);
    CHECK(sqlite3_close_v2(db) == SQLITE_OK);
    CHECK(sqlite3_step(statement) == SQLITE_ROW);
    CHECK(sqlite3_finalize(statement) == SQLITE_OK);
    forget("csqlite-close.db");

    /* Open failing: a handle all the same, to be asked and closed. */
    db = NULL;
    CHECK(sqlite3_open_v2(path("no-such-dir/x.db"), &db, SQLITE_OPEN_READONLY, NULL) == SQLITE_CANTOPEN);
    CHECK(db != NULL);
    CHECK(sqlite3_errcode(db) == SQLITE_CANTOPEN);
    CHECK(sqlite3_close(db) == SQLITE_OK);
    CHECK(sqlite3_close(NULL) == SQLITE_OK);
}

int main(int argc, char **argv)
{
    if (argc > 1) snprintf(directory, sizeof directory, "%s", argv[1]);
    library();
    formats();

    sqlite3 *db = NULL;
    forget("csqlite.db");
    forget("csqlite.db-journal");
    CHECK(sqlite3_open_v2(path("csqlite.db"), &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, NULL) == SQLITE_OK);
    if (db != NULL) {
        CHECK(strstr(sqlite3_db_filename(db, "main"), "csqlite.db") != NULL);
        executes(db);
        statements(db);
        functions(db);
        depth(db);
        hooks(db);
        settings(db);
        blobs(db);
        copies(db);
        CHECK(sqlite3_close(db) == SQLITE_OK);
        CHECK(client_destroyed == 1);
    }
    forget("csqlite.db");
    closing();
    return check_summary("csqlite");
}
