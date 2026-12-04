# The helpers of DBTableExtended_v9$insert_from_tbl(). The method copies the
# rows of a lazy table with one INSERT INTO ... SELECT, so the rows never
# reach R. These helpers change the SELECT of the lazy table instead.

# The columns that cs9 fills. `x` MUST NOT have them: cs9 adds
# auto_last_updated_datetime, the staging adds run_staging_columns, and the
# database gives cs9_stg_id.
insert_from_tbl_reserved <- c(
  "auto_last_updated_datetime",
  run_staging_columns,
  "cs9_stg_id"
)

# Stops when the columns of `x` hold a reserved column. It reads only
# colnames(x), so it runs no query.
insert_from_tbl_check_reserved <- function(x, label) {
  hit <- intersect(insert_from_tbl_reserved, colnames(x))
  if (length(hit) > 0) {
    stop(
      "cs9: in insert_from_tbl() for ",
      label,
      ", `x` has the column(s) ",
      paste(hit, collapse = ", "),
      ". cs9 fills these columns. Remove them from `x`.",
      call. = FALSE
    )
  }
  return(invisible(NULL))
}

# Adds auto_last_updated_datetime, the time of cstime::now_c(), to the lazy
# table `x`. On PostgreSQL, a text literal inside a subquery can reach a
# TIMESTAMP column with the type text, so the value is cast there. On SQLite
# it is the plain text value, as insert_data() stores it.
# dplyr::sql() makes the same object as dbplyr::sql(). cs9 does not import
# dbplyr.
stamp_lazy <- function(x, driver) {
  now <- cstime::now_c()
  if (identical(driver, "PostgreSQL Unicode")) {
    now <- dplyr::sql(paste0("CAST('", now, "' AS TIMESTAMP)"))
  }
  return(dplyr::mutate(x, auto_last_updated_datetime = !!now))
}

# Adds the four staging columns of this task run to the lazy table `x`. A
# copied row is an insert, so cs9_upsert is 0.
insert_from_tbl_stage_columns <- function(x) {
  return(dplyr::mutate(
    x,
    cs9_task = !!config$run$task,
    cs9_run_key = !!config$run$run_key,
    cs9_plan = !!run_plan_tag(),
    cs9_upsert = 0L
  ))
}

# The checks of DBPartitionedTableExtended_v9$insert_from_tbl() before any
# write. They read colnames(x) and run two small queries on the server, so the
# rows of `x` never reach R. Returns the partition values that `x` holds, as
# character.
#
# A row whose partition value is NULL or names no partition stops the copy.
# In SQL, `NULL IN (...)` is NULL and not TRUE, so the NULL test is separate.
# The message names at most 5 of the values, and prints NA as NULL.
#
# The column is named with dplyr::sym() rather than .data[[col]]. cs9 does not
# import rlang, so `.data` would be an undefined global in R CMD check.
insert_from_tbl_partitions <- function(x, col, partitions, label) {
  if (!col %in% colnames(x)) {
    stop(
      "cs9: in insert_from_tbl() for ",
      label,
      ", `x` has no partition column. Expected a column named '",
      col,
      "'.",
      call. = FALSE
    )
  }
  part <- dplyr::sym(col)
  partitions <- as.character(partitions)
  offending <- x |>
    dplyr::filter(is.na(!!part) | !(!!part %in% !!partitions)) |>
    dplyr::distinct(!!part) |>
    utils::head(5) |>
    dplyr::collect()
  if (nrow(offending) > 0) {
    values <- as.character(offending[[1]])
    values[is.na(values)] <- "NULL"
    stop(
      "cs9: in insert_from_tbl() for ",
      label,
      ", the partition column '",
      col,
      "' holds values that no partition covers: ",
      paste0(values, collapse = ", "),
      ". No row was written.",
      call. = FALSE
    )
  }
  present <- x |>
    dplyr::distinct(!!part) |>
    dplyr::collect()
  return(as.character(present[[1]]))
}
