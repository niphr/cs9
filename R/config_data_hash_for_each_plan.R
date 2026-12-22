# Every plan reads and writes this table. Outside a worker, each call closes
# the connection when it returns, as before 26.10.20. In a forked worker
# (config$in_parallel TRUE) it stays open, so the worker logs in once for all
# its plans, and closes it when the worker ends.
config_data_hash_close <- function() {
  if (!isTRUE(config$in_parallel)) {
    config$tables$config_data_hash_for_each_plan$disconnect()
  }
  return(invisible(NULL))
}

update_config_data_hash_for_each_plan <- function(
  task,
  index_plan,
  element_tag,
  element_hash = NULL,
  all_hash = NULL,
  date = NULL,
  datetime = NULL
) {
  on.exit(config_data_hash_close())

  if (!is.null(datetime)) {
    datetime <- as.character(datetime)
  }

  if (is.null(date) && is.null(datetime)) {
    date <- lubridate::today()
    # datetime is in the key, so it holds milliseconds.
    datetime <- datetime_ms(config_now())
  }
  if (is.null(date) && !is.null(datetime)) {
    date <- stringr::str_sub(datetime, 1, 10)
  }
  if (!is.null(date) && is.null(datetime)) {
    datetime <- paste0(date, " 00:01:00")
  }

  if (is.null(element_tag)) {
    element_tag <- "NULL"
  }
  if (is.null(element_hash)) {
    element_hash <- "NULL"
  }
  if (is.null(all_hash)) {
    all_hash <- "NULL"
  }

  to_upload <- data.table(
    "task" = task,
    "index_plan" = index_plan,
    "element_tag" = element_tag,
    "date" = date,
    "datetime" = datetime,
    "element_hash" = element_hash,
    "all_hash" = all_hash
  )
  return(config_write(config$tables$config_data_hash_for_each_plan, to_upload))
}

# The clock of update_config_data_hash_for_each_plan(). A test replaces it.
config_now <- function() {
  return(Sys.time())
}

#' Get Configuration Data Hash for Each Plan
#'
#' Retrieves data hash configuration entries from the database table. These
#' entries track data changes across surveillance task plans and elements.
#'
#' @param task Character string specifying the task name to filter by. If NULL,
#'   returns data for all tasks.
#' @param index_plan Integer specifying the plan index to filter by. If NULL,
#'   returns data for all plans.
#' @param element_tag Character string specifying the element tag to filter by.
#'   If NULL, returns data for all elements.
#'
#' @return A data.table containing the filtered hash configuration entries with
#'   columns: task, index_plan, element_tag, date, datetime, element_hash,
#'   all_hash.
#'
#' @examples
#' # A throwaway SQLite configuration, so the example needs no server
#' cs9::use_sqlite_default(file.path(tempdir(), "cs9_example"))
#'
#' # No task has run on this configuration, so the result is empty
#' get_config_data_hash_for_each_plan(task = "covid_analysis")
#'
#' # One plan of the task
#' get_config_data_hash_for_each_plan(task = "covid_analysis", index_plan = 1)
#'
#' @export
get_config_data_hash_for_each_plan <- function(
  task = NULL,
  index_plan = NULL,
  element_tag = NULL
) {
  on.exit(config_data_hash_close())

  if (!is.null(task)) {
    temp <- config$tables$config_data_hash_for_each_plan$tbl() |>
      dplyr::filter(task == !!task) |>
      dplyr::collect() |>
      as.data.table()
  } else {
    temp <- config$tables$config_data_hash_for_each_plan$tbl() |>
      dplyr::collect() |>
      as.data.table()
  }
  if (!is.null(index_plan)) {
    x_index_plan <- index_plan
    temp <- temp[index_plan == x_index_plan]
  }
  if (!is.null(element_tag)) {
    x_element_tag <- element_tag
    temp <- temp[element_tag == x_element_tag]
  }

  return(temp)
}

# this uses get_config_data_hash_for_each_plan to put it into plnr format
# i.e. hash$last_run and hash$last_run_elements$blah
get_last_run_data_hash_split_into_plnr_format <- function(
  task,
  index_plan,
  expected_element_tags = NULL
) {
  datetime <- NULL

  hash <- get_config_data_hash_for_each_plan(
    task = task,
    index_plan = index_plan
  )
  retval <- list()
  if (nrow(hash) == 0) {
    retval$last_run <- as.character(stats::runif(1))
    retval$last_run_elements <- list()
  } else {
    hash <- hash[datetime == max(datetime)]
    retval$last_run <- hash$all_hash[1]
    retval$last_run_elements <- list()
    for (i in seq_len(nrow(hash))) {
      retval$last_run_elements[[hash$element_tag[i]]] <- hash$element_hash[i]
    }
  }
  # if provided element names that we expect, check to make sure that they exist
  # if they don't exist, set to random
  for (i in expected_element_tags) {
    if (!i %in% names(retval$last_run_elements)) {
      retval$last_run_elements[[i]] <- as.character(stats::runif(1))
    }
  }

  return(retval)
}
