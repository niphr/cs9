# The swap publish. swap_from_tbl() records the operation "swap" and stages
# its rows as insert_from_tbl() does. At the publish, step 3 moves the staged
# rows of a swapped table into one shadow table per live table, and step 4
# swaps every live table of the run for its shadow, in one transaction. A
# reader therefore sees the old rows of every swapped table until step 4
# commits, and exactly the staged rows after it.
#
# A swapped table MUST get no other write in the same run. The live table
# keeps its rows until the swap, so a staged write of another kind would have
# no live rows to change. See run_swap_check_mixed().

# The shadow name: the live name and "_cs9swp". A partitioned table has one
# shadow table for each partition table.
run_shadow_name <- function(live_name) {
  return(run_suffixed_name(live_name, "_cs9swp"))
}

# The start of swap_from_tbl(), before any write: the run check, the check of
# mixed writes and the recorded operation. Outside a task run with a run_key,
# or for a table outside the task's tables, it stops and writes nothing. It
# calls run_stage_operation() directly, so it creates no live table.
run_swap_stage <- function(staging, dbconnection, live_name) {
  if (!run_stages(live_name)) {
    stop(
      "cs9: swap_from_tbl() works only in a task run with a run_key, for a ",
      "table in the task's tables. ",
      live_name,
      " is not staged here, so nothing is written.",
      call. = FALSE
    )
  }
  run_swap_check_mixed(dbconnection, staging, live_name, swap = TRUE)
  return(run_stage_operation(staging, dbconnection, live_name, "swap"))
}

# In one run, a table with a "swap" operation accepts only swap_from_tbl().
# With `swap` TRUE, as swap_from_tbl() calls it, it stops when the table has
# another operation, or staged rows and no "swap" operation, in this run.
# swap_from_tbl() records its operation before it stages its rows, so staged
# rows without a "swap" operation come from another write. With `swap` FALSE,
# as every other staged write calls it, it stops when the table has a "swap"
# operation in this run. The callers run it before they create a live table.
run_swap_check_mixed <- function(dbconnection, staging, live_name, swap) {
  state <- config$run
  con <- dbconnection$autoconnection
  ops <- DBI::dbGetQuery(
    con,
    paste0(
      "SELECT DISTINCT operation FROM ",
      run_store_ident(con, "cs9_run_operation"),
      " WHERE ",
      run_where_store(con, state),
      " AND table_name = ",
      run_q(con, live_name)
    )
  )$operation
  mixed <- if (swap) {
    any(ops != "swap") ||
      (!"swap" %in% ops && run_swap_has_staged_rows(con, staging))
  } else {
    "swap" %in% ops
  }
  if (mixed) {
    stop(
      "cs9: ",
      live_name,
      " gets swap_from_tbl() and another write in run '",
      state$run_key,
      "' of task ",
      state$task,
      ". A table that swap_from_tbl() writes MUST get no other write in the ",
      "same run.",
      call. = FALSE
    )
  }
  return(invisible(NULL))
}

# Has this run staged a row in `staging`?
run_swap_has_staged_rows <- function(con, staging) {
  if (!staging$table_exists()) {
    return(FALSE)
  }
  got <- DBI::dbGetQuery(
    con,
    paste0(
      "SELECT 1 AS got FROM ",
      run_table_ident(con, staging),
      " WHERE ",
      run_where_run(con),
      " LIMIT 1"
    )
  )
  return(nrow(got) > 0)
}

# The shadow tables of the publish, before step 1. Returns a list named by the
# staged tables of `targets` with a "swap" operation in this run. Each element
# holds one pair per live table: the live table, its shadow and the partition
# tag, or NULL for a plain table. The list is empty when no table swaps.
#
# The shadow has the live table's definition and the run connection. csdb
# creates it under role_create_table, as it creates a live table. A fresh
# publish drops each shadow and creates it again, so a shadow that a dead
# attempt left behind brings no row into this run. A publish that resumes
# after step 1 keeps the shadows and their rows. Each one MUST then exist with
# the live column names, or the publish stops.
#
# The caller runs this before the SQLite publish opens its transaction.
run_swap_prepare <- function(con, state, targets, resuming) {
  swapped <- DBI::dbGetQuery(
    con,
    paste0(
      "SELECT DISTINCT table_name FROM ",
      run_store_ident(con, "cs9_run_operation", state),
      " WHERE ",
      run_where_store(con, state),
      " AND operation = 'swap'"
    )
  )$table_name
  out <- list()
  for (name in intersect(names(targets), swapped)) {
    pairs <- lapply(run_live_parts(targets[[name]]), function(live) {
      return(list(
        live = live$table,
        shadow = run_new_shadow_table(live$table, state),
        part = live$part
      ))
    })
    for (pair in pairs) {
      if (resuming) {
        run_swap_check_shadow(con, state, pair$shadow)
      } else {
        pair$shadow$remove_table()
        pair$shadow$create_table()
      }
    }
    out[[name]] <- pairs
  }
  return(out)
}

# The shadow table of one live table: the live definition, blank validators
# as the staging table has, and the run connection.
run_new_shadow_table <- function(live, state) {
  return(csdb::DBTable_v9$new(
    dbconfig = live$dbconfig,
    table_name = run_shadow_name(live$table_name),
    field_types = live$field_types,
    keys = live$keys,
    indexes = live$indexes,
    validator_field_types = csdb::validator_field_types_blank,
    validator_field_contents = csdb::validator_field_contents_blank,
    dbconnection = state$conn
  ))
}

# A resumed publish needs the shadow that the earlier attempt filled. It
# compares the column names only.
run_swap_check_shadow <- function(con, state, shadow) {
  ident <- shadow$table_name_short_for_mssql_fully_specified_for_postgres
  ok <- DBI::dbExistsTable(con, ident) &&
    identical(DBI::dbListFields(con, ident), names(shadow$field_types))
  if (!ok) {
    stop(
      "cs9: the publish of run '",
      state$run_key,
      "' of task ",
      state$task,
      " resumes, but its shadow table ",
      shadow$table_name,
      " is missing or has other columns. Remove the rows of run '",
      state$run_key,
      "' from cs9_run_publish, and start a new run with a new run_key.",
      call. = FALSE
    )
  }
  return(invisible(NULL))
}

# The destination of the staged rows of one live table in step 3: the shadow
# of a swapped table, else the live table. `live` and the result have the
# shape of run_live_parts().
run_swap_dest <- function(swaps, name, live, swap) {
  if (!swap) {
    return(live)
  }
  for (pair in swaps[[name]]) {
    if (identical(pair$part, live$part)) {
      return(list(table = pair$shadow, part = live$part))
    }
  }
  stop(
    "cs9: the publish found no shadow table for ",
    live$table$table_name,
    ".",
    call. = FALSE
  )
}

# Step 4 on PostgreSQL waits at most this many seconds for a lock.
run_swap_lock_timeout_seconds <- 5L
# Step 4 on PostgreSQL runs at most this many times.
run_swap_tries <- 10L
# The seconds between two tries of step 4.
run_swap_wait_seconds <- 30

# The error text of PostgreSQL for a lock timeout and a deadlock. Step 4
# runs again only after one of these errors.
run_swap_retry_pattern <- paste(
  "canceling statement due to lock timeout",
  "could not obtain lock on",
  "deadlock detected",
  sep = "|"
)

# Step 4 of the publish, before run_publish_end(): the swap of every pair of
# every swapped table. The caller runs it inside run_publish_step(), so every
# pair is in one transaction. On SQLite that is the transaction of the whole
# publish. The statements drop the old live tables. On PostgreSQL the
# statements of run_swap_sql_pg() run.
run_swap_execute <- function(con, state, swaps) {
  if (state$sqlite) {
    for (pairs in swaps) {
      for (pair in pairs) {
        run_swap_pair(con, pair)
      }
    }
    return(invisible(NULL))
  }
  sql <- run_swap_sql_pg(con, state, swaps)
  for (i in seq_along(sql)) {
    if (identical(names(sql)[i], "acl")) {
      run_swap_check_acl(con, state, sql[[i]])
    } else {
      DBI::dbExecute(con, sql[[i]])
    }
  }
  return(invisible(NULL))
}

# The statements of csdb::swap_table_sql() for one live table and its shadow.
run_swap_pair <- function(con, pair) {
  for (sql in csdb::swap_table_sql(con, pair$live, pair$shadow)) {
    DBI::dbExecute(con, sql)
  }
  return(invisible(NULL))
}

# The statements of step 4 on PostgreSQL before run_publish_end(), in order:
#   1. SET LOCAL lock_timeout
#   2. SET LOCAL ROLE role_create_table, as run_set_local_creator() does, when
#      the run has that role
#   3. one LOCK TABLE of every live table that exists, sorted by its quoted
#      name, so two publishes take their locks in the same order
#   4. the ACL query, named "acl"
#   5. the statements of csdb::swap_table_sql() for every pair
#   6. RESET ROLE
# A partition table that was never created has no table to lock. The vector
# is empty when no table swaps.
run_swap_sql_pg <- function(con, state, swaps) {
  pairs <- unlist(unname(swaps), recursive = FALSE)
  if (length(pairs) == 0) {
    return(character())
  }
  sql <- paste0(
    "SET LOCAL lock_timeout = '",
    run_swap_lock_timeout_seconds,
    "s'"
  )
  role <- state$conn$config$role_create_table
  if (!is.null(role) && !is.na(role) && role != "x") {
    sql <- c(sql, paste0("SET LOCAL ROLE ", run_qi(con, role)))
  }
  existing <- Filter(
    function(pair) {
      return(run_swap_live_exists(con, pair$live))
    },
    pairs
  )
  if (length(existing) > 0) {
    live <- run_swap_ident(con, existing, "live")
    sql <- c(
      sql,
      paste0(
        "LOCK TABLE ",
        paste(sort(live, method = "radix"), collapse = ", "),
        " IN ACCESS EXCLUSIVE MODE"
      ),
      acl = run_swap_acl_sql(con, existing)
    )
  }
  for (pair in pairs) {
    sql <- c(sql, csdb::swap_table_sql(con, pair$live, pair$shadow))
  }
  return(c(sql, "RESET ROLE"))
}

# Does the live table of a pair exist?
run_swap_live_exists <- function(con, live) {
  return(DBI::dbExistsTable(
    con,
    live$table_name_short_for_mssql_fully_specified_for_postgres
  ))
}

# The quoted schema-qualified names of the `which` table of each pair.
run_swap_ident <- function(con, pairs, which) {
  return(vapply(
    pairs,
    function(pair) {
      tab <- pair[[which]]
      return(run_qi(
        con,
        tab$table_name_short_for_mssql_fully_specified_for_postgres
      ))
    },
    character(1)
  ))
}

# The live tables of `pairs` that hold a privilege that their shadow lacks.
# A table with no explicit grant holds the default privileges of its owner,
# acldefault('r', relowner). A live privilege is covered by a shadow
# privilege with the same grantee and privilege type. A live privilege WITH
# GRANT OPTION is covered only when the shadow privilege also has the grant
# option. A live table that the query returns would lose a privilege at the
# swap.
run_swap_acl_sql <- function(con, pairs) {
  live <- run_swap_ident(con, pairs, "live")
  shadow <- run_swap_ident(con, pairs, "shadow")
  acl <- function(cls, a, side) {
    return(paste0(
      "pg_class ",
      cls,
      ", aclexplode(COALESCE(",
      cls,
      ".relacl, acldefault('r', ",
      cls,
      ".relowner))) ",
      a,
      " WHERE ",
      cls,
      ".oid = to_regclass(p.",
      side,
      ")"
    ))
  }
  return(paste0(
    "SELECT p.live_table FROM (VALUES ",
    paste0(
      "(",
      DBI::dbQuoteString(con, live),
      ", ",
      DBI::dbQuoteString(con, shadow),
      ")",
      collapse = ", "
    ),
    ") AS p(live_table, shadow_table) WHERE EXISTS (SELECT 1 FROM ",
    acl("lc", "l", "live_table"),
    " AND NOT EXISTS (SELECT 1 FROM ",
    acl("sc", "s", "shadow_table"),
    " AND s.grantee = l.grantee AND s.privilege_type = l.privilege_type",
    " AND (s.is_grantable OR NOT l.is_grantable))) ORDER BY p.live_table"
  ))
}

# Runs the ACL query `sql`, and stops when a live table holds a privilege
# that its shadow lacks. The retry does not run step 4 again after this stop.
# A person fixes the default privileges of role_create_table, with ALTER
# DEFAULT PRIVILEGES, so that a new table gets the grants of the live table.
run_swap_check_acl <- function(con, state, sql) {
  lost <- DBI::dbGetQuery(con, sql)$live_table
  if (length(lost) > 0) {
    stop(
      "cs9: the publish of run '",
      state$run_key,
      "' of task ",
      state$task,
      " stops before the swap. These live tables hold a privilege that ",
      "their shadow table lacks: ",
      paste(lost, collapse = ", "),
      ". Give role_create_table default privileges that match, with ALTER ",
      "DEFAULT PRIVILEGES, and publish again.",
      call. = FALSE
    )
  }
  return(invisible(NULL))
}

# ANALYZE of each shadow table on PostgreSQL, after step 3 fills it and
# before step 4, so that the statistics of the new live table are right.
# Nothing runs on SQLite.
run_swap_analyze <- function(con, state, swaps) {
  if (state$sqlite) {
    return(invisible(NULL))
  }
  for (pairs in swaps) {
    for (pair in pairs) {
      run_as_creator(
        con,
        state,
        paste0("ANALYZE ", run_swap_ident(con, list(pair), "shadow"))
      )
    }
  }
  return(invisible(NULL))
}

# Runs step 4, `fn`. On PostgreSQL, when at least one table swaps, a lock
# timeout or a deadlock runs it again, at most run_swap_tries times in all,
# with run_swap_wait_seconds between two tries. A dropped connection or any
# other error stops at once. On SQLite, and in a publish with no swap, step 4
# runs once, as it did before the swap publish.
run_swap_step <- function(con, state, swaps, fn) {
  no_swap <- length(unlist(unname(swaps), recursive = FALSE)) == 0
  if (state$sqlite || no_swap) {
    return(fn())
  }
  return(run_swap_retry(fn, con))
}

run_swap_retry <- function(fn, con) {
  for (try in seq_len(run_swap_tries)) {
    out <- tryCatch(list(value = fn()), error = function(e) e)
    if (!inherits(out, "error")) {
      return(out$value)
    }
    if (!grepl(run_swap_retry_pattern, conditionMessage(out))) {
      stop(out)
    }
    if (try == run_swap_tries || !csdb::csdb_connection_is_alive(con)) {
      stop(
        "cs9: step 4 of the publish stopped after ",
        try,
        ngettext(try, " try: ", " tries: "),
        conditionMessage(out),
        call. = FALSE
      )
    }
    run_swap_wait(run_swap_wait_seconds)
  }
  return(invisible(NULL))
}

# A wrapper of Sys.sleep(), so that a test can replace it.
run_swap_wait <- function(seconds) {
  Sys.sleep(seconds)
  return(invisible(NULL))
}
