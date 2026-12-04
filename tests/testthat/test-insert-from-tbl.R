# DBTableExtended_v9$insert_from_tbl() copies the rows of a lazy table with
# one INSERT INTO ... SELECT. Outside a task run it writes the live table.
# Inside a run it writes the staging table, and the publish moves the rows.

# Writes the source table ift_src, with 3 rows of the live columns of the
# plain output table, into the anon SQLite file. The source and the output
# table are then in one database, as insert_from_tbl() needs.
seed_ift_source <- function() {
  con <- DBI::dbConnect(RSQLite::SQLite(), config$dbconfigs$anon$db)
  on.exit(DBI::dbDisconnect(con), add = TRUE)
  DBI::dbWriteTable(
    con,
    "ift_src",
    data.frame(x = paste0("src-", 1:3), part = c("p1", "p2", "p3"), n = 1:3),
    overwrite = TRUE
  )
  return(invisible(NULL))
}

# The lazy source table, on the connection of `out`.
ift_source <- function(out) {
  return(dplyr::tbl(out$dbconnection$autoconnection, "ift_src"))
}

# The rows of one run in the staging table of the plain output table. 0 when
# the staging table does not exist.
ift_staged_rows <- function(run_key) {
  con <- DBI::dbConnect(RSQLite::SQLite(), config$dbconfigs$anon$db)
  on.exit(DBI::dbDisconnect(con), add = TRUE)
  if (!DBI::dbExistsTable(con, "anon_stage_plain_cs9stg")) {
    return(0)
  }
  return(
    DBI::dbGetQuery(
      con,
      "SELECT COUNT(*) AS n FROM anon_stage_plain_cs9stg WHERE cs9_run_key = ?",
      params = list(run_key)
    )$n
  )
}

test_that("test 1: a live copy writes 3 rows, the timestamp and one last-updated row", {
  db <- local_staging_db()
  out <- new_stage_out(db)
  seed_ift_source()

  out$insert_from_tbl(ift_source(out))

  got <- dplyr::collect(out$tbl())
  expect_identical(nrow(got), 3L)
  expect_setequal(got$x, paste0("src-", 1:3))
  expect_false(anyNA(got$auto_last_updated_datetime))
  expect_identical(
    nrow(get_config_tables_last_updated(table_name = "anon_stage_plain")),
    1L
  )
})

test_that("test 2: a staged copy reaches the live table only at the publish", {
  db <- local_staging_db()
  out <- new_stage_out(db)
  seed_ift_source()
  ctl <- local_stage_ctl()
  ctl$drop <- FALSE
  ctl$rows <- function(plan) NULL
  ctl$hooks[["1"]] <- function(tables, argset) {
    tables$out$insert_from_tbl(ift_source(tables$out))
    ctl$live <- tables$out$nrow()
    ctl$staged <- ift_staged_rows(config$run$run_key)
    return(invisible(NULL))
  }

  err <- run_attempt(new_stage_task(out, n_plans = 1), run_key = "ift")

  expect_null(err)
  expect_identical(as.numeric(ctl$staged), 3)
  expect_identical(as.numeric(ctl$live), 0)
  got <- live_rows(out)
  expect_identical(nrow(got), 3L)
  expect_identical(got$x, paste0("src-", 1:3))
})

test_that("test 3: a reserved column in x stops the copy, and no row is written", {
  db <- local_staging_db()
  out <- new_stage_out(db)
  seed_ift_source()

  x_stamped <- dplyr::mutate(
    ift_source(out),
    auto_last_updated_datetime = "2026-01-01 00:00:00"
  )
  expect_error(
    out$insert_from_tbl(x_stamped),
    "auto_last_updated_datetime"
  )
  x_task <- dplyr::mutate(ift_source(out), cs9_task = "a task")
  expect_error(out$insert_from_tbl(x_task), "cs9_task")

  expect_identical(nrow(dplyr::collect(out$tbl())), 0L)
})

test_that("test 4: stamp_lazy() renders a CAST on PostgreSQL and a literal on SQLite", {
  stamp_sql <- "'[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}'"

  pg <- dbplyr::lazy_frame(x = "a", con = dbplyr::simulate_postgres())
  pg_sql <- as.character(dbplyr::sql_render(stamp_lazy(
    pg,
    "PostgreSQL Unicode"
  )))
  expect_match(
    pg_sql,
    paste0(
      "CAST\\(",
      stamp_sql,
      " AS TIMESTAMP\\) AS \"auto_last_updated_datetime\""
    )
  )

  lite <- dbplyr::lazy_frame(x = "a", con = dbplyr::simulate_sqlite())
  lite_sql <- as.character(dbplyr::sql_render(stamp_lazy(lite, "SQLite")))
  expect_match(lite_sql, paste0(stamp_sql, " AS `auto_last_updated_datetime`"))
  expect_no_match(lite_sql, "CAST")
})

# DBPartitionedTableExtended_v9$insert_from_tbl() routes each row to the child
# of its partition value. The partitioned table has the children p1, p2 and
# p3, and the source table ift_psrc is in the same SQLite file.

# Writes the source table ift_psrc, with the rows `part` names, into the anon
# SQLite file. NA in `part` is NULL in the database.
seed_ift_part_source <- function(part) {
  con <- DBI::dbConnect(RSQLite::SQLite(), config$dbconfigs$anon$db)
  on.exit(DBI::dbDisconnect(con), add = TRUE)
  DBI::dbWriteTable(
    con,
    "ift_psrc",
    data.frame(
      x = paste0("src-", seq_along(part)),
      part = part,
      n = seq_along(part)
    ),
    overwrite = TRUE
  )
  return(invisible(NULL))
}

# The lazy source table, on the shared connection of the partitioned table.
ift_part_source <- function(out) {
  return(dplyr::tbl(out$dbconnection$autoconnection, "ift_psrc"))
}

# The rows of one table, read from the anon SQLite file. 0 when the table does
# not exist. `where` is an optional SQL condition.
ift_rows_in <- function(name, where = NULL) {
  con <- DBI::dbConnect(RSQLite::SQLite(), config$dbconfigs$anon$db)
  on.exit(DBI::dbDisconnect(con), add = TRUE)
  if (!DBI::dbExistsTable(con, name)) {
    return(0)
  }
  sql <- paste0("SELECT COUNT(*) AS n FROM ", name)
  if (!is.null(where)) {
    sql <- paste0(sql, " WHERE ", where)
  }
  return(as.numeric(DBI::dbGetQuery(con, sql)$n))
}

# The rows in each child of the partitioned table, named by partition.
ift_child_rows <- function(out) {
  return(vapply(
    out$tables,
    function(t) ift_rows_in(t$table_name),
    numeric(1)
  ))
}

test_that("test 5: a live copy of one group writes only that child and records only it", {
  db <- local_staging_db()
  out <- new_stage_out(db, kind = "partitioned")
  seed_ift_part_source(c("p2", "p2", "p2"))

  out$insert_from_tbl(ift_part_source(out))

  expect_identical(ift_child_rows(out), c(p1 = 0, p2 = 3, p3 = 0))
  got <- dplyr::collect(out$tables[["p2"]]$tbl())
  expect_setequal(got$x, paste0("src-", 1:3))
  expect_identical(unique(got$part), "p2")
  expect_false(anyNA(got$auto_last_updated_datetime))
  recorded <- function(p) {
    return(nrow(get_config_tables_last_updated(
      table_name = out$tables[[p]]$table_name
    )))
  }
  expect_identical(recorded("p2"), 1L)
  expect_identical(recorded("p1"), 0L)
  expect_identical(recorded("p3"), 0L)
})

test_that("test 6: a live copy with an unknown group stops, and no child gets a row", {
  db <- local_staging_db()
  out <- new_stage_out(db, kind = "partitioned")
  seed_ift_part_source(c("p1", "p1", "zz"))

  expect_error(out$insert_from_tbl(ift_part_source(out)), "zz")

  expect_identical(ift_child_rows(out), c(p1 = 0, p2 = 0, p3 = 0))
})

test_that("test 7: a live copy with a NULL group stops, and no child gets a row", {
  db <- local_staging_db()
  out <- new_stage_out(db, kind = "partitioned")
  seed_ift_part_source(c("p1", "p1", NA))

  expect_error(out$insert_from_tbl(ift_part_source(out)), "NULL")

  expect_identical(ift_child_rows(out), c(p1 = 0, p2 = 0, p3 = 0))
})

test_that("test 8: a staged copy creates the fresh children, and the publish fills them", {
  db <- local_staging_db()
  out <- new_stage_out(db, kind = "partitioned")
  seed_ift_part_source(c("p1", "p1", "p3"))
  child_names <- vapply(out$tables, function(t) t$table_name, character(1))
  con <- DBI::dbConnect(RSQLite::SQLite(), db$db)
  exists_before <- vapply(
    child_names,
    function(n) DBI::dbExistsTable(con, n),
    logical(1)
  )
  DBI::dbDisconnect(con)
  expect_false(any(exists_before))
  ctl <- local_stage_ctl()
  ctl$drop <- FALSE
  ctl$rows <- function(plan) NULL
  ctl$hooks[["1"]] <- function(tables, argset) {
    tables$out$insert_from_tbl(ift_part_source(tables$out))
    return(invisible(NULL))
  }

  err <- run_attempt(new_stage_task(out, n_plans = 1), run_key = "ift8")

  expect_null(err)
  expect_identical(ift_child_rows(out)[c("p1", "p3")], c(p1 = 2, p3 = 1))
  got <- live_rows(out)
  expect_identical(got$x, paste0("src-", 1:3))
  expect_identical(got$part, c("p1", "p1", "p3"))
})

test_that("test 9: a staged copy with a NULL group stops, and stages no row", {
  db <- local_staging_db()
  out <- new_stage_out(db, kind = "partitioned")
  seed_ift_part_source(c("p1", "p1", NA))
  ctl <- local_stage_ctl()
  ctl$drop <- FALSE
  ctl$rows <- function(plan) NULL
  ctl$hooks[["1"]] <- function(tables, argset) {
    ctl$err <- tryCatch(
      {
        tables$out$insert_from_tbl(ift_part_source(tables$out))
        NULL
      },
      error = function(e) e
    )
    ctl$staged <- ift_rows_in(
      "anon_stage_part_cs9stg",
      paste0("cs9_run_key = '", config$run$run_key, "'")
    )
    return(invisible(NULL))
  }

  err <- run_attempt(new_stage_task(out, n_plans = 1), run_key = "ift9")

  expect_null(err)
  expect_match(error_text(ctl$err), "NULL")
  expect_identical(ctl$staged, 0)
  expect_identical(ift_child_rows(out), c(p1 = 0, p2 = 0, p3 = 0))
})
