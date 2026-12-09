test_that("taxon_keys restricts rule taxa without filtering download records", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  rules <- tibble::tibble(
    id = c(101L, 102L, 103L),
    taxonKey = c("42", "CQ4M", "200"),
    annotation = "SUSPICIOUS",
    deleted = NA_character_,
    geometry = "POLYGON ((-1 -1, 1 -1, 1 1, -1 1, -1 -1))",
    basisOfRecord = NA_character_,
    basisOfRecordNegated = FALSE,
    datasetKey = NA_character_,
    yearRange = NA_character_,
    supportedBy = list(character(), character(), character()),
    contestedBy = list(character(), character(), character())
  )
  download <- data.frame(
    gbifID = c("numeric", "alpha", "descendant"),
    taxonKey = c("42", "CQ4M", "77"),
    decimalLongitude = 0, decimalLatitude = 0,
    kingdomKey = NA, phylumKey = NA, classKey = c("200", NA, "200"),
    orderKey = NA, familyKey = NA, genusKey = NA, speciesKey = NA,
    basisOfRecord = NA, datasetKey = NA, year = NA
  )
  calls <- character()
  local_mocked_bindings(get_rule = function(taxonKey, ...) {
    calls <<- c(calls, as.character(taxonKey))
    rules[rules$taxonKey == as.character(taxonKey), ]
  })

  baseline <- clean_download(download, rm_suspicious = FALSE)
  expect_equal(baseline$is_annotated, c(TRUE, TRUE, TRUE))

  calls <- character()
  selected <- clean_download(download, taxon_keys = 42, rm_suspicious = FALSE)
  expect_equal(calls, "42")
  expect_equal(selected$gbifID, download$gbifID)
  expect_equal(selected$is_annotated, c(TRUE, FALSE, FALSE))
  expect_equal(clean_download(download, taxon_keys = 42)$gbifID, c("alpha", "descendant"))
  numeric_download <- download[1, , drop = FALSE]
  numeric_download$taxonKey <- 42L
  expect_equal(nrow(clean_download(numeric_download, taxon_keys = "42")), 0)

  multiple <- clean_download(download, taxon_keys = c("42", "CQ4M"))
  expect_equal(multiple$gbifID, "descendant")
  parent <- clean_download(download, taxon_keys = "200", rm_suspicious = FALSE)
  expect_equal(parent$is_annotated, c(TRUE, FALSE, TRUE))
  exact <- clean_download(download, taxon_keys = "200", use_higher_taxonomy = FALSE)
  expect_equal(exact$gbifID, download$gbifID)

  calls <- character()
  absent <- clean_download(download, taxon_keys = "missing")
  expect_length(calls, 0)
  expect_equal(absent$gbifID, download$gbifID)
  expect_warning(
    filtered <- clean_download(download, taxon_keys = "42", rule_ids = c(101, 102)),
    "Requested rule IDs not eligible.*102"
  )
  expect_equal(filtered$gbifID, c("alpha", "descendant"))
})

test_that("taxon_keys rejects invalid filters", {
  for (keys in list(character(), numeric(), NA_character_, "", "  ",
                    c("42", NA), TRUE, list("42"), Inf, 1.5)) {
    expect_error(clean_download(data.frame(), taxon_keys = keys), "taxon_keys must be")
  }
})

test_that("clean_download fetches and imports a download key before cleaning", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  key <- "0026589-261118162104854"
  download <- data.frame(
    taxonKey = 42L,
    decimalLongitude = 1,
    decimalLatitude = 2,
    gbifID = "example",
    kingdomKey = NA_integer_, phylumKey = NA_integer_, classKey = NA_integer_,
    orderKey = NA_integer_, familyKey = NA_integer_, genusKey = NA_integer_,
    speciesKey = NA_integer_, basisOfRecord = NA_character_, datasetKey = NA_character_,
    year = NA_integer_
  )
  archive <- structure("test-archive.zip", class = "occ_download_get", key = key)
  calls <- list()
  local_mocked_bindings(
    occ_download_get = function(key, path) {
      calls$get <<- list(key = key, path = path)
      archive
    },
    occ_download_import = function(x) {
      calls$import <<- x
      download
    },
    .package = "rgbif"
  )
  local_mocked_bindings(
    get_rule = function(...) tibble::tibble(
      taxonKey = integer(), annotation = character(), deleted = character()
    )
  )

  by_key <- clean_download(key = key)
  expect_equal(calls$get, list(key = key, path = tempdir()))
  expect_identical(calls$import, archive)
  expect_s3_class(by_key, "rule_download")
  expect_equal(by_key$gbifID, "example")
  expect_equal(attr(by_key, "n_records_org"), 1)
  expect_warning(
    filtered <- clean_download(key = key, rule_ids = list("101"), taxon_keys = 42),
    "Requested rule IDs not eligible.*101"
  )
  expect_equal(filtered$gbifID, "example")

  calls <- list()
  by_data <- clean_download(download)
  expect_length(calls, 0)
  expect_equal(by_key, by_data)
  expect_false(attr(clean_download(download, FALSE), "plot_data")$rm_suspicious)
})

test_that("clean_download checks columns needed for rule matching", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  local_mocked_bindings(get_rule = function(...) {
    tibble::tibble(taxonKey = character(), annotation = character(), deleted = character())
  })
  full <- data.frame(
    taxonKey = 42L, decimalLongitude = 1, decimalLatitude = 2,
    kingdomKey = NA_integer_, phylumKey = NA_integer_, classKey = NA_integer_,
    orderKey = NA_integer_, familyKey = NA_integer_, genusKey = NA_integer_,
    speciesKey = NA_integer_, basisOfRecord = NA_character_, datasetKey = NA_character_,
    year = NA_integer_
  )
  expect_no_warning(clean_download(full))
  partial <- full[, !names(full) %in% c("familyKey", "genusKey", "datasetKey", "year")]
  warning_text <- character()
  result <- withCallingHandlers(
    clean_download(partial),
    warning = function(w) {
      warning_text <<- c(warning_text, conditionMessage(w))
      invokeRestart("muffleWarning")
    }
  )
  expect_length(warning_text, 1)
  expect_match(warning_text, "familyKey, genusKey", fixed = TRUE)
  expect_match(warning_text, "datasetKey, year", fixed = TRUE)
  expect_match(warning_text, "cannot be matched", fixed = TRUE)
  expect_match(warning_text, "without the missing constraints", fixed = TRUE)
  expect_match(warning_text, "Darwin Core Archive", fixed = TRUE)
  expect_equal(nrow(result), 1)

  exact_only <- full[, !names(full) %in% c("familyKey", "genusKey")]
  expect_no_warning(clean_download(exact_only, use_higher_taxonomy = FALSE))
  expect_warning(clean_download(partial, use_higher_taxonomy = FALSE), "Missing rule-condition columns: datasetKey, year")
})

test_that("clean_download rejects missing essential columns", {
  expect_error(clean_download("file.csv"), "imported download as a data frame")
  expect_error(clean_download(data.frame()), "taxonKey, decimalLongitude, decimalLatitude")
  expect_error(
    clean_download(data.frame(taxonKey = 42L, decimalLongitude = 0)),
    "required columns: decimalLatitude"
  )
})

test_that("a missing taxonomic rank warns when it prevents a higher-rank match", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  rule <- tibble::tibble(
    id = 1L, taxonKey = "212", annotation = "SUSPICIOUS",
    deleted = NA_character_, geometry = "POLYGON ((-1 -1, 1 -1, 1 1, -1 1, -1 -1))",
    basisOfRecord = NA_character_, basisOfRecordNegated = FALSE,
    datasetKey = NA_character_, yearRange = NA_character_,
    supportedBy = list(character()), contestedBy = list(character())
  )
  local_mocked_bindings(get_rule = function(taxonKey, ...) {
    if (as.character(taxonKey) == "212") rule else rule[0, ]
  })
  download <- data.frame(
    taxonKey = "species", decimalLongitude = 0, decimalLatitude = 0,
    kingdomKey = NA_character_, phylumKey = NA_character_, orderKey = NA_character_,
    familyKey = NA_character_, genusKey = NA_character_, speciesKey = NA_character_,
    basisOfRecord = NA_character_, datasetKey = NA_character_, year = NA_integer_
  )
  expect_warning(incomplete <- clean_download(download), "classKey.*cannot be matched")
  expect_equal(nrow(incomplete), 1)
  download$classKey <- "212"
  expect_no_warning(complete <- clean_download(download))
  expect_equal(nrow(complete), 0)
})

test_that("imported downloads are checked for missing columns", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  local_mocked_bindings(
    occ_download_get = function(...) "archive",
    occ_download_import = function(...) data.frame(
      taxonKey = 42L, decimalLongitude = 1, decimalLatitude = 2
    ),
    .package = "rgbif"
  )
  local_mocked_bindings(get_rule = function(...) {
    tibble::tibble(taxonKey = character(), annotation = character(), deleted = character())
  })
  expect_warning(clean_download(key = "0026589-261118162104854"), "Missing higher-taxonomy columns")
})

test_that("clean_download rejects missing, ambiguous or invalid inputs", {
  expect_error(clean_download(), "Supply either d or key")
  expect_error(
    clean_download(data.frame(), key = "0026589-261118162104854"),
    "not both"
  )
  for (key in list("", NA_character_, 123, c("1-2", "3-4"), "../1-2", "invalid")) {
    expect_error(clean_download(key = key), "single valid GBIF download key")
  }
})

test_that("download and import errors are propagated", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  key <- "0026589-261118162104854"
  local_mocked_bindings(
    occ_download_get = function(...) stop("download failed"),
    occ_download_import = function(...) stop("unexpected import"),
    .package = "rgbif"
  )
  expect_error(clean_download(key = key), "download failed")
})

test_that("import errors are propagated", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  local_mocked_bindings(
    occ_download_get = function(...) "archive",
    occ_download_import = function(...) stop("import failed"),
    .package = "rgbif"
  )
  expect_error(clean_download(key = "0026589-261118162104854"), "import failed")
})
