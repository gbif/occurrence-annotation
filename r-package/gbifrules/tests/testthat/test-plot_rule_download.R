plot_complete_download <- function(download) {
  columns <- c(
    "kingdomKey", "phylumKey", "classKey", "orderKey", "familyKey", "genusKey",
    "speciesKey", "basisOfRecord", "datasetKey", "year"
  )
  for (column in setdiff(columns, names(download))) download[[column]] <- NA
  download
}

plot_download_fixture <- function() {
  rules <- tibble::tibble(
    id = c(101L, 102L),
    taxonKey = c(42L, 42L),
    annotation = c("SUSPICIOUS", "SUSPICIOUS"),
    deleted = NA_character_,
    geometry = rep("POLYGON ((-1 -1, 1 -1, 1 1, -1 1, -1 -1))", 2),
    basisOfRecord = NA_character_,
    basisOfRecordNegated = FALSE,
    datasetKey = c(NA_character_, "dataset-b"),
    yearRange = NA_character_,
    supportedBy = list(character(), character()),
    contestedBy = list(character(), character())
  )
  download <- data.frame(
    gbifID = c("first", "overlap", "unmatched", "no-coordinates"),
    taxonKey = 42L,
    decimalLongitude = c(0, 0.2, 5, NA),
    decimalLatitude = c(0, 0.2, 5, NA),
    datasetKey = c("dataset-a", "dataset-b", "dataset-c", "dataset-a")
  )
  list(rules = rules, download = plot_complete_download(download))
}

test_that("point style adapts to plottable record counts and accepts overrides", {
  path <- tempfile(fileext = ".pdf")
  on.exit(unlink(path))
  grDevices::pdf(path)
  on.exit(grDevices::dev.off(), add = TRUE)

  download <- structure(data.frame(), class = c("rule_download", "data.frame"))
  metadata <- list(
    points = data.frame(
      decimalLongitude = rep(0, 100001), decimalLatitude = rep(0, 100001),
      is_suspicious = rep(c(FALSE, TRUE), length.out = 100001)
    ),
    matches = data.frame(point_index = integer(), rule_id = integer()),
    rules = data.frame(rule_id = integer(), geometry = character()),
    rm_suspicious = FALSE
  )
  cases <- data.frame(
    count = c(1L, 1000L, 1001L, 10000L, 10001L, 100000L, 100001L),
    alpha = c(0.7, 0.7, 0.4, 0.4, 0.2, 0.2, 0.1),
    size = c(1.5, 1.5, 0.8, 0.8, 0.5, 0.5, 0.3)
  )
  for (i in seq_len(nrow(cases))) {
    current <- metadata
    current$points <- metadata$points[seq_len(cases$count[i]), ]
    attr(download, "plot_data") <- current
    p <- plot(download)
    expect_equal(p$layers[[2]]$aes_params$alpha, cases$alpha[i])
    expect_equal(p$layers[[2]]$aes_params$size, cases$size[i])
    expect_equal(nrow(p$layers[[2]]$data), cases$count[i])
  }

  p <- plot(download, alpha = 0.6)
  expect_equal(p$layers[[2]]$aes_params$alpha, 0.6)
  expect_equal(p$layers[[2]]$aes_params$size, 0.3)
  p <- plot(download, size = 1)
  expect_equal(p$layers[[2]]$aes_params$alpha, 0.1)
  expect_equal(p$layers[[2]]$aes_params$size, 1)
  p <- plot(download, alpha = 0.3, size = 2)
  expect_equal(p$layers[[2]]$aes_params$alpha, 0.3)
  expect_equal(p$layers[[2]]$aes_params$size, 2)
  expect_error(plot(download, alpha = NA_real_), "alpha must be")

  metadata$points <- metadata$points[seq_len(1001), ]
  metadata$points$decimalLongitude[1001] <- 181
  attr(download, "plot_data") <- metadata
  expect_warning(p <- plot(download), "1 record\\(s\\) with invalid coordinates")
  expect_equal(p$layers[[2]]$aes_params$alpha, 0.7)
  expect_equal(p$layers[[2]]$aes_params$size, 1.5)
})

test_that("cleaning combines empty, numeric, and alphanumeric rule responses", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  calls <- character()
  local_mocked_bindings(gbifrules_get = function(url, query, ...) {
    calls <<- c(calls, query$taxonKey)
    if (query$taxonKey == "missing") return(list())
    list(list(
      id = if (query$taxonKey == "42") 101L else 102L,
      taxonKey = if (query$taxonKey == "42") 42L else "CQ4M",
      annotation = "SUSPICIOUS",
      geometry = "POLYGON ((-1 -1, 1 -1, 1 1, -1 1, -1 -1))"
    ))
  })
  download <- data.frame(
    taxonKey = c("missing", "42", "CQ4M"),
    decimalLongitude = c(0, 0, 0),
    decimalLatitude = c(0, 0, 0)
  )
  download <- plot_complete_download(download)
  cleaned <- clean_download(download, use_higher_taxonomy = FALSE, rm_suspicious = FALSE)
  expect_equal(calls, c("missing", "42", "CQ4M"))
  expect_equal(cleaned$is_suspicious, c(FALSE, TRUE, TRUE))
  expect_equal(attr(cleaned, "plot_data")$rules$rule_id, c(101L, 102L))
})

test_that("selected annotation types control cleaning and plot colors", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  fixture <- plot_download_fixture()
  suspicious <- fixture$rules[1, ]
  suspicious$geometry <- "POLYGON ((-1 -1, 0.7 -1, 0.7 1, -1 1, -1 -1))"
  introduced <- suspicious
  introduced$id <- 102L
  introduced$annotation <- "INTRODUCED"
  introduced$geometry <- "POLYGON ((0.25 -1, 3 -1, 3 1, 0.25 1, 0.25 -1))"
  custom <- suspicious
  custom$id <- 103L
  custom$annotation <- "CUSTOM_<TEST>"
  custom$geometry <- "POLYGON ((3.1 -1, 3.4 -1, 3.4 1, 3.1 1, 3.1 -1))"
  fixture$rules <- dplyr::bind_rows(suspicious, introduced, custom)
  local_mocked_bindings(get_rule = function(...) fixture$rules)
  download <- data.frame(
    taxonKey = 42L, decimalLongitude = c(0, 0.5, 2, 3.2, 5),
    decimalLatitude = 0, annotations = "existing annotation"
  )
  download <- plot_complete_download(download)

  default <- clean_download(download, rm_suspicious = FALSE)
  expect_equal(default$is_suspicious, c(TRUE, TRUE, FALSE, FALSE, FALSE))
  expect_equal(default$is_annotated, default$is_suspicious)
  expect_equal(default$matched_annotations, c("SUSPICIOUS", "SUSPICIOUS", NA, NA, NA))
  expect_equal(clean_download(download)$decimalLongitude, c(2, 3.2, 5))

  selected <- c("SUSPICIOUS", "INTRODUCED", "CUSTOM_<TEST>")
  retained <- clean_download(download, rm_suspicious = FALSE, annotations = selected)
  expect_equal(retained$annotations, download$annotations)
  expect_equal(retained$is_suspicious, c(TRUE, TRUE, FALSE, FALSE, FALSE))
  expect_equal(retained$is_annotated, c(TRUE, TRUE, TRUE, TRUE, FALSE))
  expect_equal(retained$matched_annotations, c("SUSPICIOUS", "SUSPICIOUS;INTRODUCED", "INTRODUCED", "CUSTOM_<TEST>", NA))
  expect_true(retained$has_conflict[2])
  cleaned <- clean_download(download, annotations = selected)
  expect_equal(cleaned$decimalLongitude, 5)
  expect_equal(attr(cleaned, "n_records_removed"), 4)
  metadata <- attr(cleaned, "plot_data")
  metadata$rules <- metadata$rules[c(3, 1, 2), ]
  attr(cleaned, "plot_data") <- metadata
  introduced_only <- clean_download(download, annotations = "INTRODUCED", rm_suspicious = FALSE)
  expect_false(any(introduced_only$is_suspicious))
  expect_equal(introduced_only$is_annotated, c(FALSE, TRUE, TRUE, FALSE, FALSE))
  no_match <- clean_download(download, annotations = "NATIVE", rm_suspicious = FALSE)
  expect_false(any(no_match$is_annotated))
  expect_true(all(is.na(no_match$matched_annotations)))
  expect_equal(nrow(no_match), nrow(download))

  path <- tempfile(fileext = ".pdf")
  on.exit(unlink(path))
  grDevices::pdf(path)
  on.exit(grDevices::dev.off(), add = TRUE)
  p <- plot(cleaned)
  polygons <- p$layers[[2]]$data
  expect_equal(polygons$annotation, c("CUSTOM_<TEST>", "SUSPICIOUS", "INTRODUCED"))
  points <- p$layers[[3]]$data
  expect_equal(
    as.character(points$plot_group[match(download$decimalLongitude, points$decimalLongitude)]),
    c("SUSPICIOUS", "Multiple annotations", "INTRODUCED", "CUSTOM_<TEST>", "No SUSPICIOUS match")
  )
  expect_equal(nrow(points), 5)
  labels <- as.vector(ggplot2::ggplot_build(p)$plot$scales$get_scales("colour")$get_labels())
  expect_setequal(labels, c("No Annotation", selected, "Multiple annotations"))
  labelled <- plot(cleaned, show_rule_ids = TRUE)
  expect_setequal(
    as.vector(ggplot2::ggplot_build(labelled)$plot$scales$get_scales("colour")$get_labels()),
    labels
  )
  expect_match(p$labels$caption, "Selected annotations: 4 matched; 4 removed", fixed = TRUE)
  expect_match(p$labels$caption, "Rule #101 (SUSPICIOUS): 2 annotated records", fixed = TRUE)
  expect_match(p$labels$caption, "Rule #102 (INTRODUCED): 2 annotated records", fixed = TRUE)
  expect_match(p$labels$caption, "Rule #103 (CUSTOM\\_&lt;TEST&gt;): 1 annotated record", fixed = TRUE)
  expect_equal(p$labels$subtitle, "80.0% of checked records match selected annotations")
  p_retained <- plot(retained)
  expect_match(p_retained$labels$caption, "Selected annotations: 4 matched; 0 removed", fixed = TRUE)
  p_no_match <- plot(no_match)
  expect_equal(as.vector(ggplot2::ggplot_build(p_no_match)$plot$scales$get_scales("colour")$get_labels()), "No Annotation")
})

test_that("annotation selection must contain non-empty character terms", {
  for (invalid in list(NULL, character(), NA_character_, "", "  ", 1L, c("SUSPICIOUS", NA))) {
    expect_error(clean_download(data.frame(), annotations = invalid), "annotations must be")
  }
})

test_that("rule IDs restrict removal, retained flags and plotted rules", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  fixture <- plot_download_fixture()
  local_mocked_bindings(get_rule = function(...) fixture$rules)

  cleaned <- clean_download(fixture$download, rule_ids = 102)
  expect_equal(cleaned$gbifID, c("first", "unmatched"))
  expect_equal(attr(cleaned, "n_records_removed"), 1)
  retained <- clean_download(fixture$download, rule_ids = "102", rm_suspicious = FALSE)
  expect_equal(retained$is_annotated, c(FALSE, TRUE, FALSE))
  expect_equal(retained$is_suspicious, c(FALSE, TRUE, FALSE))
  expect_equal(retained$matched_annotations, c(NA, "SUSPICIOUS", NA))
  metadata <- attr(retained, "plot_data")
  expect_equal(metadata$rules$rule_id, 102L)
  expect_equal(metadata$matches$rule_id, 102L)

  path <- tempfile(fileext = ".pdf")
  on.exit(unlink(path))
  grDevices::pdf(path)
  on.exit(grDevices::dev.off(), add = TRUE)
  p <- plot(retained, show_rule_ids = TRUE)
  expect_match(p$labels$caption, "Rule #102 (SUSPICIOUS): 1 annotated record", fixed = TRUE)
  expect_false(grepl("Rule #101", p$labels$caption, fixed = TRUE))
  expect_equal(p$layers[[4]]$data$label, "#102")

  multiple <- clean_download(fixture$download, rule_ids = list(101, "102", 101), rm_suspicious = FALSE)
  expect_equal(multiple$is_annotated, c(TRUE, TRUE, FALSE))
  expect_equal(attr(multiple, "plot_data")$rules$rule_id, c(101L, 102L))
  expect_equal(nrow(attr(multiple, "plot_data")$matches), 3)
  expect_equal(
    clean_download(fixture$download, rule_ids = c("101", "102"), rm_suspicious = FALSE)$is_annotated,
    multiple$is_annotated
  )
})

test_that("requested rule IDs intersect with annotation, project and vote filters", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  fixture <- plot_download_fixture()
  rules <- fixture$rules[c(1, 2, 1, 1, 1), ]
  rules$id <- c(101:104, 106L)
  rules$annotation <- c("SUSPICIOUS", "SUSPICIOUS", "NATIVE", "SUSPICIOUS", "SUSPICIOUS")
  rules$projectId <- c(1L, 1L, 1L, 2L, 1L)
  rules$supportedBy <- list("supporter", "supporter", "supporter", "supporter", character())
  rules$contestedBy <- list(character(), "opponent", character(), character(), character())
  local_mocked_bindings(get_rule = function(projectId, ...) rules[rules$projectId == projectId, ])
  expect_warning(
    result <- clean_download(
      fixture$download, project_id = 1, min_support = 1, exclude_contested = TRUE,
      rule_ids = 101:106, rm_suspicious = FALSE
    ),
    "Requested rule IDs not eligible.*102, 103, 104, 105, 106"
  )
  expect_equal(result$is_annotated, c(TRUE, TRUE, FALSE))
  expect_equal(attr(result, "plot_data")$rules$rule_id, 101L)
  native <- clean_download(
    fixture$download, project_id = 1, annotations = "NATIVE",
    rule_ids = 103, rm_suspicious = FALSE
  )
  expect_equal(native$matched_annotations, c("NATIVE", "NATIVE", NA))
  expect_warning(
    no_taxa <- clean_download(
      transform(fixture$download, taxonKey = NA_integer_),
      rule_ids = 101, rm_suspicious = FALSE
    ),
    "Requested rule IDs not eligible.*101"
  )
  expect_false(any(no_taxa$is_annotated))
})

test_that("rule IDs must be positive integer vectors or lists", {
  invalid <- list(
    integer(), list(), NA_integer_, c(101, NA), 0, -1, 1.5, Inf,
    .Machine$integer.max + 1, "", "1.5", " 101", "abc", TRUE,
    list(101, TRUE), list(c(101, 102)), list(list(101))
  )
  for (ids in invalid) {
    expect_error(clean_download(data.frame(), rule_ids = ids), "rule_ids must be")
  }
})

test_that("selected types respect project, votes, and rule constraints", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  fixture <- plot_download_fixture()
  fixture$rules$annotation <- c("NATIVE", "INTRODUCED")
  fixture$rules$datasetKey <- c("dataset-a", "dataset-b")
  fixture$rules$supportedBy <- list("supporter", "supporter")
  fixture$rules$contestedBy <- list(character(), "opponent")
  fixture$rules$projectId <- c(1L, 2L)
  local_mocked_bindings(get_rule = function(projectId, ...) {
    fixture$rules[fixture$rules$projectId == projectId, ]
  })
  download <- data.frame(
    taxonKey = 42L, decimalLongitude = c(0, 0), decimalLatitude = c(0, 0),
    datasetKey = c("dataset-a", "dataset-b")
  )
  download <- plot_complete_download(download)
  result <- clean_download(
    download, project_id = c(1, 2), annotations = c("NATIVE", "INTRODUCED"),
    min_support = 1, exclude_contested = TRUE, rm_suspicious = FALSE
  )
  expect_equal(result$is_annotated, c(TRUE, FALSE))
  expect_equal(result$matched_annotations, c("NATIVE", NA))
  expect_equal(attr(result, "plot_data")$rules$rule_id, 101L)
})

test_that("cleaning fetches later rule pages and plots matching inverted polygons", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  fixture <- plot_download_fixture()
  later_rule <- fixture$rules[1, ]
  later_rule$id <- 514073L
  later_rule$taxonKey <- "CQ4M"
  later_rule$geometry <- paste0(
    "POLYGON ((-180 -85, 180 -85, 180 85, -180 85, -180 -85), ",
    "(-10 -10, -10 10, 10 10, 10 -10, -10 -10))"
  )
  first_page <- later_rule[rep(1, 100), ]
  first_page$id <- seq_len(100)
  first_page$annotation <- "NATIVE"
  calls <- list()
  local_mocked_bindings(get_rule = function(taxonKey, limit, offset, ...) {
    calls[[length(calls) + 1L]] <<- list(taxonKey = taxonKey, limit = limit, offset = offset)
    if (offset == 0L) first_page else later_rule
  })
  download <- data.frame(
    taxonKey = c("CQ4M", "CQ4M"),
    decimalLongitude = c(0, 30),
    decimalLatitude = c(0, 30)
  )
  download <- plot_complete_download(download)
  cleaned <- clean_download(download, use_higher_taxonomy = FALSE)
  expect_equal(cleaned$decimalLongitude, 0)
  expect_equal(vapply(calls, `[[`, integer(1), "offset"), c(0L, 100L))
  expect_true(all(vapply(calls, `[[`, character(1), "taxonKey") == "CQ4M"))
  selected <- clean_download(download, use_higher_taxonomy = FALSE, rule_ids = 514073)
  expect_equal(selected$decimalLongitude, 0)
  expect_equal(attr(selected, "plot_data")$rules$rule_id, 514073L)

  path <- tempfile(fileext = ".pdf")
  on.exit(unlink(path))
  grDevices::pdf(path)
  on.exit(grDevices::dev.off(), add = TRUE)
  p <- plot(cleaned, show_rule_ids = TRUE)
  expect_equal(p$layers[[2]]$data$rule_id, 514073L)
  expect_equal(p$layers[[4]]$data$label, "#514073")
  expect_match(p$labels$caption, "Rule #514073 (SUSPICIOUS): 1 annotated record", fixed = TRUE)
  zoomed <- plot(cleaned, xlim = c(20, 40), ylim = c(20, 40), show_rule_ids = TRUE)
  label_point <- sf::st_coordinates(zoomed$layers[[4]]$data)
  expect_true(label_point[1, "X"] >= 20 && label_point[1, "X"] <= 40)
  expect_true(label_point[1, "Y"] >= 20 && label_point[1, "Y"] <= 40)
})

test_that("rule retrieval pages separately for higher taxa and projects", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  fixture <- plot_download_fixture()
  rule <- fixture$rules[1, ]
  rule$taxonKey <- "parent"
  first_page <- rule[rep(1, 100), ]
  first_page$id <- seq_len(100)
  first_page$annotation <- "NATIVE"
  calls <- list()
  local_mocked_bindings(get_rule = function(taxonKey, limit, offset, projectId, ...) {
    calls[[length(calls) + 1L]] <<- c(taxonKey, as.character(projectId), as.character(offset))
    if (taxonKey == "parent" && projectId == 2 && offset == 0L) return(first_page)
    if (taxonKey == "parent" && projectId == 2 && offset == 100L) return(rule)
    rule[0, ]
  })
  download <- data.frame(
    taxonKey = "child", speciesKey = "parent",
    decimalLongitude = 0, decimalLatitude = 0
  )
  download <- plot_complete_download(download)
  cleaned <- clean_download(download, project_id = c(1, 2))
  expect_equal(nrow(cleaned), 0)
  expect_true(any(vapply(calls, function(call) identical(call, c("parent", "2", "100")), logical(1))))
  expect_equal(attr(cleaned, "plot_data")$rules$rule_id, 101L)
})

test_that("cleaned download plots removed and retained records by annotation", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  fixture <- plot_download_fixture()
  unused_rule <- fixture$rules[1, ]
  unused_rule$id <- 103L
  unused_rule$datasetKey <- "unmatched-dataset"
  unused_rule$geometry <- "POLYGON ((-3 -3, 3 -3, 3 3, -3 3, -3 -3))"
  fixture$rules <- dplyr::bind_rows(fixture$rules, unused_rule)
  local_mocked_bindings(get_rule = function(...) fixture$rules)
  cleaned <- clean_download(fixture$download)

  expect_s3_class(cleaned, "rule_download")
  expect_equal(cleaned$gbifID, "unmatched")
  expect_equal(attr(cleaned, "n_records_removed"), 2)
  fixture$rules <- fixture$rules[0, ]

  path <- tempfile(fileext = ".pdf")
  on.exit(unlink(path))
  grDevices::pdf(path)
  on.exit(grDevices::dev.off(), add = TRUE)
  p <- plot(cleaned)
  expect_s3_class(p, "ggplot")
  polygons <- p$layers[[2]]$data
  expect_equal(polygons$rule_id, c(101L, 102L))
  expect_length(p$layers, 3)
  labelled <- plot(cleaned, show_rule_ids = TRUE)
  expect_equal(labelled$layers[[4]]$data$label, "#101\n#102")
  expect_error(plot(cleaned, show_rule_ids = NA), "show_rule_ids must be TRUE or FALSE")
  expect_equal(as.character(sf::st_geometry_type(polygons)), c("POLYGON", "POLYGON"))
  expect_equal(p$layers[[2]]$aes_params$fill, "#ef4444")
  expect_equal(p$layers[[2]]$aes_params$alpha, 0.4)
  expect_true(inherits(p$layers[[3]]$geom, "GeomPoint"))
  points <- p$layers[[3]]$data
  expect_equal(nrow(points), 3)
  expect_equal(
    as.character(points$plot_group[match(c(0, 0.2, 5), points$decimalLongitude)]),
    c("SUSPICIOUS", "SUSPICIOUS", "No SUSPICIOUS match")
  )
  plotted <- ggplot2::ggplot_build(p)$data[[3]]
  expect_equal(
    plotted$colour[match(c(0, 0.2, 5), points$decimalLongitude)],
    c("#ef4444", "#ef4444", "#2563eb")
  )
  expect_equal(p$scales$get_scales("colour")$name, "Annotation")
  expect_equal(
    as.vector(ggplot2::ggplot_build(p)$plot$scales$get_scales("colour")$get_labels()),
    c("No Annotation", "SUSPICIOUS")
  )
  expect_equal(p$coordinates$limits$x, c(-180, 180))
  expect_equal(p$coordinates$limits$y, c(-90, 90))
  expect_match(p$labels$caption, "SUSPICIOUS: 2 matched; 2 removed", fixed = TRUE)
  expect_match(p$labels$caption, "Rule #101 (SUSPICIOUS): 2 annotated records", fixed = TRUE)
  expect_match(p$labels$caption, "Rule #102 (SUSPICIOUS): 1 annotated record", fixed = TRUE)
  expect_false(grepl("Rule #103", p$labels$caption, fixed = TRUE))
  expect_match(p$labels$caption, "Records retained: 1", fixed = TRUE)
  expect_equal(p$labels$subtitle, "66.7% of checked records flagged SUSPICIOUS")
  expect_s3_class(p$theme$axis.text, "element_blank")

  zoomed <- plot(cleaned, zoom = TRUE, xlim = c(-1, 1), sub = "Custom subtitle")
  expect_equal(zoomed$labels$subtitle, "Custom subtitle")
  expect_equal(zoomed$coordinates$limits$x, c(-1, 1))
  expect_lte(zoomed$coordinates$limits$y[1], 0)
  expect_gte(zoomed$coordinates$limits$y[2], 5)
  expect_false(inherits(zoomed$theme$axis.text, "element_blank"))
  expect_s3_class(p + ggplot2::labs(title = "Custom"), "ggplot")
})

test_that("captions identify matched rule taxa using offline download names", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  fixture <- plot_download_fixture()
  rules <- fixture$rules[c(1, 1, 1), ]
  rules$id <- c(101L, 102L, 103L)
  rules$taxonKey <- c("8P4G", "LV7", "64BRL")
  download <- plot_complete_download(data.frame(
    taxonKey = c("8P4G", "64BRL", "64BRL"),
    speciesKey = c("8P4G", "64BRL", "64BRL"),
    species = c("Acacia <dealbata>", "Acacia saligna", "Acacia saligna"),
    genusKey = "LV7", genus = "Acacia",
    scientificName = c("Acacia <dealbata> Link", "Acacia saligna", "Acacia saligna"),
    decimalLongitude = c(0, 0, 4), decimalLatitude = 0
  ))
  local_mocked_bindings(get_rule = function(taxonKey, ...) {
    rules[rules$taxonKey == as.character(taxonKey), ]
  })

  cleaned <- clean_download(download)
  expect_equal(nrow(cleaned), 1)
  metadata <- attr(cleaned, "plot_data")
  rule_names <- stats::setNames(metadata$rules$taxon_name, metadata$rules$taxon_key)
  expect_equal(unname(rule_names[c("8P4G", "64BRL", "LV7")]),
               c("Acacia <dealbata> Link", "Acacia saligna", "Acacia"))
  path <- tempfile(fileext = ".pdf")
  on.exit(unlink(path))
  grDevices::pdf(path)
  on.exit(grDevices::dev.off(), add = TRUE)
  caption <- plot(cleaned)$labels$caption
  expect_match(caption, paste0(
    "Rule #101 (SUSPICIOUS): 1 annotated record<br>",
    "Taxon: Acacia &lt;dealbata&gt; Link (taxonKey: 8P4G)"
  ), fixed = TRUE)
  expect_match(caption, paste0(
    "Rule #102 (SUSPICIOUS): 2 annotated records<br>",
    "Taxon: Acacia (taxonKey: LV7)"
  ), fixed = TRUE)
  expect_match(caption, "Taxon: Acacia &lt;dealbata&gt; Link (taxonKey: 8P4G)", fixed = TRUE)
  expect_match(caption, "Taxon: Acacia saligna (taxonKey: 64BRL)", fixed = TRUE)
  expect_match(caption, "Taxon: Acacia (taxonKey: LV7)", fixed = TRUE)

  download$species[3] <- "Conflicting name"
  download$genus <- NA_character_
  cleaned <- clean_download(download)
  metadata <- attr(cleaned, "plot_data")
  expect_equal(metadata$rules$taxon_name[metadata$rules$taxon_key == "64BRL"], "Acacia saligna")
  expect_true(is.na(metadata$rules$taxon_name[metadata$rules$taxon_key == "LV7"]))
  expect_match(plot(cleaned)$labels$caption, "Taxon: Acacia saligna (taxonKey: 64BRL)", fixed = TRUE)

  download$scientificName[3] <- "Different species"
  cleaned <- clean_download(download)
  metadata <- attr(cleaned, "plot_data")
  expect_true(is.na(metadata$rules$taxon_name[metadata$rules$taxon_key == "64BRL"]))
  caption <- plot(cleaned)$labels$caption
  expect_match(caption, "Taxon: Name unavailable (taxonKey: 64BRL)", fixed = TRUE)
  expect_match(caption, "Taxon: Name unavailable (taxonKey: LV7)", fixed = TRUE)

  metadata$rules$taxon_key <- NULL
  metadata$rules$taxon_name <- NULL
  attr(cleaned, "plot_data") <- metadata
  expect_match(plot(cleaned)$labels$caption,
               "Taxon: Name unavailable (taxonKey: unavailable)", fixed = TRUE)
})

test_that("taxon names use exact scientificName or the matching rank", {
  download <- data.frame(
    taxonKey = c("CQ4M", "CQ4M"),
    scientificName = c("Example species L.", "Example species L."),
    speciesKey = c("CQ4M", "CQ4M"), species = c("Example species", "Example species")
  )
  expect_equal(rule_download_taxon_names(download, c("CQ4M", "missing")),
               c("Example species L.", NA_character_))
  download$scientificName[2] <- "Different species"
  expect_equal(rule_download_taxon_names(download, "CQ4M"), "Example species")
  download$species[2] <- "Different species"
  expect_true(is.na(rule_download_taxon_names(download, "CQ4M")))

  download$taxonKey <- "child"
  download$speciesKey <- "parent"
  download$species <- NA_character_
  download$scientificName <- "Example species subsp. child"
  expect_true(is.na(rule_download_taxon_names(download, "parent")))
})

test_that("plotting respects retained suspicious records and zero matches", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  fixture <- plot_download_fixture()
  local_mocked_bindings(get_rule = function(...) fixture$rules)
  path <- tempfile(fileext = ".pdf")
  on.exit(unlink(path))
  grDevices::pdf(path)
  on.exit(grDevices::dev.off(), add = TRUE)

  retained <- clean_download(fixture$download, rm_suspicious = FALSE)
  expect_equal(nrow(retained), 3)
  expect_equal(retained$is_suspicious, c(TRUE, TRUE, FALSE))
  p <- plot(retained, zoom = TRUE)
  expect_equal(p$labels$subtitle, "66.7% of checked records flagged SUSPICIOUS")
  expect_match(p$labels$caption, "SUSPICIOUS: 2 matched; 0 removed", fixed = TRUE)
  expect_equal(nrow(p$layers[[3]]$data), 3)

  fixture$rules <- fixture$rules[0, ]
  unmatched <- clean_download(fixture$download)
  p <- plot(unmatched)
  expect_equal(p$labels$subtitle, "0.0% of checked records flagged SUSPICIOUS")
  expect_length(p$layers, 2)
  expect_equal(nrow(unmatched), 3)
  expect_true(all(as.character(p$layers[[2]]$data$plot_group) == "No SUSPICIOUS match"))
  expect_true(all(ggplot2::ggplot_build(p)$data[[2]]$colour == "#2563eb"))
  expect_equal(as.vector(ggplot2::ggplot_build(p)$plot$scales$get_scales("colour")$get_labels()), "No Annotation")
  expect_match(p$labels$caption, "Rules matched: 0", fixed = TRUE)
  expect_false(grepl("Rule #", p$labels$caption, fixed = TRUE))

  fixture <- plot_download_fixture()
  fixture$rules$datasetKey <- "different-dataset"
  no_matches <- clean_download(fixture$download)
  p <- plot(no_matches)
  expect_equal(nrow(no_matches), 3)
  expect_length(p$layers, 2)
  expect_true(all(as.character(p$layers[[2]]$data$plot_group) == "No SUSPICIOUS match"))
  expect_match(p$labels$caption, "Rules matched: 0", fixed = TRUE)
})

test_that("all removed records can be plotted and a single point can be zoomed", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  fixture <- plot_download_fixture()
  local_mocked_bindings(get_rule = function(...) fixture$rules)
  cleaned <- clean_download(fixture$download[1, , drop = FALSE])
  expect_equal(nrow(cleaned), 0)
  path <- tempfile(fileext = ".pdf")
  on.exit(unlink(path))
  grDevices::pdf(path)
  on.exit(grDevices::dev.off(), add = TRUE)

  p <- plot(cleaned, zoom = TRUE)
  expect_equal(p$labels$subtitle, "100.0% of checked records flagged SUSPICIOUS")
  expect_equal(nrow(p$layers[[3]]$data), 1)
  expect_equal(p$coordinates$limits$x, c(-0.5, 0.5))
  expect_equal(p$coordinates$limits$y, c(-0.5, 0.5))
  expect_match(p$labels$caption, "SUSPICIOUS: 1 matched; 1 removed", fixed = TRUE)
})

test_that("plotting reports missing metadata and invalid coordinates", {
  legacy <- structure(data.frame(), class = c("rule_download", "data.frame"))
  expect_error(plot(legacy), "rerun clean_download")
  attr(legacy, "plot_data") <- list(
    points = data.frame(decimalLongitude = c(0, 181), decimalLatitude = c(0, 0), is_suspicious = c(FALSE, FALSE)),
    matches = data.frame(point_index = integer(), rule_id = integer()),
    rules = data.frame(rule_id = integer(), geometry = character()),
    rm_suspicious = TRUE
  )
  path <- tempfile(fileext = ".pdf")
  on.exit(unlink(path))
  grDevices::pdf(path)
  on.exit(grDevices::dev.off(), add = TRUE)

  expect_warning(p <- plot(legacy), "1 record\\(s\\) with invalid coordinates")
  expect_equal(nrow(p$layers[[2]]$data), 1)
  expect_equal(p$labels$subtitle, "0.0% of checked records flagged SUSPICIOUS")
  expect_match(p$labels$caption, "Records checked: 2", fixed = TRUE)
  expect_error(plot(legacy, alpha = 2), "alpha must be")
  expect_error(plot(legacy, zoom = NA), "zoom must be")
  metadata <- attr(legacy, "plot_data")
  metadata$points$is_suspicious <- c(FALSE, TRUE)
  metadata$matches <- data.frame(point_index = 2L, rule_id = 42L)
  attr(legacy, "plot_data") <- metadata
  expect_error(plot(legacy), "Matching rule geometries are unavailable")
  metadata$rules <- data.frame(rule_id = 42L, geometry = "POLYGON ((-1 -1, 1 -1, 1 1, -1 1, -1 -1))")
  attr(legacy, "plot_data") <- metadata
  expect_warning(p <- plot(legacy), "1 record\\(s\\) with invalid coordinates")
  expect_equal(p$labels$subtitle, "50.0% of checked records flagged SUSPICIOUS")
  metadata$points$decimalLongitude <- c(181, 182)
  attr(legacy, "plot_data") <- metadata
  expect_warning(
    expect_error(plot(legacy), "No valid occurrence coordinates"),
    "2 record\\(s\\) with invalid coordinates"
  )
})
