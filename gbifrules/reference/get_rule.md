# Get rules

Get rules

## Usage

``` r
get_rule(id = NULL, limit = NULL, offset = NULL, ...)
```

## Arguments

- id:

  Rule ID. When supplied, returns that rule instead of listing rules.

- limit:

  Maximum number of rules to return per page. Defaults to 100.

- offset:

  Number of rules to skip. Defaults to 0.

- ...:

  Filters supported by the rule-list API, including \`taxonKey\`,
  \`datasetKey\`, \`rulesetId\`, \`projectId\`, \`basisOfRecord\`,
  \`basisOfRecordNegated\`, \`yearRange\`, \`geometry\`, \`createdBy\`,
  \`supportedBy\`, \`contestedBy\`, and \`comment\`. Filters can be
  combined.

## Value

a tibble of rules

## Examples

``` r
if (FALSE) { # \dontrun{
# Get rules for a COL XR taxon identifier
get_rule(taxonKey = "CQ4M")

# Combine taxon and project filters
get_rule(taxonKey = "CQ4M", projectId = 1)

# Match either basis of record and a rule year range
get_rule(
  basisOfRecord = c("HUMAN_OBSERVATION", "MACHINE_OBSERVATION"),
  yearRange = "2000,2023"
)

# Filter by GBIF dataset key and comment text
get_rule(
  datasetKey = "4fa7b334-ce0d-4e88-aaae-2e0c138d049e",
  comment = "coordinate"
)

# Fetch later pages when more than 100 rules match
get_rule(taxonKey = "CQ4M", limit = 100, offset = 100)

get_rule()
} # }
```
