update_config_tasks_stats <- function(
  ss = "unspecified",
  task,
  implementation_version = "unspecified",
  cores_n,
  plans_n,
  analyses_n,
  start_datetime,
  stop_datetime,
  ram_all_cores_mb,
  ram_per_core_mb,
  status
) {
  stopifnot(status %in% c("succeeded", "failed"))

  runtime_minutes <- round(
    as.numeric(difftime(stop_datetime, start_datetime, units = "min")),
    2
  )

  # start_datetime is in the key, so it holds milliseconds.
  start_datetime <- datetime_ms(start_datetime)
  start_date <- stringr::str_sub(start_datetime, 1, 10)

  stop_datetime <- datetime_ms(stop_datetime)
  stop_date <- stringr::str_sub(stop_datetime, 1, 10)

  to_upload <- data.table(
    auto_interactive = ifelse(config$is_auto, "auto", "interactive"),
    ss = ss,
    task = task,
    cs_version = utils::packageDescription("cs9", fields = "Version"),
    implementation_version = implementation_version,
    cores_n = cores_n,
    plans_n = plans_n,
    analyses_n = analyses_n,
    start_date = start_date,
    start_datetime = start_datetime,
    stop_date = stop_date,
    stop_datetime = stop_datetime,
    runtime_minutes = runtime_minutes,
    ram_all_cores_mb = ram_all_cores_mb,
    ram_per_core_mb = ram_per_core_mb,
    status = status
  )
  return(config_write(config$tables$config_tasks_stats, to_upload))
}

#' Get Configuration Tasks Statistics
#'
#' Retrieves runtime statistics and performance metrics for surveillance tasks
#' from the configuration database.
#'
#' @param task Character string specifying the task name to filter by. If NULL,
#'   returns statistics for all tasks.
#' @param last_run If `TRUE`, only the latest run of each task, by
#'   `start_datetime`, in each surveillance system. If `FALSE`, every run.
#'
#' @return A data.table with one row per run. The columns include `ss`, `task`,
#'   `start_datetime`, `stop_datetime`, `runtime_minutes`, `ram_all_cores_mb`,
#'   `ram_per_core_mb` and `status`, which is `"succeeded"` or `"failed"`.
#'
#' @examples
#' # A throwaway SQLite configuration, so the example needs no server
#' cs9::use_sqlite_default(file.path(tempdir(), "cs9_example"))
#'
#' # No task has run on this configuration, so the table is empty
#' names(get_config_tasks_stats())
#'
#' # The latest run of one task
#' get_config_tasks_stats(task = "covid_analysis", last_run = TRUE)
#'
#' @export
get_config_tasks_stats <- function(task = NULL, last_run = FALSE) {
  if (!is.null(task)) {
    temp <- config$tables$config_tasks_stats$tbl() |>
      dplyr::filter(task == !!task) |>
      dplyr::collect() |>
      as.data.table()
  } else {
    temp <- config$tables$config_tasks_stats$tbl() |>
      dplyr::collect() |>
      as.data.table()
  }
  if (last_run) {
    data.table::setorderv(temp, "start_datetime")
    temp <- unique(temp, by = c("ss", "task"), fromLast = TRUE)
  }
  return(temp)
}
