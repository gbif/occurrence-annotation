# gbifrules

`gbifrules` is an R package for filtering GBIF occurrence data using spatial annotation rules created by the GBIF community. The package wraps the GBIF occurrence annotation API in order to create and apply user-curated rules that identify suspicious or problematic occurrence records.

**Web Interface:** You can also create and manage annotation rules using the [GBIF Annotation Web UI](https://labs.gbif.org/annotations/).


## Installation

```r
pak::pak("gbif/occurrence-annotation/r-package/gbifrules")
```

## Quick Start

### Cleaning GBIF Downloads

```r
library(gbifrules)
library(rgbif)
# Ambystoma mexicanum
# make a fresh download using rgbif
# occ_download(pred("scientificName", "Ambystoma mexicanum"))

# Download occurrence data from GBIF
d <- occ_download_get('0004693-260120142942310') %>%
  occ_download_import()

# Clean using SUSPICIOUS annotation rules (the default)
clean_download(d)

# Remove records matching any selected annotation type
clean_download(d, annotations = c("SUSPICIOUS", "INTRODUCED"))

# Restrict cleaning to specific rules (subject to the other filters)
clean_download(d, rule_ids = c(514073, 514099))

# Restrict cleaning to rules for specific taxon keys
clean_download(d, taxon_keys = c(212, 2435099))

# Keep matching records and add flags and matched annotation terms
clean_download(d, annotations = c("SUSPICIOUS", "INTRODUCED"), rm_suspicious = FALSE)

# Or download, import and clean directly from a GBIF download key
clean_download(key = "0026589-261118162104854")

# Filter your data using only rules from a specific project:
clean_download(d, project_id = 1)

# Filter using rules from multiple projects:
clean_download(d, project_id = c(1, 2, 3))
```

### How clean_download() Works

1. **Fetches rules** from the GBIF API for taxon keys in your data
2. **Applies spatial filters** using polygon geometries from annotation rules
3. **Evaluates additional criteria** like basisOfRecord and datasetKey if specified
4. **Returns cleaned data** with records matching selected types removed or flagged

`annotations` defaults to `"SUSPICIOUS"`. When `rm_suspicious = FALSE`, selected
matches are retained. `is_annotated` flags any selected match, `is_suspicious`
flags a selected SUSPICIOUS match, and `matched_annotations` lists matching
selected terms. Records without coordinates are excluded.

`rule_ids` restricts the rules considered and intersects with the annotation,
taxon, project and vote filters. Select additional annotation types explicitly when
needed. A warning lists requested IDs that are not eligible for the download
and filters; an eligible rule may still match no records.

`taxon_keys` restricts the taxon keys of rules considered, not the download
records themselves. It intersects with the other filters and supports numeric
GBIF keys or alphanumeric identifiers from the same checklist as the rules.
With higher-taxonomy matching enabled, a selected higher-rank rule can still
match descendant records.

`taxonKey`, `decimalLongitude`, and `decimalLatitude` are required.
`clean_download()` warns if higher-taxonomy columns are missing when
`use_higher_taxonomy = TRUE`, or if `basisOfRecord`, `datasetKey`, or `year`
are missing. Rules for missing taxonomic ranks cannot match; rules constrained
by missing condition columns are applied without those constraints and may
match incorrectly. Use a download containing the missing columns, such as a
Darwin Core Archive. Column presence does not guarantee complete values.

When using `key`, the downloaded archive is stored in the R session's
temporary directory.

## Creating Annotation Rules

You can create and manage annotation rules programmatically using the `gbifrules` package. Although most of the time it is easier to use the [GBIF Annotation UI](https://labs.gbif.org/annotations/) for rule creation and management. 

### Setting up Authentication

Most write operations require GBIF credentials. Set these as environment variables:

```r
usethis::edit_r_environ()
# Then add these lines:
# GBIF_USER=your_gbif_username
# GBIF_PWD=your_gbif_password
# Save the file and restart R
```

### Creating a Simple Rule

```r
# Create a rule flagging occurrences as suspicious in a specific area
make_rule(
  taxonKey = "CQ4M",  # COL XR alphanumeric taxon identifier
  geometry = "POLYGON((5 50, 10 50, 10 55, 5 55, 5 50))",
  annotation = "SUSPICIOUS"
)
```

### Creating a Rule with Additional Filters

```r
# Flag only machine observations as suspicious
make_rule(
  taxonKey = "CQ4M",
  geometry = "POLYGON((5 50, 10 50, 10 55, 5 55, 5 50))",
  annotation = "SUSPICIOUS",
  basisOfRecord = c("MACHINE_OBSERVATION"),
  yearRange = "2000,2023"
)
```

### Organizing Rules with Projects

```r
# 1. Create a project to organize related rules
project <- make_project(
  name = "European Oak Distribution",
  description = "Cleaning oak occurrence data in Europe"
)

project_id <- project$id

# 2. Add rules to the project
make_rule(
  taxonKey = "CQ4M",
  geometry = "POLYGON((5 50, 10 50, 10 55, 5 55, 5 50))",
  annotation = "SUSPICIOUS",
  projectId = project_id
)
```

### Viewing and Managing Rules

```r
# Get all rules
get_rule(limit=10)

# Get rules for a specific project
get_rule(projectId = 1)

# Get a specific rule by ID
get_rule(id = 1)

# upvote or downvote a rule
support_rule(id = 1)
contest_rule(id = 1)
```

### Plotting Rules

```r
# Plot translucent rule polygons over an offline world map
# The title looks up the scientific name and authorship through the GBIF API
# and the subtitle counts the rules returned in this page
rules <- get_rule(taxonKey = "CQ4M")
plot(rules)
# Very small rule polygons are also marked with annotation-colored dots
# Single-rule plots also show dataset, basis of record, year and project filters
# Rules with dataset, basis-of-record, year or negation criteria are labelled "Complex rule"
# Dataset titles and project names are looked up via the API; keys and IDs
# remain visible if a lookup fails
# Zoom to the rule geometries instead of the default global view
plot(rules, zoom = TRUE)
# Optionally change polygon opacity (0 = transparent, 1 = opaque)
plot(rules, alpha = 0.6)
# Customize the returned ggplot, including its caption
plot(rules) + ggplot2::theme(
  plot.caption = ggtext::element_markdown(size = 10, hjust = 0)
)
```

### Plotting Cleaned Downloads

```r
# Show records checked, including those removed by SUSPICIOUS rules
cleaned <- clean_download(d)
plot(cleaned)
plot(cleaned, zoom = TRUE)
```

The plot uses metadata saved by `clean_download()`. Points and matching rule
polygons use the selected annotation colors; records matching multiple selected
types have a separate color. Points without a selected match are blue and
labelled "No Annotation", even though unselected annotation types are not
evaluated. The caption lists matched rules with their annotation types, taxon
keys and names available in the download. It uses `scientificName` for an
exact `taxonKey` match, or the corresponding higher-taxonomy name column.
Missing or conflicting names are shown as unavailable; no online lookup is made.
It summarizes removed records; the
subtitle shows the percentage of checked records matching selected types. The metadata
describes the original cleaning run even if the returned data is subsequently
modified.

## Related Resources

- [GBIF Annotation UI](https://labs.gbif.org/annotations/)
- [rgbif package](https://github.com/ropensci/rgbif)

