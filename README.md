# Where should a small residential investor look first?

Final project for BUS 32120, Data Analysis with Python and SQL. Census ACS data plus Zillow ZHVI/ZORI data, 14 SQL queries, and three models on 52 large U.S. metros.

**Target audience:** an individual investor or small firm buying residential rental property who must choose which metros to research first.

## Files
| File | What it is |
|---|---|
| `final_housing_investment.ipynb` | The full report: introduction, data quality, EDA, feature engineering, models, conclusion |
| `final_sql_queries.ipynb` | Only the 14 SQL queries, each with what / how / why comments and a finding |
| `final_sql_queries.sql` | The same 14 queries as a plain SQL script (SQLite) |
| `presentation/final_deck.pdf` | Slides for the in-class presentation |
| `data/` | Cached Census downloads, Zillow CSVs, `housing.sqlite`, and saved results |

## Run it
1. `pip install pandas numpy matplotlib seaborn statsmodels scikit-learn requests nbformat jupyter`
2. Open `final_housing_investment.ipynb` and run all cells. It reads the cached files in `data/`, so no API key is needed (this version makes no API calls).
3. The notebook creates `data/housing.sqlite`; `final_sql_queries.ipynb` then runs against it.

## Data sources
- U.S. Census Bureau, American Community Survey 5-year estimates (2015-2019 and 2020-2024), metropolitan areas.
- Zillow Research public data: Home Value Index (ZHVI) and Observed Rent Index (ZORI), metro level, through October 2026. https://www.zillow.com/research/data/

## Method in one paragraph
Census yield (annual rent / home value), price-to-income and growth rates are built for the 52 metros with 1M+ people in both periods. Zillow adds current yield and a forward period (Oct 2024 to Oct 2026). SQL joins, window functions, grouping and subqueries check data quality and answer regional and time questions. Model A (OLS) explains 2015-2024 price growth, Model B (OLS, train/test, cross-validation) predicts price growth after Oct 2024, and Model C (logistic) predicts whether prices fall.
