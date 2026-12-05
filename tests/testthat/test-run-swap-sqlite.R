# swap_from_tbl() stages rows like insert_from_tbl(), and the publish swaps
# each live table for a shadow table that holds exactly the staged rows. These
# tests run the swap on SQLite, from the staging to the end of the publish.
# The fixtures are in helper-run-staging.R.

swap_live_names <- c(
  "anon_swap_plain",
  "anon_swap_part_xxpxx_p1",
  "anon_swap_part_xxpxx_p2",
  "anon_swap_part_xxpxx_p3"
)

# A plain table and a partitioned table with the partitions p1, p2 and p3.
# Both have the index ind_n and hold the old rows of old_rows(): 3 rows in the
# plain table and 1 row in each partition.
local_swap_tables <- function(envir = parent.frame()) {
  db <- local_staging_db(envir = envir)
  fields <- c(x = "TEXT", part = "TEXT", n = "INTEGER")
  plain <- DBTableExtended_v9$new(
    dbconfig = db,
    table_name = "anon_swap_plain",
    field_types = fields,
    keys = "x",
    indexes = list(ind_n = "n"),
    validator_field_types = csdb::validator_field_types_blank,
    validator_field_contents = csdb::validator_field_contents_blank
  )
  pt <- DBPartitionedTableExtended_v9$new(
    dbconfig = db,
    table_name_base = "anon_swap_part",
    table_name_partitions = c("p1", "p2", "p3"),
    column_name_partition = "part",
    field_types = fields,
    keys = c("x", "part"),
    indexes = list(ind_n = "n"),
    validator_field_types = csdb::validator_field_types_blank,
    validator_field_contents = csdb::validator_field_contents_blank
  )
  withr::defer(plain$disconnect(), envir = envir)
  withr::defer(pt$disconnect(), envir = envir)
  suppressMessages({
    seed_old_rows(plain)
    seed_old_rows(pt)
  })
  return(list(plain = plain, pt = pt))
}

# Writes the source table `name` into the anon SQLite file.
seed_swap_source <- function(name, x, part) {
  con <- DBI::dbConnect(RSQLite::SQLite(), config$dbconfigs$anon$db)
  on.exit(DBI::dbDisconnect(con), add = TRUE)
  DBI::dbWriteTable(
    con,
    name,
    data.frame(x = x, part = part, n = seq_along(x)),
    overwrite = TRUE
  )
  return(invisible(NULL))
}

# The lazy source table `name`, on the connection of the table `out`.
swap_source <- function(out, name = "swap_src") {
  return(dplyr::tbl(out$dbconnection$autoconnection, name))
}

# The new rows of test (a): 4 rows, 2 in p1, 2 in p2 and none in p3. Every
# count differs from the old count: plain 3 -> 4, p1 1 -> 2, p2 1 -> 2,
# p3 1 -> 0.
seed_swap_new <- function() {
  seed_swap_source(
    "swap_src",
    x = paste0("new-", 1:4),
    part = c("p1", "p1", "p2", "p2")
  )
}

# The row count of each table in `names`, on the connection `con`. NA for a
# table that does not exist.
swap_counts <- function(con, names) {
  return(vapply(
    names,
    function(n) {
      if (!DBI::dbExistsTable(con, n)) {
        return(NA_real_)
      }
      return(as.numeric(
        DBI::dbGetQuery(
          con,
          paste0("SELECT COUNT(*) AS n FROM ", DBI::dbQuoteIdentifier(con, n))
        )$n
      ))
    },
    numeric(1)
  ))
}

# The names of every table and index in the anon SQLite file.
swap_master_names <- function() {
  con <- DBI::dbConnect(RSQLite::SQLite(), config$dbconfigs$anon$db)
  on.exit(DBI::dbDisconnect(con), add = TRUE)
  return(DBI::dbGetQuery(con, "SELECT name FROM sqlite_master")$name)
}

# The names of the indexes of the table `name` that are not SQLite's own
# autoindexes of the primary key.
swap_index_names <- function(name) {
  con <- DBI::dbConnect(RSQLite::SQLite(), config$dbconfigs$anon$db)
  on.exit(DBI::dbDisconnect(con), add = TRUE)
  got <- DBI::dbGetQuery(
    con,
    "SELECT name FROM sqlite_master WHERE type = 'index' AND tbl_name = ?",
    params = list(name)
  )$name
  return(sort(got[!startsWith(got, "sqlite_autoindex")]))
}

# The x of every live row of a partition, sorted.
swap_part_x <- function(pt, p) {
  return(sort(dplyr::collect(pt$tables[[p]]$tbl())$x))
}

# A task whose plan 1 calls swap_from_tbl() on both tables with the source
# swap_src. The action writes nothing else.
swap_task <- function(tabs, ctl, n_plans = 1) {
  ctl$drop <- FALSE
  ctl$rows <- function(plan) NULL
  return(new_stage_task(
    tabs$plain,
    n_plans = n_plans,
    tables = list(out = tabs$plain, pt = tabs$pt)
  ))
}

swap_both <- function(tables) {
  tables$out$swap_from_tbl(swap_source(tables$out))
  tables$pt$swap_from_tbl(swap_source(tables$pt))
  return(invisible(NULL))
}

test_that("test (a): readers see the old rows until the swap, and exactly the staged rows after", {
  tabs <- local_swap_tables()
  seed_swap_new()
  ctl <- local_stage_ctl()
  task <- swap_task(tabs, ctl)
  ctl$hooks[["1"]] <- function(tables, argset) {
    swap_both(tables)
    ctl$inside_plain <- live_rows(tables$out)$x
    ctl$inside_pt <- live_rows(tables$pt)$x
    return(invisible(NULL))
  }
  # The intercept immediately before the swap step. It reads, on the run
  # connection, the row count of each live table and each shadow, then runs
  # the real step.
  real_execute <- run_swap_execute
  seen <- new.env(parent = emptyenv())
  testthat::local_mocked_bindings(
    run_swap_execute = function(con, state, swaps) {
      seen$live <- swap_counts(con, swap_live_names)
      seen$shadow <- swap_counts(con, paste0(swap_live_names, "_cs9swp"))
      return(real_execute(con, state, swaps))
    }
  )

  err <- run_attempt(task, run_key = "swap-a")

  expect_null(err)
  # In the action: the old rows of both tables.
  expect_identical(ctl$inside_plain, paste0("old-", 1:3))
  expect_identical(ctl$inside_pt, paste0("old-", 1:3))
  # At the intercept: every live table holds its old rows, every shadow its
  # new rows.
  expect_identical(unname(seen$live), c(3, 1, 1, 1))
  expect_identical(unname(seen$shadow), c(4, 2, 2, 0))
  # After the run: exactly the staged rows, and p3, with no staged row, is
  # empty.
  expect_identical(live_rows(tabs$plain)$x, paste0("new-", 1:4))
  expect_identical(swap_part_x(tabs$pt, "p1"), c("new-1", "new-2"))
  expect_identical(swap_part_x(tabs$pt, "p2"), c("new-3", "new-4"))
  expect_identical(swap_part_x(tabs$pt, "p3"), character())
  expect_false(any(grepl("cs9swp", swap_master_names())))
})

test_that("test (b): a second run_key swaps again, with csdb's index names", {
  tabs <- local_swap_tables()
  seed_swap_new()
  ctl <- local_stage_ctl()
  task <- swap_task(tabs, ctl)
  ctl$hooks[["1"]] <- function(tables, argset) swap_both(tables)

  err1 <- run_attempt(task, run_key = "swap-b1")
  expect_null(err1)

  # A shadow that a dead attempt left behind, with a stale row. A fresh
  # publish MUST drop it and create it again.
  con <- DBI::dbConnect(RSQLite::SQLite(), config$dbconfigs$anon$db)
  DBI::dbExecute(
    con,
    paste0(
      "CREATE TABLE anon_swap_plain_cs9swp AS SELECT 'stale-' || x AS x, ",
      "part, n, auto_last_updated_datetime FROM anon_swap_plain"
    )
  )
  DBI::dbDisconnect(con)

  seed_swap_source(
    "swap_src",
    x = paste0("again-", 1:2),
    part = c("p1", "p3")
  )
  err2 <- run_attempt(task, run_key = "swap-b2")

  expect_null(err2)
  expect_identical(live_rows(tabs$plain)$x, paste0("again-", 1:2))
  expect_identical(swap_part_x(tabs$pt, "p1"), "again-1")
  expect_identical(swap_part_x(tabs$pt, "p2"), character())
  expect_identical(swap_part_x(tabs$pt, "p3"), "again-2")
  lives <- c(list(tabs$plain), unname(tabs$pt$tables))
  for (live in lives) {
    expect_identical(
      swap_index_names(live$table_name),
      csdb:::index_physical_name(
        table = live$table_name_short_for_mssql_fully_specified_for_postgres,
        index = "ind_n"
      )
    )
  }
  expect_false(any(grepl("cs9swp", swap_master_names())))
})

test_that("test (c): a failure inside the swap leaves both tables old, and a retry publishes", {
  tabs <- local_swap_tables()
  seed_swap_new()
  ctl <- local_stage_ctl()
  task <- swap_task(tabs, ctl)
  ctl$hooks[["1"]] <- function(tables, argset) swap_both(tables)

  # The first pair runs its statements, and the second pair stops.
  real_pair <- run_swap_pair
  calls <- new.env(parent = emptyenv())
  calls$n <- 0L
  err1 <- testthat::with_mocked_bindings(
    run_attempt(task, run_key = "swap-c"),
    run_swap_pair = function(con, pair) {
      calls$n <- calls$n + 1L
      if (calls$n == 2L) {
        stop("injected failure after the first pair of the swap")
      }
      return(real_pair(con, pair))
    }
  )

  expect_match(error_text(err1), "injected failure after the first pair")
  expect_identical(calls$n, 2L)
  expect_identical(live_rows(tabs$plain)$x, paste0("old-", 1:3))
  expect_identical(live_rows(tabs$pt)$x, paste0("old-", 1:3))

  err2 <- run_attempt(task, run_key = "swap-c")

  expect_null(err2)
  expect_identical(live_rows(tabs$plain)$x, paste0("new-", 1:4))
  expect_identical(swap_part_x(tabs$pt, "p1"), c("new-1", "new-2"))
  expect_identical(swap_part_x(tabs$pt, "p2"), c("new-3", "new-4"))
  expect_identical(swap_part_x(tabs$pt, "p3"), character())
  expect_false(any(grepl("cs9swp", swap_master_names())))
})

test_that("test (d): two middle plans swap different partitions of one table", {
  tabs <- local_swap_tables()
  seed_swap_new()
  ctl <- local_stage_ctl()
  ctl$drop <- FALSE
  ctl$rows <- function(plan) NULL
  task <- new_stage_task(tabs$pt, n_plans = 4, tables = list(out = tabs$pt))
  swap_part <- function(p) {
    return(function(tables, argset) {
      src <- dplyr::filter(swap_source(tables$out), part == !!p)
      tables$out$swap_from_tbl(src)
      return(invisible(NULL))
    })
  }
  ctl$hooks[["2"]] <- swap_part("p1")
  ctl$hooks[["3"]] <- swap_part("p2")

  err <- run_attempt(task, run_key = "swap-d")

  expect_null(err)
  expect_no_match(error_text(err), "delete after write")
  expect_identical(swap_part_x(tabs$pt, "p1"), c("new-1", "new-2"))
  expect_identical(swap_part_x(tabs$pt, "p2"), c("new-3", "new-4"))
  expect_identical(swap_part_x(tabs$pt, "p3"), character())
})

test_that("test (e): outside a keyed run swap_from_tbl() stops and writes nothing", {
  tabs <- local_swap_tables()
  seed_swap_new()

  # Capture the condition, so a different error fails expect_match().
  err <- tryCatch(
    tabs$plain$swap_from_tbl(swap_source(tabs$plain)),
    error = function(e) e
  )
  expect_s3_class(err, "error")
  expect_match(
    conditionMessage(err),
    "swap_from_tbl\\(\\) works only in a task run with a run_key"
  )
  err <- tryCatch(
    tabs$pt$swap_from_tbl(swap_source(tabs$pt)),
    error = function(e) e
  )
  expect_s3_class(err, "error")
  expect_match(
    conditionMessage(err),
    "swap_from_tbl\\(\\) works only in a task run with a run_key"
  )

  # A task run without a run_key stages nothing, so it also stops.
  ctl <- local_stage_ctl()
  task <- swap_task(tabs, ctl)
  ctl$hooks[["1"]] <- function(tables, argset) swap_both(tables)
  err <- run_attempt(task, run_key = NULL)
  expect_match(
    error_text(err),
    "swap_from_tbl\\(\\) works only in a task run with a run_key"
  )

  expect_identical(live_rows(tabs$plain)$x, paste0("old-", 1:3))
  expect_identical(live_rows(tabs$pt)$x, paste0("old-", 1:3))
  made <- swap_master_names()
  expect_false(any(grepl("cs9swp|cs9stg", made)))
})

test_that("test (f): a swapped table accepts no other write in the same run", {
  tabs <- local_swap_tables()
  seed_swap_new()
  seed_swap_source("swap_src2", x = paste0("other-", 1:2), part = c("p1", "p2"))
  ctl <- local_stage_ctl()
  task <- swap_task(tabs, ctl)
  mixed <- "MUST get no other write in the same run"

  # A non-swap staged write, then swap_from_tbl().
  ctl$hooks[["1"]] <- function(tables, argset) {
    tables$out$insert_from_tbl(swap_source(tables$out, "swap_src2"))
    tables$out$swap_from_tbl(swap_source(tables$out))
    return(invisible(NULL))
  }
  err1 <- run_attempt(task, run_key = "swap-f1")
  expect_match(error_text(err1), mixed)
  expect_identical(live_rows(tabs$plain)$x, paste0("old-", 1:3))

  # swap_from_tbl(), then a non-swap staged write.
  ctl$hooks[["1"]] <- function(tables, argset) {
    tables$out$swap_from_tbl(swap_source(tables$out))
    tables$out$insert_from_tbl(swap_source(tables$out, "swap_src2"))
    return(invisible(NULL))
  }
  err2 <- run_attempt(task, run_key = "swap-f2")
  expect_match(error_text(err2), mixed)
  expect_identical(live_rows(tabs$plain)$x, paste0("old-", 1:3))
})
