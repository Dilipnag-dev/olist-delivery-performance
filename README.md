# E-commerce Delivery Performance Analysis

**Why do orders arrive late, what does it do to customers, and what should be fixed first?**

An end-to-end data project on **96,203 real delivered orders** from Olist, a Brazilian marketplace (Jan 2017 to Aug 2018): Python ETL, a SQL Server star schema, statistical analysis and a 4-page Power BI report.

![Executive overview](docs/images/page1_executive_overview.png)
*Layout preview drawn in Python from the project data.*

## Key findings

| Finding | Evidence |
|---|---|
| Late orders ruin reviews | Bad reviews (1 to 2 stars): **62.4%** when late, **9.2%** when on time. That is 6.7x the risk (95% CI 6.6 to 6.9) |
| The tipping point is about 4 days | Average review falls from 3.3 (1 to 3 days late) to **2.1** (4 to 7 days late) |
| The carrier stage is the main problem | In **77.7%** of late orders the seller dispatched on time |
| Distance is not the explanation for Rio | Sao Paulo to Rio is shorter than Sao Paulo to Minas Gerais (441 vs 495 km) but late **14.2%** vs 5.3% of the time |
| Lateness comes in waves | Nov 2017, Feb 2018 and Mar 2018 had 22% of orders but **48%** of late orders |

## Recommendations
1. **Fix the Sao Paulo to Rio lane first.** Matching the Minas Gerais late rate would mean about 720 fewer late orders, 11% of the total.
2. **Plan carrier capacity before known peaks.**
3. **Contact customers before day 4 of a delay,** and test whether it protects the review score.
4. **Coach a short list of sellers.** 50 of 2,935 sellers cause 44% of seller-side delays.

## How it works

```mermaid
flowchart LR
  A[8 CSV files<br/>1.4M rows] --> B[Python ETL<br/>clean + 13 quality checks]
  B --> C[(SQL Server<br/>staging)]
  C --> D[(Star schema<br/>stored procedure)]
  D --> E[Reporting views]
  E --> F[Power BI<br/>4 pages, 32 measures]
  B --> G[Jupyter<br/>statistics]
```

| Layer | Tools |
|---|---|
| Extract, clean, test | Python, Pandas, NumPy, pytest, GitHub Actions |
| Warehouse | SQL Server, T-SQL, star schema (4 dimensions, 2 facts), stored procedures, load log |
| Analysis | SQL (CTEs, window functions), SciPy, statsmodels, Seaborn |
| Reporting | Power BI, DAX, Power Query |

## Two data problems found and solved
- **Broken zip codes.** Some files had lost the leading zero (`1310` instead of `01310`), which silently removed the distance for half of all orders. Codes are now padded, and a quality check stops the pipeline if it happens again.
- **Impossible timestamps.** 1.4% of orders have a missing or out-of-order stage time, such as a handover before approval. Their stage times are left blank instead of guessed.

## Run it
See **[SETUP_GUIDE.md](SETUP_GUIDE.md)** for every step. Short version:

```
pip install -r requirements.txt
python src/pipeline.py --skip-sql     # files only
python src/pipeline.py                # files + SQL Server (run sql/01 to 04 first)
```

## Folders
```
src/         ETL pipeline           sql/        warehouse and analysis scripts
notebooks/   statistics and charts  powerbi/    Power BI project, DAX, theme
tests/       business-rule tests    docs/       images, data dictionary
```

## Limits
- The data is observational: it shows strong links, not proof of cause.
- "Carrier" means the seller dispatched on time and the order was still late, so it also includes promises that were too short.
- "Late order value" (R$ 985,618) is revenue attached to a poor experience, not revenue lost.
- For the 1.3% of orders with several sellers, the most expensive item decides the seller.
- The data ends in 2018.

**Data source:** [Olist public dataset](https://github.com/olist/work-at-olist-data). The data is downloaded by the pipeline and not stored in this repository.
