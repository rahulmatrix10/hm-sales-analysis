# H&M Sales Analysis: Why Did Sales Fall?

**Tools:** Python (sampling) · Power Query · Excel (PivotTables and dashboard) · MySQL · Tableau

I analysed real H&M sales data to answer one business question: **sales dropped in the second year, so what changed, and what should the business do first?**

This is a practice project built on public data. I am not connected to H&M, and the data is not H&M's current business data.

---

## The business question

> How did sales change between Year 1 and Year 2, what drove the change, and what should we look at first?

- **Year 1:** 20 Sep 2018 to 19 Sep 2019
- **Year 2:** 20 Sep 2019 to 19 Sep 2020
- The last 3 days in the data (20 to 22 Sep 2020) are left out so that both years are the same length.
- There is no order ID in the data, so I define **one order = one customer on one day**.

---

## What I found

**Sales fell 9.5%** (Sales Value Index 28,859 to 26,130).

| Driver | Year 1 | Year 2 | Change |
|---|---|---|---|
| Buyers | 62,496 | 61,846 | -1.0% |
| Orders per buyer | 4.64 | 4.40 | -5.3% |
| Items per order | 3.61 | 3.41 | -5.7% |
| Price per item | 0.0275 | 0.0282 | +2.5% |
| **Sales index** | **28,859** | **26,130** | **-9.5%** |

1. **It was not a customer-count problem.** Almost the same number of people bought. Each customer shopped about 5% less often and bought about 6% fewer items per visit.
2. **Loyal customers cut back.** Customers who bought in both years (39,700) spent 11.8% less. New customers (about 22,100) roughly replaced the ones who left (about 22,800).
3. **Tops and trousers drove most of the drop.** Upper-body and lower-body garments made up about 76% of the fall. Swimwear (-20%) and shoes (-25%) fell fastest but are small. Underwear and nightwear grew about 7%.
4. **Both channels fell.** Channel 1 fell 18.7% and Channel 2 fell 6.3%.
5. **Ages 30 to 59 made up about 83% of the drop** (each group fell 13 to 16%). Ages 20 to 29, the biggest group, fell only 4.9%.
6. **A small group of customers carries the business.** The top 10% of customers give 51% of sales, and the top 30% give about 80%.
7. **The slide started early.** Every month from January to July 2020 was 9 to 21% below the same month in 2019, and January and February were already lower, before March 2020. The data cannot show why, so this is a question to investigate, not an answer.

## What I would recommend

1. Run a win-back or loyalty campaign for existing customers aged 30 to 59, because they are where the drop is.
2. Review the tops and trousers range: assortment, availability and pricing.
3. Find out why Channel 1 fell so much more than Channel 2.
4. Keep growing the 20 to 29 and under-20 groups, which held up best.

---

## The data

Source: the [H&M Personalized Fashion Recommendations](https://www.kaggle.com/competitions/h-and-m-personalized-fashion-recommendations) dataset on Kaggle. The data files are **not** included in this repository (they are too large, and are available from Kaggle under its terms).

| Table | Rows in the original | What it holds |
|---|---|---|
| `transactions` | about 31 million (3.3 GB file) | one row per item bought: date, customer, article, price, channel |
| `customers` | 1,371,980 | age, club status, fashion-news setting, postal code |
| `articles` | 105,542 | product name, type, group, colour, department |

**Important:** prices in this dataset are scaled by H&M, not real currency. So I call the measure the **Sales Value Index**. There is also no cost or profit data, so this project does not analyse profit.

---

## How I handled a very large dataset

The full sales file is about 3.3 GB, and Excel can only hold 1,048,576 rows in a sheet. I did not want to sample carelessly, so I:

1. Wrote a short Python script (`python/sample_data.py`) that reads the sales file in chunks of 500,000 rows, so it never needs all the data in memory.
2. Kept **1 in 16 customers** (those whose ID ends in "0") **and every purchase they made**. Keeping the full history of each customer matters, because the analysis is about how customer behaviour changed over time.
3. Result: **85,405 customers and 1,981,580 sales rows**, which still covers the full two years.

All findings are about this sample. The sample is large, but results should be read as "in the sample", not as exact company figures.

---

## What I did, step by step

**1. Power Query (cleaning and checking)**
- `articles`: kept the 13 useful columns out of 25, trimmed and cleaned text, removed duplicate article IDs. Result: 0 errors, 0 empty values.
- `customers`: trimmed and cleaned text, set `FN`, `Active` and `age` as whole numbers. Blank `FN` and `Active` mean the customer did not sign up, so I set them to 0 (this is my assumption). Blank club status and news frequency became "Unknown". Blank ages were left blank, because guessing ages would add false data.
- `transactions`: profiled all 5 columns. 100% valid with no errors, so no cleaning was needed.
- Kept `article_id` and `customer_id` as **text**, so the leading zeros in article IDs are not lost.

**2. MySQL (loading, checking and analysis)**
- Created a database and three tables with the right data types.
- Loaded the cleaned files and checked: correct row counts, **0 sales rows without a matching customer or article**, correct date range.
- Wrote the analysis queries in `sql/hm_analysis.sql`. They use joins, `CASE` statements, CTEs, views and window functions (`NTILE`), and cover trend, year-on-year drivers, product, channel, age, customer retention, customer concentration and top products.
- Built a small summary table (12,581 rows) for Excel and Tableau.

**3. Excel**
- Loaded the summary table with Power Query.
- Built PivotTables for monthly trend, product, channel, age and KPIs, with slicers.
- Added a driver table (buyers, orders, items, price) from the SQL results.
- Built a one-page dashboard with KPI cards and four charts.

**4. Tableau**
- Built the same story as an interactive dashboard: KPI cards, monthly trend, product, channel and age views.

---

## Dashboards

**Excel dashboard**

![Excel dashboard](screenshots/HM_Excel_Dashboard.png)

**Tableau dashboard**

![Tableau dashboard](screenshots/HM_Tableau_Dashboard.png)

---

## Problems I faced and how I solved them

| Problem | What happened | How I solved it |
|---|---|---|
| Data too big for Excel | 31 million sales rows and 1.37 million customers, but a sheet holds about 1 million rows | Sampled 1 in 16 customers with all their purchases, using Python in chunks |
| Lost leading zeros | Article IDs like `0108775015` can become `108775015` if opened as numbers | Kept IDs as text everywhere, stored them as `CHAR(10)` in MySQL, and never re-opened the CSVs in Excel |
| Wrong automatic data types | Power Query guessed types incorrectly | Removed the automatic "Changed Type" step and set each type by hand |
| MySQL would not load files | MySQL only reads files from one allowed folder (`secure_file_priv`) | Copied the files to MySQL's `Uploads` folder and used `LOAD DATA INFILE` |
| Row-ending errors on load | Windows CSV files end each line with an extra hidden character, which caused "data too long" and "incorrect integer" errors | Set the correct line ending and trimmed the last column |
| Workbench "lost connection" (error 2013) | One query over 2 million rows ran longer than Workbench waits | Split the summary build into 25 small monthly queries that each finish in seconds |
| Data loaded twice, then three times | Re-running a slow load after the error doubled the rows (3.96 million, then 5.94 million) | Caught it with a row-count check, emptied the table and loaded it once. Lesson: always verify counts before re-running a load |
| A table was emptied by accident | A `TRUNCATE` line saved in a script tab ran with the rest of the script | Reloaded the table from the clean file. Lesson: keep destructive commands commented out or in separate tabs |
| Incomplete Excel export | The result grid exported only about 100 rows instead of 12,581 | Used the Table Data Export Wizard, then checked that the totals matched SQL |
| Dashboard numbers did not agree | A slicer filter was left on, so the cards showed -14.6% while the headline said -9.5% | Cleared the filters and re-checked every number against the SQL results |
| Some measures cannot be added up | Buyers and orders cannot be summed across categories, because one customer appears in many | Calculated them in SQL for the whole period and put them in a separate driver table |

---

## What I achieved

- Took a 3.3 GB real-world dataset and made it workable with a clear, defended sampling method.
- Built a repeatable pipeline: Python → Power Query → MySQL → Excel and Tableau.
- Checked the data at every stage, and reconciled totals across SQL, Excel and Tableau (they all give 28,859 and 26,130).
- Went beyond "sales fell" to a root cause: **frequency and basket size, not customer count**.
- Turned the analysis into recommendations, with the limits of the data stated honestly.

**Skills shown:** SQL (joins, CTEs, views, window functions, data validation), Power Query, Excel PivotTables and slicers, Tableau dashboards, Python basics, data cleaning, root cause analysis, dashboard design and data storytelling.

---

## Limits of this analysis

- It is a **1-in-16 customer sample**, not the whole customer base.
- Prices are **scaled**, so the numbers are an index, not money.
- There is **no cost or profit data**.
- The two sales channels are **not labelled** in the dataset, so I call them Channel 1 and Channel 2 and do not guess what they mean.
- The data shows **what** changed, not **why**. Reasons such as pricing, stock or events need other data.
- Some "new" customers in Year 2 may be returning customers who simply did not buy in Year 1.

---

## Repository structure

```
hm-sales-analysis/
├── README.md
├── sql/
│   └── hm_analysis.sql        # full script: tables, load, checks, analysis
├── python/
│   └── sample_data.py         # creates the 1-in-16 customer sample
├── excel/
│   └── HM_Excel_Dashboard.xlsx
├── tableau/
│   └── HM_Tableau_Dashboard.twbx
├── data/
│   └── hm_sales_summary.csv   # small summary table (12,581 rows)
└── screenshots/
    ├── excel_dashboard.png
    └── tableau_dashboard.png
```

## How to run it yourself

1. Download the three files from the Kaggle page above.
2. Run `python/sample_data.py` (change the folder path at the top first).
3. Open `sql/hm_analysis.sql` in MySQL Workbench and run it section by section.
4. Open the Excel and Tableau files to see the dashboards.

---

## About me

**Rahul Ballidav**, aspiring data analyst, Bangalore
GitHub:  [View the live dashboard on Tableau Public](https://public.tableau.com/app/profile/rahul.ballidav/viz/Book1_17978456405920/Dashboard)  [github.com/rahulmatrix10](https://github.com/rahulmatrix10) · LinkedIn: [linkedin.com/in/rahulballidav07](https://www.linkedin.com/in/rahulballidav07)

I built this project with guidance from an AI assistant (Claude). I ran every query, checked every number and built every file myself.
