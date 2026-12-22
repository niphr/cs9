# Changelog

## Version 26.12.25

- Removed the five RStudio addins. Four inserted code that called
  functions cs9 no longer has. The fifth set an environment variable of
  Sykdomspulsen.
  [`vignette("creating-a-task")`](https://niphr.github.io/cs9/articles/creating-a-task.md)
  has a template of a task.

## Version 26.12.24

- Bug fix: `get_config_tasks_stats(last_run = TRUE)` returns the latest
  run of each task. It ignored `last_run` before, and returned every
  run.
- The examples of nine help pages now run, without a database server.
- Corrected the documented columns of
  [`get_config_tasks_stats()`](https://niphr.github.io/cs9/reference/get_config_tasks_stats.md)
  and
  [`get_config_tables_last_updated()`](https://niphr.github.io/cs9/reference/get_config_tables_last_updated.md),
  also in the vignette on creating a task.

## Version 26.12.23

- The methods of the R6 classes are back in the class bodies. The shared
  static checks now score each R6 method on its own, so the `$set()`
  calls of 26.12.22 are not needed. No method changed.

## Version 26.12.22

- No function or class definition now has a cyclomatic complexity
  above 15. The complex R6 methods moved from the class bodies into
  `$set()` calls, and long functions became shorter ones. The static
  checks now run without exemptions.
- With `cores = NA`, a task with one plan ran on 1 core. Before, it
  stopped with an error, although a task with two or three plans ran.

## Version 26.12.14

- New `run_discard(tables)` removes every staged row and every done mark
  of the run with a `run_key` in progress. The next attempt with the
  same key then runs every plan again, instead of skipping the plans
  that are done. Call it in the last plan or in `action_after_fn`, just
  before a failed check of the staged rows stops the run. On 2026-12-14
  a norsyss.cs9 import failed its check of the staged rows, and its two
  retries checked the same staged rows again rather than pull NHN again.

## Version 26.12.12

- cs9 needs csdb 2026.12.10, which requires S7 1.0.0 or later. Under S7
  0.2.2 a csdb call that looked up an S7 method, for example a
  partitioned insert, stopped with “Can’t find property @dispatch_args”.

## Version 26.12.11

- The id of a plan had a different hash on Windows and on Linux, for the
  same reason as the staging names in 26.12.10. A run started on one
  platform and resumed on the other stopped with the error “the plan
  list changed between attempts of one run”. cs9 now hashes the lines of
  the plan in UTF-8, each ending in LF, on every platform. Linux ids did
  not change. Windows ids changed, so a run in progress on Windows at
  the upgrade stopped with the same error, and needed a new `run_key`
  ([\#5](https://github.com/niphr/cs9/issues/5)).

## Version 26.12.10

- A staging or shadow table name that cs9 cut to fit 63 bytes had a
  different hash on Windows and on Linux, because the hashed file ended
  in CRLF on Windows. A run started on one platform did not find its
  staging table on the other. cs9 now hashes the name and one LF on
  every platform. Linux names did not change. Windows names of live
  tables longer than 56 bytes changed, so a run in progress on Windows
  at the upgrade did not find its staging table
  ([\#5](https://github.com/niphr/cs9/issues/5)).

## Version 26.12.5

- Added `swap_from_tbl(x)` to `DBTableExtended_v9` and
  `DBPartitionedTableExtended_v9`. At the publish of a task run with a
  `run_key`, each swapped table became exactly the rows that the run
  staged for it. All swapped tables of the run switched in one
  transaction. On PostgreSQL the rows moved into hidden shadow tables in
  committed batches, and one short transaction then renamed all of them
  into place.
  [`vignette("rebuilding-a-table-safely")`](https://niphr.github.io/cs9/articles/rebuilding-a-table-safely.md)
  gives the reader guarantee, the rules and the limits. cs9 needs csdb
  2026.12.5.

## Version 26.12.4

- New `DBTableExtended_v9$insert_from_tbl(x)` copies the rows of a lazy
  table inside the database and adds `auto_last_updated_datetime`.
  Inside a task run the rows go to the staging table, and the publish
  moves them. The live content validator does not run. cs9 needs csdb
  2026.12.4.
- New `DBPartitionedTableExtended_v9$insert_from_tbl(x)` copies each row
  of a lazy table to the partition that its value names. A NULL or
  unknown partition value stops the copy before any write.

## Version 26.11.18

- New
  [`compare_staged_to_live()`](https://niphr.github.io/cs9/reference/compare_staged_to_live.md)
  gives the staged and the live values of one column per key and
  partition, during a task run. New
  [`check_staged_against_live()`](https://niphr.github.io/cs9/reference/check_staged_against_live.md)
  stops with an error that names each key that fails the rules
  `partitions_agree`, `no_missing` or `no_decrease`.

## Version 26.11.17

- `staged_tbl()` returns a lazy table that carries the primary key of
  the live table, with
  [`csdb::set_pk()`](https://niphr.github.io/csdb/reference/set_pk.html).
  [`csdb::collect_and_sort_by_pk()`](https://niphr.github.io/csdb/reference/collect_and_sort_by_pk.html)
  can then sort the staged rows, as it sorts the rows of `tbl()`. cs9
  needs csdb 2026.11.17.

## Version 26.11.12

- New `use_sqlite_default(dir)` points the database configuration at
  SQLite files in `dir`, and sets no environment variable.
- New
  [`synthetic_weeks()`](https://niphr.github.io/cs9/reference/synthetic_weeks.md)
  and
  [`synthetic_years()`](https://niphr.github.io/cs9/reference/synthetic_weeks.md)
  give the 12 time columns of csfmt_rts_data_v2 from cstime. New
  `synthetic_grid_generator(grid)` gives one row per combination of the
  world elements in `grid`. In the grid, the rows of a data.frame
  element of the world stay together.
- `populate_synthetic(derive = )` computes a table from the tables that
  the call drew, then validates every table before the first write.

## Version 26.11.10

- New [`path_put()`](https://niphr.github.io/cs9/reference/path_put.md),
  [`path_get()`](https://niphr.github.io/cs9/reference/path_get.md) and
  [`path_ls()`](https://niphr.github.io/cs9/reference/path_ls.md) take
  the arguments of
  [`path()`](https://niphr.github.io/cs9/reference/path.md). They
  upload, download and list the same relative path on the SMB share in
  `CS9_SHARE`, through `smbclient` with Kerberos. `CS9_SHARE` is
  optional: when it is empty, the three functions copy nothing.

## Version 26.11.7

- Synthetic mode. `add_table()` and `add_partitionedtable()` take
  `synthetic`: `NULL`, a spec
  `list(generator, dir, invariants, profile)`, or a
  [`csdb::SyntheticTable`](https://niphr.github.io/csdb/reference/SyntheticTable.html).
  cs9 builds the contract of a spec from the table, and adds the
  partition column to the keys of a partitioned table.
- New methods of `SurveillanceSystem_v9`: `set_synthetic()`, which
  refuses unless every database is a SQLite file under
  [`tempdir()`](https://rdrr.io/r/base/tempfile.html),
  `set_synthetic_world()`, `synthetic()`, `populate_synthetic()`,
  `add_source()` and [`source()`](https://rdrr.io/r/base/source.html).
  `populate_synthetic(dataset = )` fills each table whose catalogue
  holds that dataset with it, and every other table with `$random()`.
- `add_task(synthetic_joins = )` declares join groups of the tables of a
  task. `populate_synthetic(task = )` refuses two tables of a group that
  share key columns and have no row in common on them. A task with no
  join groups gets no join check.
- `run_task_detached(synthetic = TRUE)` and `run-task.sh --synthetic`
  call `populate_synthetic(task = , dataset = "default")` before the
  run.
  [`vignette("synthetic-data")`](https://niphr.github.io/cs9/articles/synthetic-data.md)
  shows the whole route. cs9 needs csdb 2026.11.7, which has
  `SyntheticTable`.

## Version 26.10.26

- On a connection that the PostgreSQL server ended, a keyed run sends no
  advisory unlock and no `RESET ROLE`, and stops with an R error.
  Before, the unlock crashed R with a segfault in odbc, exit code 139,
  as in a CNPG primary failover, and R skipped every cleanup. cs9 needs
  csdb 2026.10.23.

## Version 26.10.25

- On PostgreSQL a keyed run empties a staging table with `TRUNCATE` when
  no row of it must stay. It does so also before it adds `cs9_stg_id` to
  an old staging table. Otherwise the fence deletes the rows of dead
  runs in transactions of at most 200,000 rows. Before, a dead run of
  about 25 million rows meant two transactions of that size at the next
  run.

## Version 26.10.24

- On PostgreSQL a keyed run publishes in transactions of at most 200,000
  staged rows, in the order of the new staging column `cs9_stg_id`. On
  2026-10-16 PostgreSQL went down twice during a publish of about 25
  million rows in one transaction. A recorded delete runs in one
  transaction per partition, and `drop_all_rows()` becomes a `TRUNCATE`.
  A reader can see a partly published run. After a publish that stopped
  part-way, a retry with the same `run_key` checks the plan list, runs
  no plan and publishes the rest. A run of the task with a new `run_key`
  first publishes the rest of that run. A staging table from before this
  version gets `cs9_stg_id` in place and keeps its rows. SQLite
  publishes in one transaction, as before. cs9 needs csdb 2026.10.18.

## Version 26.10.23

- The “Publishing run” message carries the clock time, and a new message
  “Published in N mins” follows the publish. On Airflow the time stamp
  of a log line is when the log reader got it. On 2026-10-16 the reader
  passed “Publishing” on about 5 minutes after R printed it, so the
  publish looked shorter and a gap looked like idle time.

## Version 26.10.22

- cs9 no longer reads `CS9_DBCONFIG_PG_LOAD`, and it gives csdb no
  `pg_load`. csdb 2026.10.17, which cs9 now needs, sends every
  PostgreSQL load as JSON over the open connection.

## Version 26.10.21

- `CS9_DBCONFIG_PG_LOAD` sets `pg_load` in every database configuration
  and every csdb connection that cs9 builds. Unset or empty is `psql`.
  With `json`, csdb sends the rows of a load over the open connection,
  and a load makes no `psql` login. This needs csdb 2026.10.16.
- Any other value stops [`library(cs9)`](https://niphr.github.io/cs9/)
  and
  [`reload_db_config()`](https://niphr.github.io/cs9/reference/reload_db_config.md)
  with an error that names the variable and the allowed values.
  [`check_environment_setup()`](https://niphr.github.io/cs9/reference/check_environment_setup.md)
  shows the value. Other drivers ignore it.

## Version 26.10.20

- In a parallel run, `Task$run()` forks its workers once: `cores`
  workers, or one per middle plan when there are fewer. Each worker runs
  middle plans until none is left. Before, each middle plan had its own
  fork.
- The workers take the plans from a queue file that filelock guards, so
  cs9 imports filelock.
- A worker keeps its database connections from one plan to the next, and
  closes them when it ends. A plan whose worker dies counts as a failed
  plan. Before, the run ignored it.
- The run connection of a keyed run stays open in the main process
  across the fork, because it holds the lock of the task. A worker never
  uses it and never closes it.
- cs9 writes its config tables with one `INSERT` statement over the
  connection of the table, on PostgreSQL and SQLite. Before, each write
  on PostgreSQL ran psql, which is one more login.
- An upsert into a config table is `INSERT ... ON CONFLICT` on its keys.
  It needs the primary key that csdb creates with the table.
- In a worker, the data hash bookkeeping keeps the connection of
  `config_data_hash_for_each_plan` open from one plan to the next.
  Outside a worker each call closes it, as before.
- `Task$run()` sets the csdb context to `<task>|parent`, and each plan
  sets `<task>|<plan>`. PostgreSQL shows it as the `application_name` of
  each connection. An open connection gets the name by the rule of csdb:
  the characters `A-Z a-z 0-9 _ | . : -`, at most 63. This needs csdb
  2026.10.15.
- On PostgreSQL 18, a keyed run with 40 plans on 4 cores made 57 logins,
  40 of them by psql. Before, the same run made 205 logins, 82 of them
  by psql.

## Version 26.10.19

- A run with a `run_key` keeps the date of its first attempt also when
  its task has no tables, or only config tables. This holds on
  PostgreSQL and SQLite.
  [`run_today()`](https://niphr.github.io/cs9/reference/run_today.md)
  and `argset$today` give that date on a retry with the key. Before, a
  retry on a later day got the date of the retry.
- Such a run keeps its date in `cs9_run` in the config database. It
  takes no lock and stages nothing, and each attempt runs every plan.
- With another driver for the config database, such a run stores no
  date, and
  [`run_today()`](https://niphr.github.io/cs9/reference/run_today.md)
  reads the clock, as before.
- The config tables and the task’s tables can share one database and
  schema. A staged run of the same task name with another key then
  removes that date. A retry of the key without tables gets the date of
  the retry.

## Version 26.10.18

- In a run with a `run_key`, the publish sends one `DELETE` per live
  table for each 500 operations. It joins their conditions by `OR`.
  Before, it sent one `DELETE` per operation and live table.
- An operation that empties the table publishes as one `DELETE` without
  a condition.
- A condition of `drop_rows_where()` or `keep_rows_where()` MUST test
  only the row itself, with no subquery on the same table. In a keyed
  run every condition reads the live table as it stood before the
  publish.
- The staging table has an index on `cs9_task` and `cs9_run_key`, then
  the partition column of a partitioned table. A keyed run adds it to a
  staging table that exists when the run begins. The index is verified
  on SQLite and PostgreSQL, not on SQL Server.
- On 2026-10-14 a run of `norsyss_data_import_consultations` recorded
  705 operations on a table of 106 partitions. Its publish ran for over
  45 minutes.

## Version 26.10.17

- A config table is one of cs9’s own config tables, the objects in
  `config$tables`. Before, cs9 counted every table in the database and
  schema of the config access as a config table.
- In production the config and anon accesses share the database and the
  schema. There a run with a `run_key` staged nothing and wrote its
  tables directly.
- A run with a `run_key` whose task has tables but stages none of them
  stops with an error. A task whose every table is a config table, and a
  task without tables, still run unstaged.

## Version 26.10.16

- [`run_task_detached()`](https://niphr.github.io/cs9/reference/run_task_detached.md),
  [`run_task_sequentially_as_callr_bg_using_load_all()`](https://niphr.github.io/cs9/reference/run_task_sequentially_as_callr_bg_using_load_all.md),
  [`run_task_sequentially_as_rstudio_job_using_load_all()`](https://niphr.github.io/cs9/reference/run_task_sequentially_as_rstudio_job_using_load_all.md)
  and `TaskJob$new()` take `run_key = NULL`. They pass it to
  `run_task()` in the child process, so a developer can start a staged
  run.
- The key reaches the child as an argument: a literal in the child’s
  call to `run_task()`, or a command-line argument of the detached
  `Rscript`. `run-task.sh` takes `--key`.
- `run-task.sh` takes `--rscript`.
  [`run_task_detached()`](https://niphr.github.io/cs9/reference/run_task_detached.md)
  passes the `Rscript` of the calling R by its full path, so the child
  runs the same R, also under `R CMD check`.
- A runner checks the key before it starts the child.

## Version 26.10.15

- A retry with a `run_key` runs the last plan again, like plan 1. A
  check in the last plan therefore runs again after a publish that
  failed.
- `add_table()`, `add_partitionedtable()` and the cs9 table classes
  refuse a table name that ends in `_cs9stg`. Such names are reserved
  for staging.
- [`run_today()`](https://niphr.github.io/cs9/reference/run_today.md) is
  exported. It returns the date of the first attempt of the run with a
  `run_key` in progress, or today’s date outside such a run.

## Version 26.10.14

- A run started with a `run_key`, which a scheduler can pass, stages its
  writes to the task’s own tables. It publishes them in one transaction
  after the last plan. A failed run leaves the task’s tables unchanged.
- An interactive run writes directly, as before. `run_task()` and
  `Task$run()` take `run_key = NULL` by default, and a run without a key
  touches no staging table.
- A second attempt with the same `run_key` skips each plan that the
  first attempt finished, except plan 1.
- `Task$run()` with a `run_key` builds the plans again on every attempt,
  as `run_task()` does.
- During a run with a `run_key`, `tbl()` and
  [`nrow()`](https://rdrr.io/r/base/nrow.html) read the published table.
  `staged_tbl()` reads the rows that the run staged.
- Such a run stops when two plans write one row, or when a plan deletes
  rows that another plan wrote.
- A retry with a `run_key` stops before any plan runs when its plans
  differ from the first attempt. The order of the plans counts.
- A later attempt of a published `run_key` does nothing, also after a
  run with another key.
- A run with a `run_key` that cannot stage its writes stops with an
  error, before any write. Two tables with one name are such a case, and
  so is a table that cs9 cannot stage. A table of the config access is
  never staged.
- A plan analysis that calls `staged_tbl()` stops the run, because plans
  MAY read published tables only.
- In a run with a `run_key`, `argset$today` is the date of the first
  attempt.
- `config_tables_last_updated` gets one row per changed table, once per
  run with a `run_key`, at the publish.
- On PostgreSQL a second run of a task with a `run_key` stops while the
  first is alive. Each such run holds one more connection, for its lock
  and its publish.
- A staged table gets a staging table, `<table>_cs9stg`. The tables
  `cs9_run`, `cs9_run_plan_list`, `cs9_run_plan_done` and
  `cs9_run_operation` hold the state of each run.
- [`vignette("rebuilding-a-table-safely")`](https://niphr.github.io/cs9/articles/rebuilding-a-table-safely.md)
  shows what a reader sees during a run, a failed run and its retry.

## Version 26.10.13

- The `insert_data()` method of a partitioned table loads every
  partition with one call to
  [`csdb::insert_data_many()`](https://niphr.github.io/csdb/reference/insert_data_many.html).
  On PostgreSQL an insert needs one `psql` login for the load, plus one
  for the last-updated bookkeeping, not one for each partition. With
  SQLite or SQL Server, csdb still loads one partition at a time.
- On PostgreSQL, by default (`confirm_insert_via_nrow = FALSE`), an
  insert that fails stores no row in any partition. The exception is an
  error that says the connection broke, or that a row count differed
  after `psql` finished. The rows may then be stored, and the error says
  to count them. With `confirm_insert_via_nrow = TRUE`, a duplicate key
  makes csdb insert partition by partition, so a failure can leave some
  partitions stored.
- When the last-updated bookkeeping fails after the rows are stored,
  `insert_data()` gives a warning that names the partitions and the
  error, and returns normally.
- A partitioned `insert_data()` that fails writes no row of its own to
  `config_tables_last_updated`. Before, it recorded the partitions that
  it loaded before the failure. With `confirm_insert_via_nrow = TRUE`,
  or with SQLite or SQL Server, each partition that loaded before the
  failure still records itself.
- [`vignette("how-a-task-runs")`](https://niphr.github.io/cs9/articles/how-a-task-runs.md)
  says what a failed insert into a partitioned table stores, and when to
  count the rows.
- cs9 needs csdb 2026.10.13.

## Version 26.10.12

- `Task$run()` runs each parallel plan once. Before, a failing plan ran
  up to 5 times, and only the error of the last try reached the log. The
  scheduler, for example Airflow, retries the whole task.
- `Task$run()` sets `config$plan_attempt_index` to 1 for every plan. It
  stays for callers that read it.
- When one parallel plan fails, the other parallel plans still run.
  Before, a failure skipped the plans that
  [`pbmcapply::pbmclapply()`](https://rdrr.io/pkg/pbmcapply/man/pbmclapply.html)
  had scheduled on the same core. `Task$run()` then stops with one error
  that counts the failed plans and holds the message of each, in plan
  order. Before, it held the message of the first failed plan only.

## Version 26.10.8

- [`check_environment_setup()`](https://niphr.github.io/cs9/reference/check_environment_setup.md)
  no longer requires `CS9_DBCONFIG_PASSWORD` for `PostgreSQL Unicode`,
  so CS9 loads when a hook from
  [`csdb::csdb_set_password_hook()`](https://niphr.github.io/csdb/reference/csdb_set_password_hook.html)
  supplies the password. An unset password is still an empty string.
- [`vignette("backends")`](https://niphr.github.io/cs9/articles/backends.md)
  and
  [`vignette("installation")`](https://niphr.github.io/cs9/articles/installation.md)
  say when `CS9_DBCONFIG_PASSWORD` is optional.

## Version 26.10.7

- `add_task()` accepts `cores` as a function with no arguments.
  `Task$run()` calls it each time the task runs, so a cap that an
  environment variable sets after the package loads takes effect. A
  number works as before.
- `TaskJob` and
  [`run_task_sequentially_as_rstudio_job_using_load_all()`](https://niphr.github.io/cs9/reference/run_task_sequentially_as_rstudio_job_using_load_all.md)
  still run a task on 1 core when its `cores` is a function.
- `run_task()` builds the plans of a `for_each_plan` task again on every
  call, so `argset$today` and `argset$yesterday` are the date of the
  run. Before, they were the date when the package loaded.
- `get_task()` and the `shortcut_get_*()` methods still show the plans
  of the last build, with the date of that build.
- [`vignette("how-a-task-runs")`](https://niphr.github.io/cs9/articles/how-a-task-runs.md)
  shows a task that reads its cores from an environment variable that
  changes after `add_task()`.
- The section `#rule-plans-per-run` of
  [`vignette("how-a-task-runs")`](https://niphr.github.io/cs9/articles/how-a-task-runs.md)
  states when a task builds its plans, and how to run plans that you
  edit by hand.
- [`vignette("task-shapes")`](https://niphr.github.io/cs9/articles/task-shapes.md)
  holds all seven task shapes. The sections of the removed
  `vignette("more-task-shapes")` keep their heading ids there.
- [`vignette("task-shapes")`](https://niphr.github.io/cs9/articles/task-shapes.md)
  has a diagram for each shape, and
  [`vignette("how-a-task-runs")`](https://niphr.github.io/cs9/articles/how-a-task-runs.md)
  has a diagram of one run. Each diagram comes from a run that the
  vignette records and checks when it builds. ggplot2 is in Suggests for
  these diagrams.

## Version 26.10.6

- The partitioned `insert_data()`, `upsert_data()`,
  `drop_all_rows_and_then_insert_data()` and
  `drop_all_rows_and_then_upsert_data()` write their
  `config_tables_last_updated` rows in one upsert. The rows are the
  same: one per completed partition.
- After an error in one partition, that upsert includes the partitions
  that completed before the error. The error still reaches the caller.
- Each `DBTableExtended_v9` method writes at most one
  `config_tables_last_updated` row. Before,
  `drop_all_rows_and_then_upsert_data()` wrote up to 3 rows for one
  table, and an `insert_data()` that fell back to an upsert wrote 2.
- The
  [`get_config_log()`](https://niphr.github.io/cs9/reference/get_config_log.md)
  help page says that `start_date` and `end_date` filter the `date`
  column. It named a `timestamp` field that does not exist.

## Version 26.10.5

- [`get_config_log()`](https://niphr.github.io/cs9/reference/get_config_log.md)
  filters by `ss` and by `task`. Before, both filters stopped with
  `first argument has length > 1`.
- `update_config_tasks_stats()` stores the start and stop datetimes with
  milliseconds. `update_config_data_hash_for_each_plan()` stores its
  datetime with milliseconds. So two runs in one second keep two rows.
  The table schema does not change.
- Two rows in the same millisecond still collide. SQL Server `DATETIME`
  rounds to about 3 ms.
- The partitioned `drop_all_rows()`, `drop_rows_where()` and
  `keep_rows_where()` write their `config_tables_last_updated` rows in
  one upsert. After an error, that upsert includes the partitions that
  completed before the error.
- The partitioned insert and upsert methods still write one
  `config_tables_last_updated` row per partition, in separate writes.
- The lint gate passes. The allowlist exempts 4 files from
  `cyclocomp_linter`: `R/2_onLoad.R`,
  `R/r6_DBPartitionedTableExtended_v9.R`, `R/r6_Task.R` and
  `R/r6_TaskJob.R`. The complexity check skips all code in those files,
  which includes the whole R6 classes `DBPartitionedTableExtended_v9`,
  `Task` and `TaskJob`.
- Still open from 26.10.3: the local time repeats at the autumn
  daylight-saving change, and two R processes can collide in the same
  millisecond.

## Version 26.10.4

- `Task$run()` reads and stores the data hash of the last plan under its
  own `index_plan`. With 4 or more plans, `cores > 1` and a
  non-interactive session, it used `index_plan` 1, the index of the
  first plan.
- The four load methods of `DBTableExtended_v9` accept `load_timeout`
  and pass it to csdb. csdb 2026.10.4 calls `insert_data()` and
  `upsert_data()` with this argument, which stopped with
  `unused argument`. cs9 now needs csdb \>= 2026.10.4.
- [`vignette("task-shapes")`](https://niphr.github.io/cs9/articles/task-shapes.md)
  shows two task shapes that publish a run only when the whole run
  succeeds. Both shapes run against SQLite when the vignette builds.

## Version 26.10.3

- [`update_config_log()`](https://niphr.github.io/cs9/reference/update_config_log.md)
  writes `datetime` in milliseconds, at least 4 ms after its previous
  row in the R process. Two runs of one task in the same second failed
  on SQLite with `UNIQUE constraint failed`. The table schema does not
  change. Two separate R processes can still collide in the same
  millisecond, and the local time repeats at the autumn daylight-saving
  change, as it did before. Verified on PostgreSQL 16 and SQL Server
  2022, where `datetime` rounds to 1/300 s and the 4 ms step keeps rows
  distinct.
- `run_task()` builds the plans of a task with a plan analysis on every
  call. A second `run_task()` in one session reused the plans of the
  first. The `shortcut_get_*()` methods still reuse the plans of the
  last build.

## Version 26.8.23

- `vignettes/creating-a-task.Rmd.orig` no longer carries an empty
  `if (requireNamespace("magrittr", ...)) { }` block. Dropping
  [`library(magrittr)`](https://magrittr.tidyverse.org) left the guard
  behind with nothing in it. The `.orig` file ships in the tarball and
  `_PRECOMPILER.R` regenerates the vignette from it.

## Version 26.8.22

- The package drops `magrittr`. Every `%>%` is now the base pipe `|>`,
  and `magrittr` is gone from `DESCRIPTION`.

- The rewrite is a relocation, not an edit. Each `%>%` call was
  transformed the way R’s parser transforms `|>`, and the resulting tree
  was required to match the tree parsed from the rewritten file. A file
  whose trees disagreed was left untouched and converted by hand
  instead.

- `%>%` is no longer exported. `R/x_rexport.R` existed only to re-export
  it and is deleted, and the “Imported Functions” section of
  `_pkgdown.yml` goes with it. Code that relied on
  [`library(cs9)`](https://niphr.github.io/cs9/) for the pipe must use
  `|>` or attach `magrittr` itself.

- `vignettes/creating-a-task.Rmd.orig` and
  `vignettes/file-layout.Rmd.orig` are converted too. `_PRECOMPILER.R`
  regenerates the shipped `.Rmd` from them, so converting only the
  `.Rmd` would have been undone on the next precompile.

- The version runs one day ahead of the calendar on purpose. r-universe
  already published today’s number from a different commit, and one
  version must never name two trees.

## Version 26.8.21

- `R/zzz_imports.R` names `callr`, `csutil`, `later`, `pbmcapply` and
  `progress` in one plain function, which clears the declared-but-unused
  note. `R CMD check` does not walk the `public = list(...)` of an
  `R6Class`, so a `pkg::fn()` call inside an R6 method is invisible to
  its dependency scan.
- All five were real. `progress` looked dead, because it is never
  written as `progress::` anywhere in this package. It is required at
  load time all the same: `.onLoad` calls
  [`progressr::handler_progress()`](https://progressr.futureverse.org/reference/handler_progress.html),
  and that function’s body calls
  [`progress::progress_bar`](http://r-lib.github.io/progress/reference/progress_bar.md).
  Removing it made the package fail to install.
- The version goes to 26.8.21 rather than reusing 26.8.20, which
  r-universe has already published from a different tree. One version
  number must not name two.

## Version 26.8.20

### New Features

- [`run_task_detached()`](https://niphr.github.io/cs9/reference/run_task_detached.md)
  and `inst/scripts/run-task.sh` run one task in a process that outlives
  the R session which started it. This is the non-interactive
  counterpart to
  [`run_task_sequentially_as_callr_bg_using_load_all()`](https://niphr.github.io/cs9/reference/run_task_sequentially_as_callr_bg_using_load_all.md).
  Use that one in Positron, where a person watches a live console, and
  this one when nobody is watching: a script, a cron entry, or an agent
  driving a machine over SSH. The two are not interchangeable. `TaskJob`
  passes `supervise = TRUE`, so `callr` kills the task when the parent R
  process exits, and it streams output through
  [`later::later()`](https://later.r-lib.org/reference/later.html),
  which needs an event loop that `Rscript` does not drive.
- The script writes the task’s exit code to a status file, and writes it
  only when the task ends. Wait on that file, never on the log. A log
  cannot separate “finished cleanly” from “died at line 4”, so a caller
  that reads the tail of a log is guessing. The absence of the file
  means the task is still running, never that it is done. If the process
  is killed hard, no status is written at all, and the lock file still
  holds the pid, so `kill -0` separates “running” from “died without
  reporting”.
- The script refuses to start a task that is already running from the
  same package, and exits 3. Two concurrent runs of one import write the
  same rows twice.
- The log opens with the task name, the implementation package and its
  version, the git branch and commit of the package directory when it is
  a repository, and whether that tree was clean. A log that reports a
  duration alone cannot answer which code produced it, and an
  implementation package copied out of its checkout has no commit to
  read afterwards.
- The script takes the package directory and the surveillance system
  expression as options, so it serves any cs9 implementation package. It
  defaults to the working directory and to `global$ss`.
- The runner counts error lines in the log and writes the count beside
  the status file, because **exit code 0 does not mean the work
  succeeded**. Measured on 2026-08-17:
  `norsyss_data_import_consultations` exited 0 with 212 rejected `COPY`
  statements, one per partition for each of two weeks whose rows already
  existed. `load_data_infile.db_postgres` runs `psql` through
  [`system2()`](https://rdrr.io/r/base/system2.html) and never reads its
  exit status, so a rejected `COPY` does not reach R at all. A status of
  0 beside a non-zero error count is the shape that failure takes. The
  count is a grep and therefore a heuristic: a count above zero is worth
  reading, and a count of zero is not proof that a task did what it
  should.

Verified on a NorSySS prod workspace pod on 2026-08-17, all six paths:
no arguments exits 2; a directory holding no `DESCRIPTION` exits 2 and
names the reason; a task that does not exist writes exit code 1;
`norsyss_data_delete` writes exit code 0 after 106 plans in 1.4 minutes;
a second call while the first ran exited 3 and surfaced through
[`run_task_detached()`](https://niphr.github.io/cs9/reference/run_task_detached.md)
as an R error; and no lock file remained afterwards.

### Development

- `.gitattributes` pins `*.sh` to LF in the working copy. A checkout on
  Windows copied to a Linux machine otherwise carries CRLF, and bash
  reads the carriage return as part of the command. The failure reads
  `$'\r': command not found`, which does not name the cause.

## Version 26.8.19

### Bug Fixes

- `Task` calls
  [`csutil::unnest_dfs_within_list_of_fully_named_lists()`](https://rdrr.io/pkg/csutil/man/unnest_dfs_within_list_of_fully_named_lists.html).
  It called `splutil::`, and `splutil` was in neither `Imports` nor
  `Suggests`. The two packages publish the same utilities under two
  names, and the NorSySS pods carry `csutil` alone. So
  `upsert_at_end_of_each_plan = TRUE` and
  `insert_at_end_of_each_plan = TRUE` both raised
  `there is no package called 'splutil'` on every pod, and nothing
  installed the package that would have fixed it.
- There are four call sites, and they are in TWO methods.
  `run_sequential()` holds `R/r6_Task.R:295` and `:301`.
  `run_parallel_plans()` holds `:351` and `:357`. The parallel pair
  fails worse: the worker wraps its body in a `tryCatch` with five
  attempts and a five second sleep between them, so a missing package
  costs 25 seconds before it surfaces as `Error in index N`.
- `DESCRIPTION` declares `csutil`, `pbmcapply` and `utils`.
  [`pbmcapply::pbmclapply()`](https://rdrr.io/pkg/pbmcapply/man/pbmclapply.html)
  at `R/r6_Task.R:322` is how every parallel task runs, so a machine
  without it could not run one. `utils` ships with R, so it is always
  installed, but the dependency was still undeclared.
- `tests/testthat/test-plan-end-write.R` covers all four sites, one test
  each. Neither feature had a test, which is why the `splutil` calls
  survived. The two parallel tests mock
  [`pbmcapply::pbmclapply`](https://rdrr.io/pkg/pbmcapply/man/pbmclapply.html)
  to run the worker in process, so nothing forks and the write is
  observable. Reverting `csutil` to `splutil` fails all four. The cs9
  suite holds 387 passes, up from 368.

### Development

- `Task$run()` no longer calls `future::plan(future::sequential)` or
  [`foreach::registerDoSEQ()`](https://rdrr.io/pkg/foreach/man/registerDoSEQ.html),
  and `DESCRIPTION` no longer declares `future` or `foreach`. cs9 never
  creates a future plan and never registers a parallel `foreach`
  backend, so both lines reset a state that cs9 does not set. The two
  `%dopar%` blocks that would have needed them are commented out, at
  `R/r6_Task.R:425` and `:523`.
  [`data.table::setDTthreads()`](https://rdrr.io/pkg/data.table/man/openmp-utils.html)
  on the next line is a real reset and stays.
- `26.8.18` declared `future` and `foreach` rather than removing the
  calls. That release is superseded on this point.
- `Suggests` declares `devtools`. `devtools::load_all('.')` at
  `R/r6_SurveillanceSystem.R:414` and `R/r6_TaskJob.R:72` is generated
  text, inside a
  [`glue::glue()`](https://glue.tidyverse.org/reference/glue.html)
  string that cs9 writes to a temporary `.R` file. cs9 then runs that
  file in a child R process, so the feature needs `devtools` at run
  time. Process separation moves the dependency and does not remove it.
  `Suggests` is the right category, because one optional feature needs
  it and the package does not.
- No undeclared namespace call remains. See `CLAUDE.md` for the sweep,
  and for the three matches it reports that are text rather than calls.

## Version 26.8.18

### Bug Fixes

- `DESCRIPTION` declares `foreach` and `future`. `Task$run()` calls
  `future::plan(future::sequential)` and
  [`foreach::registerDoSEQ()`](https://rdrr.io/pkg/foreach/man/registerDoSEQ.html)
  at `R/r6_Task.R:262` and `:263`, on the path every successful run
  takes. Neither package was in `Imports`, in `Suggests` or in
  `NAMESPACE`. A machine without them installed therefore raised
  `there is no package called 'future'` at the end of every task.
- The defect is as old as those two lines, and no test reached them.
  `26.8.17` added `tests/testthat/test-fork-ordering.R`, which drives
  the public `Task$run()` to completion, so CI ran the line for the
  first time and went red. The development pods carry both packages, so
  every local suite stayed green.

## Version 26.8.17

### Development

- `tests/testthat/test-fork-ordering.R` pins the order that `Task$run()`
  uses: it closes every database connection before it forks. Nothing
  asserted that order before. A refactor that moves the sweep
  reintroduces silent data corruption.
- The test mocks
  [`pbmcapply::pbmclapply`](https://rdrr.io/pkg/pbmcapply/man/pbmclapply.html)
  and drives the public `Task$run()`. The mock reads every connection at
  the fork boundary and returns without forking. A test on the private
  `run_sequential()` proves that the helper disconnects. It does not
  prove that the public path calls the helper before it forks.
- Two mutations of `R/r6_Task.R` go red. The first deletes the
  disconnect sweep and fails 2 assertions. The second moves
  `run_parallel_plans()` in front of the sequential setup and fails 3.
- `test-fork-ordering.R` asserts the length of both connection vectors
  before it asserts that both are open. `all(logical(0))` is TRUE, so
  the open check would otherwise pass on an empty list.
- No executable `cs9` code changed in this release. The version moves
  because `26.8.16` is already published from a different tree.

### Documentation

- `DBPartitionedTableExtended_v9` documents its one shared connection.
  The object owns it, every child borrows it, and only the parent’s
  `disconnect()` closes it.
- `$nrow()` and `$info()` document the `partition` column that `26.8.16`
  added. It is character, it matches `names(self$tables)`, and it is the
  last column, so `table_name` stays at position 1 and `nrow` at
  position 2.

## Version 26.8.16

### Bug Fixes

- `DBPartitionedTableExtended_v9$nrow(collapse = FALSE)` now returns a
  `partition` column. The column holds the partition tag of the table on
  that row. `$info()` returns the same column. A caller no longer has to
  recover the tag from the table name.
- The tag was already known, and both methods discarded it. Each one
  loops over `self$partitions_randomized` and marks the matching row
  with `keep := TRUE`. The loop variable IS the tag at that moment. Both
  methods now write it into the row.
- `partition` is `character`, so it matches `names(self$tables)` and
  indexes `self$tables[[...]]` directly.
- The change is additive, and `partition` is the LAST column.
  `nrow(collapse = FALSE)` returns `table_name`, `nrow`, `partition`, in
  that order. `info(collapse = FALSE)` appends `partition` after the
  columns that csdb returns, and moves nothing else. An existing caller
  that reads column 1 or column 2 by position therefore reads what it
  read before. `table_name` and `nrow` also keep their names, their
  types and their values. `nrow(collapse = TRUE)` still returns one
  number. `info(collapse = TRUE)` aggregates over every partition, so it
  has no single tag and returns no `partition` column.
- This removes a defect in every caller that parses a table name for the
  tag. The separator is not one string.
  `DBPartitionedTableExtended_v9$initialize()` writes `xxpxx` for
  PostgreSQL and for SQLite, and `PARTITION` for the MSSQL fallback.
  `norsyss.cs9` split the name on `_PARTITION_` to find the partition
  with the fewest rows. Production is PostgreSQL, so the split returned
  `NA`, `self$tables[[NA]]` returned `NULL`, and the consultations
  import died on `attempt to apply non-function`. That task therefore
  never ran against PostgreSQL. Measured on a NorSySS pod on 2026-08-14.
- Both methods declare `partition` before the loop, beside `keep`, so
  the column is `character` from the start. The declaration is not what
  creates the column. A `:=` whose `i` matches no row still creates it,
  and gives it the type of the assigned value. Measured with data.table
  1.18.4 on 2026-08-14.

### Development

- `tests/testthat/test-partition-safety.R` pins the new column. It
  asserts set equality against `names(pt$tables)`, because
  `partitions_randomized` shuffles the row order. It also asserts that
  `pt$tables[[row$partition]]$table_name` equals `row$table_name` for
  every row. That second assertion is the one that catches the original
  defect. No test names a separator, because the point of the change is
  that a caller does not know one.
- Three further tests in the same file pin the compatibility contract.
  One asserts that `table_name` is column 1 of `nrow(collapse = FALSE)`
  and that `nrow` is column 2, by position and by type. One asserts that
  `info(collapse = TRUE)` returns its four aggregate columns and no
  `partition`. One asserts that `info(collapse = FALSE)` appends
  `partition` last, against the base columns read from csdb itself.

## Version 26.8.15

### Bug Fixes

- `DESCRIPTION` requires `csdb (>= 2026.8.15)`. That is the release
  where `DBConnection_v9` refuses a connection another process opened.
  `Task$run_parallel_plans()` forks with
  [`pbmcapply::pbmclapply`](https://rdrr.io/pkg/pbmcapply/man/pbmclapply.html)
  and passes the table objects into the workers, and every partition of
  a partitioned table now shares one connection. A forked child that
  used the parent’s connection received wrong results and no error.
- `csdb 2026.8.14` carries the shared connection without that guard, so
  this floor names `2026.8.15` rather than the release it would
  otherwise pair with.

### Development

- No `cs9` source file changed in this release. The version moves so the
  raised floor reaches a distinct tree, because `26.8.14` is already
  published.
- `Task$run()` closes every connection in `run_sequential()` before it
  forks, so production never reached the corrupt state. Nothing asserts
  that ordering. `csdb 2026.8.15` removes the dependency on it.

## Version 26.8.14

### Bug Fixes

- `DBPartitionedTableExtended_v9` now opens one database connection for
  the whole table, not one per partition. It builds a single
  [`csdb::DBConnection_v9`](https://niphr.github.io/csdb/reference/DBConnection_v9.html)
  before the partition loop and passes it to every `DBTableExtended_v9`.
  A table with 106 partitions needed 106 simultaneous connections before
  this change. That exceeded the NorSySS PostgreSQL limit of 100
  connections on 2026-08-13. The import died with
  `FATAL: remaining connection slots are reserved for roles with the SUPERUSER attribute`.
  The failure did not depend on the run size, because the partition
  count exceeds the budget before the first row is inserted.
- `DBPartitionedTableExtended_v9$disconnect()` now closes the shared
  connection once, at the parent. It looped over the partitions and
  closed each child before. Each child borrows the connection, so a
  child’s `disconnect()` is a no-op in `csdb` 2026.8.14.
- `DBTableExtended_v9$initialize()` gains `dbconnection` as its eighth
  and last argument. It forwards that argument to
  [`csdb::DBTable_v9`](https://niphr.github.io/csdb/reference/DBTable_v9.html)
  in the eighth position. The argument defaults to `NULL`, which keeps
  the previous behaviour: the object builds and owns its own connection.
  `SurveillanceSystem_v9$add_table()` names every argument it passes and
  passes no `dbconnection`, so it is unaffected.
- `DESCRIPTION` requires `csdb (>= 2026.8.14)`. That is the version
  where `DBTable_v9$initialize()` accepts `dbconnection`. Without this
  version floor, the incompatibility would fail at run time rather than
  at install time.
- `DBPartitionedTableExtended_v9$drop_all_rows_and_then_upsert_data()`
  now sends each row of `newdata` to the partition that its partition
  column names. It read `self[[self$column_name_partition]]` before.
  `self` is the R6 object and holds no field with that name, so `[[`
  returned `NULL`. `NULL == "a"` returns `logical(0)`, and a data.table
  indexed by `logical(0)` holds zero rows. The method therefore ran
  `drop_all_rows()` on every partition and then upserted nothing. The
  whole table lost every row, with no error and no warning.
  `drop_all_rows_and_then_insert_data()` reads `newdata` and is
  unchanged.
- `DBPartitionedTableExtended_v9` now rejects a `newdata` that it cannot
  route, before any method destroys a row. This is the third defect of
  this shape in the class in one week, and the routing fix above does
  not cover it. `private$check_for_correct_partitions_in_data()` read
  `newdata[[self$column_name_partition]]`, and `[[` returns `NULL` for a
  column that `newdata` does not carry. `unique(NULL)` is `NULL`,
  `!NULL %in% x` is `logical(0)`, and `sum(logical(0))` is 0, so
  validation passed. Both `drop_all_rows_and_then_*` methods then
  computed `NULL == i`, which is `logical(0)`. Each took zero rows for
  every partition, dropped all of them and wrote nothing back. The whole
  table lost every row, with no error and no warning. The check now
  rejects four things, in this order.
  - A `newdata` that is not a `data.frame`. It names the class it
    received.
  - A `newdata` with no partition column. It names the column it
    expected.
  - An `NA` in the partition column.
  - A value that no partition covers. It names those values.
- A zero-row `newdata` that carries the partition column is still
  accepted. Clearing every partition is a legitimate operation, and
  `tests/testthat/test-partition-safety.R` pins it. Only a `NULL`, or a
  table without the column, is rejected.
- `DBPartitionedTableExtended_v9` now writes a generated partition
  column with a valid `:=` call, and it writes into a copy. Four methods
  held `newdata[, .(self$column_name_partition) := part]`. That form
  raises `LHS of := must be a symbol, or an atomic vector`. Every table
  with a non-`NULL` `value_generator_partition` therefore failed on its
  first write. No test built one, which is why the defect survived. The
  form is now `newdata[, (self$column_name_partition) := part]`. `:=`
  also writes by reference. The old form therefore added a column to the
  caller’s own data.table, as a side effect of a write.
  [`data.table::copy()`](https://rdrr.io/pkg/data.table/man/copy.html)
  now runs first. The copy is inside the `value_generator_partition`
  branch only, and not on the common path. A NorSySS production import
  is memory-bound against about 20 GiB of usable pod memory, so a copy
  of every `newdata` would double the peak.
- `DBPartitionedTableExtended_v9` now handles a numeric partition value,
  which two separate defects broke. First, `sample(x, length(x))` reads
  a length-1 numeric `x` as the range `1:x`. A single partition numbered
  9 therefore became a draw from 1 to 9. Both call sites, in
  `insert_data()` and in the `partitions_randomized` active binding, now
  index by a permutation: `x[sample.int(length(x))]`. That form has no
  such special case and is a no-op below length 2. Second, `[[` on a
  list takes a numeric index as a position, so `self$tables[[5L]]`
  returned the fifth child rather than the child named “5”. In the
  constructor it also grew the list to five elements, three of them
  `NULL`. All 16 `self$tables[[...]]` sites in
  `R/r6_DBPartitionedTableExtended_v9.R` now index by
  [`as.character()`](https://rdrr.io/r/base/character.html). A character
  partition value was never affected by either defect.
- `DBPartitionedTableExtended_v9` now declares `indexes` as a public
  field, and `initialize()` assigns it. The class took `indexes` as a
  constructor argument and gave it to every child, but it held no field
  of that name. `self$indexes` was therefore `NULL`, and the
  `drop_indexes = names(self$indexes)` default in `upsert_data()` and in
  `drop_all_rows_and_then_upsert_data()` evaluated to `NULL`. Each child
  received an explicit `NULL`, which overrode the child’s own
  `names(child$indexes)` default. Both defaults are now a plain `NULL`,
  so the runtime behaviour is identical and is now explicit. Nothing
  drops an index by default. Whether an index rebuild beats row-by-row
  index maintenance depends on four things: rows changed per child,
  index count and width, table size, and concurrency. A `DROP INDEX`
  also briefly blocks reads and writes. That needs measurement against
  real batch sizes. A caller who wants the drop now passes
  `drop_indexes = names(pt$indexes)`.
- `DBPartitionedTableExtended_v9$upsert_data()` computed
  `partitions_in_use` twice from the same expression. One of the two
  lines is removed. Nothing observable changes. The method still writes
  to the partitions in the order `newdata` names them. It is not
  randomised, because no transaction spans the partition loop, so each
  child releases its locks before the next runs.
- `DBPartitionedTableExtended_v9` now computes one route vector, and all
  four write methods route with it.
  `private$check_for_correct_partitions_in_data()` returns
  [`as.character()`](https://rdrr.io/r/base/character.html) of the
  partition column. Each write method captures that vector and indexes
  with `route == as.character(i)`, beside
  `self$tables[[as.character(i)]]`. One coercion now names the child and
  selects its rows. Validation used
  [`setdiff()`](https://rdrr.io/r/base/sets.html) on the raw values
  before, while the write methods used `==`. Those were two independent
  answers to one question, and they agreed. An adversarial review said a
  factor column made them diverge and wiped every partition. Measured
  against the real class on 2026-08-14, it does not.
  [`setdiff()`](https://rdrr.io/r/base/sets.html) converts a factor to
  character, and `==` against a factor compares its labels, so both
  sides already read the same thing. The class is refactored so that the
  question has one answer, not because the two answers differed.
- `DBPartitionedTableExtended_v9` now rejects a partition column that is
  not atomic. A list column passed the old check, because
  [`setdiff()`](https://rdrr.io/r/base/sets.html) also converts a list
  to character. `setdiff(list("a"), c("a", "b", "c"))` is therefore
  empty. `drop_all_rows_and_then_upsert_data()` then dropped every
  partition and died inside csdb on `is.infinite(get(i))`, which has no
  list method. A three-partition table holding six rows lost all six,
  and nothing failed until after the last drop. That is the fourth
  silent-data-loss defect of this shape in the class in one week.
  [`is.atomic()`](https://rdrr.io/r/base/is.recursive.html) now rejects
  the column before the first drop. A factor is atomic, so a factor
  column still routes.
- `DBPartitionedTableExtended_v9$initialize()` now rejects a partition
  set that the class cannot use. It ran no check on
  `table_name_partitions` at all before. The check runs before the class
  opens its connection, so a rejected construction leaves no database
  connection open. It rejects four things.
  - A zero-length set. The table then carried no children, and every
    write was a silent no-op.
  - An `NA`.
  - An empty string after
    [`as.character()`](https://rdrr.io/r/base/character.html).
    `self$tables[[""]] <- child` matches no name, so it APPENDS. A set
    of `c("a", "")` built three children for two partitions.
  - A duplicate after
    [`as.character()`](https://rdrr.io/r/base/character.html).
    `self$tables[[name]]` takes the first match, so a duplicated
    partition made one child unreachable while `length(self$partitions)`
    still counted it.
- The guard now compares the character form of a partition value, not
  the raw value. `names(self$tables)` and all 16 `self$tables[[...]]`
  sites already used
  [`as.character()`](https://rdrr.io/r/base/character.html), so the
  character form was already the identity of a partition. One accepted
  input changes as a result. A `newdata` value of `1.0000000000000002`
  against a partition of `1` was rejected before, because
  [`setdiff()`](https://rdrr.io/r/base/sets.html) compares two doubles
  exactly. It now routes to the child named “1”. Both values print as
  `1`, and the partition column is stored as `TEXT`. A caller MUST NOT
  give one table two partition values that
  [`as.character()`](https://rdrr.io/r/base/character.html) renders
  identically. `initialize()` now rejects that set.

### Known limitation

- A child that a caller keeps after
  `DBPartitionedTableExtended_v9$disconnect()` can reopen the shared
  connection. `csdb::DBConnection_v9$autoconnection` calls `connect()`
  on every access, so any later use of that child opens a new
  connection. The child cannot close that connection again, because it
  does not own it. Only the parent closes it. Callers MUST NOT use a
  child after they disconnect the parent. A caller that does MUST
  disconnect the parent again. `r6_Task.R` calls `disconnect()` on the
  objects in the task’s table list. A partitioned table is registered
  there as the parent, so the production teardown path is unaffected.

### Licensing

- `DESCRIPTION` no longer carries explicit `Author` and `Maintainer`
  fields. R derives both from `Authors@R`, which is the single source.
  The explicit fields named “Core Surveillance” as the copyright holder,
  while `Authors@R` names Folkehelseinstituttet. The 2026-08-06 sweep
  corrected `Authors@R` and left the free text behind, so the two
  disagreed on the legal entity.

### Development

- `tests/testthat/test-shared-connection.R` is new. It builds a
  three-partition table against a temporary SQLite file, and it asserts
  five things.
  - The three children hold one connection object, counted by
    [`data.table::address()`](https://rdrr.io/pkg/data.table/man/address.html).
  - A write reaches the partition that its `part` column names.
  - `disconnect()` on the parent closes the shared connection exactly
    once. The test counts the closes.
  - A `disconnect()` loop over every child leaves the partitioned table
    usable.
  - A child kept past the parent’s `disconnect()` reopens the shared
    connection, and only the parent closes it again.
- `tests/testthat/test-partition-routing.R` is new. It builds a
  three-partition table against a temporary SQLite file, and it asserts
  three things. The file holds 35 assertions, and 29 of them fail when
  the routing defect is present.
  - `drop_all_rows_and_then_upsert_data()` sends every row to the
    partition that its `part` column names. The three partitions receive
    2, 1 and 3 rows, so a row that reaches the wrong partition changes a
    count.
  - `drop_all_rows_and_then_upsert_data()` and
    `drop_all_rows_and_then_insert_data()` write the same rows to the
    same partitions.
  - `drop_all_rows_and_then_upsert_data()` empties a partition that
    `newdata` does not name.
- `tests/testthat/test-partition-safety.R` is new. It holds 21 tests and
  178 assertions against a temporary SQLite file. The duplicated
  `partitions_in_use` line has no test, because its removal changes
  nothing that a test can observe. The whole cs9 suite now reports 298
  passing assertions, up from 256.
  - The first test is the one that matters. It writes two sentinel rows
    into each of three partitions, calls
    `drop_all_rows_and_then_upsert_data()` with a `newdata` that lacks
    the partition column, and then re-reads every partition. Before the
    fix it reported no error and zero rows in all three partitions. An
    error alone would not prove that the rows survived.
  - A zero-row `newdata` that carries the partition column still clears
    every partition.
  - A table with a `value_generator_partition` routes every row, and all
    four write methods leave the caller’s data.table unchanged.
  - A single numeric partition numbered 9 gives
    `partitions_randomized == 9`. Under seed 5 the old
    [`sample()`](https://rdrr.io/r/base/sample.html) returned 2.
  - A table with partitions `c(5L, 7L)` holds exactly two children,
    named “5” and “7”, and a row routes to the child its value names.
  - A `newdata` that names exactly one numeric partition reaches that
    partition. This covers the second
    [`sample()`](https://rdrr.io/r/base/sample.html) call site, which is
    inside `insert_data()`.
  - `pt$indexes` holds the list the constructor received.
  - A factor partition column against numeric partitions routes every
    row, and every row survives. This is the case the adversarial review
    named. The test pins the measured behaviour, so a later change
    cannot regress it in silence.
  - A list partition column is rejected, and all six sentinel rows
    survive.
  - The constructor rejects each of the four unusable partition sets.
    Each error message names the problem.
  - `check_for_correct_partitions_in_data()` returns a character vector
    whose length is `nrow(newdata)`. The test reaches private through
    `pt$.__enclos_env__$private`, and it is the only test that does.

## Version 26.8.6

### Licensing

- The copyright holder is now **Folkehelseinstituttet**. It read “Core
  Surveillance”, which names the package family rather than a legal
  entity.
- `DESCRIPTION` `Authors@R` now declares that holder with
  `role = "cph"`. It declared no copyright holder at all, and neither
  did any other package in the fleet. Nothing in `R CMD check` reports
  that.
- The copyright year is now 2026. It read 2025.
- `CLAUDE.md` now carries a Licensing section, so the year gets checked
  rather than silently ageing.

### Documentation

- Repository prose rewritten to ASD-STE100 (Simplified Technical
  English). Every sentence in the roxygen blocks, the five vignettes,
  `README.md`, `index.md` and `NEWS.md` is now at most 25 words. 35
  sentences were over that limit before, counted over the whole
  repository. They divide into 2 in roxygen, 15 in the vignettes, 16 in
  `NEWS.md` and 2 in `index.md`. The vignette count of 15 covers both
  the built `.Rmd` files and their `.Rmd.orig` sources. No claim,
  number, condition or attribution changed. The NorSySS figures, the
  106-diseases and 378-locations counts, and the White & Valcarcel
  Salamanca attribution are unaltered.
- Long sentences that buried a sequence are split into one idea each.
  Three places stated three conditions in a single sentence and now
  state one per sentence. They are the `SET ROLE ""` trap in
  [`vignette("backends")`](https://niphr.github.io/cs9/articles/backends.md),
  the same trap in
  [`vignette("installation")`](https://niphr.github.io/cs9/articles/installation.md),
  and the `csdb` version-floor entry in `NEWS.md`.
- RFC-2119 keywords are capitalised where the vignettes and roxygen
  state an obligation. `CS9_PATH` MUST NOT be empty.
  `CS9_DBCONFIG_ACCESS` MUST include `config`. The function named by
  `data_selector_fn_name` MUST return a named list.
- Roxygen field, parameter and return descriptions now end in a full
  stop. The `TaskJob` method summary is a list. It was an indented
  block, which Rd collapsed into one paragraph.
- Vignette prose edits were applied identically to each precompiled
  `.Rmd` and its `.Rmd.orig` source. `vignettes/_PRECOMPILER.R`
  therefore still reproduces the `.Rmd` from the `.orig`.

## Version 26.8.5

### New Features

- `CS9_DBCONFIG_DRIVER=SQLite` is accepted, matched case-insensitively.
  SQLite is a file rather than a server. `CS9_DBCONFIG_SERVER` and
  `CS9_DBCONFIG_PORT` therefore moved out of the always-required tier of
  [`check_environment_setup()`](https://niphr.github.io/cs9/reference/check_environment_setup.md).
  Only the server-based drivers now require them. A SQLite environment
  needs `CS9_AUTO`, `CS9_PATH`, `CS9_DBCONFIG_ACCESS`,
  `CS9_DBCONFIG_DRIVER` and one `CS9_DBCONFIG_DB_<ACCESS>` file path per
  access. It needs no `CS9_DBCONFIG_USER`, no `CS9_DBCONFIG_PASSWORD`
  and no `CS9_DBCONFIG_SCHEMA_*`.
- [`check_environment_setup()`](https://niphr.github.io/cs9/reference/check_environment_setup.md)
  now rejects a `CS9_DBCONFIG_ACCESS` list that omits `config`. The four
  configuration tables are built from that access unconditionally, so
  its absence used to fail later and obscurely.
- [`reload_db_config()`](https://niphr.github.io/cs9/reference/reload_db_config.md)
  — new export, no arguments. Re-reads every `CS9_DBCONFIG_*` variable
  and rebuilds the configuration tables. A package that sets its own
  values in `.onLoad()` needs this. `cs9` is a dependency, loads first,
  and reads the environment before that package runs. The reload is
  state-safe. It disconnects every table it replaces, so a repeated
  reload does not leak connections. It also empties `config$tables`
  before it rebuilds them. A reload against an invalid environment
  therefore leaves an empty table list, not tables describing the
  previous configuration.

### Bug Fixes

- `DESCRIPTION` requires `csdb (>= 2026.8.5)` and carries
  `Remotes: niphr/csdb`. The bare `csdb` it had before let a resolver
  satisfy the dependency with any version. CRAN and RSPM serve version
  2026.5.13, which predates csdb’s SQLite backend. Installed against
  that, `CS9_DBCONFIG_DRIVER=SQLite` matched no branch in csdb and fell
  through to the generic ODBC arm. `$connect()` then failed with
  `Can't open lib 'SQLite' : file not found`, which names neither csdb
  nor a version. csdb 2026.8.5 is on GitHub and not on CRAN, so the
  floor alone would leave the dependency unsatisfiable. The `Remotes`
  field is what makes it obtainable. `cs9` is not submitted to CRAN, so
  the field costs nothing.
- Two blocks in `tests/testthat/test-sqlite-config.R` now call
  `skip_if_not_installed("csdb", "2026.8.5")`. This is not redundant
  with the version floor. Nothing enforces an `Imports` version after
  installation. `cs9` reaches `csdb` through `csdb::` alone, so
  `NAMESPACE` holds no import directive. R therefore runs no version
  check at load time. Measured on 2026-08-05 against csdb 2026.5.13,
  `R CMD INSTALL` exits 0 and
  [`library(cs9)`](https://niphr.github.io/cs9/) succeeds. The guard is
  keyed on the version and on nothing else, so it cannot hide a failure
  that is not a version mismatch.
- `setup_database_tables()` now builds all four tables into a local list
  and assigns `config$tables` once, at the end. Assigning each table
  directly meant a failure in the third constructor left a
  partially-populated `config$tables` behind, indistinguishable from a
  complete one.
- Under SQLite, a dbconfig’s `id` is the database file path rather than
  `[db].[schema]`. A partitioned table’s per-partition name uses the
  `xxpxx` separator that PostgreSQL uses. `PARTITION` is a keyword in
  SQLite’s window-function grammar.

### Documentation

- The installation vignette starts on SQLite. A reader now installs
  `cs9`, writes six settings into `.Renviron`, validates them and then
  opens the database, all before the vignette mentions a server. The
  last step is deliberate.
  [`check_environment_setup()`](https://niphr.github.io/cs9/reference/check_environment_setup.md)
  only checks the variables. It takes a `$connect()` on a configuration
  table to create the SQLite file and the `config_log` table in it. The
  PostgreSQL-in-Docker guide follows below.
- The installation vignette no longer says CS9 requires PostgreSQL for
  full functionality, which stopped being true when the SQLite backend
  landed. It says PostgreSQL is the production backend and points at the
  SQLite section for the alternative.
- [`vignette("backends")`](https://niphr.github.io/cs9/articles/backends.md)
  — new. It puts the `CS9_DBCONFIG_*` environments for PostgreSQL and
  SQLite side by side. It has a table of what each backend does with
  every variable. It gives the tiers
  [`check_environment_setup()`](https://niphr.github.io/cs9/reference/check_environment_setup.md)
  validates in, and the `.onLoad()` pattern that sets the variables from
  another package and then calls
  [`reload_db_config()`](https://niphr.github.io/cs9/reference/reload_db_config.md).
  It carries no R-level detail:
  [`vignette("backends", package = "csdb")`](https://niphr.github.io/csdb/articles/backends.html)
  is the companion for that.
- Both vignettes now warn about two traps that cost nothing to avoid and
  are hard to diagnose. An empty `CS9_PATH` counts as a missing
  variable, so `CS9_PATH=` fails validation. And an unset
  `CS9_DBCONFIG_ROLE_CREATE_TABLE` reaches `csdb` as `""` rather than
  `NULL`. `""` is not the `"x"` no-role sentinel, so the PostgreSQL
  `create_table` can emit `SET ROLE ""`. Both PostgreSQL blocks now set
  the variable explicitly.
- The PostgreSQL `.Renviron` block in the installation vignette carried
  both of those traps, and had done so since before the SQLite work. It
  wrote `CS9_PATH=` with no value. The variable table below it called
  `CS9_PATH` “usually empty”. `CS9_DBCONFIG_ROLE_CREATE_TABLE` was
  absent. A reader who copied the block got
  `Missing required environment variables: CS9_PATH`. All three are
  fixed.
- `README.md` names both backends and links to the two vignettes.
- `_pkgdown.yml` indexes all five vignettes. `cs9` and `backends` were
  missing from the `articles:` list; `cs9` had been missing
  independently of this work, although the navbar links to it.

### Development

- `DBI` and `RSQLite` added to `Suggests`, for the new
  `tests/testthat/test-sqlite-config.R`.

## Version 26.8.4

### Documentation

- Updated introduction vignette with single-instance design principle,
  NorSySS case study, and comparative analysis table
- Updated task creation vignette with single-instance framing
- Added Apache Airflow integration guidance to installation vignette
- Updated CLAUDE.md with surveillance-domain examples from academic
  paper (White & Valcarcel Salamanca, NIPH)
- Introduction vignette now states when CS9 is **not** the right choice.
  It names the hard requirements (PostgreSQL, containers, systems
  administration capability) and the workflow reorganisation adoption
  costs. It names `plnr` as the simpler option for a pilot or a
  resource-constrained setting.
- Introduction vignette now states that CS9 analyses each stratum
  independently **by default**. It also states that borrowing strength
  across strata is a decision about the statistical method, not a
  property of the framework. Adjusting exceedance probabilities for
  multiple comparisons is the same kind of decision. With 106 diseases
  across 378 locations the number of simultaneous tests is large.
  Nothing in CS9 controls the family-wise error rate or the false
  discovery rate for you.
- Introduction vignette now lists what the framework handles:
  per-analysis structured logging, schema validation and time-period
  partitioning, framework-level parallelism, and validation workflows

### Development

- Documentation is generated by roxygen2 8.0.0. `DESCRIPTION` now
  declares `Config/roxygen2/version` in place of `RoxygenNote`, and
  every `.Rd` file was regenerated by that version. `NAMESPACE` is
  unchanged.

## Version 26.5.13

### New Features

- `TaskJob` R6 class and
  [`run_task_sequentially_as_callr_bg_using_load_all()`](https://niphr.github.io/cs9/reference/run_task_sequentially_as_callr_bg_using_load_all.md)
  wrapper. A drop-in alternative to
  [`run_task_sequentially_as_rstudio_job_using_load_all()`](https://niphr.github.io/cs9/reference/run_task_sequentially_as_rstudio_job_using_load_all.md)
  that works in editors without RStudio’s job API (notably Positron,
  which does not implement `runScriptJob`). Spawns the task in a fresh
  [`callr::r_bg()`](https://callr.r-lib.org/reference/r_bg.html)
  process, so the current environment is not polluted. Captures output
  via a pipe. Streams the output back to the calling R console (prefixed
  with the task name) via
  [`later::later()`](https://later.r-lib.org/reference/later.html)
  polling. Includes `$start()`, `$wait()`, `$is_alive()`, `$status()`,
  `$tail()`, `$kill()`.

## Version 25.8.21

### Documentation

- Organized pkgdown reference documentation with logical function
  groupings
- Enhanced reference structure with clear categories for different types
  of functions
- Improved pkgdown configuration for better navigation of package
  documentation

## Version 25.7.31

### New Features

- Enhanced environment variable validation with detailed diagnostic
  function
  [`check_environment_setup()`](https://niphr.github.io/cs9/reference/check_environment_setup.md)
- Improved graceful degradation for CRAN compatibility - package loads
  with limited functionality when database infrastructure is not
  available
- Context-aware environment variable validation with clear user guidance
- Robust error handling in package loading process

### Improvements

- Updated system environment configuration handling
- Comprehensive startup messages guide users through configuration
  issues
- Enhanced database connection error handling
- Improved package loading sequence with better error isolation

### Documentation

- Comprehensive installation vignette explaining infrastructure
  requirements
- Enhanced function documentation with CRAN-compatible examples
- Clear guidance on functionality available in different deployment
  scenarios
- Added comprehensive package-level documentation (`?cs9`)
- Enhanced
  [`check_environment_setup()`](https://niphr.github.io/cs9/reference/check_environment_setup.md)
  documentation with detailed examples
- Updated vignettes with CRAN vs. full setup guidance

### CRAN Preparation

- Removed fhiplot dependency (replaced with standard R functions)
- Fixed non-portable file names in vignettes directory
- Cleaned up build artifacts and hidden files
- Updated LICENSE file copyright year to 2025
- Created vignette precompiler system for maintainable documentation
- Verified graceful degradation in minimal environments

### Bug Fixes

- Fixed package loading issues in environments without database
  configuration
- Improved error messages for missing environment variables
- Enhanced database table setup error handling

## Version 2025.3.6

- Automatically logging when tasks start running.

## Version 2025.2.24

#### New Features

- Added
  [`get_config_log()`](https://niphr.github.io/cs9/reference/get_config_log.md)
  function to retrieve configuration log entries from the `config_log`
  table.
  - Supports optional filtering by surveillance system (`ss`), task name
    (`task`), and date range (`start_date`, `end_date`).
  - Returns a `data.table` with the filtered entries.

#### Improvements

- Updated
  [`update_config_log()`](https://niphr.github.io/cs9/reference/update_config_log.md)
  to also route custom messages (`...`) to the
  [`message()`](https://rdrr.io/r/base/message.html) function for
  clearer console output.

## Version 2025.2.21

- **Added `update_config_log` function**. Logs configuration updates
  including surveillance system (`ss`), task name (`task`), and a custom
  `message`.

## Version 2024.6.17

- Allows for `CS9_DBCONFIG_ROLE_CREATE_TABLE` in environmental
  variables.

## Version 2024.6.17

- When running in parallel, a seed is set according to the index of the
  first analysis in each plan.

## Version 2024.6.6

- Partition table names are now ‘xxxpartitionxxx’ not ‘PARTITION’

## Version 2024.3.7

- Including confirm_insert_via_nrow in DBtables. Checks nrow() before
  insert and after insert. If nrow() has not increased sufficiently,
  then attempt an upsert.

## Version 2023.8.1

- cs9::path now uses \_interactive instead of interactive.

## Version 2023.5.3

- In R 4.3.0 `as.character(lubridate::now())` adds microseconds, which
  breaks the SQL upload. This is now replaced by
  [`cstime::now_c()`](https://rdrr.io/pkg/cstime/man/now_c.html).

## Version 2023.4.14

- Changed “success” to “succeeded” in `update_config_tasks_stats`

## Version 2023.4.13

- `DBPartitionedTableExtended_v9$info()` bug fixed with argument
  `collapse=TRUE`.
- Inclusion of `confirm_indexes` in `DBPartitionedTableExtended_v9`.

## Version 2023.4.12

- `DBPartitionedTableExtended_v9$nrow()` now has a new argument
  `collapse=FALSE` that provides partion-specific results
- `DBPartitionedTableExtended_v9$info()` now includes sizes in MB

## Version 2023.4.3

- Bug fix in `DBPartitionedTableExtended_v9$nrow()`

## Version 2023.4.2

- Extension of `DBPartitionedTableExtended_v9` so that it is easier to
  use multiple partitioning variables.

## Version 2023.4.1

- Inclusion of `partitions_randomized` in
  `DBPartitionedTableExtended_v9` so that when running in parallel, the
  database tables don’t get locked.
- Inclusion of `remove_table` in `DBPartitionedTableExtended_v9`
- Fixed an error in RAM calculation in parallel for
  `get_config_tasks_stats`

## Version 2023.3.31

- `DBTableExtended_v9` now automatically includes a column for all
  tables, called `auto_last_updated_datetime`, which is automatically
  calculated each time that row is changed.
- Creation of `DBPartitionedTableExtended_v9`, which allows for one
  dataset to be partitioned amongst multiple SQL tables automatically.

## Version 2023.3.8

- `SurveillanceSystem_v9` constructor now takes in an argument called
  `implementation_version`, which can be used to identify what version
  of analytics code is currently being run.
- `update_config_last_updated` has now been replaced by
  `update_config_tables_last_updated` (which contains when the tables
  were last updated) and `config_tasks_stats` (which contains all the
  runtimes of the tasks).
- `SurveillanceSystem_v9` now uses an internal R6 class
  `DBTableExtended_v9` (which extends
  [`csdb::DBTable_v9`](https://niphr.github.io/csdb/reference/DBTable_v9.html))
  instead of using
  [`csdb::DBTable_v9`](https://niphr.github.io/csdb/reference/DBTable_v9.html)
  directly. `DBTableExtended_v9` calls `update_config_last_updated`
  after altering a database table.

## Version 2023.3.7

- sc8 is deprecated in favor of cs9.

## Version 8.0.2

- Allows for multiple databases to be used for different access levels.
- `copy_into_new_table_where` now also copies indexes.
- V8 schemas now have a nice print function.
- V8 redirects now have a nice print function.
- `copy_into_new_table_where` uses tablock.
- `upsert_at_end_of_each_plan` and `insert_at_end_of_each_plan` can now
  take named lists as the return value from the `action_fn`.
- Custom progressr handler.

## Version 8.0.1

- When using `sc8::add_task_from_config_v8` the schema list is checked
  to make sure they are actually schemas. This will solve the issue
  where people incorrectly add non-existent schemas to the task.
- `insert_data`, `upsert_data`, `drop_all_rows_and_then_insert_data` are
  now the recommended ways of inserting data
- `addin_load_production`
- schemas now use `load_folder_fn`, which should dynamically check if a
  user has permission to write to a folder, solving permissions errors
- Including `tm_get_schema_names`
- Both `granularity_time` AND `granularity_geo` are now included in db
  censors
- Requires R \>= 4.1.0
- `sc8::config$plan_attempt_index` now exists. When running plans in
  parallel, if a plan fails it is retried five times. This lets a user
  track which attempt they are on. This is mostly useful so that emails
  and smses are only sent when `sc8::config$plan_attempt_index==1`
- (Disabled) TABLOCK is disabled right now due to issues where data
  would not be uploaded.
- (Disabled) Data is sorted before sending it to bcp to speed up
  in/upserts.

## Version 8.0.0

- Release of schema redirects that allow for restricted and anonymous
  datasets to be seamlessly used by people with different access rights
- Consistent naming of `task_from_config_v8` and `add_schema_v8`

## Version 7.1.4

- `db_insert_data`, `db_upsert_data`,
  `db_drop_all_rows_and_then_upsert_data` are now the recommended ways
  of inserting data

## Version 7.1.3

- `update_config_datetime` and `get_config_datetime` now automatically
  record database table updates as well

## Version 7.1.2

- Updating default db schemas to be more explicit with the useage of
  isotime.

## Version 7.1.1

- `qsenc_save` and `qsenc_read` to save/read to/from encrypted files.

## Version 7.1.0

- `task_from_config_v3` sets a new direction for creation of tasks and
  management of tasks
- `describe_tasks` and `describe_schemas` help with automatic
  documentation

## Version 7.0.8

- `task_inline_v1` allows for easy inline task creation
- Corresponding RStudio addin for inline tasks that copy from one db
  table to another

## Version 7.0.7

- `copy_into_new_table_where` allows for the creation of a new table
  from an old table
- Including `task_from_config_v2`
- First RStudio addin

## Version 7.0.6

- `write_data_infile` now checks for Infinite/NaN values and sets them
  to NA

## Version 7.0.5

- `Task` now includes `action_before_fn` and `action_after_fn`

## Version 7.0.4

- `validator_field_contents_sykdomspulsen` now allows `baregion` as a
  valid `granularity_geo`

## Version 7.0.3

- `tm_get_plans_argsets_as_dt` provides an overview of the plans and
  argsets within a task

## Version 7.0.2

- `keep_rows_where` now also retains the PK constraints
