#' Plot a cleaned download
#'
#' Plot the records checked by \code{clean_download()} over an offline world map.
#' Points and rule polygons are colored by the selected annotation types.
#' Records without a selected match are blue and labelled "No Annotation"; other
#' types are not evaluated, so this does not imply no other annotations exist.
#' Records matching multiple selected types use a distinct "Multiple annotations"
#' color. With
#' \code{show_rule_ids = TRUE}, rules are labelled
#' with their IDs; IDs at the same position are combined. Removed records are
#' included in the map. The caption
#' summarizes the cleaning run, each matched rule's taxon name and key,
#' annotation type and number of matched records; a record can contribute to
#' more than one rule count. Taxon names come from \code{scientificName} for
#' the rule's exact \code{taxonKey}, or from its corresponding higher-taxonomy
#' name column. Missing or conflicting names are shown as unavailable.
#'
#' The map uses metadata captured when \code{clean_download()} ran, not the
#' current rows of a subsequently modified result. Records without coordinates
#' are excluded by \code{clean_download()} and are not represented. Results
#' created before rule geometry metadata was added must be regenerated. Older
#' results without taxon metadata remain plottable but show it as unavailable.
#' By default point opacity and size decrease with the number of records with
#' valid coordinates, including removed records. At most 1,000 points use
#' alpha 0.7 and size 1.5; 1,001-10,000 use 0.4 and 0.8; 10,001-100,000
#' use 0.2 and 0.5; and larger downloads use 0.1 and 0.3. Limits and zoom
#' do not change these defaults.
#'
#' @param x A result returned by \code{clean_download()}.
#' @param ... Additional arguments passed to \code{ggplot2::geom_point()}.
#' @param main Optional plot title.
#' @param sub Optional plot subtitle. Defaults to the percentage of checked
#'   records matching selected annotations, including checked records with invalid
#'   coordinates that cannot be plotted.
#' @param alpha Point opacity, from 0 to 1. NULL (default) selects it
#'   automatically based on the number of plottable records.
#' @param zoom Logical; if TRUE, fit the view to the plotted records.
#' @param xlim,ylim Optional longitude and latitude limits. Supplied limits
#'   override the corresponding limits chosen by \code{zoom}.
#' @param show_rule_ids Logical; if TRUE, label visible rules with their IDs.
#'   Defaults to FALSE.
#' @param size Point size. NULL (default) selects it automatically based on
#'   the number of plottable records.
#'
#' @return Invisibly, a ggplot object. The plot is also drawn when called.
#' @method plot rule_download
#' @export
#' @examples
#' \dontrun{
#' cleaned <- clean_download(download)
#' plot(cleaned)
#' plot(cleaned, zoom = TRUE)
#' plot(cleaned, alpha = 0.1, size = 0.3)
#' }
plot.rule_download <- function(x, ..., main = NULL, sub = NULL, alpha = NULL,
                               zoom = FALSE, xlim = NULL, ylim = NULL,
                               show_rule_ids = FALSE, size = NULL) {
  if (!is.null(alpha) && (!is.numeric(alpha) || length(alpha) != 1L || is.na(alpha) ||
      !is.finite(alpha) || alpha < 0 || alpha > 1)) {
    stop("alpha must be a number between 0 and 1.", call. = FALSE)
  }
  if (!is.logical(zoom) || length(zoom) != 1L || is.na(zoom)) {
    stop("zoom must be TRUE or FALSE.", call. = FALSE)
  }
  if (!is.logical(show_rule_ids) || length(show_rule_ids) != 1L || is.na(show_rule_ids)) {
    stop("show_rule_ids must be TRUE or FALSE.", call. = FALSE)
  }

  metadata <- attr(x, "plot_data")
  if (!is.list(metadata) || is.null(metadata$points) ||
      is.null(metadata$matches) || is.null(metadata$rules) || is.null(metadata$rm_suspicious)) {
    stop("Plotting metadata is unavailable; rerun clean_download().", call. = FALSE)
  }
  points <- metadata$points
  matches <- metadata$matches
  rules <- metadata$rules
  if (!is.numeric(points$decimalLongitude) || !is.numeric(points$decimalLatitude)) {
    stop("Occurrence coordinates must be numeric.", call. = FALSE)
  }
  if (anyNA(matches$rule_id)) {
    stop("Cannot plot matched rules with missing rule IDs.", call. = FALSE)
  }
  if (!is.data.frame(rules) || !all(c("rule_id", "geometry") %in% names(rules)) ||
      anyNA(rules$rule_id) || anyNA(rules$geometry) ||
      any(!nzchar(trimws(rules$geometry))) ||
      any(!matches$rule_id %in% rules$rule_id)) {
    stop("Matching rule geometries are unavailable; rerun clean_download().", call. = FALSE)
  }

  valid <- is.finite(points$decimalLongitude) & is.finite(points$decimalLatitude) &
    abs(points$decimalLongitude) <= 180 & abs(points$decimalLatitude) <= 90
  if (any(!valid)) {
    warning(sum(!valid), " record(s) with invalid coordinates will not be plotted.", call. = FALSE)
  }
  if (!any(valid)) {
    stop("No valid occurrence coordinates are available to plot.", call. = FALSE)
  }

  selected <- metadata$annotations
  if (is.null(selected)) selected <- "SUSPICIOUS"
  default_selection <- identical(selected, "SUSPICIOUS")
  if (!"annotation" %in% names(rules)) {
    if (!default_selection) {
      stop("Rule annotation metadata is unavailable; rerun clean_download().", call. = FALSE)
    }
    rules$annotation <- rep("SUSPICIOUS", nrow(rules))
  }
  if (anyNA(rules$annotation) || any(!nzchar(trimws(rules$annotation)))) {
    stop("Rule annotation metadata is unavailable; rerun clean_download().", call. = FALSE)
  }
  rule_counts <- table(as.character(matches$rule_id))
  types <- sort(unique(rules$annotation))
  none_key <- tail(make.unique(c(types, "No SUSPICIOUS match")), 1)
  multiple_key <- tail(make.unique(c(types, none_key, "Multiple annotations")), 1)
  annotation_colors <- rule_annotation_colors(types)
  colors <- c(if ("INTRODUCED" %in% types) "#1e3a8a" else "#2563eb",
              annotation_colors[types], "#111827")
  names(colors) <- c(none_key, types, multiple_key)
  legend_labels <- stats::setNames(names(colors), names(colors))
  legend_labels[none_key] <- "No Annotation"
  legend_labels[multiple_key] <- "Multiple annotations"

  if (default_selection) {
    points$plot_group <- ifelse(points$is_suspicious, "SUSPICIOUS", none_key)
    # Keep the SUSPICIOUS color available even when no rule matched.
    if (!"SUSPICIOUS" %in% names(colors)) {
      colors <- c(colors, SUSPICIOUS = unname(rule_annotation_colors()["SUSPICIOUS"]))
      legend_labels <- c(legend_labels, SUSPICIOUS = "SUSPICIOUS")
    }
  } else {
    point_types <- matches |>
      dplyr::inner_join(rules |> dplyr::select(rule_id, annotation), by = "rule_id") |>
      dplyr::distinct(point_index, annotation) |>
      dplyr::group_by(point_index) |>
      dplyr::summarise(
        plot_group = if (dplyr::n() > 1L) multiple_key else dplyr::first(annotation),
        .groups = "drop"
      )
    points$plot_group <- none_key
    points$plot_group[point_types$point_index] <- point_types$plot_group
  }
  points <- points[valid, , drop = FALSE]
  points$plot_group <- factor(points$plot_group, levels = names(colors))
  points <- points[order(points$plot_group), , drop = FALSE]
  point_style <- rule_download_point_style(nrow(points))
  if (is.null(alpha)) alpha <- point_style$alpha
  if (is.null(size)) size <- point_style$size

  checked <- nrow(metadata$points)
  matched <- if ("is_annotated" %in% names(metadata$points)) {
    sum(metadata$points$is_annotated)
  } else {
    sum(metadata$points$is_suspicious)
  }
  if (is.null(main)) main <- "Cleaned download"
  if (is.null(sub)) {
    sub <- if (default_selection) {
      sprintf("%.1f%% of checked records flagged SUSPICIOUS", 100 * matched / checked)
    } else {
      sprintf("%.1f%% of checked records match selected annotations", 100 * matched / checked)
    }
  }
  removed <- if (isTRUE(metadata$rm_suspicious)) matched else 0L
  details <- c(
    "Cleaning summary",
    paste("Records checked:", checked),
    paste0(if (default_selection) "SUSPICIOUS: " else "Selected annotations: ",
           matched, " matched; ", removed, " removed"),
    paste("Records retained:", checked - removed),
    paste("Rules matched:", length(rule_counts))
  )
  if (length(rule_counts)) {
    counts <- as.integer(rule_counts)
    rule_index <- match(names(rule_counts), as.character(rules$rule_id))
    rule_types <- rules$annotation[rule_index]
    taxon_keys <- if ("taxon_key" %in% names(rules)) as.character(rules$taxon_key[rule_index]) else rep(NA_character_, length(rule_index))
    taxon_names <- if ("taxon_name" %in% names(rules)) as.character(rules$taxon_name[rule_index]) else rep(NA_character_, length(rule_index))
    taxon_keys[is.na(taxon_keys) | !nzchar(trimws(taxon_keys))] <- "unavailable"
    taxon_names[is.na(taxon_names) | !nzchar(trimws(taxon_names))] <- "Name unavailable"
    rule_details <- paste0(
      "Rule #", names(rule_counts), " (", rule_types, "): ", counts,
      ifelse(counts == 1L, " annotated record", " annotated records")
    )
    taxon_details <- paste0("Taxon: ", taxon_names, " (taxonKey: ", taxon_keys, ")")
    details <- c(details, as.vector(rbind(rule_details, taxon_details)))
  }
  lines <- unlist(lapply(details, strwrap, width = 65), use.names = FALSE)
  lines <- escape_rule_caption(lines)
  lines[1] <- "<b>Cleaning summary</b>"
  caption <- paste(lines, collapse = "<br>")

  show_axes <- zoom || !is.null(xlim) || !is.null(ylim)
  if (is.null(xlim)) {
    xlim <- if (zoom) rule_download_zoom_limits(points$decimalLongitude, c(-180, 180)) else c(-180, 180)
  }
  if (is.null(ylim)) {
    ylim <- if (zoom) rule_download_zoom_limits(points$decimalLatitude, c(-90, 90)) else c(-90, 90)
  }

  result <- rule_plot_basemap()
  if (nrow(rules) > 0L) {
    polygons <- sf::st_sf(
      rule_id = rules$rule_id,
      annotation = rules$annotation,
      geometry = sf::st_as_sfc(rules$geometry, crs = 4326)
    )
    if (default_selection) {
      result <- result + ggplot2::geom_sf(
        data = polygons, fill = unname(colors["SUSPICIOUS"]), alpha = 0.4,
        show.legend = FALSE
      )
    } else {
      result <- result + ggplot2::geom_sf(
        data = polygons, mapping = ggplot2::aes(fill = .data$annotation),
        alpha = 0.4, show.legend = FALSE
      ) + ggplot2::scale_fill_manual(values = annotation_colors)
    }
  }
  result <- result +
    ggplot2::geom_point(
      data = points,
      mapping = ggplot2::aes(x = .data$decimalLongitude, y = .data$decimalLatitude, colour = .data$plot_group),
      alpha = alpha, size = size, ...
    )
  if (show_rule_ids && nrow(rules) > 0L) {
    rule_labels <- rule_plot_labels(sf::st_geometry(polygons), rules$rule_id, xlim, ylim)
    if (nrow(rule_labels) > 0L) result <- result + rule_plot_label_layer(rule_labels)
  }
  result <- result +
    ggplot2::scale_colour_manual(
      values = colors,
      labels = legend_labels,
      name = "Annotation", drop = TRUE
    ) +
    ggplot2::guides(colour = ggplot2::guide_legend(override.aes = list(alpha = 0.7, size = 2))) +
    ggplot2::coord_sf(xlim = xlim, ylim = ylim, expand = FALSE, default_crs = sf::st_crs(4326)) +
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

rule_download_point_style <- function(n) {
  if (n <= 1000L) return(list(alpha = 0.7, size = 1.5))
  if (n <= 10000L) return(list(alpha = 0.4, size = 0.8))
  if (n <= 100000L) return(list(alpha = 0.2, size = 0.5))
  list(alpha = 0.1, size = 0.3)
}

rule_download_zoom_limits <- function(values, bounds) {
  limits <- range(values)
  padding <- if (diff(limits) == 0) 0.5 else diff(limits) * 0.05
  c(max(bounds[1], limits[1] - padding), min(bounds[2], limits[2] + padding))
}
