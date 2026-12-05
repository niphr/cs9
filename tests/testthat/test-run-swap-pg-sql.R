# Step 4 of the swap publish on PostgreSQL, without a server: the statements
# that run_swap_sql_pg() builds, rendered with DBI::ANSI(), and the retry of
# run_swap_retry() with mocked errors. The SQLite fixtures are in
# helper-run-staging.R.

swp_cfg <- list(
  driver = "PostgreSQL Unicode",
  db = "db",
  schema = "s",
  role_create_table = "cs9_creator"
)
swp_fields <- c(x = "TEXT", part = "TEXT", n = "INTEGER")

# A plain table, and a partitioned table with the partitions p1 and p2, on
# PostgreSQL. No table connects. The swaps hold the plain table first, so
# the order of the swaps is not the sorted order.
swp_swaps <- function() {
  plain <- DBTableExtended_v9$new(
    dbconfig = swp_cfg,
    table_name = "anon_swp_plain",
    field_types = swp_fields,
    keys = "x",
    indexes = list(ind_n = "n"),
    validator_field_types = csdb::validator_field_types_blank,
    validator_field_contents = csdb::validator_field_contents_blank
  )
  pt <- DBPartitionedTableExtended_v9$new(
    dbconfig = swp_cfg,
    table_name_base = "anon_swp_part",
    table_name_partitions = c("p1", "p2"),
    column_name_partition = "part",
    field_types = swp_fields,
    keys = c("x", "part"),
    indexes = list(ind_n = "n"),
    validator_field_types = csdb::validator_field_types_blank,
    validator_field_contents = csdb::validator_field_contents_blank
  )
  state <- list(conn = NULL)
  pairs <- function(x) {
    return(lapply(run_live_parts(x), function(live) {
      return(list(
        live = live$table,
        shadow = run_new_shadow_table(live$table, state),
        part = live$part
      ))
    }))
  }
  return(list(anon_swp_plain = pairs(plain), anon_swp_part = pairs(pt)))
}

swp_state <- function(role = "cs9_creator") {
  return(list(
    sqlite = FALSE,
    run_key = "swp-key",
    task = "swp_task",
    conn = list(config = list(role_create_table = role))
  ))
}

# The partition p2 was never created. Every other live table exists.
local_swp_exists <- function(envir = parent.frame()) {
  testthat::local_mocked_bindings(
    run_swap_live_exists = function(con, live) {
      return(live$table_name != "anon_swp_part_xxpxx_p2")
    },
    .env = envir
  )
  return(invisible(NULL))
}

swp_swap_sql <- function(swaps) {
  return(unlist(lapply(unlist(unname(swaps), recursive = FALSE), function(p) {
    return(csdb::swap_table_sql(DBI::ANSI(), p$live, p$shadow))
  })))
}

test_that("(a) step 4 on PostgreSQL has the statements in order", {
  local_swp_exists()
  swaps <- swp_swaps()

  got <- run_swap_sql_pg(DBI::ANSI(), swp_state(), swaps)

  swap_sql <- swp_swap_sql(swaps)
  # 4 statements for each of the 3 pairs: DROP, the table rename, the index
  # rename and the key rename.
  expect_length(swap_sql, 12L)
  expect_identical(
    unname(got[1:3]),
    c(
      "SET LOCAL lock_timeout = '5s'",
      "SET LOCAL ROLE \"cs9_creator\"",
      paste0(
        "LOCK TABLE \"s\".\"anon_swp_part_xxpxx_p1\", ",
        "\"s\".\"anon_swp_plain\" ",
        "IN ACCESS EXCLUSIVE MODE"
      )
    )
  )
  # Exactly one LOCK, before the first DROP.
  expect_identical(which(startsWith(got, "LOCK TABLE")), 3L)
  expect_lt(3L, min(which(startsWith(got, "DROP TABLE"))))
  # The ACL query covers the 2 live tables that exist, each with its shadow.
  expect_identical(names(got)[4], "acl")
  acl <- got[[4]]
  for (side in c("lc", "sc")) {
    expect_match(
      acl,
      paste0(
        "aclexplode(COALESCE(",
        side,
        ".relacl, acldefault('r', ",
        side,
        ".relowner)))"
      ),
      fixed = TRUE
    )
  }
  # A live privilege is covered by a shadow privilege of the same grantee
  # and type. A live grant option needs a shadow grant option.
  expect_match(
    acl,
    "s.grantee = l.grantee AND s.privilege_type = l.privilege_type",
    fixed = TRUE
  )
  expect_match(acl, "(s.is_grantable OR NOT l.is_grantable)", fixed = TRUE)
  expect_match(
    acl,
    "('\"s\".\"anon_swp_plain\"', '\"s\".\"anon_swp_plain_cs9swp\"')",
    fixed = TRUE
  )
  expect_match(
    acl,
    paste0(
      "('\"s\".\"anon_swp_part_xxpxx_p1\"', ",
      "'\"s\".\"anon_swp_part_xxpxx_p1_cs9swp\"')"
    ),
    fixed = TRUE
  )
  expect_no_match(got[[4]], "anon_swp_part_xxpxx_p2", fixed = TRUE)
  expect_identical(unname(got[5:16]), swap_sql)
  expect_identical(unname(got[17]), "RESET ROLE")
  expect_length(got, 17L)
  # The never-created partition still gets its swap statements.
  p2_shadow <- "anon_swp_part_xxpxx_p2_cs9swp"
  expect_true(any(grepl(p2_shadow, got[5:16], fixed = TRUE)))
})

test_that("(a) without a creator role step 4 sets no role", {
  local_swp_exists()
  swaps <- swp_swaps()

  got <- run_swap_sql_pg(DBI::ANSI(), swp_state(role = "x"), swaps)

  expect_identical(unname(got[1]), "SET LOCAL lock_timeout = '5s'")
  expect_match(got[2], "^LOCK TABLE ")
  expect_false(any(grepl("SET LOCAL ROLE", got, fixed = TRUE)))
  expect_identical(unname(got[length(got)]), "RESET ROLE")
  expect_length(run_swap_sql_pg(DBI::ANSI(), swp_state(), list()), 0L)
})

test_that("(a) the ACL check stops, names each table, and is not retried", {
  local_swp_exists()
  swaps <- swp_swaps()
  sent <- new.env(parent = emptyenv())
  sent$sql <- character()
  testthat::local_mocked_bindings(
    dbExecute = function(conn, statement, ...) {
      sent$sql <- c(sent$sql, statement)
      return(0L)
    },
    dbGetQuery = function(conn, statement, ...) {
      sent$sql <- c(sent$sql, statement)
      return(data.frame(
        live_table = c(
          "\"s\".\"anon_swp_part_xxpxx_p1\"",
          "\"s\".\"anon_swp_plain\""
        )
      ))
    },
    .package = "DBI"
  )
  testthat::local_mocked_bindings(
    csdb_connection_is_alive = function(connection) TRUE,
    .package = "csdb"
  )
  waits <- new.env(parent = emptyenv())
  waits$n <- 0L
  testthat::local_mocked_bindings(run_swap_wait = function(seconds) {
    waits$n <- waits$n + 1L
    return(invisible(NULL))
  })
  calls <- 0L

  err <- tryCatch(
    run_swap_retry(
      function() {
        calls <<- calls + 1L
        return(run_swap_execute(DBI::ANSI(), swp_state(), swaps))
      },
      DBI::ANSI()
    ),
    error = function(e) e
  )

  expect_s3_class(err, "error")
  msg <- conditionMessage(err)
  expect_match(msg, "run 'swp-key' of task swp_task", fixed = TRUE)
  expect_match(
    msg,
    "\"s\".\"anon_swp_part_xxpxx_p1\", \"s\".\"anon_swp_plain\"",
    fixed = TRUE
  )
  expect_match(msg, "privilege that their shadow table lacks", fixed = TRUE)
  expect_identical(calls, 1L)
  expect_identical(waits$n, 0L)
  # The statements before the ACL query ran, and no DROP.
  expect_length(sent$sql, 4L)
  expect_false(any(grepl("^DROP", sent$sql)))
})

# Retry ----

local_swp_retry <- function(alive = TRUE, envir = parent.frame()) {
  rec <- new.env(parent = emptyenv())
  rec$waits <- numeric()
  testthat::local_mocked_bindings(
    run_swap_wait = function(seconds) {
      rec$waits <- c(rec$waits, seconds)
      return(invisible(NULL))
    },
    .env = envir
  )
  testthat::local_mocked_bindings(
    csdb_connection_is_alive = function(connection) alive,
    .package = "csdb",
    .env = envir
  )
  return(rec)
}

# A step 4 that fails with each message of `errors` in turn, then returns
# "done". It counts its calls.
swp_step <- function(errors) {
  env <- new.env(parent = emptyenv())
  env$calls <- 0L
  env$fn <- function() {
    env$calls <- env$calls + 1L
    if (env$calls <= length(errors)) {
      stop(errors[[env$calls]], call. = FALSE)
    }
    return("done")
  }
  return(env)
}

lock_error <- paste0(
  "nanodbc/nanodbc.cpp:1783: 55P03: ",
  "ERROR: canceling statement due to lock timeout"
)
deadlock_error <- "nanodbc/nanodbc.cpp:1783: 40P01: ERROR: deadlock detected"

test_that("(b) a lock timeout runs step 4 again, and the second try succeeds", {
  rec <- local_swp_retry()
  step <- swp_step(list(lock_error))

  got <- run_swap_retry(step$fn, DBI::ANSI())

  expect_identical(got, "done")
  expect_identical(step$calls, 2L)
  expect_identical(rec$waits, 30)
})

test_that("(b) a deadlock on every try stops after run_swap_tries tries", {
  rec <- local_swp_retry()
  step <- swp_step(rep(list(deadlock_error), 20))

  err <- tryCatch(run_swap_retry(step$fn, DBI::ANSI()), error = function(e) e)

  expect_s3_class(err, "error")
  expect_match(conditionMessage(err), "stopped after 10 tries", fixed = TRUE)
  expect_match(conditionMessage(err), "deadlock detected", fixed = TRUE)
  expect_identical(step$calls, 10L)
  expect_identical(rec$waits, rep(30, 9))
})

test_that("(b) any other error stops after one try", {
  rec <- local_swp_retry()
  other <- "ERROR: relation \"s\".\"x\" does not exist"
  step <- swp_step(rep(list(other), 20))

  err <- tryCatch(run_swap_retry(step$fn, DBI::ANSI()), error = function(e) e)

  expect_s3_class(err, "error")
  expect_identical(conditionMessage(err), other)
  expect_identical(step$calls, 1L)
  expect_identical(rec$waits, numeric())
})

test_that("(b) a lock timeout on a dropped connection stops after one try", {
  rec <- local_swp_retry(alive = FALSE)
  step <- swp_step(rep(list(lock_error), 20))

  err <- tryCatch(run_swap_retry(step$fn, DBI::ANSI()), error = function(e) e)

  expect_s3_class(err, "error")
  expect_match(conditionMessage(err), "stopped after 1 try:", fixed = TRUE)
  expect_match(conditionMessage(err), "lock timeout", fixed = TRUE)
  expect_identical(step$calls, 1L)
  expect_identical(rec$waits, numeric())
})

test_that("(b) a publish with no swap runs step 4 once, also on PostgreSQL", {
  rec <- local_swp_retry()
  step <- swp_step(rep(list(lock_error), 20))

  err <- tryCatch(
    run_swap_step(DBI::ANSI(), swp_state(), list(), step$fn),
    error = function(e) e
  )

  expect_s3_class(err, "error")
  expect_identical(conditionMessage(err), lock_error)
  expect_identical(step$calls, 1L)
  expect_identical(rec$waits, numeric())

  # With one swapped table the same error runs step 4 again.
  step2 <- swp_step(list(lock_error))
  got <- run_swap_step(DBI::ANSI(), swp_state(), swp_swaps(), step2$fn)
  expect_identical(got, "done")
  expect_identical(step2$calls, 2L)
})

test_that("(b) the constants of step 4", {
  expect_identical(run_swap_lock_timeout_seconds, 5L)
  expect_identical(run_swap_tries, 10L)
  expect_identical(run_swap_wait_seconds, 30)
})

# SQLite ----

test_that("(c) a swap on SQLite sends no lock_timeout, LOCK, ACL or ANALYZE", {
  db <- local_staging_db()
  out <- DBTableExtended_v9$new(
    dbconfig = db,
    table_name = "anon_swp_sqlite",
    field_types = swp_fields,
    keys = "x",
    indexes = list(ind_n = "n"),
    validator_field_types = csdb::validator_field_types_blank,
    validator_field_contents = csdb::validator_field_contents_blank
  )
  withr::defer(out$disconnect())
  suppressMessages(seed_old_rows(out))
  con <- DBI::dbConnect(RSQLite::SQLite(), db$db)
  DBI::dbWriteTable(
    con,
    "swp_src",
    data.frame(x = paste0("new-", 1:2), part = "p1", n = 1:2)
  )
  DBI::dbDisconnect(con)
  ctl <- local_stage_ctl()
  ctl$drop <- FALSE
  ctl$rows <- function(plan) NULL
  ctl$hooks[["1"]] <- function(tables, argset) {
    con <- tables$out$dbconnection$autoconnection
    tables$out$swap_from_tbl(dplyr::tbl(con, "swp_src"))
    return(invisible(NULL))
  }
  sent <- new.env(parent = emptyenv())
  sent$sql <- character()
  real_execute <- DBI::dbExecute
  real_query <- DBI::dbGetQuery
  testthat::local_mocked_bindings(
    dbExecute = function(conn, statement, ...) {
      sent$sql <- c(sent$sql, as.character(statement))
      return(real_execute(conn, statement, ...))
    },
    dbGetQuery = function(conn, statement, ...) {
      sent$sql <- c(sent$sql, as.character(statement))
      return(real_query(conn, statement, ...))
    },
    .package = "DBI"
  )
  analyzed <- new.env(parent = emptyenv())
  analyzed$n <- 0L
  real_analyze <- run_swap_analyze
  testthat::local_mocked_bindings(
    run_swap_analyze = function(con, state, swaps) {
      analyzed$n <- analyzed$n + 1L
      return(real_analyze(con, state, swaps))
    }
  )

  err <- run_attempt(new_stage_task(out, n_plans = 1), run_key = "swp-c")

  expect_null(err)
  expect_identical(live_rows(out)$x, paste0("new-", 1:2))
  # The publish called run_swap_analyze() once, and the swap ran.
  expect_identical(analyzed$n, 1L)
  renamed <- "ALTER TABLE `anon_swp_sqlite_cs9swp` RENAME"
  expect_true(any(grepl(renamed, sent$sql, fixed = TRUE)))
  pg_only <- "lock_timeout|LOCK TABLE|aclexplode|ANALYZE|SET LOCAL"
  expect_false(any(grepl(pg_only, sent$sql, ignore.case = TRUE)))
})
