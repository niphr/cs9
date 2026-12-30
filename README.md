# cs9 <a href="https://niphr.github.io/cs9/"><img src="man/figures/logo.png" align="right" width="120" /></a>

## Overview 

[Core Surveillance 9](https://niphr.github.io/cs9/) ("cs9") is a free and open-source framework for real-time analysis and disease surveillance.

## Installation

cs9 is not on CRAN. Install it from the niphr r-universe:

```r
install.packages(
  "cs9",
  repos = c("https://niphr.r-universe.dev", "https://cloud.r-project.org")
)
```

## Which page do I want?

| To | Read |
|---|---|
| Learn the concepts | [Introduction](https://niphr.github.io/cs9/articles/cs9.html) |
| Set up the environment variables and the database | [Installation](https://niphr.github.io/cs9/articles/installation.html) |
| Write a task | [Creating a task](https://niphr.github.io/cs9/articles/creating-a-task.html) |
| Choose the plans and analyses of a task | [Task shapes](https://niphr.github.io/cs9/articles/task-shapes.html) |
| Know what happens when a task runs | [How a task runs](https://niphr.github.io/cs9/articles/how-a-task-runs.html) |
| Replace a table that people read | [Rebuilding a table safely](https://niphr.github.io/cs9/articles/rebuilding-a-table-safely.html) |
| Run a task on synthetic data | [Synthetic data](https://niphr.github.io/cs9/articles/synthetic-data.html) |
| Change or review a report or export pipeline | [Report and export pipeline checklist](https://niphr.github.io/cs9/articles/report-pipeline-checklist.html) |
| See a whole project | [cs9example](https://niphr.github.io/cs9example/) |

The checklist is a package vignette: `vignette("report-pipeline-checklist", package = "cs9")`.

## Databases

cs9 stores its tables in PostgreSQL or in SQLite, chosen by the `CS9_DBCONFIG_DRIVER` environment
variable. SQLite needs no server: set `CS9_DBCONFIG_DRIVER=SQLite` and give each access level a
file path in `CS9_DBCONFIG_DB_<ACCESS>`.

- [Installation](https://niphr.github.io/cs9/articles/installation.html) — start on SQLite, then
  the PostgreSQL setup.
- [Database backends](https://niphr.github.io/cs9/articles/backends.html) — the two environments
  side by side, and which variable each backend reads.
