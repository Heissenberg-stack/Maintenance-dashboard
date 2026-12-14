/* =====================================================================
   04_monthly_refresh.sql
   The one procedure you run each month:

       EXEC etl.usp_monthly_refresh @folder = N'C:\MaintenanceData\';

   It runs the three layer loads in order, logging every step to
   etl.run_log under one run_id:
       1. etl.usp_load_bronze  - BULK INSERT any CSV in @folder not loaded before
       2. etl.usp_load_silver  - clean/standardize, keep latest row per ticket,
                                 MERGE (upsert) into silver by ticket number
       3. etl.usp_load_gold    - MERGE dimensions, refresh the fact table
   If any step fails, the error is logged as FAILED and re-raised, and later
   steps do not run. Files already loaded are never loaded twice, so it is
   safe to run again after fixing a problem.

   Needs 00-03 scripts run first. Safe to re-run this script (CREATE OR ALTER).
   ===================================================================== */
USE MaintenanceDW;
GO

/* Small helper so every step logs the same way. */
CREATE OR ALTER PROCEDURE etl.usp_log_step
    @run_id        UNIQUEIDENTIFIER,
    @step_name     NVARCHAR(100),
    @status        NVARCHAR(20),
    @rows_affected INT            = NULL,
    @message       NVARCHAR(4000) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO etl.run_log (run_id, step_name, status, rows_affected, message)
    VALUES (@run_id, @step_name, @status, @rows_affected, @message);
END
GO

CREATE OR ALTER PROCEDURE etl.usp_monthly_refresh
    @folder NVARCHAR(400)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @run_id   UNIQUEIDENTIFIER = NEWID(),
            @step     NVARCHAR(100),
            @rows     INT,
            @msg      NVARCHAR(4000),
            @batch_before INT = ISNULL((SELECT MAX(batch_id) FROM etl.file_load), 0),
            @started  DATETIME2(0) = SYSDATETIME();

    EXEC etl.usp_log_step @run_id, N'monthly_refresh', N'STARTED', NULL, @folder;

    BEGIN TRY
        /* ---- 1. Bronze ------------------------------------------------ */
        SET @step = N'bronze';
        EXEC etl.usp_log_step @run_id, @step, N'STARTED';
        EXEC etl.usp_load_bronze @folder = @folder;

        SELECT @rows = ISNULL(SUM(rows_loaded), 0),
               @msg  = CONCAT(COUNT(*), N' new file(s): ',
                              ISNULL(STRING_AGG(CONVERT(NVARCHAR(MAX), file_name), N', '), N'none'))
        FROM etl.file_load
        WHERE batch_id > @batch_before;
        EXEC etl.usp_log_step @run_id, @step, N'OK', @rows, @msg;

        /* ---- 2. Silver ------------------------------------------------ */
        SET @step = N'silver';
        EXEC etl.usp_log_step @run_id, @step, N'STARTED';
        EXEC etl.usp_load_silver;

        SELECT @rows = COUNT(*) FROM silver.maintenance_ticket;
        EXEC etl.usp_log_step @run_id, @step, N'OK', @rows, N'rows_affected = total tickets in silver after upsert';

        /* ---- 3. Gold -------------------------------------------------- */
        SET @step = N'gold';
        EXEC etl.usp_log_step @run_id, @step, N'STARTED';
        EXEC etl.usp_load_gold;

        SELECT @rows = COUNT(*) FROM gold.fact_maintenance_ticket;
        EXEC etl.usp_log_step @run_id, @step, N'OK', @rows, N'rows_affected = total rows in gold fact';

        SET @msg = CONCAT(N'Finished in ', DATEDIFF(SECOND, @started, SYSDATETIME()), N' s');
        EXEC etl.usp_log_step @run_id, N'monthly_refresh', N'OK', NULL, @msg;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SET @msg = CONCAT(N'Error ', ERROR_NUMBER(), N' at line ', ERROR_LINE(),
                          N' in ', ISNULL(ERROR_PROCEDURE(), N'?'), N': ', ERROR_MESSAGE());
        EXEC etl.usp_log_step @run_id, @step, N'FAILED', NULL, @msg;
        EXEC etl.usp_log_step @run_id, N'monthly_refresh', N'FAILED', NULL, @msg;
        THROW;
    END CATCH;

    /* Summary shown in SSMS after a successful run. */
    SELECT step_name, status, rows_affected, message, logged_at
    FROM etl.run_log
    WHERE run_id = @run_id AND status <> N'STARTED'
    ORDER BY log_id;

    SELECT MIN(created_date) AS first_ticket_date,
           MAX(created_date) AS last_ticket_date,
           COUNT(*)          AS tickets_in_silver
    FROM silver.maintenance_ticket;
END
GO
