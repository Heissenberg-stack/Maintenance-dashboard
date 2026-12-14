/* =====================================================================
   01_bronze.sql
   Bronze layer: raw copy of every CSV file, all columns as text,
   plus the file name and batch id it came from. Nothing is cleaned here.
   ===================================================================== */
USE MaintenanceDW;
GO

/* Landing table: exactly the 55 CSV columns, so BULK INSERT can map 1:1.
   Truncated before each file. */
IF OBJECT_ID(N'bronze.stg_ticket_file', N'U') IS NULL
CREATE TABLE bronze.stg_ticket_file (
    transaction_type           NVARCHAR(400) NULL,
    category_1                 NVARCHAR(400) NULL,
    category_2                 NVARCHAR(400) NULL,
    category_3                 NVARCHAR(400) NULL,
    category_4                 NVARCHAR(400) NULL,
    ticket_number              NVARCHAR(400) NULL,
    created_date               NVARCHAR(400) NULL,
    source_id                  NVARCHAR(400) NULL,
    app_name                   NVARCHAR(400) NULL,
    created_time               NVARCHAR(400) NULL,
    priority                   NVARCHAR(400) NULL,
    status                     NVARCHAR(400) NULL,
    assigned_to_bp             NVARCHAR(400) NULL,
    assigned_to_name           NVARCHAR(400) NULL,
    fm_supervisor_bp           NVARCHAR(400) NULL,
    fm_supervisor_name         NVARCHAR(400) NULL,
    courier_bp                 NVARCHAR(400) NULL,
    courier_name               NVARCHAR(400) NULL,
    tenant_bp                  NVARCHAR(400) NULL,
    tenant_name                NVARCHAR(400) NULL,
    default_service_prov       NVARCHAR(400) NULL,
    dsp_name                   NVARCHAR(400) NULL,
    department_responsible     NVARCHAR(400) NULL,
    department_name            NVARCHAR(400) NULL,
    crm_rating                 NVARCHAR(400) NULL,
    sp_rating                  NVARCHAR(400) NULL,
    reason_for_change          NVARCHAR(400) NULL,
    functional_location        NVARCHAR(400) NULL,
    caller_number              NVARCHAR(400) NULL,
    customer_number            NVARCHAR(400) NULL,
    contract_number            NVARCHAR(400) NULL,
    created_by                 NVARCHAR(400) NULL,
    status_date                NVARCHAR(400) NULL,
    status_time                NVARCHAR(400) NULL,
    customer_rating            NVARCHAR(400) NULL,
    completed_by               NVARCHAR(400) NULL,
    completion_date            NVARCHAR(400) NULL,
    completion_time            NVARCHAR(400) NULL,
    satisfaction_status_by     NVARCHAR(400) NULL,
    satisfaction_status_date   NVARCHAR(400) NULL,
    satisfaction_status_time   NVARCHAR(400) NULL,
    calls_last_1_year          NVARCHAR(400) NULL,
    calls_last_90_days         NVARCHAR(400) NULL,
    last_call_date             NVARCHAR(400) NULL,
    sms_feedback               NVARCHAR(400) NULL,
    sms_rating                 NVARCHAR(400) NULL,
    sms_rating_date            NVARCHAR(400) NULL,
    building                   NVARCHAR(400) NULL,
    last_notes                 NVARCHAR(4000) NULL,
    last_notes_created_by      NVARCHAR(400) NULL,
    last_notes_date            NVARCHAR(400) NULL,
    last_notes_time            NVARCHAR(400) NULL,
    problem_location           NVARCHAR(400) NULL,
    service_technician_name    NVARCHAR(400) NULL,
    mode_of_payment            NVARCHAR(400) NULL
);
GO

/* Bronze history: every row of every file ever loaded (append only). */
IF OBJECT_ID(N'bronze.maintenance_ticket_raw', N'U') IS NULL
CREATE TABLE bronze.maintenance_ticket_raw (
    raw_id      BIGINT IDENTITY(1,1) NOT NULL,
    batch_id    INT           NOT NULL,
    source_file NVARCHAR(260) NOT NULL,
    loaded_at   DATETIME2(0)  NOT NULL DEFAULT SYSDATETIME(),
    transaction_type           NVARCHAR(400) NULL,
    category_1                 NVARCHAR(400) NULL,
    category_2                 NVARCHAR(400) NULL,
    category_3                 NVARCHAR(400) NULL,
    category_4                 NVARCHAR(400) NULL,
    ticket_number              NVARCHAR(400) NULL,
    created_date               NVARCHAR(400) NULL,
    source_id                  NVARCHAR(400) NULL,
    app_name                   NVARCHAR(400) NULL,
    created_time               NVARCHAR(400) NULL,
    priority                   NVARCHAR(400) NULL,
    status                     NVARCHAR(400) NULL,
    assigned_to_bp             NVARCHAR(400) NULL,
    assigned_to_name           NVARCHAR(400) NULL,
    fm_supervisor_bp           NVARCHAR(400) NULL,
    fm_supervisor_name         NVARCHAR(400) NULL,
    courier_bp                 NVARCHAR(400) NULL,
    courier_name               NVARCHAR(400) NULL,
    tenant_bp                  NVARCHAR(400) NULL,
    tenant_name                NVARCHAR(400) NULL,
    default_service_prov       NVARCHAR(400) NULL,
    dsp_name                   NVARCHAR(400) NULL,
    department_responsible     NVARCHAR(400) NULL,
    department_name            NVARCHAR(400) NULL,
    crm_rating                 NVARCHAR(400) NULL,
    sp_rating                  NVARCHAR(400) NULL,
    reason_for_change          NVARCHAR(400) NULL,
    functional_location        NVARCHAR(400) NULL,
    caller_number              NVARCHAR(400) NULL,
    customer_number            NVARCHAR(400) NULL,
    contract_number            NVARCHAR(400) NULL,
    created_by                 NVARCHAR(400) NULL,
    status_date                NVARCHAR(400) NULL,
    status_time                NVARCHAR(400) NULL,
    customer_rating            NVARCHAR(400) NULL,
    completed_by               NVARCHAR(400) NULL,
    completion_date            NVARCHAR(400) NULL,
    completion_time            NVARCHAR(400) NULL,
    satisfaction_status_by     NVARCHAR(400) NULL,
    satisfaction_status_date   NVARCHAR(400) NULL,
    satisfaction_status_time   NVARCHAR(400) NULL,
    calls_last_1_year          NVARCHAR(400) NULL,
    calls_last_90_days         NVARCHAR(400) NULL,
    last_call_date             NVARCHAR(400) NULL,
    sms_feedback               NVARCHAR(400) NULL,
    sms_rating                 NVARCHAR(400) NULL,
    sms_rating_date            NVARCHAR(400) NULL,
    building                   NVARCHAR(400) NULL,
    last_notes                 NVARCHAR(4000) NULL,
    last_notes_created_by      NVARCHAR(400) NULL,
    last_notes_date            NVARCHAR(400) NULL,
    last_notes_time            NVARCHAR(400) NULL,
    problem_location           NVARCHAR(400) NULL,
    service_technician_name    NVARCHAR(400) NULL,
    mode_of_payment            NVARCHAR(400) NULL
    ,CONSTRAINT PK_bronze_ticket_raw PRIMARY KEY CLUSTERED (raw_id)
);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_bronze_raw_batch')
    CREATE INDEX IX_bronze_raw_batch ON bronze.maintenance_ticket_raw (batch_id);
GO

/* ---------------------------------------------------------------------
   etl.usp_load_bronze
   Loads every *.csv in @folder that is not yet in etl.file_load.
   - Uses xp_dirtree to list files (needs sysadmin; fine on a local dev server).
   - The SQL Server service account must be able to read @folder.
     Note: the service account usually can't read OneDrive Desktop folders.
     If you get "Operating system error 5 (Access is denied)",
     copy the CSVs to a plain folder such as C:\MaintenanceData\ and pass that.
   - Needs SQL Server 2017 or later (BULK INSERT ... FORMAT = 'CSV').
   --------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE etl.usp_load_bronze
    @folder NVARCHAR(400)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF RIGHT(@folder, 1) <> N'\' SET @folder = @folder + N'\';

    DECLARE @files TABLE (subdirectory NVARCHAR(260), depth INT, is_file INT);
    INSERT INTO @files EXEC master.sys.xp_dirtree @folder, 1, 1;

    DECLARE @file NVARCHAR(260), @sql NVARCHAR(MAX), @batch INT, @rows INT;

    DECLARE file_cur CURSOR LOCAL FAST_FORWARD FOR
        SELECT f.subdirectory
        FROM @files f
        WHERE f.is_file = 1
          AND f.subdirectory LIKE N'%.csv'
          AND NOT EXISTS (SELECT 1 FROM etl.file_load l WHERE l.file_name = f.subdirectory)
        ORDER BY f.subdirectory;

    OPEN file_cur;
    FETCH NEXT FROM file_cur INTO @file;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        TRUNCATE TABLE bronze.stg_ticket_file;

        SET @sql = N'BULK INSERT bronze.stg_ticket_file FROM '
                 + QUOTENAME(@folder + @file, N'''')
                 + N' WITH (FORMAT = ''CSV'', FIRSTROW = 2, CODEPAGE = ''65001'','
                 + N' FIELDTERMINATOR = '','', ROWTERMINATOR = ''0x0d0a'', FIELDQUOTE = ''"'', TABLOCK);';

        BEGIN TRY
        BEGIN TRANSACTION;
            EXEC sys.sp_executesql @sql;
            IF NOT EXISTS (SELECT 1 FROM bronze.stg_ticket_file)
                THROW 50001, N'Bronze: file loaded 0 rows, stopping so it is not marked as loaded.', 1;

            INSERT INTO etl.file_load (file_name, folder_path) VALUES (@file, @folder);
            SET @batch = SCOPE_IDENTITY();

            INSERT INTO bronze.maintenance_ticket_raw (batch_id, source_file,
                transaction_type, category_1, category_2, category_3, category_4, ticket_number, created_date, source_id, app_name, created_time, priority, status, assigned_to_bp, assigned_to_name, fm_supervisor_bp, fm_supervisor_name, courier_bp, courier_name, tenant_bp, tenant_name, default_service_prov, dsp_name, department_responsible, department_name, crm_rating, sp_rating, reason_for_change, functional_location, caller_number, customer_number, contract_number, created_by, status_date, status_time, customer_rating, completed_by, completion_date, completion_time, satisfaction_status_by, satisfaction_status_date, satisfaction_status_time, calls_last_1_year, calls_last_90_days, last_call_date, sms_feedback, sms_rating, sms_rating_date, building, last_notes, last_notes_created_by, last_notes_date, last_notes_time, problem_location, service_technician_name, mode_of_payment)
            SELECT @batch, @file,
                transaction_type, category_1, category_2, category_3, category_4, ticket_number, created_date, source_id, app_name, created_time, priority, status, assigned_to_bp, assigned_to_name, fm_supervisor_bp, fm_supervisor_name, courier_bp, courier_name, tenant_bp, tenant_name, default_service_prov, dsp_name, department_responsible, department_name, crm_rating, sp_rating, reason_for_change, functional_location, caller_number, customer_number, contract_number, created_by, status_date, status_time, customer_rating, completed_by, completion_date, completion_time, satisfaction_status_by, satisfaction_status_date, satisfaction_status_time, calls_last_1_year, calls_last_90_days, last_call_date, sms_feedback, sms_rating, sms_rating_date, building, last_notes, last_notes_created_by, last_notes_date, last_notes_time, problem_location, service_technician_name, mode_of_payment
            FROM bronze.stg_ticket_file;
            SET @rows = @@ROWCOUNT;

            UPDATE etl.file_load SET rows_loaded = @rows WHERE batch_id = @batch;
        COMMIT TRANSACTION;
        END TRY
        BEGIN CATCH
            IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
            CLOSE file_cur; DEALLOCATE file_cur;
            PRINT CONCAT(N'Bronze: FAILED on file ', @file);
            THROW;
        END CATCH;

        PRINT CONCAT(N'Bronze: loaded ', @rows, N' rows from ', @file);
        FETCH NEXT FROM file_cur INTO @file;
    END
    CLOSE file_cur;
    DEALLOCATE file_cur;
END
GO
