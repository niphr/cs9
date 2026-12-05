# The start of a task run, the resume of an earlier attempt, and the publish.
# See R/run_state.R for the design.

# Does a run with a key stage? A run with a key promises to stage. When it
# cannot, it stops before any write, rather than write directly.
#
# No staged table: a task without tables, such as an export, and a task whose
# every table is a config table run unstaged. Any other way to no staged table
# stops, so a keyed run never runs unstaged by surprise.
run_will_stage <- function(task, tables, found) {
  problem <- found$problem
  if (is.null(problem) && length(found$targets) == 0) {
    if (length(tables) == 0 || isTRUE(found$config_only)) {
      return(FALSE)
    }
    problem <- "none of its tables can be staged"
  }
  if (!is.null(problem)) {
    stop(
      "cs9: task ",
      task,
      " cannot stage its writes, because ",
      problem,
      ". Run it without a run_key to write its tables directly.",
      call. = FALSE
    )
  }
  return(TRUE)
}

# Starts the run of a task, before Task$run() builds the plans. Returns the run
# state, or NULL when the run stages nothing. The run then writes its tables
# directly, as it did before 26.10.14. A keyed run that stages nothing still
# keeps its date: see run_date_unstaged().
#
# A run stages only when it has a run_key. A scheduler passes one. An
# interactive run, a vignette and a run of a task that a scheduler does not yet
# start with a key pass NULL. NULL MUST NOT become a fresh key: norsyss.cs9
# reaches production with each cs9 release, and two of its tasks lose rows
# under staging until they are rewritten.
#
# A task without a table of its own also stages nothing.
#
# On PostgreSQL the run holds one connection for the whole run. It holds the
# lock of the task on that connection, so a second run of the same task cannot
# start until this one ends. PostgreSQL releases the lock when the connection
# closes, also when the process dies. On SQLite there is no lock.
run_begin <- function(task, tables, run_key) {
  if (is.null(run_key)) {
    return(NULL)
  }
  run_key <- run_check_key(run_key)
  found <- run_targets(tables)
  if (!run_will_stage(task, tables, found)) {
    config$run_today <- run_date_unstaged(task, run_key)
    return(NULL)
  }
  dbconfig <- found$dbconfig
  sqlite <- identical(toupper(dbconfig$driver), "SQLITE")
  state <- list(
    task = task,
    run_key = run_key,
    today = NULL,
    plan_id = NULL,
    first_plan = NULL,
    staged = names(found$targets),
    children = run_children_names(found$targets),
    pid = Sys.getpid(),
    conn = run_new_connection(dbconfig),
    schema = if (is.null(dbconfig$schema)) "" else dbconfig$schema,
    sqlite = sqlite,
    published = FALSE,
    publishing = FALSE
  )
  # Task$run() closes the connection when this function returns. Until then,
  # an error here closes it, so a run that cannot get the lock leaks none.
  started <- FALSE
  on.exit(
    if (!started) {
      state$conn$disconnect()
    },
    add = TRUE
  )
  con <- state$conn$autoconnection
  if (!sqlite) {
    run_lock_task(con, task)
  }
  run_store_create(con, state)
  row <- DBI::dbGetQuery(
    con,
    paste0(
      "SELECT run_date, published_datetime FROM ",
      run_store_ident(con, "cs9_run", state),
      " WHERE ",
      run_where_store(con, state)
    )
  )
  # An attempt of a published run does nothing, so it does not fence either.
  if (nrow(row) > 0 && !is.na(row$published_datetime[1])) {
    state$today <- as.Date(row$run_date[1])
    state$published <- TRUE
    started <- TRUE
    return(state)
  }
  run_ensure_staging(con, state, found$targets)
  run_finish_other_publishes(con, state, tables)
  run_fence(con, state, found$targets)
  state$publishing <- run_publish_started(con, state)
  if (nrow(row) == 0) {
    state$today <- run_clock_today()
    DBI::dbExecute(
      con,
      paste0(
        "INSERT INTO ",
        run_store_ident(con, "cs9_run", state),
        " (task, run_key, run_date) VALUES (",
        paste(
          run_q(con, c(task, run_key, as.character(state$today))),
          collapse = ", "
        ),
        ")"
      )
    )
  } else {
    state$today <- as.Date(row$run_date[1])
  }
  started <- TRUE
  return(state)
}

# The date of a keyed run that stages nothing: its task has no table, or only
# config tables. Such a run has no run database. Its row in cs9_run is in the
# config database, on the connection of config_log, which Task$run() writes
# to anyway. The first attempt inserts the row, and a later attempt reads it.
#
# The run takes no lock and creates no other bookkeeping table. Its plans run
# again on every attempt, and nothing marks its row as published.
#
# On a config database other than PostgreSQL or SQLite it stores nothing and
# returns NULL, so run_today() reads the clock, as before 26.10.19.
run_date_unstaged <- function(task, run_key) {
  conn <- config$tables$config_log$dbconnection
  if (!run_driver_supported(conn$config$driver)) {
    return(NULL)
  }
  state <- list(
    task = task,
    run_key = run_key,
    conn = conn,
    schema = if (is.null(conn$config$schema)) "" else conn$config$schema,
    sqlite = identical(toupper(conn$config$driver), "SQLITE")
  )
  con <- conn$autoconnection
  run_store_create(con, state, "cs9_run")
  ident <- run_store_ident(con, "cs9_run", state)
  # Two attempts that start at once keep one row.
  DBI::dbExecute(
    con,
    paste0(
      "INSERT INTO ",
      ident,
      " (task, run_key, run_date) VALUES (",
      paste(
        run_q(con, c(task, run_key, as.character(run_clock_today()))),
        collapse = ", "
      ),
      ") ON CONFLICT DO NOTHING"
    )
  )
  row <- DBI::dbGetQuery(
    con,
    paste0(
      "SELECT run_date FROM ",
      ident,
      " WHERE ",
      run_where_store(con, state)
    )
  )
  return(as.Date(row$run_date[1]))
}

run_new_connection <- function(dbconfig) {
  return(csdb::DBConnection_v9$new(
    driver = dbconfig$driver,
    server = dbconfig$server,
    port = dbconfig$port,
    db = dbconfig$db,
    schema = dbconfig$schema,
    user = dbconfig$user,
    password = dbconfig$password,
    trusted_connection = dbconfig$trusted_connection,
    sslmode = dbconfig$sslmode,
    role_create_table = dbconfig$role_create_table
  ))
}

# A second run of the task stops at once. It does not wait, because the first
# run can take hours. The scheduler retries later.
run_lock_task <- function(con, task) {
  got <- DBI::dbGetQuery(
    con,
    paste0(
      "SELECT CASE WHEN pg_try_advisory_lock(hashtext(",
      run_q(con, paste("cs9 task", task)),
      ")) THEN 1 ELSE 0 END AS got"
    )
  )$got
  # psqlODBC can return a boolean as the text "1", so the query returns 1 or 0.
  if (!identical(as.integer(got), 1L)) {
    stop(
      "cs9: another run of task ",
      task,
      " holds its lock. That run is ",
      "still running or publishing. Run the task again when it ends.",
      call. = FALSE
    )
  }
  return(invisible(NULL))
}

# Removes what other runs of this task left behind: staged rows, operations,
# done marks and run rows. Only a run that holds the lock of the task reaches
# this point, so no other run of the task is alive.
#
# A known limit, kept as it is: a task name can run with tables and without
# them, for example after its tables change. The config tables and the tables
# of the task can share one database and schema. A staged run of that task then
# removes the row of every other key, also of a key that ran without tables. A
# retry of that key gets a new date. See run_date_unstaged().
#
# A published run keeps its row in cs9_run, so a later attempt with its key
# still does nothing. Only the rows of other keys that are not published are
# removed. A published run has no staged row, operation or done mark left.
#
# On PostgreSQL a staging table can hold millions of rows of a dead run. When
# no row of it must stay, the fence empties it with TRUNCATE. Otherwise it
# deletes the dead rows in committed batches of at most
# run_publish_rows_per_batch rows. See run_truncate_if_dead().
run_fence <- function(con, state, targets) {
  published <- paste0(
    "SELECT run_key FROM ",
    run_store_ident(con, "cs9_run", state),
    " WHERE task = ",
    run_q(con, state$task),
    " AND published_datetime IS NOT NULL"
  )
  other <- paste0(
    "task = ",
    run_q(con, state$task),
    " AND run_key <> ",
    run_q(con, state$run_key),
    " AND run_key NOT IN (",
    published,
    ")"
  )
  # cs9_run goes last, because `other` reads it.
  for (name in rev(names(run_store_definitions))) {
    DBI::dbExecute(
      con,
      paste0(
        "DELETE FROM ",
        run_store_ident(con, name, state),
        " WHERE ",
        other
      )
    )
  }
  for (x in targets) {
    staging <- x$.__enclos_env__$private$staging()
    if (!run_staging_exists(con, staging)) {
      next
    }
    if (state$sqlite) {
      DBI::dbExecute(
        con,
        paste0(
          "DELETE FROM ",
          run_table_ident(con, staging),
          " WHERE ",
          run_fence_dead_where(con, state)
        )
      )
    } else if (!run_truncate_if_dead(con, state, staging)) {
      run_fence_dead_rows(con, state, staging, run_part_col(x))
    }
  }
  return(invisible(NULL))
}

# Gives each staging table of the run that exists its declared indexes. csdb
# adds a missing declared index when a table object first reaches its table.
# Until 26.10.18 that happened at the first staged row. The fence and the
# clear then ran without the index, and a run that only records operations
# never got it. A staging table that does not exist holds no row to read.
#
# On PostgreSQL a staging table from before 26.10.24 first gets cs9_stg_id in
# place, with its rows: see run_add_stg_id().
run_ensure_staging <- function(con, state, targets) {
  for (x in targets) {
    staging <- x$.__enclos_env__$private$staging()
    if (run_staging_exists(con, staging)) {
      if (!state$sqlite) {
        run_add_stg_id(con, state, staging)
      }
      staging$.__enclos_env__$private$lazy_creation_of_table()
    }
  }
  return(invisible(NULL))
}

# The partition column of a staged table, or NULL for a plain table.
run_part_col <- function(x) {
  if (inherits(x, "DBPartitionedTableExtended_v9")) {
    return(x$column_name_partition)
  }
  return(NULL)
}

run_staging_exists <- function(con, staging) {
  return(DBI::dbExistsTable(
    con,
    staging$table_name_short_for_mssql_fully_specified_for_postgres
  ))
}

# Ends a run: clears the state and closes the run connection, which releases
# the lock of the task.
run_end <- function(state) {
  config$run <- NULL
  config$planning <- FALSE
  if (!is.null(state)) {
    tryCatch(state$conn$disconnect(), error = function(e) invisible(NULL))
  }
  return(invisible(NULL))
}

# Prepares the plans of an attempt, after Task$run() built them. Returns a
# logical vector: TRUE for each plan that this attempt runs.
#
# A plan that an earlier attempt of the run marked as done is skipped. Plan 1
# runs on every attempt, because it can set state that later plans read. Each
# plan that runs first loses the rows and operations that it staged before.
run_prepare <- function(state, ids, targets) {
  con <- state$conn$autoconnection
  run_check_plan_set(con, state, ids)
  done <- DBI::dbGetQuery(
    con,
    paste0(
      "SELECT plan_id FROM ",
      run_store_ident(con, "cs9_run_plan_done", state),
      " WHERE ",
      run_where_store(con, state)
    )
  )$plan_id
  # Plan 1 and the last plan run on every attempt. A check in the last plan
  # therefore runs again after a publish that failed.
  keep <- setdiff(intersect(done, ids), c(ids[1], ids[length(ids)]))
  run_clear_plans(con, state, targets, keep)
  return(!ids %in% keep)
}

# The first attempt of a run stores the list of its plan ids, in plan order.
# Every later attempt MUST build the identical list. A plan that is new, gone,
# changed or moved stops the attempt before any plan runs, also when the
# changed plan never started.
run_check_plan_set <- function(con, state, ids) {
  stored <- DBI::dbGetQuery(
    con,
    paste0(
      "SELECT plan_position, plan_id FROM ",
      run_store_ident(con, "cs9_run_plan_list", state),
      " WHERE ",
      run_where_store(con, state),
      " ORDER BY plan_position"
    )
  )
  if (nrow(stored) == 0) {
    rows <- paste0(
      "(",
      run_q(con, state$task),
      ", ",
      run_q(con, state$run_key),
      ", ",
      seq_along(ids),
      ", ",
      run_q(con, ids),
      ")"
    )
    DBI::dbExecute(
      con,
      paste0(
        "INSERT INTO ",
        run_store_ident(con, "cs9_run_plan_list", state),
        " (task, run_key, plan_position, plan_id) VALUES ",
        paste(rows, collapse = ", ")
      )
    )
    return(invisible(NULL))
  }
  if (!identical(as.character(stored$plan_id), as.character(ids))) {
    stop(
      "cs9: the plan list changed between attempts of one run; a planner read ",
      "something other than its settings and published tables. Task ",
      state$task,
      ", run '",
      state$run_key,
      "': the first attempt built ",
      nrow(stored),
      " plans, this attempt built ",
      length(ids),
      ", and the lists differ in their plans or their order. ",
      "Start a new run with a new run_key.",
      call. = FALSE
    )
  }
  return(invisible(NULL))
}

# Removes every row of this run that belongs to a plan outside `keep`.
run_clear_plans <- function(con, state, targets, keep) {
  not_kept <- function(column) {
    if (length(keep) == 0) {
      return("1 = 1")
    }
    return(paste0(
      column,
      " NOT IN (",
      paste(run_q(con, keep), collapse = ", "),
      ")"
    ))
  }
  for (name in c("cs9_run_plan_done", "cs9_run_operation")) {
    DBI::dbExecute(
      con,
      paste0(
        "DELETE FROM ",
        run_store_ident(con, name, state),
        " WHERE ",
        run_where_store(con, state),
        " AND ",
        not_kept("plan_id")
      )
    )
  }
  for (x in targets) {
    staging <- x$.__enclos_env__$private$staging()
    if (run_staging_exists(con, staging)) {
      DBI::dbExecute(
        con,
        paste0(
          "DELETE FROM ",
          run_table_ident(con, staging),
          " WHERE ",
          run_where_run(con, state),
          " AND ",
          not_kept(run_qi(con, "cs9_plan"))
        )
      )
    }
  }
  return(invisible(NULL))
}

# The publish ----

# The most staged rows that one transaction of the publish moves. On
# 2026-10-16 PostgreSQL went down twice during a publish that moved about 25
# million staged rows in one transaction, and every connection dropped.
run_publish_rows_per_batch <- 200000L

# Publishes the run on the run connection. The statements are plain SQL, not a
# csdb load. On PostgreSQL the publish commits in steps, and each step is one
# transaction:
#   1. cs9_run_publish gets the list of the live tables that the publish
#      changes. From this commit on, the run is partly published.
#   2. For each staged table with operations: the operations, in one
#      transaction per live table. See run_publish_operations().
#   3. For each live table: batches of at most run_publish_rows_per_batch
#      staged rows. See run_publish_batch().
#   4. The done marks, the plan list and the list of step 1 are removed, and
#      the run is marked as published.
# A failure rolls back its own step only, so a reader can see a partly
# published run. The next attempt with the same key publishes the rest. See
# run_begin() and Task$run().
#
# On SQLite one transaction holds every step, as before 26.10.24, so a
# failure rolls back the whole publish. The database is a local file, and no
# server can drop the connection during a long transaction. Step 3 there
# moves all staged rows of a live table at once, with no id. A live column
# named rowid would hide the SQLite rowid.
#
# config_tables_last_updated gets one row per changed live table. When it is in
# the run database, step 4 writes it. Otherwise, as on SQLite, where each
# access is its own file, csdb writes it after step 4 commits, and a failure
# there is a warning.
run_publish <- function(state, tables) {
  targets <- run_targets(tables)$targets
  # One handle for the whole publish. autoconnection opens a new session when
  # the connection dropped, and that session holds no lock.
  con <- state$conn$autoconnection
  same_db <- run_config_in_run_database(con, state)
  # The shadow tables of the swapped tables. See R/run_swap.R.
  swaps <- run_swap_prepare(con, state, targets, run_publish_started(con, state))
  if (state$sqlite) {
    changed <- DBI::dbWithTransaction(
      con,
      run_publish_steps(con, state, targets, same_db, swaps)
    )
  } else {
    locked <- run_live_table_names(targets)
    run_lock_tables(con, locked)
    on.exit(run_unlock_tables(con, locked), add = TRUE)
    changed <- run_publish_steps(con, state, targets, same_db, swaps)
  }
  if (!same_db && length(changed) > 0) {
    tryCatch(
      update_config_tables_last_updated(table_name = changed),
      error = function(e) {
        warning(
          "cs9: the publish of task ",
          state$task,
          " committed, but recording ",
          "it in config_tables_last_updated failed: ",
          conditionMessage(e),
          call. = FALSE
        )
        return(invisible(NULL))
      }
    )
  }
  return(invisible(changed))
}

# Task$run() publishes through this function. The messages carry the clock
# time and the duration of the publish.
run_publish_timed <- function(state, tables) {
  p0 <- Sys.time()
  message(glue::glue(
    "Publishing run '{state$run_key}' of task {state$task} at {p0}"
  ))
  run_publish(state, tables)
  message(
    "Published in ",
    round(as.numeric(difftime(Sys.time(), p0, units = "mins")), 1),
    " mins"
  )
  return(invisible(NULL))
}

# The steps of the publish. Returns the names of the live tables that the
# publish changes, also the ones that an earlier attempt changed.
run_publish_steps <- function(con, state, targets, same_db, swaps) {
  work <- lapply(names(targets), function(name) {
    return(run_publish_work(con, state, name, targets[[name]], swaps))
  })
  changed <- run_publish_changed(con, state, work)
  for (w in work) {
    run_publish_table(con, state, w)
  }
  run_swap_analyze(con, state, swaps)
  run_swap_step(con, state, swaps, function() {
    return(run_publish_step(con, state, {
      run_swap_execute(con, state, swaps)
      run_publish_end(con, state, targets, same_db, changed)
    }))
  })
  return(changed)
}

# Runs `code` as one step of the publish. On PostgreSQL the step is a
# transaction of its own. On SQLite it runs in the open transaction of the
# whole publish.
run_publish_step <- function(con, state, code) {
  if (state$sqlite) {
    return(code)
  }
  return(DBI::dbWithTransaction(con, code))
}

# The lock of each live table that the publish can write: each plain table and
# each partition. The run connection, which also holds the lock of the task,
# holds them for the whole publish. Two tasks that publish to one live table
# therefore do not interleave their steps, also when one stages the
# partitioned table and the other stages one of its partitions as a table.
# Before 26.10.24 the publish held one lock per staged table for its one
# transaction. The sorted order keeps two publishes from waiting on each
# other.
run_lock_tables <- function(con, table_names) {
  for (name in sort(table_names)) {
    # pg_advisory_lock() returns void, which odbc cannot read, so the query
    # selects a constant from it.
    DBI::dbGetQuery(
      con,
      paste0(
        "SELECT 1 AS got FROM pg_advisory_lock(",
        run_table_lock_key(con, name),
        ")"
      )
    )
  }
  return(invisible(NULL))
}

# Releases the locks of run_lock_tables(), also after an error. A connection
# that dropped holds no lock, and an error here would hide the error of the
# publish, so an error here is ignored.
#
# A connection that dropped gets no unlock SQL at all. PostgreSQL releases
# every session-level advisory lock of a session when the session ends, so
# there is nothing to release. After a failed statement, a second statement
# on that connection crashes R with a segfault in odbc, and tryCatch() cannot
# catch it: see csdb::csdb_connection_is_alive(). For the same reason the
# loop stops at the first unlock that fails.
run_unlock_tables <- function(con, table_names) {
  if (!csdb::csdb_connection_is_alive(con)) {
    return(invisible(NULL))
  }
  for (name in table_names) {
    ok <- tryCatch(
      {
        DBI::dbGetQuery(
          con,
          paste0(
            "SELECT CASE WHEN pg_advisory_unlock(",
            run_table_lock_key(con, name),
            ") THEN 1 ELSE 0 END AS got"
          )
        )
        TRUE
      },
      error = function(e) FALSE
    )
    if (!ok) {
      break
    }
  }
  return(invisible(NULL))
}

# The names of the live tables of `targets`: see run_live_parts().
run_live_table_names <- function(targets) {
  out <- character()
  for (x in targets) {
    for (live in run_live_parts(x)) {
      out <- c(out, live$table$table_name)
    }
  }
  return(unique(out))
}

run_table_lock_key <- function(con, name) {
  return(paste0("hashtext(", run_q(con, paste("cs9 table", name)), ")"))
}

# Finishes the publish of each other run of this task that committed a part of
# its publish. Every plan of such a run is done, so only its staged rows and
# its operations are left. run_fence() would otherwise remove them, and the
# live tables would keep a part of that run. Only a run that holds the lock of
# the task reaches this point.
run_finish_other_publishes <- function(con, state, tables) {
  keys <- DBI::dbGetQuery(
    con,
    paste0(
      "SELECT DISTINCT run_key FROM ",
      run_store_ident(con, "cs9_run_publish", state),
      " WHERE task = ",
      run_q(con, state$task),
      " AND run_key <> ",
      run_q(con, state$run_key),
      " ORDER BY run_key"
    )
  )$run_key
  for (key in keys) {
    other <- state
    other$run_key <- key
    message(glue::glue(
      "Run '{key}' of task {state$task} is partly published. ",
      "Run '{state$run_key}' publishes the rest of it first."
    ))
    run_publish_timed(other, tables)
  }
  return(invisible(NULL))
}

# Did an earlier attempt commit step 1 of the publish of this run?
run_publish_started <- function(con, state) {
  n <- DBI::dbGetQuery(
    con,
    paste0(
      "SELECT COUNT(*) AS n FROM ",
      run_store_ident(con, "cs9_run_publish", state),
      " WHERE ",
      run_where_store(con, state)
    )
  )$n
  return(as.numeric(n) > 0)
}

# Step 1: the live tables that the publish changes, in cs9_run_publish. An
# attempt that resumes the publish reads them back. The steps that committed
# left no operation and no staged row to find those tables by.
run_publish_changed <- function(con, state, work) {
  ident <- run_store_ident(con, "cs9_run_publish", state)
  stored <- DBI::dbGetQuery(
    con,
    paste0(
      "SELECT table_name FROM ",
      ident,
      " WHERE ",
      run_where_store(con, state),
      " ORDER BY table_position"
    )
  )
  if (nrow(stored) > 0) {
    return(as.character(stored$table_name))
  }
  changed <- unlist(lapply(work, function(w) {
    return(vapply(w$parts, function(p) p$live$table$table_name, character(1)))
  }))
  if (length(changed) == 0) {
    return(character())
  }
  rows <- paste0(
    "(",
    run_q(con, state$task),
    ", ",
    run_q(con, state$run_key),
    ", ",
    seq_along(changed),
    ", ",
    run_q(con, changed),
    ")"
  )
  # One statement, so one transaction on PostgreSQL.
  DBI::dbExecute(
    con,
    paste0(
      "INSERT INTO ",
      ident,
      " (task, run_key, table_position, table_name) VALUES ",
      paste(rows, collapse = ", ")
    )
  )
  return(changed)
}

# Step 4: removes the done marks, the plan list, the list of step 1, and the
# operations and staged rows that are left. Then it marks the run as
# published, and writes config_tables_last_updated when that table is in the
# run database.
run_publish_end <- function(con, state, targets, same_db, changed) {
  run_clear_plans(con, state, targets, keep = character())
  for (name in c("cs9_run_plan_list", "cs9_run_publish")) {
    DBI::dbExecute(
      con,
      paste0(
        "DELETE FROM ",
        run_store_ident(con, name, state),
        " WHERE ",
        run_where_store(con, state)
      )
    )
  }
  DBI::dbExecute(
    con,
    paste0(
      "UPDATE ",
      run_store_ident(con, "cs9_run", state),
      " SET published_datetime = ",
      run_q(con, cstime::now_c()),
      " WHERE ",
      run_where_store(con, state)
    )
  )
  if (same_db && length(changed) > 0) {
    run_last_updated_sql(con, changed)
  }
  return(invisible(NULL))
}

# Is config_tables_last_updated in the run database, and does it exist?
run_config_in_run_database <- function(con, state) {
  tab <- config$tables$config_tables_last_updated
  if (is.null(tab) || is.null(config$dbconfigs$config)) {
    return(FALSE)
  }
  if (
    run_database_id(config$dbconfigs$config) !=
      run_database_id(state$conn$config)
  ) {
    return(FALSE)
  }
  return(DBI::dbExistsTable(
    con,
    tab$table_name_short_for_mssql_fully_specified_for_postgres
  ))
}

run_last_updated_sql <- function(con, table_names) {
  tab <- run_table_ident(con, config$tables$config_tables_last_updated)
  table_names <- unique(table_names)
  DBI::dbExecute(
    con,
    paste0(
      "DELETE FROM ",
      tab,
      " WHERE table_name IN (",
      paste(run_q(con, table_names), collapse = ", "),
      ")"
    )
  )
  now <- cstime::now_c()
  rows <- paste0(
    "(",
    run_q(con, table_names),
    ", ",
    run_q(con, substr(now, 1, 10)),
    ", ",
    run_q(con, now),
    ")"
  )
  DBI::dbExecute(
    con,
    paste0(
      "INSERT INTO ",
      tab,
      " (table_name, date, datetime) VALUES ",
      paste(rows, collapse = ", ")
    )
  )
  return(invisible(NULL))
}

# The live tables of one staged table: one for a plain table, one per partition
# for a partitioned table. `part` is the partition tag, or NULL.
run_live_parts <- function(x) {
  if (inherits(x, "DBPartitionedTableExtended_v9")) {
    return(lapply(names(x$tables), function(p) {
      return(list(table = x$tables[[p]], part = p))
    }))
  }
  return(list(list(table = x, part = NULL)))
}

# The work of the publish of one staged table: its operations, and each live
# table that it changes. Each live table comes with the summary of its staged
# rows. A live table changes when the staged table has operations, or when
# the live table has staged rows. Step 3 moves the rows of a swapped table into
# the shadow tables of `swaps`: see run_swap_dest().
run_publish_work <- function(con, state, name, x, swaps) {
  staging <- x$.__enclos_env__$private$staging()
  part_col <- run_part_col(x)
  ops <- DBI::dbGetQuery(
    con,
    paste0(
      "SELECT DISTINCT operation, sql_condition FROM ",
      run_store_ident(con, "cs9_run_operation", state),
      " WHERE ",
      run_where_store(con, state),
      " AND table_name = ",
      run_q(con, name)
    )
  )
  swap <- "swap" %in% ops$operation
  staged <- run_staged_summary(con, state, staging, part_col)
  parts <- list()
  for (live in run_live_parts(x)) {
    rows <- if (is.null(live$part)) {
      staged
    } else {
      staged[staged$part == live$part, , drop = FALSE]
    }
    if (nrow(ops) > 0 || nrow(rows) > 0) {
      parts[[length(parts) + 1L]] <- list(
        live = live,
        rows = rows,
        dest = run_swap_dest(swaps, name, live, swap)
      )
    }
  }
  return(list(
    name = name,
    staging = staging,
    part_col = part_col,
    ops = ops,
    swap = swap,
    parts = parts
  ))
}

# Publishes one staged table: step 2, then step 3 for each of its live tables.
# A swapped table has no step 2. Its operations stay recorded until step 4.
run_publish_table <- function(con, state, w) {
  if (nrow(w$ops) > 0 && !w$swap) {
    run_publish_operations(con, state, w)
  }
  for (p in w$parts) {
    run_publish_rows(con, state, p$dest, w$staging, w$part_col, p$rows)
  }
  return(invisible(NULL))
}

# The staged rows of this run in one staging table: one row per partition and
# cs9_upsert, with the count.
run_staged_summary <- function(con, state, staging, part_col) {
  if (!run_staging_exists(con, staging)) {
    return(data.frame(part = character(), upsert = integer(), n = numeric()))
  }
  # PostgreSQL refuses a constant in GROUP BY, so a plain table groups by
  # cs9_upsert alone.
  group <- paste(run_qi(con, c(part_col, "cs9_upsert")), collapse = ", ")
  out <- DBI::dbGetQuery(
    con,
    paste0(
      "SELECT ",
      group,
      ", COUNT(*) AS n FROM ",
      run_table_ident(con, staging),
      " WHERE ",
      run_where_run(con, state),
      " GROUP BY ",
      group
    )
  )
  part <- rep(NA_character_, nrow(out))
  if (!is.null(part_col)) {
    part <- as.character(out[[part_col]])
  }
  return(data.frame(
    part = part,
    upsert = as.numeric(out$cs9_upsert),
    n = as.numeric(out$n)
  ))
}

# The most operations in the OR list of one DELETE. A run can record one
# operation per plan, and on 2026-10-14 a run recorded 705. The limit keeps
# each statement short. 705 operations give 2 deletes per live table. SQLite
# stops at an expression depth of 1000, and an OR list of 1001 operations
# exceeds it.
run_publish_operations_per_delete <- 500L

# The WHERE clauses of the deletes that run the operations on one live table:
# one per run_publish_operations_per_delete operations. An empty operation
# removes every row, so it gives one clause "", a DELETE with no WHERE.
#
# Every operation deletes rows from the live table, and each one runs before
# any insert. A delete leaves each row it keeps unchanged, so the deletes in
# sequence remove each row that matches at least one predicate. One DELETE with
# the predicates joined by OR removes the same rows.
#
# This holds only while each condition tests the row itself. A condition of
# drop_rows_where() or keep_rows_where() MUST NOT read the same table through
# a subquery. Every condition of a run reads the live table as it stood before
# the publish. Before 26.10.18 such a condition was already undefined.
# Parallel plans record the operations, and SELECT DISTINCT returns them in no
# fixed order.
run_operations_where <- function(ops) {
  # A "swap" operation has no predicate. See R/run_swap.R.
  ops <- ops[ops$operation != "swap", , drop = FALSE]
  if (nrow(ops) == 0) {
    return(character())
  }
  if (any(ops$operation == "empty")) {
    return("")
  }
  predicates <- vapply(
    seq_len(nrow(ops)),
    function(i) {
      return(run_operation_predicate(ops$operation[i], ops$sql_condition[i]))
    },
    character(1)
  )
  chunk <- ceiling(seq_along(predicates) / run_publish_operations_per_delete)
  return(vapply(
    split(predicates, chunk),
    function(p) {
      return(paste0(" WHERE ", paste0("(", p, ")", collapse = " OR ")))
    },
    character(1),
    USE.NAMES = FALSE
  ))
}

# Step 2 for one staged table: its operations, in one transaction per live
# table. The transaction of the last live table also deletes the operations
# from cs9_run_operation.
#
# A resume that finds the operations still recorded runs them again on every
# live table of the staged table. That is safe, because step 2 of a staged
# table ends before the first batch of that table. While an operation is
# recorded, no row of this run is in those live tables. A second run of the
# operation therefore deletes no row that this run published. After the delete
# of the operations, a later attempt never runs them again.
run_publish_operations <- function(con, state, w) {
  last <- length(w$parts)
  for (i in seq_len(last)) {
    run_publish_step(con, state, {
      run_publish_part_operations(
        con,
        w$parts[[i]]$live,
        w$ops,
        truncate = !state$sqlite
      )
      if (i == last) {
        run_delete_operations(con, state, w$name)
      }
    })
  }
  if (last == 0) {
    run_publish_step(con, state, run_delete_operations(con, state, w$name))
  }
  return(invisible(NULL))
}

run_delete_operations <- function(con, state, name) {
  DBI::dbExecute(
    con,
    paste0(
      "DELETE FROM ",
      run_store_ident(con, "cs9_run_operation", state),
      " WHERE ",
      run_where_store(con, state),
      " AND table_name = ",
      run_q(con, name)
    )
  )
  return(invisible(NULL))
}

# The statements that run the operations on one live table. With `truncate`,
# an operation that removes every row, as drop_all_rows() records it, is a
# TRUNCATE of the live table. Every other operation is a DELETE. SQLite has
# no TRUNCATE.
run_publish_part_operations <- function(con, live, ops, truncate = FALSE) {
  target <- run_table_ident(con, live$table)
  wheres <- run_operations_where(ops)
  if (truncate && identical(wheres, "")) {
    DBI::dbExecute(con, paste0("TRUNCATE TABLE ", target))
    return(invisible(NULL))
  }
  for (where in wheres) {
    DBI::dbExecute(con, paste0("DELETE FROM ", target, where))
  }
  return(invisible(NULL))
}

# Step 3 for one live table: its staged rows, in batches of at most
# run_publish_rows_per_batch rows. `rows` is the summary of the staged rows of
# the live table at the start of this attempt. Each batch before the last
# moves exactly run_publish_rows_per_batch rows, and the last batch moves the
# rest. SQLite has one batch.
run_publish_rows <- function(con, state, live, staging, part_col, rows) {
  if (nrow(rows) == 0) {
    return(invisible(NULL))
  }
  batches <- if (state$sqlite) {
    1
  } else {
    ceiling(sum(as.numeric(rows$n)) / run_publish_rows_per_batch)
  }
  upsert <- any(as.numeric(rows$upsert) == 1)
  for (b in seq_len(batches)) {
    run_publish_batch(con, state, live, staging, part_col, upsert = upsert)
  }
  return(invisible(NULL))
}

# One batch of the staged rows of one live table, in one step. The step
# deletes the live rows that the upserts of the batch replace, inserts the
# batch, and deletes the batch from staging. Returns the number of staged rows
# that the batch moved.
#
# The batch is the staged rows of this run in the live table with the lowest
# ids, at most run_publish_rows_per_batch of them. Each earlier batch deleted
# its rows from staging. The next batch therefore starts at the lowest id that
# is still staged, also the first batch of a resumed publish. The three
# statements select the rows up to the last id of the batch.
#
# Two staged rows of one run never share a live key. The staging key holds the
# live key, and a second write of a key stops the run: see
# run_stop_same_row(). A batch therefore never splits two rows that a publish
# in one batch treats together.
run_publish_batch <- function(con, state, live, staging, part_col, upsert) {
  if (state$sqlite) {
    return(run_batch_move(con, state, live, staging, part_col, upsert, NULL))
  }
  return(run_publish_step(con, state, {
    last <- DBI::dbGetQuery(
      con,
      run_batch_last_sql(con, state, live, staging, part_col)
    )$last_id
    if (is.na(last)) {
      0
    } else {
      run_batch_move(con, state, live, staging, part_col, upsert, last)
    }
  }))
}

# The three statements of one batch, for the staged rows up to the id `last`.
# With `last` NULL, as on SQLite, the batch is every staged row of the live
# table, as the publish of 26.10.23 moved them.
run_batch_move <- function(con, state, live, staging, part_col, upsert, last) {
  bound <- function(prefix) {
    if (is.null(last)) {
      return("")
    }
    return(paste0(" AND ", run_stg_id(con, prefix), " <= ", last))
  }
  where <- paste0(
    run_part_where(con, state, part_col, live$part, "stg."),
    bound("stg.")
  )
  target <- run_table_ident(con, live$table)
  if (upsert) {
    bare <- run_qi(con, live$table$table_name)
    match <- paste0(
      "stg.",
      run_qi(con, live$table$keys),
      " = ",
      bare,
      ".",
      run_qi(con, live$table$keys),
      collapse = " AND "
    )
    DBI::dbExecute(
      con,
      paste0(
        "DELETE FROM ",
        target,
        " WHERE EXISTS (SELECT 1 FROM ",
        run_table_ident(con, staging),
        " AS stg WHERE ",
        where,
        " AND stg.",
        run_qi(con, "cs9_upsert"),
        " = 1 AND ",
        match,
        ")"
      )
    )
  }
  columns <- run_qi(con, names(live$table$field_types))
  DBI::dbExecute(
    con,
    paste0(
      "INSERT INTO ",
      target,
      " (",
      paste(columns, collapse = ", "),
      ") SELECT ",
      paste0("stg.", columns, collapse = ", "),
      " FROM ",
      run_table_ident(con, staging),
      " AS stg WHERE ",
      where
    )
  )
  moved <- DBI::dbExecute(
    con,
    paste0(
      "DELETE FROM ",
      run_table_ident(con, staging),
      " WHERE ",
      run_part_where(con, state, part_col, live$part, ""),
      bound("")
    )
  )
  return(moved)
}

# The last id of the next batch: the largest of the lowest
# run_publish_rows_per_batch ids of the staged rows of this run in one live
# table. NULL when no row is staged. The index cs9_run of the staging table
# serves the read. The id comes back as text, so a bigint needs no bit64.
run_batch_last_sql <- function(con, state, live, staging, part_col) {
  id <- run_stg_id(con)
  return(paste0(
    "SELECT CAST(MAX(b.cs9_id) AS VARCHAR(20)) AS last_id FROM (SELECT ",
    id,
    " AS cs9_id FROM ",
    run_table_ident(con, staging),
    " WHERE ",
    run_part_where(con, state, part_col, live$part, ""),
    " ORDER BY ",
    id,
    " LIMIT ",
    as.integer(run_publish_rows_per_batch),
    ") AS b"
  ))
}

# The staged rows of this run in one live table: for a partitioned table, the
# rows of its partition.
run_part_where <- function(con, state, part_col, part, prefix) {
  where <- run_where_run(con, state, prefix = prefix)
  if (is.null(part_col)) {
    return(where)
  }
  return(paste0(
    where,
    " AND ",
    prefix,
    run_qi(con, part_col),
    " = ",
    run_q(con, part)
  ))
}
