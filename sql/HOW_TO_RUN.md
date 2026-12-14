# How to run the monthly maintenance refresh

## One-time setup

1. Use SQL Server 2017 or later (the free Developer or Express edition is fine). The load uses `BULK INSERT ... FORMAT = 'CSV'`, which older versions do not have.
2. Make a plain folder that SQL Server can read, for example `C:\MaintenanceData\`, and copy all the ticket CSVs into it.
   Don't point it at a OneDrive folder. The SQL Server service runs under its own Windows account and usually can't read OneDrive, so you get "Operating system error 5 (Access is denied)". Online-only OneDrive files fail too.
3. In SQL Server Management Studio (SSMS), open and run these scripts in order, connected as an admin (the file listing uses `xp_dirtree`, which needs sysadmin):
   `00_create_database.sql`, `01_bronze.sql`, `02_silver.sql`, `03_gold.sql`, `04_monthly_refresh.sql`.
   Each one can be run again safely.
4. Do the first full load, which loads every CSV in the folder:
   ```sql
   EXEC MaintenanceDW.etl.usp_monthly_refresh @folder = N'C:\MaintenanceData\';
   ```

## Every month

1. Save the new export (or both half-month exports) into `C:\MaintenanceData\`, with a new file name each time, for example `Maintenance_Nov 1_2026.csv`.
2. In SSMS, run:
   ```sql
   EXEC MaintenanceDW.etl.usp_monthly_refresh @folder = N'C:\MaintenanceData\';
   ```
3. Check the two result grids. Every step should say OK, the bronze line names the new file(s), and `last_ticket_date` should be the end of the new month.
4. In Power BI, press Refresh (or let a scheduled refresh run).

## What the procedure does

| Step | Procedure | What happens |
|---|---|---|
| Bronze | `etl.usp_load_bronze` | Loads each CSV in the folder whose name is not yet in `etl.file_load`, raw and unchanged. A file is never loaded twice. |
| Silver | `etl.usp_load_silver` | Cleans and types the new rows ('#' and 'Not assigned' become blank, dates and times converted, location code split), keeps the newest row per ticket, then upserts by ticket number. Tickets that changed status since an earlier export are updated. An older export never overwrites a newer status. |
| Gold | `etl.usp_load_gold` | Adds new dimension members and rebuilds the fact table that Power BI reads. |

## Rules to know

- **Re-sending a corrected file:** the same file name is skipped. Give it a new name, for example add `_v2`.
- **If a run fails:** the error is saved in the log and shown in SSMS, and the steps after it don't run. The failed file is not marked as loaded, so fix the problem and run the same command again.
- **Missing period:** the 16 to 30 June 2026 file is not in the folder yet. Dropping it into the folder later and running the refresh fills the gap.

## Checking the log

```sql
-- Last 20 log lines
SELECT TOP 20 run_id, step_name, status, rows_affected, message, logged_at
FROM MaintenanceDW.etl.run_log ORDER BY log_id DESC;

-- Every file loaded so far
SELECT batch_id, file_name, rows_loaded, loaded_at, silver_done
FROM MaintenanceDW.etl.file_load ORDER BY batch_id;
```

## Testing

Before using it for real I ran it against the October export (`Maintenance_Oct 2_2026.csv`) and checked that:

- all 31,919 rows made it through bronze, silver and the gold fact table
- a second run skipped the file it had already loaded
- re-exported tickets with a newer status got updated (100 out of 100 in my test file)
- a row with an older status date didn't overwrite a newer one
- a new ticket was inserted
- a broken CSV was logged as FAILED and not marked as loaded
