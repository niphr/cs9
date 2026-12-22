Task <- R6::R6Class(
  "Task",
  portable = FALSE,
  cloneable = TRUE,
  public = list(
    permission = NULL,
    plans = list(),
    tables = list(),
    cores = 1,
    upsert_at_end_of_each_plan = FALSE,
    insert_at_end_of_each_plan = FALSE,
    name = NULL,
    name_grouping = NULL,
    name_action = NULL,
    name_variant = NULL,
    update_plans_fn = NULL,
    action_before_fn = NULL,
    action_after_fn = NULL,
    ss = "unspecified",
    implementation_version = "unspecified",
    initialize = function(
      name_grouping = NULL,
      name_action = NULL,
      name_variant = NULL,
      permission = NULL,
      plans = NULL,
      update_plans_fn = NULL,
      tables,
      cores = 1,
      upsert_at_end_of_each_plan = FALSE,
      insert_at_end_of_each_plan = FALSE,
      action_before_fn = NULL,
      action_after_fn = NULL,
      fixed_plans_fn = NULL
    ) {
      private$fixed_plans_fn <- fixed_plans_fn
      self$name <- paste0(
        c(name_grouping, name_action, name_variant),
        collapse = "_"
      )
      self$name_grouping <- name_grouping
      self$name_action <- name_action
      self$name_variant <- name_variant
      self$permission <- permission
      self$plans <- plans
      self$update_plans_fn <- update_plans_fn
      self$tables <- tables
      self$cores <- cores
      self$upsert_at_end_of_each_plan <- upsert_at_end_of_each_plan
      self$insert_at_end_of_each_plan <- insert_at_end_of_each_plan
      self$action_before_fn <- action_before_fn
      return(self$action_after_fn <- action_after_fn)
    },
    insert_first_last_analysis = function() {
      if (!private$needs_first_last_analysis()) {
        return()
      }

      plan_n <- length(self$plans)
      for (i in seq_along(self$plans)) {
        analysis_n <- length(self$plans[[i]]$analyses)
        for (j in seq_len(analysis_n)) {
          self$plans[[i]]$set_use_foreach(FALSE)
          argset <- self$plans[[i]]$analyses[[j]]$argset
          argset$index_plan <- i
          argset$index_analysis <- j
          argset$first_analysis <- i == 1 && j == 1
          argset$last_analysis <- i == plan_n && j == analysis_n
          argset$within_plan_first_analysis <- j == 1
          argset$within_plan_last_analysis <- j == analysis_n
          self$plans[[i]]$analyses[[j]]$argset <- argset
        }
      }
      return(invisible(NULL))
    },
    # A task with a plan analysis builds its plans with update_plans_fn.
    # get_task() and the shortcut_get_*() methods build them once and then
    # reuse them, so the plan indexes stay the same between interactive calls.
    # SurveillanceSystem_v9$run_task() passes replan = TRUE, because the data
    # that the plan analysis reads can change between two runs in one session.
    # A task with fixed plans builds them again with fixed_plans_fn when
    # replan = TRUE, so that argset$today is the date of the run and not the
    # date of registration. update_plans_fn stays NULL for that task, because
    # callers read a non-NULL update_plans_fn as "this task has a plan
    # analysis".
    update_plans = function(replan = FALSE) {
      if (!is.null(self$update_plans_fn) && (replan || !private$plans_built)) {
        message(glue::glue("Updating plans..."))
        self$plans <- self$update_plans_fn()
        private$plans_built <- TRUE
      } else if (replan && !is.null(private$fixed_plans_fn)) {
        self$plans <- private$fixed_plans_fn()
      }
      return(self$insert_first_last_analysis())
    },
    num_plans = function() {
      return(length(self$plans))
    },
    num_analyses = function() {
      retval <- 0
      for (i in seq_along(plans)) {
        retval <- retval + plans[[i]]$x_length()
      }
      return(retval)
    },
    # `run_key` names the run. A run with a key stages its writes and
    # publishes them after the last plan. A second call with the same key
    # resumes the first: it skips each plan that the first call finished,
    # except plan 1, and publishes once. After a publish that committed a
    # part, it runs no plan and publishes the rest. NULL stages nothing: the
    # run writes its tables directly, as before 26.10.14. A run with a key
    # always builds
    # its plans again, so every attempt compares its plan list with the list
    # of the first attempt. Without a key, `replan = TRUE` builds the
    # plans again, after the run has its date. SurveillanceSystem_v9$run_task()
    # passes it.
    run = function(cores = self$cores, run_key = NULL, replan = FALSE) {
      # `cores` MAY be a function with no arguments. It is called here, so it
      # reads its settings when the task runs. A runner that sets
      # `self$cores <- 1` replaces the function.
      if (is.function(cores)) {
        cores <- cores()
      }

      status <- "failed"
      start_datetime <- lubridate::now()
      on.exit({
        if (status == "failed") {
          ram_max_used_mb <- 0
        }
        update_config_tasks_stats(
          ss = self$ss,
          task = self$name,
          implementation_version = self$implementation_version,
          cores_n = cores,
          plans_n = self$num_plans(),
          analyses_n = self$num_analyses(),
          start_datetime = start_datetime,
          stop_datetime = lubridate::now(),
          ram_all_cores_mb = round(ram_max_used_mb, 1),
          ram_per_core_mb = round(ram_max_used_mb / cores, 1),
          status = status
        )
      })
      # PostgreSQL shows the context as the application_name of each session
      # that csdb opens. The run itself is "<task>|parent", and each plan sets
      # "<task>|<plan>". The caller gets its own context back at the end.
      outer_context <- csdb::csdb_set_context(paste0(self$name, "|parent"))
      on.exit(csdb::csdb_set_context(outer_context), add = TRUE)

      # task <- tm_get_task("analysis_norsyss_qp_gastro")
      message(glue::glue("task: {self$name}"))
      if (!is.null(self$permission)) {
        if (!self$permission$has_permission()) {
          return(NULL)
        }
      }

      upsert_at_end_of_each_plan <- self$upsert_at_end_of_each_plan

      # A run with a run_key stages every write to the task's own tables, and
      # publishes them after the last plan. See R/run_state.R.
      # A run inside the action of another run does not see the outer date.
      # The outer run gets its date back when this run ends.
      outer_today <- config$run_today
      config$run_today <- NULL
      on.exit(config$run_today <- outer_today, add = TRUE)
      run <- run_begin(self$name, self$tables, run_key)
      on.exit(run_end(run), add = TRUE)
      if (isTRUE(run$published)) {
        message(glue::glue(
          "Run '{run$run_key}' of task {self$name} is published. Nothing to do."
        ))
        ram_max_used_mb <- 0
        status <- "succeeded"
        return(invisible(NULL))
      }
      config$run <- run
      # A plan MAY read published tables only, so staged_tbl() stops here.
      # A keyed run always builds its plans again: see the comment above.
      config$planning <- TRUE
      self$update_plans(replan = replan || !is.null(run_key))
      config$planning <- FALSE

      # An earlier attempt committed a part of the publish. Every plan and
      # action_after_fn ran before that publish started. This attempt builds
      # the plans and stops when the plan list changed, as every attempt does.
      # Then it runs no plan and no action, and publishes what is still
      # staged. Plan 1 would otherwise run again, and its operations would
      # delete rows that the earlier attempt published.
      if (isTRUE(run$publishing)) {
        private$publish_rest(run)
        ram_max_used_mb <- 0
        status <- "succeeded"
        return(private$revoke_permission())
      }

      update_config_log(
        ss = self$ss,
        task = self$name,
        message = glue::glue(
          "Running task={self$name} with plans={length(self$plans)} and analyses={self$num_analyses()}"
        )
      )
      if (self$num_analyses() == 0) {
        message("Quitting because there is nothing to do (0 analyses)")
        return()
      }

      to_run <- private$plans_to_run(run)
      if (private$is_sequential(cores)) {
        cores <- 1
      }

      if (!is.null(self$action_before_fn)) {
        message("Running action_before_fn")
        self$action_before_fn()
      }

      ram_max_used_mb <- private$run_plans(to_run, cores)

      data.table::setDTthreads()

      private$finish_run(run)

      status <- "succeeded"
      return(private$revoke_permission())
    }
  ),
  private = list(
    plans_built = FALSE,
    fixed_plans_fn = NULL,
    # The id of each plan in the run in progress. See R/run_state.R.
    plan_ids = NULL,
    # A task from add_task() gets index, today and yesterday from cs9.
    injected_fields = function() {
      return(run_injected_fields(
        !is.null(self$update_plans_fn) || !is.null(private$fixed_plans_fn)
      ))
    },
    # FALSE when there is no argset to mark, or when the first one is marked.
    needs_first_last_analysis = function() {
      if (length(self$plans) == 0) {
        return(FALSE)
      }
      analyses <- self$plans[[1]]$analyses
      if (length(analyses) == 0 || is.null(analyses[[1]]$argset)) {
        return(FALSE)
      }
      return(is.null(analyses[[1]]$argset$first_analysis))
    },
    revoke_permission = function() {
      if (is.null(self$permission)) {
        return(invisible(NULL))
      }
      return(self$permission$revoke_permission())
    },
    # Publishes what an earlier attempt left staged. See run().
    publish_rest = function(run) {
      run_check_plan_set(
        run$conn$autoconnection,
        config$run,
        run_plan_ids(self$plans, private$injected_fields(), self$name)
      )
      message(glue::glue(
        "Run '{run$run_key}' of task {self$name} is partly published. ",
        "This attempt publishes the rest."
      ))
      run_publish_timed(config$run, self$tables)
      return(invisible(NULL))
    },
    # Sets private$plan_ids and prepares the staging of a keyed run.
    plans_to_run = function(run) {
      # TRUE for each plan that this attempt runs. An attempt that resumes an
      # earlier one skips the plans it finished, except plan 1.
      to_run <- rep(TRUE, length(self$plans))
      private$plan_ids <- NULL
      if (!is.null(run)) {
        private$plan_ids <- run_plan_ids(
          self$plans,
          private$injected_fields(),
          self$name
        )
        config$run$first_plan <- private$plan_ids[1]
        # The staged tables only: a table that is set aside has no staging.
        to_run <- run_prepare(
          config$run,
          private$plan_ids,
          run_targets(self$tables)$targets
        )
        if (!all(to_run)) {
          message(glue::glue(
            "Resuming run '{run$run_key}': {sum(!to_run)} of ",
            "{length(to_run)} plans are done and are skipped"
          ))
        }
      }
      return(to_run)
    },
    # A run with 1 to 3 plans has no middle plans to run in parallel. In
    # theory, the inner loop of a single plan should be parallelized, but this
    # is not implemented yet.
    is_sequential = function(cores) {
      return(cores == 1 || length(self$plans) <= 3 || interactive())
    },
    # Runs the plans of this attempt, in parallel when `cores` is not 1.
    # Returns the peak memory use in MB.
    run_plans = function(to_run, cores) {
      a0 <- Sys.time()

      if (cores == 1) {
        message(glue::glue(
          "plans=sequential, argset=sequential with cores={cores}"
        ))
        ram_max_used_mb <- private$run_plans_sequentially(to_run, cores)
      } else {
        message(glue::glue(
          "plans=multicore, analyses=sequential with cores={cores}"
        ))
        ram_max_used_mb <- private$run_plans_in_parallel(to_run, cores)
      }

      b1 <- Sys.time()
      message(
        "Task ran in ",
        round(as.numeric(difftime(b1, a0, units = "mins")), 1),
        " mins\n"
      )
      return(ram_max_used_mb)
    },
    # Returns the peak memory use in MB.
    run_plans_sequentially = function(to_run, cores) {
      # not running in parallel
      progressr::with_progress(
        {
          pb <- progressr::progressor(steps = self$num_analyses())
          private$run_sequential(
            plans_index = which(to_run),
            tables = self$tables,
            upsert_at_end_of_each_plan = self$upsert_at_end_of_each_plan,
            insert_at_end_of_each_plan = self$insert_at_end_of_each_plan,
            pb = pb,
            cores = cores
          )
        },
        handlers = progressr_handler(),
        interval = 10,
        delay_stdout = FALSE,
        delay_conditions = ""
      )

      return(gc(reset = FALSE)[, 6] |> sum())
    },
    # Plan 1 and the last plan run alone, and the middle plans in parallel.
    # Returns the peak memory use in MB, times `cores`.
    run_plans_in_parallel = function(to_run, cores) {
      a0 <- Sys.time()
      message(
        "Running plans 1 and ",
        length(self$plans),
        " sequentially, and 2:",
        length(self$plans) - 1,
        " in parallel\n"
      )

      message("*****")
      message("*****")
      message(
        "***** Running plan 1 sequentially at ",
        lubridate::now(),
        " *****"
      )
      # pb <- progressr::progressor(steps = self$plans[[1]]$x_length())
      private$run_sequential(
        plans_index = 1,
        tables = self$tables,
        upsert_at_end_of_each_plan = self$upsert_at_end_of_each_plan,
        insert_at_end_of_each_plan = self$insert_at_end_of_each_plan,
        cores = cores
      )
      b0 <- Sys.time()
      message(
        "\nPlan 1 ran in ",
        round(as.numeric(difftime(b0, a0, units = "mins")), 1),
        " mins\n"
      )

      message("*****")
      message("*****")
      message(
        "***** Running plans 2:",
        (length(self$plans) - 1),
        " in parallel at ",
        lubridate::now(),
        " *****"
      )

      middle <- 2:(length(self$plans) - 1)
      middle <- middle[to_run[middle]]
      if (length(middle) > 0) {
        private$run_parallel_plans(
          plans_index = middle,
          tables = self$tables,
          upsert_at_end_of_each_plan = self$upsert_at_end_of_each_plan,
          insert_at_end_of_each_plan = self$insert_at_end_of_each_plan,
          cores = cores
        )
      }

      message("\n*****")
      message("*****")
      message(
        "***** Running plan ",
        length(self$plans),
        " sequentially at ",
        lubridate::now(),
        " *****"
      )
      a1 <- Sys.time()
      private$run_sequential(
        plans_index = which(to_run)[which(to_run) == length(self$plans)],
        tables = self$tables,
        upsert_at_end_of_each_plan = self$upsert_at_end_of_each_plan,
        insert_at_end_of_each_plan = self$insert_at_end_of_each_plan,
        cores = cores
      )
      b1 <- Sys.time()
      message(
        "\nPlan ",
        length(self$plans),
        " ran in ",
        round(as.numeric(difftime(b1, a1, units = "mins")), 1),
        " mins"
      )

      ram_max_used_mb <- gc(reset = FALSE)[, 6] |> sum()
      return(ram_max_used_mb * cores)
    },
    # action_after_fn, and then the publish of a keyed run.
    finish_run = function(run) {
      if (!is.null(self$action_after_fn)) {
        message("Running action_after_fn")
        if (!is.null(run)) {
          config$run$plan_id <- run_after_plans
        }
        self$action_after_fn()
      }

      if (!is.null(run)) {
        run_publish_timed(config$run, self$tables)
      }
      return(invisible(NULL))
    },
    # Runs one plan and writes the data that its analyses returned. `retval`
    # stays local to this method, so each reassignment frees the earlier copy.
    run_and_write_plan = function(
      x,
      data,
      tables,
      upsert_at_end_of_each_plan,
      insert_at_end_of_each_plan,
      verbose
    ) {
      retval <- x$run_all_with_data(data = data, tables = tables)

      if (upsert_at_end_of_each_plan) {
        retval <- csutil::unnest_dfs_within_list_of_fully_named_lists(
          retval,
          returned_name_when_dfs_are_not_nested = "output",
          use.names = TRUE,
          fill = TRUE
        )
        for (df_name in names(retval)) {
          tables[[df_name]]$upsert_data(retval[[df_name]], verbose = verbose)
        }
      }
      if (insert_at_end_of_each_plan) {
        retval <- csutil::unnest_dfs_within_list_of_fully_named_lists(
          retval,
          returned_name_when_dfs_are_not_nested = "output",
          use.names = TRUE,
          fill = TRUE
        )
        for (df_name in names(retval)) {
          tables[[df_name]]$insert_data(retval[[df_name]], verbose = verbose)
        }
      }
      return(invisible(NULL))
    },
    run_sequential = function(
      plans_index,
      tables,
      upsert_at_end_of_each_plan,
      insert_at_end_of_each_plan,
      pb = NULL,
      cores
    ) {
      # for (s in tables) s$connect()
      for (i in seq_along(self$plans[plans_index])) {
        if (!is.null(pb)) {
          self$plans[plans_index][[i]]$set_progressor(pb)
        }
        config$plan_attempt_index <- 1
        if (!is.null(config$run)) {
          config$run$plan_id <- private$plan_ids[plans_index[i]]
        }
        run_set_context(paste0(self$name, "|", plans_index[i]), tables)

        if (length(plans_index) == 1 && is.null(pb)) {
          verbose <- TRUE
        } else {
          verbose <- FALSE
        }

        data <- self$plans[plans_index][[i]]$get_data()
        hashes <- data$hash
        last_run_hashes <- get_last_run_data_hash_split_into_plnr_format(
          task = self$name,
          index_plan = plans_index[i],
          expected_element_tags = names(data$hash$current_elements)
        )
        data$hash$last_run <- last_run_hashes$last_run
        data$hash$last_run_elements <- last_run_hashes$last_run_elements

        private$run_and_write_plan(
          self$plans[plans_index][[i]],
          data,
          tables,
          upsert_at_end_of_each_plan,
          insert_at_end_of_each_plan,
          verbose = verbose
        )

        update_config_data_hash_for_each_plan(
          task = self$name,
          index_plan = plans_index[i],
          element_tag = names(hashes$current_elements),
          element_hash = unlist(hashes$current_elements),
          all_hash = hashes$current
        )
        rm("data")
        # The done mark comes after every write of the plan.
        if (!is.null(config$run)) {
          run_mark_plan_done(config$run$plan_id, tables)
          config$run$plan_id <- NULL
        }
        csdb::csdb_set_context(paste0(self$name, "|parent"))
      }
      # The sweep closes every connection of the task's tables and of the
      # config tables, so no worker inherits one of them open. It leaves the
      # run connection of a keyed run open, config$run$conn: it holds the
      # advisory lock of the task, and closing it releases the lock. A worker
      # never uses that connection and never closes it. See
      # private$run_parallel_worker().
      for (s in tables) {
        s$disconnect()
      }
      for (s in config$tables) {
        s$disconnect()
      }
      return(invisible(NULL))
    },
    # The middle plans. This forks `cores` workers once, or one per plan when
    # there are fewer plans. Each worker takes the next plan from a queue,
    # runs it and records its result, until no plan is left. See
    # R/parallel_plans.R. run_sequential() closed every connection of this
    # process before, so no worker inherits an open connection.
    run_parallel_plans = function(
      plans_index,
      tables,
      upsert_at_end_of_each_plan,
      insert_at_end_of_each_plan,
      cores
    ) {
      queue <- parallel_queue_new()
      on.exit(unlink(queue, recursive = TRUE), add = TRUE)
      workers <- min(cores, length(plans_index))
      y <- pbmcapply::pbmclapply(
        seq_len(workers),
        function(
          worker,
          tables,
          upsert_at_end_of_each_plan,
          insert_at_end_of_each_plan
        ) {
          return(private$run_parallel_worker(
            queue,
            plans_index,
            tables,
            upsert_at_end_of_each_plan,
            insert_at_end_of_each_plan
          ))
        },
        tables = tables,
        upsert_at_end_of_each_plan = upsert_at_end_of_each_plan,
        insert_at_end_of_each_plan = insert_at_end_of_each_plan,
        ignore.interactive = TRUE,
        mc.cores = workers,
        # One element of X per worker, so each worker forks once.
        mc.preschedule = TRUE,
        mc.style = "ETA",
        mc.substyle = 2
      )
      config$in_parallel <- FALSE # this will allow TABLOCK in in/upserts
      if (!is.null(config$run)) {
        config$run$plan_id <- NULL
      }
      csdb::csdb_set_context(paste0(self$name, "|parent"))

      # The error holds the message of every failed plan, in plan order, and
      # then the error of each worker that stopped outside a plan.
      labels <- vapply(
        self$plans[plans_index],
        function(x) paste0(x$get_argset(1)$index, ""),
        character(1)
      )
      failed <- parallel_queue_failures(queue, labels)
      if (length(failed) > 0) {
        stopped <- vapply(y, function(x) inherits(x, "try-error"), logical(1))
        stop(
          "Error running in parallel: ",
          length(failed),
          " of ",
          length(plans_index),
          " parallel plans failed.\n",
          paste(
            c(failed, vapply(y[stopped], function(x) x[1], character(1))),
            collapse = "\n"
          ),
          call. = FALSE
        )
      }
      return(invisible(NULL))
    },
    # One forked worker. It keeps its connections from one plan to the next,
    # and closes them when it ends. Each plan runs as a plan in its own fork
    # ran before 26.10.20.
    run_parallel_worker = function(
      queue,
      plans_index,
      tables,
      upsert_at_end_of_each_plan,
      insert_at_end_of_each_plan
    ) {
      # The run connection of a keyed run stays open across the fork, because
      # it holds the lock of the task. A worker MUST NOT use it, and MUST NOT
      # call DBI::dbDisconnect() on it: both processes share its socket, and
      # a close from the worker would end the session of the main process
      # and release the lock. run_connection() gives a worker a connection of
      # a staged table instead. This reference keeps the inherited handle
      # reachable, so the garbage collector of the worker never runs the
      # finalizer that closes it.
      inherited_run_conn <- config$run$conn
      # This process opened these connections itself, after the fork. The
      # inherited run connection is not among them.
      on.exit(
        {
          for (s in tables) {
            s$disconnect()
          }
          for (s in config$tables) {
            s$disconnect()
          }
        },
        add = TRUE
      )
      config$in_parallel <- TRUE # this will stop TABLOCK from being used in in/upserts
      data.table::setDTthreads(1)
      repeat {
        position <- parallel_queue_take(queue)
        if (position > length(plans_index)) {
          break
        }
        x <- self$plans[[plans_index[position]]]
        x$set_verbose(FALSE)
        message(".")

        # this tries to set a different seed for each parallel run
        # so that there isn't a race condition in any of the parallel
        # processes
        set.seed(x$get_argset(1)$index)

        # Each plan runs once. The scheduler retries the whole task.
        config$plan_attempt_index <- 1
        # The id from the argsets, as run_plan_ids() computed it.
        if (!is.null(config$run)) {
          config$run$plan_id <- run_plan_id(x, private$injected_fields())
        }
        result <- private$run_parallel_plan(
          x,
          plans_index[position],
          tables,
          upsert_at_end_of_each_plan,
          insert_at_end_of_each_plan
        )
        if (!is.null(config$run)) {
          config$run$plan_id <- NULL
        }
        parallel_queue_result(queue, position, result)

        # ***************************** #
        # NEVER DELETE gc()             #
        # IT CAUSES 2x SPEEDUP          #
        # AND 10x MEMORY EFFICIENCY     #
        gc() #
        # ***************************** #
      }
      return(invisible(NULL))
    },
    # One plan in a worker. An error ends the plan, not the worker.
    run_parallel_plan = function(
      x,
      index_plan,
      tables,
      upsert_at_end_of_each_plan,
      insert_at_end_of_each_plan
    ) {
      return(tryCatch(
        {
          run_set_context(paste0(self$name, "|", index_plan), tables)
          data <- x$get_data()
          hashes <- data$hash
          last_run_hashes <- get_last_run_data_hash_split_into_plnr_format(
            task = self$name,
            index_plan = x$get_argset(1)$index_plan,
            expected_element_tags = names(data$hash$current_elements)
          )
          data$hash$last_run <- last_run_hashes$last_run
          data$hash$last_run_elements <- last_run_hashes$last_run_elements

          private$run_and_write_plan(
            x,
            data,
            tables,
            upsert_at_end_of_each_plan,
            insert_at_end_of_each_plan,
            verbose = FALSE
          )

          # this might break things!!!!!!
          update_config_data_hash_for_each_plan(
            task = self$name,
            index_plan = x$get_argset(1)$index_plan,
            element_tag = names(hashes$current_elements),
            element_hash = unlist(hashes$current_elements),
            all_hash = hashes$current
          )
          rm("data")
          # The done mark comes after every write of the plan.
          if (!is.null(config$run)) {
            run_mark_plan_done(config$run$plan_id, tables)
          }
          list(error = FALSE, msg = "succeeded")
        },
        error = function(e) {
          return(list(
            error = TRUE,
            msg = parallel_plan_error(x$get_argset(1)$index, e$message)
          ))
        }
      ))
    },
    # run_parallel = function(plans_index, tables, upsert_at_end_of_each_plan, insert_at_end_of_each_plan, pb){
    #   y <- foreach(x = self$plans[plans_index]) %dopar% {
    #     data.table::setDTthreads(1)
    #
    #     for (s in tables) s$connect()
    #     x$set_progressor(pb)
    #     retval <- x$run_all(tables = tables)
    #
    #     if (upsert_at_end_of_each_plan) {
    #       retval <- rbindlist(retval)
    #       tables$output$upsert_data(retval, verbose = F)
    #     }
    #
    #     if (insert_at_end_of_each_plan) {
    #       retval <- rbindlist(retval)
    #       tables$output$insert_data(retval, verbose = F)
    #     }
    #     rm("retval")
    #     for (s in tables) s$db_disconnect()
    #
    #     # ***************************** #
    #     # NEVER DELETE gc()             #
    #     # IT CAUSES 2x SPEEDUP          #
    #     # AND 10x MEMORY EFFICIENCY     #
    #     gc() #
    #     # ***************************** #
    #     1
    #   }
    # },
    run_parallel = function(
      plans_index,
      tables,
      upsert_at_end_of_each_plan,
      insert_at_end_of_each_plan,
      pb
    ) {
      # y <- future.apply::future_lapply(
      #   self$plans[plans_index],
      #   function(x, tables, upsert_at_end_of_each_plan, insert_at_end_of_each_plan, pb){
      #     data.table::setDTthreads(1)
      #
      #     for (s in tables) s$connect()
      #     x$set_progressor(pb)
      #     retval <- x$run_all(tables = tables)
      #
      #     if (upsert_at_end_of_each_plan) {
      #       retval <- rbindlist(retval)
      #       tables$output$upsert_data(retval, verbose = F)
      #     }
      #
      #     if (insert_at_end_of_each_plan) {
      #       retval <- rbindlist(retval)
      #       tables$output$insert_data(retval, verbose = F)
      #     }
      #     rm("retval")
      #     for (s in tables) s$db_disconnect()
      #
      #     # ***************************** #
      #     # NEVER DELETE gc()             #
      #     # IT CAUSES 2x SPEEDUP          #
      #     # AND 10x MEMORY EFFICIENCY     #
      #     gc() #
      #     # ***************************** #
      #     1
      #   },
      #   tables = tables,
      #   upsert_at_end_of_each_plan = upsert_at_end_of_each_plan,
      #   insert_at_end_of_each_plan = insert_at_end_of_each_plan,
      #   pb = pb
      # )
      return(
        y <- pbmcapply::pbmcmapply(
          function(
            x,
            tables,
            upsert_at_end_of_each_plan,
            insert_at_end_of_each_plan,
            pb
          ) {
            data.table::setDTthreads(1)

            # for (s in tables) s$connect()
            x$set_progressor(pb)
            retval <- x$run_all(tables = tables)

            if (upsert_at_end_of_each_plan) {
              retval <- rbindlist(retval)
              tables$output$upsert_data(retval, verbose = FALSE)
            }

            if (insert_at_end_of_each_plan) {
              retval <- rbindlist(retval)
              tables$output$insert_data(retval, verbose = FALSE)
            }
            rm("retval")
            # for (s in tables) s$db_disconnect()

            # ***************************** #
            # NEVER DELETE gc()             #
            # IT CAUSES 2x SPEEDUP          #
            # AND 10x MEMORY EFFICIENCY     #
            gc() #
            # ***************************** #
            return(1)
          },
          self$plans[plans_index],
          MoreArgs = list(
            tables,
            upsert_at_end_of_each_plan,
            insert_at_end_of_each_plan,
            pb
          ),
          ignore.interactive = TRUE,
          mc.cores = 2
        )
      )
      # y <- foreach(x = self$plans[plans_index]) %dopar% {
      #   data.table::setDTthreads(1)
      #
      #   for (s in tables) s$connect()
      #   x$set_progressor(pb)
      #   retval <- x$run_all(tables = tables)
      #
      #   if (upsert_at_end_of_each_plan) {
      #     retval <- rbindlist(retval)
      #     tables$output$upsert_data(retval, verbose = F)
      #   }
      #
      #   if (insert_at_end_of_each_plan) {
      #     retval <- rbindlist(retval)
      #     tables$output$insert_data(retval, verbose = F)
      #   }
      #   rm("retval")
      #   for (s in tables) s$db_disconnect()
      #
      #   # ***************************** #
      #   # NEVER DELETE gc()             #
      #   # IT CAUSES 2x SPEEDUP          #
      #   # AND 10x MEMORY EFFICIENCY     #
      #   gc() #
      #   # ***************************** #
      #   1
      # }
    }
  )
)
