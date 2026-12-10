# The id of a plan is the same on every platform (issue #5).

# The id as run_plan_id() gave it on Linux up to 26.12.10: the MD5 hash of the
# file that writeLines() wrote, each line ending in LF. This copy writes in
# binary mode, so the lines end in LF on every platform.
plan_id_linux <- function(plan, injected) {
  argsets <- unname(lapply(plan$analyses, function(a) {
    x <- a$argset
    return(x[setdiff(names(x), injected)])
  }))
  text <- deparse(
    argsets,
    control = c(
      "keepNA",
      "keepInteger",
      "niceNames",
      "showAttributes",
      "digits17"
    )
  )
  f <- tempfile()
  on.exit(unlink(f), add = TRUE)
  con <- file(f, "wb")
  writeLines(text, con, useBytes = TRUE)
  close(con)
  return(unname(tools::md5sum(f)))
}

test_that("run_plan_id gives the Linux id on every platform", {
  plan <- list(
    analyses = list(
      a = list(
        argset = list(location_code = "norge", age = "total", today = 1)
      ),
      b = list(
        argset = list(location_code = "county_nor03", x = strrep("y", 90))
      )
    )
  )
  got <- run_plan_id(plan, injected = "today")
  expect_identical(got, plan_id_linux(plan, injected = "today"))
  expect_match(got, "^[0-9a-f]{32}$")
})
