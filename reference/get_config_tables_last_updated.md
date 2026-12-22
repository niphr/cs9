# Get Configuration Tables Last Updated

Retrieves the last updated timestamps for database tables from the
configuration tracking system.

## Usage

``` r
get_config_tables_last_updated(table_name = NULL)
```

## Arguments

- table_name:

  Character string specifying the table name to filter by. If NULL,
  returns data for all tables.

## Value

A data.table with one row per table and the columns `table_name`, `date`
and `datetime`. The last two give the latest write.

## Examples

``` r
# A throwaway SQLite configuration, so the example needs no server
cs9::use_sqlite_default(file.path(tempdir(), "cs9_example"))

# No table has been written on this configuration, so the result is empty
names(get_config_tables_last_updated())
#> Creating table config_tables_last_updated
#> [1] "table_name" "date"       "datetime"  

# One table
get_config_tables_last_updated(table_name = "anon_covid_cases")
#> Empty data.table (0 rows and 3 cols): table_name,date,datetime
```
