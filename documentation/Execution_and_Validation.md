# Execution and validation record

The full SQL file was executed with PostgreSQL 16.2 on 2 December 2026, using all eight original CSVs. PostgreSQL exited successfully (code 0), with `ON_ERROR_STOP` enabled.

Input verification: the seven matching uploaded files were independently compared byte-for-byte against a full mirror of the Kaggle release. The recovered causal_data.csv contains 36,786,524 records excluding its header. The eight imported tables total 39,609,514 rows and 46 fields.

The database files and raw data are not included in the project ZIP; run the SQL against your local original files to rebuild them. Allow several gigabytes of free disk for raw and analytical tables, indexes and temporary sorting space. Execution time depends on hardware.

## SQL validation

All five SQL checks passed (see `results/validation.csv`).

1. Joining exposure context preserved total included receipt-line count.
2. Joining exposure context preserved total included retailer receipts.
3. All full-price-proxy repeat events are also repeat events.
4. Household-campaign output contains one row per assigned household and campaign.
5. Household segmentation reconciles to the number of observed purchasing households.

## Independent result-file verification

The following cross-output checks were performed after execution:

- Included lines (2,576,815) plus excluded lines (18,917) = 2,595,732 source receipt lines.
- Sum of weekly receipt values = USD 8,057,443.80, matching the overview.
- Sum of department receipt values = USD 8,057,443.80, matching the overview.
- Sum of segment counts = 2,500 households, matching the overview.
- Schema export contains 46 field definitions; campaign scorecard contains 25 complete-window campaigns.

No failed reconciliations were observed. The checks confirm internal consistency, not causal attribution or representativeness of the study population.
