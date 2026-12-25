# Qatar Property Sales: SQL Analysis

Eleven questions about 26,719 property sale records in Qatar (July 2020 to December 2025), answered with SQL Server (T-SQL).

## Files

| File | What it does |
|---|---|
| `01_create_tables.sql` | Creates the star schema with primary and foreign keys |
| `02_add_property_group.sql` | Adds corrected property groups to the fact table |
| `03_analysis_queries.sql` | The eleven questions and their queries |

Run them in this order. Load the cleaned tables after file 01. The cleaning was done in Power Query, so the raw file does not load directly into these tables.

## Data model

| Table | One row is |
|---|---|
| `fact_property_sales` | One property in a transaction |
| `dim_area` | One district in one municipality |
| `dim_property` | One combination of property type and usage |

A transaction can cover several properties, so deals are counted with `COUNT(DISTINCT encrypted_transaction_number)`. Totals use `share_value`, because sometimes only part of a property is sold.

## Questions and results

| # | Question | Main SQL used | Result |
|---|---|---|---|
| 1 | How big is the market? | `UNION ALL`, `PERCENTILE_CONT` | 24,358 transactions worth QAR 149.5bn; median property value QAR 2.4M |
| 2 | Which municipality leads? | `JOIN`, `GROUP BY` | Doha, with QAR 68.9bn |
| 3 | What sells most? | Window functions | Vacant land: 14,156 rows, median QAR 3,026 per m² |
| 4 | What changed around the 2022 World Cup? | `CASE`, CTEs, `DATEDIFF` | Deals per month: 421 before, 189 during, 307 after |
| 5 | How did each municipality grow? | `LAG` | Al Daayen fell every year from 2022 to 2025 |
| 6 | Is there a seasonal pattern? | CTE, `AVG` | March is busiest and April quietest (2021 to 2024) |
| 7 | What are the top 3 districts in each municipality? | `DENSE_RANK` | The Pearl leads Doha with QAR 7.7bn |
| 8 | What is each municipality's market share? | `SUM() OVER ()` | Doha and Al Rayyan hold 70% |
| 9 | Which prices are unusual? | `PARTITION BY` two columns | 191 rows cost over 3 times their group's median |
| 10 | How do multi-parcel deals compare? | `ROW_NUMBER`, CTEs | 1,174 deals, median QAR 4.3M against 2.4M for single parcels |
| 11 | Can price changes be tracked per parcel? | `HAVING`, `MIN` / `MAX` | No: all 492 repeated parcels show one fixed value |

## A data problem worth knowing

The English column `property_type` labels 14,135 of 14,155 vacant plots as "Two separate villas". Using it would show only 20 land sales. I compared it with the Arabic description (`أرض فضاء` means "vacant land") and built `property_group` from the Arabic text instead.

## Limitations

- **Late 2025 is incomplete.** The dataset has 43 dated transactions for October 2025, while the [Ministry of Justice reported 571](https://qna.org.qa/en/News-Area/News/2025-11/16/real-estate-transactions-in-october-reaches-qr-2104-billion). Results for 2025, and for the period after the World Cup, are therefore too low.
- **1,046 records have no registration date.** They count toward totals but not toward trends.
- **2020 starts in July**, so growth is measured from 2021.

## Source

[Qatar Property Sales 2020–2025 (MoJ)](https://www.kaggle.com/datasets/hashemto/qatar-property-sales-2020-2025-moj) on Kaggle, licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Original publisher: Qatar's Ministry of Justice, through the [Qatar Open Data Portal](https://data.gov.qa/explore/dataset/weekly-real-estates-sales-bulletin/). Changes: cleaned text, corrected districts, and new property groups.
