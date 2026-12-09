render_rules_plot <- function(rules, path) {
  grDevices::pdf(path)
  on.exit(grDevices::dev.off())
  plot(rules)
}

test_that("rule IDs label visible polygon areas, including inverted polygons", {
  rules <- tibble::tibble(
    id = c(514073L, 102L, 103L, 104L),
    annotation = "SUSPICIOUS",
    geometry = c(
      "POLYGON ((-180 -85, 180 -85, 180 85, -180 85, -180 -85), (-10 -10, -10 10, 10 10, 10 -10, -10 -10))",
      "POLYGON ((-5 -5, 5 -5, 5 5, -5 5, -5 -5))",
      "POLYGON ((-5 -5, 5 -5, 5 5, -5 5, -5 -5))",
      "POLYGON ((40 40, 50 40, 50 50, 40 50, 40 40))"
    )
  )
  class(rules) <- c("gbifrules_rules", class(rules))
  path <- tempfile(fileext = ".pdf")
  on.exit(unlink(path))
  grDevices::pdf(path)
  on.exit(grDevices::dev.off(), add = TRUE)

  default <- plot(rules, main = "Example")
  expect_false(any(vapply(default$layers, function(layer) inherits(layer$geom, "GeomLabel"), logical(1))))
  expect_error(plot(rules, show_rule_ids = NA), "show_rule_ids must be TRUE or FALSE")
  p <- plot(rules, main = "Example", xlim = c(-20, 20), ylim = c(-20, 20), show_rule_ids = TRUE)
  labels <- p$layers[[length(p$layers)]]$data
  expect_equal(labels$label, c("#514073", "#102\n#103"))
  coords <- sf::st_coordinates(labels)
  expect_true(all(coords[, "X"] >= -20 & coords[, "X"] <= 20))
  expect_true(all(coords[, "Y"] >= -20 & coords[, "Y"] <= 20))
  inverted <- sf::st_as_sfc(rules$geometry[1])
  expect_length(sf::st_within(sf::st_set_crs(sf::st_geometry(labels)[1], NA), inverted)[[1]], 1)
  expect_equal(ggplot2::ggplot_build(p)$data[[length(p$layers)]]$label, labels$label)

  outside <- plot(rules[4, ], main = "Example", xlim = c(-20, 20), ylim = c(-20, 20), show_rule_ids = TRUE)
  expect_false(any(vapply(outside$layers, function(layer) inherits(layer$geom, "GeomLabel"), logical(1))))
  rules$id[2] <- NA_integer_
  expect_warning(plot(rules, main = "Example", show_rule_ids = TRUE), "1 rule\\(s\\) without IDs")
  rules$id <- NULL
  expect_warning(plot(rules, main = "Example", show_rule_ids = TRUE), "Rule IDs are unavailable")
})

test_that("plot method draws rule polygons by annotation", {
  rules <- tibble::tibble(
    annotation = c("NATIVE", "SUSPICIOUS", "CUSTOM"),
    geometry = c(
      "POLYGON ((0 0, 1 0, 1 1, 0 1, 0 0))",
      "POLYGON ((2 0, 3 0, 3 1, 2 1, 2 0))",
      "POLYGON ((4 0, 5 0, 5 1, 4 1, 4 0))"
    )
  )
  class(rules) <- c("gbifrules_rules", class(rules))
  path <- tempfile(fileext = ".pdf")

  expect_silent(render_rules_plot(rules, path))
  expect_gt(file.info(path)$size, 0)
  unlink(path)
})

test_that("plot method reports empty and geometry-free rules", {
  empty_rules <- tibble::tibble(
    annotation = character(),
    geometry = character()
  )
  class(empty_rules) <- c("gbifrules_rules", class(empty_rules))

  expect_error(plot(empty_rules), "No rules to plot")

  rules_without_geometry <- tibble::tibble(
    annotation = "NATIVE",
    geometry = NA_character_
  )
  class(rules_without_geometry) <- c("gbifrules_rules", class(rules_without_geometry))

  expect_warning(
    expect_error(plot(rules_without_geometry), "No rule geometries"),
    "without geometry"
  )
})

test_that("rule colors are translucent over the offline map", {
  skip_if_not(capabilities("cairo"))
  rules <- tibble::tibble(
    annotation = "NATIVE",
    geometry = "POLYGON ((-5 50, 0 50, 0 55, -5 55, -5 50))"
  )
  class(rules) <- c("gbifrules_rules", class(rules))
  path <- tempfile(fileext = ".svg")
  on.exit(unlink(path))

  grDevices::svg(path)
  plot(rules)
  grDevices::dev.off()
  svg <- readLines(path, warn = FALSE)
  basemap <- grep("fill:rgb\\(93\\.333333%,93\\.333333%,93\\.333333%\\)", svg)
  polygon <- grep("fill:rgb\\(13\\.333333%,77\\.254902%,36\\.862745%\\);fill-opacity:0\\.4", svg)
  expect_gt(length(basemap), 0)
  expect_gt(length(polygon), 0)
  expect_lt(min(basemap), min(polygon))

  grDevices::svg(path)
  plot(rules, alpha = 0.6)
  grDevices::dev.off()
  svg <- readLines(path, warn = FALSE)
  expect_true(any(grepl("fill-opacity:0\\.6", svg)))

  expect_error(plot(rules, alpha = 1.1), "alpha must be a number between 0 and 1")
  expect_error(plot(rules, alpha = NA_real_), "alpha must be a number between 0 and 1")
})

test_that("rule plots default to a global view and can zoom to geometries", {
  rules <- tibble::tibble(
    annotation = "NATIVE",
    geometry = "POLYGON ((-5 50, 0 50, 0 55, -5 55, -5 50))"
  )
  class(rules) <- c("gbifrules_rules", class(rules))
  path <- tempfile(fileext = ".pdf")
  on.exit(unlink(path))
  grDevices::pdf(path)
  on.exit(grDevices::dev.off(), add = TRUE)

  global <- plot(rules)
  expect_s3_class(global, "ggplot")
  expect_equal(global$coordinates$limits$x, c(-180, 180))
  expect_equal(global$coordinates$limits$y, c(-90, 90))

  zoomed <- plot(rules, zoom = TRUE)
  expect_equal(zoomed$coordinates$limits$x, c(-5, 0))
  expect_equal(zoomed$coordinates$limits$y, c(50, 55))

  custom <- plot(rules, zoom = TRUE, xlim = c(-20, 20), ylim = c(30, 60))
  expect_equal(custom$coordinates$limits$x, c(-20, 20))
  expect_equal(custom$coordinates$limits$y, c(30, 60))
  custom_x <- plot(rules, xlim = c(-20, 20))
  expect_equal(custom_x$coordinates$limits$y, c(-90, 90))
  expect_error(plot(rules, zoom = NA), "zoom must be TRUE or FALSE")
})

test_that("small rules receive annotation-colored dots relative to the view", {
  rules <- tibble::tibble(
    annotation = c("NATIVE", "INTRODUCED", "MANAGED", "FORMER", "SUSPICIOUS"),
    geometry = c(
      "POLYGON ((0 0, 0.1 0, 0.1 0.1, 0 0.1, 0 0))",
      "POLYGON ((0 0, 3.59 0, 3.59 1.79, 0 1.79, 0 0))",
      "POLYGON ((0 0, 3.6 0, 3.6 1, 0 1, 0 0))",
      "POLYGON ((0 0, 1 0, 1 1.8, 0 1.8, 0 0))",
      "POLYGON ((10 10, 10.1 10, 10.1 10.1, 10 10.1, 10 10), (10.02 10.02, 10.08 10.02, 10.08 10.08, 10.02 10.08, 10.02 10.02))"
    )
  )
  class(rules) <- c("gbifrules_rules", class(rules))
  path <- tempfile(fileext = ".pdf")
  on.exit(unlink(path))
  grDevices::pdf(path)
  on.exit(grDevices::dev.off(), add = TRUE)

  global <- plot(rules, main = "Example")
  dots <- global$layers[[3]]$data
  dot_data <- ggplot2::ggplot_build(global)$data[[3]]
  expect_equal(dots$annotation, c("NATIVE", "INTRODUCED", "SUSPICIOUS"))
  expect_equal(as.character(sf::st_geometry_type(dots)), rep("POINT", 3))
  expect_equal(dot_data$fill, c("#22c55e", "#3b82f6", "#ef4444"))
  expect_equal(dot_data$alpha, rep(1, 3))
  polygon <- sf::st_set_crs(sf::st_geometry(global$layers[[2]]$data)[5], NA)
  dot <- sf::st_set_crs(sf::st_geometry(dots)[3], NA)
  expect_true(length(sf::st_within(dot, polygon)[[1]]) == 1L)

  custom <- plot(rules, main = "Example", xlim = c(-15, 15), ylim = c(-15, 15))
  expect_equal(custom$layers[[3]]$data$annotation, c("NATIVE", "SUSPICIOUS"))
  zoomed <- plot(rules[1, ], main = "Example", zoom = TRUE)
  expect_length(zoomed$layers, 2)
})

test_that("coordinate ticks are omitted globally but retained when zoomed", {
  rules <- tibble::tibble(
    annotation = "NATIVE",
    geometry = "POLYGON ((-5 50, 0 50, 0 55, -5 55, -5 50))"
  )
  class(rules) <- c("gbifrules_rules", class(rules))
  path <- tempfile(fileext = ".pdf")
  on.exit(unlink(path))
  grDevices::pdf(path)
  on.exit(grDevices::dev.off(), add = TRUE)

  global <- plot(rules)
  expect_s3_class(global$theme$axis.text, "element_blank")
  expect_s3_class(global$theme$axis.ticks, "element_blank")
  zoomed <- plot(rules, zoom = TRUE)
  expect_false(inherits(zoomed$theme$axis.text, "element_blank"))
  custom <- plot(rules, xlim = c(-20, 20))
  expect_false(inherits(custom$theme$axis.text, "element_blank"))
})

test_that("plot titles resolve one checklist-qualified taxon and summarize mixed taxa", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  lookup_calls <- list()
  local_mocked_bindings(
    get_rule_taxon_name = function(checklist_key, taxon_key) {
      lookup_calls[[length(lookup_calls) + 1L]] <<- c(checklist_key, taxon_key)
      "Ambystoma mexicanum"
    }
  )

  rules <- tibble::tibble(taxonKey = c("CQ4M", "CQ4M"), checklistKey = c("col", "col"))
  expect_equal(rule_plot_title(rules), "Ambystoma mexicanum")
  expect_equal(lookup_calls, list(c("col", "CQ4M")))

  rules$taxonKey[2] <- "OTHER"
  expect_equal(rule_plot_title(rules), "Multiple taxa (2)")
  expect_length(lookup_calls, 1)

  rules$taxonKey[2] <- "CQ4M"
  rules$checklistKey[2] <- "another-checklist"
  expect_equal(rule_plot_title(rules), "Multiple taxa (2)")
  expect_length(lookup_calls, 1)

  rules <- rules[1, ]
  rules$checklistKey <- NA_character_
  expect_warning(
    expect_equal(rule_plot_title(rules), "Taxon CQ4M"),
    "checklistKey is missing"
  )
})

test_that("plot subtitle distinguishes returned and plotted rules", {
  expect_equal(rule_plot_subtitle(1L, 1L), "1 rule returned")
  expect_equal(rule_plot_subtitle(3L, 3L), "3 rules returned")
  expect_equal(rule_plot_subtitle(3L, 2L), "3 rules returned (2 plotted)")
})

test_that("name lookup failures report the cause and preserve the taxon key", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  local_mocked_bindings(
    req_perform = function(...) stop("service unavailable"),
    .package = "httr2"
  )
  expect_warning(
    expect_equal(get_rule_taxon_name("col", "CQ4M"), "Taxon CQ4M"),
    "Could not look up scientific name.*service unavailable"
  )
})

test_that("name lookup includes authorship when available without duplicating it", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  response <- list(
    scientificName = "Ambystoma mexicanum",
    scientificNameAuthorship = "(Shaw & Nodder, 1798)"
  )
  local_mocked_bindings(
    req_perform = function(...) NULL,
    resp_body_json = function(...) response,
    .package = "httr2"
  )

  full_name <- "Ambystoma mexicanum (Shaw & Nodder, 1798)"
  expect_equal(get_rule_taxon_name("col", "CQ4M"), full_name)
  response$scientificName <- full_name
  expect_equal(get_rule_taxon_name("col", "CQ4M"), full_name)
  response$scientificName <- "Ambystoma mexicanum"
  response$scientificNameAuthorship <- NULL
  expect_equal(get_rule_taxon_name("col", "CQ4M"), "Ambystoma mexicanum")
})

test_that("single-rule details describe the selected filters and negation", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  local_mocked_bindings(
    get_project = function(id) tibble::tibble(id = id, name = "Example project")
  )
  local_mocked_bindings(
    dataset_get = function(uuid) tibble::tibble(title = "Example dataset"),
    .package = "rgbif"
  )
  rule <- tibble::tibble(
    datasetKey = "4fa7b334-ce0d-4e88-aaae-2e0c138d049e",
    basisOfRecord = "HUMAN_OBSERVATION, MACHINE_OBSERVATION",
    basisOfRecordNegated = TRUE,
    yearRange = "2000,2023",
    projectId = 42L
  )
  expect_equal(
    rule_plot_details(rule),
    c(
      "Complex rule",
      "Dataset: Example dataset (key: 4fa7b334-ce0d-4e88-aaae-2e0c138d049e)",
      "Basis of record (excluded): HUMAN_OBSERVATION, MACHINE_OBSERVATION",
      "Year range: 2000,2023",
      "Project: Example project (ID: 42)"
    )
  )
  rule$basisOfRecordNegated <- FALSE
  expect_match(rule_plot_details(rule)[3], "Basis of record \\(included\\)")
  rule$basisOfRecordNegated <- NA
  expect_match(rule_plot_details(rule)[3], "Basis of record \\(negation unspecified\\)")
  rule$datasetKey <- NA_character_
  rule$basisOfRecord <- NA_character_
  rule$yearRange <- ""
  rule$projectId <- NA_integer_
  expect_length(rule_plot_details(rule), 0)
})

test_that("details are drawn only for a single-rule plot", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  lookup_ids <- character()
  local_mocked_bindings(
    get_project = function(id) {
      lookup_ids <<- c(lookup_ids, id)
      tibble::tibble(id = id, name = "Example project")
    }
  )
  dataset_keys <- character()
  local_mocked_bindings(
    dataset_get = function(uuid) {
      dataset_keys <<- c(dataset_keys, uuid)
      tibble::tibble(title = "Example dataset")
    },
    .package = "rgbif"
  )
  rule <- tibble::tibble(
    annotation = "NATIVE",
    geometry = "POLYGON ((-5 50, 0 50, 0 55, -5 55, -5 50))",
    datasetKey = "dataset-123",
    basisOfRecord = "HUMAN_OBSERVATION",
    basisOfRecordNegated = FALSE,
    yearRange = "2000,2023",
    projectId = 42L
  )
  class(rule) <- c("gbifrules_rules", class(rule))
  path <- tempfile(fileext = ".pdf")
  on.exit(unlink(path))
  grDevices::pdf(path)
  on.exit(grDevices::dev.off(), add = TRUE)

  p <- plot(rule, main = "Example")
  expect_equal(
    p$labels$caption,
    paste(
      "<b>Complex rule</b>",
      "Dataset: Example dataset (key: dataset-123)",
      "Basis of record (included): HUMAN\\_OBSERVATION",
      "Year range: 2000,2023",
      "Project: Example project (ID: 42)",
      sep = "<br>"
    )
  )
  expect_s3_class(p$theme$plot.caption, "element_markdown")
  expect_equal(lookup_ids, "42")
  expect_equal(dataset_keys, "dataset-123")
  expect_equal(p$labels$title, "Example")
  customized <- p + ggplot2::labs(caption = "Custom caption") +
    ggplot2::theme(plot.caption = ggtext::element_markdown(size = 12))
  expect_equal(customized$labels$caption, "Custom caption")
  expect_equal(customized$theme$plot.caption$size, 12)
  expect_s3_class(ggplot2::ggplotGrob(customized), "gtable")
  outlined <- plot(rule, main = "Example", colour = "red")
  expect_equal(ggplot2::ggplot_build(outlined)$data[[2]]$colour, "red")
  expect_null(plot(rule[c(1, 1), ], main = "Example")$labels$caption)
  expect_equal(lookup_ids, c("42", "42"))
  expect_equal(dataset_keys, c("dataset-123", "dataset-123"))
})

test_that("dataset lookup failures warn and preserve the key", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  dataset <- tibble::tibble(title = character())
  local_mocked_bindings(
    dataset_get = function(uuid) dataset,
    .package = "rgbif"
  )
  rule <- tibble::tibble(datasetKey = "dataset-123")

  expect_warning(
    expect_equal(rule_plot_details(rule), c("Complex rule", "Dataset: dataset-123")),
    "Could not look up dataset title for dataset dataset-123.*unavailable"
  )
  dataset <- tibble::tibble(title = " ")
  expect_warning(
    expect_equal(rule_plot_details(rule), c("Complex rule", "Dataset: dataset-123")),
    "Could not look up dataset title"
  )
  dataset <- tibble::tibble(title = NA_character_)
  expect_warning(
    expect_equal(rule_plot_details(rule), c("Complex rule", "Dataset: dataset-123")),
    "Could not look up dataset title"
  )
})

test_that("dataset lookup errors are reported and absent keys do not trigger a lookup", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  local_mocked_bindings(
    dataset_get = function(uuid) stop("service unavailable"),
    .package = "rgbif"
  )
  expect_warning(
    expect_equal(rule_plot_details(tibble::tibble(datasetKey = "dataset-123")),
                 c("Complex rule", "Dataset: dataset-123")),
    "Could not look up dataset title for dataset dataset-123.*service unavailable"
  )
  expect_silent(expect_length(rule_plot_details(tibble::tibble(datasetKey = NA_character_)), 0))
  expect_silent(expect_length(rule_plot_details(tibble::tibble(projectId = NA_integer_)), 0))
})

test_that("project lookup failures warn and preserve the ID", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  project <- tibble::tibble(id = integer(), name = character())
  local_mocked_bindings(get_project = function(id) project)
  rule <- tibble::tibble(projectId = 42L)

  expect_warning(
    expect_equal(rule_plot_details(rule), "Project ID: 42"),
    "Could not look up project name for project 42.*unavailable"
  )
  project <- tibble::tibble(id = 42L, name = " ")
  expect_warning(
    expect_equal(rule_plot_details(rule), "Project ID: 42"),
    "Could not look up project name"
  )
  project <- tibble::tibble(id = 42L, name = NA_character_)
  expect_warning(
    expect_equal(rule_plot_details(rule), "Project ID: 42"),
    "Could not look up project name"
  )
})

test_that("project lookup errors are reported and absent IDs do not trigger a lookup", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  local_mocked_bindings(get_project = function(id) stop("service unavailable"))
  expect_warning(
    expect_equal(rule_plot_details(tibble::tibble(projectId = 42L)), "Project ID: 42"),
    "Could not look up project name for project 42.*service unavailable"
  )
  expect_silent(expect_length(rule_plot_details(tibble::tibble(projectId = NA_integer_)), 0))
  expect_silent(expect_length(rule_plot_details(tibble::tibble(datasetKey = NA_character_)), 0))
})

test_that("complex rule label follows additional criteria, not project membership", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  local_mocked_bindings(
    get_rule_dataset_title = function(dataset_key) "Dataset",
    get_rule_project_name = function(project_id) "Project"
  )

  expect_equal(rule_plot_details(tibble::tibble(datasetKey = "key"))[1], "Complex rule")
  expect_equal(rule_plot_details(tibble::tibble(basisOfRecord = "HUMAN_OBSERVATION"))[1], "Complex rule")
  expect_equal(rule_plot_details(tibble::tibble(yearRange = "2000,2023"))[1], "Complex rule")
  expect_equal(rule_plot_details(tibble::tibble(basisOfRecordNegated = TRUE)), "Complex rule")
  expect_equal(rule_plot_details(tibble::tibble(projectId = 42L)), "Project: Project (ID: 42)")
  expect_length(
    rule_plot_details(tibble::tibble(
      datasetKey = NA_character_, basisOfRecord = " ", yearRange = "",
      basisOfRecordNegated = FALSE
    )),
    0
  )
})

test_that("complex heading is bold and rule details remain literal", {
  skip_if_not(utils::packageVersion("testthat") >= "3.1.7")
  local_mocked_bindings(
    get_rule_project_name = function(project_id) "A & B <tag> *name*"
  )
  rule <- tibble::tibble(
    annotation = "NATIVE",
    geometry = "POLYGON ((-5 50, 0 50, 0 55, -5 55, -5 50))",
    basisOfRecord = "HUMAN_OBSERVATION",
    yearRange = "<1800",
    projectId = 42L
  )
  class(rule) <- c("gbifrules_rules", class(rule))
  path <- tempfile(fileext = ".pdf")
  on.exit(unlink(path))
  grDevices::pdf(path)
  on.exit(grDevices::dev.off(), add = TRUE)

  p <- plot(rule, main = "Example")
  grob <- ggplot2::ggplotGrob(p)
  caption <- grob$grobs[[which(grob$layout$name == "caption")]]
  words <- caption$children[[1]]$children
  labels <- vapply(words, function(word) word$label, character(1))
  fonts <- vapply(words, function(word) as.integer(word$gp$font), integer(1))
  expect_equal(unname(fonts[match(c("Complex", "rule"), labels)]), c(2L, 2L))
  expect_equal(unname(fonts[match(c("Year", "<1800"), labels)]), c(1L, 1L))
  expect_true(all(c("HUMAN_OBSERVATION", "&", "<tag>", "*name*") %in% labels))
})

test_that("long filter details are wrapped and plotted", {
  rule <- tibble::tibble(
    annotation = "NATIVE",
    geometry = "POLYGON ((-5 50, 0 50, 0 55, -5 55, -5 50))",
    basisOfRecord = paste(rep("HUMAN_OBSERVATION", 5), collapse = ", "),
    basisOfRecordNegated = TRUE
  )
  class(rule) <- c("gbifrules_rules", class(rule))
  path <- tempfile(fileext = ".pdf")
  on.exit(unlink(path))
  grDevices::pdf(path)
  on.exit(grDevices::dev.off(), add = TRUE)

  p <- plot(rule, main = "Example")
  expect_match(p$labels$caption, "<br>")
  caption <- gsub("<b>Complex rule</b>", "Complex rule", p$labels$caption, fixed = TRUE)
  caption <- gsub("<br>", " ", caption, fixed = TRUE)
  caption <- gsub("\\_", "_", caption, fixed = TRUE)
  expect_equal(caption, paste(rule_plot_details(rule), collapse = " "))
})
