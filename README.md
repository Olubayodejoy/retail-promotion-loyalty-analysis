# Retail Promotion Effectiveness & Customer Loyalty Intelligence

An end-to-end PostgreSQL portfolio project investigating whether retail promotions coincide with sustained purchasing or discount-associated behavior. Analysis by Olubayode Joy.

## Data and methods

The Complete Journey (dunnhumby), eight source tables and 39,609,514 total records. The purchase subset contains 2,576,815 lines and 2,500 households. The workflow preserves source data, audits missing fields and key grain, creates cleaned analytical tables, measures campaign windows and coupon-linked repeat behavior, segments households and validates joins. See [data source instructions](data/README.md).

## Key findings

- Qualifying receipts: USD 8,057,443.80; 275,539 distinct baskets.
- 25 campaigns have complete 28-day before/after windows. Campaign 28 has the largest observed mean change (USD 58.16) but only 17 households. Campaign 19 has USD 28.61 higher average receipts across 130 assigned households; campaign 22 has the lowest change (USD -20.27).
- Previously observed purchasers repeat within 56 days at 34.60% versus 8.80% for pairs without earlier observed purchases; no-negative-discount repeat rates are 12.04% vs 2.87%.
- Coupon-linked repeat and no-discount repeat outcomes are in [coupon_followup.csv](results/coupon_followup.csv).
- Discount-share segmentation is in [customer_segments.csv](results/customer_segments.csv).

These are observational comparisons, not causal effects. Retailer receipts differ from shopper outlay; margins and campaign costs are unavailable.

## Reproduce

1. Install PostgreSQL 16 or later and ensure `psql` and `createdb` are accessible.
2. Download the original files into `data/` using the exact filenames in `data/README.md`.
3. Open a terminal from this repository directory. Make sure `results/` exists.
4. Run `createdb retail_loyalty` and `psql -d retail_loyalty -f retail_promotion_analysis.sql` (use your local PostgreSQL user if needed).
5. Review the results in `results/`. The single SQL file uses psql `\copy` and requires a fresh database for each full rerun.

## Deliverables

- [Complete analysis SQL](retail_promotion_analysis.sql)
- [Project documentation](documentation/Project_Documentation.docx)
- [Business analysis report](documentation/Business_Analysis_Report.docx)
- [Data dictionary](documentation/Data_Dictionary.csv)
- [Logical ERD](images/Database_ERD.png)
- [Validation](results/validation.csv)

## Skills demonstrated

Relational modeling, SQL data quality audit, numeric types, aggregations, conditional expressions, CTEs, window functions, indexing, joins at verified grains, cohort follow-up, segmentation, validation and business communication.
