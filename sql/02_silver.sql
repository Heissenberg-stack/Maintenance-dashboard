/* =====================================================================
   02_silver.sql
   Silver layer: one clean, typed row per ticket (latest status wins).
   Cleaning rules:
     - trim spaces; '#', 'Not assigned' and '' become NULL
     - dates DD.MM.YYYY -> DATE;  last call date DD.MON.YYYY -> DATE
     - time '00:00:00' is dropped when its date is missing
     - counts -> INT
     - always-empty columns are dropped (kept in bronze only):
       courier_bp, courier_name, crm_rating, reason_for_change,
       customer_rating, mode_of_payment
     - functional location split into its 7 parts
   ===================================================================== */
USE MaintenanceDW;
GO

IF OBJECT_ID(N'silver.maintenance_ticket', N'U') IS NULL
CREATE TABLE silver.maintenance_ticket (
    ticket_number            VARCHAR(20)   NOT NULL PRIMARY KEY,
    transaction_type         NVARCHAR(50)  NULL,
    category_1               NVARCHAR(100) NULL,
    category_2               NVARCHAR(100) NULL,
    category_3               NVARCHAR(100) NULL,
    category_4               NVARCHAR(100) NULL,
    created_date             DATE          NULL,
    created_time             TIME(0)       NULL,
    created_datetime         DATETIME2(0)  NULL,
    source_id                NVARCHAR(50)  NULL,
    app_name                 NVARCHAR(50)  NULL,
    priority                 NVARCHAR(10)  NULL,
    status                   NVARCHAR(50)  NULL,
    assigned_to_bp           NVARCHAR(20)  NULL,
    assigned_to_name         NVARCHAR(100) NULL,
    fm_supervisor_bp         NVARCHAR(20)  NULL,
    fm_supervisor_name       NVARCHAR(100) NULL,
    tenant_bp                NVARCHAR(20)  NULL,
    tenant_name              NVARCHAR(100) NULL,   -- personal data
    default_service_prov     NVARCHAR(50)  NULL,
    dsp_name                 NVARCHAR(100) NULL,
    department_responsible   NVARCHAR(20)  NULL,
    department_name          NVARCHAR(100) NULL,
    sp_rating                NVARCHAR(50)  NULL,
    functional_location      NVARCHAR(60)  NULL,
    fl_region                NVARCHAR(20)  NULL,
    fl_portfolio             NVARCHAR(20)  NULL,
    fl_asset_type            NVARCHAR(20)  NULL,
    fl_building              NVARCHAR(30)  NULL,
    fl_floor                 NVARCHAR(20)  NULL,
    fl_ru                    NVARCHAR(20)  NULL,
    fl_unit                  NVARCHAR(30)  NULL,
    building                 NVARCHAR(30)  NULL,
    caller_number            NVARCHAR(20)  NULL,   -- personal data
    customer_number          NVARCHAR(20)  NULL,
    contract_number          NVARCHAR(20)  NULL,
    created_by               NVARCHAR(30)  NULL,
    status_date              DATE          NULL,
    status_time              TIME(0)       NULL,
    status_datetime          DATETIME2(0)  NULL,
    completed_by             NVARCHAR(30)  NULL,
    completion_date          DATE          NULL,
    completion_time          TIME(0)       NULL,
    completed_datetime       DATETIME2(0)  NULL,
    satisfaction_status_by   NVARCHAR(30)  NULL,
    satisfaction_status_date DATE          NULL,
    satisfaction_status_time TIME(0)       NULL,
    calls_last_1_year        INT           NULL,
    calls_last_90_days       INT           NULL,
    last_call_date           DATE          NULL,
    sms_feedback             BIT           NULL,
    sms_rating               NVARCHAR(30)  NULL,
    sms_rating_date          DATE          NULL,
    last_notes               NVARCHAR(4000) NULL,
    last_notes_created_by    NVARCHAR(30)  NULL,
    last_notes_date          DATE          NULL,
    last_notes_time          TIME(0)       NULL,
    problem_location         NVARCHAR(100) NULL,
    service_technician_name  NVARCHAR(100) NULL,
    resolution_hours         DECIMAL(10,2) NULL,  -- completed - created
    source_batch_id          INT           NOT NULL,
    source_file              NVARCHAR(260) NOT NULL,
    silver_loaded_at         DATETIME2(0)  NOT NULL DEFAULT SYSDATETIME()
);
GO

/* ---------------------------------------------------------------------
   etl.usp_load_silver
   Takes every bronze batch with silver_done = 0, cleans it, keeps the
   latest row per ticket, and MERGEs into silver. An older row never
   overwrites a newer status (compares status_datetime).
   --------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE etl.usp_load_silver
AS
BEGIN
    SET NOCOUNT ON;
    SET LANGUAGE us_english;   -- for month names like OCT in last_call_date

    DECLARE @batches TABLE (batch_id INT PRIMARY KEY);
    INSERT INTO @batches SELECT batch_id FROM etl.file_load WHERE silver_done = 0;
    IF NOT EXISTS (SELECT 1 FROM @batches) BEGIN PRINT N'Silver: nothing new.'; RETURN; END

    IF OBJECT_ID('tempdb..#clean') IS NOT NULL DROP TABLE #clean;

    /* Step 1: null codes -> NULL, trim */
    WITH nulled AS (
        SELECT r.batch_id, r.source_file, r.raw_id,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.transaction_type)), N'#'), N'Not assigned'), N'') AS transaction_type,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.category_1)), N'#'), N'Not assigned'), N'') AS category_1,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.category_2)), N'#'), N'Not assigned'), N'') AS category_2,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.category_3)), N'#'), N'Not assigned'), N'') AS category_3,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.category_4)), N'#'), N'Not assigned'), N'') AS category_4,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.ticket_number)), N'#'), N'Not assigned'), N'') AS ticket_number,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.created_date)), N'#'), N'Not assigned'), N'') AS created_date,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.source_id)), N'#'), N'Not assigned'), N'') AS source_id,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.app_name)), N'#'), N'Not assigned'), N'') AS app_name,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.created_time)), N'#'), N'Not assigned'), N'') AS created_time,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.priority)), N'#'), N'Not assigned'), N'') AS priority,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.status)), N'#'), N'Not assigned'), N'') AS status,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.assigned_to_bp)), N'#'), N'Not assigned'), N'') AS assigned_to_bp,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.assigned_to_name)), N'#'), N'Not assigned'), N'') AS assigned_to_name,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.fm_supervisor_bp)), N'#'), N'Not assigned'), N'') AS fm_supervisor_bp,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.fm_supervisor_name)), N'#'), N'Not assigned'), N'') AS fm_supervisor_name,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.tenant_bp)), N'#'), N'Not assigned'), N'') AS tenant_bp,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.tenant_name)), N'#'), N'Not assigned'), N'') AS tenant_name,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.default_service_prov)), N'#'), N'Not assigned'), N'') AS default_service_prov,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.dsp_name)), N'#'), N'Not assigned'), N'') AS dsp_name,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.department_responsible)), N'#'), N'Not assigned'), N'') AS department_responsible,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.department_name)), N'#'), N'Not assigned'), N'') AS department_name,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.sp_rating)), N'#'), N'Not assigned'), N'') AS sp_rating,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.functional_location)), N'#'), N'Not assigned'), N'') AS functional_location,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.caller_number)), N'#'), N'Not assigned'), N'') AS caller_number,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.customer_number)), N'#'), N'Not assigned'), N'') AS customer_number,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.contract_number)), N'#'), N'Not assigned'), N'') AS contract_number,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.created_by)), N'#'), N'Not assigned'), N'') AS created_by,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.status_date)), N'#'), N'Not assigned'), N'') AS status_date,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.status_time)), N'#'), N'Not assigned'), N'') AS status_time,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.completed_by)), N'#'), N'Not assigned'), N'') AS completed_by,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.completion_date)), N'#'), N'Not assigned'), N'') AS completion_date,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.completion_time)), N'#'), N'Not assigned'), N'') AS completion_time,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.satisfaction_status_by)), N'#'), N'Not assigned'), N'') AS satisfaction_status_by,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.satisfaction_status_date)), N'#'), N'Not assigned'), N'') AS satisfaction_status_date,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.satisfaction_status_time)), N'#'), N'Not assigned'), N'') AS satisfaction_status_time,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.calls_last_1_year)), N'#'), N'Not assigned'), N'') AS calls_last_1_year,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.calls_last_90_days)), N'#'), N'Not assigned'), N'') AS calls_last_90_days,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.last_call_date)), N'#'), N'Not assigned'), N'') AS last_call_date,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.sms_feedback)), N'#'), N'Not assigned'), N'') AS sms_feedback,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.sms_rating)), N'#'), N'Not assigned'), N'') AS sms_rating,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.sms_rating_date)), N'#'), N'Not assigned'), N'') AS sms_rating_date,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.building)), N'#'), N'Not assigned'), N'') AS building,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.last_notes)), N'#'), N'Not assigned'), N'') AS last_notes,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.last_notes_created_by)), N'#'), N'Not assigned'), N'') AS last_notes_created_by,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.last_notes_date)), N'#'), N'Not assigned'), N'') AS last_notes_date,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.last_notes_time)), N'#'), N'Not assigned'), N'') AS last_notes_time,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.problem_location)), N'#'), N'Not assigned'), N'') AS problem_location,
            NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(r.service_technician_name)), N'#'), N'Not assigned'), N'') AS service_technician_name
        FROM bronze.maintenance_ticket_raw r
        JOIN @batches b ON b.batch_id = r.batch_id
    ),
    typed AS (
        SELECT n.*,
            TRY_CONVERT(date, n.created_date, 104)             AS d_created,
            TRY_CONVERT(date, n.status_date, 104)              AS d_status,
            TRY_CONVERT(date, n.completion_date, 104)          AS d_completion,
            TRY_CONVERT(date, n.satisfaction_status_date, 104) AS d_satisfaction,
            TRY_CONVERT(date, n.sms_rating_date, 104)          AS d_sms,
            TRY_CONVERT(date, n.last_notes_date, 104)          AS d_notes,
            TRY_CONVERT(date, REPLACE(n.last_call_date, N'.', N' '), 106) AS d_last_call,
            TRY_CONVERT(time(0), n.created_time)               AS t_created,
            TRY_CONVERT(time(0), n.status_time)                AS t_status,
            TRY_CONVERT(time(0), n.completion_time)            AS t_completion,
            TRY_CONVERT(time(0), n.satisfaction_status_time)   AS t_satisfaction,
            TRY_CONVERT(time(0), n.last_notes_time)            AS t_notes,
            /* functional location as a JSON array so each part can be picked by position */
            N'["' + REPLACE(STRING_ESCAPE(n.functional_location, 'json'), N'-', N'","') + N'"]' AS fl_json
        FROM nulled n
    ),
    ranked AS (
        SELECT t.*,
            ROW_NUMBER() OVER (PARTITION BY t.ticket_number
                               ORDER BY t.d_status DESC, t.t_status DESC, t.batch_id DESC, t.raw_id DESC) AS rn
        FROM typed t
        WHERE t.ticket_number IS NOT NULL
    )
    SELECT
        CAST(ticket_number AS VARCHAR(20)) AS ticket_number,
        transaction_type, category_1, category_2, category_3, category_4,
        d_created AS created_date,
        CASE WHEN d_created IS NOT NULL THEN t_created END AS created_time,
        CASE WHEN d_created IS NOT NULL THEN DATEADD(SECOND, DATEDIFF(SECOND, CAST('00:00' AS time(0)), ISNULL(t_created,'00:00')), CAST(d_created AS datetime2(0))) END AS created_datetime,
        source_id, app_name, UPPER(priority) AS priority, UPPER(status) AS status,
        assigned_to_bp, assigned_to_name, fm_supervisor_bp, fm_supervisor_name,
        tenant_bp, tenant_name, default_service_prov, dsp_name,
        department_responsible, department_name, sp_rating,
        functional_location,
        JSON_VALUE(fl_json, '$[0]') AS fl_region,
        JSON_VALUE(fl_json, '$[1]') AS fl_portfolio,
        JSON_VALUE(fl_json, '$[2]') AS fl_asset_type,
        JSON_VALUE(fl_json, '$[3]') AS fl_building,
        JSON_VALUE(fl_json, '$[4]') AS fl_floor,
        JSON_VALUE(fl_json, '$[5]') AS fl_ru,
        JSON_VALUE(fl_json, '$[6]') AS fl_unit,
        building, caller_number, customer_number, contract_number, created_by,
        d_status AS status_date,
        CASE WHEN d_status IS NOT NULL THEN t_status END AS status_time,
        CASE WHEN d_status IS NOT NULL THEN DATEADD(SECOND, DATEDIFF(SECOND, CAST('00:00' AS time(0)), ISNULL(t_status,'00:00')), CAST(d_status AS datetime2(0))) END AS status_datetime,
        completed_by,
        d_completion AS completion_date,
        CASE WHEN d_completion IS NOT NULL THEN t_completion END AS completion_time,
        CASE WHEN d_completion IS NOT NULL THEN DATEADD(SECOND, DATEDIFF(SECOND, CAST('00:00' AS time(0)), ISNULL(t_completion,'00:00')), CAST(d_completion AS datetime2(0))) END AS completed_datetime,
        satisfaction_status_by,
        d_satisfaction AS satisfaction_status_date,
        CASE WHEN d_satisfaction IS NOT NULL THEN t_satisfaction END AS satisfaction_status_time,
        TRY_CONVERT(int, calls_last_1_year)  AS calls_last_1_year,
        TRY_CONVERT(int, calls_last_90_days) AS calls_last_90_days,
        d_last_call AS last_call_date,
        CASE WHEN sms_feedback = N'X' THEN 1 ELSE 0 END AS sms_feedback,
        sms_rating,
        d_sms AS sms_rating_date,
        last_notes, last_notes_created_by,
        d_notes AS last_notes_date,
        CASE WHEN d_notes IS NOT NULL THEN t_notes END AS last_notes_time,
        problem_location, service_technician_name,
        batch_id AS source_batch_id, source_file
    INTO #clean
    FROM ranked
    WHERE rn = 1;

    BEGIN TRANSACTION;

    MERGE silver.maintenance_ticket AS tgt
    USING #clean AS src
       ON tgt.ticket_number = src.ticket_number
    WHEN MATCHED AND (tgt.status_datetime IS NULL OR src.status_datetime IS NULL
                      OR src.status_datetime >= tgt.status_datetime) THEN UPDATE SET
        transaction_type = src.transaction_type,
        category_1 = src.category_1,
        category_2 = src.category_2,
        category_3 = src.category_3,
        category_4 = src.category_4,
        created_date = src.created_date,
        created_time = src.created_time,
        created_datetime = src.created_datetime,
        source_id = src.source_id,
        app_name = src.app_name,
        priority = src.priority,
        status = src.status,
        assigned_to_bp = src.assigned_to_bp,
        assigned_to_name = src.assigned_to_name,
        fm_supervisor_bp = src.fm_supervisor_bp,
        fm_supervisor_name = src.fm_supervisor_name,
        tenant_bp = src.tenant_bp,
        tenant_name = src.tenant_name,
        default_service_prov = src.default_service_prov,
        dsp_name = src.dsp_name,
        department_responsible = src.department_responsible,
        department_name = src.department_name,
        sp_rating = src.sp_rating,
        functional_location = src.functional_location,
        fl_region = src.fl_region,
        fl_portfolio = src.fl_portfolio,
        fl_asset_type = src.fl_asset_type,
        fl_building = src.fl_building,
        fl_floor = src.fl_floor,
        fl_ru = src.fl_ru,
        fl_unit = src.fl_unit,
        building = src.building,
        caller_number = src.caller_number,
        customer_number = src.customer_number,
        contract_number = src.contract_number,
        created_by = src.created_by,
        status_date = src.status_date,
        status_time = src.status_time,
        status_datetime = src.status_datetime,
        completed_by = src.completed_by,
        completion_date = src.completion_date,
        completion_time = src.completion_time,
        completed_datetime = src.completed_datetime,
        satisfaction_status_by = src.satisfaction_status_by,
        satisfaction_status_date = src.satisfaction_status_date,
        satisfaction_status_time = src.satisfaction_status_time,
        calls_last_1_year = src.calls_last_1_year,
        calls_last_90_days = src.calls_last_90_days,
        last_call_date = src.last_call_date,
        sms_feedback = src.sms_feedback,
        sms_rating = src.sms_rating,
        sms_rating_date = src.sms_rating_date,
        last_notes = src.last_notes,
        last_notes_created_by = src.last_notes_created_by,
        last_notes_date = src.last_notes_date,
        last_notes_time = src.last_notes_time,
        problem_location = src.problem_location,
        service_technician_name = src.service_technician_name,
        source_batch_id = src.source_batch_id,
        source_file = src.source_file,
        resolution_hours = CAST(DATEDIFF(MINUTE, src.created_datetime, src.completed_datetime) / 60.0 AS DECIMAL(10,2)),
        silver_loaded_at = SYSDATETIME()
    WHEN NOT MATCHED BY TARGET THEN
        INSERT (ticket_number, transaction_type, category_1, category_2, category_3, category_4, created_date, created_time, created_datetime, source_id, app_name, priority, status, assigned_to_bp, assigned_to_name, fm_supervisor_bp, fm_supervisor_name, tenant_bp, tenant_name, default_service_prov, dsp_name, department_responsible, department_name, sp_rating, functional_location, fl_region, fl_portfolio, fl_asset_type, fl_building, fl_floor, fl_ru, fl_unit, building, caller_number, customer_number, contract_number, created_by, status_date, status_time, status_datetime, completed_by, completion_date, completion_time, completed_datetime, satisfaction_status_by, satisfaction_status_date, satisfaction_status_time, calls_last_1_year, calls_last_90_days, last_call_date, sms_feedback, sms_rating, sms_rating_date, last_notes, last_notes_created_by, last_notes_date, last_notes_time, problem_location, service_technician_name, source_batch_id, source_file, resolution_hours)
        VALUES (src.ticket_number, src.transaction_type, src.category_1, src.category_2, src.category_3, src.category_4, src.created_date, src.created_time, src.created_datetime, src.source_id, src.app_name, src.priority, src.status, src.assigned_to_bp, src.assigned_to_name, src.fm_supervisor_bp, src.fm_supervisor_name, src.tenant_bp, src.tenant_name, src.default_service_prov, src.dsp_name, src.department_responsible, src.department_name, src.sp_rating, src.functional_location, src.fl_region, src.fl_portfolio, src.fl_asset_type, src.fl_building, src.fl_floor, src.fl_ru, src.fl_unit, src.building, src.caller_number, src.customer_number, src.contract_number, src.created_by, src.status_date, src.status_time, src.status_datetime, src.completed_by, src.completion_date, src.completion_time, src.completed_datetime, src.satisfaction_status_by, src.satisfaction_status_date, src.satisfaction_status_time, src.calls_last_1_year, src.calls_last_90_days, src.last_call_date, src.sms_feedback, src.sms_rating, src.sms_rating_date, src.last_notes, src.last_notes_created_by, src.last_notes_date, src.last_notes_time, src.problem_location, src.service_technician_name, src.source_batch_id, src.source_file, CAST(DATEDIFF(MINUTE, src.created_datetime, src.completed_datetime) / 60.0 AS DECIMAL(10,2)));

    DECLARE @merged INT = @@ROWCOUNT;

    UPDATE f SET silver_done = 1, silver_done_at = SYSDATETIME()
    FROM etl.file_load f JOIN @batches b ON b.batch_id = f.batch_id;

    COMMIT TRANSACTION;
    PRINT CONCAT(N'Silver: merged ', @merged, N' tickets.');
END
GO
