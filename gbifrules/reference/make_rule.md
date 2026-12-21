# Create a new annotation rule

Create a new annotation rule

## Usage

``` r
make_rule(
  taxonKey = NULL,
  geometry = NULL,
  annotation = NULL,
  basisOfRecord = NULL,
  basisOfRecordNegated = NULL,
  yearRange = NULL,
  rulesetId = NULL,
  projectId = NULL,
  supportedBy = NULL,
  contestedBy = NULL,
  created = NULL,
  createdBy = NULL,
  deleted = NULL,
  deletedBy = NULL,
  checklistKey = NULL,
  checklistDoi = NULL,
  user = NULL,
  pwd = NULL,
  ...
)
```

## Arguments

- taxonKey:

  (character or integer) Taxon identifier for which the rule applies
  (required). The default COL Extended Release checklist uses
  alphanumeric identifiers such as "CQ4M". For GBIF backbone keys,
  provide the matching checklistKey.

- geometry:

  (character) WKT text string defining the geographic boundary of the
  rule (required).

- annotation:

  (character) Annotation type from controlled vocabulary (e.g.,
  "SUSPICIOUS", "INTRODUCED", "NATIVE") (required).

- basisOfRecord:

  (character vector) Optional vector of basis of record values to which
  the rule applies (e.g., c("MACHINE_OBSERVATION",
  "HUMAN_OBSERVATION")).

- basisOfRecordNegated:

  (logical) Optional flag to negate the basisOfRecord filter.

- yearRange:

  (character) Optional year range in format "start,end" (e.g.,
  "2000,2023") for temporal filtering.

- rulesetId:

  (character or integer) Optional ID of the ruleset this rule belongs
  to.

- projectId:

  (character or integer) Optional ID of the project this rule belongs
  to.

- supportedBy:

  (character vector) Optional vector of user IDs who support this rule.

- contestedBy:

  (character vector) Optional vector of user IDs who contest this rule.

- created:

  (character) Optional creation timestamp (ISO format).

- createdBy:

  (character) Optional user ID of rule creator. If not provided,
  automatically set from GBIF_USER environment variable.

- deleted:

  (character) Optional deletion timestamp (ISO format).

- deletedBy:

  (character) Optional user ID who deleted the rule.

- checklistKey:

  (character) Optional GBIF checklist dataset UUID. Defaults to COL
  Extended Release UUID ("7ddf754f-d193-4cc9-b351-99906754a03b") if not
  provided.

- checklistDoi:

  (character) Optional DOI for the checklist dataset. If not provided
  and checklistKey is the COL UUID, the current DOI will be fetched
  automatically from the GBIF API.

- user:

  (character) Optional username for authentication. Defaults to
  GBIF_USER environment variable.

- pwd:

  (character) Optional password for authentication. Defaults to GBIF_PWD
  environment variable.

- ...:

  Additional named parameters to include in the rule payload.

## Value

A list containing the API response with information about the created
rule.

## Details

Creates a new annotation rule via the GBIF annotation service API. The
rule defines a geographic area (via WKT geometry) and taxonomic scope
(via taxonKey) where occurrences should be flagged with the specified
annotation type. Since the default checklist is COL Extended Release,
use a COL XR alphanumeric identifier such as "CQ4M".

The `annotation` parameter must be from the controlled vocabulary (e.g.,
"SUSPICIOUS", "INTRODUCED", "NATIVE").

The `basisOfRecord` parameter accepts a character vector that will be
serialized as a JSON array in the API request.

By default, rules are automatically tagged with the Catalogue of Life
(COL) Extended Release checklist. The `checklistKey` defaults to the COL
UUID, and the `checklistDoi` is fetched dynamically from the GBIF API to
ensure it reflects the current COL release. These defaults can be
overridden by providing explicit values.

## Examples

``` r
if (FALSE) { # \dontrun{
# Simple rule using a COL XR alphanumeric taxon identifier
make_rule(
  taxonKey = "CQ4M",
  geometry = "POLYGON ((30 10, 40 40, 20 40, 10 20, 30 10))", 
  annotation = "NATIVE"
)

# Complex rule with basis of record filter
make_rule(
  taxonKey = "CQ4M",
  geometry = "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0))",
  annotation = "SUSPICIOUS",
  basisOfRecord = c("MACHINE_OBSERVATION", "HUMAN_OBSERVATION"),
  createdBy = "user@example.com"
)

# Override with custom checklist
make_rule(
  taxonKey = "custom-taxon-id",
  geometry = "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0))",
  annotation = "NATIVE",
  checklistKey = "custom-uuid",
  checklistDoi = "10.custom/doi"
)
} # }
```
