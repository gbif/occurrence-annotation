#' Plot annotation rules
#'
#' Plot rule polygons over an offline world map, with translucent colors mapped
#' to their annotation terms. The default view is global; use \code{zoom = TRUE}
#' to fit the view to the rule geometries. Default vocabulary terms use the GBIF
#' annotation colors; custom terms receive distinct colors. Coordinate axes
#' are shown when zooming or using custom limits, but not in the default global view.
#' A rule whose bounding box is less than 1% of both the view width and height
#' is also marked with an opaque dot in its annotation color. The polygon remains
#' visible, and the threshold is recalculated when using \code{zoom}, \code{xlim}
#' or \code{ylim}. When \code{show_rule_ids = TRUE}, visible rule polygons
#' are labelled with their rule IDs; IDs at the same position are combined.
#' For a single taxon and checklist, the default title is looked up from the GBIF
#' API and includes authorship when available. Multiple taxa are summarized rather
#' than looked up individually. The rule count refers to the returned page, not
#' all rules matching the query. A single-rule plot shows its dataset, basis of
#' record, year range and project when specified. It is labelled "Complex rule"
#' if it has a dataset, basis of record, year range or negated basis of record.
#' The dataset title is looked up using \code{rgbif::dataset_get()}, and the
#' project name using \code{get_project()}. If a lookup fails, the plot shows
#' the dataset key or project ID and issues a warning. The returned ggplot can
#' be customized with additional ggplot2 layers, labels and themes. Caption
#' text uses Markdown; use \code{ggtext::element_markdown()} to retain its styling.
#'
#' @param x A result returned by \code{get_rule()}.
#' @param ... Additional arguments passed to \code{ggplot2::geom_sf()} for the
#'   rule polygons.
#' @param main Optional plot title. If supplied, no taxon name lookup is performed.
#' @param sub Optional plot subtitle. Defaults to the number of returned rules
#'   and, if different, the number with geometry plotted.
#' @param alpha Polygon opacity, from 0 (transparent) to 1 (opaque). Defaults to 0.4.
#' @param zoom Logical; if TRUE, fit the view to the rule geometries. Defaults to FALSE.
#' @param xlim,ylim Optional longitude and latitude limits. Supplied limits override
#'   the corresponding limits chosen by \code{zoom}.
#' @param show_rule_ids Logical; if TRUE, label visible rules with their IDs.
#'   Defaults to FALSE.
#'
#' @return Invisibly, a ggplot object. The plot is also drawn when called.
#' @method plot gbifrules_rules
#' @export
#' @examples
#' \dontrun{
#' rules <- get_rule(taxonKey = "CQ4M")
#' plot(rules) + ggplot2::theme(plot.caption = ggtext::element_markdown(size = 9))
#' }
plot.gbifrules_rules <- function(x, ..., main = NULL, sub = NULL, alpha = 0.4,
                                 zoom = FALSE, xlim = NULL, ylim = NULL,
                                 show_rule_ids = FALSE) {
  if (!is.numeric(alpha) || length(alpha) != 1L || is.na(alpha) ||
      !is.finite(alpha) || alpha < 0 || alpha > 1) {
    stop("alpha must be a number between 0 and 1.", call. = FALSE)
  }
  if (!is.logical(zoom) || length(zoom) != 1L || is.na(zoom)) {
    stop("zoom must be TRUE or FALSE.", call. = FALSE)
  }
  if (!is.logical(show_rule_ids) || length(show_rule_ids) != 1L || is.na(show_rule_ids)) {
    stop("show_rule_ids must be TRUE or FALSE.", call. = FALSE)
  }

  if (nrow(x) == 0L) {
    stop("No rules to plot.", call. = FALSE)
  }

  required_columns <- c("geometry", "annotation")
  missing_columns <- setdiff(required_columns, names(x))
  if (length(missing_columns) > 0L) {
    stop(
      "Cannot plot rules without columns: ",
      paste(missing_columns, collapse = ", "),
      call. = FALSE
    )
  }

  geometry <- as.character(x$geometry)
  has_geometry <- !is.na(geometry) & nzchar(trimws(geometry))
  if (any(!has_geometry)) {
    warning(
      sum(!has_geometry),
      " rule(s) without geometry will not be plotted.",
      call. = FALSE
    )
  }
  if (!any(has_geometry)) {
    stop("No rule geometries are available to plot.", call. = FALSE)
  }

  annotations <- as.character(x$annotation[has_geometry])
  annotations[is.na(annotations) | !nzchar(annotations)] <- "UNKNOWN"
  annotation_levels <- sort(unique(annotations))

  annotation_colors <- rule_annotation_colors(annotation_levels)

  rule_geometries <- sf::st_as_sfc(geometry[has_geometry], crs = 4326)
  if (is.null(main)) main <- rule_plot_title(x[has_geometry, , drop = FALSE])
  if (is.null(sub)) sub <- rule_plot_subtitle(nrow(x), sum(has_geometry))
  details <- if (nrow(x) == 1L) rule_plot_details(x) else character()
  show_axes <- zoom || !is.null(xlim) || !is.null(ylim)
  bounds <- if (zoom) sf::st_bbox(rule_geometries) else c(
    xmin = -180, ymin = -90, xmax = 180, ymax = 90
  )
  if (is.null(xlim)) xlim <- unname(bounds[c("xmin", "xmax")])
  if (is.null(ylim)) ylim <- unname(bounds[c("ymin", "ymax")])

  rules_sf <- sf::st_sf(annotation = annotations, geometry = rule_geometries)
  small <- vapply(rule_geometries, function(geometry) {
    box <- sf::st_bbox(geometry)
    all(is.finite(box)) &&
      box["xmax"] - box["xmin"] < 0.01 * abs(diff(xlim)) &&
      box["ymax"] - box["ymin"] < 0.01 * abs(diff(ylim))
  }, logical(1))
  caption <- if (length(details)) {
    lines <- unlist(lapply(details, strwrap, width = 65), use.names = FALSE)
    lines <- escape_rule_caption(lines)
    if (identical(details[1], "Complex rule")) lines[1] <- "<b>Complex rule</b>"
    paste(lines, collapse = "<br>")
  } else {
    NULL
  }
  result <- rule_plot_basemap() +
    ggplot2::geom_sf(
      data = rules_sf, mapping = ggplot2::aes(fill = .data$annotation),
      alpha = alpha, ...
    )
  if (any(small)) {
    point_geometries <- sf::st_geometry(rules_sf)[small] |>
      sf::st_set_crs(NA) |>
      sf::st_point_on_surface() |>
      sf::st_set_crs(sf::st_crs(rule_geometries))
    point_rules <- sf::st_sf(annotation = annotations[small], geometry = point_geometries)
    result <- result + ggplot2::geom_sf(
      data = point_rules, mapping = ggplot2::aes(fill = .data$annotation),
      shape = 21, size = 2.5, colour = "black", stroke = 0.25, alpha = 1,
      show.legend = FALSE
    )
  }
  if (show_rule_ids && !"id" %in% names(x)) {
    warning("Rule IDs are unavailable; rules will not be labelled.", call. = FALSE)
  } else if (show_rule_ids) {
    ids <- x$id[has_geometry]
    missing_id <- is.na(ids) | !nzchar(trimws(as.character(ids)))
    if (any(missing_id)) {
      warning(sum(missing_id), " rule(s) without IDs will not be labelled.", call. = FALSE)
    }
    if (any(!missing_id)) {
      labels <- rule_plot_labels(rule_geometries[!missing_id], ids[!missing_id], xlim, ylim)
      if (nrow(labels) > 0L) result <- result + rule_plot_label_layer(labels)
    }
  }
  result <- result +
    ggplot2::scale_fill_manual(values = annotation_colors, name = "Annotation") +
    ggplot2::coord_sf(
      xlim = xlim, ylim = ylim, expand = FALSE, default_crs = sf::st_crs(4326)
    ) +
    ggplot2::labs(title = main, subtitle = sub, caption = caption, x = NULL, y = NULL) +
    ggplot2::theme_minimal() +
    ggplot2::theme(
      legend.position = "bottom",
      plot.caption.position = "plot",
      plot.caption = ggtext::element_markdown(hjust = 0)
    )
  if (!show_axes) {
    result <- result + ggplot2::theme(
      axis.text = ggplot2::element_blank(),
      axis.ticks = ggplot2::element_blank(),
      panel.grid = ggplot2::element_blank()
    )
  }
  print(result)
  invisible(result)
}

rule_plot_labels <- function(geometries, ids, xlim, ylim) {
  # Clip before choosing label positions so zoomed views label visible polygons.
  window <- sf::st_as_sfc(sf::st_bbox(c(
    xmin = min(xlim), ymin = min(ylim), xmax = max(xlim), ymax = max(ylim)
  )))
  visible <- geometries |>
    sf::st_set_crs(NA) |>
    sf::st_make_valid() |>
    sf::st_intersection(window)
  indices <- attr(visible, "idx")[, 1]
  nonempty <- !sf::st_is_empty(visible)
  visible <- visible[nonempty]
  indices <- indices[nonempty]
  if (length(visible) == 0L) {
    return(sf::st_sf(label = character(), geometry = sf::st_sfc(crs = 4326)))
  }
  points <- sf::st_point_on_surface(visible)
  coordinates <- sf::st_coordinates(points)
  labels <- tibble::tibble(
    x = coordinates[, "X"], y = coordinates[, "Y"],
    id = paste0("#", ids[indices])
  ) |>
    dplyr::group_by(.data$x, .data$y) |>
    dplyr::summarise(label = paste(unique(.data$id), collapse = "\n"), .groups = "drop")
  sf::st_as_sf(labels, coords = c("x", "y"), crs = 4326, remove = FALSE)
}

rule_plot_label_layer <- function(labels) {
  ggplot2::geom_label(
    data = labels, mapping = ggplot2::aes(x = .data$x, y = .data$y, label = .data$label),
    fill = "white", alpha = 0.85, size = 3,
    show.legend = FALSE, inherit.aes = FALSE
  )
}

rule_annotation_colors <- function(annotation_levels = character()) {
  colors <- c(
    NATIVE = "#22c55e",
    INTRODUCED = "#3b82f6",
    MANAGED = "#a855f7",
    FORMER = "#f97316",
    VAGRANT = "#06b6d4",
    SUSPICIOUS = "#ef4444",
    OTHER = "#6b7280"
  )
  custom_annotations <- setdiff(annotation_levels, names(colors))
  if (length(custom_annotations) > 0L) {
    custom_colors <- grDevices::hcl.colors(length(custom_annotations), "Dark 3")
    names(custom_colors) <- custom_annotations
    colors <- c(colors, custom_colors)
  }
  colors
}

rule_plot_basemap <- function() {
  ggplot2::ggplot() +
    ggplot2::geom_polygon(
      data = ggplot2::map_data("world"),
      mapping = ggplot2::aes(x = .data$long, y = .data$lat, group = .data$group),
      fill = "#eeeeee", colour = "#999999", linewidth = 0.2
    )
}

escape_rule_caption <- function(text) {
  text <- gsub("\\", "\\\\", text, fixed = TRUE)
  for (character in c("*", "_", "`", "[", "]")) {
    text <- gsub(character, paste0("\\", character), text, fixed = TRUE)
  }
  text <- gsub("&", "&amp;", text, fixed = TRUE)
  text <- gsub("<", "&lt;", text, fixed = TRUE)
  gsub(">", "&gt;", text, fixed = TRUE)
}

rule_plot_details <- function(rule) {
  details <- character()
  value <- function(field) {
    if (!field %in% names(rule)) return(NULL)
    v <- rule[[field]][[1]]
    if (is.null(v) || length(v) == 0L) return(NULL)
    v <- as.character(v)
    v <- v[!is.na(v) & nzchar(trimws(v))]
    if (length(v) == 0L) return(NULL)
    paste(v, collapse = ", ")
  }

  dataset <- value("datasetKey")
  basis <- value("basisOfRecord")
  year_range <- value("yearRange")
  negated <- if ("basisOfRecordNegated" %in% names(rule)) rule$basisOfRecordNegated[[1]] else NA
  if (!is.null(dataset) || !is.null(basis) || !is.null(year_range) || isTRUE(negated)) {
    details <- c(details, "Complex rule")
  }

  if (!is.null(dataset)) {
    dataset_title <- get_rule_dataset_title(dataset)
    dataset_detail <- if (is.null(dataset_title)) {
      paste("Dataset:", dataset)
    } else {
      paste0("Dataset: ", dataset_title, " (key: ", dataset, ")")
    }
    details <- c(details, dataset_detail)
  }

  if (!is.null(basis)) {
    status <- if (isTRUE(negated)) "excluded" else if (identical(negated, FALSE)) "included" else "negation unspecified"
    details <- c(details, paste0("Basis of record (", status, "): ", basis))
  }

  if (!is.null(year_range)) details <- c(details, paste("Year range:", year_range))

  project <- value("projectId")
  if (!is.null(project)) {
    project_name <- get_rule_project_name(project)
    project_detail <- if (is.null(project_name)) {
      paste("Project ID:", project)
    } else {
      paste0("Project: ", project_name, " (ID: ", project, ")")
    }
    details <- c(details, project_detail)
  }

  details
}

get_rule_dataset_title <- function(dataset_key) {
  tryCatch(
    {
      dataset <- rgbif::dataset_get(uuid = dataset_key)
      if (!is.data.frame(dataset) || nrow(dataset) != 1L ||
          !is.character(dataset$title) || length(dataset$title) != 1L ||
          is.na(dataset$title[[1]]) || !nzchar(trimws(dataset$title[[1]]))) {
        stop("Dataset not found or dataset title unavailable.")
      }
      trimws(dataset$title[[1]])
    },
    error = function(e) {
      warning(
        "Could not look up dataset title for dataset ", dataset_key,
        ": ", conditionMessage(e), call. = FALSE
      )
      NULL
    }
  )
}

get_rule_project_name <- function(project_id) {
  tryCatch(
    {
      project <- get_project(id = project_id)
      if (!is.data.frame(project) || nrow(project) != 1L ||
          !is.character(project$name) || length(project$name) != 1L ||
          is.na(project$name[[1]]) || !nzchar(trimws(project$name[[1]]))) {
        stop("Project not found or project name unavailable.")
      }
      trimws(project$name[[1]])
    },
    error = function(e) {
      warning(
        "Could not look up project name for project ", project_id,
        ": ", conditionMessage(e), call. = FALSE
      )
      NULL
    }
  )
}

rule_plot_subtitle <- function(count, plotted) {
  label <- paste(count, if (count == 1L) "rule returned" else "rules returned")
  if (plotted != count) label <- paste0(label, " (", plotted, " plotted)")
  label
}

rule_plot_title <- function(rules) {
  if (!"taxonKey" %in% names(rules)) return("Annotation rules")

  taxon_keys <- as.character(rules$taxonKey)
  checklist_keys <- if ("checklistKey" %in% names(rules)) {
    as.character(rules$checklistKey)
  } else {
    rep(NA_character_, nrow(rules))
  }
  taxa <- unique(data.frame(taxonKey = taxon_keys, checklistKey = checklist_keys))
  if (any(is.na(taxa$taxonKey) | !nzchar(trimws(taxa$taxonKey)))) {
    return("Annotation rules (taxon information incomplete)")
  }
  if (nrow(taxa) > 1L) return(paste0("Multiple taxa (", nrow(taxa), ")"))

  taxon_key <- taxa$taxonKey[[1]]
  checklist_key <- taxa$checklistKey[[1]]
  if (is.na(checklist_key) || !nzchar(trimws(checklist_key))) {
    warning("Cannot look up scientific name: checklistKey is missing.", call. = FALSE)
    return(paste("Taxon", taxon_key))
  }
  get_rule_taxon_name(checklist_key, taxon_key)
}

get_rule_taxon_name <- function(checklist_key, taxon_key) {
  tryCatch(
    {
      response <- httr2::request("https://api.gbif.org/v2/experimental/taxon") |>
        httr2::req_url_path_append(checklist_key, taxon_key) |>
        httr2::req_timeout(10) |>
        httr2::req_perform() |>
        httr2::resp_body_json()
      name <- response$scientificName
      if (!is.character(name) || length(name) != 1L || is.na(name) ||
          !nzchar(trimws(name))) {
        stop("The GBIF response did not contain a scientific name.")
      }
      name <- trimws(name)
      authorship <- response$scientificNameAuthorship
      if (is.character(authorship) && length(authorship) == 1L &&
          !is.na(authorship) && nzchar(trimws(authorship))) {
        authorship <- trimws(authorship)
        if (!endsWith(name, authorship)) name <- paste(name, authorship)
      }
      name
    },
    error = function(e) {
      warning(
        "Could not look up scientific name for taxon ", taxon_key,
        ": ", conditionMessage(e), call. = FALSE
      )
      paste("Taxon", taxon_key)
    }
  )
}
