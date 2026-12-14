/* =====================================================================
   03_gold.sql
   Gold layer: star schema for Power BI.
   Dimensions keep stable surrogate keys (MERGE, type 1 = overwrite names).
   Key -1 = "Unknown" member in every dimension.
   The fact table is rebuilt from silver on each refresh (one row per ticket).
   ===================================================================== */
USE MaintenanceDW;
GO

/* ---------------- dim_date (fixed range, filled once) ---------------- */
IF OBJECT_ID(N'gold.dim_date', N'U') IS NULL
CREATE TABLE gold.dim_date (
    date_key      INT          NOT NULL PRIMARY KEY,  -- yyyymmdd
    [date]        DATE         NOT NULL,
    [year]        SMALLINT     NOT NULL,
    [quarter]     TINYINT      NOT NULL,
    quarter_name  CHAR(2)      NOT NULL,
    [month]       TINYINT      NOT NULL,
    month_name    VARCHAR(10)  NOT NULL,
    month_short   CHAR(3)      NOT NULL,
    year_month    CHAR(7)      NOT NULL,  -- 2026-10
    month_start   DATE         NOT NULL,
    [day]         TINYINT      NOT NULL,
    day_of_week   TINYINT      NOT NULL,  -- 1 = Monday
    day_name      VARCHAR(10)  NOT NULL,
    is_weekend    BIT          NOT NULL,  -- Sat/Sun, the UAE weekend since 2022
    half_month    TINYINT      NOT NULL   -- 1 = days 1-15, 2 = days 16+ (matches the file split)
);
GO
IF NOT EXISTS (SELECT 1 FROM gold.dim_date)
BEGIN
    SET DATEFIRST 1;
    WITH n AS (
        SELECT TOP (DATEDIFF(DAY, '2020-01-01', '2035-12-31') + 1)
               ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS i
        FROM sys.all_objects a CROSS JOIN sys.all_objects b
    ), d AS (SELECT DATEADD(DAY, i, CAST('2020-01-01' AS date)) AS dt FROM n)
    INSERT INTO gold.dim_date
    SELECT CONVERT(INT, FORMAT(dt, 'yyyyMMdd')), dt, YEAR(dt), DATEPART(QUARTER, dt),
           'Q' + CAST(DATEPART(QUARTER, dt) AS CHAR(1)), MONTH(dt),
           DATENAME(MONTH, dt), LEFT(DATENAME(MONTH, dt), 3), FORMAT(dt, 'yyyy-MM'),
           DATEFROMPARTS(YEAR(dt), MONTH(dt), 1), DAY(dt), DATEPART(WEEKDAY, dt),
           DATENAME(WEEKDAY, dt), CASE WHEN DATEPART(WEEKDAY, dt) IN (6, 7) THEN 1 ELSE 0 END,
           CASE WHEN DAY(dt) <= 15 THEN 1 ELSE 2 END
    FROM d;
END
GO

/* ---------------- other dimensions ---------------- */
IF OBJECT_ID(N'gold.dim_category', N'U') IS NULL
CREATE TABLE gold.dim_category (
    category_key INT IDENTITY(1,1) PRIMARY KEY,
    category_1   NVARCHAR(100) NOT NULL,   -- e.g. Reactive Maintenance
    category_2   NVARCHAR(100) NOT NULL,   -- e.g. Maintenance - Unit
    category_3   NVARCHAR(100) NOT NULL,   -- trade, e.g. Plumbing
    category_4   NVARCHAR(100) NOT NULL,   -- problem, '(blank)' if empty
    CONSTRAINT UQ_dim_category UNIQUE (category_1, category_2, category_3, category_4)
);
IF OBJECT_ID(N'gold.dim_contractor', N'U') IS NULL
CREATE TABLE gold.dim_contractor (
    contractor_key  INT IDENTITY(1,1) PRIMARY KEY,
    contractor_bp   NVARCHAR(20)  NOT NULL UNIQUE,
    contractor_name NVARCHAR(100) NOT NULL
);
IF OBJECT_ID(N'gold.dim_supervisor', N'U') IS NULL
CREATE TABLE gold.dim_supervisor (
    supervisor_key  INT IDENTITY(1,1) PRIMARY KEY,
    supervisor_bp   NVARCHAR(20)  NOT NULL UNIQUE,
    supervisor_name NVARCHAR(100) NOT NULL
);
IF OBJECT_ID(N'gold.dim_location', N'U') IS NULL
CREATE TABLE gold.dim_location (
    location_key        INT IDENTITY(1,1) PRIMARY KEY,
    functional_location NVARCHAR(60) NOT NULL UNIQUE,
    region              NVARCHAR(20) NOT NULL,   -- segment 1
    portfolio           NVARCHAR(20) NOT NULL,   -- segment 2
    asset_type          NVARCHAR(20) NOT NULL,   -- segment 3 (BL, VL ...)
    building            NVARCHAR(30) NOT NULL,   -- BUILDING column
    [floor]             NVARCHAR(20) NOT NULL,   -- segment 5
    unit                NVARCHAR(30) NOT NULL    -- segment 7, '(common)' if none
);
IF OBJECT_ID(N'gold.dim_tenant', N'U') IS NULL
CREATE TABLE gold.dim_tenant (
    tenant_key  INT IDENTITY(1,1) PRIMARY KEY,
    tenant_bp   NVARCHAR(20)  NOT NULL UNIQUE,
    tenant_name NVARCHAR(100) NOT NULL          -- personal data, truncated to 20 chars by SAP
);
IF OBJECT_ID(N'gold.dim_channel', N'U') IS NULL
CREATE TABLE gold.dim_channel (
    channel_key INT IDENTITY(1,1) PRIMARY KEY,
    source_id   NVARCHAR(50) NOT NULL,
    app_name    NVARCHAR(50) NOT NULL,
    CONSTRAINT UQ_dim_channel UNIQUE (source_id, app_name)
);
IF OBJECT_ID(N'gold.dim_status', N'U') IS NULL
CREATE TABLE gold.dim_status (
    status_key   INT IDENTITY(1,1) PRIMARY KEY,
    status_name  NVARCHAR(50) NOT NULL UNIQUE,
    status_group NVARCHAR(20) NOT NULL,   -- Open / Completed / Closed / Not executed / Other
    sort_order   TINYINT      NOT NULL
);
IF OBJECT_ID(N'gold.dim_priority', N'U') IS NULL
CREATE TABLE gold.dim_priority (
    priority_key     INT IDENTITY(1,1) PRIMARY KEY,
    priority_code    NVARCHAR(10)  NOT NULL UNIQUE,
    priority_name    NVARCHAR(50)  NOT NULL,
    sla_target_hours DECIMAL(8,2)  NULL     -- E 4, P1 24, P2 72, P3 168, FR 336
);
IF OBJECT_ID(N'gold.dim_technician', N'U') IS NULL
CREATE TABLE gold.dim_technician (
    technician_key  INT IDENTITY(1,1) PRIMARY KEY,
    technician_name NVARCHAR(100) NOT NULL UNIQUE
);
GO

/* Unknown members (key -1) */
SET IDENTITY_INSERT gold.dim_category ON;
IF NOT EXISTS (SELECT 1 FROM gold.dim_category WHERE category_key = -1)
    INSERT gold.dim_category (category_key, category_1, category_2, category_3, category_4) VALUES (-1, N'Unknown', N'Unknown', N'Unknown', N'Unknown');
SET IDENTITY_INSERT gold.dim_category OFF;
SET IDENTITY_INSERT gold.dim_contractor ON;
IF NOT EXISTS (SELECT 1 FROM gold.dim_contractor WHERE contractor_key = -1)
    INSERT gold.dim_contractor (contractor_key, contractor_bp, contractor_name) VALUES (-1, N'Unknown', N'Unknown');
SET IDENTITY_INSERT gold.dim_contractor OFF;
SET IDENTITY_INSERT gold.dim_supervisor ON;
IF NOT EXISTS (SELECT 1 FROM gold.dim_supervisor WHERE supervisor_key = -1)
    INSERT gold.dim_supervisor (supervisor_key, supervisor_bp, supervisor_name) VALUES (-1, N'Unknown', N'Unknown');
SET IDENTITY_INSERT gold.dim_supervisor OFF;
SET IDENTITY_INSERT gold.dim_location ON;
IF NOT EXISTS (SELECT 1 FROM gold.dim_location WHERE location_key = -1)
    INSERT gold.dim_location (location_key, functional_location, region, portfolio, asset_type, building, [floor], unit) VALUES (-1, N'Unknown', N'Unknown', N'Unknown', N'Unknown', N'Unknown', N'Unknown', N'Unknown');
SET IDENTITY_INSERT gold.dim_location OFF;
SET IDENTITY_INSERT gold.dim_tenant ON;
IF NOT EXISTS (SELECT 1 FROM gold.dim_tenant WHERE tenant_key = -1)
    INSERT gold.dim_tenant (tenant_key, tenant_bp, tenant_name) VALUES (-1, N'Unknown', N'Unknown');
SET IDENTITY_INSERT gold.dim_tenant OFF;
SET IDENTITY_INSERT gold.dim_channel ON;
IF NOT EXISTS (SELECT 1 FROM gold.dim_channel WHERE channel_key = -1)
    INSERT gold.dim_channel (channel_key, source_id, app_name) VALUES (-1, N'Unknown', N'Unknown');
SET IDENTITY_INSERT gold.dim_channel OFF;
SET IDENTITY_INSERT gold.dim_status ON;
IF NOT EXISTS (SELECT 1 FROM gold.dim_status WHERE status_key = -1)
    INSERT gold.dim_status (status_key, status_name, status_group, sort_order) VALUES (-1, N'Unknown', N'Other', 99);
SET IDENTITY_INSERT gold.dim_status OFF;
SET IDENTITY_INSERT gold.dim_priority ON;
IF NOT EXISTS (SELECT 1 FROM gold.dim_priority WHERE priority_key = -1)
    INSERT gold.dim_priority (priority_key, priority_code, priority_name) VALUES (-1, N'Unknown', N'Unknown');
SET IDENTITY_INSERT gold.dim_priority OFF;
SET IDENTITY_INSERT gold.dim_technician ON;
IF NOT EXISTS (SELECT 1 FROM gold.dim_technician WHERE technician_key = -1)
    INSERT gold.dim_technician (technician_key, technician_name) VALUES (-1, N'Unknown');
SET IDENTITY_INSERT gold.dim_technician OFF;
GO

/* Status groups and priorities. My own grouping, adjust if the business groups them differently */
MERGE gold.dim_status AS t
USING (VALUES
    (N'NEW',                         N'Open',         1),
    (N'ACKNOWLEDGED',                N'Open',         2),
    (N'ASSIGNED TO FM',              N'Open',         3),
    (N'SCHEDULED',                   N'Open',         4),
    (N'COMPLETED',                   N'Completed',    5),
    (N'SATISFACTION SCORE OBTAINED', N'Completed',    6),
    (N'CLOSE',                       N'Closed',       7),
    (N'JOB NOT EXECUTED',            N'Not executed', 8),
    (N'CLOSED - INVALID',            N'Closed',       9),
    (N'CLOSE-NPS',                   N'Closed',       10),
    (N'OPEN',                        N'Open',         11),
    (N'REOPEN',                      N'Open',         12),
    (N'ASSIGNED TO CRM',             N'Open',         13),
    (N'SEND FOR HELP-SUPERVISOR',    N'Open',         14),
    (N'QUOTATION APPROVED',          N'Open',         15)
) AS s (status_name, status_group, sort_order)
ON t.status_name = s.status_name
WHEN MATCHED THEN UPDATE SET status_group = s.status_group, sort_order = s.sort_order
WHEN NOT MATCHED THEN INSERT (status_name, status_group, sort_order) VALUES (s.status_name, s.status_group, s.sort_order);

/* SLA targets: E 4h, P1 24h, P2 72h, P3 7 days, FR 14 days */
MERGE gold.dim_priority AS t
USING (VALUES (N'E', 4.0, 1), (N'P1', 24.0, 2), (N'P2', 72.0, 3), (N'P3', 168.0, 4), (N'FR', 336.0, 5))
      AS s (priority_code, sla_target_hours, sort_order)
ON t.priority_code = s.priority_code
WHEN MATCHED THEN UPDATE SET sla_target_hours = s.sla_target_hours
WHEN NOT MATCHED THEN INSERT (priority_code, priority_name, sla_target_hours)
                      VALUES (s.priority_code, s.priority_code, s.sla_target_hours);
GO

/* ---------------- fact ---------------- */
IF OBJECT_ID(N'gold.fact_maintenance_ticket', N'U') IS NULL
CREATE TABLE gold.fact_maintenance_ticket (
    ticket_number         VARCHAR(20)   NOT NULL PRIMARY KEY,
    created_date_key      INT           NULL,   -- yyyymmdd -> dim_date
    completed_date_key    INT           NULL,   -- NULL if not completed
    status_date_key       INT           NULL,
    created_datetime      DATETIME2(0)  NULL,
    completed_datetime    DATETIME2(0)  NULL,
    priority_key          INT           NOT NULL,
    status_key            INT           NOT NULL,
    contractor_key        INT           NOT NULL,
    supervisor_key        INT           NOT NULL,
    location_key          INT           NOT NULL,
    tenant_key            INT           NOT NULL,
    category_key          INT           NOT NULL,
    channel_key           INT           NOT NULL,
    technician_key        INT           NOT NULL,
    resolution_hours      DECIMAL(10,2) NULL,
    is_open               BIT           NOT NULL,
    is_completed          BIT           NOT NULL,
    is_resolution_outlier BIT           NOT NULL,  -- negative or over 2160 h (90 days)
    sms_rating            NVARCHAR(30)  NULL,
    sms_rating_score      TINYINT       NULL,      -- 4 Very Satisfied .. 1 Very Dissatisfied; NULL if none / 'Expected'
    calls_last_90_days    INT           NULL,
    calls_last_1_year     INT           NULL,
    problem_location      NVARCHAR(100) NULL,
    gold_loaded_at        DATETIME2(0)  NOT NULL DEFAULT SYSDATETIME()
);
GO

/* ---------------------------------------------------------------------
   etl.usp_load_gold
   1. adds new dimension members found in silver (and refreshes names)
   2. rebuilds the fact table from silver
   --------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE etl.usp_load_gold
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRANSACTION;

    MERGE gold.dim_category AS t
    USING (SELECT DISTINCT category_1, category_2, category_3, ISNULL(category_4, N'(blank)') AS category_4
           FROM silver.maintenance_ticket
           WHERE category_1 IS NOT NULL AND category_2 IS NOT NULL AND category_3 IS NOT NULL) AS s
    ON t.category_1 = s.category_1 AND t.category_2 = s.category_2 AND t.category_3 = s.category_3 AND t.category_4 = s.category_4
    WHEN NOT MATCHED THEN INSERT (category_1, category_2, category_3, category_4)
                          VALUES (s.category_1, s.category_2, s.category_3, s.category_4);

    /* latest name per BP code (names can change over time) */
    MERGE gold.dim_contractor AS t
    USING (SELECT assigned_to_bp AS bp, MAX(assigned_to_name) AS nm FROM silver.maintenance_ticket
           WHERE assigned_to_bp IS NOT NULL GROUP BY assigned_to_bp) AS s
    ON t.contractor_bp = s.bp
    WHEN MATCHED AND t.contractor_name <> ISNULL(s.nm, s.bp) THEN UPDATE SET contractor_name = ISNULL(s.nm, s.bp)
    WHEN NOT MATCHED THEN INSERT (contractor_bp, contractor_name) VALUES (s.bp, ISNULL(s.nm, s.bp));

    MERGE gold.dim_supervisor AS t
    USING (SELECT fm_supervisor_bp AS bp, MAX(fm_supervisor_name) AS nm FROM silver.maintenance_ticket
           WHERE fm_supervisor_bp IS NOT NULL GROUP BY fm_supervisor_bp) AS s
    ON t.supervisor_bp = s.bp
    WHEN MATCHED AND t.supervisor_name <> ISNULL(s.nm, s.bp) THEN UPDATE SET supervisor_name = ISNULL(s.nm, s.bp)
    WHEN NOT MATCHED THEN INSERT (supervisor_bp, supervisor_name) VALUES (s.bp, ISNULL(s.nm, s.bp));

    MERGE gold.dim_tenant AS t
    USING (SELECT tenant_bp AS bp, MAX(tenant_name) AS nm FROM silver.maintenance_ticket
           WHERE tenant_bp IS NOT NULL GROUP BY tenant_bp) AS s
    ON t.tenant_bp = s.bp
    WHEN MATCHED AND t.tenant_name <> ISNULL(s.nm, s.bp) THEN UPDATE SET tenant_name = ISNULL(s.nm, s.bp)
    WHEN NOT MATCHED THEN INSERT (tenant_bp, tenant_name) VALUES (s.bp, ISNULL(s.nm, s.bp));

    MERGE gold.dim_location AS t
    USING (SELECT functional_location,
                  ISNULL(MAX(fl_region), N'Unknown') AS region,
                  ISNULL(MAX(fl_portfolio), N'Unknown') AS portfolio,
                  ISNULL(MAX(fl_asset_type), N'Unknown') AS asset_type,
                  ISNULL(MAX(building), ISNULL(MAX(fl_building), N'Unknown')) AS building,
                  ISNULL(MAX(fl_floor), N'Unknown') AS [floor],
                  ISNULL(MAX(fl_unit), N'(common)') AS unit
           FROM silver.maintenance_ticket
           WHERE functional_location IS NOT NULL GROUP BY functional_location) AS s
    ON t.functional_location = s.functional_location
    WHEN NOT MATCHED THEN INSERT (functional_location, region, portfolio, asset_type, building, [floor], unit)
                          VALUES (s.functional_location, s.region, s.portfolio, s.asset_type, s.building, s.[floor], s.unit);

    MERGE gold.dim_channel AS t
    USING (SELECT DISTINCT ISNULL(source_id, N'Unknown') AS source_id, ISNULL(app_name, N'Unknown') AS app_name
           FROM silver.maintenance_ticket WHERE source_id IS NOT NULL OR app_name IS NOT NULL) AS s
    ON t.source_id = s.source_id AND t.app_name = s.app_name
    WHEN NOT MATCHED THEN INSERT (source_id, app_name) VALUES (s.source_id, s.app_name);

    MERGE gold.dim_status AS t
    USING (SELECT DISTINCT status FROM silver.maintenance_ticket WHERE status IS NOT NULL) AS s
    ON t.status_name = s.status
    WHEN NOT MATCHED THEN INSERT (status_name, status_group, sort_order) VALUES (s.status, N'Other', 90);

    MERGE gold.dim_priority AS t
    USING (SELECT DISTINCT priority FROM silver.maintenance_ticket WHERE priority IS NOT NULL) AS s
    ON t.priority_code = s.priority
    WHEN NOT MATCHED THEN INSERT (priority_code, priority_name) VALUES (s.priority, s.priority);

    MERGE gold.dim_technician AS t
    USING (SELECT DISTINCT service_technician_name AS nm FROM silver.maintenance_ticket WHERE service_technician_name IS NOT NULL) AS s
    ON t.technician_name = s.nm
    WHEN NOT MATCHED THEN INSERT (technician_name) VALUES (s.nm);

    /* rebuild fact */
    TRUNCATE TABLE gold.fact_maintenance_ticket;

    INSERT INTO gold.fact_maintenance_ticket (
        ticket_number, created_date_key, completed_date_key, status_date_key,
        created_datetime, completed_datetime,
        priority_key, status_key, contractor_key, supervisor_key, location_key, tenant_key,
        category_key, channel_key, technician_key,
        resolution_hours, is_open, is_completed, is_resolution_outlier,
        sms_rating, sms_rating_score, calls_last_90_days, calls_last_1_year, problem_location)
    SELECT
        s.ticket_number,
        CONVERT(INT, CONVERT(CHAR(8), s.created_date, 112)),
        CONVERT(INT, CONVERT(CHAR(8), s.completion_date, 112)),
        CONVERT(INT, CONVERT(CHAR(8), s.status_date, 112)),
        s.created_datetime, s.completed_datetime,
        ISNULL(pr.priority_key, -1), ISNULL(st.status_key, -1), ISNULL(co.contractor_key, -1),
        ISNULL(su.supervisor_key, -1), ISNULL(lo.location_key, -1), ISNULL(te.tenant_key, -1),
        ISNULL(ca.category_key, -1), ISNULL(ch.channel_key, -1), ISNULL(tc.technician_key, -1),
        s.resolution_hours,
        CASE WHEN ISNULL(st.status_group, N'Other') IN (N'Open', N'Other') AND s.completed_datetime IS NULL THEN 1 ELSE 0 END,
        CASE WHEN s.completed_datetime IS NOT NULL THEN 1 ELSE 0 END,
        CASE WHEN s.resolution_hours < 0 OR s.resolution_hours > 2160 THEN 1 ELSE 0 END,
        s.sms_rating,
        CASE s.sms_rating WHEN N'Very Satisfied' THEN 4 WHEN N'Satisfied' THEN 3
                          WHEN N'Dissatisfied' THEN 2 WHEN N'Very Dissatisfied' THEN 1 END,
        s.calls_last_90_days, s.calls_last_1_year, s.problem_location
    FROM silver.maintenance_ticket s
    LEFT JOIN gold.dim_priority   pr ON pr.priority_code = s.priority
    LEFT JOIN gold.dim_status     st ON st.status_name = s.status
    LEFT JOIN gold.dim_contractor co ON co.contractor_bp = s.assigned_to_bp
    LEFT JOIN gold.dim_supervisor su ON su.supervisor_bp = s.fm_supervisor_bp
    LEFT JOIN gold.dim_location   lo ON lo.functional_location = s.functional_location
    LEFT JOIN gold.dim_tenant     te ON te.tenant_bp = s.tenant_bp
    LEFT JOIN gold.dim_category   ca ON ca.category_1 = s.category_1 AND ca.category_2 = s.category_2
                                    AND ca.category_3 = s.category_3 AND ca.category_4 = ISNULL(s.category_4, N'(blank)')
    LEFT JOIN gold.dim_channel    ch ON ch.source_id = ISNULL(s.source_id, N'Unknown') AND ch.app_name = ISNULL(s.app_name, N'Unknown')
    LEFT JOIN gold.dim_technician tc ON tc.technician_name = s.service_technician_name;

    DECLARE @rows INT = @@ROWCOUNT;
    COMMIT TRANSACTION;
    PRINT CONCAT(N'Gold: fact rebuilt with ', @rows, N' tickets.');
END
GO
