# The names of the shadow tables of the swap publish, and the reserved
# suffixes _cs9stg and _cs9swp.

long_a <- paste0("anon_", strrep("x", 65))

test_that("(a) run_shadow_name adds _cs9swp, and cuts and hashes a long name", {
  expect_equal(run_shadow_name("anon_short"), "anon_short_cs9swp")
  long_d <- paste0(substr(long_a, 1, 63), "abcdefg")
  long_e <- paste0(substr(long_a, 1, 63), "hijklmn")
  expect_equal(nchar(c(long_a, long_d, long_e), type = "bytes"), rep(70L, 3))
  expect_identical(substr(long_d, 1, 63), substr(long_e, 1, 63))
  for (x in c(long_a, long_d, long_e)) {
    got <- run_shadow_name(x)
    expect_lte(nchar(got, type = "bytes"), 63L)
    expect_true(endsWith(got, "_cs9swp"))
  }
  expect_false(run_shadow_name(long_d) == run_shadow_name(long_e))
})

test_that("(b) run_staging_name gives the same names as before the refactor", {
  expect_equal(run_staging_name("anon_short"), "anon_short_cs9stg")
  expect_equal(
    run_staging_name(long_a),
    "anon_xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx_5dccc905_cs9stg"
  )
  multibyte <- paste0("anon_", strrep("ø", 40))
  expect_equal(
    run_staging_name(multibyte),
    paste0("anon_", strrep("ø", 21), "_8bcbe289_cs9stg")
  )
})

test_that("(c) a live name ending in _cs9swp is refused", {
  err <- tryCatch(
    {
      run_check_live_name("anon_some_table_cs9swp")
      ""
    },
    error = function(e) conditionMessage(e)
  )
  expect_match(err, "names ending in _cs9swp are reserved", fixed = TRUE)
  expect_match(err, "_cs9stg", fixed = TRUE)
  problem <- run_reserved_names(c("anon_plain", "anon_some_table_cs9swp"))
  expect_false(is.null(problem))
  expect_match(problem, "anon_some_table_cs9swp", fixed = TRUE)
  expect_match(problem, "_cs9swp", fixed = TRUE)
  expect_match(problem, "_cs9stg", fixed = TRUE)
  expect_null(run_reserved_names(c("anon_plain", "anon_other")))
})
