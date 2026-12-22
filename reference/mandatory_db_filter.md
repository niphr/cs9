# Filter surveillance data by standard epidemiological dimensions

Applies standard include/exclude filters to a database table or data
frame. The filters use the conventional surveillance field names. Each
`NULL` argument is a no-op, so callers only need to supply the
dimensions they actually want to restrict.

## Usage

``` r
mandatory_db_filter(
  .data,
  granularity_time = NULL,
  granularity_time_not = NULL,
  granularity_geo = NULL,
  granularity_geo_not = NULL,
  country_iso3 = NULL,
  location_code = NULL,
  age = NULL,
  age_not = NULL,
  sex = NULL,
  sex_not = NULL
)
```

## Arguments

- .data:

  A data frame, `data.table`, or remote database table (e.g. the result
  of [`dplyr::tbl()`](https://dplyr.tidyverse.org/reference/tbl.html))
  that contains the standard surveillance columns.

- granularity_time:

  Character vector. Values of `granularity_time` to keep. `NULL`
  (default) applies no filter.

- granularity_time_not:

  Character vector. Values of `granularity_time` to drop. `NULL`
  (default) applies no filter.

- granularity_geo:

  Character vector. Values of `granularity_geo` to keep. `NULL`
  (default) applies no filter.

- granularity_geo_not:

  Character vector. Values of `granularity_geo` to drop. `NULL`
  (default) applies no filter.

- country_iso3:

  Character vector. Values of `country_iso3` to keep. `NULL` (default)
  applies no filter.

- location_code:

  Character vector. Values of `location_code` to keep. `NULL` (default)
  applies no filter.

- age:

  Character vector. Values of `age` to keep. `NULL` (default) applies no
  filter.

- age_not:

  Character vector. Values of `age` to drop. `NULL` (default) applies no
  filter.

- sex:

  Character vector. Values of `sex` to keep. `NULL` (default) applies no
  filter.

- sex_not:

  Character vector. Values of `sex` to drop. `NULL` (default) applies no
  filter.

## Value

The filtered object in the same class as `.data`.

## Examples

``` r
d <- data.frame(
  granularity_geo = c("nation", "county", "county"),
  location_code = c("nation_nor", "county_nor03", "county_nor03"),
  age = c("total", "total", "000_005"),
  cases_n = c(100, 20, 5)
)

mandatory_db_filter(d, granularity_geo = "county", age_not = "total")
#>   granularity_geo location_code     age cases_n
#> 1          county  county_nor03 000_005       5

# In a data selector, `d` is a database table, such as
# tables$anon_covid_cases$tbl(). Call dplyr::collect() after the filter.
```
