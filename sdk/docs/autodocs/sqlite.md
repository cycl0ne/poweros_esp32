# sqlite.library

sqlite.library's functions: SQLite's databases, opened by any task and
read and written by SQL (sdk.sqlite). Open it with
OpenLibrary("sqlite.library", 1). SQLite itself is in it, unchanged;
each call is the function of SQLite's C API its contract names. On the
64-bit machines alone.

Generated from the source by `./zig build autodoc`.

## Index

- [BackupSQLDatabase](#backupsqldatabase) - Copies one database whole into another.
- [BindSQLBlob](#bindsqlblob) - Gives a parameter bytes, as a blob.
- [BindSQLInteger](#bindsqlinteger) - Gives a parameter a whole number.
- [BindSQLNull](#bindsqlnull) - Makes a parameter NULL.
- [BindSQLNumber](#bindsqlnumber) - Gives a parameter a floating-point number.
- [BindSQLText](#bindsqltext) - Gives a parameter text.
- [ClearSQLBindings](#clearsqlbindings) - Makes every parameter of a statement NULL.
- [CloseSQLBlob](#closesqlblob) - Closes a blob.
- [CloseSQLDatabase](#closesqldatabase) - Closes a database and disposes of its statements.
- [CountSQLChanges](#countsqlchanges) - Answers how many rows a database's last change changed.
- [CountSQLColumns](#countsqlcolumns) - Answers how many columns a statement's rows have.
- [CountSQLParameters](#countsqlparameters) - Answers the largest number of a statement's parameters.
- [CreateSQLCollation](#createsqlcollation) - Makes a collation of the caller's for one database.
- [CreateSQLFunction](#createsqlfunction) - Makes an SQL function of the caller's for one database.
- [DisposeSQLStatement](#disposesqlstatement) - Gives a statement back.
- [ExecuteSQL](#executesql) - Runs every statement of a text, a hook called with each row.
- [FindSQLParameter](#findsqlparameter) - Answers the number of a parameter by its name.
- [GetSQLAggregate](#getsqlaggregate) - Answers memory kept for one run of an aggregate.
- [GetSQLBlob](#getsqlblob) - Answers a column of the row as bytes.
- [GetSQLBlobSize](#getsqlblobsize) - Answers how many bytes a blob has.
- [GetSQLColumnName](#getsqlcolumnname) - Answers the name of a statement's column.
- [GetSQLColumnType](#getsqlcolumntype) - Answers what a column of the row holds.
- [GetSQLInteger](#getsqlinteger) - Answers a column of the row as a whole number.
- [GetSQLNumber](#getsqlnumber) - Answers a column of the row as a floating-point number.
- [GetSQLText](#getsqltext) - Answers a column of the row as text.
- [GetSQLValueBlob](#getsqlvalueblob) - Answers a value as bytes.
- [GetSQLValueInteger](#getsqlvalueinteger) - Answers a value as a whole number.
- [GetSQLValueNumber](#getsqlvaluenumber) - Answers a value as a floating-point number.
- [GetSQLValueText](#getsqlvaluetext) - Answers a value as text.
- [GetSQLValueType](#getsqlvaluetype) - Answers what a value holds.
- [GetSQLiteVersion](#getsqliteversion) - Answers the version of SQLite in the library.
- [LastSQLRowID](#lastsqlrowid) - Answers the row ID of the row a database last inserted.
- [MoveSQLBlob](#movesqlblob) - Moves a blob to another row.
- [OpenSQLBlob](#opensqlblob) - Opens a blob of a row to be read and written in place.
- [OpenSQLDatabase](#opensqldatabase) - Opens a database file, or makes one.
- [PrepareSQL](#preparesql) - Compiles the first SQL statement of a text.
- [ReadSQLBlob](#readsqlblob) - Reads bytes of a blob.
- [ResetSQL](#resetsql) - Makes a statement ready to run again from its start.
- [SQLError](#sqlerror) - Says what a database's last call failed with.
- [SetSQLBusyTime](#setsqlbusytime) - Sets how long a database waits for a file another one has locked.
- [SetSQLResultBlob](#setsqlresultblob) - Makes a function's answer bytes, a blob.
- [SetSQLResultError](#setsqlresulterror) - Makes a function fail.
- [SetSQLResultInteger](#setsqlresultinteger) - Makes a function's answer a whole number.
- [SetSQLResultNull](#setsqlresultnull) - Makes a function's answer NULL.
- [SetSQLResultNumber](#setsqlresultnumber) - Makes a function's answer a floating-point number.
- [SetSQLResultText](#setsqlresulttext) - Makes a function's answer text.
- [StepSQL](#stepsql) - Runs a statement to its next row.
- [WriteSQLBlob](#writesqlblob) - Writes bytes into a blob.
- [sqlite3_aggregate_context](#sqlite3_aggregate_context) - Obtain Aggregate Function Context.
- [sqlite3_aggregate_count](#sqlite3_aggregate_count) - Deprecated Functions.
- [sqlite3_autovacuum_pages](#sqlite3_autovacuum_pages) - Autovacuum Compaction Amount Callback.
- [sqlite3_backup_finish](#sqlite3_backup_finish) - Online Backup API.
- [sqlite3_backup_init](#sqlite3_backup_init) - Online Backup API.
- [sqlite3_backup_pagecount](#sqlite3_backup_pagecount) - Online Backup API.
- [sqlite3_backup_remaining](#sqlite3_backup_remaining) - Online Backup API.
- [sqlite3_backup_step](#sqlite3_backup_step) - Online Backup API.
- [sqlite3_bind_blob](#sqlite3_bind_blob) - Binding Values To Prepared Statements.
- [sqlite3_bind_blob64](#sqlite3_bind_blob64) - Binding Values To Prepared Statements.
- [sqlite3_bind_double](#sqlite3_bind_double) - Binding Values To Prepared Statements.
- [sqlite3_bind_int](#sqlite3_bind_int) - Binding Values To Prepared Statements.
- [sqlite3_bind_int64](#sqlite3_bind_int64) - Binding Values To Prepared Statements.
- [sqlite3_bind_null](#sqlite3_bind_null) - Binding Values To Prepared Statements.
- [sqlite3_bind_parameter_count](#sqlite3_bind_parameter_count) - Number Of SQL Parameters.
- [sqlite3_bind_parameter_index](#sqlite3_bind_parameter_index) - Index Of A Parameter With A Given Name.
- [sqlite3_bind_parameter_name](#sqlite3_bind_parameter_name) - Name Of A Host Parameter.
- [sqlite3_bind_pointer](#sqlite3_bind_pointer) - Binding Values To Prepared Statements.
- [sqlite3_bind_text](#sqlite3_bind_text) - Binding Values To Prepared Statements.
- [sqlite3_bind_text16](#sqlite3_bind_text16) - Binding Values To Prepared Statements.
- [sqlite3_bind_text64](#sqlite3_bind_text64) - Binding Values To Prepared Statements.
- [sqlite3_bind_value](#sqlite3_bind_value) - Binding Values To Prepared Statements.
- [sqlite3_bind_zeroblob](#sqlite3_bind_zeroblob) - Binding Values To Prepared Statements.
- [sqlite3_bind_zeroblob64](#sqlite3_bind_zeroblob64) - Binding Values To Prepared Statements.
- [sqlite3_blob_bytes](#sqlite3_blob_bytes) - Return The Size Of An Open BLOB.
- [sqlite3_blob_close](#sqlite3_blob_close) - Close A BLOB Handle.
- [sqlite3_blob_open](#sqlite3_blob_open) - Open A BLOB For Incremental I/O.
- [sqlite3_blob_read](#sqlite3_blob_read) - Read Data From A BLOB Incrementally.
- [sqlite3_blob_reopen](#sqlite3_blob_reopen) - Move a BLOB Handle to a New Row.
- [sqlite3_blob_write](#sqlite3_blob_write) - Write Data Into A BLOB Incrementally.
- [sqlite3_busy_handler](#sqlite3_busy_handler) - Register A Callback To Handle SQLITE_BUSY Errors.
- [sqlite3_busy_timeout](#sqlite3_busy_timeout) - Set A Busy Timeout.
- [sqlite3_changes](#sqlite3_changes) - Count The Number Of Rows Modified.
- [sqlite3_changes64](#sqlite3_changes64) - Count The Number Of Rows Modified.
- [sqlite3_clear_bindings](#sqlite3_clear_bindings) - Reset All Bindings On A Prepared Statement.
- [sqlite3_close](#sqlite3_close) - Closing A Database Connection.
- [sqlite3_close_v2](#sqlite3_close_v2) - Closing A Database Connection.
- [sqlite3_collation_needed](#sqlite3_collation_needed) - Collation Needed Callbacks.
- [sqlite3_collation_needed16](#sqlite3_collation_needed16) - Collation Needed Callbacks.
- [sqlite3_column_blob](#sqlite3_column_blob) - Result Values From A Query.
- [sqlite3_column_bytes](#sqlite3_column_bytes) - Result Values From A Query.
- [sqlite3_column_bytes16](#sqlite3_column_bytes16) - Result Values From A Query.
- [sqlite3_column_count](#sqlite3_column_count) - Number Of Columns In A Result Set.
- [sqlite3_column_decltype](#sqlite3_column_decltype) - Declared Datatype Of A Query Result.
- [sqlite3_column_decltype16](#sqlite3_column_decltype16) - Declared Datatype Of A Query Result.
- [sqlite3_column_double](#sqlite3_column_double) - Result Values From A Query.
- [sqlite3_column_int](#sqlite3_column_int) - Result Values From A Query.
- [sqlite3_column_int64](#sqlite3_column_int64) - Result Values From A Query.
- [sqlite3_column_name](#sqlite3_column_name) - Column Names In A Result Set.
- [sqlite3_column_name16](#sqlite3_column_name16) - Column Names In A Result Set.
- [sqlite3_column_text](#sqlite3_column_text) - Result Values From A Query.
- [sqlite3_column_text16](#sqlite3_column_text16) - Result Values From A Query.
- [sqlite3_column_type](#sqlite3_column_type) - Result Values From A Query.
- [sqlite3_column_value](#sqlite3_column_value) - Result Values From A Query.
- [sqlite3_commit_hook](#sqlite3_commit_hook) - Commit And Rollback Notification Callbacks.
- [sqlite3_compileoption_get](#sqlite3_compileoption_get) - Run-Time Library Compilation Options Diagnostics.
- [sqlite3_compileoption_used](#sqlite3_compileoption_used) - Run-Time Library Compilation Options Diagnostics.
- [sqlite3_complete](#sqlite3_complete) - Determine If An SQL Statement Is Complete.
- [sqlite3_complete16](#sqlite3_complete16) - Determine If An SQL Statement Is Complete.
- [sqlite3_context_db_handle](#sqlite3_context_db_handle) - Database Connection For Functions.
- [sqlite3_create_collation](#sqlite3_create_collation) - Define New Collating Sequences.
- [sqlite3_create_collation16](#sqlite3_create_collation16) - Define New Collating Sequences.
- [sqlite3_create_collation_v2](#sqlite3_create_collation_v2) - Define New Collating Sequences.
- [sqlite3_create_filename](#sqlite3_create_filename) - Create and Destroy VFS Filenames.
- [sqlite3_create_function](#sqlite3_create_function) - Create Or Redefine SQL Functions.
- [sqlite3_create_function16](#sqlite3_create_function16) - Create Or Redefine SQL Functions.
- [sqlite3_create_function_v2](#sqlite3_create_function_v2) - Create Or Redefine SQL Functions.
- [sqlite3_create_module](#sqlite3_create_module) - Register A Virtual Table Implementation.
- [sqlite3_create_module_v2](#sqlite3_create_module_v2) - Register A Virtual Table Implementation.
- [sqlite3_create_window_function](#sqlite3_create_window_function) - Create Or Redefine SQL Functions.
- [sqlite3_data_count](#sqlite3_data_count) - Number of columns in a result set.
- [sqlite3_database_file_object](#sqlite3_database_file_object) - Database File Corresponding To A Journal.
- [sqlite3_db_cacheflush](#sqlite3_db_cacheflush) - Flush caches to disk mid-transaction.
- [sqlite3_db_filename](#sqlite3_db_filename) - Return The Filename For A Database Connection.
- [sqlite3_db_handle](#sqlite3_db_handle) - Find The Database Handle Of A Prepared Statement.
- [sqlite3_db_mutex](#sqlite3_db_mutex) - Retrieve the mutex for a database connection.
- [sqlite3_db_name](#sqlite3_db_name) - Return The Schema Name For A Database Connection.
- [sqlite3_db_readonly](#sqlite3_db_readonly) - Determine if a database is read-only.
- [sqlite3_db_release_memory](#sqlite3_db_release_memory) - Free Memory Used By A Database Connection.
- [sqlite3_db_status](#sqlite3_db_status) - Database Connection Status.
- [sqlite3_declare_vtab](#sqlite3_declare_vtab) - Declare The Schema Of A Virtual Table.
- [sqlite3_deserialize](#sqlite3_deserialize) - Deserialize a database.
- [sqlite3_drop_modules](#sqlite3_drop_modules) - Remove Unnecessary Virtual Table Implementations.
- [sqlite3_enable_shared_cache](#sqlite3_enable_shared_cache) - Enable Or Disable Shared Pager Cache.
- [sqlite3_errcode](#sqlite3_errcode) - Error Codes And Messages.
- [sqlite3_errmsg](#sqlite3_errmsg) - Error Codes And Messages.
- [sqlite3_errmsg16](#sqlite3_errmsg16) - Error Codes And Messages.
- [sqlite3_error_offset](#sqlite3_error_offset) - Error Codes And Messages.
- [sqlite3_errstr](#sqlite3_errstr) - Error Codes And Messages.
- [sqlite3_exec](#sqlite3_exec) - One-Step Query Execution Interface.
- [sqlite3_expanded_sql](#sqlite3_expanded_sql) - Retrieving Statement SQL.
- [sqlite3_expired](#sqlite3_expired) - Deprecated Functions.
- [sqlite3_extended_errcode](#sqlite3_extended_errcode) - Error Codes And Messages.
- [sqlite3_extended_result_codes](#sqlite3_extended_result_codes) - Enable Or Disable Extended Result Codes.
- [sqlite3_file_control](#sqlite3_file_control) - Low-Level Control Of Database Files.
- [sqlite3_filename_database](#sqlite3_filename_database) - Translate filenames.
- [sqlite3_filename_journal](#sqlite3_filename_journal) - Translate filenames.
- [sqlite3_filename_wal](#sqlite3_filename_wal) - Translate filenames.
- [sqlite3_finalize](#sqlite3_finalize) - Destroy A Prepared Statement Object.
- [sqlite3_free](#sqlite3_free) - Memory Allocation Subsystem.
- [sqlite3_free_filename](#sqlite3_free_filename) - Create and Destroy VFS Filenames.
- [sqlite3_free_table](#sqlite3_free_table) - Convenience Routines For Running Queries.
- [sqlite3_get_autocommit](#sqlite3_get_autocommit) - Test For Auto-Commit Mode.
- [sqlite3_get_auxdata](#sqlite3_get_auxdata) - Function Auxiliary Data.
- [sqlite3_get_clientdata](#sqlite3_get_clientdata) - Database Connection Client Data.
- [sqlite3_get_table](#sqlite3_get_table) - Convenience Routines For Running Queries.
- [sqlite3_global_recover](#sqlite3_global_recover) - Deprecated Functions.
- [sqlite3_hard_heap_limit64](#sqlite3_hard_heap_limit64) - Impose A Limit On Heap Size.
- [sqlite3_initialize](#sqlite3_initialize) - Initialize The SQLite Library.
- [sqlite3_interrupt](#sqlite3_interrupt) - Interrupt A Long-Running Query.
- [sqlite3_is_interrupted](#sqlite3_is_interrupted) - Interrupt A Long-Running Query.
- [sqlite3_keyword_check](#sqlite3_keyword_check) - SQL Keyword Checking.
- [sqlite3_keyword_count](#sqlite3_keyword_count) - SQL Keyword Checking.
- [sqlite3_keyword_name](#sqlite3_keyword_name) - SQL Keyword Checking.
- [sqlite3_last_insert_rowid](#sqlite3_last_insert_rowid) - Last Insert Rowid.
- [sqlite3_libversion](#sqlite3_libversion) - Run-Time Library Version Numbers.
- [sqlite3_libversion_number](#sqlite3_libversion_number) - Run-Time Library Version Numbers.
- [sqlite3_limit](#sqlite3_limit) - Run-time Limits.
- [sqlite3_malloc](#sqlite3_malloc) - Memory Allocation Subsystem.
- [sqlite3_malloc64](#sqlite3_malloc64) - Memory Allocation Subsystem.
- [sqlite3_memory_alarm](#sqlite3_memory_alarm) - Deprecated Functions.
- [sqlite3_memory_highwater](#sqlite3_memory_highwater) - Memory Allocator Statistics.
- [sqlite3_memory_used](#sqlite3_memory_used) - Memory Allocator Statistics.
- [sqlite3_msize](#sqlite3_msize) - Memory Allocation Subsystem.
- [sqlite3_mutex_alloc](#sqlite3_mutex_alloc) - Mutexes.
- [sqlite3_mutex_enter](#sqlite3_mutex_enter) - Mutexes.
- [sqlite3_mutex_free](#sqlite3_mutex_free) - Mutexes.
- [sqlite3_mutex_leave](#sqlite3_mutex_leave) - Mutexes.
- [sqlite3_mutex_try](#sqlite3_mutex_try) - Mutexes.
- [sqlite3_next_stmt](#sqlite3_next_stmt) - Find the next prepared statement.
- [sqlite3_open](#sqlite3_open) - Opening A New Database Connection.
- [sqlite3_open16](#sqlite3_open16) - Opening A New Database Connection.
- [sqlite3_open_v2](#sqlite3_open_v2) - Opening A New Database Connection.
- [sqlite3_overload_function](#sqlite3_overload_function) - Overload A Function For A Virtual Table.
- [sqlite3_prepare](#sqlite3_prepare) - Compiling An SQL Statement.
- [sqlite3_prepare16](#sqlite3_prepare16) - Compiling An SQL Statement.
- [sqlite3_prepare16_v2](#sqlite3_prepare16_v2) - Compiling An SQL Statement.
- [sqlite3_prepare16_v3](#sqlite3_prepare16_v3) - Compiling An SQL Statement.
- [sqlite3_prepare_v2](#sqlite3_prepare_v2) - Compiling An SQL Statement.
- [sqlite3_prepare_v3](#sqlite3_prepare_v3) - Compiling An SQL Statement.
- [sqlite3_profile](#sqlite3_profile) - Deprecated Tracing And Profiling Functions.
- [sqlite3_progress_handler](#sqlite3_progress_handler) - Query Progress Callbacks.
- [sqlite3_randomness](#sqlite3_randomness) - Pseudo-Random Number Generator.
- [sqlite3_realloc](#sqlite3_realloc) - Memory Allocation Subsystem.
- [sqlite3_realloc64](#sqlite3_realloc64) - Memory Allocation Subsystem.
- [sqlite3_release_memory](#sqlite3_release_memory) - Attempt To Free Heap Memory.
- [sqlite3_reset](#sqlite3_reset) - Reset A Prepared Statement Object.
- [sqlite3_result_blob](#sqlite3_result_blob) - Setting The Result Of An SQL Function.
- [sqlite3_result_blob64](#sqlite3_result_blob64) - Setting The Result Of An SQL Function.
- [sqlite3_result_double](#sqlite3_result_double) - Setting The Result Of An SQL Function.
- [sqlite3_result_error](#sqlite3_result_error) - Setting The Result Of An SQL Function.
- [sqlite3_result_error16](#sqlite3_result_error16) - Setting The Result Of An SQL Function.
- [sqlite3_result_error_code](#sqlite3_result_error_code) - Setting The Result Of An SQL Function.
- [sqlite3_result_error_nomem](#sqlite3_result_error_nomem) - Setting The Result Of An SQL Function.
- [sqlite3_result_error_toobig](#sqlite3_result_error_toobig) - Setting The Result Of An SQL Function.
- [sqlite3_result_int](#sqlite3_result_int) - Setting The Result Of An SQL Function.
- [sqlite3_result_int64](#sqlite3_result_int64) - Setting The Result Of An SQL Function.
- [sqlite3_result_null](#sqlite3_result_null) - Setting The Result Of An SQL Function.
- [sqlite3_result_pointer](#sqlite3_result_pointer) - Setting The Result Of An SQL Function.
- [sqlite3_result_subtype](#sqlite3_result_subtype) - Setting The Subtype Of An SQL Function.
- [sqlite3_result_text](#sqlite3_result_text) - Setting The Result Of An SQL Function.
- [sqlite3_result_text16](#sqlite3_result_text16) - Setting The Result Of An SQL Function.
- [sqlite3_result_text16be](#sqlite3_result_text16be) - Setting The Result Of An SQL Function.
- [sqlite3_result_text16le](#sqlite3_result_text16le) - Setting The Result Of An SQL Function.
- [sqlite3_result_text64](#sqlite3_result_text64) - Setting The Result Of An SQL Function.
- [sqlite3_result_value](#sqlite3_result_value) - Setting The Result Of An SQL Function.
- [sqlite3_result_zeroblob](#sqlite3_result_zeroblob) - Setting The Result Of An SQL Function.
- [sqlite3_result_zeroblob64](#sqlite3_result_zeroblob64) - Setting The Result Of An SQL Function.
- [sqlite3_rollback_hook](#sqlite3_rollback_hook) - Commit And Rollback Notification Callbacks.
- [sqlite3_serialize](#sqlite3_serialize) - Serialize a database.
- [sqlite3_set_authorizer](#sqlite3_set_authorizer) - Compile-Time Authorization Callbacks.
- [sqlite3_set_auxdata](#sqlite3_set_auxdata) - Function Auxiliary Data.
- [sqlite3_set_clientdata](#sqlite3_set_clientdata) - Database Connection Client Data.
- [sqlite3_set_last_insert_rowid](#sqlite3_set_last_insert_rowid) - Set the Last Insert Rowid value.
- [sqlite3_shutdown](#sqlite3_shutdown) - Initialize The SQLite Library.
- [sqlite3_sleep](#sqlite3_sleep) - Suspend Execution For A Short Time.
- [sqlite3_soft_heap_limit](#sqlite3_soft_heap_limit) - Deprecated Soft Heap Limit Interface.
- [sqlite3_soft_heap_limit64](#sqlite3_soft_heap_limit64) - Impose A Limit On Heap Size.
- [sqlite3_sourceid](#sqlite3_sourceid) - Run-Time Library Version Numbers.
- [sqlite3_sql](#sqlite3_sql) - Retrieving Statement SQL.
- [sqlite3_status](#sqlite3_status) - SQLite Runtime Status.
- [sqlite3_status64](#sqlite3_status64) - SQLite Runtime Status.
- [sqlite3_step](#sqlite3_step) - Evaluate An SQL Statement.
- [sqlite3_stmt_busy](#sqlite3_stmt_busy) - Determine If A Prepared Statement Has Been Reset.
- [sqlite3_stmt_explain](#sqlite3_stmt_explain) - Change The EXPLAIN Setting For A Prepared Statement.
- [sqlite3_stmt_isexplain](#sqlite3_stmt_isexplain) - Query The EXPLAIN Setting For A Prepared Statement.
- [sqlite3_stmt_readonly](#sqlite3_stmt_readonly) - Determine If An SQL Statement Writes The Database.
- [sqlite3_stmt_status](#sqlite3_stmt_status) - Prepared Statement Status.
- [sqlite3_str_append](#sqlite3_str_append) - Add Content To A Dynamic String.
- [sqlite3_str_appendall](#sqlite3_str_appendall) - Add Content To A Dynamic String.
- [sqlite3_str_appendchar](#sqlite3_str_appendchar) - Add Content To A Dynamic String.
- [sqlite3_str_errcode](#sqlite3_str_errcode) - Status Of A Dynamic String.
- [sqlite3_str_finish](#sqlite3_str_finish) - Finalize A Dynamic String.
- [sqlite3_str_length](#sqlite3_str_length) - Status Of A Dynamic String.
- [sqlite3_str_new](#sqlite3_str_new) - Create A New Dynamic String Object.
- [sqlite3_str_reset](#sqlite3_str_reset) - Add Content To A Dynamic String.
- [sqlite3_str_value](#sqlite3_str_value) - Status Of A Dynamic String.
- [sqlite3_strglob](#sqlite3_strglob) - String Globbing.
- [sqlite3_stricmp](#sqlite3_stricmp) - String Comparison.
- [sqlite3_strlike](#sqlite3_strlike) - String LIKE Matching.
- [sqlite3_strnicmp](#sqlite3_strnicmp) - String Comparison.
- [sqlite3_system_errno](#sqlite3_system_errno) - Low-level system error code.
- [sqlite3_table_column_metadata](#sqlite3_table_column_metadata) - Extract Metadata About A Column Of A Table.
- [sqlite3_thread_cleanup](#sqlite3_thread_cleanup) - Deprecated Functions.
- [sqlite3_threadsafe](#sqlite3_threadsafe) - Test To See If The Library Is Threadsafe.
- [sqlite3_total_changes](#sqlite3_total_changes) - Total Number Of Rows Modified.
- [sqlite3_total_changes64](#sqlite3_total_changes64) - Total Number Of Rows Modified.
- [sqlite3_trace](#sqlite3_trace) - Deprecated Tracing And Profiling Functions.
- [sqlite3_trace_v2](#sqlite3_trace_v2) - SQL Trace Hook.
- [sqlite3_transfer_bindings](#sqlite3_transfer_bindings) - Deprecated Functions.
- [sqlite3_txn_state](#sqlite3_txn_state) - Determine the transaction state of a database.
- [sqlite3_update_hook](#sqlite3_update_hook) - Data Change Notification Callbacks.
- [sqlite3_uri_boolean](#sqlite3_uri_boolean) - Obtain Values For URI Parameters.
- [sqlite3_uri_int64](#sqlite3_uri_int64) - Obtain Values For URI Parameters.
- [sqlite3_uri_key](#sqlite3_uri_key) - Obtain Values For URI Parameters.
- [sqlite3_uri_parameter](#sqlite3_uri_parameter) - Obtain Values For URI Parameters.
- [sqlite3_user_data](#sqlite3_user_data) - User Data For Functions.
- [sqlite3_value_blob](#sqlite3_value_blob) - Obtaining SQL Values.
- [sqlite3_value_bytes](#sqlite3_value_bytes) - Obtaining SQL Values.
- [sqlite3_value_bytes16](#sqlite3_value_bytes16) - Obtaining SQL Values.
- [sqlite3_value_double](#sqlite3_value_double) - Obtaining SQL Values.
- [sqlite3_value_dup](#sqlite3_value_dup) - Copy And Free SQL Values.
- [sqlite3_value_encoding](#sqlite3_value_encoding) - Report the internal text encoding state of an sqlite3_value object.
- [sqlite3_value_free](#sqlite3_value_free) - Copy And Free SQL Values.
- [sqlite3_value_frombind](#sqlite3_value_frombind) - Obtaining SQL Values.
- [sqlite3_value_int](#sqlite3_value_int) - Obtaining SQL Values.
- [sqlite3_value_int64](#sqlite3_value_int64) - Obtaining SQL Values.
- [sqlite3_value_nochange](#sqlite3_value_nochange) - Obtaining SQL Values.
- [sqlite3_value_numeric_type](#sqlite3_value_numeric_type) - Obtaining SQL Values.
- [sqlite3_value_pointer](#sqlite3_value_pointer) - Obtaining SQL Values.
- [sqlite3_value_subtype](#sqlite3_value_subtype) - Finding The Subtype Of SQL Values.
- [sqlite3_value_text](#sqlite3_value_text) - Obtaining SQL Values.
- [sqlite3_value_text16](#sqlite3_value_text16) - Obtaining SQL Values.
- [sqlite3_value_text16be](#sqlite3_value_text16be) - Obtaining SQL Values.
- [sqlite3_value_text16le](#sqlite3_value_text16le) - Obtaining SQL Values.
- [sqlite3_value_type](#sqlite3_value_type) - Obtaining SQL Values.
- [sqlite3_vtab_collation](#sqlite3_vtab_collation) - Determine The Collation For a Virtual Table Constraint.
- [sqlite3_vtab_distinct](#sqlite3_vtab_distinct) - Determine if a virtual table query is DISTINCT.
- [sqlite3_vtab_in](#sqlite3_vtab_in) - Identify and handle IN constraints in xBestIndex.
- [sqlite3_vtab_in_first](#sqlite3_vtab_in_first) - Find all elements on the right-hand side of an IN constraint.
- [sqlite3_vtab_in_next](#sqlite3_vtab_in_next) - Find all elements on the right-hand side of an IN constraint.
- [sqlite3_vtab_nochange](#sqlite3_vtab_nochange) - Determine If Virtual Table Column Access Is For UPDATE.
- [sqlite3_vtab_on_conflict](#sqlite3_vtab_on_conflict) - Determine The Virtual Table Conflict Policy.
- [sqlite3_vtab_rhs_value](#sqlite3_vtab_rhs_value) - Constraint values in xBestIndex().
- [sqlite3_wal_autocheckpoint](#sqlite3_wal_autocheckpoint) - Configure an auto-checkpoint.
- [sqlite3_wal_checkpoint](#sqlite3_wal_checkpoint) - Checkpoint a database.
- [sqlite3_wal_checkpoint_v2](#sqlite3_wal_checkpoint_v2) - Checkpoint a database.
- [sqlite3_wal_hook](#sqlite3_wal_hook) - Write-Ahead Log Commit Hook.
- [sqlite_config](#sqlite_config) - Answers SQLITE_MISUSE: SQLite is configured by the library alone.
- [sqlite_db_vconfig](#sqlite_db_vconfig) - Sets, or asks, a setting of a database, its values in a va_list.
- [sqlite_str_vappendf](#sqlite_str_vappendf) - Writes text by a format and a va_list onto the end of a string.
- [sqlite_vlog](#sqlite_vlog) - Writes a line by a format and a va_list to SQLite's log.
- [sqlite_vmprintf](#sqlite_vmprintf) - Writes text by a format and a va_list, into memory of SQLite's.
- [sqlite_vsnprintf](#sqlite_vsnprintf) - Writes text by a format and a va_list into the caller's buffer.
- [sqlite_vtab_vconfig](#sqlite_vtab_vconfig) - Sets a setting of the virtual table being made, its value in a va_list.

## BackupSQLDatabase

Copies one database whole into another.

**SYNOPSIS**

```zig
fn BackupSQLDatabase(base: *SQLiteBase, database: ?*sqlite.Database, name: ?[*:0]const u8, source: ?*sqlite.Database, source_name: ?[*:0]const u8) i32
```

**SINCE**

1.1. LVO -184.

**INPUTS**

- `database`: the database copied into.
- `name`: which of its schemas: "main", "temp" or one attached; null
  for "main".
- `source`: the database copied from; not `database`.
- `source_name`: which of its schemas; null for "main".

**RESULT**

`SQLITE_OK` when the copy is whole. `SQLITE_BUSY` or `SQLITE_LOCKED`
when a lock kept it out - `database`'s busy time, or `source`'s, ran
out -, `SQLITE_READONLY` when the destination cannot be written,
another failure as SQLite says it, the text in `SQLError` of
`database`; `SQLITE_MISUSE` for a null database.

**BEHAVIOR**

`sqlite3_backup_init`, `sqlite3_backup_step` of every page, and
`sqlite3_backup_finish`: the destination is what the source was, page
for page, its own content gone, in one transaction of the
destination's. A copy that fails leaves the destination as it was. A
database in memory saved to a file, and one read from a file into
memory, are this call.

**CONTEXT**

- Waits: yes: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`OpenSQLDatabase`; `sqlite3_backup_step` for a copy in steps

## BindSQLBlob

Gives a parameter bytes, as a blob.

**SYNOPSIS**

```zig
fn BindSQLBlob(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32, data: ?*const anyopaque, length: i32) i32
```

**SINCE**

1.0. LVO -76.

**INPUTS**

- `statement`: the statement.
- `index`: the parameter's number, from 1: a `?` the next number,
  `?NNN` the number NNN, a name the number `FindSQLParameter` answers.
- `data`: the bytes; null for `length` zero bytes.
- `length`: how many.

**RESULT**

`SQLITE_OK`; `SQLITE_RANGE` for a number the statement has no
parameter of; `SQLITE_MISUSE` for a null statement, or one in the
middle of its rows - reset it first.
`SQLITE_NOMEM` without memory for the copy; `SQLITE_TOOBIG` for a blob
larger than SQLite takes.

**BEHAVIOR**

`sqlite3_bind_blob` with `SQLITE_TRANSIENT`, the bytes copied before
the call answers; `sqlite3_bind_zeroblob` for null `data`. A length
below 0 is 0.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**OWNERSHIP**

The bytes stay the caller's, and may go once the call answers.

**BUGS**

None known.

**SEE ALSO**

`BindSQLText`, `GetSQLBlob`

## BindSQLInteger

Gives a parameter a whole number.

**SYNOPSIS**

```zig
fn BindSQLInteger(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32, value: i64) i32
```

**SINCE**

1.0. LVO -64.

**INPUTS**

- `statement`: the statement.
- `index`: the parameter's number, from 1: a `?` the next number,
  `?NNN` the number NNN, a name the number `FindSQLParameter` answers.
- `value`: the number.

**RESULT**

`SQLITE_OK`; `SQLITE_RANGE` for a number the statement has no
parameter of; `SQLITE_MISUSE` for a null statement, or one in the
middle of its rows - reset it first.

**BEHAVIOR**

`sqlite3_bind_int64`. The value is the parameter's until it is given
another, or `ClearSQLBindings` makes it NULL.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`BindSQLNumber`, `BindSQLText`, `FindSQLParameter`

## BindSQLNull

Makes a parameter NULL.

**SYNOPSIS**

```zig
fn BindSQLNull(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32) i32
```

**SINCE**

1.0. LVO -80.

**INPUTS**

- `statement`: the statement.
- `index`: the parameter's number, from 1: a `?` the next number,
  `?NNN` the number NNN, a name the number `FindSQLParameter` answers.

**RESULT**

`SQLITE_OK`; `SQLITE_RANGE` for a number the statement has no
parameter of; `SQLITE_MISUSE` for a null statement, or one in the
middle of its rows - reset it first.

**BEHAVIOR**

`sqlite3_bind_null`. A parameter nothing was bound to is NULL
already.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`ClearSQLBindings`

## BindSQLNumber

Gives a parameter a floating-point number.

**SYNOPSIS**

```zig
fn BindSQLNumber(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32, value: f64) i32
```

**SINCE**

1.0. LVO -68.

**INPUTS**

- `statement`: the statement.
- `index`: the parameter's number, from 1: a `?` the next number,
  `?NNN` the number NNN, a name the number `FindSQLParameter` answers.
- `value`: the number.

**RESULT**

`SQLITE_OK`; `SQLITE_RANGE` for a number the statement has no
parameter of; `SQLITE_MISUSE` for a null statement, or one in the
middle of its rows - reset it first.

**BEHAVIOR**

`sqlite3_bind_double`. A NaN is bound as NULL, as SQLite has it.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`BindSQLInteger`, `GetSQLNumber`

## BindSQLText

Gives a parameter text.

**SYNOPSIS**

```zig
fn BindSQLText(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32, text: [*]const u8, length: i32) i32
```

**SINCE**

1.0. LVO -72.

**INPUTS**

- `statement`: the statement.
- `index`: the parameter's number, from 1: a `?` the next number,
  `?NNN` the number NNN, a name the number `FindSQLParameter` answers.
- `text`: UTF-8.
- `length`: its bytes; `SQL_TERMINATED` (or any number below 0) for
  text that ends at its NUL.

**RESULT**

`SQLITE_OK`; `SQLITE_RANGE` for a number the statement has no
parameter of; `SQLITE_MISUSE` for a null statement, or one in the
middle of its rows - reset it first.
`SQLITE_NOMEM` without memory for the copy; `SQLITE_TOOBIG` for text
longer than SQLite takes (1 000 000 000 bytes).

**BEHAVIOR**

`sqlite3_bind_text` with `SQLITE_TRANSIENT`: the text is copied
before the call answers. A NUL inside the first `length` bytes is
kept, and is part of the value.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**OWNERSHIP**

The text stays the caller's, and may go once the call answers.

**BUGS**

None known.

**SEE ALSO**

`BindSQLBlob`, `GetSQLText`

## ClearSQLBindings

Makes every parameter of a statement NULL.

**SYNOPSIS**

```zig
fn ClearSQLBindings(base: *SQLiteBase, statement: ?*sqlite.Statement) i32
```

**SINCE**

1.0. LVO -56.

**INPUTS**

- `statement`: the statement.

**RESULT**

`SQLITE_OK`; `SQLITE_MISUSE` for a null statement.

**BEHAVIOR**

`sqlite3_clear_bindings`. What a parameter was given goes; a statement
in the middle of its rows is not reset by it.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`ResetSQL`, `BindSQLNull`

## CloseSQLBlob

Closes a blob.

**SYNOPSIS**

```zig
fn CloseSQLBlob(base: *SQLiteBase, blob: ?*sqlite.Blob) i32
```

**SINCE**

1.1. LVO -208.

**INPUTS**

- `blob`: the blob; null does nothing.

**RESULT**

`SQLITE_OK`; the code of the last read or write that failed, or of
committing what was written when the blob wrote outside a transaction
of the caller's.

**BEHAVIOR**

`sqlite3_blob_close`. The blob is gone whatever it answers.

**CONTEXT**

- Waits: yes: for SQLite's lock of the database, held while another
  task is in a call on it, and for the file's handler.
- Interrupts: not from an interrupt.
- Locks: none of the library's; SQLite's mutex of the database, taken
  and given back.
- Process: a Task will do.

**SEE ALSO**

`OpenSQLBlob`

## CloseSQLDatabase

Closes a database and disposes of its statements.

**SYNOPSIS**

```zig
fn CloseSQLDatabase(base: *SQLiteBase, database: ?*sqlite.Database) void
```

**SINCE**

1.0. LVO -24.

**INPUTS**

- `database`: as `OpenSQLDatabase` answered it; null does nothing.

**RESULT**

None.

**BEHAVIOR**

Every statement of the database not yet disposed of is (`sqlite3_finalize`),
a transaction left open is rolled back, and the connection is closed
(`sqlite3_close`): the file and its locks are given back, and so is
every byte of memory the database had.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  for the file's handler.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**OWNERSHIP**

The database and its statements are gone when the call answers: no
other task may be in a call on them, or start one.

**BUGS**

None known.

**SEE ALSO**

`OpenSQLDatabase`, `DisposeSQLStatement`

## CountSQLChanges

Answers how many rows a database's last change changed.

**SYNOPSIS**

```zig
fn CountSQLChanges(base: *SQLiteBase, database: ?*sqlite.Database) i64
```

**SINCE**

1.0. LVO -36.

**INPUTS**

- `database`: the database.

**RESULT**

How many rows the most recent `INSERT`, `UPDATE` or `DELETE` that
ran to its end changed, inserted or deleted; 0 for a null
database.

**BEHAVIOR**

`sqlite3_changes64`: the rows of the statement itself, not those its
triggers or foreign keys changed beside them.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`LastSQLRowID`, `StepSQL`

## CountSQLColumns

Answers how many columns a statement's rows have.

**SYNOPSIS**

```zig
fn CountSQLColumns(base: *SQLiteBase, statement: ?*sqlite.Statement) i32
```

**SINCE**

1.0. LVO -92.

**INPUTS**

- `statement`: the statement.

**RESULT**

The number of columns; 0 for a statement that answers no rows -
an `INSERT`, a `CREATE` - and for a null statement.

**BEHAVIOR**

`sqlite3_column_count`: known once the statement is compiled, before
it runs.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`GetSQLColumnName`, `GetSQLColumnType`

## CountSQLParameters

Answers the largest number of a statement's parameters.

**SYNOPSIS**

```zig
fn CountSQLParameters(base: *SQLiteBase, statement: ?*sqlite.Statement) i32
```

**SINCE**

1.0. LVO -88.

**INPUTS**

- `statement`: the statement.

**RESULT**

The highest parameter number; 0 for a statement without parameters
and for a null statement.

**BEHAVIOR**

`sqlite3_bind_parameter_count`. With `?NNN` in the text numbers may
be left out: `?3` alone makes 3.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`FindSQLParameter`

## CreateSQLCollation

Makes a collation of the caller's for one database.

**SYNOPSIS**

```zig
fn CreateSQLCollation(base: *SQLiteBase, database: ?*sqlite.Database, name: [*:0]const u8, hook: ?*utility.Hook) i32
```

**SINCE**

1.1. LVO -180.

**INPUTS**

- `database`: the database it is made for.
- `name`: its name in SQL (`ORDER BY title COLLATE name`); case is not
  told apart.
- `hook`: called with no object and a `CollationMessage` as its
  message, to order two texts: it answers below 0, 0 or above 0 - an
  `isize` in the `usize` - as the first sorts before, with or after the
  second. Null takes the collation of the name away.

**RESULT**

`SQLITE_OK`; `SQLITE_BUSY` while a statement of the database runs,
`SQLITE_MISUSE` for a null database, the text in `SQLError`.

**BEHAVIOR**

`sqlite3_create_collation_v2`, UTF-8, the hook its argument. SQLite
counts on the order being one: the same two texts always ordered
alike, a before b and b before c putting a before c. An index made
with a collation reads wrong if the order changes. The hook runs on
the database's stack, inside the statement's step.

**CONTEXT**

- Waits: yes: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**OWNERSHIP**

The hook stays the caller's, and is used until the collation is
replaced, taken away or its database closed.

**SEE ALSO**

`CreateSQLFunction`

## CreateSQLFunction

Makes an SQL function of the caller's for one database.

**SYNOPSIS**

```zig
fn CreateSQLFunction(base: *SQLiteBase, database: ?*sqlite.Database, name: [*:0]const u8, arguments: i32, flags: u32, hook: ?*utility.Hook) i32
```

**SINCE**

1.1. LVO -128.

**INPUTS**

- `database`: the database it is made for.
- `name`: its name in SQL, at most 255 bytes of UTF-8; case is not
  told apart.
- `arguments`: how many it takes, up to 127; -1 for any number.
- `flags`: `SQL_AGGREGATE` for an aggregate, which `sum` and `count`
  are, and any of `SQLITE_DETERMINISTIC`, `SQLITE_DIRECTONLY`,
  `SQLITE_INNOCUOUS`; other bits are passed over.
- `hook`: called with a `Context` as its object and a
  `FunctionMessage` as its message: `SQL_CALL` once for each call of a
  function, `SQL_STEP` for each row of an aggregate's group and
  `SQL_FINAL` at its end. It sets the answer with the `SetSQLResult...`
  calls and reads the arguments with the `GetSQLValue...` calls; what it
  answers is not read. Null takes a function of the name and number of
  arguments away.

**RESULT**

`SQLITE_OK`; `SQLITE_BUSY` while a statement of the database runs,
`SQLITE_MISUSE` for a null database, a name too long or a number of
arguments out of range, the text in `SQLError`.

**BEHAVIOR**

`sqlite3_create_function_v2`, UTF-8, the hook its user data. One
name may have a function for each number of arguments; one made again
with the same name and number replaces the one there. The hook runs on
the database's stack, inside the statement's step, and may call the
library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**OWNERSHIP**

The hook stays the caller's, and is used until the function is
replaced, taken away or its database closed.

**EXAMPLES**

```zig
fn half(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const sl: *SQLiteBase = @ptrCast(@alignCast(hook.data.?));
    const call: *sqlite.FunctionMessage = @ptrCast(@alignCast(message.?));
    sl.SetSQLResultNumber(@ptrCast(object), sl.GetSQLValueNumber(call.values[0]) / 2);
    return 0;
}
var hook: utility.Hook = .{ .entry = &half, .data = sl };
_ = sl.CreateSQLFunction(db, "half", 1, sqlite.SQLITE_DETERMINISTIC, &hook);
```

**SEE ALSO**

`GetSQLValueInteger`, `SetSQLResultInteger`, `GetSQLAggregate`,
`CreateSQLCollation`

## DisposeSQLStatement

Gives a statement back.

**SYNOPSIS**

```zig
fn DisposeSQLStatement(base: *SQLiteBase, statement: ?*sqlite.Statement) void
```

**SINCE**

1.0. LVO -60.

**INPUTS**

- `statement`: the statement; null does nothing.

**RESULT**

None.

**BEHAVIOR**

`sqlite3_finalize`: the statement is stopped where it is - a change
it was making is rolled back, unless it ran to its end - and freed.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**OWNERSHIP**

The statement is gone when the call answers, and so is every text and
blob its columns answered. The statement `ExecuteSQL` hands its hook is
the library's, and is not given back by this call.

**BUGS**

None known.

**SEE ALSO**

`PrepareSQL`, `CloseSQLDatabase`

## ExecuteSQL

Runs every statement of a text, a hook called with each row.

**SYNOPSIS**

```zig
fn ExecuteSQL(base: *SQLiteBase, database: ?*sqlite.Database, text: [*:0]const u8, hook: ?*utility.Hook) i32
```

**SINCE**

1.0. LVO -120.

**INPUTS**

- `database`: the database.
- `text`: SQL, any number of statements, `;` between them.
- `hook`: called for each row a statement answers, with the statement
  as its object and no message; null when the rows are not wanted.

**RESULT**

`SQLITE_OK` when every statement ran to its end. Otherwise the first
failure, the statements after it not run - its text in `SQLError` -,
`SQLITE_ABORT` when the hook answered nonzero, and `SQLITE_MISUSE` for
a null database.

**BEHAVIOR**

What `sqlite3_exec` does, the hook given the statement rather than
the row as text: it reads the columns with the `GetSQL...` calls,
`CountSQLColumns` and `GetSQLColumnName`, as of a statement of its
own, and answers 0 to go on. A statement is compiled, run to its end
and given back before the next is compiled, so one may change what
the next one finds - `CREATE TABLE`, then `INSERT` into it.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  for the file's handler.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**OWNERSHIP**

The statement the hook gets is the library's, for the call: not to be
kept, disposed of, reset or stepped.

**EXAMPLES**

```zig
fn row(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    _ = message;
    const sl: *SQLiteBase = @ptrCast(@alignCast(hook.data.?));
    const name = sl.GetSQLText(@ptrCast(object), 0, null) orelse "";
    ...
    return 0;
}
var hook: utility.Hook = .{ .entry = &row, .data = sl };
_ = sl.ExecuteSQL(db, "CREATE TABLE t(name); INSERT INTO t VALUES ('one'); SELECT name FROM t;", &hook);
```

**BUGS**

None known.

**SEE ALSO**

`PrepareSQL`, `StepSQL`, `SQLError`

## FindSQLParameter

Answers the number of a parameter by its name.

**SYNOPSIS**

```zig
fn FindSQLParameter(base: *SQLiteBase, statement: ?*sqlite.Statement, name: [*:0]const u8) i32
```

**SINCE**

1.0. LVO -84.

**INPUTS**

- `statement`: the statement.
- `name`: the name as the text has it, its first character with it:
  `":title"`, `"@title"`, `"$title"`, `"?7"`.

**RESULT**

The parameter's number, from 1; 0 when the statement has no
parameter of that name, and for a null statement.

**BEHAVIOR**

`sqlite3_bind_parameter_index`. The name is compared byte for
byte.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`CountSQLParameters`, `BindSQLText`

## GetSQLAggregate

Answers memory kept for one run of an aggregate.

**SYNOPSIS**

```zig
fn GetSQLAggregate(base: *SQLiteBase, context: ?*sqlite.Context, bytes: i32) ?*anyopaque
```

**SINCE**

1.1. LVO -132.

**INPUTS**

- `context`: the object an aggregate's hook was handed.
- `bytes`: how many it wants; at its first call, the memory's size.

**RESULT**

The memory, zeroed at the first call of a run, the same memory at each
call after it; null without memory, for a null context, and at
`SQL_FINAL` of a run that had no row when `bytes` is 0.

**BEHAVIOR**

`sqlite3_aggregate_context`. One run is one group of rows: the memory
is new for each and given back after its `SQL_FINAL`.

**CONTEXT**

- Waits: no.
- Interrupts: not from an interrupt.
- Locks: none; it is called from the function's hook, while the
  statement that called the function runs.
- Process: a Task will do.

**OWNERSHIP**

SQLite's, for the run.

**EXAMPLES**

```zig
// SQL_STEP: add up; SQL_FINAL: answer the sum.
const sum: *i64 = @ptrCast(@alignCast(sl.GetSQLAggregate(context, 8) orelse return 0));
```

**SEE ALSO**

`CreateSQLFunction`

## GetSQLBlob

Answers a column of the row as bytes.

**SYNOPSIS**

```zig
fn GetSQLBlob(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32, length: ?*i32) ?*const anyopaque
```

**SINCE**

1.0. LVO -116.

**INPUTS**

- `statement`: the statement, its last step answered `SQLITE_ROW`.
- `column`: the column, from 0.
- `length`: set to the count of bytes; null when that is not
  wanted.

**RESULT**

The bytes: a blob's, text's without a NUL, a number's as SQL writes
it. Null for NULL, for a blob of no bytes, without memory, and for a
null statement, `length` then 0.

**BEHAVIOR**

`sqlite3_column_blob`, then `sqlite3_column_bytes`.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**OWNERSHIP**

The statement's: good until its next step, reset or disposal, or the
next `GetSQLText` of the same column.

**BUGS**

None known.

**SEE ALSO**

`GetSQLText`, `BindSQLBlob`

## GetSQLBlobSize

Answers how many bytes a blob has.

**SYNOPSIS**

```zig
fn GetSQLBlobSize(base: *SQLiteBase, blob: ?*sqlite.Blob) i32
```

**SINCE**

1.1. LVO -200.

**INPUTS**

- `blob`: the blob.

**RESULT**

Its bytes; 0 for a blob that expired and for a null blob.

**BEHAVIOR**

`sqlite3_blob_bytes`.

**CONTEXT**

- Waits: yes: for SQLite's lock of the database, held while another
  task is in a call on it, and for the file's handler.
- Interrupts: not from an interrupt.
- Locks: none of the library's; SQLite's mutex of the database, taken
  and given back.
- Process: a Task will do.

**SEE ALSO**

`OpenSQLBlob`, `ReadSQLBlob`

## GetSQLColumnName

Answers the name of a statement's column.

**SYNOPSIS**

```zig
fn GetSQLColumnName(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32) ?[*:0]const u8
```

**SINCE**

1.0. LVO -96.

**INPUTS**

- `statement`: the statement.
- `column`: the column, from 0.

**RESULT**

The name, UTF-8; null past the last column, without memory, and for
a null statement.

**BEHAVIOR**

`sqlite3_column_name`: the `AS` name a column was given, or else
SQLite's own for it - the column's name for a column of a table, the
expression's text for an expression.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**OWNERSHIP**

The statement's, until it is compiled again or disposed of.

**BUGS**

None known.

**SEE ALSO**

`CountSQLColumns`

## GetSQLColumnType

Answers what a column of the row holds.

**SYNOPSIS**

```zig
fn GetSQLColumnType(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32) i32
```

**SINCE**

1.0. LVO -100.

**INPUTS**

- `statement`: the statement, its last step answered `SQLITE_ROW`.
- `column`: the column, from 0.

**RESULT**

`SQLITE_INTEGER`, `SQLITE_FLOAT`, `SQLITE_TEXT`, `SQLITE_BLOB` or
`SQLITE_NULL`; `SQLITE_NULL` past the last column and for a null
statement.

**BEHAVIOR**

`sqlite3_column_type`: what the value is, not the column's declared
type - one column holds values of any kind, row by row. Ask before
another `GetSQL...` call on the column: reading a number as text
makes it text.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`GetSQLInteger`, `GetSQLText`

## GetSQLInteger

Answers a column of the row as a whole number.

**SYNOPSIS**

```zig
fn GetSQLInteger(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32) i64
```

**SINCE**

1.0. LVO -104.

**INPUTS**

- `statement`: the statement, its last step answered `SQLITE_ROW`.
- `column`: the column, from 0.

**RESULT**

The value as a whole number: a float cut toward zero (to the
nearest end for one too large), text read as SQL reads a number at
its start, 0 for NULL, a blob or text without one; 0 for a null
statement.

**BEHAVIOR**

`sqlite3_column_int64`.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`GetSQLNumber`, `GetSQLColumnType`

## GetSQLNumber

Answers a column of the row as a floating-point number.

**SYNOPSIS**

```zig
fn GetSQLNumber(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32) f64
```

**SINCE**

1.0. LVO -108.

**INPUTS**

- `statement`: the statement, its last step answered `SQLITE_ROW`.
- `column`: the column, from 0.

**RESULT**

The value as a double: a whole number converted, text read as SQL
reads a number at its start, 0 for NULL, a blob or text without one;
0 for a null statement.

**BEHAVIOR**

`sqlite3_column_double`.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`GetSQLInteger`, `GetSQLColumnType`

## GetSQLText

Answers a column of the row as text.

**SYNOPSIS**

```zig
fn GetSQLText(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32, length: ?*i32) ?[*:0]const u8
```

**SINCE**

1.0. LVO -112.

**INPUTS**

- `statement`: the statement, its last step answered `SQLITE_ROW`.
- `column`: the column, from 0.
- `length`: set to the text's bytes, without its NUL; null when that
  is not wanted.

**RESULT**

The text, UTF-8, with a NUL after it: a number written as SQL writes
it, a blob's bytes as they are. Null for NULL, without memory, and for
a null statement, `length` then 0.

**BEHAVIOR**

`sqlite3_column_text`, then `sqlite3_column_bytes`. A number read
as text is text from then on in this row: `GetSQLColumnType` answers
`SQLITE_TEXT` for it. Text may hold a NUL of its own; the length
counts past it.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**OWNERSHIP**

The statement's: good until its next step, reset or disposal, or the
next `GetSQLBlob` of the same column.

**BUGS**

None known.

**SEE ALSO**

`GetSQLBlob`, `GetSQLColumnType`, `BindSQLText`

## GetSQLValueBlob

Answers a value as bytes.

**SYNOPSIS**

```zig
fn GetSQLValueBlob(base: *SQLiteBase, value: ?*sqlite.Value, length: ?*i32) ?*const anyopaque
```

**SINCE**

1.1. LVO -152.

**INPUTS**

- `value`: one of the values a function's hook was handed.
- `length`: set to how many bytes; null when that is not wanted.

**RESULT**

The bytes: a blob's, text's UTF-8, a number's as it is written. Null
for NULL, for a blob of no bytes, without memory, and for a null
value, `length` then 0.

**BEHAVIOR**

`sqlite3_value_blob`, then `sqlite3_value_bytes`.

**CONTEXT**

- Waits: no.
- Interrupts: not from an interrupt.
- Locks: none; it is called from the function's hook, while the
  statement that called the function runs.
- Process: a Task will do.

**OWNERSHIP**

The value's: good until the hook returns, or the value is read
another way.

**SEE ALSO**

`GetSQLValueText`, `GetSQLValueType`

## GetSQLValueInteger

Answers a value as a whole number.

**SYNOPSIS**

```zig
fn GetSQLValueInteger(base: *SQLiteBase, value: ?*sqlite.Value) i64
```

**SINCE**

1.1. LVO -140.

**INPUTS**

- `value`: one of the values a function's hook was handed.

**RESULT**

The number: text read as SQL reads a number, a floating-point number
cut toward 0 within the range of an `i64`, NULL as 0; 0 for a null
value.

**BEHAVIOR**

`sqlite3_value_int64`.

**CONTEXT**

- Waits: no.
- Interrupts: not from an interrupt.
- Locks: none; it is called from the function's hook, while the
  statement that called the function runs.
- Process: a Task will do.

**SEE ALSO**

`CreateSQLFunction`, `GetSQLValueText`, `GetSQLValueBlob`

## GetSQLValueNumber

Answers a value as a floating-point number.

**SYNOPSIS**

```zig
fn GetSQLValueNumber(base: *SQLiteBase, value: ?*sqlite.Value) f64
```

**SINCE**

1.1. LVO -144.

**INPUTS**

- `value`: one of the values a function's hook was handed.

**RESULT**

The number, NULL as 0; 0 for a null value.

**BEHAVIOR**

`sqlite3_value_double`.

**CONTEXT**

- Waits: no.
- Interrupts: not from an interrupt.
- Locks: none; it is called from the function's hook, while the
  statement that called the function runs.
- Process: a Task will do.

**SEE ALSO**

`CreateSQLFunction`, `GetSQLValueText`, `GetSQLValueBlob`

## GetSQLValueText

Answers a value as text.

**SYNOPSIS**

```zig
fn GetSQLValueText(base: *SQLiteBase, value: ?*sqlite.Value, length: ?*i32) ?[*:0]const u8
```

**SINCE**

1.1. LVO -148.

**INPUTS**

- `value`: one of the values a function's hook was handed.
- `length`: set to the text's bytes, without its NUL; null when that
  is not wanted.

**RESULT**

The text, UTF-8, with a NUL after it: a number written as SQL writes
it, a blob's bytes as they are. Null for NULL, without memory, and for
a null value, `length` then 0.

**BEHAVIOR**

`sqlite3_value_text`, then `sqlite3_value_bytes`. Text may hold a NUL
of its own; the length counts past it.

**CONTEXT**

- Waits: no.
- Interrupts: not from an interrupt.
- Locks: none; it is called from the function's hook, while the
  statement that called the function runs.
- Process: a Task will do.

**OWNERSHIP**

The value's: good until the hook returns, or the value is read
another way.

**SEE ALSO**

`GetSQLValueBlob`, `GetSQLValueType`

## GetSQLValueType

Answers what a value holds.

**SYNOPSIS**

```zig
fn GetSQLValueType(base: *SQLiteBase, value: ?*sqlite.Value) i32
```

**SINCE**

1.1. LVO -136.

**INPUTS**

- `value`: one of the values a function's hook was handed.

**RESULT**

`SQLITE_INTEGER`, `SQLITE_FLOAT`, `SQLITE_TEXT`, `SQLITE_BLOB` or
`SQLITE_NULL`; `SQLITE_NULL` for a null value.

**BEHAVIOR**

`sqlite3_value_type`.

**CONTEXT**

- Waits: no.
- Interrupts: not from an interrupt.
- Locks: none; it is called from the function's hook, while the
  statement that called the function runs.
- Process: a Task will do.

**SEE ALSO**

`CreateSQLFunction`, `GetSQLValueText`, `GetSQLValueBlob`

## GetSQLiteVersion

Answers the version of SQLite in the library.

**SYNOPSIS**

```zig
fn GetSQLiteVersion(base: *SQLiteBase) [*:0]const u8
```

**SINCE**

1.0. LVO -124.

**INPUTS**

None.

**RESULT**

SQLite's version, "3.49.1" for instance.

**BEHAVIOR**

`sqlite3_libversion`. The library's own version is its `Version`;
this is the version of SQLite inside it, which says what SQL and
which file formats it knows.

**CONTEXT**

- Waits: no.
- Interrupts: not from an interrupt.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The library's text, for as long as the library is open.

**BUGS**

None known.

**SEE ALSO**

`OpenSQLDatabase`

## LastSQLRowID

Answers the row ID of the row a database last inserted.

**SYNOPSIS**

```zig
fn LastSQLRowID(base: *SQLiteBase, database: ?*sqlite.Database) i64
```

**SINCE**

1.0. LVO -32.

**INPUTS**

- `database`: the database.

**RESULT**

The `rowid` of the row the database's most recent `INSERT` into a
table with row IDs made, by any task; 0 before any, and for a null
database.

**BEHAVIOR**

`sqlite3_last_insert_rowid`. An `INSERT` that failed leaves it as it
was; so does one made by a trigger, once the statement that ran the
trigger is done.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`CountSQLChanges`, `StepSQL`

## MoveSQLBlob

Moves a blob to another row.

**SYNOPSIS**

```zig
fn MoveSQLBlob(base: *SQLiteBase, blob: ?*sqlite.Blob, row: i64) i32
```

**SINCE**

1.1. LVO -204.

**INPUTS**

- `blob`: the blob.
- `row`: the other row's row ID.

**RESULT**

`SQLITE_OK`; `SQLITE_ERROR` when there is no such row or its column
holds no blob or text - the blob then expired -, `SQLITE_MISUSE` for a
null blob.

**BEHAVIOR**

`sqlite3_blob_reopen`: the same table and column, another row;
quicker than closing and opening.

**CONTEXT**

- Waits: yes: for SQLite's lock of the database, held while another
  task is in a call on it, and for the file's handler.
- Interrupts: not from an interrupt.
- Locks: none of the library's; SQLite's mutex of the database, taken
  and given back.
- Process: a Task will do.

**SEE ALSO**

`OpenSQLBlob`, `CloseSQLBlob`

## OpenSQLBlob

Opens a blob of a row to be read and written in place.

**SYNOPSIS**

```zig
fn OpenSQLBlob(base: *SQLiteBase, database: ?*sqlite.Database, schema: ?[*:0]const u8, table: [*:0]const u8, column: [*:0]const u8, row: i64, flags: u32, blob: *?*sqlite.Blob) i32
```

**SINCE**

1.1. LVO -188.

**INPUTS**

- `database`: the database.
- `schema`: "main", "temp" or one attached; null for "main".
- `table`: the table.
- `column`: the column, of the blob or text.
- `row`: the row's row ID.
- `flags`: `SQL_BLOB_WRITE` to write it too; 0 to read it.
- `blob`: set to the blob, or to null.

**RESULT**

`SQLITE_OK`, the blob in `blob`. `SQLITE_ERROR` when there is no such
table, column or row, or the column is part of an index, a key or is
generated; `SQLITE_READONLY` to write a database opened to be read;
`SQLITE_MISUSE` for a null database. The text in `SQLError`.

**BEHAVIOR**

`sqlite3_blob_open`: the value's bytes read and written where they are
in the file, a part at a time, without the whole of it in memory. Its
size is the value's and stays: `WriteSQLBlob` changes bytes, not how
many. A change of the row by other means makes the blob expire: its
reads and writes then fail with `SQLITE_ABORT`.

**CONTEXT**

- Waits: yes: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**OWNERSHIP**

The blob is the caller's, given back with `CloseSQLBlob`; the database
stays open until it is.

**SEE ALSO**

`ReadSQLBlob`, `WriteSQLBlob`, `GetSQLBlobSize`, `MoveSQLBlob`,
`CloseSQLBlob`

## OpenSQLDatabase

Opens a database file, or makes one.

**SYNOPSIS**

```zig
fn OpenSQLDatabase(base: *SQLiteBase, name: [*:0]const u8, flags: u32, code: ?*i32) ?*sqlite.Database
```

**SINCE**

1.0. LVO -20.

**INPUTS**

- `name`: the file, by dos's name (`Work:data/notes.db`, or a name
  in the current directory); `":memory:"` for a database in memory
  alone, `""` for one in a temporary file of its own.
- `flags`: `SQLITE_OPEN_READONLY`, or `SQLITE_OPEN_READWRITE` with or
  without `SQLITE_OPEN_CREATE`; with them `SQLITE_OPEN_URI`,
  `SQLITE_OPEN_MEMORY` and `SQLITE_OPEN_EXRESCODE`. 0 is
  `SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE`, as `sqlite3_open` has
  it.
- `code`: set to `SQLITE_OK`, or to why the database could not be
  opened; null when that is not wanted.

**RESULT**

The database, to be closed with `CloseSQLDatabase`. Null when it
cannot be opened: `SQLITE_CANTOPEN` for a file that is not there or
cannot be made, `SQLITE_NOMEM` without memory, `SQLITE_MISUSE` for
flags that are none of the three, in `code`.

**BEHAVIOR**

`sqlite3_open_v2` with SQLite's own VFS for PowerOS. The name is
made whole from the caller's current directory, so the journal SQLite
keeps beside it while it writes - its name with `-journal` after it -
is found again from anywhere. The file is not read yet: a file that
is not a database says so at the first statement that reads it
(`SQLITE_NOTADB`). A file whose protection forbids writing is opened
to be read. Other flags than the ones above are left out.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  for the file's handler.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**OWNERSHIP**

The database is the caller's until `CloseSQLDatabase`. Any task may
use it, one call at a time; the name stays the caller's.

**EXAMPLES**

```zig
var code: i32 = 0;
const db = sl.OpenSQLDatabase("RAM:notes.db", 0, &code) orelse return code;
defer sl.CloseSQLDatabase(db);
```

**BUGS**

None known.

**SEE ALSO**

`CloseSQLDatabase`, `SQLError`, `PrepareSQL`, `ExecuteSQL`

## PrepareSQL

Compiles the first SQL statement of a text.

**SYNOPSIS**

```zig
fn PrepareSQL(base: *SQLiteBase, database: ?*sqlite.Database, text: [*]const u8, length: i32, statement: *?*sqlite.Statement, rest: ?*?[*]const u8) i32
```

**SINCE**

1.0. LVO -44.

**INPUTS**

- `database`: the database it is compiled for.
- `text`: SQL, UTF-8.
- `length`: its bytes; `SQL_TERMINATED` (or any number below 0) for
  text that ends at its NUL. A NUL ends the text in any case.
- `statement`: set to the statement, or to null.
- `rest`: set past the end of the statement compiled, where the next
  one in the text begins; null when that is not wanted.

**RESULT**

`SQLITE_OK`, the statement in `statement` - null there when the
text holds none, only blanks or comments. Otherwise SQLite's code,
`statement` null: `SQLITE_ERROR` for SQL that is wrong, with its text
in `SQLError`; `SQLITE_MISUSE` for a null database.

**BEHAVIOR**

`sqlite3_prepare_v2`. The tables and columns are looked up in the
database's schema, which is read for the first time here if it has not
been. The statement is compiled again of itself when the schema
changes before it runs. Nesting is as deep as SQLite allows it - an
expression 1000 deep -, on the database's own stack, whatever is left
of the caller's.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  for the file's handler.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**OWNERSHIP**

The statement is the caller's, given back with `DisposeSQLStatement`,
or with its database by `CloseSQLDatabase`. The text stays the
caller's: the statement keeps a copy.

**BUGS**

None known.

**SEE ALSO**

`StepSQL`, `DisposeSQLStatement`, `ExecuteSQL`

## ReadSQLBlob

Reads bytes of a blob.

**SYNOPSIS**

```zig
fn ReadSQLBlob(base: *SQLiteBase, blob: ?*sqlite.Blob, buffer: *anyopaque, length: i32, offset: i32) i32
```

**SINCE**

1.1. LVO -192.

**INPUTS**

- `blob`: the blob.
- `buffer`: where they go.
- `length`: how many.
- `offset`: from which byte, counted from 0.

**RESULT**

`SQLITE_OK`; `SQLITE_ERROR` for bytes past the blob's end, `SQLITE_ABORT`
for a blob that expired, `SQLITE_MISUSE` for a null blob.

**BEHAVIOR**

`sqlite3_blob_read`.

**CONTEXT**

- Waits: yes: for SQLite's lock of the database, held while another
  task is in a call on it, and for the file's handler.
- Interrupts: not from an interrupt.
- Locks: none of the library's; SQLite's mutex of the database, taken
  and given back.
- Process: a Task will do.

**SEE ALSO**

`OpenSQLBlob`, `CloseSQLBlob`

## ResetSQL

Makes a statement ready to run again from its start.

**SYNOPSIS**

```zig
fn ResetSQL(base: *SQLiteBase, statement: ?*sqlite.Statement) i32
```

**SINCE**

1.0. LVO -52.

**INPUTS**

- `statement`: the statement.

**RESULT**

`SQLITE_OK`; the failure of the statement's last step, if it
failed; `SQLITE_MISUSE` for a null statement.

**BEHAVIOR**

`sqlite3_reset`. The values bound to the parameters are kept;
`ClearSQLBindings` makes them NULL. A statement left in the middle of
its rows holds the database's file locked for reading until it is
reset, run to its end, or disposed of.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`StepSQL`, `ClearSQLBindings`

## SQLError

Says what a database's last call failed with.

**SYNOPSIS**

```zig
fn SQLError(base: *SQLiteBase, database: ?*sqlite.Database, message: ?*?[*:0]const u8) i32
```

**SINCE**

1.0. LVO -28.

**INPUTS**

- `database`: the database.
- `message`: set to SQLite's text of the failure, in English; null
  when that is not wanted.

**RESULT**

The code of the database's last call - of `OpenSQLDatabase`'s
statements and of the calls with a statement of it - that failed:
`SQLITE_OK` after one that did not, `SQLITE_MISUSE` for a null
database. The extended code when the database was opened with
`SQLITE_OPEN_EXRESCODE`.

**BEHAVIOR**

`sqlite3_errcode` and `sqlite3_errmsg`. The text is the database's
and stays until its next call; "not an error" with `SQLITE_OK`. A
stop asked for by `ExecuteSQL`'s hook is no failure of SQLite's, and
is not what this answers.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`OpenSQLDatabase`, `StepSQL`, `ExecuteSQL`

## SetSQLBusyTime

Sets how long a database waits for a file another one has locked.

**SYNOPSIS**

```zig
fn SetSQLBusyTime(base: *SQLiteBase, database: ?*sqlite.Database, milliseconds: u32) i32
```

**SINCE**

1.0. LVO -40.

**INPUTS**

- `database`: the database.
- `milliseconds`: how long; 0 not at all.

**RESULT**

`SQLITE_OK`; `SQLITE_MISUSE` for a null database.

**BEHAVIOR**

`sqlite3_busy_timeout`. A statement that finds the file locked by
another database - in another program, or in this one - tries again,
sleeping between the tries, until the time has run out, and only
then answers `SQLITE_BUSY`. 0, the default, answers it at once.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`StepSQL`, `ExecuteSQL`

## SetSQLResultBlob

Makes a function's answer bytes, a blob.

**SYNOPSIS**

```zig
fn SetSQLResultBlob(base: *SQLiteBase, context: ?*sqlite.Context, data: ?*const anyopaque, length: i32) void
```

**SINCE**

1.1. LVO -168.

**INPUTS**

- `context`: the object the function's hook was handed.
- `data`: the bytes; null for `length` zero bytes.
- `length`: how many; below 0 is 0.

**RESULT**

None.

**BEHAVIOR**

`sqlite3_result_blob`, the bytes copied before it returns;
`sqlite3_result_zeroblob` for null `data`. The last of these calls in a hook is the answer; nothing
for a null context.

**CONTEXT**

- Waits: no.
- Interrupts: not from an interrupt.
- Locks: none; it is called from the function's hook, while the
  statement that called the function runs.
- Process: a Task will do.

**SEE ALSO**

`CreateSQLFunction`, `SetSQLResultError`

## SetSQLResultError

Makes a function fail.

**SYNOPSIS**

```zig
fn SetSQLResultError(base: *SQLiteBase, context: ?*sqlite.Context, message: [*:0]const u8, code: i32) void
```

**SINCE**

1.1. LVO -176.

**INPUTS**

- `context`: the object the function's hook was handed.
- `message`: what failed, copied; `SQLError` answers it.
- `code`: the code the statement fails with; 0 for `SQLITE_ERROR`.

**RESULT**

None.

**BEHAVIOR**

`sqlite3_result_error`, and `sqlite3_result_error_code` with a code.
The statement that called the function stops at the row with the
failure: `StepSQL` answers the code. The last of these calls in a hook is the answer; nothing
for a null context.

**CONTEXT**

- Waits: no.
- Interrupts: not from an interrupt.
- Locks: none; it is called from the function's hook, while the
  statement that called the function runs.
- Process: a Task will do.

**SEE ALSO**

`CreateSQLFunction`, `SetSQLResultError`

## SetSQLResultInteger

Makes a function's answer a whole number.

**SYNOPSIS**

```zig
fn SetSQLResultInteger(base: *SQLiteBase, context: ?*sqlite.Context, value: i64) void
```

**SINCE**

1.1. LVO -156.

**INPUTS**

- `context`: the object the function's hook was handed.
- `value`: the number.

**RESULT**

None.

**BEHAVIOR**

`sqlite3_result_int64`. The last of these calls in a hook is the answer; nothing
for a null context.

**CONTEXT**

- Waits: no.
- Interrupts: not from an interrupt.
- Locks: none; it is called from the function's hook, while the
  statement that called the function runs.
- Process: a Task will do.

**SEE ALSO**

`CreateSQLFunction`, `SetSQLResultError`

## SetSQLResultNull

Makes a function's answer NULL.

**SYNOPSIS**

```zig
fn SetSQLResultNull(base: *SQLiteBase, context: ?*sqlite.Context) void
```

**SINCE**

1.1. LVO -172.

**INPUTS**

- `context`: the object the function's hook was handed.

**RESULT**

None.

**BEHAVIOR**

`sqlite3_result_null`. An answer never set is NULL too. The last of these calls in a hook is the answer; nothing
for a null context.

**CONTEXT**

- Waits: no.
- Interrupts: not from an interrupt.
- Locks: none; it is called from the function's hook, while the
  statement that called the function runs.
- Process: a Task will do.

**SEE ALSO**

`CreateSQLFunction`, `SetSQLResultError`

## SetSQLResultNumber

Makes a function's answer a floating-point number.

**SYNOPSIS**

```zig
fn SetSQLResultNumber(base: *SQLiteBase, context: ?*sqlite.Context, value: f64) void
```

**SINCE**

1.1. LVO -160.

**INPUTS**

- `context`: the object the function's hook was handed.
- `value`: the number; a NaN is NULL, as SQLite has it.

**RESULT**

None.

**BEHAVIOR**

`sqlite3_result_double`. The last of these calls in a hook is the answer; nothing
for a null context.

**CONTEXT**

- Waits: no.
- Interrupts: not from an interrupt.
- Locks: none; it is called from the function's hook, while the
  statement that called the function runs.
- Process: a Task will do.

**SEE ALSO**

`CreateSQLFunction`, `SetSQLResultError`

## SetSQLResultText

Makes a function's answer text.

**SYNOPSIS**

```zig
fn SetSQLResultText(base: *SQLiteBase, context: ?*sqlite.Context, text: [*]const u8, length: i32) void
```

**SINCE**

1.1. LVO -164.

**INPUTS**

- `context`: the object the function's hook was handed.
- `text`: UTF-8.
- `length`: its bytes; `SQL_TERMINATED` (or any number below 0) for
  text that ends at its NUL.

**RESULT**

None.

**BEHAVIOR**

`sqlite3_result_text`, the text copied before it returns. The last of these calls in a hook is the answer; nothing
for a null context.

**CONTEXT**

- Waits: no.
- Interrupts: not from an interrupt.
- Locks: none; it is called from the function's hook, while the
  statement that called the function runs.
- Process: a Task will do.

**SEE ALSO**

`CreateSQLFunction`, `SetSQLResultError`

## StepSQL

Runs a statement to its next row.

**SYNOPSIS**

```zig
fn StepSQL(base: *SQLiteBase, statement: ?*sqlite.Statement) i32
```

**SINCE**

1.0. LVO -48.

**INPUTS**

- `statement`: the statement.

**RESULT**

`SQLITE_ROW` when a row is ready, its columns to be read with the
`GetSQL...` calls; `SQLITE_DONE` when the statement has run to its
end. Otherwise why it stopped - `SQLITE_BUSY` when the file is locked
by another database and `SetSQLBusyTime`'s time has run out,
`SQLITE_CONSTRAINT`, `SQLITE_ERROR` and the rest, the text in
`SQLError` - and `SQLITE_MISUSE` for a null statement.

**BEHAVIOR**

`sqlite3_step`. A statement that changes the database does all its
work at its first step, which answers `SQLITE_DONE`. A statement that
answered `SQLITE_DONE` or a failure is run again from its start by the
next step; `ResetSQL` does that sooner. Outside a transaction of its
own, a statement that writes is its own transaction, written to the
file and its journal by the time it is done.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  for the file's handler.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**EXAMPLES**

```zig
while (sl.StepSQL(stmt) == sqlite.SQLITE_ROW) {
    const title = sl.GetSQLText(stmt, 0, null) orelse "";
    ...
}
```

**BUGS**

None known.

**SEE ALSO**

`PrepareSQL`, `ResetSQL`, `GetSQLText`, `SetSQLBusyTime`

## WriteSQLBlob

Writes bytes into a blob.

**SYNOPSIS**

```zig
fn WriteSQLBlob(base: *SQLiteBase, blob: ?*sqlite.Blob, data: *const anyopaque, length: i32, offset: i32) i32
```

**SINCE**

1.1. LVO -196.

**INPUTS**

- `blob`: the blob.
- `data`: the bytes.
- `length`: how many.
- `offset`: at which byte, counted from 0.

**RESULT**

`SQLITE_OK`; `SQLITE_ERROR` for bytes past the blob's end,
`SQLITE_READONLY` for one opened to be read, `SQLITE_ABORT` for a blob
that expired, `SQLITE_MISUSE` for a null blob.

**BEHAVIOR**

`sqlite3_blob_write`, in the database's transaction: outside one of
the caller's, its own, committed when the blob is closed.

**CONTEXT**

- Waits: yes: for SQLite's lock of the database, held while another
  task is in a call on it, and for the file's handler.
- Interrupts: not from an interrupt.
- Locks: none of the library's; SQLite's mutex of the database, taken
  and given back.
- Process: a Task will do.

**SEE ALSO**

`OpenSQLBlob`, `CloseSQLBlob`

## sqlite3_aggregate_context

Obtain Aggregate Function Context.

**SYNOPSIS**

```zig
fn sqlite3_aggregate_context(base: *SQLiteBase, context: ?*sqlite.Context, nBytes: c_int) ?*anyopaque
```

**SINCE**

1.1. LVO -760.

**INPUTS**

- `context`: as SQLite's `sqlite3_aggregate_context` has it.
- `nBytes`: as SQLite's `sqlite3_aggregate_context` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/aggregate_context.html says.

**BEHAVIOR**

SQLite's `sqlite3_aggregate_context`, unchanged: what
https://sqlite.org/c3ref/aggregate_context.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_aggregate_count

Deprecated Functions.

**SYNOPSIS**

```zig
fn sqlite3_aggregate_count(base: *SQLiteBase, context: ?*sqlite.Context) c_int
```

**SINCE**

1.1. LVO -660.

**INPUTS**

- `context`: as SQLite's `sqlite3_aggregate_count` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/aggregate_count.html says.

**BEHAVIOR**

SQLite's `sqlite3_aggregate_count`, unchanged: what
https://sqlite.org/c3ref/aggregate_count.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_expired`, `sqlite3_transfer_bindings`,
`sqlite3_global_recover`, `sqlite3_thread_cleanup`,
`sqlite3_memory_alarm`

## sqlite3_autovacuum_pages

Autovacuum Compaction Amount Callback.

**SYNOPSIS**

```zig
fn sqlite3_autovacuum_pages(base: *SQLiteBase, db: ?*sqlite.Database, callback: ?*const fn (?*anyopaque, [*c]const u8, c_uint, c_uint, c_uint) callconv(.c) c_uint, data: ?*anyopaque, destructor: ?*const fn (?*anyopaque) callconv(.c) void) c_int
```

**SINCE**

1.1. LVO -932.

**INPUTS**

- `db`: as SQLite's `sqlite3_autovacuum_pages` has it.
- `callback`: as SQLite's `sqlite3_autovacuum_pages` has it.
- `data`: as SQLite's `sqlite3_autovacuum_pages` has it.
- `destructor`: as SQLite's `sqlite3_autovacuum_pages` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/autovacuum_pages.html says.

**BEHAVIOR**

SQLite's `sqlite3_autovacuum_pages`, unchanged: what
https://sqlite.org/c3ref/autovacuum_pages.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_backup_finish

Online Backup API.

**SYNOPSIS**

```zig
fn sqlite3_backup_finish(base: *SQLiteBase, p: ?*sqlite.Backup) c_int
```

**SINCE**

1.1. LVO -1112.

**INPUTS**

- `p`: as SQLite's `sqlite3_backup_finish` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/backup_init.html says.

**BEHAVIOR**

SQLite's `sqlite3_backup_finish`, unchanged: what
https://sqlite.org/c3ref/backup_init.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_backup_init`, `sqlite3_backup_step`,
`sqlite3_backup_remaining`, `sqlite3_backup_pagecount`

## sqlite3_backup_init

Online Backup API.

**SYNOPSIS**

```zig
fn sqlite3_backup_init(base: *SQLiteBase, pDest: ?*sqlite.Database, zDestName: [*c]const u8, pSource: ?*sqlite.Database, zSourceName: [*c]const u8) ?*sqlite.Backup
```

**SINCE**

1.1. LVO -1104.

**INPUTS**

- `pDest`: as SQLite's `sqlite3_backup_init` has it.
- `zDestName`: as SQLite's `sqlite3_backup_init` has it.
- `pSource`: as SQLite's `sqlite3_backup_init` has it.
- `zSourceName`: as SQLite's `sqlite3_backup_init` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/backup_init.html says.

**BEHAVIOR**

SQLite's `sqlite3_backup_init`, unchanged: what
https://sqlite.org/c3ref/backup_init.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_backup_step`, `sqlite3_backup_finish`,
`sqlite3_backup_remaining`, `sqlite3_backup_pagecount`

## sqlite3_backup_pagecount

Online Backup API.

**SYNOPSIS**

```zig
fn sqlite3_backup_pagecount(base: *SQLiteBase, p: ?*sqlite.Backup) c_int
```

**SINCE**

1.1. LVO -1120.

**INPUTS**

- `p`: as SQLite's `sqlite3_backup_pagecount` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/backup_init.html says.

**BEHAVIOR**

SQLite's `sqlite3_backup_pagecount`, unchanged: what
https://sqlite.org/c3ref/backup_init.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_backup_init`, `sqlite3_backup_step`, `sqlite3_backup_finish`,
`sqlite3_backup_remaining`

## sqlite3_backup_remaining

Online Backup API.

**SYNOPSIS**

```zig
fn sqlite3_backup_remaining(base: *SQLiteBase, p: ?*sqlite.Backup) c_int
```

**SINCE**

1.1. LVO -1116.

**INPUTS**

- `p`: as SQLite's `sqlite3_backup_remaining` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/backup_init.html says.

**BEHAVIOR**

SQLite's `sqlite3_backup_remaining`, unchanged: what
https://sqlite.org/c3ref/backup_init.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_backup_init`, `sqlite3_backup_step`, `sqlite3_backup_finish`,
`sqlite3_backup_pagecount`

## sqlite3_backup_step

Online Backup API.

**SYNOPSIS**

```zig
fn sqlite3_backup_step(base: *SQLiteBase, p: ?*sqlite.Backup, nPage: c_int) c_int
```

**SINCE**

1.1. LVO -1108.

**INPUTS**

- `p`: as SQLite's `sqlite3_backup_step` has it.
- `nPage`: as SQLite's `sqlite3_backup_step` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/backup_init.html says.

**BEHAVIOR**

SQLite's `sqlite3_backup_step`, unchanged: what
https://sqlite.org/c3ref/backup_init.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_backup_init`, `sqlite3_backup_finish`,
`sqlite3_backup_remaining`, `sqlite3_backup_pagecount`

## sqlite3_bind_blob

Binding Values To Prepared Statements.

**SYNOPSIS**

```zig
fn sqlite3_bind_blob(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int, data: ?*const anyopaque, n: c_int, destructor: ?*const fn (?*anyopaque) callconv(.c) void) c_int
```

**SINCE**

1.1. LVO -500.

**INPUTS**

- `statement`: as SQLite's `sqlite3_bind_blob` has it.
- `index`: as SQLite's `sqlite3_bind_blob` has it.
- `data`: as SQLite's `sqlite3_bind_blob` has it.
- `n`: as SQLite's `sqlite3_bind_blob` has it.
- `destructor`: as SQLite's `sqlite3_bind_blob` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/bind_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_bind_blob`, unchanged: what
https://sqlite.org/c3ref/bind_blob.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_bind_blob64`, `sqlite3_bind_double`, `sqlite3_bind_int`,
`sqlite3_bind_int64`, `sqlite3_bind_null`, `sqlite3_bind_text`

## sqlite3_bind_blob64

Binding Values To Prepared Statements.

**SYNOPSIS**

```zig
fn sqlite3_bind_blob64(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int, data: ?*const anyopaque, length: u64, destructor: ?*const fn (?*anyopaque) callconv(.c) void) c_int
```

**SINCE**

1.1. LVO -504.

**INPUTS**

- `statement`: as SQLite's `sqlite3_bind_blob64` has it.
- `index`: as SQLite's `sqlite3_bind_blob64` has it.
- `data`: as SQLite's `sqlite3_bind_blob64` has it.
- `length`: as SQLite's `sqlite3_bind_blob64` has it.
- `destructor`: as SQLite's `sqlite3_bind_blob64` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/bind_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_bind_blob64`, unchanged: what
https://sqlite.org/c3ref/bind_blob.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_bind_blob`, `sqlite3_bind_double`, `sqlite3_bind_int`,
`sqlite3_bind_int64`, `sqlite3_bind_null`, `sqlite3_bind_text`

## sqlite3_bind_double

Binding Values To Prepared Statements.

**SYNOPSIS**

```zig
fn sqlite3_bind_double(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int, data: f64) c_int
```

**SINCE**

1.1. LVO -508.

**INPUTS**

- `statement`: as SQLite's `sqlite3_bind_double` has it.
- `index`: as SQLite's `sqlite3_bind_double` has it.
- `data`: as SQLite's `sqlite3_bind_double` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/bind_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_bind_double`, unchanged: what
https://sqlite.org/c3ref/bind_blob.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_bind_blob`, `sqlite3_bind_blob64`, `sqlite3_bind_int`,
`sqlite3_bind_int64`, `sqlite3_bind_null`, `sqlite3_bind_text`

## sqlite3_bind_int

Binding Values To Prepared Statements.

**SYNOPSIS**

```zig
fn sqlite3_bind_int(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int, data: c_int) c_int
```

**SINCE**

1.1. LVO -512.

**INPUTS**

- `statement`: as SQLite's `sqlite3_bind_int` has it.
- `index`: as SQLite's `sqlite3_bind_int` has it.
- `data`: as SQLite's `sqlite3_bind_int` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/bind_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_bind_int`, unchanged: what
https://sqlite.org/c3ref/bind_blob.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_bind_blob`, `sqlite3_bind_blob64`, `sqlite3_bind_double`,
`sqlite3_bind_int64`, `sqlite3_bind_null`, `sqlite3_bind_text`

## sqlite3_bind_int64

Binding Values To Prepared Statements.

**SYNOPSIS**

```zig
fn sqlite3_bind_int64(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int, data: i64) c_int
```

**SINCE**

1.1. LVO -516.

**INPUTS**

- `statement`: as SQLite's `sqlite3_bind_int64` has it.
- `index`: as SQLite's `sqlite3_bind_int64` has it.
- `data`: as SQLite's `sqlite3_bind_int64` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/bind_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_bind_int64`, unchanged: what
https://sqlite.org/c3ref/bind_blob.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_bind_blob`, `sqlite3_bind_blob64`, `sqlite3_bind_double`,
`sqlite3_bind_int`, `sqlite3_bind_null`, `sqlite3_bind_text`

## sqlite3_bind_null

Binding Values To Prepared Statements.

**SYNOPSIS**

```zig
fn sqlite3_bind_null(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int) c_int
```

**SINCE**

1.1. LVO -520.

**INPUTS**

- `statement`: as SQLite's `sqlite3_bind_null` has it.
- `index`: as SQLite's `sqlite3_bind_null` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/bind_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_bind_null`, unchanged: what
https://sqlite.org/c3ref/bind_blob.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_bind_blob`, `sqlite3_bind_blob64`, `sqlite3_bind_double`,
`sqlite3_bind_int`, `sqlite3_bind_int64`, `sqlite3_bind_text`

## sqlite3_bind_parameter_count

Number Of SQL Parameters.

**SYNOPSIS**

```zig
fn sqlite3_bind_parameter_count(base: *SQLiteBase, statement: ?*sqlite.Statement) c_int
```

**SINCE**

1.1. LVO -552.

**INPUTS**

- `statement`: as SQLite's `sqlite3_bind_parameter_count` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/bind_parameter_count.html says.

**BEHAVIOR**

SQLite's `sqlite3_bind_parameter_count`, unchanged: what
https://sqlite.org/c3ref/bind_parameter_count.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_bind_parameter_index

Index Of A Parameter With A Given Name.

**SYNOPSIS**

```zig
fn sqlite3_bind_parameter_index(base: *SQLiteBase, statement: ?*sqlite.Statement, zName: [*c]const u8) c_int
```

**SINCE**

1.1. LVO -560.

**INPUTS**

- `statement`: as SQLite's `sqlite3_bind_parameter_index` has it.
- `zName`: as SQLite's `sqlite3_bind_parameter_index` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/bind_parameter_index.html says.

**BEHAVIOR**

SQLite's `sqlite3_bind_parameter_index`, unchanged: what
https://sqlite.org/c3ref/bind_parameter_index.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_bind_parameter_name

Name Of A Host Parameter.

**SYNOPSIS**

```zig
fn sqlite3_bind_parameter_name(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int) [*c]const u8
```

**SINCE**

1.1. LVO -556.

**INPUTS**

- `statement`: as SQLite's `sqlite3_bind_parameter_name` has it.
- `index`: as SQLite's `sqlite3_bind_parameter_name` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/bind_parameter_name.html says.

**BEHAVIOR**

SQLite's `sqlite3_bind_parameter_name`, unchanged: what
https://sqlite.org/c3ref/bind_parameter_name.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_bind_pointer

Binding Values To Prepared Statements.

**SYNOPSIS**

```zig
fn sqlite3_bind_pointer(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int, data: ?*anyopaque, text: [*c]const u8, destructor: ?*const fn (?*anyopaque) callconv(.c) void) c_int
```

**SINCE**

1.1. LVO -540.

**INPUTS**

- `statement`: as SQLite's `sqlite3_bind_pointer` has it.
- `index`: as SQLite's `sqlite3_bind_pointer` has it.
- `data`: as SQLite's `sqlite3_bind_pointer` has it.
- `text`: as SQLite's `sqlite3_bind_pointer` has it.
- `destructor`: as SQLite's `sqlite3_bind_pointer` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/bind_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_bind_pointer`, unchanged: what
https://sqlite.org/c3ref/bind_blob.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_bind_blob`, `sqlite3_bind_blob64`, `sqlite3_bind_double`,
`sqlite3_bind_int`, `sqlite3_bind_int64`, `sqlite3_bind_null`

## sqlite3_bind_text

Binding Values To Prepared Statements.

**SYNOPSIS**

```zig
fn sqlite3_bind_text(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int, data: [*c]const u8, length: c_int, destructor: ?*const fn (?*anyopaque) callconv(.c) void) c_int
```

**SINCE**

1.1. LVO -524.

**INPUTS**

- `statement`: as SQLite's `sqlite3_bind_text` has it.
- `index`: as SQLite's `sqlite3_bind_text` has it.
- `data`: as SQLite's `sqlite3_bind_text` has it.
- `length`: as SQLite's `sqlite3_bind_text` has it.
- `destructor`: as SQLite's `sqlite3_bind_text` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/bind_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_bind_text`, unchanged: what
https://sqlite.org/c3ref/bind_blob.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_bind_blob`, `sqlite3_bind_blob64`, `sqlite3_bind_double`,
`sqlite3_bind_int`, `sqlite3_bind_int64`, `sqlite3_bind_null`

## sqlite3_bind_text16

Binding Values To Prepared Statements.

**SYNOPSIS**

```zig
fn sqlite3_bind_text16(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int, data: ?*const anyopaque, length: c_int, destructor: ?*const fn (?*anyopaque) callconv(.c) void) c_int
```

**SINCE**

1.1. LVO -528.

**INPUTS**

- `statement`: as SQLite's `sqlite3_bind_text16` has it.
- `index`: as SQLite's `sqlite3_bind_text16` has it.
- `data`: as SQLite's `sqlite3_bind_text16` has it.
- `length`: as SQLite's `sqlite3_bind_text16` has it.
- `destructor`: as SQLite's `sqlite3_bind_text16` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/bind_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_bind_text16`, unchanged: what
https://sqlite.org/c3ref/bind_blob.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_bind_blob`, `sqlite3_bind_blob64`, `sqlite3_bind_double`,
`sqlite3_bind_int`, `sqlite3_bind_int64`, `sqlite3_bind_null`

## sqlite3_bind_text64

Binding Values To Prepared Statements.

**SYNOPSIS**

```zig
fn sqlite3_bind_text64(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int, data: [*c]const u8, length: u64, destructor: ?*const fn (?*anyopaque) callconv(.c) void, encoding: u8) c_int
```

**SINCE**

1.1. LVO -532.

**INPUTS**

- `statement`: as SQLite's `sqlite3_bind_text64` has it.
- `index`: as SQLite's `sqlite3_bind_text64` has it.
- `data`: as SQLite's `sqlite3_bind_text64` has it.
- `length`: as SQLite's `sqlite3_bind_text64` has it.
- `destructor`: as SQLite's `sqlite3_bind_text64` has it.
- `encoding`: as SQLite's `sqlite3_bind_text64` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/bind_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_bind_text64`, unchanged: what
https://sqlite.org/c3ref/bind_blob.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_bind_blob`, `sqlite3_bind_blob64`, `sqlite3_bind_double`,
`sqlite3_bind_int`, `sqlite3_bind_int64`, `sqlite3_bind_null`

## sqlite3_bind_value

Binding Values To Prepared Statements.

**SYNOPSIS**

```zig
fn sqlite3_bind_value(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int, value: ?*const sqlite.Value) c_int
```

**SINCE**

1.1. LVO -536.

**INPUTS**

- `statement`: as SQLite's `sqlite3_bind_value` has it.
- `index`: as SQLite's `sqlite3_bind_value` has it.
- `value`: as SQLite's `sqlite3_bind_value` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/bind_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_bind_value`, unchanged: what
https://sqlite.org/c3ref/bind_blob.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_bind_blob`, `sqlite3_bind_blob64`, `sqlite3_bind_double`,
`sqlite3_bind_int`, `sqlite3_bind_int64`, `sqlite3_bind_null`

## sqlite3_bind_zeroblob

Binding Values To Prepared Statements.

**SYNOPSIS**

```zig
fn sqlite3_bind_zeroblob(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int, n: c_int) c_int
```

**SINCE**

1.1. LVO -544.

**INPUTS**

- `statement`: as SQLite's `sqlite3_bind_zeroblob` has it.
- `index`: as SQLite's `sqlite3_bind_zeroblob` has it.
- `n`: as SQLite's `sqlite3_bind_zeroblob` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/bind_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_bind_zeroblob`, unchanged: what
https://sqlite.org/c3ref/bind_blob.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_bind_blob`, `sqlite3_bind_blob64`, `sqlite3_bind_double`,
`sqlite3_bind_int`, `sqlite3_bind_int64`, `sqlite3_bind_null`

## sqlite3_bind_zeroblob64

Binding Values To Prepared Statements.

**SYNOPSIS**

```zig
fn sqlite3_bind_zeroblob64(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int, data: u64) c_int
```

**SINCE**

1.1. LVO -548.

**INPUTS**

- `statement`: as SQLite's `sqlite3_bind_zeroblob64` has it.
- `index`: as SQLite's `sqlite3_bind_zeroblob64` has it.
- `data`: as SQLite's `sqlite3_bind_zeroblob64` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/bind_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_bind_zeroblob64`, unchanged: what
https://sqlite.org/c3ref/bind_blob.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_bind_blob`, `sqlite3_bind_blob64`, `sqlite3_bind_double`,
`sqlite3_bind_int`, `sqlite3_bind_int64`, `sqlite3_bind_null`

## sqlite3_blob_bytes

Return The Size Of An Open BLOB.

**SYNOPSIS**

```zig
fn sqlite3_blob_bytes(base: *SQLiteBase, blob: ?*sqlite.Blob) c_int
```

**SINCE**

1.1. LVO -1000.

**INPUTS**

- `blob`: as SQLite's `sqlite3_blob_bytes` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/blob_bytes.html says.

**BEHAVIOR**

SQLite's `sqlite3_blob_bytes`, unchanged: what
https://sqlite.org/c3ref/blob_bytes.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_blob_close

Close A BLOB Handle.

**SYNOPSIS**

```zig
fn sqlite3_blob_close(base: *SQLiteBase, blob: ?*sqlite.Blob) c_int
```

**SINCE**

1.1. LVO -996.

**INPUTS**

- `blob`: as SQLite's `sqlite3_blob_close` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/blob_close.html says.

**BEHAVIOR**

SQLite's `sqlite3_blob_close`, unchanged: what
https://sqlite.org/c3ref/blob_close.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_blob_open

Open A BLOB For Incremental I/O.

**SYNOPSIS**

```zig
fn sqlite3_blob_open(base: *SQLiteBase, db: ?*sqlite.Database, zDb: [*c]const u8, zTable: [*c]const u8, zColumn: [*c]const u8, iRow: i64, flags: c_int, ppBlob: [*c]?*sqlite.Blob) c_int
```

**SINCE**

1.1. LVO -988.

**INPUTS**

- `db`: as SQLite's `sqlite3_blob_open` has it.
- `zDb`: as SQLite's `sqlite3_blob_open` has it.
- `zTable`: as SQLite's `sqlite3_blob_open` has it.
- `zColumn`: as SQLite's `sqlite3_blob_open` has it.
- `iRow`: as SQLite's `sqlite3_blob_open` has it.
- `flags`: as SQLite's `sqlite3_blob_open` has it.
- `ppBlob`: as SQLite's `sqlite3_blob_open` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/blob_open.html says.

**BEHAVIOR**

SQLite's `sqlite3_blob_open`, unchanged: what
https://sqlite.org/c3ref/blob_open.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_blob_read

Read Data From A BLOB Incrementally.

**SYNOPSIS**

```zig
fn sqlite3_blob_read(base: *SQLiteBase, blob: ?*sqlite.Blob, Z: ?*anyopaque, N: c_int, iOffset: c_int) c_int
```

**SINCE**

1.1. LVO -1004.

**INPUTS**

- `blob`: as SQLite's `sqlite3_blob_read` has it.
- `Z`: as SQLite's `sqlite3_blob_read` has it.
- `N`: as SQLite's `sqlite3_blob_read` has it.
- `iOffset`: as SQLite's `sqlite3_blob_read` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/blob_read.html says.

**BEHAVIOR**

SQLite's `sqlite3_blob_read`, unchanged: what
https://sqlite.org/c3ref/blob_read.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_blob_reopen

Move a BLOB Handle to a New Row.

**SYNOPSIS**

```zig
fn sqlite3_blob_reopen(base: *SQLiteBase, blob: ?*sqlite.Blob, number: i64) c_int
```

**SINCE**

1.1. LVO -992.

**INPUTS**

- `blob`: as SQLite's `sqlite3_blob_reopen` has it.
- `number`: as SQLite's `sqlite3_blob_reopen` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/blob_reopen.html says.

**BEHAVIOR**

SQLite's `sqlite3_blob_reopen`, unchanged: what
https://sqlite.org/c3ref/blob_reopen.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_blob_write

Write Data Into A BLOB Incrementally.

**SYNOPSIS**

```zig
fn sqlite3_blob_write(base: *SQLiteBase, blob: ?*sqlite.Blob, z: ?*const anyopaque, n: c_int, iOffset: c_int) c_int
```

**SINCE**

1.1. LVO -1008.

**INPUTS**

- `blob`: as SQLite's `sqlite3_blob_write` has it.
- `z`: as SQLite's `sqlite3_blob_write` has it.
- `n`: as SQLite's `sqlite3_blob_write` has it.
- `iOffset`: as SQLite's `sqlite3_blob_write` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/blob_write.html says.

**BEHAVIOR**

SQLite's `sqlite3_blob_write`, unchanged: what
https://sqlite.org/c3ref/blob_write.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_busy_handler

Register A Callback To Handle SQLITE_BUSY Errors.

**SYNOPSIS**

```zig
fn sqlite3_busy_handler(base: *SQLiteBase, db: ?*sqlite.Database, callback: ?*const fn (?*anyopaque, c_int) callconv(.c) c_int, data: ?*anyopaque) c_int
```

**SINCE**

1.1. LVO -300.

**INPUTS**

- `db`: as SQLite's `sqlite3_busy_handler` has it.
- `callback`: as SQLite's `sqlite3_busy_handler` has it.
- `data`: as SQLite's `sqlite3_busy_handler` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/busy_handler.html says.

**BEHAVIOR**

SQLite's `sqlite3_busy_handler`, unchanged: what
https://sqlite.org/c3ref/busy_handler.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_busy_timeout

Set A Busy Timeout.

**SYNOPSIS**

```zig
fn sqlite3_busy_timeout(base: *SQLiteBase, db: ?*sqlite.Database, ms: c_int) c_int
```

**SINCE**

1.1. LVO -304.

**INPUTS**

- `db`: as SQLite's `sqlite3_busy_timeout` has it.
- `ms`: as SQLite's `sqlite3_busy_timeout` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/busy_timeout.html says.

**BEHAVIOR**

SQLite's `sqlite3_busy_timeout`, unchanged: what
https://sqlite.org/c3ref/busy_timeout.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_changes

Count The Number Of Rows Modified.

**SYNOPSIS**

```zig
fn sqlite3_changes(base: *SQLiteBase, db: ?*sqlite.Database) c_int
```

**SINCE**

1.1. LVO -268.

**INPUTS**

- `db`: as SQLite's `sqlite3_changes` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/changes.html says.

**BEHAVIOR**

SQLite's `sqlite3_changes`, unchanged: what
https://sqlite.org/c3ref/changes.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_changes64`

## sqlite3_changes64

Count The Number Of Rows Modified.

**SYNOPSIS**

```zig
fn sqlite3_changes64(base: *SQLiteBase, db: ?*sqlite.Database) i64
```

**SINCE**

1.1. LVO -272.

**INPUTS**

- `db`: as SQLite's `sqlite3_changes64` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/changes.html says.

**BEHAVIOR**

SQLite's `sqlite3_changes64`, unchanged: what
https://sqlite.org/c3ref/changes.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_changes`

## sqlite3_clear_bindings

Reset All Bindings On A Prepared Statement.

**SYNOPSIS**

```zig
fn sqlite3_clear_bindings(base: *SQLiteBase, statement: ?*sqlite.Statement) c_int
```

**SINCE**

1.1. LVO -564.

**INPUTS**

- `statement`: as SQLite's `sqlite3_clear_bindings` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/clear_bindings.html says.

**BEHAVIOR**

SQLite's `sqlite3_clear_bindings`, unchanged: what
https://sqlite.org/c3ref/clear_bindings.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_close

Closing A Database Connection.

**SYNOPSIS**

```zig
fn sqlite3_close(base: *SQLiteBase, db: ?*sqlite.Database) c_int
```

**SINCE**

1.1. LVO -236.

**INPUTS**

- `db`: as SQLite's `sqlite3_close` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/close.html says.

**BEHAVIOR**

SQLite's `sqlite3_close`, unchanged: what
https://sqlite.org/c3ref/close.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.
The library's block of the database - its stack and semaphore - goes
with the connection, once the call is off the stack.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_close_v2`

## sqlite3_close_v2

Closing A Database Connection.

**SYNOPSIS**

```zig
fn sqlite3_close_v2(base: *SQLiteBase, db: ?*sqlite.Database) c_int
```

**SINCE**

1.1. LVO -240.

**INPUTS**

- `db`: as SQLite's `sqlite3_close_v2` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/close.html says.

**BEHAVIOR**

SQLite's `sqlite3_close_v2`, unchanged: what
https://sqlite.org/c3ref/close.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.
The library's block of the database - its stack and semaphore - goes
with the connection, when SQLite closes it: here, or when the last
statement, blob or backup is done.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_close`

## sqlite3_collation_needed

Collation Needed Callbacks.

**SYNOPSIS**

```zig
fn sqlite3_collation_needed(base: *SQLiteBase, db: ?*sqlite.Database, data: ?*anyopaque, callback: ?*const fn (?*anyopaque, ?*sqlite.Database, eTextRep: c_int, [*c]const u8) callconv(.c) void) c_int
```

**SINCE**

1.1. LVO -884.

**INPUTS**

- `db`: as SQLite's `sqlite3_collation_needed` has it.
- `data`: as SQLite's `sqlite3_collation_needed` has it.
- `callback`: as SQLite's `sqlite3_collation_needed` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/collation_needed.html says.

**BEHAVIOR**

SQLite's `sqlite3_collation_needed`, unchanged: what
https://sqlite.org/c3ref/collation_needed.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_collation_needed16`

## sqlite3_collation_needed16

Collation Needed Callbacks.

**SYNOPSIS**

```zig
fn sqlite3_collation_needed16(base: *SQLiteBase, db: ?*sqlite.Database, data: ?*anyopaque, callback: ?*const fn (?*anyopaque, ?*sqlite.Database, eTextRep: c_int, ?*const anyopaque) callconv(.c) void) c_int
```

**SINCE**

1.1. LVO -888.

**INPUTS**

- `db`: as SQLite's `sqlite3_collation_needed16` has it.
- `data`: as SQLite's `sqlite3_collation_needed16` has it.
- `callback`: as SQLite's `sqlite3_collation_needed16` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/collation_needed.html says.

**BEHAVIOR**

SQLite's `sqlite3_collation_needed16`, unchanged: what
https://sqlite.org/c3ref/collation_needed.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_collation_needed`

## sqlite3_column_blob

Result Values From A Query.

**SYNOPSIS**

```zig
fn sqlite3_column_blob(base: *SQLiteBase, statement: ?*sqlite.Statement, iCol: c_int) ?*const anyopaque
```

**SINCE**

1.1. LVO -596.

**INPUTS**

- `statement`: as SQLite's `sqlite3_column_blob` has it.
- `iCol`: as SQLite's `sqlite3_column_blob` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/column_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_column_blob`, unchanged: what
https://sqlite.org/c3ref/column_blob.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_column_double`, `sqlite3_column_int`, `sqlite3_column_int64`,
`sqlite3_column_text`, `sqlite3_column_text16`, `sqlite3_column_value`

## sqlite3_column_bytes

Result Values From A Query.

**SYNOPSIS**

```zig
fn sqlite3_column_bytes(base: *SQLiteBase, statement: ?*sqlite.Statement, iCol: c_int) c_int
```

**SINCE**

1.1. LVO -624.

**INPUTS**

- `statement`: as SQLite's `sqlite3_column_bytes` has it.
- `iCol`: as SQLite's `sqlite3_column_bytes` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/column_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_column_bytes`, unchanged: what
https://sqlite.org/c3ref/column_blob.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_column_blob`, `sqlite3_column_double`, `sqlite3_column_int`,
`sqlite3_column_int64`, `sqlite3_column_text`, `sqlite3_column_text16`

## sqlite3_column_bytes16

Result Values From A Query.

**SYNOPSIS**

```zig
fn sqlite3_column_bytes16(base: *SQLiteBase, statement: ?*sqlite.Statement, iCol: c_int) c_int
```

**SINCE**

1.1. LVO -628.

**INPUTS**

- `statement`: as SQLite's `sqlite3_column_bytes16` has it.
- `iCol`: as SQLite's `sqlite3_column_bytes16` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/column_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_column_bytes16`, unchanged: what
https://sqlite.org/c3ref/column_blob.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_column_blob`, `sqlite3_column_double`, `sqlite3_column_int`,
`sqlite3_column_int64`, `sqlite3_column_text`, `sqlite3_column_text16`

## sqlite3_column_count

Number Of Columns In A Result Set.

**SYNOPSIS**

```zig
fn sqlite3_column_count(base: *SQLiteBase, pStmt: ?*sqlite.Statement) c_int
```

**SINCE**

1.1. LVO -568.

**INPUTS**

- `pStmt`: as SQLite's `sqlite3_column_count` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/column_count.html says.

**BEHAVIOR**

SQLite's `sqlite3_column_count`, unchanged: what
https://sqlite.org/c3ref/column_count.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_column_decltype

Declared Datatype Of A Query Result.

**SYNOPSIS**

```zig
fn sqlite3_column_decltype(base: *SQLiteBase, statement: ?*sqlite.Statement, column: c_int) [*c]const u8
```

**SINCE**

1.1. LVO -580.

**INPUTS**

- `statement`: as SQLite's `sqlite3_column_decltype` has it.
- `column`: as SQLite's `sqlite3_column_decltype` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/column_decltype.html says.

**BEHAVIOR**

SQLite's `sqlite3_column_decltype`, unchanged: what
https://sqlite.org/c3ref/column_decltype.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_column_decltype16`

## sqlite3_column_decltype16

Declared Datatype Of A Query Result.

**SYNOPSIS**

```zig
fn sqlite3_column_decltype16(base: *SQLiteBase, statement: ?*sqlite.Statement, column: c_int) ?*const anyopaque
```

**SINCE**

1.1. LVO -584.

**INPUTS**

- `statement`: as SQLite's `sqlite3_column_decltype16` has it.
- `column`: as SQLite's `sqlite3_column_decltype16` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/column_decltype.html says.

**BEHAVIOR**

SQLite's `sqlite3_column_decltype16`, unchanged: what
https://sqlite.org/c3ref/column_decltype.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_column_decltype`

## sqlite3_column_double

Result Values From A Query.

**SYNOPSIS**

```zig
fn sqlite3_column_double(base: *SQLiteBase, statement: ?*sqlite.Statement, iCol: c_int) f64
```

**SINCE**

1.1. LVO -600.

**INPUTS**

- `statement`: as SQLite's `sqlite3_column_double` has it.
- `iCol`: as SQLite's `sqlite3_column_double` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/column_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_column_double`, unchanged: what
https://sqlite.org/c3ref/column_blob.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_column_blob`, `sqlite3_column_int`, `sqlite3_column_int64`,
`sqlite3_column_text`, `sqlite3_column_text16`, `sqlite3_column_value`

## sqlite3_column_int

Result Values From A Query.

**SYNOPSIS**

```zig
fn sqlite3_column_int(base: *SQLiteBase, statement: ?*sqlite.Statement, iCol: c_int) c_int
```

**SINCE**

1.1. LVO -604.

**INPUTS**

- `statement`: as SQLite's `sqlite3_column_int` has it.
- `iCol`: as SQLite's `sqlite3_column_int` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/column_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_column_int`, unchanged: what
https://sqlite.org/c3ref/column_blob.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_column_blob`, `sqlite3_column_double`, `sqlite3_column_int64`,
`sqlite3_column_text`, `sqlite3_column_text16`, `sqlite3_column_value`

## sqlite3_column_int64

Result Values From A Query.

**SYNOPSIS**

```zig
fn sqlite3_column_int64(base: *SQLiteBase, statement: ?*sqlite.Statement, iCol: c_int) i64
```

**SINCE**

1.1. LVO -608.

**INPUTS**

- `statement`: as SQLite's `sqlite3_column_int64` has it.
- `iCol`: as SQLite's `sqlite3_column_int64` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/column_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_column_int64`, unchanged: what
https://sqlite.org/c3ref/column_blob.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_column_blob`, `sqlite3_column_double`, `sqlite3_column_int`,
`sqlite3_column_text`, `sqlite3_column_text16`, `sqlite3_column_value`

## sqlite3_column_name

Column Names In A Result Set.

**SYNOPSIS**

```zig
fn sqlite3_column_name(base: *SQLiteBase, statement: ?*sqlite.Statement, N: c_int) [*c]const u8
```

**SINCE**

1.1. LVO -572.

**INPUTS**

- `statement`: as SQLite's `sqlite3_column_name` has it.
- `N`: as SQLite's `sqlite3_column_name` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/column_name.html says.

**BEHAVIOR**

SQLite's `sqlite3_column_name`, unchanged: what
https://sqlite.org/c3ref/column_name.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_column_name16`

## sqlite3_column_name16

Column Names In A Result Set.

**SYNOPSIS**

```zig
fn sqlite3_column_name16(base: *SQLiteBase, statement: ?*sqlite.Statement, N: c_int) ?*const anyopaque
```

**SINCE**

1.1. LVO -576.

**INPUTS**

- `statement`: as SQLite's `sqlite3_column_name16` has it.
- `N`: as SQLite's `sqlite3_column_name16` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/column_name.html says.

**BEHAVIOR**

SQLite's `sqlite3_column_name16`, unchanged: what
https://sqlite.org/c3ref/column_name.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_column_name`

## sqlite3_column_text

Result Values From A Query.

**SYNOPSIS**

```zig
fn sqlite3_column_text(base: *SQLiteBase, statement: ?*sqlite.Statement, iCol: c_int) [*c]const u8
```

**SINCE**

1.1. LVO -612.

**INPUTS**

- `statement`: as SQLite's `sqlite3_column_text` has it.
- `iCol`: as SQLite's `sqlite3_column_text` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/column_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_column_text`, unchanged: what
https://sqlite.org/c3ref/column_blob.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_column_blob`, `sqlite3_column_double`, `sqlite3_column_int`,
`sqlite3_column_int64`, `sqlite3_column_text16`, `sqlite3_column_value`

## sqlite3_column_text16

Result Values From A Query.

**SYNOPSIS**

```zig
fn sqlite3_column_text16(base: *SQLiteBase, statement: ?*sqlite.Statement, iCol: c_int) ?*const anyopaque
```

**SINCE**

1.1. LVO -616.

**INPUTS**

- `statement`: as SQLite's `sqlite3_column_text16` has it.
- `iCol`: as SQLite's `sqlite3_column_text16` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/column_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_column_text16`, unchanged: what
https://sqlite.org/c3ref/column_blob.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_column_blob`, `sqlite3_column_double`, `sqlite3_column_int`,
`sqlite3_column_int64`, `sqlite3_column_text`, `sqlite3_column_value`

## sqlite3_column_type

Result Values From A Query.

**SYNOPSIS**

```zig
fn sqlite3_column_type(base: *SQLiteBase, statement: ?*sqlite.Statement, iCol: c_int) c_int
```

**SINCE**

1.1. LVO -632.

**INPUTS**

- `statement`: as SQLite's `sqlite3_column_type` has it.
- `iCol`: as SQLite's `sqlite3_column_type` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/column_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_column_type`, unchanged: what
https://sqlite.org/c3ref/column_blob.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_column_blob`, `sqlite3_column_double`, `sqlite3_column_int`,
`sqlite3_column_int64`, `sqlite3_column_text`, `sqlite3_column_text16`

## sqlite3_column_value

Result Values From A Query.

**SYNOPSIS**

```zig
fn sqlite3_column_value(base: *SQLiteBase, statement: ?*sqlite.Statement, iCol: c_int) ?*sqlite.Value
```

**SINCE**

1.1. LVO -620.

**INPUTS**

- `statement`: as SQLite's `sqlite3_column_value` has it.
- `iCol`: as SQLite's `sqlite3_column_value` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/column_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_column_value`, unchanged: what
https://sqlite.org/c3ref/column_blob.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_column_blob`, `sqlite3_column_double`, `sqlite3_column_int`,
`sqlite3_column_int64`, `sqlite3_column_text`, `sqlite3_column_text16`

## sqlite3_commit_hook

Commit And Rollback Notification Callbacks.

**SYNOPSIS**

```zig
fn sqlite3_commit_hook(base: *SQLiteBase, db: ?*sqlite.Database, callback: ?*const fn (?*anyopaque) callconv(.c) c_int, data: ?*anyopaque) ?*anyopaque
```

**SINCE**

1.1. LVO -924.

**INPUTS**

- `db`: as SQLite's `sqlite3_commit_hook` has it.
- `callback`: as SQLite's `sqlite3_commit_hook` has it.
- `data`: as SQLite's `sqlite3_commit_hook` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/commit_hook.html says.

**BEHAVIOR**

SQLite's `sqlite3_commit_hook`, unchanged: what
https://sqlite.org/c3ref/commit_hook.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_rollback_hook`

## sqlite3_compileoption_get

Run-Time Library Compilation Options Diagnostics.

**SYNOPSIS**

```zig
fn sqlite3_compileoption_get(base: *SQLiteBase, N: c_int) [*c]const u8
```

**SINCE**

1.1. LVO -228.

**INPUTS**

- `N`: as SQLite's `sqlite3_compileoption_get` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/compileoption_used.html says.

**BEHAVIOR**

SQLite's `sqlite3_compileoption_get`, unchanged: what
https://sqlite.org/c3ref/compileoption_used.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_compileoption_used`

## sqlite3_compileoption_used

Run-Time Library Compilation Options Diagnostics.

**SYNOPSIS**

```zig
fn sqlite3_compileoption_used(base: *SQLiteBase, zOptName: [*c]const u8) c_int
```

**SINCE**

1.1. LVO -224.

**INPUTS**

- `zOptName`: as SQLite's `sqlite3_compileoption_used` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/compileoption_used.html says.

**BEHAVIOR**

SQLite's `sqlite3_compileoption_used`, unchanged: what
https://sqlite.org/c3ref/compileoption_used.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_compileoption_get`

## sqlite3_complete

Determine If An SQL Statement Is Complete.

**SYNOPSIS**

```zig
fn sqlite3_complete(base: *SQLiteBase, sql: [*c]const u8) c_int
```

**SINCE**

1.1. LVO -292.

**INPUTS**

- `sql`: as SQLite's `sqlite3_complete` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/complete.html says.

**BEHAVIOR**

SQLite's `sqlite3_complete`, unchanged: what
https://sqlite.org/c3ref/complete.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_complete16`

## sqlite3_complete16

Determine If An SQL Statement Is Complete.

**SYNOPSIS**

```zig
fn sqlite3_complete16(base: *SQLiteBase, sql: ?*const anyopaque) c_int
```

**SINCE**

1.1. LVO -296.

**INPUTS**

- `sql`: as SQLite's `sqlite3_complete16` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/complete.html says.

**BEHAVIOR**

SQLite's `sqlite3_complete16`, unchanged: what
https://sqlite.org/c3ref/complete.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_complete`

## sqlite3_context_db_handle

Database Connection For Functions.

**SYNOPSIS**

```zig
fn sqlite3_context_db_handle(base: *SQLiteBase, context: ?*sqlite.Context) ?*sqlite.Database
```

**SINCE**

1.1. LVO -768.

**INPUTS**

- `context`: as SQLite's `sqlite3_context_db_handle` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/context_db_handle.html says.

**BEHAVIOR**

SQLite's `sqlite3_context_db_handle`, unchanged: what
https://sqlite.org/c3ref/context_db_handle.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_create_collation

Define New Collating Sequences.

**SYNOPSIS**

```zig
fn sqlite3_create_collation(base: *SQLiteBase, db: ?*sqlite.Database, zName: [*c]const u8, eTextRep: c_int, pArg: ?*anyopaque, xCompare: ?*const fn (?*anyopaque, c_int, ?*const anyopaque, c_int, ?*const anyopaque) callconv(.c) c_int) c_int
```

**SINCE**

1.1. LVO -872.

**INPUTS**

- `db`: as SQLite's `sqlite3_create_collation` has it.
- `zName`: as SQLite's `sqlite3_create_collation` has it.
- `eTextRep`: as SQLite's `sqlite3_create_collation` has it.
- `pArg`: as SQLite's `sqlite3_create_collation` has it.
- `xCompare`: as SQLite's `sqlite3_create_collation` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/create_collation.html says.

**BEHAVIOR**

SQLite's `sqlite3_create_collation`, unchanged: what
https://sqlite.org/c3ref/create_collation.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_create_collation_v2`, `sqlite3_create_collation16`

## sqlite3_create_collation16

Define New Collating Sequences.

**SYNOPSIS**

```zig
fn sqlite3_create_collation16(base: *SQLiteBase, db: ?*sqlite.Database, zName: ?*const anyopaque, eTextRep: c_int, pArg: ?*anyopaque, xCompare: ?*const fn (?*anyopaque, c_int, ?*const anyopaque, c_int, ?*const anyopaque) callconv(.c) c_int) c_int
```

**SINCE**

1.1. LVO -880.

**INPUTS**

- `db`: as SQLite's `sqlite3_create_collation16` has it.
- `zName`: as SQLite's `sqlite3_create_collation16` has it.
- `eTextRep`: as SQLite's `sqlite3_create_collation16` has it.
- `pArg`: as SQLite's `sqlite3_create_collation16` has it.
- `xCompare`: as SQLite's `sqlite3_create_collation16` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/create_collation.html says.

**BEHAVIOR**

SQLite's `sqlite3_create_collation16`, unchanged: what
https://sqlite.org/c3ref/create_collation.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_create_collation`, `sqlite3_create_collation_v2`

## sqlite3_create_collation_v2

Define New Collating Sequences.

**SYNOPSIS**

```zig
fn sqlite3_create_collation_v2(base: *SQLiteBase, db: ?*sqlite.Database, zName: [*c]const u8, eTextRep: c_int, pArg: ?*anyopaque, xCompare: ?*const fn (?*anyopaque, c_int, ?*const anyopaque, c_int, ?*const anyopaque) callconv(.c) c_int, xDestroy: ?*const fn (?*anyopaque) callconv(.c) void) c_int
```

**SINCE**

1.1. LVO -876.

**INPUTS**

- `db`: as SQLite's `sqlite3_create_collation_v2` has it.
- `zName`: as SQLite's `sqlite3_create_collation_v2` has it.
- `eTextRep`: as SQLite's `sqlite3_create_collation_v2` has it.
- `pArg`: as SQLite's `sqlite3_create_collation_v2` has it.
- `xCompare`: as SQLite's `sqlite3_create_collation_v2` has it.
- `xDestroy`: as SQLite's `sqlite3_create_collation_v2` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/create_collation.html says.

**BEHAVIOR**

SQLite's `sqlite3_create_collation_v2`, unchanged: what
https://sqlite.org/c3ref/create_collation.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_create_collation`, `sqlite3_create_collation16`

## sqlite3_create_filename

Create and Destroy VFS Filenames.

**SYNOPSIS**

```zig
fn sqlite3_create_filename(base: *SQLiteBase, zDatabase: [*c]const u8, zJournal: [*c]const u8, zWal: [*c]const u8, nParam: c_int, azParam: [*c][*c]const u8) [*c]const u8
```

**SINCE**

1.1. LVO -416.

**INPUTS**

- `zDatabase`: as SQLite's `sqlite3_create_filename` has it.
- `zJournal`: as SQLite's `sqlite3_create_filename` has it.
- `zWal`: as SQLite's `sqlite3_create_filename` has it.
- `nParam`: as SQLite's `sqlite3_create_filename` has it.
- `azParam`: as SQLite's `sqlite3_create_filename` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/create_filename.html says.

**BEHAVIOR**

SQLite's `sqlite3_create_filename`, unchanged: what
https://sqlite.org/c3ref/create_filename.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_free_filename`

## sqlite3_create_function

Create Or Redefine SQL Functions.

**SYNOPSIS**

```zig
fn sqlite3_create_function(base: *SQLiteBase, db: ?*sqlite.Database, zFunctionName: [*c]const u8, nArg: c_int, eTextRep: c_int, pApp: ?*anyopaque, xFunc: ?*const fn (?*sqlite.Context, c_int, [*c]?*sqlite.Value) callconv(.c) void, xStep: ?*const fn (?*sqlite.Context, c_int, [*c]?*sqlite.Value) callconv(.c) void, xFinal: ?*const fn (?*sqlite.Context) callconv(.c) void) c_int
```

**SINCE**

1.1. LVO -644.

**INPUTS**

- `db`: as SQLite's `sqlite3_create_function` has it.
- `zFunctionName`: as SQLite's `sqlite3_create_function` has it.
- `nArg`: as SQLite's `sqlite3_create_function` has it.
- `eTextRep`: as SQLite's `sqlite3_create_function` has it.
- `pApp`: as SQLite's `sqlite3_create_function` has it.
- `xFunc`: as SQLite's `sqlite3_create_function` has it.
- `xStep`: as SQLite's `sqlite3_create_function` has it.
- `xFinal`: as SQLite's `sqlite3_create_function` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/create_function.html says.

**BEHAVIOR**

SQLite's `sqlite3_create_function`, unchanged: what
https://sqlite.org/c3ref/create_function.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_create_function16`, `sqlite3_create_function_v2`,
`sqlite3_create_window_function`

## sqlite3_create_function16

Create Or Redefine SQL Functions.

**SYNOPSIS**

```zig
fn sqlite3_create_function16(base: *SQLiteBase, db: ?*sqlite.Database, zFunctionName: ?*const anyopaque, nArg: c_int, eTextRep: c_int, pApp: ?*anyopaque, xFunc: ?*const fn (?*sqlite.Context, c_int, [*c]?*sqlite.Value) callconv(.c) void, xStep: ?*const fn (?*sqlite.Context, c_int, [*c]?*sqlite.Value) callconv(.c) void, xFinal: ?*const fn (?*sqlite.Context) callconv(.c) void) c_int
```

**SINCE**

1.1. LVO -648.

**INPUTS**

- `db`: as SQLite's `sqlite3_create_function16` has it.
- `zFunctionName`: as SQLite's `sqlite3_create_function16` has it.
- `nArg`: as SQLite's `sqlite3_create_function16` has it.
- `eTextRep`: as SQLite's `sqlite3_create_function16` has it.
- `pApp`: as SQLite's `sqlite3_create_function16` has it.
- `xFunc`: as SQLite's `sqlite3_create_function16` has it.
- `xStep`: as SQLite's `sqlite3_create_function16` has it.
- `xFinal`: as SQLite's `sqlite3_create_function16` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/create_function.html says.

**BEHAVIOR**

SQLite's `sqlite3_create_function16`, unchanged: what
https://sqlite.org/c3ref/create_function.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_create_function`, `sqlite3_create_function_v2`,
`sqlite3_create_window_function`

## sqlite3_create_function_v2

Create Or Redefine SQL Functions.

**SYNOPSIS**

```zig
fn sqlite3_create_function_v2(base: *SQLiteBase, db: ?*sqlite.Database, zFunctionName: [*c]const u8, nArg: c_int, eTextRep: c_int, pApp: ?*anyopaque, xFunc: ?*const fn (?*sqlite.Context, c_int, [*c]?*sqlite.Value) callconv(.c) void, xStep: ?*const fn (?*sqlite.Context, c_int, [*c]?*sqlite.Value) callconv(.c) void, xFinal: ?*const fn (?*sqlite.Context) callconv(.c) void, xDestroy: ?*const fn (?*anyopaque) callconv(.c) void) c_int
```

**SINCE**

1.1. LVO -652.

**INPUTS**

- `db`: as SQLite's `sqlite3_create_function_v2` has it.
- `zFunctionName`: as SQLite's `sqlite3_create_function_v2` has it.
- `nArg`: as SQLite's `sqlite3_create_function_v2` has it.
- `eTextRep`: as SQLite's `sqlite3_create_function_v2` has it.
- `pApp`: as SQLite's `sqlite3_create_function_v2` has it.
- `xFunc`: as SQLite's `sqlite3_create_function_v2` has it.
- `xStep`: as SQLite's `sqlite3_create_function_v2` has it.
- `xFinal`: as SQLite's `sqlite3_create_function_v2` has it.
- `xDestroy`: as SQLite's `sqlite3_create_function_v2` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/create_function.html says.

**BEHAVIOR**

SQLite's `sqlite3_create_function_v2`, unchanged: what
https://sqlite.org/c3ref/create_function.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_create_function`, `sqlite3_create_function16`,
`sqlite3_create_window_function`

## sqlite3_create_module

Register A Virtual Table Implementation.

**SYNOPSIS**

```zig
fn sqlite3_create_module(base: *SQLiteBase, db: ?*sqlite.Database, zName: [*c]const u8, p: ?*const anyopaque, pClientData: ?*anyopaque) c_int
```

**SINCE**

1.1. LVO -968.

**INPUTS**

- `db`: as SQLite's `sqlite3_create_module` has it.
- `zName`: as SQLite's `sqlite3_create_module` has it.
- `p`: as SQLite's `sqlite3_create_module` has it.
- `pClientData`: as SQLite's `sqlite3_create_module` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/create_module.html says.

**BEHAVIOR**

SQLite's `sqlite3_create_module`, unchanged: what
https://sqlite.org/c3ref/create_module.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_create_module_v2`

## sqlite3_create_module_v2

Register A Virtual Table Implementation.

**SYNOPSIS**

```zig
fn sqlite3_create_module_v2(base: *SQLiteBase, db: ?*sqlite.Database, zName: [*c]const u8, p: ?*const anyopaque, pClientData: ?*anyopaque, xDestroy: ?*const fn (?*anyopaque) callconv(.c) void) c_int
```

**SINCE**

1.1. LVO -972.

**INPUTS**

- `db`: as SQLite's `sqlite3_create_module_v2` has it.
- `zName`: as SQLite's `sqlite3_create_module_v2` has it.
- `p`: as SQLite's `sqlite3_create_module_v2` has it.
- `pClientData`: as SQLite's `sqlite3_create_module_v2` has it.
- `xDestroy`: as SQLite's `sqlite3_create_module_v2` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/create_module.html says.

**BEHAVIOR**

SQLite's `sqlite3_create_module_v2`, unchanged: what
https://sqlite.org/c3ref/create_module.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_create_module`

## sqlite3_create_window_function

Create Or Redefine SQL Functions.

**SYNOPSIS**

```zig
fn sqlite3_create_window_function(base: *SQLiteBase, db: ?*sqlite.Database, zFunctionName: [*c]const u8, nArg: c_int, eTextRep: c_int, pApp: ?*anyopaque, xStep: ?*const fn (?*sqlite.Context, c_int, [*c]?*sqlite.Value) callconv(.c) void, xFinal: ?*const fn (?*sqlite.Context) callconv(.c) void, xValue: ?*const fn (?*sqlite.Context) callconv(.c) void, xInverse: ?*const fn (?*sqlite.Context, c_int, [*c]?*sqlite.Value) callconv(.c) void, xDestroy: ?*const fn (?*anyopaque) callconv(.c) void) c_int
```

**SINCE**

1.1. LVO -656.

**INPUTS**

- `db`: as SQLite's `sqlite3_create_window_function` has it.
- `zFunctionName`: as SQLite's `sqlite3_create_window_function` has it.
- `nArg`: as SQLite's `sqlite3_create_window_function` has it.
- `eTextRep`: as SQLite's `sqlite3_create_window_function` has it.
- `pApp`: as SQLite's `sqlite3_create_window_function` has it.
- `xStep`: as SQLite's `sqlite3_create_window_function` has it.
- `xFinal`: as SQLite's `sqlite3_create_window_function` has it.
- `xValue`: as SQLite's `sqlite3_create_window_function` has it.
- `xInverse`: as SQLite's `sqlite3_create_window_function` has it.
- `xDestroy`: as SQLite's `sqlite3_create_window_function` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/create_function.html says.

**BEHAVIOR**

SQLite's `sqlite3_create_window_function`, unchanged: what
https://sqlite.org/c3ref/create_function.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_create_function`, `sqlite3_create_function16`,
`sqlite3_create_function_v2`

## sqlite3_data_count

Number of columns in a result set.

**SYNOPSIS**

```zig
fn sqlite3_data_count(base: *SQLiteBase, pStmt: ?*sqlite.Statement) c_int
```

**SINCE**

1.1. LVO -592.

**INPUTS**

- `pStmt`: as SQLite's `sqlite3_data_count` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/data_count.html says.

**BEHAVIOR**

SQLite's `sqlite3_data_count`, unchanged: what
https://sqlite.org/c3ref/data_count.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_database_file_object

Database File Corresponding To A Journal.

**SYNOPSIS**

```zig
fn sqlite3_database_file_object(base: *SQLiteBase, text: [*c]const u8) ?*sqlite.File
```

**SINCE**

1.1. LVO -412.

**INPUTS**

- `text`: as SQLite's `sqlite3_database_file_object` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/database_file_object.html says.

**BEHAVIOR**

SQLite's `sqlite3_database_file_object`, unchanged: what
https://sqlite.org/c3ref/database_file_object.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_db_cacheflush

Flush caches to disk mid-transaction.

**SYNOPSIS**

```zig
fn sqlite3_db_cacheflush(base: *SQLiteBase, db: ?*sqlite.Database) c_int
```

**SINCE**

1.1. LVO -1188.

**INPUTS**

- `db`: as SQLite's `sqlite3_db_cacheflush` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/db_cacheflush.html says.

**BEHAVIOR**

SQLite's `sqlite3_db_cacheflush`, unchanged: what
https://sqlite.org/c3ref/db_cacheflush.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_db_filename

Return The Filename For A Database Connection.

**SYNOPSIS**

```zig
fn sqlite3_db_filename(base: *SQLiteBase, db: ?*sqlite.Database, zDbName: [*c]const u8) [*c]const u8
```

**SINCE**

1.1. LVO -908.

**INPUTS**

- `db`: as SQLite's `sqlite3_db_filename` has it.
- `zDbName`: as SQLite's `sqlite3_db_filename` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/db_filename.html says.

**BEHAVIOR**

SQLite's `sqlite3_db_filename`, unchanged: what
https://sqlite.org/c3ref/db_filename.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_db_handle

Find The Database Handle Of A Prepared Statement.

**SYNOPSIS**

```zig
fn sqlite3_db_handle(base: *SQLiteBase, statement: ?*sqlite.Statement) ?*sqlite.Database
```

**SINCE**

1.1. LVO -900.

**INPUTS**

- `statement`: as SQLite's `sqlite3_db_handle` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/db_handle.html says.

**BEHAVIOR**

SQLite's `sqlite3_db_handle`, unchanged: what
https://sqlite.org/c3ref/db_handle.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_db_mutex

Retrieve the mutex for a database connection.

**SYNOPSIS**

```zig
fn sqlite3_db_mutex(base: *SQLiteBase, db: ?*sqlite.Database) ?*sqlite.Mutex
```

**SINCE**

1.1. LVO -1032.

**INPUTS**

- `db`: as SQLite's `sqlite3_db_mutex` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/db_mutex.html says.

**BEHAVIOR**

SQLite's `sqlite3_db_mutex`, unchanged: what
https://sqlite.org/c3ref/db_mutex.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_db_name

Return The Schema Name For A Database Connection.

**SYNOPSIS**

```zig
fn sqlite3_db_name(base: *SQLiteBase, db: ?*sqlite.Database, N: c_int) [*c]const u8
```

**SINCE**

1.1. LVO -904.

**INPUTS**

- `db`: as SQLite's `sqlite3_db_name` has it.
- `N`: as SQLite's `sqlite3_db_name` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/db_name.html says.

**BEHAVIOR**

SQLite's `sqlite3_db_name`, unchanged: what
https://sqlite.org/c3ref/db_name.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_db_readonly

Determine if a database is read-only.

**SYNOPSIS**

```zig
fn sqlite3_db_readonly(base: *SQLiteBase, db: ?*sqlite.Database, zDbName: [*c]const u8) c_int
```

**SINCE**

1.1. LVO -912.

**INPUTS**

- `db`: as SQLite's `sqlite3_db_readonly` has it.
- `zDbName`: as SQLite's `sqlite3_db_readonly` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/db_readonly.html says.

**BEHAVIOR**

SQLite's `sqlite3_db_readonly`, unchanged: what
https://sqlite.org/c3ref/db_readonly.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_db_release_memory

Free Memory Used By A Database Connection.

**SYNOPSIS**

```zig
fn sqlite3_db_release_memory(base: *SQLiteBase, db: ?*sqlite.Database) c_int
```

**SINCE**

1.1. LVO -948.

**INPUTS**

- `db`: as SQLite's `sqlite3_db_release_memory` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/db_release_memory.html says.

**BEHAVIOR**

SQLite's `sqlite3_db_release_memory`, unchanged: what
https://sqlite.org/c3ref/db_release_memory.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_db_status

Database Connection Status.

**SYNOPSIS**

```zig
fn sqlite3_db_status(base: *SQLiteBase, db: ?*sqlite.Database, op: c_int, pCur: [*c]c_int, pHiwtr: [*c]c_int, resetFlg: c_int) c_int
```

**SINCE**

1.1. LVO -1096.

**INPUTS**

- `db`: as SQLite's `sqlite3_db_status` has it.
- `op`: as SQLite's `sqlite3_db_status` has it.
- `pCur`: as SQLite's `sqlite3_db_status` has it.
- `pHiwtr`: as SQLite's `sqlite3_db_status` has it.
- `resetFlg`: as SQLite's `sqlite3_db_status` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/db_status.html says.

**BEHAVIOR**

SQLite's `sqlite3_db_status`, unchanged: what
https://sqlite.org/c3ref/db_status.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_declare_vtab

Declare The Schema Of A Virtual Table.

**SYNOPSIS**

```zig
fn sqlite3_declare_vtab(base: *SQLiteBase, db: ?*sqlite.Database, zSQL: [*c]const u8) c_int
```

**SINCE**

1.1. LVO -980.

**INPUTS**

- `db`: as SQLite's `sqlite3_declare_vtab` has it.
- `zSQL`: as SQLite's `sqlite3_declare_vtab` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/declare_vtab.html says.

**BEHAVIOR**

SQLite's `sqlite3_declare_vtab`, unchanged: what
https://sqlite.org/c3ref/declare_vtab.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_deserialize

Deserialize a database.

**SYNOPSIS**

```zig
fn sqlite3_deserialize(base: *SQLiteBase, db: ?*sqlite.Database, zSchema: [*c]const u8, pData: [*c]u8, szDb: i64, szBuf: i64, mFlags: c_uint) c_int
```

**SINCE**

1.1. LVO -1200.

**INPUTS**

- `db`: as SQLite's `sqlite3_deserialize` has it.
- `zSchema`: as SQLite's `sqlite3_deserialize` has it.
- `pData`: as SQLite's `sqlite3_deserialize` has it.
- `szDb`: as SQLite's `sqlite3_deserialize` has it.
- `szBuf`: as SQLite's `sqlite3_deserialize` has it.
- `mFlags`: as SQLite's `sqlite3_deserialize` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/deserialize.html says.

**BEHAVIOR**

SQLite's `sqlite3_deserialize`, unchanged: what
https://sqlite.org/c3ref/deserialize.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_drop_modules

Remove Unnecessary Virtual Table Implementations.

**SYNOPSIS**

```zig
fn sqlite3_drop_modules(base: *SQLiteBase, db: ?*sqlite.Database, azKeep: [*c][*c]const u8) c_int
```

**SINCE**

1.1. LVO -976.

**INPUTS**

- `db`: as SQLite's `sqlite3_drop_modules` has it.
- `azKeep`: as SQLite's `sqlite3_drop_modules` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/drop_modules.html says.

**BEHAVIOR**

SQLite's `sqlite3_drop_modules`, unchanged: what
https://sqlite.org/c3ref/drop_modules.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_enable_shared_cache

Enable Or Disable Shared Pager Cache.

**SYNOPSIS**

```zig
fn sqlite3_enable_shared_cache(base: *SQLiteBase, n: c_int) c_int
```

**SINCE**

1.1. LVO -940.

**INPUTS**

- `n`: as SQLite's `sqlite3_enable_shared_cache` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/enable_shared_cache.html says.

**BEHAVIOR**

SQLite's `sqlite3_enable_shared_cache`, unchanged: what
https://sqlite.org/c3ref/enable_shared_cache.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.
The setting is the library's: it holds for every database opened after
it, of every program.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_errcode

Error Codes And Messages.

**SYNOPSIS**

```zig
fn sqlite3_errcode(base: *SQLiteBase, db: ?*sqlite.Database) c_int
```

**SINCE**

1.1. LVO -424.

**INPUTS**

- `db`: as SQLite's `sqlite3_errcode` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/errcode.html says.

**BEHAVIOR**

SQLite's `sqlite3_errcode`, unchanged: what
https://sqlite.org/c3ref/errcode.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_extended_errcode`, `sqlite3_errmsg`, `sqlite3_errmsg16`,
`sqlite3_errstr`, `sqlite3_error_offset`

## sqlite3_errmsg

Error Codes And Messages.

**SYNOPSIS**

```zig
fn sqlite3_errmsg(base: *SQLiteBase, db: ?*sqlite.Database) [*c]const u8
```

**SINCE**

1.1. LVO -432.

**INPUTS**

- `db`: as SQLite's `sqlite3_errmsg` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/errcode.html says.

**BEHAVIOR**

SQLite's `sqlite3_errmsg`, unchanged: what
https://sqlite.org/c3ref/errcode.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_errcode`, `sqlite3_extended_errcode`, `sqlite3_errmsg16`,
`sqlite3_errstr`, `sqlite3_error_offset`

## sqlite3_errmsg16

Error Codes And Messages.

**SYNOPSIS**

```zig
fn sqlite3_errmsg16(base: *SQLiteBase, db: ?*sqlite.Database) ?*const anyopaque
```

**SINCE**

1.1. LVO -436.

**INPUTS**

- `db`: as SQLite's `sqlite3_errmsg16` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/errcode.html says.

**BEHAVIOR**

SQLite's `sqlite3_errmsg16`, unchanged: what
https://sqlite.org/c3ref/errcode.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_errcode`, `sqlite3_extended_errcode`, `sqlite3_errmsg`,
`sqlite3_errstr`, `sqlite3_error_offset`

## sqlite3_error_offset

Error Codes And Messages.

**SYNOPSIS**

```zig
fn sqlite3_error_offset(base: *SQLiteBase, db: ?*sqlite.Database) c_int
```

**SINCE**

1.1. LVO -444.

**INPUTS**

- `db`: as SQLite's `sqlite3_error_offset` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/errcode.html says.

**BEHAVIOR**

SQLite's `sqlite3_error_offset`, unchanged: what
https://sqlite.org/c3ref/errcode.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_errcode`, `sqlite3_extended_errcode`, `sqlite3_errmsg`,
`sqlite3_errmsg16`, `sqlite3_errstr`

## sqlite3_errstr

Error Codes And Messages.

**SYNOPSIS**

```zig
fn sqlite3_errstr(base: *SQLiteBase, n: c_int) [*c]const u8
```

**SINCE**

1.1. LVO -440.

**INPUTS**

- `n`: as SQLite's `sqlite3_errstr` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/errcode.html says.

**BEHAVIOR**

SQLite's `sqlite3_errstr`, unchanged: what
https://sqlite.org/c3ref/errcode.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_errcode`, `sqlite3_extended_errcode`, `sqlite3_errmsg`,
`sqlite3_errmsg16`, `sqlite3_error_offset`

## sqlite3_exec

One-Step Query Execution Interface.

**SYNOPSIS**

```zig
fn sqlite3_exec(base: *SQLiteBase, db: ?*sqlite.Database, sql: [*c]const u8, callback: ?*const fn (?*anyopaque, c_int, [*c][*c]u8, [*c][*c]u8) callconv(.c) c_int, data: ?*anyopaque, errmsg: [*c][*c]u8) c_int
```

**SINCE**

1.1. LVO -244.

**INPUTS**

- `db`: as SQLite's `sqlite3_exec` has it.
- `sql`: as SQLite's `sqlite3_exec` has it.
- `callback`: as SQLite's `sqlite3_exec` has it.
- `data`: as SQLite's `sqlite3_exec` has it.
- `errmsg`: as SQLite's `sqlite3_exec` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/exec.html says.

**BEHAVIOR**

SQLite's `sqlite3_exec`, unchanged: what
https://sqlite.org/c3ref/exec.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_expanded_sql

Retrieving Statement SQL.

**SYNOPSIS**

```zig
fn sqlite3_expanded_sql(base: *SQLiteBase, pStmt: ?*sqlite.Statement) [*c]u8
```

**SINCE**

1.1. LVO -480.

**INPUTS**

- `pStmt`: as SQLite's `sqlite3_expanded_sql` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/sql.html says.

**BEHAVIOR**

SQLite's `sqlite3_expanded_sql`, unchanged: what
https://sqlite.org/c3ref/sql.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_sql`

## sqlite3_expired

Deprecated Functions.

**SYNOPSIS**

```zig
fn sqlite3_expired(base: *SQLiteBase, statement: ?*sqlite.Statement) c_int
```

**SINCE**

1.1. LVO -664.

**INPUTS**

- `statement`: as SQLite's `sqlite3_expired` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/aggregate_count.html says.

**BEHAVIOR**

SQLite's `sqlite3_expired`, unchanged: what
https://sqlite.org/c3ref/aggregate_count.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_aggregate_count`, `sqlite3_transfer_bindings`,
`sqlite3_global_recover`, `sqlite3_thread_cleanup`,
`sqlite3_memory_alarm`

## sqlite3_extended_errcode

Error Codes And Messages.

**SYNOPSIS**

```zig
fn sqlite3_extended_errcode(base: *SQLiteBase, db: ?*sqlite.Database) c_int
```

**SINCE**

1.1. LVO -428.

**INPUTS**

- `db`: as SQLite's `sqlite3_extended_errcode` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/errcode.html says.

**BEHAVIOR**

SQLite's `sqlite3_extended_errcode`, unchanged: what
https://sqlite.org/c3ref/errcode.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_errcode`, `sqlite3_errmsg`, `sqlite3_errmsg16`,
`sqlite3_errstr`, `sqlite3_error_offset`

## sqlite3_extended_result_codes

Enable Or Disable Extended Result Codes.

**SYNOPSIS**

```zig
fn sqlite3_extended_result_codes(base: *SQLiteBase, db: ?*sqlite.Database, onoff: c_int) c_int
```

**SINCE**

1.1. LVO -256.

**INPUTS**

- `db`: as SQLite's `sqlite3_extended_result_codes` has it.
- `onoff`: as SQLite's `sqlite3_extended_result_codes` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/extended_result_codes.html says.

**BEHAVIOR**

SQLite's `sqlite3_extended_result_codes`, unchanged: what
https://sqlite.org/c3ref/extended_result_codes.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_file_control

Low-Level Control Of Database Files.

**SYNOPSIS**

```zig
fn sqlite3_file_control(base: *SQLiteBase, db: ?*sqlite.Database, zDbName: [*c]const u8, op: c_int, data: ?*anyopaque) c_int
```

**SINCE**

1.1. LVO -1036.

**INPUTS**

- `db`: as SQLite's `sqlite3_file_control` has it.
- `zDbName`: as SQLite's `sqlite3_file_control` has it.
- `op`: as SQLite's `sqlite3_file_control` has it.
- `data`: as SQLite's `sqlite3_file_control` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/file_control.html says.

**BEHAVIOR**

SQLite's `sqlite3_file_control`, unchanged: what
https://sqlite.org/c3ref/file_control.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_filename_database

Translate filenames.

**SYNOPSIS**

```zig
fn sqlite3_filename_database(base: *SQLiteBase, filename: [*c]const u8) [*c]const u8
```

**SINCE**

1.1. LVO -400.

**INPUTS**

- `filename`: as SQLite's `sqlite3_filename_database` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/filename_database.html says.

**BEHAVIOR**

SQLite's `sqlite3_filename_database`, unchanged: what
https://sqlite.org/c3ref/filename_database.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_filename_journal`, `sqlite3_filename_wal`

## sqlite3_filename_journal

Translate filenames.

**SYNOPSIS**

```zig
fn sqlite3_filename_journal(base: *SQLiteBase, filename: [*c]const u8) [*c]const u8
```

**SINCE**

1.1. LVO -404.

**INPUTS**

- `filename`: as SQLite's `sqlite3_filename_journal` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/filename_database.html says.

**BEHAVIOR**

SQLite's `sqlite3_filename_journal`, unchanged: what
https://sqlite.org/c3ref/filename_database.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_filename_database`, `sqlite3_filename_wal`

## sqlite3_filename_wal

Translate filenames.

**SYNOPSIS**

```zig
fn sqlite3_filename_wal(base: *SQLiteBase, filename: [*c]const u8) [*c]const u8
```

**SINCE**

1.1. LVO -408.

**INPUTS**

- `filename`: as SQLite's `sqlite3_filename_wal` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/filename_database.html says.

**BEHAVIOR**

SQLite's `sqlite3_filename_wal`, unchanged: what
https://sqlite.org/c3ref/filename_database.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_filename_database`, `sqlite3_filename_journal`

## sqlite3_finalize

Destroy A Prepared Statement Object.

**SYNOPSIS**

```zig
fn sqlite3_finalize(base: *SQLiteBase, pStmt: ?*sqlite.Statement) c_int
```

**SINCE**

1.1. LVO -636.

**INPUTS**

- `pStmt`: as SQLite's `sqlite3_finalize` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/finalize.html says.

**BEHAVIOR**

SQLite's `sqlite3_finalize`, unchanged: what
https://sqlite.org/c3ref/finalize.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_free

Memory Allocation Subsystem.

**SYNOPSIS**

```zig
fn sqlite3_free(base: *SQLiteBase, data: ?*anyopaque) void
```

**SINCE**

1.1. LVO -332.

**INPUTS**

- `data`: as SQLite's `sqlite3_free` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_free`, unchanged: what
https://sqlite.org/c3ref/malloc.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_malloc`, `sqlite3_malloc64`, `sqlite3_realloc`,
`sqlite3_realloc64`, `sqlite3_msize`

## sqlite3_free_filename

Create and Destroy VFS Filenames.

**SYNOPSIS**

```zig
fn sqlite3_free_filename(base: *SQLiteBase, filename: [*c]const u8) void
```

**SINCE**

1.1. LVO -420.

**INPUTS**

- `filename`: as SQLite's `sqlite3_free_filename` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_free_filename`, unchanged: what
https://sqlite.org/c3ref/create_filename.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_create_filename`

## sqlite3_free_table

Convenience Routines For Running Queries.

**SYNOPSIS**

```zig
fn sqlite3_free_table(base: *SQLiteBase, result: [*c][*c]u8) void
```

**SINCE**

1.1. LVO -312.

**INPUTS**

- `result`: as SQLite's `sqlite3_free_table` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_free_table`, unchanged: what
https://sqlite.org/c3ref/get_table.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_get_table`

## sqlite3_get_autocommit

Test For Auto-Commit Mode.

**SYNOPSIS**

```zig
fn sqlite3_get_autocommit(base: *SQLiteBase, db: ?*sqlite.Database) c_int
```

**SINCE**

1.1. LVO -896.

**INPUTS**

- `db`: as SQLite's `sqlite3_get_autocommit` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/get_autocommit.html says.

**BEHAVIOR**

SQLite's `sqlite3_get_autocommit`, unchanged: what
https://sqlite.org/c3ref/get_autocommit.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_get_auxdata

Function Auxiliary Data.

**SYNOPSIS**

```zig
fn sqlite3_get_auxdata(base: *SQLiteBase, context: ?*sqlite.Context, N: c_int) ?*anyopaque
```

**SINCE**

1.1. LVO -772.

**INPUTS**

- `context`: as SQLite's `sqlite3_get_auxdata` has it.
- `N`: as SQLite's `sqlite3_get_auxdata` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/get_auxdata.html says.

**BEHAVIOR**

SQLite's `sqlite3_get_auxdata`, unchanged: what
https://sqlite.org/c3ref/get_auxdata.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_set_auxdata`

## sqlite3_get_clientdata

Database Connection Client Data.

**SYNOPSIS**

```zig
fn sqlite3_get_clientdata(base: *SQLiteBase, db: ?*sqlite.Database, text: [*c]const u8) ?*anyopaque
```

**SINCE**

1.1. LVO -780.

**INPUTS**

- `db`: as SQLite's `sqlite3_get_clientdata` has it.
- `text`: as SQLite's `sqlite3_get_clientdata` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/get_clientdata.html says.

**BEHAVIOR**

SQLite's `sqlite3_get_clientdata`, unchanged: what
https://sqlite.org/c3ref/get_clientdata.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_set_clientdata`

## sqlite3_get_table

Convenience Routines For Running Queries.

**SYNOPSIS**

```zig
fn sqlite3_get_table(base: *SQLiteBase, db: ?*sqlite.Database, zSql: [*c]const u8, pazResult: [*c][*c][*c]u8, pnRow: [*c]c_int, pnColumn: [*c]c_int, pzErrmsg: [*c][*c]u8) c_int
```

**SINCE**

1.1. LVO -308.

**INPUTS**

- `db`: as SQLite's `sqlite3_get_table` has it.
- `zSql`: as SQLite's `sqlite3_get_table` has it.
- `pazResult`: as SQLite's `sqlite3_get_table` has it.
- `pnRow`: as SQLite's `sqlite3_get_table` has it.
- `pnColumn`: as SQLite's `sqlite3_get_table` has it.
- `pzErrmsg`: as SQLite's `sqlite3_get_table` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/get_table.html says.

**BEHAVIOR**

SQLite's `sqlite3_get_table`, unchanged: what
https://sqlite.org/c3ref/get_table.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_free_table`

## sqlite3_global_recover

Deprecated Functions.

**SYNOPSIS**

```zig
fn sqlite3_global_recover(base: *SQLiteBase) c_int
```

**SINCE**

1.1. LVO -672.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/aggregate_count.html says.

**BEHAVIOR**

SQLite's `sqlite3_global_recover`, unchanged: what
https://sqlite.org/c3ref/aggregate_count.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_aggregate_count`, `sqlite3_expired`,
`sqlite3_transfer_bindings`, `sqlite3_thread_cleanup`,
`sqlite3_memory_alarm`

## sqlite3_hard_heap_limit64

Impose A Limit On Heap Size.

**SYNOPSIS**

```zig
fn sqlite3_hard_heap_limit64(base: *SQLiteBase, N: i64) i64
```

**SINCE**

1.1. LVO -956.

**INPUTS**

- `N`: as SQLite's `sqlite3_hard_heap_limit64` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/soft_heap_limit64.html says.

**BEHAVIOR**

SQLite's `sqlite3_hard_heap_limit64`, unchanged: what
https://sqlite.org/c3ref/soft_heap_limit64.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.
The limit is the library's: it holds for every database of every program.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_soft_heap_limit64`

## sqlite3_initialize

Initialize The SQLite Library.

**SYNOPSIS**

```zig
fn sqlite3_initialize(base: *SQLiteBase) c_int
```

**SINCE**

1.1. LVO -248.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/initialize.html says.

**BEHAVIOR**

SQLite's `sqlite3_initialize`, unchanged: what
https://sqlite.org/c3ref/initialize.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_shutdown`

## sqlite3_interrupt

Interrupt A Long-Running Query.

**SYNOPSIS**

```zig
fn sqlite3_interrupt(base: *SQLiteBase, db: ?*sqlite.Database) void
```

**SINCE**

1.1. LVO -284.

**INPUTS**

- `db`: as SQLite's `sqlite3_interrupt` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_interrupt`, unchanged: what
https://sqlite.org/c3ref/interrupt.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.
Called from any task, while another is in a call on the database: that
call stops, with SQLITE_INTERRUPT, at its next chance.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_is_interrupted`

## sqlite3_is_interrupted

Interrupt A Long-Running Query.

**SYNOPSIS**

```zig
fn sqlite3_is_interrupted(base: *SQLiteBase, db: ?*sqlite.Database) c_int
```

**SINCE**

1.1. LVO -288.

**INPUTS**

- `db`: as SQLite's `sqlite3_is_interrupted` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/interrupt.html says.

**BEHAVIOR**

SQLite's `sqlite3_is_interrupted`, unchanged: what
https://sqlite.org/c3ref/interrupt.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_interrupt`

## sqlite3_keyword_check

SQL Keyword Checking.

**SYNOPSIS**

```zig
fn sqlite3_keyword_check(base: *SQLiteBase, text: [*c]const u8, n: c_int) c_int
```

**SINCE**

1.1. LVO -1048.

**INPUTS**

- `text`: as SQLite's `sqlite3_keyword_check` has it.
- `n`: as SQLite's `sqlite3_keyword_check` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/keyword_count.html says.

**BEHAVIOR**

SQLite's `sqlite3_keyword_check`, unchanged: what
https://sqlite.org/c3ref/keyword_count.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_keyword_count`, `sqlite3_keyword_name`

## sqlite3_keyword_count

SQL Keyword Checking.

**SYNOPSIS**

```zig
fn sqlite3_keyword_count(base: *SQLiteBase) c_int
```

**SINCE**

1.1. LVO -1040.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/keyword_count.html says.

**BEHAVIOR**

SQLite's `sqlite3_keyword_count`, unchanged: what
https://sqlite.org/c3ref/keyword_count.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_keyword_name`, `sqlite3_keyword_check`

## sqlite3_keyword_name

SQL Keyword Checking.

**SYNOPSIS**

```zig
fn sqlite3_keyword_name(base: *SQLiteBase, n: c_int, arg2: [*c][*c]const u8, arg3: [*c]c_int) c_int
```

**SINCE**

1.1. LVO -1044.

**INPUTS**

- `n`: as SQLite's `sqlite3_keyword_name` has it.
- `arg2`: as SQLite's `sqlite3_keyword_name` has it.
- `arg3`: as SQLite's `sqlite3_keyword_name` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/keyword_count.html says.

**BEHAVIOR**

SQLite's `sqlite3_keyword_name`, unchanged: what
https://sqlite.org/c3ref/keyword_count.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_keyword_count`, `sqlite3_keyword_check`

## sqlite3_last_insert_rowid

Last Insert Rowid.

**SYNOPSIS**

```zig
fn sqlite3_last_insert_rowid(base: *SQLiteBase, db: ?*sqlite.Database) i64
```

**SINCE**

1.1. LVO -260.

**INPUTS**

- `db`: as SQLite's `sqlite3_last_insert_rowid` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/last_insert_rowid.html says.

**BEHAVIOR**

SQLite's `sqlite3_last_insert_rowid`, unchanged: what
https://sqlite.org/c3ref/last_insert_rowid.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_libversion

Run-Time Library Version Numbers.

**SYNOPSIS**

```zig
fn sqlite3_libversion(base: *SQLiteBase) [*c]const u8
```

**SINCE**

1.1. LVO -212.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/libversion.html says.

**BEHAVIOR**

SQLite's `sqlite3_libversion`, unchanged: what
https://sqlite.org/c3ref/libversion.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_sourceid`, `sqlite3_libversion_number`

## sqlite3_libversion_number

Run-Time Library Version Numbers.

**SYNOPSIS**

```zig
fn sqlite3_libversion_number(base: *SQLiteBase) c_int
```

**SINCE**

1.1. LVO -220.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/libversion.html says.

**BEHAVIOR**

SQLite's `sqlite3_libversion_number`, unchanged: what
https://sqlite.org/c3ref/libversion.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_libversion`, `sqlite3_sourceid`

## sqlite3_limit

Run-time Limits.

**SYNOPSIS**

```zig
fn sqlite3_limit(base: *SQLiteBase, db: ?*sqlite.Database, id: c_int, newVal: c_int) c_int
```

**SINCE**

1.1. LVO -448.

**INPUTS**

- `db`: as SQLite's `sqlite3_limit` has it.
- `id`: as SQLite's `sqlite3_limit` has it.
- `newVal`: as SQLite's `sqlite3_limit` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/limit.html says.

**BEHAVIOR**

SQLite's `sqlite3_limit`, unchanged: what
https://sqlite.org/c3ref/limit.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_malloc

Memory Allocation Subsystem.

**SYNOPSIS**

```zig
fn sqlite3_malloc(base: *SQLiteBase, n: c_int) ?*anyopaque
```

**SINCE**

1.1. LVO -316.

**INPUTS**

- `n`: as SQLite's `sqlite3_malloc` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/malloc.html says.

**BEHAVIOR**

SQLite's `sqlite3_malloc`, unchanged: what
https://sqlite.org/c3ref/malloc.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.
exec's memory, as all of SQLite's is here: the block belongs to the task
that called, and is given back by `sqlite3_free`.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_malloc64`, `sqlite3_realloc`, `sqlite3_realloc64`,
`sqlite3_free`, `sqlite3_msize`

## sqlite3_malloc64

Memory Allocation Subsystem.

**SYNOPSIS**

```zig
fn sqlite3_malloc64(base: *SQLiteBase, number: u64) ?*anyopaque
```

**SINCE**

1.1. LVO -320.

**INPUTS**

- `number`: as SQLite's `sqlite3_malloc64` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/malloc.html says.

**BEHAVIOR**

SQLite's `sqlite3_malloc64`, unchanged: what
https://sqlite.org/c3ref/malloc.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.
exec's memory, as all of SQLite's is here: the block belongs to the task
that called, and is given back by `sqlite3_free`.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_malloc`, `sqlite3_realloc`, `sqlite3_realloc64`,
`sqlite3_free`, `sqlite3_msize`

## sqlite3_memory_alarm

Deprecated Functions.

**SYNOPSIS**

```zig
fn sqlite3_memory_alarm(base: *SQLiteBase, callback: ?*const fn (?*anyopaque, i64, c_int) callconv(.c) void, data: ?*anyopaque, number: i64) c_int
```

**SINCE**

1.1. LVO -680.

**INPUTS**

- `callback`: as SQLite's `sqlite3_memory_alarm` has it.
- `data`: as SQLite's `sqlite3_memory_alarm` has it.
- `number`: as SQLite's `sqlite3_memory_alarm` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/aggregate_count.html says.

**BEHAVIOR**

SQLite's `sqlite3_memory_alarm`, unchanged: what
https://sqlite.org/c3ref/aggregate_count.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_aggregate_count`, `sqlite3_expired`,
`sqlite3_transfer_bindings`, `sqlite3_global_recover`,
`sqlite3_thread_cleanup`

## sqlite3_memory_highwater

Memory Allocator Statistics.

**SYNOPSIS**

```zig
fn sqlite3_memory_highwater(base: *SQLiteBase, resetFlag: c_int) i64
```

**SINCE**

1.1. LVO -344.

**INPUTS**

- `resetFlag`: as SQLite's `sqlite3_memory_highwater` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/memory_used.html says.

**BEHAVIOR**

SQLite's `sqlite3_memory_highwater`, unchanged: what
https://sqlite.org/c3ref/memory_used.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.
The memory of every database of every program.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_memory_used`

## sqlite3_memory_used

Memory Allocator Statistics.

**SYNOPSIS**

```zig
fn sqlite3_memory_used(base: *SQLiteBase) i64
```

**SINCE**

1.1. LVO -340.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/memory_used.html says.

**BEHAVIOR**

SQLite's `sqlite3_memory_used`, unchanged: what
https://sqlite.org/c3ref/memory_used.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.
The memory of every database of every program.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_memory_highwater`

## sqlite3_msize

Memory Allocation Subsystem.

**SYNOPSIS**

```zig
fn sqlite3_msize(base: *SQLiteBase, data: ?*anyopaque) u64
```

**SINCE**

1.1. LVO -336.

**INPUTS**

- `data`: as SQLite's `sqlite3_msize` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/malloc.html says.

**BEHAVIOR**

SQLite's `sqlite3_msize`, unchanged: what
https://sqlite.org/c3ref/malloc.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_malloc`, `sqlite3_malloc64`, `sqlite3_realloc`,
`sqlite3_realloc64`, `sqlite3_free`

## sqlite3_mutex_alloc

Mutexes.

**SYNOPSIS**

```zig
fn sqlite3_mutex_alloc(base: *SQLiteBase, n: c_int) ?*sqlite.Mutex
```

**SINCE**

1.1. LVO -1012.

**INPUTS**

- `n`: as SQLite's `sqlite3_mutex_alloc` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/mutex_alloc.html says.

**BEHAVIOR**

SQLite's `sqlite3_mutex_alloc`, unchanged: what
https://sqlite.org/c3ref/mutex_alloc.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_mutex_free`, `sqlite3_mutex_enter`, `sqlite3_mutex_try`,
`sqlite3_mutex_leave`

## sqlite3_mutex_enter

Mutexes.

**SYNOPSIS**

```zig
fn sqlite3_mutex_enter(base: *SQLiteBase, mutex: ?*sqlite.Mutex) void
```

**SINCE**

1.1. LVO -1020.

**INPUTS**

- `mutex`: as SQLite's `sqlite3_mutex_enter` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_mutex_enter`, unchanged: what
https://sqlite.org/c3ref/mutex_alloc.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_mutex_alloc`, `sqlite3_mutex_free`, `sqlite3_mutex_try`,
`sqlite3_mutex_leave`

## sqlite3_mutex_free

Mutexes.

**SYNOPSIS**

```zig
fn sqlite3_mutex_free(base: *SQLiteBase, mutex: ?*sqlite.Mutex) void
```

**SINCE**

1.1. LVO -1016.

**INPUTS**

- `mutex`: as SQLite's `sqlite3_mutex_free` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_mutex_free`, unchanged: what
https://sqlite.org/c3ref/mutex_alloc.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_mutex_alloc`, `sqlite3_mutex_enter`, `sqlite3_mutex_try`,
`sqlite3_mutex_leave`

## sqlite3_mutex_leave

Mutexes.

**SYNOPSIS**

```zig
fn sqlite3_mutex_leave(base: *SQLiteBase, mutex: ?*sqlite.Mutex) void
```

**SINCE**

1.1. LVO -1028.

**INPUTS**

- `mutex`: as SQLite's `sqlite3_mutex_leave` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_mutex_leave`, unchanged: what
https://sqlite.org/c3ref/mutex_alloc.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_mutex_alloc`, `sqlite3_mutex_free`, `sqlite3_mutex_enter`,
`sqlite3_mutex_try`

## sqlite3_mutex_try

Mutexes.

**SYNOPSIS**

```zig
fn sqlite3_mutex_try(base: *SQLiteBase, mutex: ?*sqlite.Mutex) c_int
```

**SINCE**

1.1. LVO -1024.

**INPUTS**

- `mutex`: as SQLite's `sqlite3_mutex_try` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/mutex_alloc.html says.

**BEHAVIOR**

SQLite's `sqlite3_mutex_try`, unchanged: what
https://sqlite.org/c3ref/mutex_alloc.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_mutex_alloc`, `sqlite3_mutex_free`, `sqlite3_mutex_enter`,
`sqlite3_mutex_leave`

## sqlite3_next_stmt

Find the next prepared statement.

**SYNOPSIS**

```zig
fn sqlite3_next_stmt(base: *SQLiteBase, pDb: ?*sqlite.Database, pStmt: ?*sqlite.Statement) ?*sqlite.Statement
```

**SINCE**

1.1. LVO -920.

**INPUTS**

- `pDb`: as SQLite's `sqlite3_next_stmt` has it.
- `pStmt`: as SQLite's `sqlite3_next_stmt` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/next_stmt.html says.

**BEHAVIOR**

SQLite's `sqlite3_next_stmt`, unchanged: what
https://sqlite.org/c3ref/next_stmt.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_open

Opening A New Database Connection.

**SYNOPSIS**

```zig
fn sqlite3_open(base: *SQLiteBase, filename: [*c]const u8, ppDb: [*c]?*sqlite.Database) c_int
```

**SINCE**

1.1. LVO -372.

**INPUTS**

- `filename`: as SQLite's `sqlite3_open` has it.
- `ppDb`: as SQLite's `sqlite3_open` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/open.html says.

**BEHAVIOR**

SQLite's `sqlite3_open`, unchanged: what
https://sqlite.org/c3ref/open.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_open16`, `sqlite3_open_v2`

## sqlite3_open16

Opening A New Database Connection.

**SYNOPSIS**

```zig
fn sqlite3_open16(base: *SQLiteBase, filename: ?*const anyopaque, ppDb: [*c]?*sqlite.Database) c_int
```

**SINCE**

1.1. LVO -376.

**INPUTS**

- `filename`: as SQLite's `sqlite3_open16` has it.
- `ppDb`: as SQLite's `sqlite3_open16` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/open.html says.

**BEHAVIOR**

SQLite's `sqlite3_open16`, unchanged: what
https://sqlite.org/c3ref/open.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_open`, `sqlite3_open_v2`

## sqlite3_open_v2

Opening A New Database Connection.

**SYNOPSIS**

```zig
fn sqlite3_open_v2(base: *SQLiteBase, filename: [*c]const u8, ppDb: [*c]?*sqlite.Database, flags: c_int, zVfs: [*c]const u8) c_int
```

**SINCE**

1.1. LVO -380.

**INPUTS**

- `filename`: as SQLite's `sqlite3_open_v2` has it.
- `ppDb`: as SQLite's `sqlite3_open_v2` has it.
- `flags`: as SQLite's `sqlite3_open_v2` has it.
- `zVfs`: as SQLite's `sqlite3_open_v2` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/open.html says.

**BEHAVIOR**

SQLite's `sqlite3_open_v2`, unchanged: what
https://sqlite.org/c3ref/open.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_open`, `sqlite3_open16`

## sqlite3_overload_function

Overload A Function For A Virtual Table.

**SYNOPSIS**

```zig
fn sqlite3_overload_function(base: *SQLiteBase, db: ?*sqlite.Database, zFuncName: [*c]const u8, nArg: c_int) c_int
```

**SINCE**

1.1. LVO -984.

**INPUTS**

- `db`: as SQLite's `sqlite3_overload_function` has it.
- `zFuncName`: as SQLite's `sqlite3_overload_function` has it.
- `nArg`: as SQLite's `sqlite3_overload_function` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/overload_function.html says.

**BEHAVIOR**

SQLite's `sqlite3_overload_function`, unchanged: what
https://sqlite.org/c3ref/overload_function.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_prepare

Compiling An SQL Statement.

**SYNOPSIS**

```zig
fn sqlite3_prepare(base: *SQLiteBase, db: ?*sqlite.Database, zSql: [*c]const u8, nByte: c_int, ppStmt: [*c]?*sqlite.Statement, pzTail: [*c][*c]const u8) c_int
```

**SINCE**

1.1. LVO -452.

**INPUTS**

- `db`: as SQLite's `sqlite3_prepare` has it.
- `zSql`: as SQLite's `sqlite3_prepare` has it.
- `nByte`: as SQLite's `sqlite3_prepare` has it.
- `ppStmt`: as SQLite's `sqlite3_prepare` has it.
- `pzTail`: as SQLite's `sqlite3_prepare` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/prepare.html says.

**BEHAVIOR**

SQLite's `sqlite3_prepare`, unchanged: what
https://sqlite.org/c3ref/prepare.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_prepare_v2`, `sqlite3_prepare_v3`, `sqlite3_prepare16`,
`sqlite3_prepare16_v2`, `sqlite3_prepare16_v3`

## sqlite3_prepare16

Compiling An SQL Statement.

**SYNOPSIS**

```zig
fn sqlite3_prepare16(base: *SQLiteBase, db: ?*sqlite.Database, zSql: ?*const anyopaque, nByte: c_int, ppStmt: [*c]?*sqlite.Statement, pzTail: [*c]?*const anyopaque) c_int
```

**SINCE**

1.1. LVO -464.

**INPUTS**

- `db`: as SQLite's `sqlite3_prepare16` has it.
- `zSql`: as SQLite's `sqlite3_prepare16` has it.
- `nByte`: as SQLite's `sqlite3_prepare16` has it.
- `ppStmt`: as SQLite's `sqlite3_prepare16` has it.
- `pzTail`: as SQLite's `sqlite3_prepare16` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/prepare.html says.

**BEHAVIOR**

SQLite's `sqlite3_prepare16`, unchanged: what
https://sqlite.org/c3ref/prepare.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_prepare`, `sqlite3_prepare_v2`, `sqlite3_prepare_v3`,
`sqlite3_prepare16_v2`, `sqlite3_prepare16_v3`

## sqlite3_prepare16_v2

Compiling An SQL Statement.

**SYNOPSIS**

```zig
fn sqlite3_prepare16_v2(base: *SQLiteBase, db: ?*sqlite.Database, zSql: ?*const anyopaque, nByte: c_int, ppStmt: [*c]?*sqlite.Statement, pzTail: [*c]?*const anyopaque) c_int
```

**SINCE**

1.1. LVO -468.

**INPUTS**

- `db`: as SQLite's `sqlite3_prepare16_v2` has it.
- `zSql`: as SQLite's `sqlite3_prepare16_v2` has it.
- `nByte`: as SQLite's `sqlite3_prepare16_v2` has it.
- `ppStmt`: as SQLite's `sqlite3_prepare16_v2` has it.
- `pzTail`: as SQLite's `sqlite3_prepare16_v2` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/prepare.html says.

**BEHAVIOR**

SQLite's `sqlite3_prepare16_v2`, unchanged: what
https://sqlite.org/c3ref/prepare.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_prepare`, `sqlite3_prepare_v2`, `sqlite3_prepare_v3`,
`sqlite3_prepare16`, `sqlite3_prepare16_v3`

## sqlite3_prepare16_v3

Compiling An SQL Statement.

**SYNOPSIS**

```zig
fn sqlite3_prepare16_v3(base: *SQLiteBase, db: ?*sqlite.Database, zSql: ?*const anyopaque, nByte: c_int, prepFlags: c_uint, ppStmt: [*c]?*sqlite.Statement, pzTail: [*c]?*const anyopaque) c_int
```

**SINCE**

1.1. LVO -472.

**INPUTS**

- `db`: as SQLite's `sqlite3_prepare16_v3` has it.
- `zSql`: as SQLite's `sqlite3_prepare16_v3` has it.
- `nByte`: as SQLite's `sqlite3_prepare16_v3` has it.
- `prepFlags`: as SQLite's `sqlite3_prepare16_v3` has it.
- `ppStmt`: as SQLite's `sqlite3_prepare16_v3` has it.
- `pzTail`: as SQLite's `sqlite3_prepare16_v3` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/prepare.html says.

**BEHAVIOR**

SQLite's `sqlite3_prepare16_v3`, unchanged: what
https://sqlite.org/c3ref/prepare.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_prepare`, `sqlite3_prepare_v2`, `sqlite3_prepare_v3`,
`sqlite3_prepare16`, `sqlite3_prepare16_v2`

## sqlite3_prepare_v2

Compiling An SQL Statement.

**SYNOPSIS**

```zig
fn sqlite3_prepare_v2(base: *SQLiteBase, db: ?*sqlite.Database, zSql: [*c]const u8, nByte: c_int, ppStmt: [*c]?*sqlite.Statement, pzTail: [*c][*c]const u8) c_int
```

**SINCE**

1.1. LVO -456.

**INPUTS**

- `db`: as SQLite's `sqlite3_prepare_v2` has it.
- `zSql`: as SQLite's `sqlite3_prepare_v2` has it.
- `nByte`: as SQLite's `sqlite3_prepare_v2` has it.
- `ppStmt`: as SQLite's `sqlite3_prepare_v2` has it.
- `pzTail`: as SQLite's `sqlite3_prepare_v2` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/prepare.html says.

**BEHAVIOR**

SQLite's `sqlite3_prepare_v2`, unchanged: what
https://sqlite.org/c3ref/prepare.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_prepare`, `sqlite3_prepare_v3`, `sqlite3_prepare16`,
`sqlite3_prepare16_v2`, `sqlite3_prepare16_v3`

## sqlite3_prepare_v3

Compiling An SQL Statement.

**SYNOPSIS**

```zig
fn sqlite3_prepare_v3(base: *SQLiteBase, db: ?*sqlite.Database, zSql: [*c]const u8, nByte: c_int, prepFlags: c_uint, ppStmt: [*c]?*sqlite.Statement, pzTail: [*c][*c]const u8) c_int
```

**SINCE**

1.1. LVO -460.

**INPUTS**

- `db`: as SQLite's `sqlite3_prepare_v3` has it.
- `zSql`: as SQLite's `sqlite3_prepare_v3` has it.
- `nByte`: as SQLite's `sqlite3_prepare_v3` has it.
- `prepFlags`: as SQLite's `sqlite3_prepare_v3` has it.
- `ppStmt`: as SQLite's `sqlite3_prepare_v3` has it.
- `pzTail`: as SQLite's `sqlite3_prepare_v3` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/prepare.html says.

**BEHAVIOR**

SQLite's `sqlite3_prepare_v3`, unchanged: what
https://sqlite.org/c3ref/prepare.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_prepare`, `sqlite3_prepare_v2`, `sqlite3_prepare16`,
`sqlite3_prepare16_v2`, `sqlite3_prepare16_v3`

## sqlite3_profile

Deprecated Tracing And Profiling Functions.

**SYNOPSIS**

```zig
fn sqlite3_profile(base: *SQLiteBase, db: ?*sqlite.Database, xProfile: ?*const fn (?*anyopaque, [*c]const u8, u64) callconv(.c) void, data: ?*anyopaque) ?*anyopaque
```

**SINCE**

1.1. LVO -360.

**INPUTS**

- `db`: as SQLite's `sqlite3_profile` has it.
- `xProfile`: as SQLite's `sqlite3_profile` has it.
- `data`: as SQLite's `sqlite3_profile` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/trace.html says.

**BEHAVIOR**

SQLite's `sqlite3_profile`, unchanged: what
https://sqlite.org/c3ref/trace.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_trace`

## sqlite3_progress_handler

Query Progress Callbacks.

**SYNOPSIS**

```zig
fn sqlite3_progress_handler(base: *SQLiteBase, db: ?*sqlite.Database, n: c_int, callback: ?*const fn (?*anyopaque) callconv(.c) c_int, data: ?*anyopaque) void
```

**SINCE**

1.1. LVO -368.

**INPUTS**

- `db`: as SQLite's `sqlite3_progress_handler` has it.
- `n`: as SQLite's `sqlite3_progress_handler` has it.
- `callback`: as SQLite's `sqlite3_progress_handler` has it.
- `data`: as SQLite's `sqlite3_progress_handler` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_progress_handler`, unchanged: what
https://sqlite.org/c3ref/progress_handler.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_randomness

Pseudo-Random Number Generator.

**SYNOPSIS**

```zig
fn sqlite3_randomness(base: *SQLiteBase, N: c_int, P: ?*anyopaque) void
```

**SINCE**

1.1. LVO -348.

**INPUTS**

- `N`: as SQLite's `sqlite3_randomness` has it.
- `P`: as SQLite's `sqlite3_randomness` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_randomness`, unchanged: what
https://sqlite.org/c3ref/randomness.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_realloc

Memory Allocation Subsystem.

**SYNOPSIS**

```zig
fn sqlite3_realloc(base: *SQLiteBase, data: ?*anyopaque, n: c_int) ?*anyopaque
```

**SINCE**

1.1. LVO -324.

**INPUTS**

- `data`: as SQLite's `sqlite3_realloc` has it.
- `n`: as SQLite's `sqlite3_realloc` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/malloc.html says.

**BEHAVIOR**

SQLite's `sqlite3_realloc`, unchanged: what
https://sqlite.org/c3ref/malloc.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_malloc`, `sqlite3_malloc64`, `sqlite3_realloc64`,
`sqlite3_free`, `sqlite3_msize`

## sqlite3_realloc64

Memory Allocation Subsystem.

**SYNOPSIS**

```zig
fn sqlite3_realloc64(base: *SQLiteBase, data: ?*anyopaque, number: u64) ?*anyopaque
```

**SINCE**

1.1. LVO -328.

**INPUTS**

- `data`: as SQLite's `sqlite3_realloc64` has it.
- `number`: as SQLite's `sqlite3_realloc64` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/malloc.html says.

**BEHAVIOR**

SQLite's `sqlite3_realloc64`, unchanged: what
https://sqlite.org/c3ref/malloc.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_malloc`, `sqlite3_malloc64`, `sqlite3_realloc`, `sqlite3_free`,
`sqlite3_msize`

## sqlite3_release_memory

Attempt To Free Heap Memory.

**SYNOPSIS**

```zig
fn sqlite3_release_memory(base: *SQLiteBase, n: c_int) c_int
```

**SINCE**

1.1. LVO -944.

**INPUTS**

- `n`: as SQLite's `sqlite3_release_memory` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/release_memory.html says.

**BEHAVIOR**

SQLite's `sqlite3_release_memory`, unchanged: what
https://sqlite.org/c3ref/release_memory.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.
Memory of every database of every program may be given back.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_reset

Reset A Prepared Statement Object.

**SYNOPSIS**

```zig
fn sqlite3_reset(base: *SQLiteBase, pStmt: ?*sqlite.Statement) c_int
```

**SINCE**

1.1. LVO -640.

**INPUTS**

- `pStmt`: as SQLite's `sqlite3_reset` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/reset.html says.

**BEHAVIOR**

SQLite's `sqlite3_reset`, unchanged: what
https://sqlite.org/c3ref/reset.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_result_blob

Setting The Result Of An SQL Function.

**SYNOPSIS**

```zig
fn sqlite3_result_blob(base: *SQLiteBase, context: ?*sqlite.Context, data: ?*const anyopaque, length: c_int, destructor: ?*const fn (?*anyopaque) callconv(.c) void) void
```

**SINCE**

1.1. LVO -788.

**INPUTS**

- `context`: as SQLite's `sqlite3_result_blob` has it.
- `data`: as SQLite's `sqlite3_result_blob` has it.
- `length`: as SQLite's `sqlite3_result_blob` has it.
- `destructor`: as SQLite's `sqlite3_result_blob` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_result_blob`, unchanged: what
https://sqlite.org/c3ref/result_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_result_blob64`, `sqlite3_result_double`,
`sqlite3_result_error`, `sqlite3_result_error16`,
`sqlite3_result_error_toobig`, `sqlite3_result_error_nomem`

## sqlite3_result_blob64

Setting The Result Of An SQL Function.

**SYNOPSIS**

```zig
fn sqlite3_result_blob64(base: *SQLiteBase, context: ?*sqlite.Context, data: ?*const anyopaque, length: u64, destructor: ?*const fn (?*anyopaque) callconv(.c) void) void
```

**SINCE**

1.1. LVO -792.

**INPUTS**

- `context`: as SQLite's `sqlite3_result_blob64` has it.
- `data`: as SQLite's `sqlite3_result_blob64` has it.
- `length`: as SQLite's `sqlite3_result_blob64` has it.
- `destructor`: as SQLite's `sqlite3_result_blob64` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_result_blob64`, unchanged: what
https://sqlite.org/c3ref/result_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_result_blob`, `sqlite3_result_double`, `sqlite3_result_error`,
`sqlite3_result_error16`, `sqlite3_result_error_toobig`,
`sqlite3_result_error_nomem`

## sqlite3_result_double

Setting The Result Of An SQL Function.

**SYNOPSIS**

```zig
fn sqlite3_result_double(base: *SQLiteBase, context: ?*sqlite.Context, number: f64) void
```

**SINCE**

1.1. LVO -796.

**INPUTS**

- `context`: as SQLite's `sqlite3_result_double` has it.
- `number`: as SQLite's `sqlite3_result_double` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_result_double`, unchanged: what
https://sqlite.org/c3ref/result_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_result_blob`, `sqlite3_result_blob64`, `sqlite3_result_error`,
`sqlite3_result_error16`, `sqlite3_result_error_toobig`,
`sqlite3_result_error_nomem`

## sqlite3_result_error

Setting The Result Of An SQL Function.

**SYNOPSIS**

```zig
fn sqlite3_result_error(base: *SQLiteBase, context: ?*sqlite.Context, data: [*c]const u8, length: c_int) void
```

**SINCE**

1.1. LVO -800.

**INPUTS**

- `context`: as SQLite's `sqlite3_result_error` has it.
- `data`: as SQLite's `sqlite3_result_error` has it.
- `length`: as SQLite's `sqlite3_result_error` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_result_error`, unchanged: what
https://sqlite.org/c3ref/result_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_result_blob`, `sqlite3_result_blob64`, `sqlite3_result_double`,
`sqlite3_result_error16`, `sqlite3_result_error_toobig`,
`sqlite3_result_error_nomem`

## sqlite3_result_error16

Setting The Result Of An SQL Function.

**SYNOPSIS**

```zig
fn sqlite3_result_error16(base: *SQLiteBase, context: ?*sqlite.Context, data: ?*const anyopaque, length: c_int) void
```

**SINCE**

1.1. LVO -804.

**INPUTS**

- `context`: as SQLite's `sqlite3_result_error16` has it.
- `data`: as SQLite's `sqlite3_result_error16` has it.
- `length`: as SQLite's `sqlite3_result_error16` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_result_error16`, unchanged: what
https://sqlite.org/c3ref/result_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_result_blob`, `sqlite3_result_blob64`, `sqlite3_result_double`,
`sqlite3_result_error`, `sqlite3_result_error_toobig`,
`sqlite3_result_error_nomem`

## sqlite3_result_error_code

Setting The Result Of An SQL Function.

**SYNOPSIS**

```zig
fn sqlite3_result_error_code(base: *SQLiteBase, context: ?*sqlite.Context, number: c_int) void
```

**SINCE**

1.1. LVO -816.

**INPUTS**

- `context`: as SQLite's `sqlite3_result_error_code` has it.
- `number`: as SQLite's `sqlite3_result_error_code` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_result_error_code`, unchanged: what
https://sqlite.org/c3ref/result_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_result_blob`, `sqlite3_result_blob64`, `sqlite3_result_double`,
`sqlite3_result_error`, `sqlite3_result_error16`,
`sqlite3_result_error_toobig`

## sqlite3_result_error_nomem

Setting The Result Of An SQL Function.

**SYNOPSIS**

```zig
fn sqlite3_result_error_nomem(base: *SQLiteBase, context: ?*sqlite.Context) void
```

**SINCE**

1.1. LVO -812.

**INPUTS**

- `context`: as SQLite's `sqlite3_result_error_nomem` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_result_error_nomem`, unchanged: what
https://sqlite.org/c3ref/result_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_result_blob`, `sqlite3_result_blob64`, `sqlite3_result_double`,
`sqlite3_result_error`, `sqlite3_result_error16`,
`sqlite3_result_error_toobig`

## sqlite3_result_error_toobig

Setting The Result Of An SQL Function.

**SYNOPSIS**

```zig
fn sqlite3_result_error_toobig(base: *SQLiteBase, context: ?*sqlite.Context) void
```

**SINCE**

1.1. LVO -808.

**INPUTS**

- `context`: as SQLite's `sqlite3_result_error_toobig` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_result_error_toobig`, unchanged: what
https://sqlite.org/c3ref/result_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_result_blob`, `sqlite3_result_blob64`, `sqlite3_result_double`,
`sqlite3_result_error`, `sqlite3_result_error16`,
`sqlite3_result_error_nomem`

## sqlite3_result_int

Setting The Result Of An SQL Function.

**SYNOPSIS**

```zig
fn sqlite3_result_int(base: *SQLiteBase, context: ?*sqlite.Context, number: c_int) void
```

**SINCE**

1.1. LVO -820.

**INPUTS**

- `context`: as SQLite's `sqlite3_result_int` has it.
- `number`: as SQLite's `sqlite3_result_int` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_result_int`, unchanged: what
https://sqlite.org/c3ref/result_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_result_blob`, `sqlite3_result_blob64`, `sqlite3_result_double`,
`sqlite3_result_error`, `sqlite3_result_error16`,
`sqlite3_result_error_toobig`

## sqlite3_result_int64

Setting The Result Of An SQL Function.

**SYNOPSIS**

```zig
fn sqlite3_result_int64(base: *SQLiteBase, context: ?*sqlite.Context, number: i64) void
```

**SINCE**

1.1. LVO -824.

**INPUTS**

- `context`: as SQLite's `sqlite3_result_int64` has it.
- `number`: as SQLite's `sqlite3_result_int64` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_result_int64`, unchanged: what
https://sqlite.org/c3ref/result_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_result_blob`, `sqlite3_result_blob64`, `sqlite3_result_double`,
`sqlite3_result_error`, `sqlite3_result_error16`,
`sqlite3_result_error_toobig`

## sqlite3_result_null

Setting The Result Of An SQL Function.

**SYNOPSIS**

```zig
fn sqlite3_result_null(base: *SQLiteBase, context: ?*sqlite.Context) void
```

**SINCE**

1.1. LVO -828.

**INPUTS**

- `context`: as SQLite's `sqlite3_result_null` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_result_null`, unchanged: what
https://sqlite.org/c3ref/result_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_result_blob`, `sqlite3_result_blob64`, `sqlite3_result_double`,
`sqlite3_result_error`, `sqlite3_result_error16`,
`sqlite3_result_error_toobig`

## sqlite3_result_pointer

Setting The Result Of An SQL Function.

**SYNOPSIS**

```zig
fn sqlite3_result_pointer(base: *SQLiteBase, context: ?*sqlite.Context, data: ?*anyopaque, text: [*c]const u8, destructor: ?*const fn (?*anyopaque) callconv(.c) void) void
```

**SINCE**

1.1. LVO -856.

**INPUTS**

- `context`: as SQLite's `sqlite3_result_pointer` has it.
- `data`: as SQLite's `sqlite3_result_pointer` has it.
- `text`: as SQLite's `sqlite3_result_pointer` has it.
- `destructor`: as SQLite's `sqlite3_result_pointer` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_result_pointer`, unchanged: what
https://sqlite.org/c3ref/result_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_result_blob`, `sqlite3_result_blob64`, `sqlite3_result_double`,
`sqlite3_result_error`, `sqlite3_result_error16`,
`sqlite3_result_error_toobig`

## sqlite3_result_subtype

Setting The Subtype Of An SQL Function.

**SYNOPSIS**

```zig
fn sqlite3_result_subtype(base: *SQLiteBase, context: ?*sqlite.Context, number: c_uint) void
```

**SINCE**

1.1. LVO -868.

**INPUTS**

- `context`: as SQLite's `sqlite3_result_subtype` has it.
- `number`: as SQLite's `sqlite3_result_subtype` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_result_subtype`, unchanged: what
https://sqlite.org/c3ref/result_subtype.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_result_text

Setting The Result Of An SQL Function.

**SYNOPSIS**

```zig
fn sqlite3_result_text(base: *SQLiteBase, context: ?*sqlite.Context, data: [*c]const u8, length: c_int, destructor: ?*const fn (?*anyopaque) callconv(.c) void) void
```

**SINCE**

1.1. LVO -832.

**INPUTS**

- `context`: as SQLite's `sqlite3_result_text` has it.
- `data`: as SQLite's `sqlite3_result_text` has it.
- `length`: as SQLite's `sqlite3_result_text` has it.
- `destructor`: as SQLite's `sqlite3_result_text` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_result_text`, unchanged: what
https://sqlite.org/c3ref/result_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_result_blob`, `sqlite3_result_blob64`, `sqlite3_result_double`,
`sqlite3_result_error`, `sqlite3_result_error16`,
`sqlite3_result_error_toobig`

## sqlite3_result_text16

Setting The Result Of An SQL Function.

**SYNOPSIS**

```zig
fn sqlite3_result_text16(base: *SQLiteBase, context: ?*sqlite.Context, data: ?*const anyopaque, length: c_int, destructor: ?*const fn (?*anyopaque) callconv(.c) void) void
```

**SINCE**

1.1. LVO -840.

**INPUTS**

- `context`: as SQLite's `sqlite3_result_text16` has it.
- `data`: as SQLite's `sqlite3_result_text16` has it.
- `length`: as SQLite's `sqlite3_result_text16` has it.
- `destructor`: as SQLite's `sqlite3_result_text16` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_result_text16`, unchanged: what
https://sqlite.org/c3ref/result_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_result_blob`, `sqlite3_result_blob64`, `sqlite3_result_double`,
`sqlite3_result_error`, `sqlite3_result_error16`,
`sqlite3_result_error_toobig`

## sqlite3_result_text16be

Setting The Result Of An SQL Function.

**SYNOPSIS**

```zig
fn sqlite3_result_text16be(base: *SQLiteBase, context: ?*sqlite.Context, data: ?*const anyopaque, length: c_int, destructor: ?*const fn (?*anyopaque) callconv(.c) void) void
```

**SINCE**

1.1. LVO -848.

**INPUTS**

- `context`: as SQLite's `sqlite3_result_text16be` has it.
- `data`: as SQLite's `sqlite3_result_text16be` has it.
- `length`: as SQLite's `sqlite3_result_text16be` has it.
- `destructor`: as SQLite's `sqlite3_result_text16be` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_result_text16be`, unchanged: what
https://sqlite.org/c3ref/result_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_result_blob`, `sqlite3_result_blob64`, `sqlite3_result_double`,
`sqlite3_result_error`, `sqlite3_result_error16`,
`sqlite3_result_error_toobig`

## sqlite3_result_text16le

Setting The Result Of An SQL Function.

**SYNOPSIS**

```zig
fn sqlite3_result_text16le(base: *SQLiteBase, context: ?*sqlite.Context, data: ?*const anyopaque, length: c_int, destructor: ?*const fn (?*anyopaque) callconv(.c) void) void
```

**SINCE**

1.1. LVO -844.

**INPUTS**

- `context`: as SQLite's `sqlite3_result_text16le` has it.
- `data`: as SQLite's `sqlite3_result_text16le` has it.
- `length`: as SQLite's `sqlite3_result_text16le` has it.
- `destructor`: as SQLite's `sqlite3_result_text16le` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_result_text16le`, unchanged: what
https://sqlite.org/c3ref/result_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_result_blob`, `sqlite3_result_blob64`, `sqlite3_result_double`,
`sqlite3_result_error`, `sqlite3_result_error16`,
`sqlite3_result_error_toobig`

## sqlite3_result_text64

Setting The Result Of An SQL Function.

**SYNOPSIS**

```zig
fn sqlite3_result_text64(base: *SQLiteBase, context: ?*sqlite.Context, data: [*c]const u8, length: u64, destructor: ?*const fn (?*anyopaque) callconv(.c) void, encoding: u8) void
```

**SINCE**

1.1. LVO -836.

**INPUTS**

- `context`: as SQLite's `sqlite3_result_text64` has it.
- `data`: as SQLite's `sqlite3_result_text64` has it.
- `length`: as SQLite's `sqlite3_result_text64` has it.
- `destructor`: as SQLite's `sqlite3_result_text64` has it.
- `encoding`: as SQLite's `sqlite3_result_text64` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_result_text64`, unchanged: what
https://sqlite.org/c3ref/result_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_result_blob`, `sqlite3_result_blob64`, `sqlite3_result_double`,
`sqlite3_result_error`, `sqlite3_result_error16`,
`sqlite3_result_error_toobig`

## sqlite3_result_value

Setting The Result Of An SQL Function.

**SYNOPSIS**

```zig
fn sqlite3_result_value(base: *SQLiteBase, context: ?*sqlite.Context, value: ?*sqlite.Value) void
```

**SINCE**

1.1. LVO -852.

**INPUTS**

- `context`: as SQLite's `sqlite3_result_value` has it.
- `value`: as SQLite's `sqlite3_result_value` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_result_value`, unchanged: what
https://sqlite.org/c3ref/result_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_result_blob`, `sqlite3_result_blob64`, `sqlite3_result_double`,
`sqlite3_result_error`, `sqlite3_result_error16`,
`sqlite3_result_error_toobig`

## sqlite3_result_zeroblob

Setting The Result Of An SQL Function.

**SYNOPSIS**

```zig
fn sqlite3_result_zeroblob(base: *SQLiteBase, context: ?*sqlite.Context, n: c_int) void
```

**SINCE**

1.1. LVO -860.

**INPUTS**

- `context`: as SQLite's `sqlite3_result_zeroblob` has it.
- `n`: as SQLite's `sqlite3_result_zeroblob` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_result_zeroblob`, unchanged: what
https://sqlite.org/c3ref/result_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_result_blob`, `sqlite3_result_blob64`, `sqlite3_result_double`,
`sqlite3_result_error`, `sqlite3_result_error16`,
`sqlite3_result_error_toobig`

## sqlite3_result_zeroblob64

Setting The Result Of An SQL Function.

**SYNOPSIS**

```zig
fn sqlite3_result_zeroblob64(base: *SQLiteBase, context: ?*sqlite.Context, n: u64) c_int
```

**SINCE**

1.1. LVO -864.

**INPUTS**

- `context`: as SQLite's `sqlite3_result_zeroblob64` has it.
- `n`: as SQLite's `sqlite3_result_zeroblob64` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/result_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_result_zeroblob64`, unchanged: what
https://sqlite.org/c3ref/result_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_result_blob`, `sqlite3_result_blob64`, `sqlite3_result_double`,
`sqlite3_result_error`, `sqlite3_result_error16`,
`sqlite3_result_error_toobig`

## sqlite3_rollback_hook

Commit And Rollback Notification Callbacks.

**SYNOPSIS**

```zig
fn sqlite3_rollback_hook(base: *SQLiteBase, db: ?*sqlite.Database, destructor: ?*const fn (?*anyopaque) callconv(.c) void, data: ?*anyopaque) ?*anyopaque
```

**SINCE**

1.1. LVO -928.

**INPUTS**

- `db`: as SQLite's `sqlite3_rollback_hook` has it.
- `destructor`: as SQLite's `sqlite3_rollback_hook` has it.
- `data`: as SQLite's `sqlite3_rollback_hook` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/commit_hook.html says.

**BEHAVIOR**

SQLite's `sqlite3_rollback_hook`, unchanged: what
https://sqlite.org/c3ref/commit_hook.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_commit_hook`

## sqlite3_serialize

Serialize a database.

**SYNOPSIS**

```zig
fn sqlite3_serialize(base: *SQLiteBase, db: ?*sqlite.Database, zSchema: [*c]const u8, piSize: [*c]i64, mFlags: c_uint) [*c]u8
```

**SINCE**

1.1. LVO -1196.

**INPUTS**

- `db`: as SQLite's `sqlite3_serialize` has it.
- `zSchema`: as SQLite's `sqlite3_serialize` has it.
- `piSize`: as SQLite's `sqlite3_serialize` has it.
- `mFlags`: as SQLite's `sqlite3_serialize` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/serialize.html says.

**BEHAVIOR**

SQLite's `sqlite3_serialize`, unchanged: what
https://sqlite.org/c3ref/serialize.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_set_authorizer

Compile-Time Authorization Callbacks.

**SYNOPSIS**

```zig
fn sqlite3_set_authorizer(base: *SQLiteBase, db: ?*sqlite.Database, xAuth: ?*const fn (?*anyopaque, c_int, [*c]const u8, [*c]const u8, [*c]const u8, [*c]const u8) callconv(.c) c_int, pUserData: ?*anyopaque) c_int
```

**SINCE**

1.1. LVO -352.

**INPUTS**

- `db`: as SQLite's `sqlite3_set_authorizer` has it.
- `xAuth`: as SQLite's `sqlite3_set_authorizer` has it.
- `pUserData`: as SQLite's `sqlite3_set_authorizer` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/set_authorizer.html says.

**BEHAVIOR**

SQLite's `sqlite3_set_authorizer`, unchanged: what
https://sqlite.org/c3ref/set_authorizer.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_set_auxdata

Function Auxiliary Data.

**SYNOPSIS**

```zig
fn sqlite3_set_auxdata(base: *SQLiteBase, context: ?*sqlite.Context, N: c_int, data: ?*anyopaque, destructor: ?*const fn (?*anyopaque) callconv(.c) void) void
```

**SINCE**

1.1. LVO -776.

**INPUTS**

- `context`: as SQLite's `sqlite3_set_auxdata` has it.
- `N`: as SQLite's `sqlite3_set_auxdata` has it.
- `data`: as SQLite's `sqlite3_set_auxdata` has it.
- `destructor`: as SQLite's `sqlite3_set_auxdata` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_set_auxdata`, unchanged: what
https://sqlite.org/c3ref/get_auxdata.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_get_auxdata`

## sqlite3_set_clientdata

Database Connection Client Data.

**SYNOPSIS**

```zig
fn sqlite3_set_clientdata(base: *SQLiteBase, db: ?*sqlite.Database, text: [*c]const u8, data: ?*anyopaque, destructor: ?*const fn (?*anyopaque) callconv(.c) void) c_int
```

**SINCE**

1.1. LVO -784.

**INPUTS**

- `db`: as SQLite's `sqlite3_set_clientdata` has it.
- `text`: as SQLite's `sqlite3_set_clientdata` has it.
- `data`: as SQLite's `sqlite3_set_clientdata` has it.
- `destructor`: as SQLite's `sqlite3_set_clientdata` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/get_clientdata.html says.

**BEHAVIOR**

SQLite's `sqlite3_set_clientdata`, unchanged: what
https://sqlite.org/c3ref/get_clientdata.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_get_clientdata`

## sqlite3_set_last_insert_rowid

Set the Last Insert Rowid value.

**SYNOPSIS**

```zig
fn sqlite3_set_last_insert_rowid(base: *SQLiteBase, db: ?*sqlite.Database, number: i64) void
```

**SINCE**

1.1. LVO -264.

**INPUTS**

- `db`: as SQLite's `sqlite3_set_last_insert_rowid` has it.
- `number`: as SQLite's `sqlite3_set_last_insert_rowid` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_set_last_insert_rowid`, unchanged: what
https://sqlite.org/c3ref/set_last_insert_rowid.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_shutdown

Initialize The SQLite Library.

**SYNOPSIS**

```zig
fn sqlite3_shutdown(base: *SQLiteBase) c_int
```

**SINCE**

1.1. LVO -252.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/initialize.html says.

**BEHAVIOR**

SQLite's `sqlite3_shutdown`, unchanged: what
https://sqlite.org/c3ref/initialize.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_initialize`

## sqlite3_sleep

Suspend Execution For A Short Time.

**SYNOPSIS**

```zig
fn sqlite3_sleep(base: *SQLiteBase, n: c_int) c_int
```

**SINCE**

1.1. LVO -892.

**INPUTS**

- `n`: as SQLite's `sqlite3_sleep` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/sleep.html says.

**BEHAVIOR**

SQLite's `sqlite3_sleep`, unchanged: what
https://sqlite.org/c3ref/sleep.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.
dos's `Delay`: in ticks of 20 milliseconds, rounded up.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_soft_heap_limit

Deprecated Soft Heap Limit Interface.

**SYNOPSIS**

```zig
fn sqlite3_soft_heap_limit(base: *SQLiteBase, N: c_int) void
```

**SINCE**

1.1. LVO -960.

**INPUTS**

- `N`: as SQLite's `sqlite3_soft_heap_limit` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_soft_heap_limit`, unchanged: what
https://sqlite.org/c3ref/soft_heap_limit.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.
The limit is the library's: it holds for every database of every program.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_soft_heap_limit64

Impose A Limit On Heap Size.

**SYNOPSIS**

```zig
fn sqlite3_soft_heap_limit64(base: *SQLiteBase, N: i64) i64
```

**SINCE**

1.1. LVO -952.

**INPUTS**

- `N`: as SQLite's `sqlite3_soft_heap_limit64` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/soft_heap_limit64.html says.

**BEHAVIOR**

SQLite's `sqlite3_soft_heap_limit64`, unchanged: what
https://sqlite.org/c3ref/soft_heap_limit64.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.
The limit is the library's: it holds for every database of every program.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_hard_heap_limit64`

## sqlite3_sourceid

Run-Time Library Version Numbers.

**SYNOPSIS**

```zig
fn sqlite3_sourceid(base: *SQLiteBase) [*c]const u8
```

**SINCE**

1.1. LVO -216.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/libversion.html says.

**BEHAVIOR**

SQLite's `sqlite3_sourceid`, unchanged: what
https://sqlite.org/c3ref/libversion.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_libversion`, `sqlite3_libversion_number`

## sqlite3_sql

Retrieving Statement SQL.

**SYNOPSIS**

```zig
fn sqlite3_sql(base: *SQLiteBase, pStmt: ?*sqlite.Statement) [*c]const u8
```

**SINCE**

1.1. LVO -476.

**INPUTS**

- `pStmt`: as SQLite's `sqlite3_sql` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/sql.html says.

**BEHAVIOR**

SQLite's `sqlite3_sql`, unchanged: what https://sqlite.org/c3ref/sql.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_expanded_sql`

## sqlite3_status

SQLite Runtime Status.

**SYNOPSIS**

```zig
fn sqlite3_status(base: *SQLiteBase, op: c_int, pCurrent: [*c]c_int, pHighwater: [*c]c_int, resetFlag: c_int) c_int
```

**SINCE**

1.1. LVO -1088.

**INPUTS**

- `op`: as SQLite's `sqlite3_status` has it.
- `pCurrent`: as SQLite's `sqlite3_status` has it.
- `pHighwater`: as SQLite's `sqlite3_status` has it.
- `resetFlag`: as SQLite's `sqlite3_status` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/status.html says.

**BEHAVIOR**

SQLite's `sqlite3_status`, unchanged: what
https://sqlite.org/c3ref/status.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.
The counts are the library's: every database of every program.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_status64`

## sqlite3_status64

SQLite Runtime Status.

**SYNOPSIS**

```zig
fn sqlite3_status64(base: *SQLiteBase, op: c_int, pCurrent: [*c]i64, pHighwater: [*c]i64, resetFlag: c_int) c_int
```

**SINCE**

1.1. LVO -1092.

**INPUTS**

- `op`: as SQLite's `sqlite3_status64` has it.
- `pCurrent`: as SQLite's `sqlite3_status64` has it.
- `pHighwater`: as SQLite's `sqlite3_status64` has it.
- `resetFlag`: as SQLite's `sqlite3_status64` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/status.html says.

**BEHAVIOR**

SQLite's `sqlite3_status64`, unchanged: what
https://sqlite.org/c3ref/status.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.
The counts are the library's: every database of every program.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_status`

## sqlite3_step

Evaluate An SQL Statement.

**SYNOPSIS**

```zig
fn sqlite3_step(base: *SQLiteBase, statement: ?*sqlite.Statement) c_int
```

**SINCE**

1.1. LVO -588.

**INPUTS**

- `statement`: as SQLite's `sqlite3_step` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/step.html says.

**BEHAVIOR**

SQLite's `sqlite3_step`, unchanged: what
https://sqlite.org/c3ref/step.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_stmt_busy

Determine If A Prepared Statement Has Been Reset.

**SYNOPSIS**

```zig
fn sqlite3_stmt_busy(base: *SQLiteBase, statement: ?*sqlite.Statement) c_int
```

**SINCE**

1.1. LVO -496.

**INPUTS**

- `statement`: as SQLite's `sqlite3_stmt_busy` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/stmt_busy.html says.

**BEHAVIOR**

SQLite's `sqlite3_stmt_busy`, unchanged: what
https://sqlite.org/c3ref/stmt_busy.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_stmt_explain

Change The EXPLAIN Setting For A Prepared Statement.

**SYNOPSIS**

```zig
fn sqlite3_stmt_explain(base: *SQLiteBase, pStmt: ?*sqlite.Statement, eMode: c_int) c_int
```

**SINCE**

1.1. LVO -492.

**INPUTS**

- `pStmt`: as SQLite's `sqlite3_stmt_explain` has it.
- `eMode`: as SQLite's `sqlite3_stmt_explain` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/stmt_explain.html says.

**BEHAVIOR**

SQLite's `sqlite3_stmt_explain`, unchanged: what
https://sqlite.org/c3ref/stmt_explain.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_stmt_isexplain

Query The EXPLAIN Setting For A Prepared Statement.

**SYNOPSIS**

```zig
fn sqlite3_stmt_isexplain(base: *SQLiteBase, pStmt: ?*sqlite.Statement) c_int
```

**SINCE**

1.1. LVO -488.

**INPUTS**

- `pStmt`: as SQLite's `sqlite3_stmt_isexplain` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/stmt_isexplain.html says.

**BEHAVIOR**

SQLite's `sqlite3_stmt_isexplain`, unchanged: what
https://sqlite.org/c3ref/stmt_isexplain.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_stmt_readonly

Determine If An SQL Statement Writes The Database.

**SYNOPSIS**

```zig
fn sqlite3_stmt_readonly(base: *SQLiteBase, pStmt: ?*sqlite.Statement) c_int
```

**SINCE**

1.1. LVO -484.

**INPUTS**

- `pStmt`: as SQLite's `sqlite3_stmt_readonly` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/stmt_readonly.html says.

**BEHAVIOR**

SQLite's `sqlite3_stmt_readonly`, unchanged: what
https://sqlite.org/c3ref/stmt_readonly.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_stmt_status

Prepared Statement Status.

**SYNOPSIS**

```zig
fn sqlite3_stmt_status(base: *SQLiteBase, statement: ?*sqlite.Statement, op: c_int, resetFlg: c_int) c_int
```

**SINCE**

1.1. LVO -1100.

**INPUTS**

- `statement`: as SQLite's `sqlite3_stmt_status` has it.
- `op`: as SQLite's `sqlite3_stmt_status` has it.
- `resetFlg`: as SQLite's `sqlite3_stmt_status` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/stmt_status.html says.

**BEHAVIOR**

SQLite's `sqlite3_stmt_status`, unchanged: what
https://sqlite.org/c3ref/stmt_status.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_str_append

Add Content To A Dynamic String.

**SYNOPSIS**

```zig
fn sqlite3_str_append(base: *SQLiteBase, str: ?*sqlite.Str, zIn: [*c]const u8, N: c_int) void
```

**SINCE**

1.1. LVO -1060.

**INPUTS**

- `str`: as SQLite's `sqlite3_str_append` has it.
- `zIn`: as SQLite's `sqlite3_str_append` has it.
- `N`: as SQLite's `sqlite3_str_append` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_str_append`, unchanged: what
https://sqlite.org/c3ref/str_appendf.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_str_appendall`, `sqlite3_str_appendchar`, `sqlite3_str_reset`

## sqlite3_str_appendall

Add Content To A Dynamic String.

**SYNOPSIS**

```zig
fn sqlite3_str_appendall(base: *SQLiteBase, str: ?*sqlite.Str, zIn: [*c]const u8) void
```

**SINCE**

1.1. LVO -1064.

**INPUTS**

- `str`: as SQLite's `sqlite3_str_appendall` has it.
- `zIn`: as SQLite's `sqlite3_str_appendall` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_str_appendall`, unchanged: what
https://sqlite.org/c3ref/str_appendf.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_str_append`, `sqlite3_str_appendchar`, `sqlite3_str_reset`

## sqlite3_str_appendchar

Add Content To A Dynamic String.

**SYNOPSIS**

```zig
fn sqlite3_str_appendchar(base: *SQLiteBase, str: ?*sqlite.Str, N: c_int, C: u8) void
```

**SINCE**

1.1. LVO -1068.

**INPUTS**

- `str`: as SQLite's `sqlite3_str_appendchar` has it.
- `N`: as SQLite's `sqlite3_str_appendchar` has it.
- `C`: as SQLite's `sqlite3_str_appendchar` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_str_appendchar`, unchanged: what
https://sqlite.org/c3ref/str_appendf.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_str_append`, `sqlite3_str_appendall`, `sqlite3_str_reset`

## sqlite3_str_errcode

Status Of A Dynamic String.

**SYNOPSIS**

```zig
fn sqlite3_str_errcode(base: *SQLiteBase, str: ?*sqlite.Str) c_int
```

**SINCE**

1.1. LVO -1076.

**INPUTS**

- `str`: as SQLite's `sqlite3_str_errcode` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/str_errcode.html says.

**BEHAVIOR**

SQLite's `sqlite3_str_errcode`, unchanged: what
https://sqlite.org/c3ref/str_errcode.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_str_length`, `sqlite3_str_value`

## sqlite3_str_finish

Finalize A Dynamic String.

**SYNOPSIS**

```zig
fn sqlite3_str_finish(base: *SQLiteBase, str: ?*sqlite.Str) [*c]u8
```

**SINCE**

1.1. LVO -1056.

**INPUTS**

- `str`: as SQLite's `sqlite3_str_finish` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/str_finish.html says.

**BEHAVIOR**

SQLite's `sqlite3_str_finish`, unchanged: what
https://sqlite.org/c3ref/str_finish.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_str_length

Status Of A Dynamic String.

**SYNOPSIS**

```zig
fn sqlite3_str_length(base: *SQLiteBase, str: ?*sqlite.Str) c_int
```

**SINCE**

1.1. LVO -1080.

**INPUTS**

- `str`: as SQLite's `sqlite3_str_length` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/str_errcode.html says.

**BEHAVIOR**

SQLite's `sqlite3_str_length`, unchanged: what
https://sqlite.org/c3ref/str_errcode.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_str_errcode`, `sqlite3_str_value`

## sqlite3_str_new

Create A New Dynamic String Object.

**SYNOPSIS**

```zig
fn sqlite3_str_new(base: *SQLiteBase, db: ?*sqlite.Database) ?*sqlite.Str
```

**SINCE**

1.1. LVO -1052.

**INPUTS**

- `db`: as SQLite's `sqlite3_str_new` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/str_new.html says.

**BEHAVIOR**

SQLite's `sqlite3_str_new`, unchanged: what
https://sqlite.org/c3ref/str_new.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_str_reset

Add Content To A Dynamic String.

**SYNOPSIS**

```zig
fn sqlite3_str_reset(base: *SQLiteBase, str: ?*sqlite.Str) void
```

**SINCE**

1.1. LVO -1072.

**INPUTS**

- `str`: as SQLite's `sqlite3_str_reset` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_str_reset`, unchanged: what
https://sqlite.org/c3ref/str_appendf.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_str_append`, `sqlite3_str_appendall`, `sqlite3_str_appendchar`

## sqlite3_str_value

Status Of A Dynamic String.

**SYNOPSIS**

```zig
fn sqlite3_str_value(base: *SQLiteBase, str: ?*sqlite.Str) [*c]u8
```

**SINCE**

1.1. LVO -1084.

**INPUTS**

- `str`: as SQLite's `sqlite3_str_value` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/str_errcode.html says.

**BEHAVIOR**

SQLite's `sqlite3_str_value`, unchanged: what
https://sqlite.org/c3ref/str_errcode.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_str_errcode`, `sqlite3_str_length`

## sqlite3_strglob

String Globbing.

**SYNOPSIS**

```zig
fn sqlite3_strglob(base: *SQLiteBase, zGlob: [*c]const u8, zStr: [*c]const u8) c_int
```

**SINCE**

1.1. LVO -1132.

**INPUTS**

- `zGlob`: as SQLite's `sqlite3_strglob` has it.
- `zStr`: as SQLite's `sqlite3_strglob` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/strglob.html says.

**BEHAVIOR**

SQLite's `sqlite3_strglob`, unchanged: what
https://sqlite.org/c3ref/strglob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_stricmp

String Comparison.

**SYNOPSIS**

```zig
fn sqlite3_stricmp(base: *SQLiteBase, text: [*c]const u8, text2: [*c]const u8) c_int
```

**SINCE**

1.1. LVO -1124.

**INPUTS**

- `text`: as SQLite's `sqlite3_stricmp` has it.
- `text2`: as SQLite's `sqlite3_stricmp` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/stricmp.html says.

**BEHAVIOR**

SQLite's `sqlite3_stricmp`, unchanged: what
https://sqlite.org/c3ref/stricmp.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_strnicmp`

## sqlite3_strlike

String LIKE Matching.

**SYNOPSIS**

```zig
fn sqlite3_strlike(base: *SQLiteBase, zGlob: [*c]const u8, zStr: [*c]const u8, cEsc: c_uint) c_int
```

**SINCE**

1.1. LVO -1136.

**INPUTS**

- `zGlob`: as SQLite's `sqlite3_strlike` has it.
- `zStr`: as SQLite's `sqlite3_strlike` has it.
- `cEsc`: as SQLite's `sqlite3_strlike` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/strlike.html says.

**BEHAVIOR**

SQLite's `sqlite3_strlike`, unchanged: what
https://sqlite.org/c3ref/strlike.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_strnicmp

String Comparison.

**SYNOPSIS**

```zig
fn sqlite3_strnicmp(base: *SQLiteBase, text: [*c]const u8, text2: [*c]const u8, n: c_int) c_int
```

**SINCE**

1.1. LVO -1128.

**INPUTS**

- `text`: as SQLite's `sqlite3_strnicmp` has it.
- `text2`: as SQLite's `sqlite3_strnicmp` has it.
- `n`: as SQLite's `sqlite3_strnicmp` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/stricmp.html says.

**BEHAVIOR**

SQLite's `sqlite3_strnicmp`, unchanged: what
https://sqlite.org/c3ref/stricmp.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_stricmp`

## sqlite3_system_errno

Low-level system error code.

**SYNOPSIS**

```zig
fn sqlite3_system_errno(base: *SQLiteBase, db: ?*sqlite.Database) c_int
```

**SINCE**

1.1. LVO -1192.

**INPUTS**

- `db`: as SQLite's `sqlite3_system_errno` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/system_errno.html says.

**BEHAVIOR**

SQLite's `sqlite3_system_errno`, unchanged: what
https://sqlite.org/c3ref/system_errno.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_table_column_metadata

Extract Metadata About A Column Of A Table.

**SYNOPSIS**

```zig
fn sqlite3_table_column_metadata(base: *SQLiteBase, db: ?*sqlite.Database, zDbName: [*c]const u8, zTableName: [*c]const u8, zColumnName: [*c]const u8, pzDataType: [*c][*c]const u8, pzCollSeq: [*c][*c]const u8, pNotNull: [*c]c_int, pPrimaryKey: [*c]c_int, pAutoinc: [*c]c_int) c_int
```

**SINCE**

1.1. LVO -964.

**INPUTS**

- `db`: as SQLite's `sqlite3_table_column_metadata` has it.
- `zDbName`: as SQLite's `sqlite3_table_column_metadata` has it.
- `zTableName`: as SQLite's `sqlite3_table_column_metadata` has it.
- `zColumnName`: as SQLite's `sqlite3_table_column_metadata` has it.
- `pzDataType`: as SQLite's `sqlite3_table_column_metadata` has it.
- `pzCollSeq`: as SQLite's `sqlite3_table_column_metadata` has it.
- `pNotNull`: as SQLite's `sqlite3_table_column_metadata` has it.
- `pPrimaryKey`: as SQLite's `sqlite3_table_column_metadata` has it.
- `pAutoinc`: as SQLite's `sqlite3_table_column_metadata` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/table_column_metadata.html says.

**BEHAVIOR**

SQLite's `sqlite3_table_column_metadata`, unchanged: what
https://sqlite.org/c3ref/table_column_metadata.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_thread_cleanup

Deprecated Functions.

**SYNOPSIS**

```zig
fn sqlite3_thread_cleanup(base: *SQLiteBase) void
```

**SINCE**

1.1. LVO -676.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_thread_cleanup`, unchanged: what
https://sqlite.org/c3ref/aggregate_count.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_aggregate_count`, `sqlite3_expired`,
`sqlite3_transfer_bindings`, `sqlite3_global_recover`,
`sqlite3_memory_alarm`

## sqlite3_threadsafe

Test To See If The Library Is Threadsafe.

**SYNOPSIS**

```zig
fn sqlite3_threadsafe(base: *SQLiteBase) c_int
```

**SINCE**

1.1. LVO -232.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/threadsafe.html says.

**BEHAVIOR**

SQLite's `sqlite3_threadsafe`, unchanged: what
https://sqlite.org/c3ref/threadsafe.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.
1: serialized. Any task may use any database.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_total_changes

Total Number Of Rows Modified.

**SYNOPSIS**

```zig
fn sqlite3_total_changes(base: *SQLiteBase, db: ?*sqlite.Database) c_int
```

**SINCE**

1.1. LVO -276.

**INPUTS**

- `db`: as SQLite's `sqlite3_total_changes` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/total_changes.html says.

**BEHAVIOR**

SQLite's `sqlite3_total_changes`, unchanged: what
https://sqlite.org/c3ref/total_changes.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_total_changes64`

## sqlite3_total_changes64

Total Number Of Rows Modified.

**SYNOPSIS**

```zig
fn sqlite3_total_changes64(base: *SQLiteBase, db: ?*sqlite.Database) i64
```

**SINCE**

1.1. LVO -280.

**INPUTS**

- `db`: as SQLite's `sqlite3_total_changes64` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/total_changes.html says.

**BEHAVIOR**

SQLite's `sqlite3_total_changes64`, unchanged: what
https://sqlite.org/c3ref/total_changes.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_total_changes`

## sqlite3_trace

Deprecated Tracing And Profiling Functions.

**SYNOPSIS**

```zig
fn sqlite3_trace(base: *SQLiteBase, db: ?*sqlite.Database, xTrace: ?*const fn (?*anyopaque, [*c]const u8) callconv(.c) void, data: ?*anyopaque) ?*anyopaque
```

**SINCE**

1.1. LVO -356.

**INPUTS**

- `db`: as SQLite's `sqlite3_trace` has it.
- `xTrace`: as SQLite's `sqlite3_trace` has it.
- `data`: as SQLite's `sqlite3_trace` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/trace.html says.

**BEHAVIOR**

SQLite's `sqlite3_trace`, unchanged: what
https://sqlite.org/c3ref/trace.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

`sqlite3_profile`

## sqlite3_trace_v2

SQL Trace Hook.

**SYNOPSIS**

```zig
fn sqlite3_trace_v2(base: *SQLiteBase, db: ?*sqlite.Database, uMask: c_uint, xCallback: ?*const fn (c_uint, ?*anyopaque, ?*anyopaque, ?*anyopaque) callconv(.c) c_int, pCtx: ?*anyopaque) c_int
```

**SINCE**

1.1. LVO -364.

**INPUTS**

- `db`: as SQLite's `sqlite3_trace_v2` has it.
- `uMask`: as SQLite's `sqlite3_trace_v2` has it.
- `xCallback`: as SQLite's `sqlite3_trace_v2` has it.
- `pCtx`: as SQLite's `sqlite3_trace_v2` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/trace_v2.html says.

**BEHAVIOR**

SQLite's `sqlite3_trace_v2`, unchanged: what
https://sqlite.org/c3ref/trace_v2.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_transfer_bindings

Deprecated Functions.

**SYNOPSIS**

```zig
fn sqlite3_transfer_bindings(base: *SQLiteBase, statement: ?*sqlite.Statement, statement2: ?*sqlite.Statement) c_int
```

**SINCE**

1.1. LVO -668.

**INPUTS**

- `statement`: as SQLite's `sqlite3_transfer_bindings` has it.
- `statement2`: as SQLite's `sqlite3_transfer_bindings` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/aggregate_count.html says.

**BEHAVIOR**

SQLite's `sqlite3_transfer_bindings`, unchanged: what
https://sqlite.org/c3ref/aggregate_count.html
says of it holds here. It runs on the stack of the statement's database,
the database held for the caller meanwhile: a callback it calls runs
there too, and may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the statement's database,
  and where SQLite does - for the file's handler, a lock another
  database holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_aggregate_count`, `sqlite3_expired`, `sqlite3_global_recover`,
`sqlite3_thread_cleanup`, `sqlite3_memory_alarm`

## sqlite3_txn_state

Determine the transaction state of a database.

**SYNOPSIS**

```zig
fn sqlite3_txn_state(base: *SQLiteBase, db: ?*sqlite.Database, zSchema: [*c]const u8) c_int
```

**SINCE**

1.1. LVO -916.

**INPUTS**

- `db`: as SQLite's `sqlite3_txn_state` has it.
- `zSchema`: as SQLite's `sqlite3_txn_state` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/txn_state.html says.

**BEHAVIOR**

SQLite's `sqlite3_txn_state`, unchanged: what
https://sqlite.org/c3ref/txn_state.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_update_hook

Data Change Notification Callbacks.

**SYNOPSIS**

```zig
fn sqlite3_update_hook(base: *SQLiteBase, db: ?*sqlite.Database, callback: ?*const fn (?*anyopaque, c_int, [*c]const u8, [*c]const u8, i64) callconv(.c) void, data: ?*anyopaque) ?*anyopaque
```

**SINCE**

1.1. LVO -936.

**INPUTS**

- `db`: as SQLite's `sqlite3_update_hook` has it.
- `callback`: as SQLite's `sqlite3_update_hook` has it.
- `data`: as SQLite's `sqlite3_update_hook` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/update_hook.html says.

**BEHAVIOR**

SQLite's `sqlite3_update_hook`, unchanged: what
https://sqlite.org/c3ref/update_hook.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_uri_boolean

Obtain Values For URI Parameters.

**SYNOPSIS**

```zig
fn sqlite3_uri_boolean(base: *SQLiteBase, z: [*c]const u8, zParam: [*c]const u8, bDefault: c_int) c_int
```

**SINCE**

1.1. LVO -388.

**INPUTS**

- `z`: as SQLite's `sqlite3_uri_boolean` has it.
- `zParam`: as SQLite's `sqlite3_uri_boolean` has it.
- `bDefault`: as SQLite's `sqlite3_uri_boolean` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/uri_parameter.html says.

**BEHAVIOR**

SQLite's `sqlite3_uri_boolean`, unchanged: what
https://sqlite.org/c3ref/uri_parameter.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_uri_parameter`, `sqlite3_uri_int64`, `sqlite3_uri_key`

## sqlite3_uri_int64

Obtain Values For URI Parameters.

**SYNOPSIS**

```zig
fn sqlite3_uri_int64(base: *SQLiteBase, filename: [*c]const u8, text: [*c]const u8, number: i64) i64
```

**SINCE**

1.1. LVO -392.

**INPUTS**

- `filename`: as SQLite's `sqlite3_uri_int64` has it.
- `text`: as SQLite's `sqlite3_uri_int64` has it.
- `number`: as SQLite's `sqlite3_uri_int64` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/uri_parameter.html says.

**BEHAVIOR**

SQLite's `sqlite3_uri_int64`, unchanged: what
https://sqlite.org/c3ref/uri_parameter.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_uri_parameter`, `sqlite3_uri_boolean`, `sqlite3_uri_key`

## sqlite3_uri_key

Obtain Values For URI Parameters.

**SYNOPSIS**

```zig
fn sqlite3_uri_key(base: *SQLiteBase, z: [*c]const u8, N: c_int) [*c]const u8
```

**SINCE**

1.1. LVO -396.

**INPUTS**

- `z`: as SQLite's `sqlite3_uri_key` has it.
- `N`: as SQLite's `sqlite3_uri_key` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/uri_parameter.html says.

**BEHAVIOR**

SQLite's `sqlite3_uri_key`, unchanged: what
https://sqlite.org/c3ref/uri_parameter.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_uri_parameter`, `sqlite3_uri_boolean`, `sqlite3_uri_int64`

## sqlite3_uri_parameter

Obtain Values For URI Parameters.

**SYNOPSIS**

```zig
fn sqlite3_uri_parameter(base: *SQLiteBase, z: [*c]const u8, zParam: [*c]const u8) [*c]const u8
```

**SINCE**

1.1. LVO -384.

**INPUTS**

- `z`: as SQLite's `sqlite3_uri_parameter` has it.
- `zParam`: as SQLite's `sqlite3_uri_parameter` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/uri_parameter.html says.

**BEHAVIOR**

SQLite's `sqlite3_uri_parameter`, unchanged: what
https://sqlite.org/c3ref/uri_parameter.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_uri_boolean`, `sqlite3_uri_int64`, `sqlite3_uri_key`

## sqlite3_user_data

User Data For Functions.

**SYNOPSIS**

```zig
fn sqlite3_user_data(base: *SQLiteBase, context: ?*sqlite.Context) ?*anyopaque
```

**SINCE**

1.1. LVO -764.

**INPUTS**

- `context`: as SQLite's `sqlite3_user_data` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/user_data.html says.

**BEHAVIOR**

SQLite's `sqlite3_user_data`, unchanged: what
https://sqlite.org/c3ref/user_data.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_value_blob

Obtaining SQL Values.

**SYNOPSIS**

```zig
fn sqlite3_value_blob(base: *SQLiteBase, value: ?*sqlite.Value) ?*const anyopaque
```

**SINCE**

1.1. LVO -684.

**INPUTS**

- `value`: as SQLite's `sqlite3_value_blob` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/value_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_value_blob`, unchanged: what
https://sqlite.org/c3ref/value_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_value_double`, `sqlite3_value_int`, `sqlite3_value_int64`,
`sqlite3_value_pointer`, `sqlite3_value_text`, `sqlite3_value_text16`

## sqlite3_value_bytes

Obtaining SQL Values.

**SYNOPSIS**

```zig
fn sqlite3_value_bytes(base: *SQLiteBase, value: ?*sqlite.Value) c_int
```

**SINCE**

1.1. LVO -720.

**INPUTS**

- `value`: as SQLite's `sqlite3_value_bytes` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/value_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_value_bytes`, unchanged: what
https://sqlite.org/c3ref/value_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_value_blob`, `sqlite3_value_double`, `sqlite3_value_int`,
`sqlite3_value_int64`, `sqlite3_value_pointer`, `sqlite3_value_text`

## sqlite3_value_bytes16

Obtaining SQL Values.

**SYNOPSIS**

```zig
fn sqlite3_value_bytes16(base: *SQLiteBase, value: ?*sqlite.Value) c_int
```

**SINCE**

1.1. LVO -724.

**INPUTS**

- `value`: as SQLite's `sqlite3_value_bytes16` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/value_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_value_bytes16`, unchanged: what
https://sqlite.org/c3ref/value_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_value_blob`, `sqlite3_value_double`, `sqlite3_value_int`,
`sqlite3_value_int64`, `sqlite3_value_pointer`, `sqlite3_value_text`

## sqlite3_value_double

Obtaining SQL Values.

**SYNOPSIS**

```zig
fn sqlite3_value_double(base: *SQLiteBase, value: ?*sqlite.Value) f64
```

**SINCE**

1.1. LVO -688.

**INPUTS**

- `value`: as SQLite's `sqlite3_value_double` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/value_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_value_double`, unchanged: what
https://sqlite.org/c3ref/value_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_value_blob`, `sqlite3_value_int`, `sqlite3_value_int64`,
`sqlite3_value_pointer`, `sqlite3_value_text`, `sqlite3_value_text16`

## sqlite3_value_dup

Copy And Free SQL Values.

**SYNOPSIS**

```zig
fn sqlite3_value_dup(base: *SQLiteBase, value: ?*const sqlite.Value) ?*sqlite.Value
```

**SINCE**

1.1. LVO -752.

**INPUTS**

- `value`: as SQLite's `sqlite3_value_dup` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/value_dup.html says.

**BEHAVIOR**

SQLite's `sqlite3_value_dup`, unchanged: what
https://sqlite.org/c3ref/value_dup.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_value_free`

## sqlite3_value_encoding

Report the internal text encoding state of an sqlite3_value object.

**SYNOPSIS**

```zig
fn sqlite3_value_encoding(base: *SQLiteBase, value: ?*sqlite.Value) c_int
```

**SINCE**

1.1. LVO -744.

**INPUTS**

- `value`: as SQLite's `sqlite3_value_encoding` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/value_encoding.html says.

**BEHAVIOR**

SQLite's `sqlite3_value_encoding`, unchanged: what
https://sqlite.org/c3ref/value_encoding.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_value_free

Copy And Free SQL Values.

**SYNOPSIS**

```zig
fn sqlite3_value_free(base: *SQLiteBase, value: ?*sqlite.Value) void
```

**SINCE**

1.1. LVO -756.

**INPUTS**

- `value`: as SQLite's `sqlite3_value_free` has it.

**RESULT**

None.

**BEHAVIOR**

SQLite's `sqlite3_value_free`, unchanged: what
https://sqlite.org/c3ref/value_dup.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_value_dup`

## sqlite3_value_frombind

Obtaining SQL Values.

**SYNOPSIS**

```zig
fn sqlite3_value_frombind(base: *SQLiteBase, value: ?*sqlite.Value) c_int
```

**SINCE**

1.1. LVO -740.

**INPUTS**

- `value`: as SQLite's `sqlite3_value_frombind` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/value_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_value_frombind`, unchanged: what
https://sqlite.org/c3ref/value_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_value_blob`, `sqlite3_value_double`, `sqlite3_value_int`,
`sqlite3_value_int64`, `sqlite3_value_pointer`, `sqlite3_value_text`

## sqlite3_value_int

Obtaining SQL Values.

**SYNOPSIS**

```zig
fn sqlite3_value_int(base: *SQLiteBase, value: ?*sqlite.Value) c_int
```

**SINCE**

1.1. LVO -692.

**INPUTS**

- `value`: as SQLite's `sqlite3_value_int` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/value_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_value_int`, unchanged: what
https://sqlite.org/c3ref/value_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_value_blob`, `sqlite3_value_double`, `sqlite3_value_int64`,
`sqlite3_value_pointer`, `sqlite3_value_text`, `sqlite3_value_text16`

## sqlite3_value_int64

Obtaining SQL Values.

**SYNOPSIS**

```zig
fn sqlite3_value_int64(base: *SQLiteBase, value: ?*sqlite.Value) i64
```

**SINCE**

1.1. LVO -696.

**INPUTS**

- `value`: as SQLite's `sqlite3_value_int64` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/value_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_value_int64`, unchanged: what
https://sqlite.org/c3ref/value_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_value_blob`, `sqlite3_value_double`, `sqlite3_value_int`,
`sqlite3_value_pointer`, `sqlite3_value_text`, `sqlite3_value_text16`

## sqlite3_value_nochange

Obtaining SQL Values.

**SYNOPSIS**

```zig
fn sqlite3_value_nochange(base: *SQLiteBase, value: ?*sqlite.Value) c_int
```

**SINCE**

1.1. LVO -736.

**INPUTS**

- `value`: as SQLite's `sqlite3_value_nochange` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/value_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_value_nochange`, unchanged: what
https://sqlite.org/c3ref/value_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_value_blob`, `sqlite3_value_double`, `sqlite3_value_int`,
`sqlite3_value_int64`, `sqlite3_value_pointer`, `sqlite3_value_text`

## sqlite3_value_numeric_type

Obtaining SQL Values.

**SYNOPSIS**

```zig
fn sqlite3_value_numeric_type(base: *SQLiteBase, value: ?*sqlite.Value) c_int
```

**SINCE**

1.1. LVO -732.

**INPUTS**

- `value`: as SQLite's `sqlite3_value_numeric_type` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/value_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_value_numeric_type`, unchanged: what
https://sqlite.org/c3ref/value_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_value_blob`, `sqlite3_value_double`, `sqlite3_value_int`,
`sqlite3_value_int64`, `sqlite3_value_pointer`, `sqlite3_value_text`

## sqlite3_value_pointer

Obtaining SQL Values.

**SYNOPSIS**

```zig
fn sqlite3_value_pointer(base: *SQLiteBase, value: ?*sqlite.Value, text: [*c]const u8) ?*anyopaque
```

**SINCE**

1.1. LVO -700.

**INPUTS**

- `value`: as SQLite's `sqlite3_value_pointer` has it.
- `text`: as SQLite's `sqlite3_value_pointer` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/value_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_value_pointer`, unchanged: what
https://sqlite.org/c3ref/value_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_value_blob`, `sqlite3_value_double`, `sqlite3_value_int`,
`sqlite3_value_int64`, `sqlite3_value_text`, `sqlite3_value_text16`

## sqlite3_value_subtype

Finding The Subtype Of SQL Values.

**SYNOPSIS**

```zig
fn sqlite3_value_subtype(base: *SQLiteBase, value: ?*sqlite.Value) c_uint
```

**SINCE**

1.1. LVO -748.

**INPUTS**

- `value`: as SQLite's `sqlite3_value_subtype` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/value_subtype.html says.

**BEHAVIOR**

SQLite's `sqlite3_value_subtype`, unchanged: what
https://sqlite.org/c3ref/value_subtype.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_value_text

Obtaining SQL Values.

**SYNOPSIS**

```zig
fn sqlite3_value_text(base: *SQLiteBase, value: ?*sqlite.Value) [*c]const u8
```

**SINCE**

1.1. LVO -704.

**INPUTS**

- `value`: as SQLite's `sqlite3_value_text` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/value_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_value_text`, unchanged: what
https://sqlite.org/c3ref/value_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_value_blob`, `sqlite3_value_double`, `sqlite3_value_int`,
`sqlite3_value_int64`, `sqlite3_value_pointer`, `sqlite3_value_text16`

## sqlite3_value_text16

Obtaining SQL Values.

**SYNOPSIS**

```zig
fn sqlite3_value_text16(base: *SQLiteBase, value: ?*sqlite.Value) ?*const anyopaque
```

**SINCE**

1.1. LVO -708.

**INPUTS**

- `value`: as SQLite's `sqlite3_value_text16` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/value_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_value_text16`, unchanged: what
https://sqlite.org/c3ref/value_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_value_blob`, `sqlite3_value_double`, `sqlite3_value_int`,
`sqlite3_value_int64`, `sqlite3_value_pointer`, `sqlite3_value_text`

## sqlite3_value_text16be

Obtaining SQL Values.

**SYNOPSIS**

```zig
fn sqlite3_value_text16be(base: *SQLiteBase, value: ?*sqlite.Value) ?*const anyopaque
```

**SINCE**

1.1. LVO -716.

**INPUTS**

- `value`: as SQLite's `sqlite3_value_text16be` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/value_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_value_text16be`, unchanged: what
https://sqlite.org/c3ref/value_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_value_blob`, `sqlite3_value_double`, `sqlite3_value_int`,
`sqlite3_value_int64`, `sqlite3_value_pointer`, `sqlite3_value_text`

## sqlite3_value_text16le

Obtaining SQL Values.

**SYNOPSIS**

```zig
fn sqlite3_value_text16le(base: *SQLiteBase, value: ?*sqlite.Value) ?*const anyopaque
```

**SINCE**

1.1. LVO -712.

**INPUTS**

- `value`: as SQLite's `sqlite3_value_text16le` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/value_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_value_text16le`, unchanged: what
https://sqlite.org/c3ref/value_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_value_blob`, `sqlite3_value_double`, `sqlite3_value_int`,
`sqlite3_value_int64`, `sqlite3_value_pointer`, `sqlite3_value_text`

## sqlite3_value_type

Obtaining SQL Values.

**SYNOPSIS**

```zig
fn sqlite3_value_type(base: *SQLiteBase, value: ?*sqlite.Value) c_int
```

**SINCE**

1.1. LVO -728.

**INPUTS**

- `value`: as SQLite's `sqlite3_value_type` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/value_blob.html says.

**BEHAVIOR**

SQLite's `sqlite3_value_type`, unchanged: what
https://sqlite.org/c3ref/value_blob.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_value_blob`, `sqlite3_value_double`, `sqlite3_value_int`,
`sqlite3_value_int64`, `sqlite3_value_pointer`, `sqlite3_value_text`

## sqlite3_vtab_collation

Determine The Collation For a Virtual Table Constraint.

**SYNOPSIS**

```zig
fn sqlite3_vtab_collation(base: *SQLiteBase, arg1: ?*anyopaque, n: c_int) [*c]const u8
```

**SINCE**

1.1. LVO -1164.

**INPUTS**

- `arg1`: as SQLite's `sqlite3_vtab_collation` has it.
- `n`: as SQLite's `sqlite3_vtab_collation` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/vtab_collation.html says.

**BEHAVIOR**

SQLite's `sqlite3_vtab_collation`, unchanged: what
https://sqlite.org/c3ref/vtab_collation.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_vtab_distinct

Determine if a virtual table query is DISTINCT.

**SYNOPSIS**

```zig
fn sqlite3_vtab_distinct(base: *SQLiteBase, arg1: ?*anyopaque) c_int
```

**SINCE**

1.1. LVO -1168.

**INPUTS**

- `arg1`: as SQLite's `sqlite3_vtab_distinct` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/vtab_distinct.html says.

**BEHAVIOR**

SQLite's `sqlite3_vtab_distinct`, unchanged: what
https://sqlite.org/c3ref/vtab_distinct.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_vtab_in

Identify and handle IN constraints in xBestIndex.

**SYNOPSIS**

```zig
fn sqlite3_vtab_in(base: *SQLiteBase, arg1: ?*anyopaque, iCons: c_int, bHandle: c_int) c_int
```

**SINCE**

1.1. LVO -1172.

**INPUTS**

- `arg1`: as SQLite's `sqlite3_vtab_in` has it.
- `iCons`: as SQLite's `sqlite3_vtab_in` has it.
- `bHandle`: as SQLite's `sqlite3_vtab_in` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/vtab_in.html says.

**BEHAVIOR**

SQLite's `sqlite3_vtab_in`, unchanged: what
https://sqlite.org/c3ref/vtab_in.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_vtab_in_first

Find all elements on the right-hand side of an IN constraint.

**SYNOPSIS**

```zig
fn sqlite3_vtab_in_first(base: *SQLiteBase, pVal: ?*sqlite.Value, ppOut: [*c]?*sqlite.Value) c_int
```

**SINCE**

1.1. LVO -1176.

**INPUTS**

- `pVal`: as SQLite's `sqlite3_vtab_in_first` has it.
- `ppOut`: as SQLite's `sqlite3_vtab_in_first` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/vtab_in_first.html says.

**BEHAVIOR**

SQLite's `sqlite3_vtab_in_first`, unchanged: what
https://sqlite.org/c3ref/vtab_in_first.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_vtab_in_next`

## sqlite3_vtab_in_next

Find all elements on the right-hand side of an IN constraint.

**SYNOPSIS**

```zig
fn sqlite3_vtab_in_next(base: *SQLiteBase, pVal: ?*sqlite.Value, ppOut: [*c]?*sqlite.Value) c_int
```

**SINCE**

1.1. LVO -1180.

**INPUTS**

- `pVal`: as SQLite's `sqlite3_vtab_in_next` has it.
- `ppOut`: as SQLite's `sqlite3_vtab_in_next` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/vtab_in_first.html says.

**BEHAVIOR**

SQLite's `sqlite3_vtab_in_next`, unchanged: what
https://sqlite.org/c3ref/vtab_in_first.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_vtab_in_first`

## sqlite3_vtab_nochange

Determine If Virtual Table Column Access Is For UPDATE.

**SYNOPSIS**

```zig
fn sqlite3_vtab_nochange(base: *SQLiteBase, context: ?*sqlite.Context) c_int
```

**SINCE**

1.1. LVO -1160.

**INPUTS**

- `context`: as SQLite's `sqlite3_vtab_nochange` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/vtab_nochange.html says.

**BEHAVIOR**

SQLite's `sqlite3_vtab_nochange`, unchanged: what
https://sqlite.org/c3ref/vtab_nochange.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_vtab_on_conflict

Determine The Virtual Table Conflict Policy.

**SYNOPSIS**

```zig
fn sqlite3_vtab_on_conflict(base: *SQLiteBase, db: ?*sqlite.Database) c_int
```

**SINCE**

1.1. LVO -1156.

**INPUTS**

- `db`: as SQLite's `sqlite3_vtab_on_conflict` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/vtab_on_conflict.html says.

**BEHAVIOR**

SQLite's `sqlite3_vtab_on_conflict`, unchanged: what
https://sqlite.org/c3ref/vtab_on_conflict.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_vtab_rhs_value

Constraint values in xBestIndex().

**SYNOPSIS**

```zig
fn sqlite3_vtab_rhs_value(base: *SQLiteBase, arg1: ?*anyopaque, n: c_int, ppVal: [*c]?*sqlite.Value) c_int
```

**SINCE**

1.1. LVO -1184.

**INPUTS**

- `arg1`: as SQLite's `sqlite3_vtab_rhs_value` has it.
- `n`: as SQLite's `sqlite3_vtab_rhs_value` has it.
- `ppVal`: as SQLite's `sqlite3_vtab_rhs_value` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/vtab_rhs_value.html says.

**BEHAVIOR**

SQLite's `sqlite3_vtab_rhs_value`, unchanged: what
https://sqlite.org/c3ref/vtab_rhs_value.html
says of it holds here. It runs where the caller is, on the caller's
stack, and takes no database's semaphore.

**CONTEXT**

- Waits: only where SQLite does: for one of its mutexes, held as
  briefly as SQLite holds them.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_wal_autocheckpoint

Configure an auto-checkpoint.

**SYNOPSIS**

```zig
fn sqlite3_wal_autocheckpoint(base: *SQLiteBase, db: ?*sqlite.Database, N: c_int) c_int
```

**SINCE**

1.1. LVO -1144.

**INPUTS**

- `db`: as SQLite's `sqlite3_wal_autocheckpoint` has it.
- `N`: as SQLite's `sqlite3_wal_autocheckpoint` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/wal_autocheckpoint.html says.

**BEHAVIOR**

SQLite's `sqlite3_wal_autocheckpoint`, unchanged: what
https://sqlite.org/c3ref/wal_autocheckpoint.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_wal_checkpoint

Checkpoint a database.

**SYNOPSIS**

```zig
fn sqlite3_wal_checkpoint(base: *SQLiteBase, db: ?*sqlite.Database, zDb: [*c]const u8) c_int
```

**SINCE**

1.1. LVO -1148.

**INPUTS**

- `db`: as SQLite's `sqlite3_wal_checkpoint` has it.
- `zDb`: as SQLite's `sqlite3_wal_checkpoint` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/wal_checkpoint.html says.

**BEHAVIOR**

SQLite's `sqlite3_wal_checkpoint`, unchanged: what
https://sqlite.org/c3ref/wal_checkpoint.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_wal_checkpoint_v2

Checkpoint a database.

**SYNOPSIS**

```zig
fn sqlite3_wal_checkpoint_v2(base: *SQLiteBase, db: ?*sqlite.Database, zDb: [*c]const u8, eMode: c_int, pnLog: [*c]c_int, pnCkpt: [*c]c_int) c_int
```

**SINCE**

1.1. LVO -1152.

**INPUTS**

- `db`: as SQLite's `sqlite3_wal_checkpoint_v2` has it.
- `zDb`: as SQLite's `sqlite3_wal_checkpoint_v2` has it.
- `eMode`: as SQLite's `sqlite3_wal_checkpoint_v2` has it.
- `pnLog`: as SQLite's `sqlite3_wal_checkpoint_v2` has it.
- `pnCkpt`: as SQLite's `sqlite3_wal_checkpoint_v2` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/wal_checkpoint_v2.html says.

**BEHAVIOR**

SQLite's `sqlite3_wal_checkpoint_v2`, unchanged: what
https://sqlite.org/c3ref/wal_checkpoint_v2.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite3_wal_hook

Write-Ahead Log Commit Hook.

**SYNOPSIS**

```zig
fn sqlite3_wal_hook(base: *SQLiteBase, db: ?*sqlite.Database, callback: ?*const fn (?*anyopaque, ?*sqlite.Database, [*c]const u8, c_int) callconv(.c) c_int, data: ?*anyopaque) ?*anyopaque
```

**SINCE**

1.1. LVO -1140.

**INPUTS**

- `db`: as SQLite's `sqlite3_wal_hook` has it.
- `callback`: as SQLite's `sqlite3_wal_hook` has it.
- `data`: as SQLite's `sqlite3_wal_hook` has it.

**RESULT**

SQLite's, as https://sqlite.org/c3ref/wal_hook.html says.

**BEHAVIOR**

SQLite's `sqlite3_wal_hook`, unchanged: what
https://sqlite.org/c3ref/wal_hook.html
says of it holds here. It runs on the database's own stack, the database
held for the caller meanwhile: a callback it calls runs there too, and
may call the library again with the same database.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  where SQLite does - for the file's handler, a lock another database
  holds on the file while the busy time lasts.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**SEE ALSO**

https://sqlite.org/c3ref/funclist.html

## sqlite_config

Answers SQLITE_MISUSE: SQLite is configured by the library alone.

**SYNOPSIS**

```zig
fn sqlite_config(base: *SQLiteBase, op: c_int) c_int
```

**SINCE**

1.1. LVO -1228.

**INPUTS**

- `op`: the setting a C program asked for.

**RESULT**

`SQLITE_MISUSE`, as SQLite answers once it is started.

**BEHAVIOR**

SQLite is one for every program, configured by the library before it
started it - its memory, its mutexes, its files - and a setting of one
program's would be every program's. What `sqlite3_config` is to a C
program.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`sqlite_db_vconfig`

## sqlite_db_vconfig

Sets, or asks, a setting of a database, its values in a va_list.

**SYNOPSIS**

```zig
fn sqlite_db_vconfig(base: *SQLiteBase, db: ?*sqlite.Database, op: c_int, arguments: *anyopaque) c_int
```

**SINCE**

1.1. LVO -1220.

**INPUTS**

- `db`: the database.
- `op`: the setting, `SQLITE_DBCONFIG_...`.
- `arguments`: the address of a `va_list` of what `op` takes: a name
  for `SQLITE_DBCONFIG_MAINDBNAME`; a buffer, a size and a count for
  `SQLITE_DBCONFIG_LOOKASIDE`; for every other, a setting and where to
  put the one in force.

**RESULT**

SQLite's: `SQLITE_OK`, `SQLITE_ERROR` for an `op` it does not know.

**BEHAVIOR**

`sqlite3_db_config`, the arguments read from the list by `op`. On the
database's stack, the database held for the caller meanwhile. What
`sqlite3_db_config` is to a C program.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_limit`

## sqlite_str_vappendf

Writes text by a format and a va_list onto the end of a string.

**SYNOPSIS**

```zig
fn sqlite_str_vappendf(base: *SQLiteBase, str: ?*sqlite.Str, format: [*c]const u8, arguments: *anyopaque) void
```

**SINCE**

1.1. LVO -1212.

**INPUTS**

- `str`: the string, from `sqlite3_str_new`.
- `format`: SQLite's format.
- `arguments`: the address of a `va_list` of the arguments.

**RESULT**

None; a failure is the string's, `sqlite3_str_errcode` answers it.

**BEHAVIOR**

`sqlite3_str_vappendf`. What `sqlite3_str_appendf` and
`sqlite3_str_vappendf` are to a C program.

**CONTEXT**

- Waits: only for SQLite's memory mutex.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_str_new`, `sqlite3_str_finish`

## sqlite_vlog

Writes a line by a format and a va_list to SQLite's log.

**SYNOPSIS**

```zig
fn sqlite_vlog(base: *SQLiteBase, code: c_int, format: [*c]const u8, arguments: *anyopaque) void
```

**SINCE**

1.1. LVO -1216.

**INPUTS**

- `code`: the line's code, as `sqlite3_log` takes it.
- `format`: SQLite's format.
- `arguments`: the address of a `va_list` of the arguments.

**RESULT**

None.

**BEHAVIOR**

The line made by `sqlite3_vmprintf`, then handed to `sqlite3_log`.
SQLite's log goes nowhere here: the library sets no logger, and a
program cannot (`sqlite3_config`), so the line is made and dropped.
What `sqlite3_log` is to a C program.

**CONTEXT**

- Waits: only for SQLite's memory mutex.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite_config`

## sqlite_vmprintf

Writes text by a format and a va_list, into memory of SQLite's.

**SYNOPSIS**

```zig
fn sqlite_vmprintf(base: *SQLiteBase, format: [*c]const u8, arguments: *anyopaque) [*c]u8
```

**SINCE**

1.1. LVO -1204.

**INPUTS**

- `format`: SQLite's format, `printf`'s with `%q`, `%Q`, `%w` and the
  rest SQLite adds.
- `arguments`: the address of a `va_list` of the arguments.

**RESULT**

The text, from `sqlite3_malloc`, given back with `sqlite3_free`; null
without memory.

**BEHAVIOR**

`sqlite3_vmprintf`. What `sqlite3_mprintf` and `sqlite3_vmprintf` are
to a C program. The list is read from where it is and left used.

**CONTEXT**

- Waits: only for SQLite's memory mutex.
- Interrupts: not from an interrupt.
- Locks: none of the library's.
- Process: a Task will do.

**SEE ALSO**

`sqlite_vsnprintf`, `sqlite3_free`

## sqlite_vsnprintf

Writes text by a format and a va_list into the caller's buffer.

**SYNOPSIS**

```zig
fn sqlite_vsnprintf(base: *SQLiteBase, size: c_int, buffer: [*c]u8, format: [*c]const u8, arguments: *anyopaque) [*c]u8
```

**SINCE**

1.1. LVO -1208.

**INPUTS**

- `size`: the buffer's bytes, its NUL among them.
- `buffer`: where the text goes.
- `format`: SQLite's format.
- `arguments`: the address of a `va_list` of the arguments.

**RESULT**

`buffer`.

**BEHAVIOR**

`sqlite3_vsnprintf`: text longer than the buffer is cut, a NUL always
after it when `size` is above 0. What `sqlite3_snprintf` and
`sqlite3_vsnprintf` are to a C program.

**CONTEXT**

- Waits: no.
- Interrupts: not from an interrupt.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`sqlite_vmprintf`

## sqlite_vtab_vconfig

Sets a setting of the virtual table being made, its value in a va_list.

**SYNOPSIS**

```zig
fn sqlite_vtab_vconfig(base: *SQLiteBase, db: ?*sqlite.Database, op: c_int, arguments: *anyopaque) c_int
```

**SINCE**

1.1. LVO -1224.

**INPUTS**

- `db`: the database whose `xCreate` or `xConnect` is running.
- `op`: `SQLITE_VTAB_...`.
- `arguments`: the address of a `va_list`: a value for
  `SQLITE_VTAB_CONSTRAINT_SUPPORT`, nothing for the others.

**RESULT**

SQLite's: `SQLITE_OK`, `SQLITE_MISUSE` outside `xCreate` or `xConnect`.

**BEHAVIOR**

`sqlite3_vtab_config`. Called from a virtual table's `xCreate` or
`xConnect`, which run on the database's stack already. What
`sqlite3_vtab_config` is to a C program.

**CONTEXT**

- Waits: no; the database is held by the call that runs the module.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, which the caller holds already.
- Process: a Task will do.

**SEE ALSO**

`sqlite3_create_module_v2`, `sqlite3_declare_vtab`
