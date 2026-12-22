# Get Configuration Tasks Statistics

Retrieves runtime statistics and performance metrics for surveillance
tasks from the configuration database.

## Usage

``` r
get_config_tasks_stats(task = NULL, last_run = FALSE)
```

## Arguments

- task:

  Character string specifying the task name to filter by. If NULL,
  returns statistics for all tasks.

- last_run:

  If `TRUE`, only the latest run of each task, by `start_datetime`, in
  each surveillance system. If `FALSE`, every run.

## Value

A data.table with one row per run. The columns include `ss`, `task`,
`start_datetime`, `stop_datetime`, `runtime_minutes`,
`ram_all_cores_mb`, `ram_per_core_mb` and `status`, which is
`"succeeded"` or `"failed"`.

## Examples

``` r
# A throwaway SQLite configuration, so the example needs no server
cs9::use_sqlite_default(file.path(tempdir(), "cs9_example"))

# No task has run on this configuration, so the table is empty
names(get_config_tasks_stats())
#> Creating table config_tasks_stats
#>  [1] "auto_interactive"       "ss"                     "task"                  
#>  [4] "cs_version"             "implementation_version" "cores_n"               
#>  [7] "plans_n"                "analyses_n"             "start_date"            
#> [10] "start_datetime"         "stop_date"              "stop_datetime"         
#> [13] "runtime_minutes"        "ram_all_cores_mb"       "ram_per_core_mb"       
#> [16] "status"                

# The latest run of one task
get_config_tasks_stats(task = "covid_analysis", last_run = TRUE)
#> Empty data.table (0 rows and 16 cols): auto_interactive,ss,task,cs_version,implementation_version,cores_n...
```
