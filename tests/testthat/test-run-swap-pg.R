# Step 4 of the swap publish on a PostgreSQL server: a reader that holds a
# lock on a live table makes step 4 retry and stop, and the live table keeps
# its old rows. The tests run only when CS9_TEST_PG_SERVER names a server.
# The fixtures are in helper-run-staging.R and helper-run-staging-pg.R.

# The plain output table with the 3 old rows of old_rows(), and the source
# table swp_src with 2 new rows, in the anon schema.
swp_pg_setup <- function(pg) {
  out <- new_stage_out(pg$dbconfig, "plain", envir = parent.frame())
  suppressMessages(invisible(out$tbl()))
  DBI::dbExecute(
    pg$admin,
    paste0(
      "INSERT INTO ",
      pg$schema,
      ".anon_stage_plain (x, part, n, auto_last_updated_datetime) VALUES ",
      "('old-1', 'p1', 0, '2026-01-01 00:00:00'), ",
      "('old-2', 'p2', 0, '2026-01-01 00:00:00'), ",
      "('old-3', 'p3', 0, '2026-01-01 00:00:00')"
    )
  )
  DBI::dbExecute(
    pg$admin,
    paste0(
      "CREATE TABLE ",
      pg$schema,
      ".swp_src AS SELECT x, 'p1' AS part, 1 AS n FROM ",
      "(VALUES ('new-1'), ('new-2')) AS v(x)"
    )
  )
  ctl <- local_stage_ctl(envir = parent.frame())
  ctl$drop <- FALSE
  ctl$rows <- function(plan) NULL
  schema <- pg$schema
  ctl$hooks[["1"]] <- function(tables, argset) {
    src <- dplyr::tbl(
      tables$out$dbconnection$autoconnection,
      DBI::Id(schema = schema, table = "swp_src")
    )
    tables$out$swap_from_tbl(src)
    return(invisible(NULL))
  }
  return(list(out = out, task = new_stage_task(out, n_plans = 1)))
}

# A second session that reads the live table in an open transaction, so it
# holds ACCESS SHARE on it until it rolls back.
swp_pg_reader <- function(pg, envir = parent.frame()) {
  reader <- pg_test_connect()
  con <- reader$autoconnection
  withr::defer(reader$disconnect(), envir = envir)
  DBI::dbBegin(con)
  DBI::dbGetQuery(
    con,
    paste0("SELECT count(*) AS n FROM ", pg$schema, ".anon_stage_plain")
  )
  return(con)
}

test_that("(d) a reader's lock stops step 4, and a later retry publishes", {
  skip_without_pg()
  pg <- local_pg_db()
  s <- swp_pg_setup(pg)
  testthat::local_mocked_bindings(
    run_swap_tries = 2L,
    run_swap_wait_seconds = 0
  )
  reader <- swp_pg_reader(pg)

  err1 <- run_attempt(s$task, run_key = "swp-pg-d")

  expect_match(error_text(err1), "stopped after 2 tries", fixed = TRUE)
  expect_match(error_text(err1), "lock timeout", fixed = TRUE)
  # The reader still sees the old rows, and so does a new session.
  got <- DBI::dbGetQuery(
    reader,
    paste0("SELECT x FROM ", pg$schema, ".anon_stage_plain ORDER BY x")
  )$x
  expect_identical(got, paste0("old-", 1:3))
  DBI::dbRollback(reader)
  expect_identical(live_rows(s$out)$x, paste0("old-", 1:3))
  expect_equal(pg_published_n(pg, "swp-pg-d"), 0)

  err2 <- run_attempt(s$task, run_key = "swp-pg-d")

  expect_null(err2)
  expect_identical(live_rows(s$out)$x, paste0("new-", 1:2))
  expect_equal(pg_published_n(pg, "swp-pg-d"), 1)
})

test_that("(d) a missing shadow stops the resumed publish, naming the run", {
  skip_without_pg()
  pg <- local_pg_db()
  s <- swp_pg_setup(pg)
  testthat::local_mocked_bindings(
    run_swap_tries = 1L,
    run_swap_wait_seconds = 0
  )
  reader <- swp_pg_reader(pg)

  err1 <- run_attempt(s$task, run_key = "swp-pg-r")

  expect_match(error_text(err1), "stopped after 1 try", fixed = TRUE)
  DBI::dbRollback(reader)
  DBI::dbExecute(
    pg$admin,
    paste0("DROP TABLE ", pg$schema, ".anon_stage_plain_cs9swp")
  )

  err2 <- run_attempt(s$task, run_key = "swp-pg-r")

  expect_match(error_text(err2), "the publish of run 'swp-pg-r'", fixed = TRUE)
  expect_match(
    error_text(err2),
    "anon_stage_plain_cs9swp is missing",
    fixed = TRUE
  )
  expect_identical(live_rows(s$out)$x, paste0("old-", 1:3))
})
