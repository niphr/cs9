# Create Folder If It Doesn't Exist

Creates a directory and all necessary parent directories if they don't
already exist.

## Usage

``` r
create_folder_if_doesnt_exist(path)
```

## Arguments

- path:

  Character string specifying the directory path to create.

## Value

Character string containing the created directory path.

## Examples

``` r
create_folder_if_doesnt_exist(file.path(tempdir(), "my_analysis", "results"))
#> /tmp/RtmpyV8ooc/my_analysis/results
```
