# Get Results Folder Path

Constructs the appropriate folder path for surveillance system results,
with automatic switching between production and interactive modes.

## Usage

``` r
path(
  ...,
  create_dir = FALSE,
  trailing_slash = FALSE,
  auto = cs9::config$is_auto
)
```

## Arguments

- ...:

  Character strings specifying the second level directory and beyond.

- create_dir:

  Logical value indicating whether to create the directory if it doesn't
  exist. Defaults to FALSE.

- trailing_slash:

  Logical value indicating whether to add a trailing slash to the
  returned path. Defaults to FALSE.

- auto:

  Logical value indicating whether this is running in automatic mode
  (uses base directory) or interactive mode (adds "\_interactive"
  subdirectory). Defaults to the current cs9::config\$is_auto setting.

## Value

Character string containing the constructed file path.

## Examples

``` r
# cs9::config$path is the first part of the path. use_sqlite_default() sets it.
cs9::use_sqlite_default(file.path(tempdir(), "cs9_example"))

# In interactive mode, "_interactive" follows the first folder
cs9::path("reports", "daily", auto = FALSE)
#> [1] "/tmp/RtmpyV8ooc/cs9_example/reports/_interactive/daily"
cs9::path("reports", "daily", auto = TRUE)
#> [1] "/tmp/RtmpyV8ooc/cs9_example/reports/daily"

# Create the folder too
cs9::path("reports", "daily", create_dir = TRUE)
#> [1] "/tmp/RtmpyV8ooc/cs9_example/reports/_interactive/daily"

# With a trailing slash
cs9::path("reports", "daily", trailing_slash = TRUE)
#> [1] "/tmp/RtmpyV8ooc/cs9_example/reports/_interactive/daily/"
```
