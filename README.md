# Maintenance Dashboard

I built this to track reactive maintenance tickets. The CRM exports a CSV of tickets twice a month, and I wanted a proper SQL Server warehouse behind it instead of a pile of spreadsheets, plus a Power BI report that reads straight from the local server.

<img width="1311" height="759" alt="Dashboard screenshot" src="https://github.com/user-attachments/assets/a6780136-bb24-4447-81a1-6dbffc7ee9c6" />
Project diagram 
<img width="1386" height="812" alt="image" src="https://github.com/user-attachments/assets/91d96209-e697-4aec-ae07-a8add14595d4" />


## How it fits together

```
CSV exports  ──►  bronze  ──►  silver  ──►  gold  ──►  pbi views  ──►  Power BI
(C:\MaintenanceData\)  raw       cleaned      star       one view per
                                 one row      schema     table
                                 per ticket
```

- **bronze** keeps every CSV row exactly as it came in, tagged with the file it came from. A file only ever gets loaded once.
- **silver** is the cleaned version: trimmed text, consistent casing, real dates and numbers, and one row per ticket number (the newest status wins, upserted with `MERGE`).
- **gold** is a star schema: `fact_maintenance_ticket` plus dimensions for date, category, location, status, priority, channel, contractor, supervisor, technician and tenant.
- **etl** holds the load procedures and two log tables (`file_load` and `run_log`) so I can see what ran and what failed.
- **pbi** is a set of views. Power BI only reads these, so I can change the warehouse without breaking the report.

## What's in the repo

```
sql/
  00_create_database.sql     database, schemas, log tables
  01_bronze.sql              raw tables + usp_load_bronze
  02_silver.sql              clean ticket table + usp_load_silver
  03_gold.sql                star schema + usp_load_gold
  04_monthly_refresh.sql     usp_monthly_refresh, runs the three loads in order
  HOW_TO_RUN.md              setup steps and troubleshooting
powerbi/
  01_powerbi_views.sql       the pbi.vw_* views
  02_measures_reference.dax  the DAX measures, for reference
  Maintenance Dashboard.pbip Power BI project, open this one
```

The raw CSVs aren't in the repo. They contain tenant names and phone numbers, so `.gitignore` keeps them out.

## You'll need

- SQL Server 2017 or newer. Express or Developer edition is fine, both are free. Mine runs as `.\SQLEXPRESS`.
- SQL Server Management Studio
- Power BI Desktop

## First run

1. Copy the CSV files to a normal folder SQL Server can read, e.g. `C:\MaintenanceData\`.
2. In SSMS run `sql/00` through `sql/04` in order, then `powerbi/01_powerbi_views.sql`.
3. Load everything:
   ```sql
   EXEC MaintenanceDW.etl.usp_monthly_refresh @folder = N'C:\MaintenanceData\';
   ```
4. Open `powerbi/Maintenance Dashboard.pbip`. If your server isn't `.\SQLEXPRESS`, change the `SqlServer` parameter (Transform data > Edit parameters) and hit Refresh.

## Each month

Drop the new export into `C:\MaintenanceData\` under a new file name, run the same `EXEC` line, check that every step says OK, then refresh Power BI. Files that were already loaded get skipped, so running it twice does no harm.


More detail is in [sql/HOW_TO_RUN.md](sql/HOW_TO_RUN.md).
