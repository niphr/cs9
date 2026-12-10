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

# The 26.12.4 algorithm of run_staging_name, the body at commit 4c94ae6, as it
# ran on Linux. That version hashed the file that writeLines() writes, and the
# line ended in LF on Linux and in CRLF on Windows. This copy writes in binary
# mode, so the line ends in LF on every platform.
staging_name_4c94ae6 <- function(live_name) {
  suffix <- "_cs9stg"
  if (nchar(live_name, type = "bytes") + nchar(suffix) <= 63L) {
    return(paste0(live_name, suffix))
  }
  f <- tempfile()
  on.exit(unlink(f), add = TRUE)
  con <- file(f, "wb")
  writeLines(live_name, con, useBytes = TRUE)
  close(con)
  hash <- substr(unname(tools::md5sum(f)), 1, 8)
  return(paste0(
    run_cut_bytes(live_name, 63L - nchar(suffix) - 9L),
    "_",
    hash,
    suffix
  ))
}

test_that("(b) run_staging_name gives the same names as before the refactor", {
  expect_equal(run_staging_name("anon_short"), "anon_short_cs9stg")
  multibyte <- paste0("anon_", strrep("ø", 40))
  for (x in c(long_a, multibyte)) {
    got <- run_staging_name(x)
    expect_equal(got, staging_name_4c94ae6(x))
    expect_lte(nchar(got, type = "bytes"), 63L)
    expect_true(endsWith(got, "_cs9stg"))
    expect_match(got, "_[0-9a-f]{8}_cs9stg$")
  }
  expect_equal(
    substr(run_staging_name(long_a), 1, 47),
    "anon_xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"
  )
  # The name that Linux gave in GitHub Actions run 47460195739 (issue #5).
  expect_equal(
    run_staging_name(long_a),
    "anon_xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx_802b34af_cs9stg"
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
