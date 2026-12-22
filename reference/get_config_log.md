# Get Configuration Log

Retrieves configuration log entries from the `config_log` table with
optional filtering by surveillance system identifier, task name, and
date range.

## Usage

``` r
get_config_log(ss = NULL, task = NULL, start_date = NULL, end_date = NULL)
```

## Arguments

- ss:

  Character. Surveillance system identifier to filter by. Defaults to
  `NULL` (no filtering).

- task:

  Character. Task name to filter by. Defaults to `NULL` (no filtering).

- start_date:

  Character. Start date (`YYYY-MM-DD`) for filtering log entries.
  Defaults to `NULL`.

- end_date:

  Character. End date (`YYYY-MM-DD`) for filtering log entries. Defaults
  to `NULL`.

## Value

A `data.table` containing the filtered log entries.

## Details

The function retrieves entries from the `config_log` table in the
current configuration. The function applies `start_date` and `end_date`
to the `date` column of the log entries. Both bounds are inclusive.

## Examples

``` r
# A throwaway SQLite configuration, so the example needs no server
cs9::use_sqlite_default(file.path(tempdir(), "cs9_example"))
update_config_log(ss = "weather", task = "data_import", message = "Done.")
#> Done.
#> Creating table config_log

# All log entries
get_config_log()
#>    auto_interactive      ss        task       date            datetime message
#>              <char>  <char>      <char>     <Date>              <POSc>  <char>
#> 1:      interactive weather data_import 2026-12-22 2026-12-22 10:53:14   Done.

# The entries of one surveillance system
get_config_log(ss = "weather")
#>    auto_interactive      ss        task       date            datetime message
#>              <char>  <char>      <char>     <Date>              <POSc>  <char>
#> 1:      interactive weather data_import 2026-12-22 2026-12-22 10:53:14   Done.

# The entries of one task from a date onwards
get_config_log(task = "data_import", start_date = "2024-01-01")
#>    auto_interactive      ss        task       date            datetime message
#>              <char>  <char>      <char>     <Date>              <POSc>  <char>
#> 1:      interactive weather data_import 2026-12-22 2026-12-22 10:53:14   Done.
```
