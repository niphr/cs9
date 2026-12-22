# Update Configuration Log

Logs configuration updates with relevant metadata such as timestamp,
session state, task name, and a custom message. The function inserts the
log entry into the `config_log` table in the current configuration.

## Usage

``` r
update_config_log(ss = "unspecified", task = "unspecified", ...)
```

## Arguments

- ss:

  Character. Surveillance system identifier. Defaults to
  `"unspecified"`.

- task:

  Character. Name of the task being logged. Defaults to `"unspecified"`.

- ...:

  Character. Custom message describing the log entry. Must not be
  `NULL`.

## Value

No return value; this function is called for its side effect of
inserting a log entry into the `config_log` table.

## Details

The function records the type of interaction (automatic or interactive),
session state, task description, and a user-provided message in the
configuration log. It throws an error if the `message` argument is
`NULL`.

The `datetime` column holds milliseconds. Each call in one R process
writes a `datetime` at least 4 milliseconds after the previous call.
This keeps two calls for the same task apart in the key of `config_log`.

## Examples

``` r
# A throwaway SQLite configuration, so the example needs no server
cs9::use_sqlite_default(file.path(tempdir(), "cs9_example"))

update_config_log(
  ss = "weather",
  task = "data_import",
  message = "Imported the dataset."
)
#> Imported the dataset.
get_config_log(task = "data_import")
#>    auto_interactive      ss        task       date            datetime
#>              <char>  <char>      <char>     <Date>              <POSc>
#> 1:      interactive weather data_import 2026-12-22 2026-12-22 19:02:14
#> 2:      interactive weather data_import 2026-12-22 2026-12-22 19:02:18
#>                  message
#>                   <char>
#> 1:                 Done.
#> 2: Imported the dataset.
```
