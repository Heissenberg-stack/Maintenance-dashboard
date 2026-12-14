/* =====================================================================
   00_create_database.sql
   Maintenance warehouse: database, schemas and ETL log tables.
   Run once. Safe to re-run (checks before creating).
   ===================================================================== */
IF DB_ID(N'MaintenanceDW') IS NULL
    CREATE DATABASE MaintenanceDW;
GO
USE MaintenanceDW;
GO
IF SCHEMA_ID(N'bronze') IS NULL EXEC (N'CREATE SCHEMA bronze');
IF SCHEMA_ID(N'silver') IS NULL EXEC (N'CREATE SCHEMA silver');
IF SCHEMA_ID(N'gold')   IS NULL EXEC (N'CREATE SCHEMA gold');
IF SCHEMA_ID(N'etl')    IS NULL EXEC (N'CREATE SCHEMA etl');
GO

/* One row per CSV file loaded into bronze. A file name is loaded only once,
   so re-running the monthly refresh never duplicates a file. */
IF OBJECT_ID(N'etl.file_load', N'U') IS NULL
CREATE TABLE etl.file_load (
    batch_id        INT IDENTITY(1,1) PRIMARY KEY,
    file_name       NVARCHAR(260) NOT NULL,
    folder_path     NVARCHAR(400) NOT NULL,
    rows_loaded     INT           NULL,
    loaded_at       DATETIME2(0)  NOT NULL DEFAULT SYSDATETIME(),
    silver_done     BIT           NOT NULL DEFAULT 0,
    silver_done_at  DATETIME2(0)  NULL,
    CONSTRAINT UQ_file_load_file UNIQUE (file_name)
);

/* One row per step of each refresh run, for troubleshooting. */
IF OBJECT_ID(N'etl.run_log', N'U') IS NULL
CREATE TABLE etl.run_log (
    log_id      INT IDENTITY(1,1) PRIMARY KEY,
    run_id      UNIQUEIDENTIFIER NOT NULL,
    step_name   NVARCHAR(100)    NOT NULL,
    status      NVARCHAR(20)     NOT NULL,   -- STARTED / OK / FAILED
    rows_affected INT            NULL,
    message     NVARCHAR(4000)   NULL,
    logged_at   DATETIME2(0)     NOT NULL DEFAULT SYSDATETIME()
);
GO
