#' Get rules
#'
#' @param id Rule ID. When supplied, returns that rule instead of listing rules.
#' @param limit Maximum number of rules to return per page. Defaults to 100.
#' @param offset Number of rules to skip. Defaults to 0.
#' @param ... Filters supported by the rule-list API, including `taxonKey`, `datasetKey`, `rulesetId`, `projectId`, `basisOfRecord`, `basisOfRecordNegated`, `yearRange`, `geometry`, `createdBy`, `supportedBy`, `contestedBy`, and `comment`. Filters can be combined.
#'
#' @return A tibble of rules with class \code{gbifrules_rules}. The
#'   \code{taxonKey} column is character, including for numeric identifiers.
#' @export
#'
#' @examples
#' \dontrun{
#' # Get rules for a COL XR taxon identifier
#' get_rule(taxonKey = "CQ4M")
#'
#' # Combine taxon and project filters
#' get_rule(taxonKey = "CQ4M", projectId = 10)
#'
#' # Match either basis of record and a rule year range
#' get_rule(
#'   basisOfRecord = c("HUMAN_OBSERVATION", "MACHINE_OBSERVATION"),
#'   yearRange = "2000,2023"
#' )
#'
#' # Filter by GBIF dataset key and comment text
#' get_rule(
#'   datasetKey = "4fa7b334-ce0d-4e88-aaae-2e0c138d049e",
#'   comment = "coordinate"
#' )
#'
#' # Fetch later pages when more than 100 rules match
#' # Probably will be zero since there are unlikely to be so many rules
#' get_rule(taxonKey = "CQ4M", limit = 100, offset = 100)
#'
#' get_rule()
#' }
get_rule <- function(id=NULL,limit=NULL,offset=NULL,...) {
  
  if(is.null(id)) {
    url <- gbifrules_url("rule")
    # Combine all query parameters
    dots <- list(...)
    query <- c(dots, list(limit=limit, offset=offset))
    
    # Handle NULL values for filtering
    # Check if any parameter is explicitly set to NULL (vs not provided)
    for(param_name in names(dots)) {
      if(is.null(dots[[param_name]])) {
        # User explicitly passed NULL, convert to string "null" for API
        query[[param_name]] <- "null"
      }
    }
    
    # Remove unset parameters (limit/offset that are NULL and weren't in dots)
    if(is.null(limit)) query$limit <- NULL
    if(is.null(offset)) query$offset <- NULL
    
    r <- gbifrules_get(url,query)
  } else {
    url <- paste0(gbifrules_url("rule/"),id)
    r <- gbifrules_get_id(url) 
  }
  # Define expected columns with their default types
  expected_columns <- list(
    id = integer(),
    taxonKey = character(),
    datasetKey = character(),
    geometry = character(),
    annotation = character(),
    basisOfRecord = character(),
    basisOfRecordNegated = logical(),
    yearRange = character(),  
    rulesetId = integer(),
    projectId = integer(),
    supportedBy = list(),  # Keep as list for vote counting
    contestedBy = list(),  # Keep as list for vote counting
    created = character(),
    createdBy = character(),
    deleted = character(),
    deletedBy = character(),
    checklistKey = character(),
    checklistDoi = character()
  )
  
  if(length(r) == 0) {
    # Return empty tibble with all expected columns
    result <- tibble::tibble(!!!expected_columns)
    class(result) <- c("gbifrules_rules", class(result))
    return(result[0, ])
  }
  
  # Convert to data frame using jsonlite to properly flatten
  result <- jsonlite::fromJSON(jsonlite::toJSON(r), flatten = TRUE)
  
  # Convert to tibble
  result <- tibble::as_tibble(result)
  
  # Handle list columns - keep supportedBy/contestedBy as lists for vote counting,
  # flatten other scalar values and convert other arrays to character strings
  result <- result |> dplyr::mutate(dplyr::across(
    !dplyr::any_of(c("supportedBy", "contestedBy")),
    ~ {
      if(is.list(.x)) {
        # Check if this is likely an array column (has multiple values in some entries)
        is_array_col <- any(purrr::map_int(.x, length) > 1, na.rm = TRUE)
        
        if(is_array_col) {
          # Array column - convert to comma-separated strings
          purrr::map_chr(.x, ~ if(is.null(.x) || length(.x) == 0) NA_character_ else paste(.x, collapse = ", "))
        } else {
          # Scalar column - extract single values
          purrr::map(.x, ~ if(is.null(.x) || length(.x) == 0) NA else .x[[1L]]) |> unlist()
        }
      } else {
        .x
      }
    }
  ))
  
  # Ensure all expected columns are present
  for(col_name in names(expected_columns)) {
    if(!col_name %in% names(result)) {
      # Add missing column with appropriate default value
      default_val <- expected_columns[[col_name]]
      if(nrow(result) > 0) {
        if(is.integer(default_val)) {
          result[[col_name]] <- rep(NA_integer_, nrow(result))
        } else if(is.logical(default_val)) {
          result[[col_name]] <- rep(NA, nrow(result))
        } else if(is.list(default_val)) {
          # For list columns like supportedBy/contestedBy
          result[[col_name]] <- rep(list(NULL), nrow(result))
        } else {
          result[[col_name]] <- rep(NA_character_, nrow(result))
        }
      } else {
        result[[col_name]] <- default_val
      }
    }
  }
  
  # Reorder columns to match expected schema
  result <- result[, names(expected_columns), drop = FALSE]
  result$taxonKey <- as.character(result$taxonKey)
  class(result) <- c("gbifrules_rules", class(result))
  
  result
  
}
