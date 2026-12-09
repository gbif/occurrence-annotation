#' Clean a GBIF download using annotation rules
#'
#' @param d An imported GBIF download as a data frame. Supply either \code{d}
#'   or \code{key}, but not both.
#' @param rm_suspicious If TRUE, remove records matching any selected annotation.
#'   The name is retained for compatibility; the default selection is SUSPICIOUS.
#' @param handle_conflicts Legacy argument; matching selected rules are combined
#'   per record and all matched annotation terms are retained.
#' @param project_id optional project ID(s) to filter rules by specific project(s). Can be a single ID or vector of IDs.
#' @param use_higher_taxonomy logical; if TRUE (default), rules will match records based on higher taxonomic ranks. The function checks for matches against kingdomKey, phylumKey, classKey, orderKey, familyKey, genusKey, speciesKey, and taxonKey columns in the download data. For example, a rule created for taxonKey 212 (Aves/Birds) will match all bird species records that have classKey = 212.
#' @param min_support integer; minimum number of supports required for a rule to be applied. NULL (default) means no minimum. Only rules with at least this many supports will be used.
#' @param exclude_contested logical; if TRUE, exclude any rules that have been contested (downvoted). Default is FALSE.
#' @param key Optional GBIF download key. The archive is downloaded to
#'   the R session's temporary directory and imported with rgbif.
#' @param annotations Non-empty character vector of annotation terms to match.
#'   Defaults to \code{"SUSPICIOUS"}. Custom project vocabulary terms are supported.
#' @param rule_ids Optional non-empty vector or list of positive rule IDs.
#'   Only these rules are considered, subject to the other filters. NULL (default)
#'   considers all eligible rules.
#' @param taxon_keys Optional non-empty character or numeric vector of taxon
#'   identifiers. Only rules whose own \code{taxonKey} is listed are considered,
#'   subject to the other filters. NULL (default) considers all eligible taxa.
#'   Numeric GBIF keys and alphanumeric identifiers are supported.
#'
#' @return A cleaned download `data.frame()` of class \code{rule_download}.
#'   Plotting metadata retains coordinates, matched rule IDs, taxon keys and
#'   available names, and rule geometries from the cleaning run, including
#'   records removed by \code{rm_suspicious}.
#'   \code{is_annotated} indicates any selected match; \code{is_suspicious}
#'   indicates a SUSPICIOUS match among the selected rules. \code{matched_annotations}
#'   contains the matched selected terms separated by semicolons, or NA.
#' @description
#' Removes records matching any selected annotation rule by default. Other
#' annotation types are not evaluated.
#' If project_id is provided, only rules belonging to those project(s) will be used.
#' A warning identifies requested rule IDs that are not eligible for the download
#' and the annotation, taxon, project or vote filters. An eligible rule may still
#' match no records. Select additional annotation types explicitly when needed.
#' \code{taxon_keys} filters rules, not download records. A selected higher-rank
#' rule can still match descendant records when \code{use_higher_taxonomy} is TRUE.
#' When use_higher_taxonomy is TRUE, rules can match records at any taxonomic level present in the download.
#' The columns \code{taxonKey}, \code{decimalLongitude} and
#' \code{decimalLatitude} are required. Missing higher-taxonomy columns trigger
#' a warning when higher-taxonomy matching is enabled. Missing \code{basisOfRecord},
#' \code{datasetKey} or \code{year} columns also trigger a warning: rules
#' constrained by those fields will be applied without the missing constraints.
#' Use a download containing the missing fields, such as a Darwin Core Archive.
#' Column presence alone does not guarantee values are available for every record.
#' Taxon identifiers must use the same checklist as the rules; identifiers are
#' not translated between checklists. Plotting shows rules that matched at least
#' one record, not every rule considered for the taxon.
#' 
#' 
#' @export
#'
#' @examples \dontrun{
#' library(rgbif)
#' # End to end example with GBIF download and cleaning
#' 
#' # Ambystoma mexicanum
#' occ_download(
#'   pred("scientificName", "Ambystoma mexicanum"),
#'   pred_default(),
#'   format = "SIMPLE_CSV"
#' )
#' 
#' # Download and clean
#' d <- occ_download_get('0004693-260120142942310') %>%
#'  occ_download_import()
#' 
#' clean_download(d)
#'
#' # Remove records matching either selected annotation type
#' clean_download(d, annotations = c("SUSPICIOUS", "INTRODUCED"))
#'
#' # Use only specific rules
#' clean_download(d, rule_ids = c(514073, 514099))
#'
#' # Use only rules for these taxon keys
#' clean_download(d, taxon_keys = c(212, 2435099))
#'
#' # Alternatively, download and import by key
#' clean_download(key = "0026589-261118162104854")
#' 
#' # Clean using only rules from a specific project
#' clean_download(d, project_id = 1)
#' 
#' # Clean using rules from multiple projects
#' clean_download(d, project_id = c(1, 2, 3))
#' 
#' # Disable higher taxonomy matching (only exact taxonKey matches)
#' clean_download(d, use_higher_taxonomy = FALSE)
#' 
#' # Only use rules with at least 3 supports and no contests
#' clean_download(d, min_support = 3, exclude_contested = TRUE)
#' }
#' 
#' 
clean_download <- function(d = NULL,
                           rm_suspicious = TRUE,
                           handle_conflicts = "favor_suspicious",
                           project_id = NULL,
                           use_higher_taxonomy = TRUE,
                           min_support = NULL,
                           exclude_contested = FALSE,
                           key = NULL,
                           annotations = "SUSPICIOUS",
                           rule_ids = NULL,
                           taxon_keys = NULL) {
  if (!is.character(annotations) || length(annotations) == 0L ||
      anyNA(annotations) || any(!nzchar(trimws(annotations)))) {
    stop("annotations must be a non-empty character vector of annotation terms.", call. = FALSE)
  }
  annotations <- unique(trimws(annotations))
  if (!is.null(rule_ids)) {
    if (is.list(rule_ids)) {
      if (any(!vapply(rule_ids, function(id) {
        length(id) == 1L && (is.numeric(id) || is.character(id))
      }, logical(1)))) {
        stop("rule_ids must be a non-empty vector or list of positive integer IDs.", call. = FALSE)
      }
      rule_ids <- unlist(rule_ids, use.names = FALSE)
    }
    if (length(rule_ids) == 0L || !(is.numeric(rule_ids) || is.character(rule_ids)) ||
        anyNA(rule_ids)) {
      stop("rule_ids must be a non-empty vector or list of positive integer IDs.", call. = FALSE)
    }
    if (is.character(rule_ids)) {
      if (any(!grepl("^[0-9]+$", rule_ids))) {
        stop("rule_ids must be a non-empty vector or list of positive integer IDs.", call. = FALSE)
      }
      rule_ids <- as.numeric(rule_ids)
    }
    if (any(!is.finite(rule_ids)) || any(rule_ids <= 0) ||
        any(rule_ids > .Machine$integer.max) || any(rule_ids != floor(rule_ids))) {
      stop("rule_ids must be a non-empty vector or list of positive integer IDs.", call. = FALSE)
    }
    rule_ids <- unique(as.integer(rule_ids))
  }
  if (!is.null(taxon_keys)) {
    if (!(is.character(taxon_keys) || is.numeric(taxon_keys)) ||
        length(taxon_keys) == 0L || anyNA(taxon_keys) ||
        (is.numeric(taxon_keys) &&
         any(!is.finite(taxon_keys) | taxon_keys != floor(taxon_keys))) ||
        (is.character(taxon_keys) && any(!nzchar(trimws(taxon_keys))))) {
      stop("taxon_keys must be a non-empty character or numeric vector of taxon identifiers.", call. = FALSE)
    }
    taxon_keys <- unique(trimws(as.character(taxon_keys)))
  }
  if (is.null(d) && is.null(key)) {
    stop("Supply either d or key.", call. = FALSE)
  }
  if (!is.null(d) && !is.null(key)) {
    stop("Supply either d or key, not both.", call. = FALSE)
  }
  if (!is.null(key)) {
    if (!is.character(key) || length(key) != 1L ||
        is.na(key) || !grepl("^[0-9]+-[0-9]+$", key)) {
      stop("key must be a single valid GBIF download key.", call. = FALSE)
    }
    archive <- rgbif::occ_download_get(key = key, path = tempdir())
    d <- rgbif::occ_download_import(archive)
  }

  if (!is.data.frame(d)) {
    stop("d must be an imported download as a data frame.", call. = FALSE)
  }
  required_columns <- c("taxonKey", "decimalLongitude", "decimalLatitude")
  missing_required <- setdiff(required_columns, names(d))
  if (length(missing_required) > 0L) {
    stop("Download is missing required columns: ",
         paste(missing_required, collapse = ", "), ".", call. = FALSE)
  }
  taxonomy_columns <- c("kingdomKey", "phylumKey", "classKey", "orderKey",
                        "familyKey", "genusKey", "speciesKey")
  condition_columns <- c("basisOfRecord", "datasetKey", "year")
  missing_taxonomy <- if (use_higher_taxonomy) setdiff(taxonomy_columns, names(d)) else character()
  missing_conditions <- setdiff(condition_columns, names(d))
  warnings <- character()
  if (length(missing_taxonomy) > 0L) {
    warnings <- c(warnings, paste0(
      "Missing higher-taxonomy columns: ", paste(missing_taxonomy, collapse = ", "),
      ". Rules for those ranks cannot be matched"
    ))
  }
  if (length(missing_conditions) > 0L) {
    warnings <- c(warnings, paste0(
      "Missing rule-condition columns: ", paste(missing_conditions, collapse = ", "),
      ". Rules using those fields will be applied without the missing constraints and may match incorrectly"
    ))
  }
  if (length(warnings) > 0L) {
    warning(paste0(paste(warnings, collapse = ". "),
                   ". Use a download with the missing columns, such as a Darwin Core Archive."),
            call. = FALSE)
  }
  
  # Prepare the original data with coordinates and unique identifier
  d_org <- d |>
    dplyr::filter(!is.na(decimalLongitude), !is.na(decimalLatitude)) |>
    dplyr::mutate(
      lon = decimalLongitude,
      lat = decimalLatitude,
      # Create unique record_id including basisOfRecord if present to handle duplicates
      record_id = if ("basisOfRecord" %in% colnames(d)) {
        paste(taxonKey, decimalLatitude, decimalLongitude, 
              ifelse(is.na(basisOfRecord), "NA", basisOfRecord), 
              dplyr::row_number(), sep = "_")
      } else {
        paste(taxonKey, decimalLatitude, decimalLongitude, dplyr::row_number(), sep = "_")
      }
    ) 
  
  # Prepare simplified dataset for rule checking
  # Include basisOfRecord, datasetKey, and year if they exist in the data
  # Also include higher taxonomy columns if use_higher_taxonomy is enabled
  columns_to_select <- c(
    "decimalLongitude",
    "decimalLatitude",
    "taxonKey",
    "record_id",
    "lon",
    "lat"
  )
  
  # Add optional columns
  columns_to_select <- c(columns_to_select, condition_columns)
  
  # Add higher taxonomy columns if enabled
  if (use_higher_taxonomy) {
    columns_to_select <- c(columns_to_select, taxonomy_columns)
  }
  
  d_clean <- d_org |>
    dplyr::select(dplyr::any_of(columns_to_select)) |>
    unique()
  
  # Get selected annotations for all taxon keys in the dataset
  suspicious_annotations <- get_suspicious_annotations(d_clean, project_id = project_id, use_higher_taxonomy = use_higher_taxonomy, min_support = min_support, exclude_contested = exclude_contested, annotations = annotations, rule_ids = rule_ids, taxon_keys = taxon_keys)
  rule_matches <- attr(suspicious_annotations, "rule_matches")
  plot_rules <- attr(suspicious_annotations, "rule_geometries")
  plot_rules$taxon_name <- rule_download_taxon_names(d, plot_rules$taxon_key)

  plot_points <- d_org |>
    dplyr::select(record_id, decimalLongitude, decimalLatitude) |>
    dplyr::left_join(suspicious_annotations, by = "record_id") |>
    dplyr::mutate(is_suspicious = ifelse(is.na(is_suspicious), FALSE, is_suspicious))
  plot_matches <- rule_matches |>
    dplyr::inner_join(
      tibble::tibble(record_id = plot_points$record_id, point_index = seq_len(nrow(plot_points))),
      by = "record_id"
    ) |>
    dplyr::select(point_index, rule_id)
  plot_points <- plot_points |>
    dplyr::select(decimalLongitude, decimalLatitude, is_suspicious, is_annotated)
  
  # Merge annotations back with original data
  out <- d_org |>
    dplyr::left_join(suspicious_annotations, by = "record_id") |>
    dplyr::mutate(
      is_suspicious = ifelse(is.na(is_suspicious), FALSE, is_suspicious)
    )
  
  # Filter out records matching selected rules if requested
  if (rm_suspicious) {
    out <- out |>
      dplyr::filter(!is_annotated)
  }
  
  # Clean up temporary columns
  out <- out |>
    dplyr::select(-record_id, -lon, -lat)
  
  # Compute statistics
  n_records_org <- nrow(d_org)
  n_records_removed <- nrow(d_org) - nrow(out)
  n_records_removed_pct <- round((n_records_removed / n_records_org) * 100, 4)
  
  # Create annotated download object with attributes
  rule_download <- structure(out, class = c("rule_download", class(out)))
  attr(rule_download, "n_records_removed") <- n_records_removed
  attr(rule_download, "n_records_removed_pct") <- n_records_removed_pct
  attr(rule_download, "n_records_org") <- n_records_org
  attr(rule_download, "plot_data") <- list(
    points = plot_points,
    matches = plot_matches,
    rules = plot_rules,
    rm_suspicious = rm_suspicious,
    annotations = annotations
  )
  
  rule_download
}

rule_download_taxon_names <- function(download, taxon_keys) {
  if (length(taxon_keys) == 0L) return(character())

  rank_columns <- c(
    kingdomKey = "kingdom", phylumKey = "phylum", classKey = "class",
    orderKey = "order", familyKey = "family", genusKey = "genus",
    speciesKey = "species"
  )
  collect_names <- function(key_column, name_column) {
    if (!all(c(key_column, name_column) %in% names(download))) return(NULL)
    keys <- as.character(download[[key_column]])
    keep <- !is.na(keys) & keys %in% taxon_keys
    names <- trimws(as.character(download[[name_column]][keep]))
    keys <- keys[keep]
    keep <- !is.na(names) & nzchar(names)
    unique(data.frame(taxon_key = keys[keep], taxon_name = names[keep]))
  }
  rank_names <- dplyr::bind_rows(lapply(names(rank_columns), function(key_column) {
    collect_names(key_column, rank_columns[[key_column]])
  }))
  exact_names <- collect_names("taxonKey", "scientificName")

  resolve_names <- function(names) {
    if (is.null(names) || nrow(names) == 0L) {
      return(data.frame(taxon_key = character(), taxon_name = character()))
    }
    names |>
      dplyr::distinct(.data$taxon_key, .data$taxon_name) |>
      dplyr::group_by(.data$taxon_key) |>
      dplyr::summarise(
        taxon_name = if (dplyr::n() == 1L) dplyr::first(.data$taxon_name) else NA_character_,
        .groups = "drop"
      )
  }
  rank_names <- resolve_names(rank_names)
  exact_names <- resolve_names(exact_names)
  rank_index <- match(taxon_keys, rank_names$taxon_key)
  exact_index <- match(taxon_keys, exact_names$taxon_key)
  exact <- exact_names$taxon_name[exact_index]
  rank <- rank_names$taxon_name[rank_index]
  ifelse(!is.na(exact), exact, rank)
}

get_suspicious_annotations <- function(d, project_id = NULL, use_higher_taxonomy = TRUE, min_support = NULL, exclude_contested = FALSE, annotations = "SUSPICIOUS", rule_ids = NULL, taxon_keys = NULL) {
  # Get unique taxon keys from the dataset
  unique_taxon_keys <- unique(d$taxonKey[!is.na(d$taxonKey)])
  
  # If use_higher_taxonomy is TRUE, expand to include all taxonomy keys
  if (use_higher_taxonomy) {
    # Extract all taxonomy keys from available columns
    taxonomy_columns <- c("kingdomKey", "phylumKey", "classKey", "orderKey", 
                          "familyKey", "genusKey", "speciesKey", "taxonKey")
    available_columns <- intersect(taxonomy_columns, colnames(d))
    
    # Collect all unique taxonomy keys from available columns
    all_taxonomy_keys <- unique(unlist(lapply(available_columns, function(col) {
      unique(d[[col]])
    })))
    
    # Remove NA values and use expanded set
    unique_taxon_keys <- unique(all_taxonomy_keys[!is.na(all_taxonomy_keys)])
  }

  if (!is.null(taxon_keys)) {
    unique_taxon_keys <- unique_taxon_keys[as.character(unique_taxon_keys) %in% taxon_keys]
  }
  
  # Fetch every page for each taxon and requested project.
  if (length(unique_taxon_keys) == 0L || (!is.null(project_id) && length(project_id) == 0L)) {
    all_rules <- tibble::tibble(taxonKey = character(), annotation = character(), deleted = character())
  } else {
    projects <- if (is.null(project_id)) list(NULL) else as.list(unique(project_id))
    all_rules <- purrr::map_dfr(unique_taxon_keys, function(taxon_key) {
      purrr::map_dfr(projects, function(pid) {
        pages <- list()
        offset <- 0L
        repeat {
          query <- list(taxonKey = taxon_key, limit = 100L, offset = offset)
          if (!is.null(pid)) query$projectId <- pid
          page <- do.call(get_rule, query)
          pages[[length(pages) + 1L]] <- page
          if (nrow(page) < 100L) break
          offset <- offset + 100L
        }
        dplyr::bind_rows(pages)
      })
    }) |>
      dplyr::filter(
        taxonKey %in% unique_taxon_keys,
        annotation %in% annotations,
        is.na(deleted)
      ) |>
      dplyr::distinct()
  }

  if (!is.null(rule_ids) && nrow(all_rules) > 0L) {
    all_rules <- all_rules |> dplyr::filter(.data$id %in% rule_ids)
  }
  
  # Filter rules by support/contest requirements
  n_rules_before_filter <- nrow(all_rules)
  
  if (nrow(all_rules) > 0) {
    # Calculate vote counts for each rule
    # supportedBy and contestedBy can be: NA, NULL, empty list, list with elements, or character vector
    all_rules <- all_rules |>
      dplyr::mutate(
        support_count = sapply(supportedBy, function(x) {
          if (is.null(x)) return(0L)
          if (length(x) == 1 && is.na(x)) return(0L)  # Handles NA (logical or character)
          if (is.list(x) && length(x) == 0) return(0L)
          if (is.character(x)) return(as.integer(length(x)))  # Character vector with usernames
          if (is.list(x)) return(as.integer(length(x)))  # List with usernames
          return(0L)
        }),
        contest_count = sapply(contestedBy, function(x) {
          if (is.null(x)) return(0L)
          if (length(x) == 1 && is.na(x)) return(0L)  # Handles NA (logical or character)
          if (is.list(x) && length(x) == 0) return(0L)
          if (is.character(x)) return(as.integer(length(x)))  # Character vector with usernames
          if (is.list(x)) return(as.integer(length(x)))  # List with usernames
          return(0L)
        })
      )
    
    # Apply minimum support filter
    if (!is.null(min_support)) {
      all_rules <- all_rules |>
        dplyr::filter(support_count >= min_support)
    }
    
    # Apply exclude contested filter
    if (exclude_contested) {
      all_rules <- all_rules |>
        dplyr::filter(contest_count == 0)
    }
  }
  
  # Warn if all rules were filtered out by vote requirements
  if (n_rules_before_filter > 0 && nrow(all_rules) == 0) {
    warning(sprintf("All %d rules were filtered out by vote requirements (min_support=%s, exclude_contested=%s)",
                    n_rules_before_filter,
                    ifelse(is.null(min_support), "NULL", as.character(min_support)),
                    exclude_contested))
  }
  if (!is.null(rule_ids)) {
    eligible_ids <- if (nrow(all_rules) > 0L) all_rules$id else integer()
    unavailable_ids <- setdiff(rule_ids, eligible_ids)
    if (length(unavailable_ids) > 0L) {
      warning(
        "Requested rule IDs not eligible for this download or filters: ",
        paste(unavailable_ids, collapse = ", "), ".", call. = FALSE
      )
    }
  }
  
  if (nrow(all_rules) == 0) {
    # No suspicious rules found, return data with no suspicious annotations
    result <- d |>
      dplyr::select(record_id) |>
      dplyr::mutate(
        is_suspicious = FALSE,
        is_annotated = FALSE,
        matched_annotations = NA_character_,
        has_conflict = FALSE
      )
    attr(result, "rule_matches") <- tibble::tibble(record_id = character(), rule_id = integer())
    attr(result, "rule_geometries") <- tibble::tibble(rule_id = integer(), geometry = character(), annotation = character(), taxon_key = character())
    return(result)
  }
  
  # Convert occurrence data to spatial points and transform to projected CRS
  d_sf <- d |>
    sf::st_as_sf(coords = c("decimalLongitude", "decimalLatitude"), crs = 4326) |>
    sf::st_transform(crs = 3857)  # Web Mercator - good for global data
  
  # Process each rule
  annotation_results <- all_rules |>
    dplyr::group_split(id) |>
    purrr::map_dfr(~ {
      rule <- .x
      
      # Detect if this is an inverted polygon (global extent with holes) BEFORE st_make_valid
      is_inverted <- FALSE
      suppressWarnings(tryCatch({
        # Parse geometry directly from WKT to check original structure
        geom_sf <- sf::st_as_sfc(rule$geometry, crs = 4326)
        if (length(geom_sf) > 0) {
          coords <- sf::st_coordinates(geom_sf[[1]])
          # Check if polygon has multiple rings (L1 column indicates ring number for polygon parts)
          if ("L1" %in% colnames(coords) && max(coords[,"L1"]) > 1) {
            # Get outer ring coordinates (L1 == 1)
            outer_ring <- coords[coords[,"L1"] == 1, c("X", "Y")]
            x_range <- max(outer_ring[,"X"]) - min(outer_ring[,"X"])
            y_range <- max(outer_ring[,"Y"]) - min(outer_ring[,"Y"])
            # Consider inverted if outer ring spans most of the globe (>300° lon, >150° lat)
            is_inverted <- x_range > 300 && y_range > 150
            # message("Rule ", rule$id, " - Inverted polygon detected (X: ", round(x_range, 1), "°, Y: ", round(y_range, 1), "°)")
          }
        }
      }, error = function(e) {
        # If geometry parsing fails, assume it's a normal polygon
        is_inverted <- FALSE
      }))

      # Convert WKT geometry to sf polygon
      # Disable s2 for better handling of global polygons with holes
      old_s2 <- sf::sf_use_s2()
      suppressMessages(sf::sf_use_s2(FALSE))
      
      # Try to parse the geometry, skip rule if it fails
      polygon <- tryCatch({
        suppressWarnings({
          rule |>
            dplyr::mutate(geometry = sf::st_as_sfc(geometry, crs = 4326)) |>
            sf::st_sf() |>
            sf::st_geometry() |>
            sf::st_make_valid() |>
            sf::st_transform(crs = 3857)  # Transform to same CRS as points
        })
      }, error = function(e) {
        # Silently skip rules with invalid geometries
        suppressMessages(sf::sf_use_s2(old_s2))  # Restore s2 setting
        return(NULL)
      })
      
      # If polygon parsing failed, skip this rule
      if (is.null(polygon)) {
        return(data.frame())
      }
      
      # Filter points to those matching this rule's taxonKey
      # When use_higher_taxonomy is TRUE, match against any taxonomy level
      if (use_higher_taxonomy) {
        # Build filter condition: rule's taxonKey matches any taxonomy column
        taxonomy_columns <- c("kingdomKey", "phylumKey", "classKey", "orderKey", 
                              "familyKey", "genusKey", "speciesKey", "taxonKey")
        available_columns <- intersect(taxonomy_columns, colnames(d))
        
        # Check if rule's taxonKey matches any of the available taxonomy columns
        matches <- rep(FALSE, nrow(d))
        for (col in available_columns) {
          matches <- matches | (!is.na(d[[col]]) & d[[col]] == rule$taxonKey)
        }
        d_sf_for_rule <- d_sf[matches, ]
      } else {
        # Exact match on taxonKey only
        d_sf_for_rule <- d_sf[d_sf$taxonKey == rule$taxonKey, ]
      }
      
      # Determine which points (for this taxon) are within the polygon
      within <- as.vector(sf::st_within(d_sf_for_rule, polygon, sparse = FALSE))
      
      # Restore s2 setting
      suppressMessages(sf::sf_use_s2(old_s2))
      

      
      # For inverted polygons, the logic is different:
      # - st_within() returns TRUE for points in the solid part (should be suspicious)
      # - st_within() returns FALSE for points in holes (should NOT be suspicious)
      # For normal polygons:
      # - st_within() returns TRUE for points inside (should be suspicious)
      # - st_within() returns FALSE for points outside (should NOT be suspicious)
      # So the logic is the same for both cases: within = suspicious
      
      # Debug info can be enabled if needed:
      # message("Rule ", rule$id, " (inverted: ", is_inverted, ") processed ", 
      #        sum(d_sf$taxonKey == rule$taxonKey), " points")
      
      # Apply basisOfRecord filtering if specified in the rule
      # Filter records matching this rule's taxonKey (considering higher taxonomy if enabled)
      if (use_higher_taxonomy) {
        taxonomy_columns <- c("kingdomKey", "phylumKey", "classKey", "orderKey", 
                              "familyKey", "genusKey", "speciesKey", "taxonKey")
        available_columns <- intersect(taxonomy_columns, colnames(d))
        
        matches <- rep(FALSE, nrow(d))
        for (col in available_columns) {
          matches <- matches | (!is.na(d[[col]]) & d[[col]] == rule$taxonKey)
        }
        records_for_rule <- d[matches, ] |>
          dplyr::mutate(
            is_suspicious_spatial = within,
            rule_id = rule$id,
            taxon_key_rule = rule$taxonKey
          )
      } else {
        records_for_rule <- d |>
          dplyr::filter(taxonKey == rule$taxonKey) |>
          dplyr::mutate(
            is_suspicious_spatial = within,
            rule_id = rule$id,
            taxon_key_rule = rule$taxonKey
          )
      }
      
      # Apply basisOfRecord filter if specified in the rule AND the data has basisOfRecord column
      # Check if rule has actual basisOfRecord values (not NULL, not empty, not just NAs)
      # Handle both character vectors and list-columns from bind_rows()
      rule_basis_values <- character(0)
      if (!is.null(rule$basisOfRecord) && !all(is.na(rule$basisOfRecord))) {
        # Could be a character vector, a list, or a single value
        basis_raw <- rule$basisOfRecord
        if (is.list(basis_raw)) {
          rule_basis_values <- unlist(basis_raw)
        } else {
          rule_basis_values <- basis_raw
        }
        # Remove NA values and empty strings
        rule_basis_values <- rule_basis_values[!is.na(rule_basis_values) & nchar(rule_basis_values) > 0]
      }
      
      has_basis_filter <- length(rule_basis_values) > 0 && "basisOfRecord" %in% colnames(records_for_rule)
      
      if (has_basis_filter) {
        # Apply basisOfRecord filtering
        if (isTRUE(rule$basisOfRecordNegated)) {
          # Negated: rule applies to records NOT in the basisOfRecord list
          records_for_rule <- records_for_rule |>
            dplyr::mutate(
              is_suspicious_basis = is.na(basisOfRecord) | !(basisOfRecord %in% rule_basis_values)
            )
        } else {
          # Normal: rule applies to records IN the basisOfRecord list
          records_for_rule <- records_for_rule |>
            dplyr::mutate(
              is_suspicious_basis = !is.na(basisOfRecord) & (basisOfRecord %in% rule_basis_values)
            )
        }
        
        # Combined filter: both spatial AND basisOfRecord conditions must be met
        records_for_rule <- records_for_rule |>
          dplyr::mutate(is_suspicious = is_suspicious_spatial & is_suspicious_basis)
      } else {
        # No basisOfRecord filter, only spatial
        records_for_rule <- records_for_rule |>
          dplyr::mutate(is_suspicious = is_suspicious_spatial)
      }
      
      # Apply datasetKey filter if specified in the rule AND the data has datasetKey column
      # Guard against NA values which would cause nchar() to return NA
      has_dataset_filter <- !is.null(rule$datasetKey) && 
                            !is.na(rule$datasetKey) && 
                            nchar(rule$datasetKey) > 0 && 
                            "datasetKey" %in% colnames(records_for_rule)
      
      if (has_dataset_filter) {
        # datasetKey is a single value (UUID string), not an array like basisOfRecord
        rule_dataset_key <- rule$datasetKey
        
        # Filter: rule applies only to records from the specified dataset
        records_for_rule <- records_for_rule |>
          dplyr::mutate(
            is_suspicious_dataset = !is.na(datasetKey) & (datasetKey == rule_dataset_key),
            # Combine with existing is_suspicious (from spatial + basisOfRecord)
            is_suspicious = is_suspicious & is_suspicious_dataset
          )
      }
      
      # Apply yearRange filter if specified in the rule AND the data has year column
      has_year_filter <- !is.null(rule$yearRange) && 
                         !is.na(rule$yearRange) && 
                         nchar(rule$yearRange) > 0 && 
                         "year" %in% colnames(records_for_rule)
      
      if (has_year_filter) {
        year_range_str <- rule$yearRange
        
        # Parse yearRange format: start,end or *,end or start,*
        # Backend API format: "1900,2000", "*,1950", "1950,*"
        min_year <- -Inf
        max_year <- Inf
        
        if (grepl(",", year_range_str)) {
          # Format: start,end or *,end or start,*
          parts <- strsplit(year_range_str, ",")[[1]]
          if (parts[1] != "*" && nchar(trimws(parts[1])) > 0) {
            min_year <- as.integer(trimws(parts[1]))
          }
          if (parts[2] != "*" && nchar(trimws(parts[2])) > 0) {
            max_year <- as.integer(trimws(parts[2]))
          }
        } else {
          # Format: single year (exact match)
          single_year <- as.integer(year_range_str)
          min_year <- single_year
          max_year <- single_year
        }
        
        # Filter: rule applies only to records within the year range
        records_for_rule <- records_for_rule |>
          dplyr::mutate(
            is_suspicious_year = !is.na(year) & (year >= min_year) & (year <= max_year),
            # Combine with existing is_suspicious (from spatial + basisOfRecord + datasetKey)
            is_suspicious = is_suspicious & is_suspicious_year
          )
      }
      
      # Return results for this rule
      records_for_rule |>
        dplyr::filter(is_suspicious) |>
        dplyr::transmute(record_id, rule_id, annotation = rule$annotation)
    })
  
  # Combine results and handle conflicts
  if (nrow(annotation_results) == 0) {
    # No suspicious annotations found
    summary_results <- d |>
      dplyr::select(record_id) |>
      dplyr::mutate(
        is_suspicious = FALSE,
        is_annotated = FALSE,
        matched_annotations = NA_character_,
        has_conflict = FALSE
      )
  } else {
    # Summarize annotations per record
    summary_results <- annotation_results |>
      dplyr::group_by(record_id) |>
      dplyr::summarise(
        is_suspicious = any(annotation == "SUSPICIOUS"),
        is_annotated = TRUE,
        matched_annotations = paste(unique(annotation), collapse = ";"),
        has_conflict = dplyr::n() > 1,
        .groups = "drop"
      ) |>
      dplyr::right_join(
        d |> dplyr::select(record_id),
        by = "record_id"
      ) |>
      dplyr::mutate(
        is_suspicious = ifelse(is.na(is_suspicious), FALSE, is_suspicious),
        is_annotated = ifelse(is.na(is_annotated), FALSE, is_annotated),
        has_conflict = ifelse(is.na(has_conflict), FALSE, has_conflict)
      )
  }
  
  matches <- if (nrow(annotation_results) == 0) {
    tibble::tibble(record_id = character(), rule_id = integer())
  } else {
    annotation_results |>
      dplyr::select(record_id, rule_id) |>
      dplyr::distinct()
  }
  attr(summary_results, "rule_matches") <- matches
  attr(summary_results, "rule_geometries") <- all_rules |>
    dplyr::filter(.data$id %in% matches$rule_id) |>
    dplyr::transmute(rule_id = .data$id, geometry = .data$geometry, annotation = .data$annotation,
                     taxon_key = as.character(.data$taxonKey)) |>
    dplyr::distinct()
  return(summary_results)
}

#' @method print rule_download
#' @export
print.rule_download <- function(x, ...) {
  # Extract attributes

  n_org <- attr(x, "n_records_org")
  n_removed <- attr(x, "n_records_removed")
  n_pct <- attr(x, "n_records_removed_pct")
  n_remaining <- nrow(x)
  

  # Header
  cli::cli_h1("Cleaning Summary")
  
  # Format numbers with commas for display
  n_org_fmt <- format(n_org, big.mark = ",")
  n_removed_fmt <- format(n_removed, big.mark = ",")
  n_remaining_fmt <- format(n_remaining, big.mark = ",")
  
  # Use cli for formatted output
  removed_label <- if (identical(attr(x, "plot_data")$annotations, "SUSPICIOUS") ||
                       is.null(attr(x, "plot_data")$annotations)) {
    "Suspicious records removed"
  } else {
    "Annotated records removed"
  }
  cli::cli_bullets(c(
    "*" = "Records in original download: {.strong {n_org_fmt}}",
    "x" = "{removed_label}:   {.strong {n_removed_fmt}} ({n_pct}%)",
    "v" = "Records remaining:            {.strong {n_remaining_fmt}}"
  ))
  
  # Progress bar style visual
  if (n_org > 0) {
    bar_width <- 30
    kept_pct <- (n_remaining / n_org)
    kept_bars <- round(kept_pct * bar_width)
    removed_bars <- bar_width - kept_bars
    
    bar <- paste0(
      cli::col_green(strrep("\u2588", kept_bars)),
      cli::col_red(strrep("\u2588", removed_bars))
    )
    cat("\n")
    cli::cli_text("{.emph Kept}: {bar}")
  }
  
  invisible(x)
}



