# SQL walkthrough and interview preparation

## Start with the problem

The retail marketing team wants to know whether discount campaigns coincide with continued shopping once offers end. Activity in the campaign alone is not enough: it may reflect customers buying earlier than they normally would, switching products, or taking advantage of coupons. The project considers the durability of observed purchasing, not causal effect or profit.

## Walk through the SQL in order

| Section | What the query does | Why it matters |
|---|---|---|
| 1 | `CREATE SCHEMA`, `CREATE TABLE`, `\copy` | Preserve original inputs in `retail_raw` and analytical objects in `retail`. Use exact decimal data types for receipts and bigint for identifiers that exceed integer range. |
| 2 | `SELECT ... LIMIT`, `COUNT(*)`, `information_schema.columns` | Confirm what one line represents and reconcile all eight import sizes. |
| 3 | `IS NULL`, `btrim`, `COUNT(DISTINCT ...)`, `MIN`, `MAX`, `FILTER` | Identify incomplete attributes, duplicate candidate keys and time or quantity anomalies. Distinct basket IDs are baskets, not purchase lines. |
| 4 | `CREATE TABLE AS`, `DISTINCT`, `NULLIF`, `BOOL_OR`, indexes | Clean dimensions and collapse repeated eligibility and exposure keys at correct grain. Preserve original receipts separately. |
| 5 | `SUM`, `COUNT(DISTINCT ...)`, `GROUP BY`, `LEFT JOIN` | Establish sales, baskets, customer and department patterns. Left joins avoid discarding customers or products merely because attributes are missing. |
| 6 | `BETWEEN`, `FILTER`, `COALESCE`, correlated `EXISTS` | Calculate household-campaign outcomes for complete windows, including households with no purchases. |
| 7 | Multi-table joins, `MIN`, `EXISTS` | Link observed coupon events to eligible product purchase candidates and test later product purchases. |
| 8 | `CASE`, `SUM`, `AVG` | Classify households on the share of sales on lines with negative recorded discounts. Compare equal-length study periods. |
| 9 | Composite-key `LEFT JOIN` | Match each sale line to a product-store-week, preserving sales without matching exposure records. |
| 10 | Independent reconciliations | Check that line counts, receipts, household counts and logical constraints hold. |
| 11 | `WITH`, `DENSE_RANK`, `LAG` | Rank adequately sized campaign groups and show week-on-week sales changes; calculate coupon code follow-up outcomes. |

## Worked calculations from real outputs

- Mean basket value = 8,057,443.80 / 275,539 = USD 29.24 (rounded). The numerator is retailer receipts on included positive purchase lines, not actual shopper outlay.
- Campaign 19: mean post-period receipts of USD 325.51 minus mean pre-period receipts of USD 296.90 is USD 28.61. The comparison includes 130 assigned households. Campaign 28 has a larger difference but only 17 households; report that uncertainty.
- Already-observed product pairs: 227 repeats / 656 eligible pairs = 34.60%; 79 no-negative-discount repeats / 656 pairs = 12.04%.
- Newly observed product pairs: 49 / 557 = 8.80%; 16 / 557 = 2.87%. The baseline is absence of an earlier recorded purchase in this study, not proof that the household has never bought the item.
- Discount-share segmentation: 1,969 / 2,500 = 78.76% of households in the medium segment. A household is classified using its own receipts share, not the number of discounted lines.

## What to show in an interview

Explain the grain first, then the decision. Use `results/key_audit.csv` to explain why joining raw exposure records would inflate totals, and `results/validation.csv` to show how the analytical join is checked. Explain the equal 28-day windows and why five campaigns were ineligible. Show `results/coupon_followup.csv` and distinguish product-pair repeat rates from household redemption rates. Use the business analysis report to justify a randomized holdout experiment.

## Questions to practice independently

1. Why would `COUNT(*)` over the transaction table overstate the number of baskets?
2. How could the join between coupons and products multiply revenue if it is used without aggregation?
3. Why are 28 days after the campaign compared with 28 days before it?
4. What is the denominator for a no-discount repeat rate? Why is it not all 2,500 households?
5. How would changing the follow-up horizon to 28 or 84 days affect eligibility and repeat rates?
6. Why is a comparison of redeemers and nonredeemers not a randomized experiment?
7. Which additional fields would be needed to estimate profit or promotion ROI?

Try writing a query that groups households by purchase frequency and calculates average basket value without duplicating receipt lines. Compare its household count with the 2,500 in `overview.csv`.
