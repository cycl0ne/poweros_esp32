// SPDX-License-Identifier: MIT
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

const OpenSQLDatabase = @import("database/opensqldatabase.zig").OpenSQLDatabase;
const CloseSQLDatabase = @import("database/closesqldatabase.zig").CloseSQLDatabase;
const SQLError = @import("database/sqlerror.zig").SQLError;
const LastSQLRowID = @import("database/lastsqlrowid.zig").LastSQLRowID;
const CountSQLChanges = @import("database/countsqlchanges.zig").CountSQLChanges;
const SetSQLBusyTime = @import("database/setsqlbusytime.zig").SetSQLBusyTime;
const PrepareSQL = @import("statement/preparesql.zig").PrepareSQL;
const StepSQL = @import("statement/stepsql.zig").StepSQL;
const ResetSQL = @import("statement/resetsql.zig").ResetSQL;
const ClearSQLBindings = @import("statement/clearsqlbindings.zig").ClearSQLBindings;
const DisposeSQLStatement = @import("statement/disposesqlstatement.zig").DisposeSQLStatement;
const BindSQLInteger = @import("parameter/bindsqlinteger.zig").BindSQLInteger;
const BindSQLNumber = @import("parameter/bindsqlnumber.zig").BindSQLNumber;
const BindSQLText = @import("parameter/bindsqltext.zig").BindSQLText;
const BindSQLBlob = @import("parameter/bindsqlblob.zig").BindSQLBlob;
const BindSQLNull = @import("parameter/bindsqlnull.zig").BindSQLNull;
const FindSQLParameter = @import("parameter/findsqlparameter.zig").FindSQLParameter;
const CountSQLParameters = @import("parameter/countsqlparameters.zig").CountSQLParameters;
const CountSQLColumns = @import("column/countsqlcolumns.zig").CountSQLColumns;
const GetSQLColumnName = @import("column/getsqlcolumnname.zig").GetSQLColumnName;
const GetSQLColumnType = @import("column/getsqlcolumntype.zig").GetSQLColumnType;
const GetSQLInteger = @import("column/getsqlinteger.zig").GetSQLInteger;
const GetSQLNumber = @import("column/getsqlnumber.zig").GetSQLNumber;
const GetSQLText = @import("column/getsqltext.zig").GetSQLText;
const GetSQLBlob = @import("column/getsqlblob.zig").GetSQLBlob;
const ExecuteSQL = @import("statement/executesql.zig").ExecuteSQL;
const GetSQLiteVersion = @import("database/getsqliteversion.zig").GetSQLiteVersion;
const CreateSQLFunction = @import("function/createsqlfunction.zig").CreateSQLFunction;
const GetSQLAggregate = @import("function/getsqlaggregate.zig").GetSQLAggregate;
const GetSQLValueType = @import("value/getsqlvaluetype.zig").GetSQLValueType;
const GetSQLValueInteger = @import("value/getsqlvalueinteger.zig").GetSQLValueInteger;
const GetSQLValueNumber = @import("value/getsqlvaluenumber.zig").GetSQLValueNumber;
const GetSQLValueText = @import("value/getsqlvaluetext.zig").GetSQLValueText;
const GetSQLValueBlob = @import("value/getsqlvalueblob.zig").GetSQLValueBlob;
const SetSQLResultInteger = @import("function/setsqlresultinteger.zig").SetSQLResultInteger;
const SetSQLResultNumber = @import("function/setsqlresultnumber.zig").SetSQLResultNumber;
const SetSQLResultText = @import("function/setsqlresulttext.zig").SetSQLResultText;
const SetSQLResultBlob = @import("function/setsqlresultblob.zig").SetSQLResultBlob;
const SetSQLResultNull = @import("function/setsqlresultnull.zig").SetSQLResultNull;
const SetSQLResultError = @import("function/setsqlresulterror.zig").SetSQLResultError;
const CreateSQLCollation = @import("function/createsqlcollation.zig").CreateSQLCollation;
const BackupSQLDatabase = @import("backup/backupsqldatabase.zig").BackupSQLDatabase;
const OpenSQLBlob = @import("blob/opensqlblob.zig").OpenSQLBlob;
const ReadSQLBlob = @import("blob/readsqlblob.zig").ReadSQLBlob;
const WriteSQLBlob = @import("blob/writesqlblob.zig").WriteSQLBlob;
const GetSQLBlobSize = @import("blob/getsqlblobsize.zig").GetSQLBlobSize;
const MoveSQLBlob = @import("blob/movesqlblob.zig").MoveSQLBlob;
const CloseSQLBlob = @import("blob/closesqlblob.zig").CloseSQLBlob;
const sqlite3_libversion = @import("api/library/libversion.zig").sqlite3_libversion;
const sqlite3_sourceid = @import("api/library/sourceid.zig").sqlite3_sourceid;
const sqlite3_libversion_number = @import("api/library/libversion_number.zig").sqlite3_libversion_number;
const sqlite3_compileoption_used = @import("api/library/compileoption_used.zig").sqlite3_compileoption_used;
const sqlite3_compileoption_get = @import("api/library/compileoption_get.zig").sqlite3_compileoption_get;
const sqlite3_threadsafe = @import("api/library/threadsafe.zig").sqlite3_threadsafe;
const sqlite3_close = @import("api/connection/close.zig").sqlite3_close;
const sqlite3_close_v2 = @import("api/connection/close_v2.zig").sqlite3_close_v2;
const sqlite3_exec = @import("api/connection/exec.zig").sqlite3_exec;
const sqlite3_initialize = @import("api/library/initialize.zig").sqlite3_initialize;
const sqlite3_shutdown = @import("api/library/shutdown.zig").sqlite3_shutdown;
const sqlite3_extended_result_codes = @import("api/connection/extended_result_codes.zig").sqlite3_extended_result_codes;
const sqlite3_last_insert_rowid = @import("api/connection/last_insert_rowid.zig").sqlite3_last_insert_rowid;
const sqlite3_set_last_insert_rowid = @import("api/connection/set_last_insert_rowid.zig").sqlite3_set_last_insert_rowid;
const sqlite3_changes = @import("api/connection/changes.zig").sqlite3_changes;
const sqlite3_changes64 = @import("api/connection/changes64.zig").sqlite3_changes64;
const sqlite3_total_changes = @import("api/connection/total_changes.zig").sqlite3_total_changes;
const sqlite3_total_changes64 = @import("api/connection/total_changes64.zig").sqlite3_total_changes64;
const sqlite3_interrupt = @import("api/connection/interrupt.zig").sqlite3_interrupt;
const sqlite3_is_interrupted = @import("api/connection/is_interrupted.zig").sqlite3_is_interrupted;
const sqlite3_complete = @import("api/library/complete.zig").sqlite3_complete;
const sqlite3_complete16 = @import("api/library/complete16.zig").sqlite3_complete16;
const sqlite3_busy_handler = @import("api/connection/busy_handler.zig").sqlite3_busy_handler;
const sqlite3_busy_timeout = @import("api/connection/busy_timeout.zig").sqlite3_busy_timeout;
const sqlite3_get_table = @import("api/connection/get_table.zig").sqlite3_get_table;
const sqlite3_free_table = @import("api/connection/free_table.zig").sqlite3_free_table;
const sqlite3_malloc = @import("api/library/malloc.zig").sqlite3_malloc;
const sqlite3_malloc64 = @import("api/library/malloc64.zig").sqlite3_malloc64;
const sqlite3_realloc = @import("api/library/realloc.zig").sqlite3_realloc;
const sqlite3_realloc64 = @import("api/library/realloc64.zig").sqlite3_realloc64;
const sqlite3_free = @import("api/library/free.zig").sqlite3_free;
const sqlite3_msize = @import("api/library/msize.zig").sqlite3_msize;
const sqlite3_memory_used = @import("api/library/memory_used.zig").sqlite3_memory_used;
const sqlite3_memory_highwater = @import("api/library/memory_highwater.zig").sqlite3_memory_highwater;
const sqlite3_randomness = @import("api/library/randomness.zig").sqlite3_randomness;
const sqlite3_set_authorizer = @import("api/connection/set_authorizer.zig").sqlite3_set_authorizer;
const sqlite3_trace = @import("api/connection/trace.zig").sqlite3_trace;
const sqlite3_profile = @import("api/connection/profile.zig").sqlite3_profile;
const sqlite3_trace_v2 = @import("api/connection/trace_v2.zig").sqlite3_trace_v2;
const sqlite3_progress_handler = @import("api/connection/progress_handler.zig").sqlite3_progress_handler;
const sqlite3_open = @import("api/connection/open.zig").sqlite3_open;
const sqlite3_open16 = @import("api/connection/open16.zig").sqlite3_open16;
const sqlite3_open_v2 = @import("api/connection/open_v2.zig").sqlite3_open_v2;
const sqlite3_uri_parameter = @import("api/library/uri_parameter.zig").sqlite3_uri_parameter;
const sqlite3_uri_boolean = @import("api/library/uri_boolean.zig").sqlite3_uri_boolean;
const sqlite3_uri_int64 = @import("api/library/uri_int64.zig").sqlite3_uri_int64;
const sqlite3_uri_key = @import("api/library/uri_key.zig").sqlite3_uri_key;
const sqlite3_filename_database = @import("api/library/filename_database.zig").sqlite3_filename_database;
const sqlite3_filename_journal = @import("api/library/filename_journal.zig").sqlite3_filename_journal;
const sqlite3_filename_wal = @import("api/library/filename_wal.zig").sqlite3_filename_wal;
const sqlite3_database_file_object = @import("api/library/database_file_object.zig").sqlite3_database_file_object;
const sqlite3_create_filename = @import("api/library/create_filename.zig").sqlite3_create_filename;
const sqlite3_free_filename = @import("api/library/free_filename.zig").sqlite3_free_filename;
const sqlite3_errcode = @import("api/connection/errcode.zig").sqlite3_errcode;
const sqlite3_extended_errcode = @import("api/connection/extended_errcode.zig").sqlite3_extended_errcode;
const sqlite3_errmsg = @import("api/connection/errmsg.zig").sqlite3_errmsg;
const sqlite3_errmsg16 = @import("api/connection/errmsg16.zig").sqlite3_errmsg16;
const sqlite3_errstr = @import("api/connection/errstr.zig").sqlite3_errstr;
const sqlite3_error_offset = @import("api/connection/error_offset.zig").sqlite3_error_offset;
const sqlite3_limit = @import("api/connection/limit.zig").sqlite3_limit;
const sqlite3_prepare = @import("api/connection/prepare.zig").sqlite3_prepare;
const sqlite3_prepare_v2 = @import("api/connection/prepare_v2.zig").sqlite3_prepare_v2;
const sqlite3_prepare_v3 = @import("api/connection/prepare_v3.zig").sqlite3_prepare_v3;
const sqlite3_prepare16 = @import("api/connection/prepare16.zig").sqlite3_prepare16;
const sqlite3_prepare16_v2 = @import("api/connection/prepare16_v2.zig").sqlite3_prepare16_v2;
const sqlite3_prepare16_v3 = @import("api/connection/prepare16_v3.zig").sqlite3_prepare16_v3;
const sqlite3_sql = @import("api/statement/sql.zig").sqlite3_sql;
const sqlite3_expanded_sql = @import("api/statement/expanded_sql.zig").sqlite3_expanded_sql;
const sqlite3_stmt_readonly = @import("api/statement/stmt_readonly.zig").sqlite3_stmt_readonly;
const sqlite3_stmt_isexplain = @import("api/statement/stmt_isexplain.zig").sqlite3_stmt_isexplain;
const sqlite3_stmt_explain = @import("api/statement/stmt_explain.zig").sqlite3_stmt_explain;
const sqlite3_stmt_busy = @import("api/statement/stmt_busy.zig").sqlite3_stmt_busy;
const sqlite3_bind_blob = @import("api/statement/bind_blob.zig").sqlite3_bind_blob;
const sqlite3_bind_blob64 = @import("api/statement/bind_blob64.zig").sqlite3_bind_blob64;
const sqlite3_bind_double = @import("api/statement/bind_double.zig").sqlite3_bind_double;
const sqlite3_bind_int = @import("api/statement/bind_int.zig").sqlite3_bind_int;
const sqlite3_bind_int64 = @import("api/statement/bind_int64.zig").sqlite3_bind_int64;
const sqlite3_bind_null = @import("api/statement/bind_null.zig").sqlite3_bind_null;
const sqlite3_bind_text = @import("api/statement/bind_text.zig").sqlite3_bind_text;
const sqlite3_bind_text16 = @import("api/statement/bind_text16.zig").sqlite3_bind_text16;
const sqlite3_bind_text64 = @import("api/statement/bind_text64.zig").sqlite3_bind_text64;
const sqlite3_bind_value = @import("api/statement/bind_value.zig").sqlite3_bind_value;
const sqlite3_bind_pointer = @import("api/statement/bind_pointer.zig").sqlite3_bind_pointer;
const sqlite3_bind_zeroblob = @import("api/statement/bind_zeroblob.zig").sqlite3_bind_zeroblob;
const sqlite3_bind_zeroblob64 = @import("api/statement/bind_zeroblob64.zig").sqlite3_bind_zeroblob64;
const sqlite3_bind_parameter_count = @import("api/statement/bind_parameter_count.zig").sqlite3_bind_parameter_count;
const sqlite3_bind_parameter_name = @import("api/statement/bind_parameter_name.zig").sqlite3_bind_parameter_name;
const sqlite3_bind_parameter_index = @import("api/statement/bind_parameter_index.zig").sqlite3_bind_parameter_index;
const sqlite3_clear_bindings = @import("api/statement/clear_bindings.zig").sqlite3_clear_bindings;
const sqlite3_column_count = @import("api/statement/column_count.zig").sqlite3_column_count;
const sqlite3_column_name = @import("api/statement/column_name.zig").sqlite3_column_name;
const sqlite3_column_name16 = @import("api/statement/column_name16.zig").sqlite3_column_name16;
const sqlite3_column_decltype = @import("api/statement/column_decltype.zig").sqlite3_column_decltype;
const sqlite3_column_decltype16 = @import("api/statement/column_decltype16.zig").sqlite3_column_decltype16;
const sqlite3_step = @import("api/statement/step.zig").sqlite3_step;
const sqlite3_data_count = @import("api/statement/data_count.zig").sqlite3_data_count;
const sqlite3_column_blob = @import("api/statement/column_blob.zig").sqlite3_column_blob;
const sqlite3_column_double = @import("api/statement/column_double.zig").sqlite3_column_double;
const sqlite3_column_int = @import("api/statement/column_int.zig").sqlite3_column_int;
const sqlite3_column_int64 = @import("api/statement/column_int64.zig").sqlite3_column_int64;
const sqlite3_column_text = @import("api/statement/column_text.zig").sqlite3_column_text;
const sqlite3_column_text16 = @import("api/statement/column_text16.zig").sqlite3_column_text16;
const sqlite3_column_value = @import("api/statement/column_value.zig").sqlite3_column_value;
const sqlite3_column_bytes = @import("api/statement/column_bytes.zig").sqlite3_column_bytes;
const sqlite3_column_bytes16 = @import("api/statement/column_bytes16.zig").sqlite3_column_bytes16;
const sqlite3_column_type = @import("api/statement/column_type.zig").sqlite3_column_type;
const sqlite3_finalize = @import("api/statement/finalize.zig").sqlite3_finalize;
const sqlite3_reset = @import("api/statement/reset.zig").sqlite3_reset;
const sqlite3_create_function = @import("api/connection/create_function.zig").sqlite3_create_function;
const sqlite3_create_function16 = @import("api/connection/create_function16.zig").sqlite3_create_function16;
const sqlite3_create_function_v2 = @import("api/connection/create_function_v2.zig").sqlite3_create_function_v2;
const sqlite3_create_window_function = @import("api/connection/create_window_function.zig").sqlite3_create_window_function;
const sqlite3_aggregate_count = @import("api/function/aggregate_count.zig").sqlite3_aggregate_count;
const sqlite3_expired = @import("api/statement/expired.zig").sqlite3_expired;
const sqlite3_transfer_bindings = @import("api/statement/transfer_bindings.zig").sqlite3_transfer_bindings;
const sqlite3_global_recover = @import("api/library/global_recover.zig").sqlite3_global_recover;
const sqlite3_thread_cleanup = @import("api/library/thread_cleanup.zig").sqlite3_thread_cleanup;
const sqlite3_memory_alarm = @import("api/library/memory_alarm.zig").sqlite3_memory_alarm;
const sqlite3_value_blob = @import("api/value/value_blob.zig").sqlite3_value_blob;
const sqlite3_value_double = @import("api/value/value_double.zig").sqlite3_value_double;
const sqlite3_value_int = @import("api/value/value_int.zig").sqlite3_value_int;
const sqlite3_value_int64 = @import("api/value/value_int64.zig").sqlite3_value_int64;
const sqlite3_value_pointer = @import("api/value/value_pointer.zig").sqlite3_value_pointer;
const sqlite3_value_text = @import("api/value/value_text.zig").sqlite3_value_text;
const sqlite3_value_text16 = @import("api/value/value_text16.zig").sqlite3_value_text16;
const sqlite3_value_text16le = @import("api/value/value_text16le.zig").sqlite3_value_text16le;
const sqlite3_value_text16be = @import("api/value/value_text16be.zig").sqlite3_value_text16be;
const sqlite3_value_bytes = @import("api/value/value_bytes.zig").sqlite3_value_bytes;
const sqlite3_value_bytes16 = @import("api/value/value_bytes16.zig").sqlite3_value_bytes16;
const sqlite3_value_type = @import("api/value/value_type.zig").sqlite3_value_type;
const sqlite3_value_numeric_type = @import("api/value/value_numeric_type.zig").sqlite3_value_numeric_type;
const sqlite3_value_nochange = @import("api/value/value_nochange.zig").sqlite3_value_nochange;
const sqlite3_value_frombind = @import("api/value/value_frombind.zig").sqlite3_value_frombind;
const sqlite3_value_encoding = @import("api/value/value_encoding.zig").sqlite3_value_encoding;
const sqlite3_value_subtype = @import("api/value/value_subtype.zig").sqlite3_value_subtype;
const sqlite3_value_dup = @import("api/value/value_dup.zig").sqlite3_value_dup;
const sqlite3_value_free = @import("api/value/value_free.zig").sqlite3_value_free;
const sqlite3_aggregate_context = @import("api/function/aggregate_context.zig").sqlite3_aggregate_context;
const sqlite3_user_data = @import("api/function/user_data.zig").sqlite3_user_data;
const sqlite3_context_db_handle = @import("api/function/context_db_handle.zig").sqlite3_context_db_handle;
const sqlite3_get_auxdata = @import("api/function/get_auxdata.zig").sqlite3_get_auxdata;
const sqlite3_set_auxdata = @import("api/function/set_auxdata.zig").sqlite3_set_auxdata;
const sqlite3_get_clientdata = @import("api/connection/get_clientdata.zig").sqlite3_get_clientdata;
const sqlite3_set_clientdata = @import("api/connection/set_clientdata.zig").sqlite3_set_clientdata;
const sqlite3_result_blob = @import("api/function/result_blob.zig").sqlite3_result_blob;
const sqlite3_result_blob64 = @import("api/function/result_blob64.zig").sqlite3_result_blob64;
const sqlite3_result_double = @import("api/function/result_double.zig").sqlite3_result_double;
const sqlite3_result_error = @import("api/function/result_error.zig").sqlite3_result_error;
const sqlite3_result_error16 = @import("api/function/result_error16.zig").sqlite3_result_error16;
const sqlite3_result_error_toobig = @import("api/function/result_error_toobig.zig").sqlite3_result_error_toobig;
const sqlite3_result_error_nomem = @import("api/function/result_error_nomem.zig").sqlite3_result_error_nomem;
const sqlite3_result_error_code = @import("api/function/result_error_code.zig").sqlite3_result_error_code;
const sqlite3_result_int = @import("api/function/result_int.zig").sqlite3_result_int;
const sqlite3_result_int64 = @import("api/function/result_int64.zig").sqlite3_result_int64;
const sqlite3_result_null = @import("api/function/result_null.zig").sqlite3_result_null;
const sqlite3_result_text = @import("api/function/result_text.zig").sqlite3_result_text;
const sqlite3_result_text64 = @import("api/function/result_text64.zig").sqlite3_result_text64;
const sqlite3_result_text16 = @import("api/function/result_text16.zig").sqlite3_result_text16;
const sqlite3_result_text16le = @import("api/function/result_text16le.zig").sqlite3_result_text16le;
const sqlite3_result_text16be = @import("api/function/result_text16be.zig").sqlite3_result_text16be;
const sqlite3_result_value = @import("api/function/result_value.zig").sqlite3_result_value;
const sqlite3_result_pointer = @import("api/function/result_pointer.zig").sqlite3_result_pointer;
const sqlite3_result_zeroblob = @import("api/function/result_zeroblob.zig").sqlite3_result_zeroblob;
const sqlite3_result_zeroblob64 = @import("api/function/result_zeroblob64.zig").sqlite3_result_zeroblob64;
const sqlite3_result_subtype = @import("api/function/result_subtype.zig").sqlite3_result_subtype;
const sqlite3_create_collation = @import("api/connection/create_collation.zig").sqlite3_create_collation;
const sqlite3_create_collation_v2 = @import("api/connection/create_collation_v2.zig").sqlite3_create_collation_v2;
const sqlite3_create_collation16 = @import("api/connection/create_collation16.zig").sqlite3_create_collation16;
const sqlite3_collation_needed = @import("api/connection/collation_needed.zig").sqlite3_collation_needed;
const sqlite3_collation_needed16 = @import("api/connection/collation_needed16.zig").sqlite3_collation_needed16;
const sqlite3_sleep = @import("api/library/sleep.zig").sqlite3_sleep;
const sqlite3_get_autocommit = @import("api/connection/get_autocommit.zig").sqlite3_get_autocommit;
const sqlite3_db_handle = @import("api/statement/db_handle.zig").sqlite3_db_handle;
const sqlite3_db_name = @import("api/connection/db_name.zig").sqlite3_db_name;
const sqlite3_db_filename = @import("api/connection/db_filename.zig").sqlite3_db_filename;
const sqlite3_db_readonly = @import("api/connection/db_readonly.zig").sqlite3_db_readonly;
const sqlite3_txn_state = @import("api/connection/txn_state.zig").sqlite3_txn_state;
const sqlite3_next_stmt = @import("api/connection/next_stmt.zig").sqlite3_next_stmt;
const sqlite3_commit_hook = @import("api/connection/commit_hook.zig").sqlite3_commit_hook;
const sqlite3_rollback_hook = @import("api/connection/rollback_hook.zig").sqlite3_rollback_hook;
const sqlite3_autovacuum_pages = @import("api/connection/autovacuum_pages.zig").sqlite3_autovacuum_pages;
const sqlite3_update_hook = @import("api/connection/update_hook.zig").sqlite3_update_hook;
const sqlite3_enable_shared_cache = @import("api/library/enable_shared_cache.zig").sqlite3_enable_shared_cache;
const sqlite3_release_memory = @import("api/library/release_memory.zig").sqlite3_release_memory;
const sqlite3_db_release_memory = @import("api/connection/db_release_memory.zig").sqlite3_db_release_memory;
const sqlite3_soft_heap_limit64 = @import("api/library/soft_heap_limit64.zig").sqlite3_soft_heap_limit64;
const sqlite3_hard_heap_limit64 = @import("api/library/hard_heap_limit64.zig").sqlite3_hard_heap_limit64;
const sqlite3_soft_heap_limit = @import("api/library/soft_heap_limit.zig").sqlite3_soft_heap_limit;
const sqlite3_table_column_metadata = @import("api/connection/table_column_metadata.zig").sqlite3_table_column_metadata;
const sqlite3_create_module = @import("api/vtab/create_module.zig").sqlite3_create_module;
const sqlite3_create_module_v2 = @import("api/vtab/create_module_v2.zig").sqlite3_create_module_v2;
const sqlite3_drop_modules = @import("api/vtab/drop_modules.zig").sqlite3_drop_modules;
const sqlite3_declare_vtab = @import("api/vtab/declare_vtab.zig").sqlite3_declare_vtab;
const sqlite3_overload_function = @import("api/vtab/overload_function.zig").sqlite3_overload_function;
const sqlite3_blob_open = @import("api/connection/blob_open.zig").sqlite3_blob_open;
const sqlite3_blob_reopen = @import("api/blob/blob_reopen.zig").sqlite3_blob_reopen;
const sqlite3_blob_close = @import("api/blob/blob_close.zig").sqlite3_blob_close;
const sqlite3_blob_bytes = @import("api/blob/blob_bytes.zig").sqlite3_blob_bytes;
const sqlite3_blob_read = @import("api/blob/blob_read.zig").sqlite3_blob_read;
const sqlite3_blob_write = @import("api/blob/blob_write.zig").sqlite3_blob_write;
const sqlite3_mutex_alloc = @import("api/mutex/mutex_alloc.zig").sqlite3_mutex_alloc;
const sqlite3_mutex_free = @import("api/mutex/mutex_free.zig").sqlite3_mutex_free;
const sqlite3_mutex_enter = @import("api/mutex/mutex_enter.zig").sqlite3_mutex_enter;
const sqlite3_mutex_try = @import("api/mutex/mutex_try.zig").sqlite3_mutex_try;
const sqlite3_mutex_leave = @import("api/mutex/mutex_leave.zig").sqlite3_mutex_leave;
const sqlite3_db_mutex = @import("api/connection/db_mutex.zig").sqlite3_db_mutex;
const sqlite3_file_control = @import("api/connection/file_control.zig").sqlite3_file_control;
const sqlite3_keyword_count = @import("api/library/keyword_count.zig").sqlite3_keyword_count;
const sqlite3_keyword_name = @import("api/library/keyword_name.zig").sqlite3_keyword_name;
const sqlite3_keyword_check = @import("api/library/keyword_check.zig").sqlite3_keyword_check;
const sqlite3_str_new = @import("api/connection/str_new.zig").sqlite3_str_new;
const sqlite3_str_finish = @import("api/string/str_finish.zig").sqlite3_str_finish;
const sqlite3_str_append = @import("api/string/str_append.zig").sqlite3_str_append;
const sqlite3_str_appendall = @import("api/string/str_appendall.zig").sqlite3_str_appendall;
const sqlite3_str_appendchar = @import("api/string/str_appendchar.zig").sqlite3_str_appendchar;
const sqlite3_str_reset = @import("api/string/str_reset.zig").sqlite3_str_reset;
const sqlite3_str_errcode = @import("api/string/str_errcode.zig").sqlite3_str_errcode;
const sqlite3_str_length = @import("api/string/str_length.zig").sqlite3_str_length;
const sqlite3_str_value = @import("api/string/str_value.zig").sqlite3_str_value;
const sqlite3_status = @import("api/library/status.zig").sqlite3_status;
const sqlite3_status64 = @import("api/library/status64.zig").sqlite3_status64;
const sqlite3_db_status = @import("api/connection/db_status.zig").sqlite3_db_status;
const sqlite3_stmt_status = @import("api/statement/stmt_status.zig").sqlite3_stmt_status;
const sqlite3_backup_init = @import("api/connection/backup_init.zig").sqlite3_backup_init;
const sqlite3_backup_step = @import("api/backup/backup_step.zig").sqlite3_backup_step;
const sqlite3_backup_finish = @import("api/backup/backup_finish.zig").sqlite3_backup_finish;
const sqlite3_backup_remaining = @import("api/backup/backup_remaining.zig").sqlite3_backup_remaining;
const sqlite3_backup_pagecount = @import("api/backup/backup_pagecount.zig").sqlite3_backup_pagecount;
const sqlite3_stricmp = @import("api/library/stricmp.zig").sqlite3_stricmp;
const sqlite3_strnicmp = @import("api/library/strnicmp.zig").sqlite3_strnicmp;
const sqlite3_strglob = @import("api/library/strglob.zig").sqlite3_strglob;
const sqlite3_strlike = @import("api/library/strlike.zig").sqlite3_strlike;
const sqlite3_wal_hook = @import("api/connection/wal_hook.zig").sqlite3_wal_hook;
const sqlite3_wal_autocheckpoint = @import("api/connection/wal_autocheckpoint.zig").sqlite3_wal_autocheckpoint;
const sqlite3_wal_checkpoint = @import("api/connection/wal_checkpoint.zig").sqlite3_wal_checkpoint;
const sqlite3_wal_checkpoint_v2 = @import("api/connection/wal_checkpoint_v2.zig").sqlite3_wal_checkpoint_v2;
const sqlite3_vtab_on_conflict = @import("api/vtab/vtab_on_conflict.zig").sqlite3_vtab_on_conflict;
const sqlite3_vtab_nochange = @import("api/vtab/vtab_nochange.zig").sqlite3_vtab_nochange;
const sqlite3_vtab_collation = @import("api/vtab/vtab_collation.zig").sqlite3_vtab_collation;
const sqlite3_vtab_distinct = @import("api/vtab/vtab_distinct.zig").sqlite3_vtab_distinct;
const sqlite3_vtab_in = @import("api/vtab/vtab_in.zig").sqlite3_vtab_in;
const sqlite3_vtab_in_first = @import("api/vtab/vtab_in_first.zig").sqlite3_vtab_in_first;
const sqlite3_vtab_in_next = @import("api/vtab/vtab_in_next.zig").sqlite3_vtab_in_next;
const sqlite3_vtab_rhs_value = @import("api/vtab/vtab_rhs_value.zig").sqlite3_vtab_rhs_value;
const sqlite3_db_cacheflush = @import("api/connection/db_cacheflush.zig").sqlite3_db_cacheflush;
const sqlite3_system_errno = @import("api/connection/system_errno.zig").sqlite3_system_errno;
const sqlite3_serialize = @import("api/connection/serialize.zig").sqlite3_serialize;
const sqlite3_deserialize = @import("api/connection/deserialize.zig").sqlite3_deserialize;
const sqlite_vmprintf = @import("api/library/variadic.zig").sqlite_vmprintf;
const sqlite_vsnprintf = @import("api/library/variadic.zig").sqlite_vsnprintf;
const sqlite_str_vappendf = @import("api/library/variadic.zig").sqlite_str_vappendf;
const sqlite_vlog = @import("api/library/variadic.zig").sqlite_vlog;
const sqlite_db_vconfig = @import("api/library/variadic.zig").sqlite_db_vconfig;
const sqlite_vtab_vconfig = @import("api/library/variadic.zig").sqlite_vtab_vconfig;
const sqlite_config = @import("api/library/variadic.zig").sqlite_config;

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
const contract_files = [_][]const u8{
    @embedFile("database/opensqldatabase.zig"),
    @embedFile("database/closesqldatabase.zig"),
    @embedFile("database/sqlerror.zig"),
    @embedFile("database/lastsqlrowid.zig"),
    @embedFile("database/countsqlchanges.zig"),
    @embedFile("database/setsqlbusytime.zig"),
    @embedFile("statement/preparesql.zig"),
    @embedFile("statement/stepsql.zig"),
    @embedFile("statement/resetsql.zig"),
    @embedFile("statement/clearsqlbindings.zig"),
    @embedFile("statement/disposesqlstatement.zig"),
    @embedFile("parameter/bindsqlinteger.zig"),
    @embedFile("parameter/bindsqlnumber.zig"),
    @embedFile("parameter/bindsqltext.zig"),
    @embedFile("parameter/bindsqlblob.zig"),
    @embedFile("parameter/bindsqlnull.zig"),
    @embedFile("parameter/findsqlparameter.zig"),
    @embedFile("parameter/countsqlparameters.zig"),
    @embedFile("column/countsqlcolumns.zig"),
    @embedFile("column/getsqlcolumnname.zig"),
    @embedFile("column/getsqlcolumntype.zig"),
    @embedFile("column/getsqlinteger.zig"),
    @embedFile("column/getsqlnumber.zig"),
    @embedFile("column/getsqltext.zig"),
    @embedFile("column/getsqlblob.zig"),
    @embedFile("statement/executesql.zig"),
    @embedFile("database/getsqliteversion.zig"),
    @embedFile("function/createsqlfunction.zig"),
    @embedFile("function/getsqlaggregate.zig"),
    @embedFile("value/getsqlvaluetype.zig"),
    @embedFile("value/getsqlvalueinteger.zig"),
    @embedFile("value/getsqlvaluenumber.zig"),
    @embedFile("value/getsqlvaluetext.zig"),
    @embedFile("value/getsqlvalueblob.zig"),
    @embedFile("function/setsqlresultinteger.zig"),
    @embedFile("function/setsqlresultnumber.zig"),
    @embedFile("function/setsqlresulttext.zig"),
    @embedFile("function/setsqlresultblob.zig"),
    @embedFile("function/setsqlresultnull.zig"),
    @embedFile("function/setsqlresulterror.zig"),
    @embedFile("function/createsqlcollation.zig"),
    @embedFile("backup/backupsqldatabase.zig"),
    @embedFile("blob/opensqlblob.zig"),
    @embedFile("blob/readsqlblob.zig"),
    @embedFile("blob/writesqlblob.zig"),
    @embedFile("blob/getsqlblobsize.zig"),
    @embedFile("blob/movesqlblob.zig"),
    @embedFile("blob/closesqlblob.zig"),
    @embedFile("api/library/libversion.zig"),
    @embedFile("api/library/sourceid.zig"),
    @embedFile("api/library/libversion_number.zig"),
    @embedFile("api/library/compileoption_used.zig"),
    @embedFile("api/library/compileoption_get.zig"),
    @embedFile("api/library/threadsafe.zig"),
    @embedFile("api/connection/close.zig"),
    @embedFile("api/connection/close_v2.zig"),
    @embedFile("api/connection/exec.zig"),
    @embedFile("api/library/initialize.zig"),
    @embedFile("api/library/shutdown.zig"),
    @embedFile("api/connection/extended_result_codes.zig"),
    @embedFile("api/connection/last_insert_rowid.zig"),
    @embedFile("api/connection/set_last_insert_rowid.zig"),
    @embedFile("api/connection/changes.zig"),
    @embedFile("api/connection/changes64.zig"),
    @embedFile("api/connection/total_changes.zig"),
    @embedFile("api/connection/total_changes64.zig"),
    @embedFile("api/connection/interrupt.zig"),
    @embedFile("api/connection/is_interrupted.zig"),
    @embedFile("api/library/complete.zig"),
    @embedFile("api/library/complete16.zig"),
    @embedFile("api/connection/busy_handler.zig"),
    @embedFile("api/connection/busy_timeout.zig"),
    @embedFile("api/connection/get_table.zig"),
    @embedFile("api/connection/free_table.zig"),
    @embedFile("api/library/malloc.zig"),
    @embedFile("api/library/malloc64.zig"),
    @embedFile("api/library/realloc.zig"),
    @embedFile("api/library/realloc64.zig"),
    @embedFile("api/library/free.zig"),
    @embedFile("api/library/msize.zig"),
    @embedFile("api/library/memory_used.zig"),
    @embedFile("api/library/memory_highwater.zig"),
    @embedFile("api/library/randomness.zig"),
    @embedFile("api/connection/set_authorizer.zig"),
    @embedFile("api/connection/trace.zig"),
    @embedFile("api/connection/profile.zig"),
    @embedFile("api/connection/trace_v2.zig"),
    @embedFile("api/connection/progress_handler.zig"),
    @embedFile("api/connection/open.zig"),
    @embedFile("api/connection/open16.zig"),
    @embedFile("api/connection/open_v2.zig"),
    @embedFile("api/library/uri_parameter.zig"),
    @embedFile("api/library/uri_boolean.zig"),
    @embedFile("api/library/uri_int64.zig"),
    @embedFile("api/library/uri_key.zig"),
    @embedFile("api/library/filename_database.zig"),
    @embedFile("api/library/filename_journal.zig"),
    @embedFile("api/library/filename_wal.zig"),
    @embedFile("api/library/database_file_object.zig"),
    @embedFile("api/library/create_filename.zig"),
    @embedFile("api/library/free_filename.zig"),
    @embedFile("api/connection/errcode.zig"),
    @embedFile("api/connection/extended_errcode.zig"),
    @embedFile("api/connection/errmsg.zig"),
    @embedFile("api/connection/errmsg16.zig"),
    @embedFile("api/connection/errstr.zig"),
    @embedFile("api/connection/error_offset.zig"),
    @embedFile("api/connection/limit.zig"),
    @embedFile("api/connection/prepare.zig"),
    @embedFile("api/connection/prepare_v2.zig"),
    @embedFile("api/connection/prepare_v3.zig"),
    @embedFile("api/connection/prepare16.zig"),
    @embedFile("api/connection/prepare16_v2.zig"),
    @embedFile("api/connection/prepare16_v3.zig"),
    @embedFile("api/statement/sql.zig"),
    @embedFile("api/statement/expanded_sql.zig"),
    @embedFile("api/statement/stmt_readonly.zig"),
    @embedFile("api/statement/stmt_isexplain.zig"),
    @embedFile("api/statement/stmt_explain.zig"),
    @embedFile("api/statement/stmt_busy.zig"),
    @embedFile("api/statement/bind_blob.zig"),
    @embedFile("api/statement/bind_blob64.zig"),
    @embedFile("api/statement/bind_double.zig"),
    @embedFile("api/statement/bind_int.zig"),
    @embedFile("api/statement/bind_int64.zig"),
    @embedFile("api/statement/bind_null.zig"),
    @embedFile("api/statement/bind_text.zig"),
    @embedFile("api/statement/bind_text16.zig"),
    @embedFile("api/statement/bind_text64.zig"),
    @embedFile("api/statement/bind_value.zig"),
    @embedFile("api/statement/bind_pointer.zig"),
    @embedFile("api/statement/bind_zeroblob.zig"),
    @embedFile("api/statement/bind_zeroblob64.zig"),
    @embedFile("api/statement/bind_parameter_count.zig"),
    @embedFile("api/statement/bind_parameter_name.zig"),
    @embedFile("api/statement/bind_parameter_index.zig"),
    @embedFile("api/statement/clear_bindings.zig"),
    @embedFile("api/statement/column_count.zig"),
    @embedFile("api/statement/column_name.zig"),
    @embedFile("api/statement/column_name16.zig"),
    @embedFile("api/statement/column_decltype.zig"),
    @embedFile("api/statement/column_decltype16.zig"),
    @embedFile("api/statement/step.zig"),
    @embedFile("api/statement/data_count.zig"),
    @embedFile("api/statement/column_blob.zig"),
    @embedFile("api/statement/column_double.zig"),
    @embedFile("api/statement/column_int.zig"),
    @embedFile("api/statement/column_int64.zig"),
    @embedFile("api/statement/column_text.zig"),
    @embedFile("api/statement/column_text16.zig"),
    @embedFile("api/statement/column_value.zig"),
    @embedFile("api/statement/column_bytes.zig"),
    @embedFile("api/statement/column_bytes16.zig"),
    @embedFile("api/statement/column_type.zig"),
    @embedFile("api/statement/finalize.zig"),
    @embedFile("api/statement/reset.zig"),
    @embedFile("api/connection/create_function.zig"),
    @embedFile("api/connection/create_function16.zig"),
    @embedFile("api/connection/create_function_v2.zig"),
    @embedFile("api/connection/create_window_function.zig"),
    @embedFile("api/function/aggregate_count.zig"),
    @embedFile("api/statement/expired.zig"),
    @embedFile("api/statement/transfer_bindings.zig"),
    @embedFile("api/library/global_recover.zig"),
    @embedFile("api/library/thread_cleanup.zig"),
    @embedFile("api/library/memory_alarm.zig"),
    @embedFile("api/value/value_blob.zig"),
    @embedFile("api/value/value_double.zig"),
    @embedFile("api/value/value_int.zig"),
    @embedFile("api/value/value_int64.zig"),
    @embedFile("api/value/value_pointer.zig"),
    @embedFile("api/value/value_text.zig"),
    @embedFile("api/value/value_text16.zig"),
    @embedFile("api/value/value_text16le.zig"),
    @embedFile("api/value/value_text16be.zig"),
    @embedFile("api/value/value_bytes.zig"),
    @embedFile("api/value/value_bytes16.zig"),
    @embedFile("api/value/value_type.zig"),
    @embedFile("api/value/value_numeric_type.zig"),
    @embedFile("api/value/value_nochange.zig"),
    @embedFile("api/value/value_frombind.zig"),
    @embedFile("api/value/value_encoding.zig"),
    @embedFile("api/value/value_subtype.zig"),
    @embedFile("api/value/value_dup.zig"),
    @embedFile("api/value/value_free.zig"),
    @embedFile("api/function/aggregate_context.zig"),
    @embedFile("api/function/user_data.zig"),
    @embedFile("api/function/context_db_handle.zig"),
    @embedFile("api/function/get_auxdata.zig"),
    @embedFile("api/function/set_auxdata.zig"),
    @embedFile("api/connection/get_clientdata.zig"),
    @embedFile("api/connection/set_clientdata.zig"),
    @embedFile("api/function/result_blob.zig"),
    @embedFile("api/function/result_blob64.zig"),
    @embedFile("api/function/result_double.zig"),
    @embedFile("api/function/result_error.zig"),
    @embedFile("api/function/result_error16.zig"),
    @embedFile("api/function/result_error_toobig.zig"),
    @embedFile("api/function/result_error_nomem.zig"),
    @embedFile("api/function/result_error_code.zig"),
    @embedFile("api/function/result_int.zig"),
    @embedFile("api/function/result_int64.zig"),
    @embedFile("api/function/result_null.zig"),
    @embedFile("api/function/result_text.zig"),
    @embedFile("api/function/result_text64.zig"),
    @embedFile("api/function/result_text16.zig"),
    @embedFile("api/function/result_text16le.zig"),
    @embedFile("api/function/result_text16be.zig"),
    @embedFile("api/function/result_value.zig"),
    @embedFile("api/function/result_pointer.zig"),
    @embedFile("api/function/result_zeroblob.zig"),
    @embedFile("api/function/result_zeroblob64.zig"),
    @embedFile("api/function/result_subtype.zig"),
    @embedFile("api/connection/create_collation.zig"),
    @embedFile("api/connection/create_collation_v2.zig"),
    @embedFile("api/connection/create_collation16.zig"),
    @embedFile("api/connection/collation_needed.zig"),
    @embedFile("api/connection/collation_needed16.zig"),
    @embedFile("api/library/sleep.zig"),
    @embedFile("api/connection/get_autocommit.zig"),
    @embedFile("api/statement/db_handle.zig"),
    @embedFile("api/connection/db_name.zig"),
    @embedFile("api/connection/db_filename.zig"),
    @embedFile("api/connection/db_readonly.zig"),
    @embedFile("api/connection/txn_state.zig"),
    @embedFile("api/connection/next_stmt.zig"),
    @embedFile("api/connection/commit_hook.zig"),
    @embedFile("api/connection/rollback_hook.zig"),
    @embedFile("api/connection/autovacuum_pages.zig"),
    @embedFile("api/connection/update_hook.zig"),
    @embedFile("api/library/enable_shared_cache.zig"),
    @embedFile("api/library/release_memory.zig"),
    @embedFile("api/connection/db_release_memory.zig"),
    @embedFile("api/library/soft_heap_limit64.zig"),
    @embedFile("api/library/hard_heap_limit64.zig"),
    @embedFile("api/library/soft_heap_limit.zig"),
    @embedFile("api/connection/table_column_metadata.zig"),
    @embedFile("api/vtab/create_module.zig"),
    @embedFile("api/vtab/create_module_v2.zig"),
    @embedFile("api/vtab/drop_modules.zig"),
    @embedFile("api/vtab/declare_vtab.zig"),
    @embedFile("api/vtab/overload_function.zig"),
    @embedFile("api/connection/blob_open.zig"),
    @embedFile("api/blob/blob_reopen.zig"),
    @embedFile("api/blob/blob_close.zig"),
    @embedFile("api/blob/blob_bytes.zig"),
    @embedFile("api/blob/blob_read.zig"),
    @embedFile("api/blob/blob_write.zig"),
    @embedFile("api/mutex/mutex_alloc.zig"),
    @embedFile("api/mutex/mutex_free.zig"),
    @embedFile("api/mutex/mutex_enter.zig"),
    @embedFile("api/mutex/mutex_try.zig"),
    @embedFile("api/mutex/mutex_leave.zig"),
    @embedFile("api/connection/db_mutex.zig"),
    @embedFile("api/connection/file_control.zig"),
    @embedFile("api/library/keyword_count.zig"),
    @embedFile("api/library/keyword_name.zig"),
    @embedFile("api/library/keyword_check.zig"),
    @embedFile("api/connection/str_new.zig"),
    @embedFile("api/string/str_finish.zig"),
    @embedFile("api/string/str_append.zig"),
    @embedFile("api/string/str_appendall.zig"),
    @embedFile("api/string/str_appendchar.zig"),
    @embedFile("api/string/str_reset.zig"),
    @embedFile("api/string/str_errcode.zig"),
    @embedFile("api/string/str_length.zig"),
    @embedFile("api/string/str_value.zig"),
    @embedFile("api/library/status.zig"),
    @embedFile("api/library/status64.zig"),
    @embedFile("api/connection/db_status.zig"),
    @embedFile("api/statement/stmt_status.zig"),
    @embedFile("api/connection/backup_init.zig"),
    @embedFile("api/backup/backup_step.zig"),
    @embedFile("api/backup/backup_finish.zig"),
    @embedFile("api/backup/backup_remaining.zig"),
    @embedFile("api/backup/backup_pagecount.zig"),
    @embedFile("api/library/stricmp.zig"),
    @embedFile("api/library/strnicmp.zig"),
    @embedFile("api/library/strglob.zig"),
    @embedFile("api/library/strlike.zig"),
    @embedFile("api/connection/wal_hook.zig"),
    @embedFile("api/connection/wal_autocheckpoint.zig"),
    @embedFile("api/connection/wal_checkpoint.zig"),
    @embedFile("api/connection/wal_checkpoint_v2.zig"),
    @embedFile("api/vtab/vtab_on_conflict.zig"),
    @embedFile("api/vtab/vtab_nochange.zig"),
    @embedFile("api/vtab/vtab_collation.zig"),
    @embedFile("api/vtab/vtab_distinct.zig"),
    @embedFile("api/vtab/vtab_in.zig"),
    @embedFile("api/vtab/vtab_in_first.zig"),
    @embedFile("api/vtab/vtab_in_next.zig"),
    @embedFile("api/vtab/vtab_rhs_value.zig"),
    @embedFile("api/connection/db_cacheflush.zig"),
    @embedFile("api/connection/system_errno.zig"),
    @embedFile("api/connection/serialize.zig"),
    @embedFile("api/connection/deserialize.zig"),
    @embedFile("api/library/variadic.zig"),
};

fn lvoOpenSQLDatabase(base: *SQLiteBase, name: [*:0]const u8, flags: u32, code: ?*i32) callconv(.c) ?*sqlite.Database {
    return OpenSQLDatabase(base, name, flags, code);
}
fn lvoCloseSQLDatabase(base: *SQLiteBase, database: ?*sqlite.Database) callconv(.c) void {
    return CloseSQLDatabase(base, database);
}
fn lvoSQLError(base: *SQLiteBase, database: ?*sqlite.Database, message: ?*?[*:0]const u8) callconv(.c) i32 {
    return SQLError(base, database, message);
}
fn lvoLastSQLRowID(base: *SQLiteBase, database: ?*sqlite.Database) callconv(.c) i64 {
    return LastSQLRowID(base, database);
}
fn lvoCountSQLChanges(base: *SQLiteBase, database: ?*sqlite.Database) callconv(.c) i64 {
    return CountSQLChanges(base, database);
}
fn lvoSetSQLBusyTime(base: *SQLiteBase, database: ?*sqlite.Database, milliseconds: u32) callconv(.c) i32 {
    return SetSQLBusyTime(base, database, milliseconds);
}
fn lvoPrepareSQL(base: *SQLiteBase, database: ?*sqlite.Database, text: [*]const u8, length: i32, statement: *?*sqlite.Statement, rest: ?*?[*]const u8) callconv(.c) i32 {
    return PrepareSQL(base, database, text, length, statement, rest);
}
fn lvoStepSQL(base: *SQLiteBase, statement: ?*sqlite.Statement) callconv(.c) i32 {
    return StepSQL(base, statement);
}
fn lvoResetSQL(base: *SQLiteBase, statement: ?*sqlite.Statement) callconv(.c) i32 {
    return ResetSQL(base, statement);
}
fn lvoClearSQLBindings(base: *SQLiteBase, statement: ?*sqlite.Statement) callconv(.c) i32 {
    return ClearSQLBindings(base, statement);
}
fn lvoDisposeSQLStatement(base: *SQLiteBase, statement: ?*sqlite.Statement) callconv(.c) void {
    return DisposeSQLStatement(base, statement);
}
fn lvoBindSQLInteger(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32, value: i64) callconv(.c) i32 {
    return BindSQLInteger(base, statement, index, value);
}
fn lvoBindSQLNumber(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32, value: f64) callconv(.c) i32 {
    return BindSQLNumber(base, statement, index, value);
}
fn lvoBindSQLText(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32, text: [*]const u8, length: i32) callconv(.c) i32 {
    return BindSQLText(base, statement, index, text, length);
}
fn lvoBindSQLBlob(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32, data: ?*const anyopaque, length: i32) callconv(.c) i32 {
    return BindSQLBlob(base, statement, index, data, length);
}
fn lvoBindSQLNull(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32) callconv(.c) i32 {
    return BindSQLNull(base, statement, index);
}
fn lvoFindSQLParameter(base: *SQLiteBase, statement: ?*sqlite.Statement, name: [*:0]const u8) callconv(.c) i32 {
    return FindSQLParameter(base, statement, name);
}
fn lvoCountSQLParameters(base: *SQLiteBase, statement: ?*sqlite.Statement) callconv(.c) i32 {
    return CountSQLParameters(base, statement);
}
fn lvoCountSQLColumns(base: *SQLiteBase, statement: ?*sqlite.Statement) callconv(.c) i32 {
    return CountSQLColumns(base, statement);
}
fn lvoGetSQLColumnName(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32) callconv(.c) ?[*:0]const u8 {
    return GetSQLColumnName(base, statement, column);
}
fn lvoGetSQLColumnType(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32) callconv(.c) i32 {
    return GetSQLColumnType(base, statement, column);
}
fn lvoGetSQLInteger(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32) callconv(.c) i64 {
    return GetSQLInteger(base, statement, column);
}
fn lvoGetSQLNumber(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32) callconv(.c) f64 {
    return GetSQLNumber(base, statement, column);
}
fn lvoGetSQLText(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32, length: ?*i32) callconv(.c) ?[*:0]const u8 {
    return GetSQLText(base, statement, column, length);
}
fn lvoGetSQLBlob(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32, length: ?*i32) callconv(.c) ?*const anyopaque {
    return GetSQLBlob(base, statement, column, length);
}
fn lvoExecuteSQL(base: *SQLiteBase, database: ?*sqlite.Database, text: [*:0]const u8, hook: ?*utility.Hook) callconv(.c) i32 {
    return ExecuteSQL(base, database, text, hook);
}
fn lvoGetSQLiteVersion(base: *SQLiteBase) callconv(.c) [*:0]const u8 {
    return GetSQLiteVersion(base);
}
fn lvoCreateSQLFunction(base: *SQLiteBase, database: ?*sqlite.Database, name: [*:0]const u8, arguments: i32, flags: u32, hook: ?*utility.Hook) callconv(.c) i32 {
    return CreateSQLFunction(base, database, name, arguments, flags, hook);
}
fn lvoGetSQLAggregate(base: *SQLiteBase, context: ?*sqlite.Context, bytes: i32) callconv(.c) ?*anyopaque {
    return GetSQLAggregate(base, context, bytes);
}
fn lvoGetSQLValueType(base: *SQLiteBase, value: ?*sqlite.Value) callconv(.c) i32 {
    return GetSQLValueType(base, value);
}
fn lvoGetSQLValueInteger(base: *SQLiteBase, value: ?*sqlite.Value) callconv(.c) i64 {
    return GetSQLValueInteger(base, value);
}
fn lvoGetSQLValueNumber(base: *SQLiteBase, value: ?*sqlite.Value) callconv(.c) f64 {
    return GetSQLValueNumber(base, value);
}
fn lvoGetSQLValueText(base: *SQLiteBase, value: ?*sqlite.Value, length: ?*i32) callconv(.c) ?[*:0]const u8 {
    return GetSQLValueText(base, value, length);
}
fn lvoGetSQLValueBlob(base: *SQLiteBase, value: ?*sqlite.Value, length: ?*i32) callconv(.c) ?*const anyopaque {
    return GetSQLValueBlob(base, value, length);
}
fn lvoSetSQLResultInteger(base: *SQLiteBase, context: ?*sqlite.Context, value: i64) callconv(.c) void {
    return SetSQLResultInteger(base, context, value);
}
fn lvoSetSQLResultNumber(base: *SQLiteBase, context: ?*sqlite.Context, value: f64) callconv(.c) void {
    return SetSQLResultNumber(base, context, value);
}
fn lvoSetSQLResultText(base: *SQLiteBase, context: ?*sqlite.Context, text: [*]const u8, length: i32) callconv(.c) void {
    return SetSQLResultText(base, context, text, length);
}
fn lvoSetSQLResultBlob(base: *SQLiteBase, context: ?*sqlite.Context, data: ?*const anyopaque, length: i32) callconv(.c) void {
    return SetSQLResultBlob(base, context, data, length);
}
fn lvoSetSQLResultNull(base: *SQLiteBase, context: ?*sqlite.Context) callconv(.c) void {
    return SetSQLResultNull(base, context);
}
fn lvoSetSQLResultError(base: *SQLiteBase, context: ?*sqlite.Context, message: [*:0]const u8, code: i32) callconv(.c) void {
    return SetSQLResultError(base, context, message, code);
}
fn lvoCreateSQLCollation(base: *SQLiteBase, database: ?*sqlite.Database, name: [*:0]const u8, hook: ?*utility.Hook) callconv(.c) i32 {
    return CreateSQLCollation(base, database, name, hook);
}
fn lvoBackupSQLDatabase(base: *SQLiteBase, database: ?*sqlite.Database, name: ?[*:0]const u8, source: ?*sqlite.Database, source_name: ?[*:0]const u8) callconv(.c) i32 {
    return BackupSQLDatabase(base, database, name, source, source_name);
}
fn lvoOpenSQLBlob(base: *SQLiteBase, database: ?*sqlite.Database, schema: ?[*:0]const u8, table: [*:0]const u8, column: [*:0]const u8, row: i64, flags: u32, blob: *?*sqlite.Blob) callconv(.c) i32 {
    return OpenSQLBlob(base, database, schema, table, column, row, flags, blob);
}
fn lvoReadSQLBlob(base: *SQLiteBase, blob: ?*sqlite.Blob, buffer: *anyopaque, length: i32, offset: i32) callconv(.c) i32 {
    return ReadSQLBlob(base, blob, buffer, length, offset);
}
fn lvoWriteSQLBlob(base: *SQLiteBase, blob: ?*sqlite.Blob, data: *const anyopaque, length: i32, offset: i32) callconv(.c) i32 {
    return WriteSQLBlob(base, blob, data, length, offset);
}
fn lvoGetSQLBlobSize(base: *SQLiteBase, blob: ?*sqlite.Blob) callconv(.c) i32 {
    return GetSQLBlobSize(base, blob);
}
fn lvoMoveSQLBlob(base: *SQLiteBase, blob: ?*sqlite.Blob, row: i64) callconv(.c) i32 {
    return MoveSQLBlob(base, blob, row);
}
fn lvoCloseSQLBlob(base: *SQLiteBase, blob: ?*sqlite.Blob) callconv(.c) i32 {
    return CloseSQLBlob(base, blob);
}
fn lvosqlite3_libversion(base: *SQLiteBase) callconv(.c) [*c]const u8 {
    return sqlite3_libversion(base);
}
fn lvosqlite3_sourceid(base: *SQLiteBase) callconv(.c) [*c]const u8 {
    return sqlite3_sourceid(base);
}
fn lvosqlite3_libversion_number(base: *SQLiteBase) callconv(.c) c_int {
    return sqlite3_libversion_number(base);
}
fn lvosqlite3_compileoption_used(base: *SQLiteBase, zOptName: [*c]const u8) callconv(.c) c_int {
    return sqlite3_compileoption_used(base, zOptName);
}
fn lvosqlite3_compileoption_get(base: *SQLiteBase, N: c_int) callconv(.c) [*c]const u8 {
    return sqlite3_compileoption_get(base, N);
}
fn lvosqlite3_threadsafe(base: *SQLiteBase) callconv(.c) c_int {
    return sqlite3_threadsafe(base);
}
fn lvosqlite3_close(base: *SQLiteBase, db: ?*sqlite.Database) callconv(.c) c_int {
    return sqlite3_close(base, db);
}
fn lvosqlite3_close_v2(base: *SQLiteBase, db: ?*sqlite.Database) callconv(.c) c_int {
    return sqlite3_close_v2(base, db);
}
fn lvosqlite3_exec(base: *SQLiteBase, db: ?*sqlite.Database, sql: [*c]const u8, callback: ?*const fn (?*anyopaque, c_int, [*c][*c]u8, [*c][*c]u8) callconv(.c) c_int, data: ?*anyopaque, errmsg: [*c][*c]u8) callconv(.c) c_int {
    return sqlite3_exec(base, db, sql, callback, data, errmsg);
}
fn lvosqlite3_initialize(base: *SQLiteBase) callconv(.c) c_int {
    return sqlite3_initialize(base);
}
fn lvosqlite3_shutdown(base: *SQLiteBase) callconv(.c) c_int {
    return sqlite3_shutdown(base);
}
fn lvosqlite3_extended_result_codes(base: *SQLiteBase, db: ?*sqlite.Database, onoff: c_int) callconv(.c) c_int {
    return sqlite3_extended_result_codes(base, db, onoff);
}
fn lvosqlite3_last_insert_rowid(base: *SQLiteBase, db: ?*sqlite.Database) callconv(.c) i64 {
    return sqlite3_last_insert_rowid(base, db);
}
fn lvosqlite3_set_last_insert_rowid(base: *SQLiteBase, db: ?*sqlite.Database, number: i64) callconv(.c) void {
    return sqlite3_set_last_insert_rowid(base, db, number);
}
fn lvosqlite3_changes(base: *SQLiteBase, db: ?*sqlite.Database) callconv(.c) c_int {
    return sqlite3_changes(base, db);
}
fn lvosqlite3_changes64(base: *SQLiteBase, db: ?*sqlite.Database) callconv(.c) i64 {
    return sqlite3_changes64(base, db);
}
fn lvosqlite3_total_changes(base: *SQLiteBase, db: ?*sqlite.Database) callconv(.c) c_int {
    return sqlite3_total_changes(base, db);
}
fn lvosqlite3_total_changes64(base: *SQLiteBase, db: ?*sqlite.Database) callconv(.c) i64 {
    return sqlite3_total_changes64(base, db);
}
fn lvosqlite3_interrupt(base: *SQLiteBase, db: ?*sqlite.Database) callconv(.c) void {
    return sqlite3_interrupt(base, db);
}
fn lvosqlite3_is_interrupted(base: *SQLiteBase, db: ?*sqlite.Database) callconv(.c) c_int {
    return sqlite3_is_interrupted(base, db);
}
fn lvosqlite3_complete(base: *SQLiteBase, sql: [*c]const u8) callconv(.c) c_int {
    return sqlite3_complete(base, sql);
}
fn lvosqlite3_complete16(base: *SQLiteBase, sql: ?*const anyopaque) callconv(.c) c_int {
    return sqlite3_complete16(base, sql);
}
fn lvosqlite3_busy_handler(base: *SQLiteBase, db: ?*sqlite.Database, callback: ?*const fn (?*anyopaque, c_int) callconv(.c) c_int, data: ?*anyopaque) callconv(.c) c_int {
    return sqlite3_busy_handler(base, db, callback, data);
}
fn lvosqlite3_busy_timeout(base: *SQLiteBase, db: ?*sqlite.Database, ms: c_int) callconv(.c) c_int {
    return sqlite3_busy_timeout(base, db, ms);
}
fn lvosqlite3_get_table(base: *SQLiteBase, db: ?*sqlite.Database, zSql: [*c]const u8, pazResult: [*c][*c][*c]u8, pnRow: [*c]c_int, pnColumn: [*c]c_int, pzErrmsg: [*c][*c]u8) callconv(.c) c_int {
    return sqlite3_get_table(base, db, zSql, pazResult, pnRow, pnColumn, pzErrmsg);
}
fn lvosqlite3_free_table(base: *SQLiteBase, result: [*c][*c]u8) callconv(.c) void {
    return sqlite3_free_table(base, result);
}
fn lvosqlite3_malloc(base: *SQLiteBase, n: c_int) callconv(.c) ?*anyopaque {
    return sqlite3_malloc(base, n);
}
fn lvosqlite3_malloc64(base: *SQLiteBase, number: u64) callconv(.c) ?*anyopaque {
    return sqlite3_malloc64(base, number);
}
fn lvosqlite3_realloc(base: *SQLiteBase, data: ?*anyopaque, n: c_int) callconv(.c) ?*anyopaque {
    return sqlite3_realloc(base, data, n);
}
fn lvosqlite3_realloc64(base: *SQLiteBase, data: ?*anyopaque, number: u64) callconv(.c) ?*anyopaque {
    return sqlite3_realloc64(base, data, number);
}
fn lvosqlite3_free(base: *SQLiteBase, data: ?*anyopaque) callconv(.c) void {
    return sqlite3_free(base, data);
}
fn lvosqlite3_msize(base: *SQLiteBase, data: ?*anyopaque) callconv(.c) u64 {
    return sqlite3_msize(base, data);
}
fn lvosqlite3_memory_used(base: *SQLiteBase) callconv(.c) i64 {
    return sqlite3_memory_used(base);
}
fn lvosqlite3_memory_highwater(base: *SQLiteBase, resetFlag: c_int) callconv(.c) i64 {
    return sqlite3_memory_highwater(base, resetFlag);
}
fn lvosqlite3_randomness(base: *SQLiteBase, N: c_int, P: ?*anyopaque) callconv(.c) void {
    return sqlite3_randomness(base, N, P);
}
fn lvosqlite3_set_authorizer(base: *SQLiteBase, db: ?*sqlite.Database, xAuth: ?*const fn (?*anyopaque, c_int, [*c]const u8, [*c]const u8, [*c]const u8, [*c]const u8) callconv(.c) c_int, pUserData: ?*anyopaque) callconv(.c) c_int {
    return sqlite3_set_authorizer(base, db, xAuth, pUserData);
}
fn lvosqlite3_trace(base: *SQLiteBase, db: ?*sqlite.Database, xTrace: ?*const fn (?*anyopaque, [*c]const u8) callconv(.c) void, data: ?*anyopaque) callconv(.c) ?*anyopaque {
    return sqlite3_trace(base, db, xTrace, data);
}
fn lvosqlite3_profile(base: *SQLiteBase, db: ?*sqlite.Database, xProfile: ?*const fn (?*anyopaque, [*c]const u8, u64) callconv(.c) void, data: ?*anyopaque) callconv(.c) ?*anyopaque {
    return sqlite3_profile(base, db, xProfile, data);
}
fn lvosqlite3_trace_v2(base: *SQLiteBase, db: ?*sqlite.Database, uMask: c_uint, xCallback: ?*const fn (c_uint, ?*anyopaque, ?*anyopaque, ?*anyopaque) callconv(.c) c_int, pCtx: ?*anyopaque) callconv(.c) c_int {
    return sqlite3_trace_v2(base, db, uMask, xCallback, pCtx);
}
fn lvosqlite3_progress_handler(base: *SQLiteBase, db: ?*sqlite.Database, n: c_int, callback: ?*const fn (?*anyopaque) callconv(.c) c_int, data: ?*anyopaque) callconv(.c) void {
    return sqlite3_progress_handler(base, db, n, callback, data);
}
fn lvosqlite3_open(base: *SQLiteBase, filename: [*c]const u8, ppDb: [*c]?*sqlite.Database) callconv(.c) c_int {
    return sqlite3_open(base, filename, ppDb);
}
fn lvosqlite3_open16(base: *SQLiteBase, filename: ?*const anyopaque, ppDb: [*c]?*sqlite.Database) callconv(.c) c_int {
    return sqlite3_open16(base, filename, ppDb);
}
fn lvosqlite3_open_v2(base: *SQLiteBase, filename: [*c]const u8, ppDb: [*c]?*sqlite.Database, flags: c_int, zVfs: [*c]const u8) callconv(.c) c_int {
    return sqlite3_open_v2(base, filename, ppDb, flags, zVfs);
}
fn lvosqlite3_uri_parameter(base: *SQLiteBase, z: [*c]const u8, zParam: [*c]const u8) callconv(.c) [*c]const u8 {
    return sqlite3_uri_parameter(base, z, zParam);
}
fn lvosqlite3_uri_boolean(base: *SQLiteBase, z: [*c]const u8, zParam: [*c]const u8, bDefault: c_int) callconv(.c) c_int {
    return sqlite3_uri_boolean(base, z, zParam, bDefault);
}
fn lvosqlite3_uri_int64(base: *SQLiteBase, filename: [*c]const u8, text: [*c]const u8, number: i64) callconv(.c) i64 {
    return sqlite3_uri_int64(base, filename, text, number);
}
fn lvosqlite3_uri_key(base: *SQLiteBase, z: [*c]const u8, N: c_int) callconv(.c) [*c]const u8 {
    return sqlite3_uri_key(base, z, N);
}
fn lvosqlite3_filename_database(base: *SQLiteBase, filename: [*c]const u8) callconv(.c) [*c]const u8 {
    return sqlite3_filename_database(base, filename);
}
fn lvosqlite3_filename_journal(base: *SQLiteBase, filename: [*c]const u8) callconv(.c) [*c]const u8 {
    return sqlite3_filename_journal(base, filename);
}
fn lvosqlite3_filename_wal(base: *SQLiteBase, filename: [*c]const u8) callconv(.c) [*c]const u8 {
    return sqlite3_filename_wal(base, filename);
}
fn lvosqlite3_database_file_object(base: *SQLiteBase, text: [*c]const u8) callconv(.c) ?*sqlite.File {
    return sqlite3_database_file_object(base, text);
}
fn lvosqlite3_create_filename(base: *SQLiteBase, zDatabase: [*c]const u8, zJournal: [*c]const u8, zWal: [*c]const u8, nParam: c_int, azParam: [*c][*c]const u8) callconv(.c) [*c]const u8 {
    return sqlite3_create_filename(base, zDatabase, zJournal, zWal, nParam, azParam);
}
fn lvosqlite3_free_filename(base: *SQLiteBase, filename: [*c]const u8) callconv(.c) void {
    return sqlite3_free_filename(base, filename);
}
fn lvosqlite3_errcode(base: *SQLiteBase, db: ?*sqlite.Database) callconv(.c) c_int {
    return sqlite3_errcode(base, db);
}
fn lvosqlite3_extended_errcode(base: *SQLiteBase, db: ?*sqlite.Database) callconv(.c) c_int {
    return sqlite3_extended_errcode(base, db);
}
fn lvosqlite3_errmsg(base: *SQLiteBase, db: ?*sqlite.Database) callconv(.c) [*c]const u8 {
    return sqlite3_errmsg(base, db);
}
fn lvosqlite3_errmsg16(base: *SQLiteBase, db: ?*sqlite.Database) callconv(.c) ?*const anyopaque {
    return sqlite3_errmsg16(base, db);
}
fn lvosqlite3_errstr(base: *SQLiteBase, n: c_int) callconv(.c) [*c]const u8 {
    return sqlite3_errstr(base, n);
}
fn lvosqlite3_error_offset(base: *SQLiteBase, db: ?*sqlite.Database) callconv(.c) c_int {
    return sqlite3_error_offset(base, db);
}
fn lvosqlite3_limit(base: *SQLiteBase, db: ?*sqlite.Database, id: c_int, newVal: c_int) callconv(.c) c_int {
    return sqlite3_limit(base, db, id, newVal);
}
fn lvosqlite3_prepare(base: *SQLiteBase, db: ?*sqlite.Database, zSql: [*c]const u8, nByte: c_int, ppStmt: [*c]?*sqlite.Statement, pzTail: [*c][*c]const u8) callconv(.c) c_int {
    return sqlite3_prepare(base, db, zSql, nByte, ppStmt, pzTail);
}
fn lvosqlite3_prepare_v2(base: *SQLiteBase, db: ?*sqlite.Database, zSql: [*c]const u8, nByte: c_int, ppStmt: [*c]?*sqlite.Statement, pzTail: [*c][*c]const u8) callconv(.c) c_int {
    return sqlite3_prepare_v2(base, db, zSql, nByte, ppStmt, pzTail);
}
fn lvosqlite3_prepare_v3(base: *SQLiteBase, db: ?*sqlite.Database, zSql: [*c]const u8, nByte: c_int, prepFlags: c_uint, ppStmt: [*c]?*sqlite.Statement, pzTail: [*c][*c]const u8) callconv(.c) c_int {
    return sqlite3_prepare_v3(base, db, zSql, nByte, prepFlags, ppStmt, pzTail);
}
fn lvosqlite3_prepare16(base: *SQLiteBase, db: ?*sqlite.Database, zSql: ?*const anyopaque, nByte: c_int, ppStmt: [*c]?*sqlite.Statement, pzTail: [*c]?*const anyopaque) callconv(.c) c_int {
    return sqlite3_prepare16(base, db, zSql, nByte, ppStmt, pzTail);
}
fn lvosqlite3_prepare16_v2(base: *SQLiteBase, db: ?*sqlite.Database, zSql: ?*const anyopaque, nByte: c_int, ppStmt: [*c]?*sqlite.Statement, pzTail: [*c]?*const anyopaque) callconv(.c) c_int {
    return sqlite3_prepare16_v2(base, db, zSql, nByte, ppStmt, pzTail);
}
fn lvosqlite3_prepare16_v3(base: *SQLiteBase, db: ?*sqlite.Database, zSql: ?*const anyopaque, nByte: c_int, prepFlags: c_uint, ppStmt: [*c]?*sqlite.Statement, pzTail: [*c]?*const anyopaque) callconv(.c) c_int {
    return sqlite3_prepare16_v3(base, db, zSql, nByte, prepFlags, ppStmt, pzTail);
}
fn lvosqlite3_sql(base: *SQLiteBase, pStmt: ?*sqlite.Statement) callconv(.c) [*c]const u8 {
    return sqlite3_sql(base, pStmt);
}
fn lvosqlite3_expanded_sql(base: *SQLiteBase, pStmt: ?*sqlite.Statement) callconv(.c) [*c]u8 {
    return sqlite3_expanded_sql(base, pStmt);
}
fn lvosqlite3_stmt_readonly(base: *SQLiteBase, pStmt: ?*sqlite.Statement) callconv(.c) c_int {
    return sqlite3_stmt_readonly(base, pStmt);
}
fn lvosqlite3_stmt_isexplain(base: *SQLiteBase, pStmt: ?*sqlite.Statement) callconv(.c) c_int {
    return sqlite3_stmt_isexplain(base, pStmt);
}
fn lvosqlite3_stmt_explain(base: *SQLiteBase, pStmt: ?*sqlite.Statement, eMode: c_int) callconv(.c) c_int {
    return sqlite3_stmt_explain(base, pStmt, eMode);
}
fn lvosqlite3_stmt_busy(base: *SQLiteBase, statement: ?*sqlite.Statement) callconv(.c) c_int {
    return sqlite3_stmt_busy(base, statement);
}
fn lvosqlite3_bind_blob(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int, data: ?*const anyopaque, n: c_int, destructor: ?*const fn (?*anyopaque) callconv(.c) void) callconv(.c) c_int {
    return sqlite3_bind_blob(base, statement, index, data, n, destructor);
}
fn lvosqlite3_bind_blob64(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int, data: ?*const anyopaque, length: u64, destructor: ?*const fn (?*anyopaque) callconv(.c) void) callconv(.c) c_int {
    return sqlite3_bind_blob64(base, statement, index, data, length, destructor);
}
fn lvosqlite3_bind_double(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int, data: f64) callconv(.c) c_int {
    return sqlite3_bind_double(base, statement, index, data);
}
fn lvosqlite3_bind_int(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int, data: c_int) callconv(.c) c_int {
    return sqlite3_bind_int(base, statement, index, data);
}
fn lvosqlite3_bind_int64(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int, data: i64) callconv(.c) c_int {
    return sqlite3_bind_int64(base, statement, index, data);
}
fn lvosqlite3_bind_null(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int) callconv(.c) c_int {
    return sqlite3_bind_null(base, statement, index);
}
fn lvosqlite3_bind_text(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int, data: [*c]const u8, length: c_int, destructor: ?*const fn (?*anyopaque) callconv(.c) void) callconv(.c) c_int {
    return sqlite3_bind_text(base, statement, index, data, length, destructor);
}
fn lvosqlite3_bind_text16(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int, data: ?*const anyopaque, length: c_int, destructor: ?*const fn (?*anyopaque) callconv(.c) void) callconv(.c) c_int {
    return sqlite3_bind_text16(base, statement, index, data, length, destructor);
}
fn lvosqlite3_bind_text64(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int, data: [*c]const u8, length: u64, destructor: ?*const fn (?*anyopaque) callconv(.c) void, encoding: u8) callconv(.c) c_int {
    return sqlite3_bind_text64(base, statement, index, data, length, destructor, encoding);
}
fn lvosqlite3_bind_value(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int, value: ?*const sqlite.Value) callconv(.c) c_int {
    return sqlite3_bind_value(base, statement, index, value);
}
fn lvosqlite3_bind_pointer(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int, data: ?*anyopaque, text: [*c]const u8, destructor: ?*const fn (?*anyopaque) callconv(.c) void) callconv(.c) c_int {
    return sqlite3_bind_pointer(base, statement, index, data, text, destructor);
}
fn lvosqlite3_bind_zeroblob(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int, n: c_int) callconv(.c) c_int {
    return sqlite3_bind_zeroblob(base, statement, index, n);
}
fn lvosqlite3_bind_zeroblob64(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int, data: u64) callconv(.c) c_int {
    return sqlite3_bind_zeroblob64(base, statement, index, data);
}
fn lvosqlite3_bind_parameter_count(base: *SQLiteBase, statement: ?*sqlite.Statement) callconv(.c) c_int {
    return sqlite3_bind_parameter_count(base, statement);
}
fn lvosqlite3_bind_parameter_name(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int) callconv(.c) [*c]const u8 {
    return sqlite3_bind_parameter_name(base, statement, index);
}
fn lvosqlite3_bind_parameter_index(base: *SQLiteBase, statement: ?*sqlite.Statement, zName: [*c]const u8) callconv(.c) c_int {
    return sqlite3_bind_parameter_index(base, statement, zName);
}
fn lvosqlite3_clear_bindings(base: *SQLiteBase, statement: ?*sqlite.Statement) callconv(.c) c_int {
    return sqlite3_clear_bindings(base, statement);
}
fn lvosqlite3_column_count(base: *SQLiteBase, pStmt: ?*sqlite.Statement) callconv(.c) c_int {
    return sqlite3_column_count(base, pStmt);
}
fn lvosqlite3_column_name(base: *SQLiteBase, statement: ?*sqlite.Statement, N: c_int) callconv(.c) [*c]const u8 {
    return sqlite3_column_name(base, statement, N);
}
fn lvosqlite3_column_name16(base: *SQLiteBase, statement: ?*sqlite.Statement, N: c_int) callconv(.c) ?*const anyopaque {
    return sqlite3_column_name16(base, statement, N);
}
fn lvosqlite3_column_decltype(base: *SQLiteBase, statement: ?*sqlite.Statement, column: c_int) callconv(.c) [*c]const u8 {
    return sqlite3_column_decltype(base, statement, column);
}
fn lvosqlite3_column_decltype16(base: *SQLiteBase, statement: ?*sqlite.Statement, column: c_int) callconv(.c) ?*const anyopaque {
    return sqlite3_column_decltype16(base, statement, column);
}
fn lvosqlite3_step(base: *SQLiteBase, statement: ?*sqlite.Statement) callconv(.c) c_int {
    return sqlite3_step(base, statement);
}
fn lvosqlite3_data_count(base: *SQLiteBase, pStmt: ?*sqlite.Statement) callconv(.c) c_int {
    return sqlite3_data_count(base, pStmt);
}
fn lvosqlite3_column_blob(base: *SQLiteBase, statement: ?*sqlite.Statement, iCol: c_int) callconv(.c) ?*const anyopaque {
    return sqlite3_column_blob(base, statement, iCol);
}
fn lvosqlite3_column_double(base: *SQLiteBase, statement: ?*sqlite.Statement, iCol: c_int) callconv(.c) f64 {
    return sqlite3_column_double(base, statement, iCol);
}
fn lvosqlite3_column_int(base: *SQLiteBase, statement: ?*sqlite.Statement, iCol: c_int) callconv(.c) c_int {
    return sqlite3_column_int(base, statement, iCol);
}
fn lvosqlite3_column_int64(base: *SQLiteBase, statement: ?*sqlite.Statement, iCol: c_int) callconv(.c) i64 {
    return sqlite3_column_int64(base, statement, iCol);
}
fn lvosqlite3_column_text(base: *SQLiteBase, statement: ?*sqlite.Statement, iCol: c_int) callconv(.c) [*c]const u8 {
    return sqlite3_column_text(base, statement, iCol);
}
fn lvosqlite3_column_text16(base: *SQLiteBase, statement: ?*sqlite.Statement, iCol: c_int) callconv(.c) ?*const anyopaque {
    return sqlite3_column_text16(base, statement, iCol);
}
fn lvosqlite3_column_value(base: *SQLiteBase, statement: ?*sqlite.Statement, iCol: c_int) callconv(.c) ?*sqlite.Value {
    return sqlite3_column_value(base, statement, iCol);
}
fn lvosqlite3_column_bytes(base: *SQLiteBase, statement: ?*sqlite.Statement, iCol: c_int) callconv(.c) c_int {
    return sqlite3_column_bytes(base, statement, iCol);
}
fn lvosqlite3_column_bytes16(base: *SQLiteBase, statement: ?*sqlite.Statement, iCol: c_int) callconv(.c) c_int {
    return sqlite3_column_bytes16(base, statement, iCol);
}
fn lvosqlite3_column_type(base: *SQLiteBase, statement: ?*sqlite.Statement, iCol: c_int) callconv(.c) c_int {
    return sqlite3_column_type(base, statement, iCol);
}
fn lvosqlite3_finalize(base: *SQLiteBase, pStmt: ?*sqlite.Statement) callconv(.c) c_int {
    return sqlite3_finalize(base, pStmt);
}
fn lvosqlite3_reset(base: *SQLiteBase, pStmt: ?*sqlite.Statement) callconv(.c) c_int {
    return sqlite3_reset(base, pStmt);
}
fn lvosqlite3_create_function(base: *SQLiteBase, db: ?*sqlite.Database, zFunctionName: [*c]const u8, nArg: c_int, eTextRep: c_int, pApp: ?*anyopaque, xFunc: ?*const fn (?*sqlite.Context, c_int, [*c]?*sqlite.Value) callconv(.c) void, xStep: ?*const fn (?*sqlite.Context, c_int, [*c]?*sqlite.Value) callconv(.c) void, xFinal: ?*const fn (?*sqlite.Context) callconv(.c) void) callconv(.c) c_int {
    return sqlite3_create_function(base, db, zFunctionName, nArg, eTextRep, pApp, xFunc, xStep, xFinal);
}
fn lvosqlite3_create_function16(base: *SQLiteBase, db: ?*sqlite.Database, zFunctionName: ?*const anyopaque, nArg: c_int, eTextRep: c_int, pApp: ?*anyopaque, xFunc: ?*const fn (?*sqlite.Context, c_int, [*c]?*sqlite.Value) callconv(.c) void, xStep: ?*const fn (?*sqlite.Context, c_int, [*c]?*sqlite.Value) callconv(.c) void, xFinal: ?*const fn (?*sqlite.Context) callconv(.c) void) callconv(.c) c_int {
    return sqlite3_create_function16(base, db, zFunctionName, nArg, eTextRep, pApp, xFunc, xStep, xFinal);
}
fn lvosqlite3_create_function_v2(base: *SQLiteBase, db: ?*sqlite.Database, zFunctionName: [*c]const u8, nArg: c_int, eTextRep: c_int, pApp: ?*anyopaque, xFunc: ?*const fn (?*sqlite.Context, c_int, [*c]?*sqlite.Value) callconv(.c) void, xStep: ?*const fn (?*sqlite.Context, c_int, [*c]?*sqlite.Value) callconv(.c) void, xFinal: ?*const fn (?*sqlite.Context) callconv(.c) void, xDestroy: ?*const fn (?*anyopaque) callconv(.c) void) callconv(.c) c_int {
    return sqlite3_create_function_v2(base, db, zFunctionName, nArg, eTextRep, pApp, xFunc, xStep, xFinal, xDestroy);
}
fn lvosqlite3_create_window_function(base: *SQLiteBase, db: ?*sqlite.Database, zFunctionName: [*c]const u8, nArg: c_int, eTextRep: c_int, pApp: ?*anyopaque, xStep: ?*const fn (?*sqlite.Context, c_int, [*c]?*sqlite.Value) callconv(.c) void, xFinal: ?*const fn (?*sqlite.Context) callconv(.c) void, xValue: ?*const fn (?*sqlite.Context) callconv(.c) void, xInverse: ?*const fn (?*sqlite.Context, c_int, [*c]?*sqlite.Value) callconv(.c) void, xDestroy: ?*const fn (?*anyopaque) callconv(.c) void) callconv(.c) c_int {
    return sqlite3_create_window_function(base, db, zFunctionName, nArg, eTextRep, pApp, xStep, xFinal, xValue, xInverse, xDestroy);
}
fn lvosqlite3_aggregate_count(base: *SQLiteBase, context: ?*sqlite.Context) callconv(.c) c_int {
    return sqlite3_aggregate_count(base, context);
}
fn lvosqlite3_expired(base: *SQLiteBase, statement: ?*sqlite.Statement) callconv(.c) c_int {
    return sqlite3_expired(base, statement);
}
fn lvosqlite3_transfer_bindings(base: *SQLiteBase, statement: ?*sqlite.Statement, statement2: ?*sqlite.Statement) callconv(.c) c_int {
    return sqlite3_transfer_bindings(base, statement, statement2);
}
fn lvosqlite3_global_recover(base: *SQLiteBase) callconv(.c) c_int {
    return sqlite3_global_recover(base);
}
fn lvosqlite3_thread_cleanup(base: *SQLiteBase) callconv(.c) void {
    return sqlite3_thread_cleanup(base);
}
fn lvosqlite3_memory_alarm(base: *SQLiteBase, callback: ?*const fn (?*anyopaque, i64, c_int) callconv(.c) void, data: ?*anyopaque, number: i64) callconv(.c) c_int {
    return sqlite3_memory_alarm(base, callback, data, number);
}
fn lvosqlite3_value_blob(base: *SQLiteBase, value: ?*sqlite.Value) callconv(.c) ?*const anyopaque {
    return sqlite3_value_blob(base, value);
}
fn lvosqlite3_value_double(base: *SQLiteBase, value: ?*sqlite.Value) callconv(.c) f64 {
    return sqlite3_value_double(base, value);
}
fn lvosqlite3_value_int(base: *SQLiteBase, value: ?*sqlite.Value) callconv(.c) c_int {
    return sqlite3_value_int(base, value);
}
fn lvosqlite3_value_int64(base: *SQLiteBase, value: ?*sqlite.Value) callconv(.c) i64 {
    return sqlite3_value_int64(base, value);
}
fn lvosqlite3_value_pointer(base: *SQLiteBase, value: ?*sqlite.Value, text: [*c]const u8) callconv(.c) ?*anyopaque {
    return sqlite3_value_pointer(base, value, text);
}
fn lvosqlite3_value_text(base: *SQLiteBase, value: ?*sqlite.Value) callconv(.c) [*c]const u8 {
    return sqlite3_value_text(base, value);
}
fn lvosqlite3_value_text16(base: *SQLiteBase, value: ?*sqlite.Value) callconv(.c) ?*const anyopaque {
    return sqlite3_value_text16(base, value);
}
fn lvosqlite3_value_text16le(base: *SQLiteBase, value: ?*sqlite.Value) callconv(.c) ?*const anyopaque {
    return sqlite3_value_text16le(base, value);
}
fn lvosqlite3_value_text16be(base: *SQLiteBase, value: ?*sqlite.Value) callconv(.c) ?*const anyopaque {
    return sqlite3_value_text16be(base, value);
}
fn lvosqlite3_value_bytes(base: *SQLiteBase, value: ?*sqlite.Value) callconv(.c) c_int {
    return sqlite3_value_bytes(base, value);
}
fn lvosqlite3_value_bytes16(base: *SQLiteBase, value: ?*sqlite.Value) callconv(.c) c_int {
    return sqlite3_value_bytes16(base, value);
}
fn lvosqlite3_value_type(base: *SQLiteBase, value: ?*sqlite.Value) callconv(.c) c_int {
    return sqlite3_value_type(base, value);
}
fn lvosqlite3_value_numeric_type(base: *SQLiteBase, value: ?*sqlite.Value) callconv(.c) c_int {
    return sqlite3_value_numeric_type(base, value);
}
fn lvosqlite3_value_nochange(base: *SQLiteBase, value: ?*sqlite.Value) callconv(.c) c_int {
    return sqlite3_value_nochange(base, value);
}
fn lvosqlite3_value_frombind(base: *SQLiteBase, value: ?*sqlite.Value) callconv(.c) c_int {
    return sqlite3_value_frombind(base, value);
}
fn lvosqlite3_value_encoding(base: *SQLiteBase, value: ?*sqlite.Value) callconv(.c) c_int {
    return sqlite3_value_encoding(base, value);
}
fn lvosqlite3_value_subtype(base: *SQLiteBase, value: ?*sqlite.Value) callconv(.c) c_uint {
    return sqlite3_value_subtype(base, value);
}
fn lvosqlite3_value_dup(base: *SQLiteBase, value: ?*const sqlite.Value) callconv(.c) ?*sqlite.Value {
    return sqlite3_value_dup(base, value);
}
fn lvosqlite3_value_free(base: *SQLiteBase, value: ?*sqlite.Value) callconv(.c) void {
    return sqlite3_value_free(base, value);
}
fn lvosqlite3_aggregate_context(base: *SQLiteBase, context: ?*sqlite.Context, nBytes: c_int) callconv(.c) ?*anyopaque {
    return sqlite3_aggregate_context(base, context, nBytes);
}
fn lvosqlite3_user_data(base: *SQLiteBase, context: ?*sqlite.Context) callconv(.c) ?*anyopaque {
    return sqlite3_user_data(base, context);
}
fn lvosqlite3_context_db_handle(base: *SQLiteBase, context: ?*sqlite.Context) callconv(.c) ?*sqlite.Database {
    return sqlite3_context_db_handle(base, context);
}
fn lvosqlite3_get_auxdata(base: *SQLiteBase, context: ?*sqlite.Context, N: c_int) callconv(.c) ?*anyopaque {
    return sqlite3_get_auxdata(base, context, N);
}
fn lvosqlite3_set_auxdata(base: *SQLiteBase, context: ?*sqlite.Context, N: c_int, data: ?*anyopaque, destructor: ?*const fn (?*anyopaque) callconv(.c) void) callconv(.c) void {
    return sqlite3_set_auxdata(base, context, N, data, destructor);
}
fn lvosqlite3_get_clientdata(base: *SQLiteBase, db: ?*sqlite.Database, text: [*c]const u8) callconv(.c) ?*anyopaque {
    return sqlite3_get_clientdata(base, db, text);
}
fn lvosqlite3_set_clientdata(base: *SQLiteBase, db: ?*sqlite.Database, text: [*c]const u8, data: ?*anyopaque, destructor: ?*const fn (?*anyopaque) callconv(.c) void) callconv(.c) c_int {
    return sqlite3_set_clientdata(base, db, text, data, destructor);
}
fn lvosqlite3_result_blob(base: *SQLiteBase, context: ?*sqlite.Context, data: ?*const anyopaque, length: c_int, destructor: ?*const fn (?*anyopaque) callconv(.c) void) callconv(.c) void {
    return sqlite3_result_blob(base, context, data, length, destructor);
}
fn lvosqlite3_result_blob64(base: *SQLiteBase, context: ?*sqlite.Context, data: ?*const anyopaque, length: u64, destructor: ?*const fn (?*anyopaque) callconv(.c) void) callconv(.c) void {
    return sqlite3_result_blob64(base, context, data, length, destructor);
}
fn lvosqlite3_result_double(base: *SQLiteBase, context: ?*sqlite.Context, number: f64) callconv(.c) void {
    return sqlite3_result_double(base, context, number);
}
fn lvosqlite3_result_error(base: *SQLiteBase, context: ?*sqlite.Context, data: [*c]const u8, length: c_int) callconv(.c) void {
    return sqlite3_result_error(base, context, data, length);
}
fn lvosqlite3_result_error16(base: *SQLiteBase, context: ?*sqlite.Context, data: ?*const anyopaque, length: c_int) callconv(.c) void {
    return sqlite3_result_error16(base, context, data, length);
}
fn lvosqlite3_result_error_toobig(base: *SQLiteBase, context: ?*sqlite.Context) callconv(.c) void {
    return sqlite3_result_error_toobig(base, context);
}
fn lvosqlite3_result_error_nomem(base: *SQLiteBase, context: ?*sqlite.Context) callconv(.c) void {
    return sqlite3_result_error_nomem(base, context);
}
fn lvosqlite3_result_error_code(base: *SQLiteBase, context: ?*sqlite.Context, number: c_int) callconv(.c) void {
    return sqlite3_result_error_code(base, context, number);
}
fn lvosqlite3_result_int(base: *SQLiteBase, context: ?*sqlite.Context, number: c_int) callconv(.c) void {
    return sqlite3_result_int(base, context, number);
}
fn lvosqlite3_result_int64(base: *SQLiteBase, context: ?*sqlite.Context, number: i64) callconv(.c) void {
    return sqlite3_result_int64(base, context, number);
}
fn lvosqlite3_result_null(base: *SQLiteBase, context: ?*sqlite.Context) callconv(.c) void {
    return sqlite3_result_null(base, context);
}
fn lvosqlite3_result_text(base: *SQLiteBase, context: ?*sqlite.Context, data: [*c]const u8, length: c_int, destructor: ?*const fn (?*anyopaque) callconv(.c) void) callconv(.c) void {
    return sqlite3_result_text(base, context, data, length, destructor);
}
fn lvosqlite3_result_text64(base: *SQLiteBase, context: ?*sqlite.Context, data: [*c]const u8, length: u64, destructor: ?*const fn (?*anyopaque) callconv(.c) void, encoding: u8) callconv(.c) void {
    return sqlite3_result_text64(base, context, data, length, destructor, encoding);
}
fn lvosqlite3_result_text16(base: *SQLiteBase, context: ?*sqlite.Context, data: ?*const anyopaque, length: c_int, destructor: ?*const fn (?*anyopaque) callconv(.c) void) callconv(.c) void {
    return sqlite3_result_text16(base, context, data, length, destructor);
}
fn lvosqlite3_result_text16le(base: *SQLiteBase, context: ?*sqlite.Context, data: ?*const anyopaque, length: c_int, destructor: ?*const fn (?*anyopaque) callconv(.c) void) callconv(.c) void {
    return sqlite3_result_text16le(base, context, data, length, destructor);
}
fn lvosqlite3_result_text16be(base: *SQLiteBase, context: ?*sqlite.Context, data: ?*const anyopaque, length: c_int, destructor: ?*const fn (?*anyopaque) callconv(.c) void) callconv(.c) void {
    return sqlite3_result_text16be(base, context, data, length, destructor);
}
fn lvosqlite3_result_value(base: *SQLiteBase, context: ?*sqlite.Context, value: ?*sqlite.Value) callconv(.c) void {
    return sqlite3_result_value(base, context, value);
}
fn lvosqlite3_result_pointer(base: *SQLiteBase, context: ?*sqlite.Context, data: ?*anyopaque, text: [*c]const u8, destructor: ?*const fn (?*anyopaque) callconv(.c) void) callconv(.c) void {
    return sqlite3_result_pointer(base, context, data, text, destructor);
}
fn lvosqlite3_result_zeroblob(base: *SQLiteBase, context: ?*sqlite.Context, n: c_int) callconv(.c) void {
    return sqlite3_result_zeroblob(base, context, n);
}
fn lvosqlite3_result_zeroblob64(base: *SQLiteBase, context: ?*sqlite.Context, n: u64) callconv(.c) c_int {
    return sqlite3_result_zeroblob64(base, context, n);
}
fn lvosqlite3_result_subtype(base: *SQLiteBase, context: ?*sqlite.Context, number: c_uint) callconv(.c) void {
    return sqlite3_result_subtype(base, context, number);
}
fn lvosqlite3_create_collation(base: *SQLiteBase, db: ?*sqlite.Database, zName: [*c]const u8, eTextRep: c_int, pArg: ?*anyopaque, xCompare: ?*const fn (?*anyopaque, c_int, ?*const anyopaque, c_int, ?*const anyopaque) callconv(.c) c_int) callconv(.c) c_int {
    return sqlite3_create_collation(base, db, zName, eTextRep, pArg, xCompare);
}
fn lvosqlite3_create_collation_v2(base: *SQLiteBase, db: ?*sqlite.Database, zName: [*c]const u8, eTextRep: c_int, pArg: ?*anyopaque, xCompare: ?*const fn (?*anyopaque, c_int, ?*const anyopaque, c_int, ?*const anyopaque) callconv(.c) c_int, xDestroy: ?*const fn (?*anyopaque) callconv(.c) void) callconv(.c) c_int {
    return sqlite3_create_collation_v2(base, db, zName, eTextRep, pArg, xCompare, xDestroy);
}
fn lvosqlite3_create_collation16(base: *SQLiteBase, db: ?*sqlite.Database, zName: ?*const anyopaque, eTextRep: c_int, pArg: ?*anyopaque, xCompare: ?*const fn (?*anyopaque, c_int, ?*const anyopaque, c_int, ?*const anyopaque) callconv(.c) c_int) callconv(.c) c_int {
    return sqlite3_create_collation16(base, db, zName, eTextRep, pArg, xCompare);
}
fn lvosqlite3_collation_needed(base: *SQLiteBase, db: ?*sqlite.Database, data: ?*anyopaque, callback: ?*const fn (?*anyopaque, ?*sqlite.Database, eTextRep: c_int, [*c]const u8) callconv(.c) void) callconv(.c) c_int {
    return sqlite3_collation_needed(base, db, data, callback);
}
fn lvosqlite3_collation_needed16(base: *SQLiteBase, db: ?*sqlite.Database, data: ?*anyopaque, callback: ?*const fn (?*anyopaque, ?*sqlite.Database, eTextRep: c_int, ?*const anyopaque) callconv(.c) void) callconv(.c) c_int {
    return sqlite3_collation_needed16(base, db, data, callback);
}
fn lvosqlite3_sleep(base: *SQLiteBase, n: c_int) callconv(.c) c_int {
    return sqlite3_sleep(base, n);
}
fn lvosqlite3_get_autocommit(base: *SQLiteBase, db: ?*sqlite.Database) callconv(.c) c_int {
    return sqlite3_get_autocommit(base, db);
}
fn lvosqlite3_db_handle(base: *SQLiteBase, statement: ?*sqlite.Statement) callconv(.c) ?*sqlite.Database {
    return sqlite3_db_handle(base, statement);
}
fn lvosqlite3_db_name(base: *SQLiteBase, db: ?*sqlite.Database, N: c_int) callconv(.c) [*c]const u8 {
    return sqlite3_db_name(base, db, N);
}
fn lvosqlite3_db_filename(base: *SQLiteBase, db: ?*sqlite.Database, zDbName: [*c]const u8) callconv(.c) [*c]const u8 {
    return sqlite3_db_filename(base, db, zDbName);
}
fn lvosqlite3_db_readonly(base: *SQLiteBase, db: ?*sqlite.Database, zDbName: [*c]const u8) callconv(.c) c_int {
    return sqlite3_db_readonly(base, db, zDbName);
}
fn lvosqlite3_txn_state(base: *SQLiteBase, db: ?*sqlite.Database, zSchema: [*c]const u8) callconv(.c) c_int {
    return sqlite3_txn_state(base, db, zSchema);
}
fn lvosqlite3_next_stmt(base: *SQLiteBase, pDb: ?*sqlite.Database, pStmt: ?*sqlite.Statement) callconv(.c) ?*sqlite.Statement {
    return sqlite3_next_stmt(base, pDb, pStmt);
}
fn lvosqlite3_commit_hook(base: *SQLiteBase, db: ?*sqlite.Database, callback: ?*const fn (?*anyopaque) callconv(.c) c_int, data: ?*anyopaque) callconv(.c) ?*anyopaque {
    return sqlite3_commit_hook(base, db, callback, data);
}
fn lvosqlite3_rollback_hook(base: *SQLiteBase, db: ?*sqlite.Database, destructor: ?*const fn (?*anyopaque) callconv(.c) void, data: ?*anyopaque) callconv(.c) ?*anyopaque {
    return sqlite3_rollback_hook(base, db, destructor, data);
}
fn lvosqlite3_autovacuum_pages(base: *SQLiteBase, db: ?*sqlite.Database, callback: ?*const fn (?*anyopaque, [*c]const u8, c_uint, c_uint, c_uint) callconv(.c) c_uint, data: ?*anyopaque, destructor: ?*const fn (?*anyopaque) callconv(.c) void) callconv(.c) c_int {
    return sqlite3_autovacuum_pages(base, db, callback, data, destructor);
}
fn lvosqlite3_update_hook(base: *SQLiteBase, db: ?*sqlite.Database, callback: ?*const fn (?*anyopaque, c_int, [*c]const u8, [*c]const u8, i64) callconv(.c) void, data: ?*anyopaque) callconv(.c) ?*anyopaque {
    return sqlite3_update_hook(base, db, callback, data);
}
fn lvosqlite3_enable_shared_cache(base: *SQLiteBase, n: c_int) callconv(.c) c_int {
    return sqlite3_enable_shared_cache(base, n);
}
fn lvosqlite3_release_memory(base: *SQLiteBase, n: c_int) callconv(.c) c_int {
    return sqlite3_release_memory(base, n);
}
fn lvosqlite3_db_release_memory(base: *SQLiteBase, db: ?*sqlite.Database) callconv(.c) c_int {
    return sqlite3_db_release_memory(base, db);
}
fn lvosqlite3_soft_heap_limit64(base: *SQLiteBase, N: i64) callconv(.c) i64 {
    return sqlite3_soft_heap_limit64(base, N);
}
fn lvosqlite3_hard_heap_limit64(base: *SQLiteBase, N: i64) callconv(.c) i64 {
    return sqlite3_hard_heap_limit64(base, N);
}
fn lvosqlite3_soft_heap_limit(base: *SQLiteBase, N: c_int) callconv(.c) void {
    return sqlite3_soft_heap_limit(base, N);
}
fn lvosqlite3_table_column_metadata(base: *SQLiteBase, db: ?*sqlite.Database, zDbName: [*c]const u8, zTableName: [*c]const u8, zColumnName: [*c]const u8, pzDataType: [*c][*c]const u8, pzCollSeq: [*c][*c]const u8, pNotNull: [*c]c_int, pPrimaryKey: [*c]c_int, pAutoinc: [*c]c_int) callconv(.c) c_int {
    return sqlite3_table_column_metadata(base, db, zDbName, zTableName, zColumnName, pzDataType, pzCollSeq, pNotNull, pPrimaryKey, pAutoinc);
}
fn lvosqlite3_create_module(base: *SQLiteBase, db: ?*sqlite.Database, zName: [*c]const u8, p: ?*const anyopaque, pClientData: ?*anyopaque) callconv(.c) c_int {
    return sqlite3_create_module(base, db, zName, p, pClientData);
}
fn lvosqlite3_create_module_v2(base: *SQLiteBase, db: ?*sqlite.Database, zName: [*c]const u8, p: ?*const anyopaque, pClientData: ?*anyopaque, xDestroy: ?*const fn (?*anyopaque) callconv(.c) void) callconv(.c) c_int {
    return sqlite3_create_module_v2(base, db, zName, p, pClientData, xDestroy);
}
fn lvosqlite3_drop_modules(base: *SQLiteBase, db: ?*sqlite.Database, azKeep: [*c][*c]const u8) callconv(.c) c_int {
    return sqlite3_drop_modules(base, db, azKeep);
}
fn lvosqlite3_declare_vtab(base: *SQLiteBase, db: ?*sqlite.Database, zSQL: [*c]const u8) callconv(.c) c_int {
    return sqlite3_declare_vtab(base, db, zSQL);
}
fn lvosqlite3_overload_function(base: *SQLiteBase, db: ?*sqlite.Database, zFuncName: [*c]const u8, nArg: c_int) callconv(.c) c_int {
    return sqlite3_overload_function(base, db, zFuncName, nArg);
}
fn lvosqlite3_blob_open(base: *SQLiteBase, db: ?*sqlite.Database, zDb: [*c]const u8, zTable: [*c]const u8, zColumn: [*c]const u8, iRow: i64, flags: c_int, ppBlob: [*c]?*sqlite.Blob) callconv(.c) c_int {
    return sqlite3_blob_open(base, db, zDb, zTable, zColumn, iRow, flags, ppBlob);
}
fn lvosqlite3_blob_reopen(base: *SQLiteBase, blob: ?*sqlite.Blob, number: i64) callconv(.c) c_int {
    return sqlite3_blob_reopen(base, blob, number);
}
fn lvosqlite3_blob_close(base: *SQLiteBase, blob: ?*sqlite.Blob) callconv(.c) c_int {
    return sqlite3_blob_close(base, blob);
}
fn lvosqlite3_blob_bytes(base: *SQLiteBase, blob: ?*sqlite.Blob) callconv(.c) c_int {
    return sqlite3_blob_bytes(base, blob);
}
fn lvosqlite3_blob_read(base: *SQLiteBase, blob: ?*sqlite.Blob, Z: ?*anyopaque, N: c_int, iOffset: c_int) callconv(.c) c_int {
    return sqlite3_blob_read(base, blob, Z, N, iOffset);
}
fn lvosqlite3_blob_write(base: *SQLiteBase, blob: ?*sqlite.Blob, z: ?*const anyopaque, n: c_int, iOffset: c_int) callconv(.c) c_int {
    return sqlite3_blob_write(base, blob, z, n, iOffset);
}
fn lvosqlite3_mutex_alloc(base: *SQLiteBase, n: c_int) callconv(.c) ?*sqlite.Mutex {
    return sqlite3_mutex_alloc(base, n);
}
fn lvosqlite3_mutex_free(base: *SQLiteBase, mutex: ?*sqlite.Mutex) callconv(.c) void {
    return sqlite3_mutex_free(base, mutex);
}
fn lvosqlite3_mutex_enter(base: *SQLiteBase, mutex: ?*sqlite.Mutex) callconv(.c) void {
    return sqlite3_mutex_enter(base, mutex);
}
fn lvosqlite3_mutex_try(base: *SQLiteBase, mutex: ?*sqlite.Mutex) callconv(.c) c_int {
    return sqlite3_mutex_try(base, mutex);
}
fn lvosqlite3_mutex_leave(base: *SQLiteBase, mutex: ?*sqlite.Mutex) callconv(.c) void {
    return sqlite3_mutex_leave(base, mutex);
}
fn lvosqlite3_db_mutex(base: *SQLiteBase, db: ?*sqlite.Database) callconv(.c) ?*sqlite.Mutex {
    return sqlite3_db_mutex(base, db);
}
fn lvosqlite3_file_control(base: *SQLiteBase, db: ?*sqlite.Database, zDbName: [*c]const u8, op: c_int, data: ?*anyopaque) callconv(.c) c_int {
    return sqlite3_file_control(base, db, zDbName, op, data);
}
fn lvosqlite3_keyword_count(base: *SQLiteBase) callconv(.c) c_int {
    return sqlite3_keyword_count(base);
}
fn lvosqlite3_keyword_name(base: *SQLiteBase, n: c_int, arg2: [*c][*c]const u8, arg3: [*c]c_int) callconv(.c) c_int {
    return sqlite3_keyword_name(base, n, arg2, arg3);
}
fn lvosqlite3_keyword_check(base: *SQLiteBase, text: [*c]const u8, n: c_int) callconv(.c) c_int {
    return sqlite3_keyword_check(base, text, n);
}
fn lvosqlite3_str_new(base: *SQLiteBase, db: ?*sqlite.Database) callconv(.c) ?*sqlite.Str {
    return sqlite3_str_new(base, db);
}
fn lvosqlite3_str_finish(base: *SQLiteBase, str: ?*sqlite.Str) callconv(.c) [*c]u8 {
    return sqlite3_str_finish(base, str);
}
fn lvosqlite3_str_append(base: *SQLiteBase, str: ?*sqlite.Str, zIn: [*c]const u8, N: c_int) callconv(.c) void {
    return sqlite3_str_append(base, str, zIn, N);
}
fn lvosqlite3_str_appendall(base: *SQLiteBase, str: ?*sqlite.Str, zIn: [*c]const u8) callconv(.c) void {
    return sqlite3_str_appendall(base, str, zIn);
}
fn lvosqlite3_str_appendchar(base: *SQLiteBase, str: ?*sqlite.Str, N: c_int, C: u8) callconv(.c) void {
    return sqlite3_str_appendchar(base, str, N, C);
}
fn lvosqlite3_str_reset(base: *SQLiteBase, str: ?*sqlite.Str) callconv(.c) void {
    return sqlite3_str_reset(base, str);
}
fn lvosqlite3_str_errcode(base: *SQLiteBase, str: ?*sqlite.Str) callconv(.c) c_int {
    return sqlite3_str_errcode(base, str);
}
fn lvosqlite3_str_length(base: *SQLiteBase, str: ?*sqlite.Str) callconv(.c) c_int {
    return sqlite3_str_length(base, str);
}
fn lvosqlite3_str_value(base: *SQLiteBase, str: ?*sqlite.Str) callconv(.c) [*c]u8 {
    return sqlite3_str_value(base, str);
}
fn lvosqlite3_status(base: *SQLiteBase, op: c_int, pCurrent: [*c]c_int, pHighwater: [*c]c_int, resetFlag: c_int) callconv(.c) c_int {
    return sqlite3_status(base, op, pCurrent, pHighwater, resetFlag);
}
fn lvosqlite3_status64(base: *SQLiteBase, op: c_int, pCurrent: [*c]i64, pHighwater: [*c]i64, resetFlag: c_int) callconv(.c) c_int {
    return sqlite3_status64(base, op, pCurrent, pHighwater, resetFlag);
}
fn lvosqlite3_db_status(base: *SQLiteBase, db: ?*sqlite.Database, op: c_int, pCur: [*c]c_int, pHiwtr: [*c]c_int, resetFlg: c_int) callconv(.c) c_int {
    return sqlite3_db_status(base, db, op, pCur, pHiwtr, resetFlg);
}
fn lvosqlite3_stmt_status(base: *SQLiteBase, statement: ?*sqlite.Statement, op: c_int, resetFlg: c_int) callconv(.c) c_int {
    return sqlite3_stmt_status(base, statement, op, resetFlg);
}
fn lvosqlite3_backup_init(base: *SQLiteBase, pDest: ?*sqlite.Database, zDestName: [*c]const u8, pSource: ?*sqlite.Database, zSourceName: [*c]const u8) callconv(.c) ?*sqlite.Backup {
    return sqlite3_backup_init(base, pDest, zDestName, pSource, zSourceName);
}
fn lvosqlite3_backup_step(base: *SQLiteBase, p: ?*sqlite.Backup, nPage: c_int) callconv(.c) c_int {
    return sqlite3_backup_step(base, p, nPage);
}
fn lvosqlite3_backup_finish(base: *SQLiteBase, p: ?*sqlite.Backup) callconv(.c) c_int {
    return sqlite3_backup_finish(base, p);
}
fn lvosqlite3_backup_remaining(base: *SQLiteBase, p: ?*sqlite.Backup) callconv(.c) c_int {
    return sqlite3_backup_remaining(base, p);
}
fn lvosqlite3_backup_pagecount(base: *SQLiteBase, p: ?*sqlite.Backup) callconv(.c) c_int {
    return sqlite3_backup_pagecount(base, p);
}
fn lvosqlite3_stricmp(base: *SQLiteBase, text: [*c]const u8, text2: [*c]const u8) callconv(.c) c_int {
    return sqlite3_stricmp(base, text, text2);
}
fn lvosqlite3_strnicmp(base: *SQLiteBase, text: [*c]const u8, text2: [*c]const u8, n: c_int) callconv(.c) c_int {
    return sqlite3_strnicmp(base, text, text2, n);
}
fn lvosqlite3_strglob(base: *SQLiteBase, zGlob: [*c]const u8, zStr: [*c]const u8) callconv(.c) c_int {
    return sqlite3_strglob(base, zGlob, zStr);
}
fn lvosqlite3_strlike(base: *SQLiteBase, zGlob: [*c]const u8, zStr: [*c]const u8, cEsc: c_uint) callconv(.c) c_int {
    return sqlite3_strlike(base, zGlob, zStr, cEsc);
}
fn lvosqlite3_wal_hook(base: *SQLiteBase, db: ?*sqlite.Database, callback: ?*const fn (?*anyopaque, ?*sqlite.Database, [*c]const u8, c_int) callconv(.c) c_int, data: ?*anyopaque) callconv(.c) ?*anyopaque {
    return sqlite3_wal_hook(base, db, callback, data);
}
fn lvosqlite3_wal_autocheckpoint(base: *SQLiteBase, db: ?*sqlite.Database, N: c_int) callconv(.c) c_int {
    return sqlite3_wal_autocheckpoint(base, db, N);
}
fn lvosqlite3_wal_checkpoint(base: *SQLiteBase, db: ?*sqlite.Database, zDb: [*c]const u8) callconv(.c) c_int {
    return sqlite3_wal_checkpoint(base, db, zDb);
}
fn lvosqlite3_wal_checkpoint_v2(base: *SQLiteBase, db: ?*sqlite.Database, zDb: [*c]const u8, eMode: c_int, pnLog: [*c]c_int, pnCkpt: [*c]c_int) callconv(.c) c_int {
    return sqlite3_wal_checkpoint_v2(base, db, zDb, eMode, pnLog, pnCkpt);
}
fn lvosqlite3_vtab_on_conflict(base: *SQLiteBase, db: ?*sqlite.Database) callconv(.c) c_int {
    return sqlite3_vtab_on_conflict(base, db);
}
fn lvosqlite3_vtab_nochange(base: *SQLiteBase, context: ?*sqlite.Context) callconv(.c) c_int {
    return sqlite3_vtab_nochange(base, context);
}
fn lvosqlite3_vtab_collation(base: *SQLiteBase, arg1: ?*anyopaque, n: c_int) callconv(.c) [*c]const u8 {
    return sqlite3_vtab_collation(base, arg1, n);
}
fn lvosqlite3_vtab_distinct(base: *SQLiteBase, arg1: ?*anyopaque) callconv(.c) c_int {
    return sqlite3_vtab_distinct(base, arg1);
}
fn lvosqlite3_vtab_in(base: *SQLiteBase, arg1: ?*anyopaque, iCons: c_int, bHandle: c_int) callconv(.c) c_int {
    return sqlite3_vtab_in(base, arg1, iCons, bHandle);
}
fn lvosqlite3_vtab_in_first(base: *SQLiteBase, pVal: ?*sqlite.Value, ppOut: [*c]?*sqlite.Value) callconv(.c) c_int {
    return sqlite3_vtab_in_first(base, pVal, ppOut);
}
fn lvosqlite3_vtab_in_next(base: *SQLiteBase, pVal: ?*sqlite.Value, ppOut: [*c]?*sqlite.Value) callconv(.c) c_int {
    return sqlite3_vtab_in_next(base, pVal, ppOut);
}
fn lvosqlite3_vtab_rhs_value(base: *SQLiteBase, arg1: ?*anyopaque, n: c_int, ppVal: [*c]?*sqlite.Value) callconv(.c) c_int {
    return sqlite3_vtab_rhs_value(base, arg1, n, ppVal);
}
fn lvosqlite3_db_cacheflush(base: *SQLiteBase, db: ?*sqlite.Database) callconv(.c) c_int {
    return sqlite3_db_cacheflush(base, db);
}
fn lvosqlite3_system_errno(base: *SQLiteBase, db: ?*sqlite.Database) callconv(.c) c_int {
    return sqlite3_system_errno(base, db);
}
fn lvosqlite3_serialize(base: *SQLiteBase, db: ?*sqlite.Database, zSchema: [*c]const u8, piSize: [*c]i64, mFlags: c_uint) callconv(.c) [*c]u8 {
    return sqlite3_serialize(base, db, zSchema, piSize, mFlags);
}
fn lvosqlite3_deserialize(base: *SQLiteBase, db: ?*sqlite.Database, zSchema: [*c]const u8, pData: [*c]u8, szDb: i64, szBuf: i64, mFlags: c_uint) callconv(.c) c_int {
    return sqlite3_deserialize(base, db, zSchema, pData, szDb, szBuf, mFlags);
}
fn lvosqlite_vmprintf(base: *SQLiteBase, format: [*c]const u8, arguments: *anyopaque) callconv(.c) [*c]u8 {
    return sqlite_vmprintf(base, format, arguments);
}
fn lvosqlite_vsnprintf(base: *SQLiteBase, size: c_int, buffer: [*c]u8, format: [*c]const u8, arguments: *anyopaque) callconv(.c) [*c]u8 {
    return sqlite_vsnprintf(base, size, buffer, format, arguments);
}
fn lvosqlite_str_vappendf(base: *SQLiteBase, str: ?*sqlite.Str, format: [*c]const u8, arguments: *anyopaque) callconv(.c) void {
    return sqlite_str_vappendf(base, str, format, arguments);
}
fn lvosqlite_vlog(base: *SQLiteBase, code: c_int, format: [*c]const u8, arguments: *anyopaque) callconv(.c) void {
    return sqlite_vlog(base, code, format, arguments);
}
fn lvosqlite_db_vconfig(base: *SQLiteBase, db: ?*sqlite.Database, op: c_int, arguments: *anyopaque) callconv(.c) c_int {
    return sqlite_db_vconfig(base, db, op, arguments);
}
fn lvosqlite_vtab_vconfig(base: *SQLiteBase, db: ?*sqlite.Database, op: c_int, arguments: *anyopaque) callconv(.c) c_int {
    return sqlite_vtab_vconfig(base, db, op, arguments);
}
fn lvosqlite_config(base: *SQLiteBase, op: c_int) callconv(.c) c_int {
    return sqlite_config(base, op);
}

/// The jump table, in slot order: the standard vectors, then one
/// `lvo<Name>` per `.fd` line.
pub const vectors = [_]*const anyopaque{
    vec(exec.libOpen),
    vec(exec.libClose),
    vec(sqlite_init.expungeVector),
    vec(exec.libExtFunc),
    vec(lvoOpenSQLDatabase),
    vec(lvoCloseSQLDatabase),
    vec(lvoSQLError),
    vec(lvoLastSQLRowID),
    vec(lvoCountSQLChanges),
    vec(lvoSetSQLBusyTime),
    vec(lvoPrepareSQL),
    vec(lvoStepSQL),
    vec(lvoResetSQL),
    vec(lvoClearSQLBindings),
    vec(lvoDisposeSQLStatement),
    vec(lvoBindSQLInteger),
    vec(lvoBindSQLNumber),
    vec(lvoBindSQLText),
    vec(lvoBindSQLBlob),
    vec(lvoBindSQLNull),
    vec(lvoFindSQLParameter),
    vec(lvoCountSQLParameters),
    vec(lvoCountSQLColumns),
    vec(lvoGetSQLColumnName),
    vec(lvoGetSQLColumnType),
    vec(lvoGetSQLInteger),
    vec(lvoGetSQLNumber),
    vec(lvoGetSQLText),
    vec(lvoGetSQLBlob),
    vec(lvoExecuteSQL),
    vec(lvoGetSQLiteVersion),
    vec(lvoCreateSQLFunction),
    vec(lvoGetSQLAggregate),
    vec(lvoGetSQLValueType),
    vec(lvoGetSQLValueInteger),
    vec(lvoGetSQLValueNumber),
    vec(lvoGetSQLValueText),
    vec(lvoGetSQLValueBlob),
    vec(lvoSetSQLResultInteger),
    vec(lvoSetSQLResultNumber),
    vec(lvoSetSQLResultText),
    vec(lvoSetSQLResultBlob),
    vec(lvoSetSQLResultNull),
    vec(lvoSetSQLResultError),
    vec(lvoCreateSQLCollation),
    vec(lvoBackupSQLDatabase),
    vec(lvoOpenSQLBlob),
    vec(lvoReadSQLBlob),
    vec(lvoWriteSQLBlob),
    vec(lvoGetSQLBlobSize),
    vec(lvoMoveSQLBlob),
    vec(lvoCloseSQLBlob),
    vec(lvosqlite3_libversion),
    vec(lvosqlite3_sourceid),
    vec(lvosqlite3_libversion_number),
    vec(lvosqlite3_compileoption_used),
    vec(lvosqlite3_compileoption_get),
    vec(lvosqlite3_threadsafe),
    vec(lvosqlite3_close),
    vec(lvosqlite3_close_v2),
    vec(lvosqlite3_exec),
    vec(lvosqlite3_initialize),
    vec(lvosqlite3_shutdown),
    vec(lvosqlite3_extended_result_codes),
    vec(lvosqlite3_last_insert_rowid),
    vec(lvosqlite3_set_last_insert_rowid),
    vec(lvosqlite3_changes),
    vec(lvosqlite3_changes64),
    vec(lvosqlite3_total_changes),
    vec(lvosqlite3_total_changes64),
    vec(lvosqlite3_interrupt),
    vec(lvosqlite3_is_interrupted),
    vec(lvosqlite3_complete),
    vec(lvosqlite3_complete16),
    vec(lvosqlite3_busy_handler),
    vec(lvosqlite3_busy_timeout),
    vec(lvosqlite3_get_table),
    vec(lvosqlite3_free_table),
    vec(lvosqlite3_malloc),
    vec(lvosqlite3_malloc64),
    vec(lvosqlite3_realloc),
    vec(lvosqlite3_realloc64),
    vec(lvosqlite3_free),
    vec(lvosqlite3_msize),
    vec(lvosqlite3_memory_used),
    vec(lvosqlite3_memory_highwater),
    vec(lvosqlite3_randomness),
    vec(lvosqlite3_set_authorizer),
    vec(lvosqlite3_trace),
    vec(lvosqlite3_profile),
    vec(lvosqlite3_trace_v2),
    vec(lvosqlite3_progress_handler),
    vec(lvosqlite3_open),
    vec(lvosqlite3_open16),
    vec(lvosqlite3_open_v2),
    vec(lvosqlite3_uri_parameter),
    vec(lvosqlite3_uri_boolean),
    vec(lvosqlite3_uri_int64),
    vec(lvosqlite3_uri_key),
    vec(lvosqlite3_filename_database),
    vec(lvosqlite3_filename_journal),
    vec(lvosqlite3_filename_wal),
    vec(lvosqlite3_database_file_object),
    vec(lvosqlite3_create_filename),
    vec(lvosqlite3_free_filename),
    vec(lvosqlite3_errcode),
    vec(lvosqlite3_extended_errcode),
    vec(lvosqlite3_errmsg),
    vec(lvosqlite3_errmsg16),
    vec(lvosqlite3_errstr),
    vec(lvosqlite3_error_offset),
    vec(lvosqlite3_limit),
    vec(lvosqlite3_prepare),
    vec(lvosqlite3_prepare_v2),
    vec(lvosqlite3_prepare_v3),
    vec(lvosqlite3_prepare16),
    vec(lvosqlite3_prepare16_v2),
    vec(lvosqlite3_prepare16_v3),
    vec(lvosqlite3_sql),
    vec(lvosqlite3_expanded_sql),
    vec(lvosqlite3_stmt_readonly),
    vec(lvosqlite3_stmt_isexplain),
    vec(lvosqlite3_stmt_explain),
    vec(lvosqlite3_stmt_busy),
    vec(lvosqlite3_bind_blob),
    vec(lvosqlite3_bind_blob64),
    vec(lvosqlite3_bind_double),
    vec(lvosqlite3_bind_int),
    vec(lvosqlite3_bind_int64),
    vec(lvosqlite3_bind_null),
    vec(lvosqlite3_bind_text),
    vec(lvosqlite3_bind_text16),
    vec(lvosqlite3_bind_text64),
    vec(lvosqlite3_bind_value),
    vec(lvosqlite3_bind_pointer),
    vec(lvosqlite3_bind_zeroblob),
    vec(lvosqlite3_bind_zeroblob64),
    vec(lvosqlite3_bind_parameter_count),
    vec(lvosqlite3_bind_parameter_name),
    vec(lvosqlite3_bind_parameter_index),
    vec(lvosqlite3_clear_bindings),
    vec(lvosqlite3_column_count),
    vec(lvosqlite3_column_name),
    vec(lvosqlite3_column_name16),
    vec(lvosqlite3_column_decltype),
    vec(lvosqlite3_column_decltype16),
    vec(lvosqlite3_step),
    vec(lvosqlite3_data_count),
    vec(lvosqlite3_column_blob),
    vec(lvosqlite3_column_double),
    vec(lvosqlite3_column_int),
    vec(lvosqlite3_column_int64),
    vec(lvosqlite3_column_text),
    vec(lvosqlite3_column_text16),
    vec(lvosqlite3_column_value),
    vec(lvosqlite3_column_bytes),
    vec(lvosqlite3_column_bytes16),
    vec(lvosqlite3_column_type),
    vec(lvosqlite3_finalize),
    vec(lvosqlite3_reset),
    vec(lvosqlite3_create_function),
    vec(lvosqlite3_create_function16),
    vec(lvosqlite3_create_function_v2),
    vec(lvosqlite3_create_window_function),
    vec(lvosqlite3_aggregate_count),
    vec(lvosqlite3_expired),
    vec(lvosqlite3_transfer_bindings),
    vec(lvosqlite3_global_recover),
    vec(lvosqlite3_thread_cleanup),
    vec(lvosqlite3_memory_alarm),
    vec(lvosqlite3_value_blob),
    vec(lvosqlite3_value_double),
    vec(lvosqlite3_value_int),
    vec(lvosqlite3_value_int64),
    vec(lvosqlite3_value_pointer),
    vec(lvosqlite3_value_text),
    vec(lvosqlite3_value_text16),
    vec(lvosqlite3_value_text16le),
    vec(lvosqlite3_value_text16be),
    vec(lvosqlite3_value_bytes),
    vec(lvosqlite3_value_bytes16),
    vec(lvosqlite3_value_type),
    vec(lvosqlite3_value_numeric_type),
    vec(lvosqlite3_value_nochange),
    vec(lvosqlite3_value_frombind),
    vec(lvosqlite3_value_encoding),
    vec(lvosqlite3_value_subtype),
    vec(lvosqlite3_value_dup),
    vec(lvosqlite3_value_free),
    vec(lvosqlite3_aggregate_context),
    vec(lvosqlite3_user_data),
    vec(lvosqlite3_context_db_handle),
    vec(lvosqlite3_get_auxdata),
    vec(lvosqlite3_set_auxdata),
    vec(lvosqlite3_get_clientdata),
    vec(lvosqlite3_set_clientdata),
    vec(lvosqlite3_result_blob),
    vec(lvosqlite3_result_blob64),
    vec(lvosqlite3_result_double),
    vec(lvosqlite3_result_error),
    vec(lvosqlite3_result_error16),
    vec(lvosqlite3_result_error_toobig),
    vec(lvosqlite3_result_error_nomem),
    vec(lvosqlite3_result_error_code),
    vec(lvosqlite3_result_int),
    vec(lvosqlite3_result_int64),
    vec(lvosqlite3_result_null),
    vec(lvosqlite3_result_text),
    vec(lvosqlite3_result_text64),
    vec(lvosqlite3_result_text16),
    vec(lvosqlite3_result_text16le),
    vec(lvosqlite3_result_text16be),
    vec(lvosqlite3_result_value),
    vec(lvosqlite3_result_pointer),
    vec(lvosqlite3_result_zeroblob),
    vec(lvosqlite3_result_zeroblob64),
    vec(lvosqlite3_result_subtype),
    vec(lvosqlite3_create_collation),
    vec(lvosqlite3_create_collation_v2),
    vec(lvosqlite3_create_collation16),
    vec(lvosqlite3_collation_needed),
    vec(lvosqlite3_collation_needed16),
    vec(lvosqlite3_sleep),
    vec(lvosqlite3_get_autocommit),
    vec(lvosqlite3_db_handle),
    vec(lvosqlite3_db_name),
    vec(lvosqlite3_db_filename),
    vec(lvosqlite3_db_readonly),
    vec(lvosqlite3_txn_state),
    vec(lvosqlite3_next_stmt),
    vec(lvosqlite3_commit_hook),
    vec(lvosqlite3_rollback_hook),
    vec(lvosqlite3_autovacuum_pages),
    vec(lvosqlite3_update_hook),
    vec(lvosqlite3_enable_shared_cache),
    vec(lvosqlite3_release_memory),
    vec(lvosqlite3_db_release_memory),
    vec(lvosqlite3_soft_heap_limit64),
    vec(lvosqlite3_hard_heap_limit64),
    vec(lvosqlite3_soft_heap_limit),
    vec(lvosqlite3_table_column_metadata),
    vec(lvosqlite3_create_module),
    vec(lvosqlite3_create_module_v2),
    vec(lvosqlite3_drop_modules),
    vec(lvosqlite3_declare_vtab),
    vec(lvosqlite3_overload_function),
    vec(lvosqlite3_blob_open),
    vec(lvosqlite3_blob_reopen),
    vec(lvosqlite3_blob_close),
    vec(lvosqlite3_blob_bytes),
    vec(lvosqlite3_blob_read),
    vec(lvosqlite3_blob_write),
    vec(lvosqlite3_mutex_alloc),
    vec(lvosqlite3_mutex_free),
    vec(lvosqlite3_mutex_enter),
    vec(lvosqlite3_mutex_try),
    vec(lvosqlite3_mutex_leave),
    vec(lvosqlite3_db_mutex),
    vec(lvosqlite3_file_control),
    vec(lvosqlite3_keyword_count),
    vec(lvosqlite3_keyword_name),
    vec(lvosqlite3_keyword_check),
    vec(lvosqlite3_str_new),
    vec(lvosqlite3_str_finish),
    vec(lvosqlite3_str_append),
    vec(lvosqlite3_str_appendall),
    vec(lvosqlite3_str_appendchar),
    vec(lvosqlite3_str_reset),
    vec(lvosqlite3_str_errcode),
    vec(lvosqlite3_str_length),
    vec(lvosqlite3_str_value),
    vec(lvosqlite3_status),
    vec(lvosqlite3_status64),
    vec(lvosqlite3_db_status),
    vec(lvosqlite3_stmt_status),
    vec(lvosqlite3_backup_init),
    vec(lvosqlite3_backup_step),
    vec(lvosqlite3_backup_finish),
    vec(lvosqlite3_backup_remaining),
    vec(lvosqlite3_backup_pagecount),
    vec(lvosqlite3_stricmp),
    vec(lvosqlite3_strnicmp),
    vec(lvosqlite3_strglob),
    vec(lvosqlite3_strlike),
    vec(lvosqlite3_wal_hook),
    vec(lvosqlite3_wal_autocheckpoint),
    vec(lvosqlite3_wal_checkpoint),
    vec(lvosqlite3_wal_checkpoint_v2),
    vec(lvosqlite3_vtab_on_conflict),
    vec(lvosqlite3_vtab_nochange),
    vec(lvosqlite3_vtab_collation),
    vec(lvosqlite3_vtab_distinct),
    vec(lvosqlite3_vtab_in),
    vec(lvosqlite3_vtab_in_first),
    vec(lvosqlite3_vtab_in_next),
    vec(lvosqlite3_vtab_rhs_value),
    vec(lvosqlite3_db_cacheflush),
    vec(lvosqlite3_system_errno),
    vec(lvosqlite3_serialize),
    vec(lvosqlite3_deserialize),
    vec(lvosqlite_vmprintf),
    vec(lvosqlite_vsnprintf),
    vec(lvosqlite_str_vappendf),
    vec(lvosqlite_vlog),
    vec(lvosqlite_db_vconfig),
    vec(lvosqlite_vtab_vconfig),
    vec(lvosqlite_config),
};

// --- tests (host: ./zig build test) -----------------------------------------

const testing = std.testing;

test "the jump table: the standard four, then this library's own" {
    try testing.expectEqual(@as(usize, 4 + @typeInfo(LVO).@"struct".decls.len), vectors.len);
}
