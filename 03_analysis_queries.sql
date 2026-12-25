-- Qatar Property Market Analysis, 2020-2025
-- SQL Server (T-SQL). Run 02_add_property_group.sql once before this file.
--
-- Notes
--   * One row is one property in a transaction, so deals are counted with
--     COUNT(DISTINCT encrypted_transaction_number).
--   * Money totals use share_value, because sometimes only part of a property is sold.
--   * 1,046 rows have no registration date. They are left out of questions 4, 5 and 6.
--   * Dated records for late 2025 are incomplete: October 2025 has 43 transactions
--     here, but the Ministry of Justice reported 571. Treat 2025 totals as too low.


-- =====================================================================
-- LEVEL 1: UNDERSTANDING THE MARKET
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Market overview
-- What are the total rows, unique transactions, unique parcels, total
-- share_value, and the average and median property_value?
-- ---------------------------------------------------------------------
SELECT 'total_rows' AS measure_name, CAST(COUNT(*) AS BIGINT) AS measure_value
FROM fact_property_sales
UNION ALL
SELECT 'total_transactions', CAST(COUNT(DISTINCT encrypted_transaction_number) AS BIGINT)
FROM fact_property_sales
UNION ALL
SELECT 'total_parcels', CAST(COUNT(DISTINCT encrypted_parcel_number) AS BIGINT)
FROM fact_property_sales
UNION ALL
SELECT 'total_share_value', CAST(SUM(share_value) AS BIGINT)
FROM fact_property_sales
UNION ALL
SELECT 'average_property_value', CAST(AVG(property_value) AS BIGINT)
FROM fact_property_sales
UNION ALL
SELECT DISTINCT
    'median_property_value',
    CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY property_value) OVER () AS BIGINT)
FROM fact_property_sales;


-- ---------------------------------------------------------------------
-- 2. Municipality comparison
-- How many transactions and how much share_value does each municipality have?
-- ---------------------------------------------------------------------
SELECT
    a.municipality_name_en,
    COUNT(DISTINCT f.encrypted_transaction_number) AS total_transactions,
    CAST(SUM(f.share_value) AS BIGINT)             AS total_share_value
FROM fact_property_sales AS f
LEFT JOIN dim_area AS a
    ON a.area_key = f.area_id
GROUP BY a.municipality_name_en
ORDER BY total_share_value DESC;


-- ---------------------------------------------------------------------
-- 3. Top five property groups
-- Which five groups have the most rows, and what is the median price per
-- square meter in each?
-- property_group comes from the Arabic property description. The English
-- property_type column is unreliable: it labels most vacant land as villas.
-- ---------------------------------------------------------------------
SELECT DISTINCT TOP (5)
    property_group,
    COUNT(*) OVER (PARTITION BY property_group) AS total_rows,
    CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY price_per_square_meter)
         OVER (PARTITION BY property_group) AS BIGINT) AS median_price_per_sqm
FROM fact_property_sales
ORDER BY total_rows DESC;


-- =====================================================================
-- LEVEL 2: TRENDS OVER TIME
-- =====================================================================

-- ---------------------------------------------------------------------
-- 4a. Transactions and median price per square meter in each year
-- 2020 covers only July to December.
-- ---------------------------------------------------------------------
WITH deals AS (
    SELECT
        YEAR(registration_date) AS sale_year,
        COUNT(DISTINCT encrypted_transaction_number) AS total_transactions
    FROM fact_property_sales
    WHERE registration_date IS NOT NULL
    GROUP BY YEAR(registration_date)
),
prices AS (
    SELECT DISTINCT
        YEAR(registration_date) AS sale_year,
        CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY price_per_square_meter)
             OVER (PARTITION BY YEAR(registration_date)) AS BIGINT) AS median_price_per_sqm
    FROM fact_property_sales
    WHERE registration_date IS NOT NULL
)
SELECT
    d.sale_year,
    d.total_transactions,
    p.median_price_per_sqm
FROM deals AS d
INNER JOIN prices AS p
    ON p.sale_year = d.sale_year
ORDER BY d.sale_year;


-- ---------------------------------------------------------------------
-- 4b. Before, during and after the 2022 FIFA World Cup
-- The periods have different lengths, so transactions are shown as a monthly
-- average: transactions / days in the period * 30.44 (days in an average month).
-- ---------------------------------------------------------------------
WITH labeled AS (
    SELECT
        encrypted_transaction_number,
        price_per_square_meter,
        CASE
            WHEN registration_date < '2022-11-20' THEN '1. Before'
            WHEN registration_date < '2022-12-19' THEN '2. During'
            ELSE '3. After'
        END AS period
    FROM fact_property_sales
    WHERE registration_date >= '2020-07-01'
      AND registration_date <  '2026-01-01'
),
deals AS (
    SELECT
        period,
        COUNT(DISTINCT encrypted_transaction_number) AS total_transactions,
        CASE period
            WHEN '1. Before' THEN DATEDIFF(DAY, '2020-07-01', '2022-11-20')
            WHEN '2. During' THEN DATEDIFF(DAY, '2022-11-20', '2022-12-19')
            ELSE DATEDIFF(DAY, '2022-12-19', '2026-01-01')
        END AS days_in_period
    FROM labeled
    GROUP BY period
),
prices AS (
    SELECT DISTINCT
        period,
        CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY price_per_square_meter)
             OVER (PARTITION BY period) AS BIGINT) AS median_price_per_sqm
    FROM labeled
)
SELECT
    d.period,
    d.total_transactions,
    d.days_in_period,
    CAST(d.total_transactions * 30.44 / d.days_in_period AS DECIMAL(10, 0)) AS avg_transactions_per_month,
    p.median_price_per_sqm
FROM deals AS d
INNER JOIN prices AS p
    ON p.period = d.period
ORDER BY d.period;


-- ---------------------------------------------------------------------
-- 5. Year-over-year growth by municipality
-- By what percentage did total share_value change from the previous year?
-- 2020 is left out because it is only half a year, so growth starts in 2022.
-- Growth for 2025 is understated because records for late 2025 are incomplete.
-- ---------------------------------------------------------------------
WITH yearly AS (
    SELECT
        a.municipality_name_en,
        YEAR(f.registration_date) AS sale_year,
        SUM(f.share_value)        AS total_share_value
    FROM fact_property_sales AS f
    LEFT JOIN dim_area AS a
        ON a.area_key = f.area_id
    WHERE f.registration_date >= '2021-01-01'
      AND f.registration_date <  '2026-01-01'
    GROUP BY a.municipality_name_en, YEAR(f.registration_date)
),
with_previous AS (
    SELECT
        municipality_name_en,
        sale_year,
        total_share_value,
        LAG(total_share_value) OVER (
            PARTITION BY municipality_name_en
            ORDER BY sale_year
        ) AS previous_share_value
    FROM yearly
)
SELECT
    municipality_name_en,
    sale_year,
    CAST(total_share_value AS BIGINT)    AS total_share_value,
    CAST(previous_share_value AS BIGINT) AS previous_share_value,
    CAST(100.0 * (total_share_value - previous_share_value) / previous_share_value
         AS DECIMAL(10, 1)) AS growth_percent
FROM with_previous
WHERE previous_share_value IS NOT NULL
ORDER BY municipality_name_en, sale_year;


-- ---------------------------------------------------------------------
-- 6. Seasonal pattern
-- How many transactions does each calendar month have on average, across the
-- full years 2021 to 2024? 2025 is left out because its last months are incomplete.
-- ---------------------------------------------------------------------
WITH monthly AS (
    SELECT
        YEAR(registration_date)  AS sale_year,
        MONTH(registration_date) AS sale_month,
        COUNT(DISTINCT encrypted_transaction_number) AS total_transactions
    FROM fact_property_sales
    WHERE registration_date >= '2021-01-01'
      AND registration_date <  '2025-01-01'
    GROUP BY YEAR(registration_date), MONTH(registration_date)
)
SELECT
    sale_month,
    CAST(AVG(1.0 * total_transactions) AS DECIMAL(10, 1)) AS avg_transactions
FROM monthly
GROUP BY sale_month
ORDER BY sale_month;


-- =====================================================================
-- LEVEL 3: DEEPER ANALYSIS
-- =====================================================================

-- ---------------------------------------------------------------------
-- 7. Top three districts in each municipality by share_value
-- ---------------------------------------------------------------------
WITH district_totals AS (
    SELECT
        a.municipality_name_en,
        a.district_name_en,
        SUM(f.share_value) AS total_share_value
    FROM fact_property_sales AS f
    INNER JOIN dim_area AS a
        ON a.area_key = f.area_id
    GROUP BY a.municipality_name_en, a.district_name_en
),
ranked AS (
    SELECT
        municipality_name_en,
        district_name_en,
        total_share_value,
        DENSE_RANK() OVER (
            PARTITION BY municipality_name_en
            ORDER BY total_share_value DESC
        ) AS district_rank
    FROM district_totals
)
SELECT
    municipality_name_en,
    district_rank,
    district_name_en,
    CAST(total_share_value AS BIGINT) AS total_share_value
FROM ranked
WHERE district_rank <= 3
ORDER BY municipality_name_en, district_rank;


-- ---------------------------------------------------------------------
-- 8. Market share by municipality
-- What percentage of the total share_value does each municipality hold?
-- ---------------------------------------------------------------------
WITH municipality_totals AS (
    SELECT
        a.municipality_name_en,
        SUM(f.share_value) AS total_share_value
    FROM fact_property_sales AS f
    LEFT JOIN dim_area AS a
        ON a.area_key = f.area_id
    GROUP BY a.municipality_name_en
)
SELECT
    municipality_name_en,
    CAST(total_share_value AS BIGINT) AS total_share_value,
    CAST(100.0 * total_share_value / SUM(total_share_value) OVER ()
         AS DECIMAL(5, 1)) AS market_share_percent
FROM municipality_totals
ORDER BY total_share_value DESC;


-- ---------------------------------------------------------------------
-- 9. Unusual prices
-- Which rows cost more than three times the median price per square meter for
-- the SAME district and property group? Only combinations with 10+ rows.
-- area_id is used because a few district names exist in two municipalities.
-- ---------------------------------------------------------------------
WITH compared AS (
    SELECT
        encrypted_transaction_number,
        area_id,
        property_group,
        price_per_square_meter,
        COUNT(*) OVER (PARTITION BY area_id, property_group) AS rows_in_group,
        PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY price_per_square_meter)
            OVER (PARTITION BY area_id, property_group) AS group_median
    FROM fact_property_sales
)
SELECT
    c.encrypted_transaction_number,
    a.municipality_name_en,
    a.district_name_en,
    c.property_group,
    CAST(c.price_per_square_meter AS BIGINT) AS price_per_sqm,
    CAST(c.group_median AS BIGINT)           AS group_median,
    CAST(c.price_per_square_meter / c.group_median AS DECIMAL(10, 1)) AS times_the_median
FROM compared AS c
INNER JOIN dim_area AS a
    ON a.area_key = c.area_id
WHERE c.rows_in_group >= 10
  AND c.price_per_square_meter > 3 * c.group_median
ORDER BY times_the_median DESC;


-- ---------------------------------------------------------------------
-- 10. Single-parcel and multi-parcel transactions
-- How do they compare in number, average and median value, and most common
-- property group? A transaction's value is the sum of its share_value.
-- ---------------------------------------------------------------------
WITH deals AS (
    SELECT
        encrypted_transaction_number,
        CASE
            WHEN COUNT(DISTINCT encrypted_parcel_number) > 1 THEN 'Multi-parcel'
            ELSE 'Single-parcel'
        END AS deal_type,
        SUM(share_value) AS deal_value
    FROM fact_property_sales
    GROUP BY encrypted_transaction_number
),
deal_values AS (
    SELECT DISTINCT
        deal_type,
        COUNT(*) OVER (PARTITION BY deal_type)        AS total_transactions,
        AVG(deal_value) OVER (PARTITION BY deal_type) AS average_value,
        PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY deal_value)
            OVER (PARTITION BY deal_type)             AS median_value
    FROM deals
),
group_ranks AS (
    SELECT
        d.deal_type,
        f.property_group,
        ROW_NUMBER() OVER (
            PARTITION BY d.deal_type
            ORDER BY COUNT(*) DESC
        ) AS group_rank
    FROM fact_property_sales AS f
    INNER JOIN deals AS d
        ON d.encrypted_transaction_number = f.encrypted_transaction_number
    GROUP BY d.deal_type, f.property_group
)
SELECT
    v.deal_type,
    v.total_transactions,
    CAST(v.average_value AS BIGINT) AS average_value,
    CAST(v.median_value AS BIGINT)  AS median_value,
    g.property_group                AS most_common_group
FROM deal_values AS v
INNER JOIN group_ranks AS g
    ON g.deal_type = v.deal_type
   AND g.group_rank = 1
ORDER BY v.deal_type;


-- ---------------------------------------------------------------------
-- 11. Data check: can we measure price changes for parcels sold more than once?
-- Answer: no. 492 parcels appear in more than one transaction, and every one of
-- them has the same property_value each time, even years apart. The dataset seems
-- to store one value per parcel, so it cannot show how a parcel's price changed.
-- ---------------------------------------------------------------------
WITH repeated_parcels AS (
    SELECT
        encrypted_parcel_number,
        CASE
            WHEN MIN(property_value) <> MAX(property_value) THEN 1
            ELSE 0
        END AS value_changed
    FROM fact_property_sales
    GROUP BY encrypted_parcel_number
    HAVING COUNT(DISTINCT encrypted_transaction_number) > 1
)
SELECT
    COUNT(*)           AS parcels_in_several_transactions,
    SUM(value_changed) AS parcels_with_a_different_value
FROM repeated_parcels;
