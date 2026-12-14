# Package index

## Core Classes

Main R6 classes for surveillance system architecture

- [`SurveillanceSystem_v9`](https://niphr.github.io/cs9/reference/SurveillanceSystem_v9.md)
  : A Surveillance System Object
- [`TaskJob`](https://niphr.github.io/cs9/reference/TaskJob.md) :
  TaskJob R6 Class

## Configuration Management

Functions for logging and configuration tracking

- [`config`](https://niphr.github.io/cs9/reference/config.md) :
  Flags/values to be used in the 'dashboards' scene
- [`update_config_log()`](https://niphr.github.io/cs9/reference/update_config_log.md)
  : Update Configuration Log
- [`get_config_log()`](https://niphr.github.io/cs9/reference/get_config_log.md)
  : Get Configuration Log
- [`get_config_data_hash_for_each_plan()`](https://niphr.github.io/cs9/reference/get_config_data_hash_for_each_plan.md)
  : Get Configuration Data Hash for Each Plan
- [`get_config_tables_last_updated()`](https://niphr.github.io/cs9/reference/get_config_tables_last_updated.md)
  : Get Configuration Tables Last Updated
- [`get_config_tasks_stats()`](https://niphr.github.io/cs9/reference/get_config_tasks_stats.md)
  : Get Configuration Tasks Statistics

## Environment Setup

Environment validation, diagnostics, and reloading the database
configuration

- [`check_environment_setup()`](https://niphr.github.io/cs9/reference/check_environment_setup.md)
  : Check Environment Setup
- [`reload_db_config()`](https://niphr.github.io/cs9/reference/reload_db_config.md)
  : Reload the database configuration from the environment
- [`use_sqlite_default()`](https://niphr.github.io/cs9/reference/use_sqlite_default.md)
  : Use SQLite databases in one directory as the database configuration

## File and Path Management

Utilities for managing directories and file paths

- [`path()`](https://niphr.github.io/cs9/reference/path.md) : Get
  Results Folder Path
- [`path_put()`](https://niphr.github.io/cs9/reference/path_put.md) :
  Upload a file under CS9_PATH to the same path on the share
- [`path_get()`](https://niphr.github.io/cs9/reference/path_get.md) :
  Download a file or a folder under CS9_PATH from the same path on the
  share
- [`path_ls()`](https://niphr.github.io/cs9/reference/path_ls.md) : List
  the entries of a folder on the share
- [`create_folder_if_doesnt_exist()`](https://niphr.github.io/cs9/reference/create_folder_if_doesnt_exist.md)
  : Create Folder If It Doesn't Exist
- [`create_latest_folder()`](https://niphr.github.io/cs9/reference/create_latest_folder.md)
  : Create Latest Folder

## Data Processing Utilities

Helper functions for data manipulation and filtering

- [`mandatory_db_filter()`](https://niphr.github.io/cs9/reference/mandatory_db_filter.md)
  : Filter surveillance data by standard epidemiological dimensions

## Synthetic Data

Generators and time columns for synthetic tables

- [`synthetic_grid_generator()`](https://niphr.github.io/cs9/reference/synthetic_grid_generator.md)
  : A generator that gives one row per combination of world elements
- [`synthetic_weeks()`](https://niphr.github.io/cs9/reference/synthetic_weeks.md)
  [`synthetic_years()`](https://niphr.github.io/cs9/reference/synthetic_weeks.md)
  : The time columns of weeks and of isoyears

## Task Management

Functions for running and managing surveillance tasks

- [`run_task_sequentially_as_rstudio_job_using_load_all()`](https://niphr.github.io/cs9/reference/run_task_sequentially_as_rstudio_job_using_load_all.md)
  : Run a Task Sequentially as an RStudio Job
- [`run_task_sequentially_as_callr_bg_using_load_all()`](https://niphr.github.io/cs9/reference/run_task_sequentially_as_callr_bg_using_load_all.md)
  : Run a cs9 task in a background process, streaming its output live
- [`run_task_detached()`](https://niphr.github.io/cs9/reference/run_task_detached.md)
  : Run a cs9 task in a detached process
- [`run_today()`](https://niphr.github.io/cs9/reference/run_today.md) :
  The date of the task run
- [`run_discard()`](https://niphr.github.io/cs9/reference/run_discard.md)
  : Discard the staged work of the task run
- [`compare_staged_to_live()`](https://niphr.github.io/cs9/reference/compare_staged_to_live.md)
  : Compare the staged rows of a task run with the live rows
- [`check_staged_against_live()`](https://niphr.github.io/cs9/reference/check_staged_against_live.md)
  : Check a comparison of staged and live rows against rules
