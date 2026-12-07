-- =====================================================================
-- Housing investment final project: SQL queries (SQLite)
-- Database: data/housing.sqlite (built by final_housing_investment.ipynb)
-- =====================================================================

-- Query 1: Data validity: missing cells and value ranges by area type
-- Uses: GROUP BY, aggregate
-- What: Counts areas, missing cells, and min / max / average values in the 2020-2024 Census table for each area type (Metro, Micro).
-- How:  GROUP BY area_type with COUNT, SUM of IS NULL tests (each is 1 or 0), MIN, MAX and AVG.
-- Why:  Before any analysis we must know if the data has holes or impossible values, and whether Metro rows really look different from Micro rows.
-- Finding: No missing cells in either group. The 393 Metro areas average 743,000 people and $1,223 monthly rent, against 52,000 people and $938 for the 542 Micro areas, so the grouping behaves as expected. Home values run from $73,600 to $1.59 million, all plausible.
SELECT area_type,
       COUNT(*)                                   AS n_areas,
       SUM(population IS NULL) + SUM(median_income IS NULL)
         + SUM(median_home_value IS NULL) + SUM(median_gross_rent IS NULL) AS n_missing_cells,
       MIN(median_home_value)                     AS min_home_value,
       MAX(median_home_value)                     AS max_home_value,
       ROUND(AVG(median_gross_rent), 0)           AS avg_monthly_rent,
       ROUND(AVG(population), 0)                  AS avg_population
FROM acs_2024
GROUP BY area_type
ORDER BY n_areas DESC;

-- Query 2: Data validity: is the join key unique in every table?
-- Uses: GROUP BY-free aggregate, UNION ALL
-- What: Compares the number of rows with the number of distinct keys in each table that is used as a join key.
-- How:  COUNT(*) versus COUNT(DISTINCT key) per table, stacked with UNION ALL; the difference is the number of duplicates.
-- Why:  A join on a non-unique key silently multiplies rows. If duplicates is 0 everywhere, every later JOIN is safe.
-- Finding: Every join key is unique (0 duplicates in all four tables), so no join in this file can multiply rows.
SELECT 'acs_2024' AS table_name, COUNT(*) AS n_rows, COUNT(DISTINCT cbsa_code) AS n_distinct_keys,
       COUNT(*) - COUNT(DISTINCT cbsa_code) AS duplicates
FROM acs_2024
UNION ALL
SELECT 'acs_2019', COUNT(*), COUNT(DISTINCT cbsa_code), COUNT(*) - COUNT(DISTINCT cbsa_code)
FROM acs_2019
UNION ALL
SELECT 'census_metros', COUNT(*), COUNT(DISTINCT cbsa_code), COUNT(*) - COUNT(DISTINCT cbsa_code)
FROM census_metros
UNION ALL
SELECT 'zillow_metros (name key)', COUNT(*), COUNT(DISTINCT zillow_name), COUNT(*) - COUNT(DISTINCT zillow_name)
FROM zillow_metros;

-- Query 3: Join: change between the two Census periods for the biggest metros
-- Uses: JOIN (inner)
-- What: Joins the 2020-2024 table to the 2015-2019 table and computes home value and rent growth for the 10 largest metros.
-- How:  INNER JOIN on cbsa_code (not on names, which change between releases); growth = new / old - 1, multiplied by 100.0 so SQLite does not round to whole numbers.
-- Why:  This is the core comparison of the project, done directly in SQL. It also reproduces the Python feature engineering as a cross-check.
-- Finding: Among the ten biggest metros, home values rose 35% to 76% between the two periods. Sun Belt metros grew fastest (Phoenix +76%, Atlanta +69%, Dallas +67%); New York (+36%) and Chicago (+35%) grew slowest. The numbers match the Python feature engineering.
SELECT n.metro_name,
       n.population                                                           AS population_2024,
       ROUND((n.median_home_value * 100.0 / o.median_home_value) - 100, 1)    AS home_value_growth_pct,
       ROUND((n.median_gross_rent * 100.0 / o.median_gross_rent) - 100, 1)    AS rent_growth_pct
FROM acs_2024 AS n
JOIN acs_2019 AS o ON o.cbsa_code = n.cbsa_code
WHERE n.area_type = 'Metro'
ORDER BY n.population DESC
LIMIT 10;

-- Query 4: Join: which 2020-2024 metros have no 2015-2019 match?
-- Uses: LEFT JOIN (anti-join)
-- What: Finds Metro areas that exist in the new table but not in the old one.
-- How:  LEFT JOIN keeps every row of the new table; WHERE old.cbsa_code IS NULL keeps only the rows with no partner.
-- Why:  An inner join drops these metros silently. Census redraws metro boundaries and codes between releases, so we must see who is lost and whether any large metro is affected.
-- Finding: Cleveland (2.17 million people) is the only large metro with no 2015-2019 match: Census changed its code from 17460 to 17410 and shortened the name. An inner join would have dropped it silently. The other unmatched areas are all under 705,000 people. Python applies a one-line code crosswalk, which brings the sample to 52 large metros (a plain inner join gives 51); later queries join on `cbsa_code_matched`.
SELECT n.cbsa_code, n.metro_name, n.population
FROM acs_2024 AS n
LEFT JOIN acs_2019 AS o ON o.cbsa_code = n.cbsa_code
WHERE n.area_type = 'Metro'
  AND o.cbsa_code IS NULL
ORDER BY n.population DESC
LIMIT 10;

-- Query 5: Join: yield in three snapshots (three tables)
-- Uses: JOIN x3
-- What: For the 52 large metros, lines up gross yield from the raw 2015-2019 Census table, the 2020-2024 Census table, and today's Zillow data.
-- How:  census_metros is joined to acs_2019 on cbsa_code and to zillow_metros on the name key; yield = rent x 12 / value x 100.
-- Why:  Shows how cash flow moved over time for the same metro. A metro whose yield rose is one where rents outran prices, which is good news for a buyer.
-- Finding: Yields fell between 2015-2019 and 2020-2024 (for example New York 3.83% to 3.58%) because prices outran rents, then recovered in Zillow's current data because rents kept rising while prices stalled. New York gained 1.84 points, Chicago 1.54 and Pittsburgh 1.38. Cash flow for a new buyer is better today than the Census snapshots suggest.
SELECT c.main_city || ', ' || c.main_state                          AS metro,
       ROUND(a.median_gross_rent * 1200.0 / a.median_home_value, 2) AS yield_2015_2019_pct,
       ROUND(c.rent_to_value_2024, 2)                               AS yield_2020_2024_pct,
       ROUND(z.zillow_rent_to_value, 2)                             AS yield_now_zillow_pct,
       ROUND(z.zillow_rent_to_value - a.median_gross_rent * 1200.0 / a.median_home_value, 2) AS change_vs_2015_2019
FROM census_metros AS c
JOIN acs_2019      AS a ON a.cbsa_code_matched = c.cbsa_code      -- matched code: Cleveland's code changed between releases
JOIN zillow_metros AS z ON z.zillow_name = c.zillow_name
ORDER BY change_vs_2015_2019 DESC
LIMIT 10;

-- Query 6: Group by: regional summary
-- Uses: GROUP BY, HAVING, JOIN
-- What: Average yield, price growth, income growth and recent price growth for each region.
-- How:  JOIN Census to Zillow, GROUP BY region; HAVING COUNT(*) >= 5 keeps only regions with enough metros to average.
-- Why:  Region is the first thing an investor filters on (taxes, landlord law, climate). The table says whether the regions really differ.
-- Finding: Midwest (6.05%) and Northeast (5.97%) have the highest yields and rising prices since Oct 2024 (+6.0% and +6.2%). The West has the lowest yield (4.20%), and the South and West both saw prices fall (-1.8% and -2.2%) even though they had the strongest 2015-2024 growth.
SELECT c.region,
       COUNT(*)                                   AS n_metros,
       ROUND(AVG(z.zillow_rent_to_value), 2)      AS avg_zillow_yield_pct,
       ROUND(AVG(c.home_value_growth_pct), 1)     AS avg_value_growth_2015_2024_pct,
       ROUND(AVG(c.income_growth_pct), 1)         AS avg_income_growth_pct,
       ROUND(AVG(z.zhvi_recent_growth_pct), 1)    AS avg_growth_since_oct_2024_pct
FROM census_metros AS c
JOIN zillow_metros AS z ON z.zillow_name = c.zillow_name
GROUP BY c.region
HAVING COUNT(*) >= 5
ORDER BY avg_zillow_yield_pct DESC;

-- Query 7: Group by with subtotals: region x metro size (ROLLUP by hand)
-- Uses: GROUP BY, CASE, UNION ALL
-- What: Average yield and recent price growth for every region x size-bucket combination, with a subtotal per region and a grand total.
-- How:  SQLite has no ROLLUP, so the three levels (region x size, region, everything) are three GROUP BY queries stacked with UNION ALL. CASE builds the size buckets.
-- Why:  Checks whether any pattern is just a size effect: are big metros the expensive ones, in every region? The subtotals give each region's overall number for comparison.
-- Finding: The regional pattern holds in every size bucket: South metros fell in the 5M+ and 2M-5M groups (-3.5% and -4.0%), West metros fell in all three, and Midwest and Northeast metros rose in all three. So the correction is a regional effect, not a metro-size effect. Overall average yield is 5.50% and average recent growth is +1.0%.
WITH base AS (
    SELECT c.region,
           CASE WHEN c.population_2024 >= 5000000 THEN '1) 5M+'
                WHEN c.population_2024 >= 2000000 THEN '2) 2M-5M'
                ELSE '3) 1M-2M' END                AS size_bucket,
           z.zillow_rent_to_value                  AS yield_pct,
           z.zhvi_recent_growth_pct                AS recent_growth_pct
    FROM census_metros AS c
    JOIN zillow_metros AS z ON z.zillow_name = c.zillow_name
)
SELECT region, size_bucket, COUNT(*) AS n_metros,
       ROUND(AVG(yield_pct), 2) AS avg_yield_pct, ROUND(AVG(recent_growth_pct), 1) AS avg_recent_growth_pct
FROM base GROUP BY region, size_bucket
UNION ALL
SELECT region, 'ALL SIZES', COUNT(*), ROUND(AVG(yield_pct), 2), ROUND(AVG(recent_growth_pct), 1)
FROM base GROUP BY region
UNION ALL
SELECT 'ALL REGIONS', 'ALL SIZES', COUNT(*), ROUND(AVG(yield_pct), 2), ROUND(AVG(recent_growth_pct), 1)
FROM base
ORDER BY region, size_bucket;

-- Query 8: Window: best cash-flow metros within each region
-- Uses: WINDOW (RANK), JOIN, CTE
-- What: Ranks metros by current Zillow yield inside their region and keeps the top 3 per region.
-- How:  RANK() OVER (PARTITION BY region ORDER BY yield DESC) restarts the ranking for each region; a CTE is needed because window results cannot be filtered in the same SELECT.
-- Why:  Investors compare markets in the same part of the country. One national list is dominated by whichever region has the highest yields.
-- Finding: Best cash-flow metro per region: Chicago (7.16%) in the Midwest, Pittsburgh (7.86%) in the Northeast, Memphis (6.95%) in the South and Tucson (5.35%) in the West. All the Midwest and Northeast leaders rose since Oct 2024, while the third South leader (Tampa) fell 6.8% and every West leader fell.
WITH joined AS (
    SELECT c.main_city || ', ' || c.main_state AS metro,
           c.region,
           z.zillow_rent_to_value              AS yield_pct,
           z.zhvi_recent_growth_pct            AS growth_since_oct_2024_pct
    FROM census_metros AS c
    JOIN zillow_metros AS z ON z.zillow_name = c.zillow_name
),
ranked AS (
    SELECT *, RANK() OVER (PARTITION BY region ORDER BY yield_pct DESC) AS rank_in_region
    FROM joined
)
SELECT region, rank_in_region, metro, ROUND(yield_pct, 2) AS yield_pct, ROUND(growth_since_oct_2024_pct, 1) AS growth_since_oct_2024_pct
FROM ranked
WHERE rank_in_region <= 3
ORDER BY region, rank_in_region;

-- Query 9: Window: year-over-year price growth now vs at its peak
-- Uses: WINDOW (LAG, MAX OVER), CTE
-- What: For the eight focus cities, compares the latest year-over-year price change with the highest year-over-year change in the whole history since 2015.
-- How:  LAG(zhvi, 12) looks 12 months back inside each metro (PARTITION BY metro, ORDER BY month); MAX(yoy) OVER (PARTITION BY metro) finds the metro's peak; a subquery picks the latest month.
-- Why:  Shows how far each boom has cooled. A metro whose growth went from +30% to -5% is in a very different position from one that never boomed.
-- Finding: Booms have cooled sharply: Austin went from +40.3% year-over-year at its peak to -4.1% now, Phoenix from +29.9% to -1.1%, Dallas from +24.9% to -2.0%. Chicago (+5.1%) and New York (+4.7%) never boomed that high (peaks +13.5% and +11.5%) and are still rising.
WITH yoy AS (
    SELECT zillow_name, month, zhvi,
           (zhvi / LAG(zhvi, 12) OVER (PARTITION BY zillow_name ORDER BY month) - 1) * 100 AS yoy_pct
    FROM zhvi_monthly
),
with_peak AS (
    SELECT *, MAX(yoy_pct) OVER (PARTITION BY zillow_name) AS peak_yoy_pct
    FROM yoy
)
SELECT zillow_name AS metro,
       month,
       ROUND(yoy_pct, 1)      AS yoy_now_pct,
       ROUND(peak_yoy_pct, 1) AS highest_yoy_ever_pct
FROM with_peak
WHERE month = (SELECT MAX(month) FROM zhvi_monthly)
  AND zillow_name IN ('Chicago, IL', 'New York, NY', 'Dallas, TX', 'Austin, TX',
                      'Atlanta, GA', 'Miami, FL', 'Phoenix, AZ', 'Charlotte, NC')
ORDER BY yoy_now_pct;

-- Query 10: Window: how far below its price peak is each metro?
-- Uses: WINDOW (running MAX), subquery
-- What: The 10 metros whose latest home value is furthest below their own all-time high since 2015.
-- How:  MAX(zhvi) OVER (PARTITION BY metro ORDER BY month ROWS UNBOUNDED PRECEDING) is the running peak up to each month; at the latest month, value / peak - 1 is the drawdown.
-- Why:  The Census data cannot show this. For a buyer, 'prices have been strong over ten years' and 'prices are 25% off the top right now' lead to different decisions.
-- Finding: Austin is 26.7% below its price peak, far ahead of Phoenix (-11.4%), San Antonio (-10.4%) and Denver (-8.9%). All ten metros furthest below peak are in the South or West. A buyer in Austin has a large discount to the 2022 peak, which may be an opportunity or a warning.
WITH with_peak AS (
    SELECT zillow_name, month, zhvi,
           MAX(zhvi) OVER (PARTITION BY zillow_name ORDER BY month ROWS UNBOUNDED PRECEDING) AS running_peak
    FROM zhvi_monthly
)
SELECT zillow_name AS metro,
       ROUND(zhvi, 0)         AS latest_value,
       ROUND(running_peak, 0) AS peak_value,
       ROUND((zhvi / running_peak - 1) * 100, 1) AS pct_below_peak
FROM with_peak
WHERE month = (SELECT MAX(month) FROM zhvi_monthly)
ORDER BY pct_below_peak
LIMIT 10;

-- Query 11: Window + group by: does higher yield mean more or less appreciation?
-- Uses: WINDOW (NTILE), GROUP BY, JOIN
-- What: Ranks the 52 metros by yield and splits them into four equal groups of 13 (Lowest yield, Lower-middle yield, Upper-middle yield, Highest yield), then compares past and recent price growth across the groups.
-- How:  NTILE(4) OVER (ORDER BY yield) assigns each metro to a yield group (1 = lowest yield, 4 = highest); the outer GROUP BY averages growth within each group.
-- Why:  Directly tests the project's central question (do cash flow and appreciation conflict?) without assuming a straight-line relationship, which a single correlation does.
-- Finding: Lowest-yield group: prices fell 1.8% on average since Oct 2024. The other three groups rose 0.6% to 2.8%. Past growth is similar across the four yield groups (50% to 59%), so there is no strong trade-off between yield and appreciation; if anything, higher-yield metros did better recently.
WITH yield_groups AS (
    SELECT z.zillow_rent_to_value,
           c.home_value_growth_pct,
           z.zhvi_recent_growth_pct,
           NTILE(4) OVER (ORDER BY z.zillow_rent_to_value) AS yield_group_number      -- 1 = lowest yield, 4 = highest
    FROM census_metros AS c
    JOIN zillow_metros AS z ON z.zillow_name = c.zillow_name
)
SELECT yield_group_number,
       CASE yield_group_number WHEN 1 THEN 'Lowest yield' WHEN 2 THEN 'Lower-middle yield'
                               WHEN 3 THEN 'Upper-middle yield' ELSE 'Highest yield' END AS yield_group,
       COUNT(*)                                  AS n_metros,
       ROUND(AVG(zillow_rent_to_value), 2)       AS avg_yield_pct,
       ROUND(AVG(home_value_growth_pct), 1)      AS avg_past_growth_pct,
       ROUND(AVG(zhvi_recent_growth_pct), 1)     AS avg_growth_since_oct_2024_pct
FROM yield_groups
GROUP BY yield_group_number
ORDER BY yield_group_number;

-- Query 12: Subquery in WHERE: high-yield metros whose prices are still rising
-- Uses: SUBQUERY (scalar and IN), JOIN
-- What: Metros whose current yield is above the average of the 52 large metros AND whose prices rose since Oct 2024.
-- How:  A scalar subquery computes the average yield of only the 52 large metros (found with a second IN subquery); the outer query keeps metros above it with positive growth.
-- Why:  These are the candidates that offer cash flow without a falling market: a candidate list for the cash-flow strategy.
-- Finding: 20 metros combine above-average yield (above 5.50%) with rising prices. They are mostly Midwest and Northeast metros: Pittsburgh, Chicago, Detroit, Cleveland and Oklahoma City have the highest yields. This is the candidate list for a cash-flow strategy.
SELECT c.main_city || ', ' || c.main_state AS metro,
       c.region,
       ROUND(z.zillow_rent_to_value, 2)    AS yield_pct,
       ROUND(z.zhvi_recent_growth_pct, 1)  AS growth_since_oct_2024_pct
FROM census_metros AS c
JOIN zillow_metros AS z ON z.zillow_name = c.zillow_name
WHERE z.zillow_rent_to_value > (SELECT AVG(zillow_rent_to_value)                      -- average of the 52 large metros only
                                FROM zillow_metros
                                WHERE zillow_name IN (SELECT zillow_name FROM census_metros))
  AND z.zhvi_recent_growth_pct > 0
ORDER BY z.zillow_rent_to_value DESC;

-- Query 13: Subquery in FROM: who beats their regional peers on yield?
-- Uses: SUBQUERY (derived table), JOIN
-- What: Each metro's yield compared with the average of its own region, showing the 10 biggest positive gaps.
-- How:  A derived table computes the average yield per region; the outer query joins each metro to its region's average and subtracts.
-- Why:  A 6% yield in the Midwest is ordinary, but a 6% yield in the West is exceptional. Comparing with regional peers removes the regional price level.
-- Finding: Pittsburgh out-yields its Northeast peers by 1.88 points, Chicago its Midwest peers by 1.11 and Memphis its South peers by 1.10. In the West, Tucson (+1.15) and Riverside (+1.02) stand out, but even they yield only about 5.2% to 5.4% in absolute terms.
SELECT c.main_city || ', ' || c.main_state AS metro,
       c.region,
       ROUND(z.zillow_rent_to_value, 2)                          AS yield_pct,
       ROUND(r.avg_region_yield, 2)                              AS region_avg_yield_pct,
       ROUND(z.zillow_rent_to_value - r.avg_region_yield, 2)     AS gap_vs_region
FROM census_metros AS c
JOIN zillow_metros AS z ON z.zillow_name = c.zillow_name
JOIN (SELECT c2.region, AVG(z2.zillow_rent_to_value) AS avg_region_yield     -- derived table: one row per region
      FROM census_metros AS c2
      JOIN zillow_metros AS z2 ON z2.zillow_name = c2.zillow_name
      GROUP BY c2.region) AS r ON r.region = c.region
ORDER BY gap_vs_region DESC
LIMIT 10;

-- Query 14: Subquery with IN + group by: 'contrarian' metros rising while their region falls
-- Uses: SUBQUERY (IN), GROUP BY, HAVING
-- What: Metros with positive price growth since Oct 2024 that sit in a region whose average growth is negative.
-- How:  The IN subquery returns the regions with AVG(growth) < 0 (GROUP BY region + HAVING); the outer query keeps rising metros in those regions.
-- Why:  Places where local conditions beat the regional trend are worth a closer look, and they test whether region alone explains the correction.
-- Finding: Eight metros in falling regions (the South and West) still rose: Louisville (+5.0%), Virginia Beach (+4.6%), Richmond (+3.9%), Birmingham (+2.7%) and Salt Lake City (+2.7%) lead. Region alone does not explain the correction; local conditions matter, which fits Model B's use of price-to-income.
SELECT c.main_city || ', ' || c.main_state AS metro,
       c.region,
       ROUND(z.zhvi_recent_growth_pct, 1) AS growth_since_oct_2024_pct,
       ROUND(z.zillow_rent_to_value, 2)   AS yield_pct
FROM census_metros AS c
JOIN zillow_metros AS z ON z.zillow_name = c.zillow_name
WHERE z.zhvi_recent_growth_pct > 0
  AND c.region IN (SELECT c2.region
                   FROM census_metros AS c2
                   JOIN zillow_metros AS z2 ON z2.zillow_name = c2.zillow_name
                   GROUP BY c2.region
                   HAVING AVG(z2.zhvi_recent_growth_pct) < 0)
ORDER BY z.zhvi_recent_growth_pct DESC;
