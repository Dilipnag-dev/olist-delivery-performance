# Setup guide: what to open, what to paste, what you should see

Follow the steps in order. You need a **Windows** computer.

## Which file goes where

| File or folder | Open it in | What you do |
|---|---|---|
| `sql/01` to `sql/04` | **SSMS** | Open, press **F5** |
| `src/pipeline.py` | **Command Prompt** | Run one command |
| `sql/05` to `sql/07` | **SSMS** | Open, press **F5** |
| `notebooks/01_delivery_analysis.ipynb` | **Jupyter** | Run > Run All Cells |
| `powerbi/OlistDelivery.pbip` | **Power BI Desktop** | Double-click, then Refresh |
| `powerbi/DAX_MEASURES.md` | Any text editor | Read only. The measures are already in the report |
| Whole folder | **GitHub** | Upload with the commands in Step 7 |

---

## Step 1. Install the free tools (once)
1. **Python 3.11 or newer** from python.org. On the first screen, tick **Add python.exe to PATH**.
2. **SQL Server Express** from Microsoft. Choose **Basic**.
3. **SSMS** (SQL Server Management Studio) from Microsoft.
4. **Power BI Desktop** from the Microsoft Store.
5. **Git** from git-scm.com. Keep the default options.

## Step 2. Put the folder in place
1. Right-click the zip file > **Extract All** > type `C:\Projects`.
2. You should now have `C:\Projects\olist-delivery-performance`.

Do not use OneDrive or Desktop. Long or synced paths can break Power BI projects.

## Step 3. Install the Python packages
Press the Windows key, type `cmd`, press Enter. Paste these lines one at a time:

```
cd C:\Projects\olist-delivery-performance
pip install -r requirements.txt
python src/pipeline.py --skip-sql
```

**You should see:** the files download, then 13 checks that all say **PASS**, then `SQL Server steps skipped.`

## Step 4. Create the database in SSMS
1. Open SSMS. Note the **Server name** in the connect window. It is usually `localhost\SQLEXPRESS`.
2. Authentication: **Windows Authentication**. Tick **Trust server certificate**. Click **Connect**.
3. **File > Open > File**, go to the `sql` folder, open `01_create_database.sql`, press **F5**.
4. Do the same for `02`, `03` and `04`, in that order.

**You should see:** `Commands completed successfully` each time. The tables are still empty.

## Step 5. Load the data
1. Was your Server name something other than `localhost\SQLEXPRESS`? Open `src\config.py` in Notepad, change the `SERVER` line and save.
2. In the Command Prompt from Step 3, paste:

```
python src/pipeline.py
```

**You should see** these row counts at the end:

| Table | Rows |
|---|---|
| dw.dim_date | 1,096 |
| dw.dim_customer | 99,441 |
| dw.dim_seller | 3,095 |
| dw.dim_product | 32,951 |
| dw.fact_order_item | 112,650 |
| dw.fact_delivery | 96,470 |

3. Back in SSMS, open `05_data_quality_checks.sql` and press **F5**. All 7 rows should say **PASS**.
4. Open `06_analysis_queries.sql`. Select one question at a time and press **F5**. Read each answer, because interviewers ask about these.
5. Open `07_seller_scorecard_procedure.sql` and press **F5**.

`fact_delivery` has 96,470 rows but Power BI shows 96,203. That is correct: the report leaves out 267 orders from 2016.

## Step 6. Open the Power BI report
1. Go to the `powerbi` folder and double-click **`OlistDelivery.pbip`**.
2. The report opens with empty charts. That is normal: the project stores the design, not the data.
3. Server name different? **Home > Transform data > Edit parameters** and change `ServerName`.
4. Click **Home > Refresh**. If asked to sign in, choose **Windows > Use my current credentials > Connect**. If it warns about encryption, click **OK**.
5. Compare page 1 with this table, with both slicers on **All**:

| Card | Expected |
|---|---|
| Delivered Orders | 96,203 |
| On-Time % | 93.2% |
| Avg Delivery Days | 12.5 |
| Avg Review | 4.16 |
| Late Order Value | R$ 985,618 |

6. Compare every page with the pictures in `docs/images`.
7. On page 2, click **+** in the tree and choose **Delay Cause**, then **Customer State**.
8. **File > Save as** > choose **.pbix**, and save it as `OlistDelivery.pbix` in the `powerbi` folder. This is the single file you can send to people.
9. Take a screenshot of each page and save it over the matching picture in `docs/images`, keeping the same file name. Then delete the "Layout preview" line from `README.md`.

### If the .pbip file does not open
1. Update Power BI Desktop and try again.
2. Still failing? Go to **File > Options and settings > Options > Preview features**. Tick any option about **Power BI Project**, **TMDL** or **PBIR**, then restart.
3. Still failing? Build it by hand:
   - **Home > SQL Server**, enter your server and `OlistDelivery`, and load the five `rpt` views.
   - In **Model view**, connect `fact_delivery` to the four `dim_` tables.
   - **View > Themes > Browse for themes** and choose `DeliveryTheme.json`.
   - **Home > New measure** and paste each measure from `DAX_MEASURES.md`. Change the table and column names to match yours, because the project uses friendlier names (`Delivery[Is Late]` is `fact_delivery[is_late]`).
   - Copy the pages from the pictures in `docs/images`.

## Step 7. Put it on GitHub
1. On github.com click **New repository**. Name it `olist-delivery-performance`, choose **Public**, do not add a README, click **Create**.
2. In the Command Prompt, paste these lines. Change `YOUR-USERNAME` first:

```
cd C:\Projects\olist-delivery-performance
git init
git add .
git commit -m "E-commerce delivery performance analysis"
git branch -M main
git remote add origin https://github.com/YOUR-USERNAME/olist-delivery-performance.git
git push -u origin main
```

3. Open the **Actions** tab. A green tick means the automatic tests passed.

First time using Git? It may ask for your name and email. Paste these with your own details, then run the commit line again:

```
git config --global user.name "Your Name"
git config --global user.email "you@example.com"
```

Use the commands, not GitHub's drag-and-drop upload. Drag-and-drop ignores `.gitignore` and would try to upload the large data files.

## Step 8. Run the notebook
```
cd C:\Projects\olist-delivery-performance
jupyter notebook
```
A browser opens. Click `notebooks`, open `01_delivery_analysis.ipynb`, then **Run > Run All Cells**.

---

## Common errors

| Message | Fix |
|---|---|
| `python is not recognized` | Reinstall Python and tick **Add python.exe to PATH** |
| `No SQL Server ODBC driver found` | Install **ODBC Driver 18 for SQL Server** from Microsoft |
| `Cannot open database "OlistDelivery"` | Run `sql/01` to `sql/04` first |
| `Login timeout` or `server was not found` | Wrong `SERVER` in `src/config.py`. Copy the Server name from SSMS |
| `expected ... rows, found ...` | A download broke. Delete that file in `data/raw` and run again |
| Power BI charts stay empty | Run Step 5, then click **Refresh** |
