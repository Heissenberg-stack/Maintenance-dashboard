/* =====================================================================
   Power BI reporting layer for the maintenance warehouse (MaintenanceDW)
   Run in SSMS after sql/03_gold.sql. Re-runnable.
   Power BI reads ONLY the pbi.* views, so the warehouse can change
   underneath without breaking the report. Tenant data is not exposed.
   ===================================================================== */
USE MaintenanceDW;
GO
IF SCHEMA_ID('pbi') IS NULL EXEC('CREATE SCHEMA pbi');
GO

/* 1. SLA targets (hours from creation to completion).
      Change a number here and refresh Power BI; nothing else needs to change. */
UPDATE p SET p.sla_target_hours = s.hrs, p.priority_name = s.label
FROM gold.dim_priority AS p
JOIN (VALUES (N'E', 4, N'Emergency'), (N'P1', 24, N'Priority 1'), (N'P2', 72, N'Priority 2'),
             (N'P3', 168, N'Priority 3'), (N'FR', 336, N'Future request')) AS s (code, hrs, label)
  ON s.code = p.priority_code;
GO

/* 2. Dimension views */
CREATE OR ALTER VIEW pbi.vw_priority AS
SELECT priority_key, priority_code, priority_name, sla_target_hours,
       CASE priority_code WHEN N'E' THEN 1 WHEN N'P1' THEN 2 WHEN N'P2' THEN 3
                          WHEN N'P3' THEN 4 WHEN N'FR' THEN 5 ELSE 9 END AS sort_order
FROM gold.dim_priority;
GO
CREATE OR ALTER VIEW pbi.vw_status AS
SELECT status_key, status_name,
       CASE WHEN status_group = N'Other' THEN N'Open' ELSE status_group END AS status_group,
       CASE WHEN status_group IN (N'Open', N'Other') THEN 1 WHEN status_group = N'Completed' THEN 2
            WHEN status_group = N'Closed' THEN 3 ELSE 4 END AS status_group_sort,
       sort_order
FROM gold.dim_status;
GO
CREATE OR ALTER VIEW pbi.vw_date       AS SELECT * FROM gold.dim_date WHERE [date] BETWEEN '2025-01-01' AND DATEFROMPARTS(YEAR(GETDATE()), 12, 31);
GO
CREATE OR ALTER VIEW pbi.vw_contractor AS SELECT contractor_key, contractor_bp, contractor_name FROM gold.dim_contractor;
GO
CREATE OR ALTER VIEW pbi.vw_supervisor AS SELECT supervisor_key, supervisor_bp, supervisor_name FROM gold.dim_supervisor;
GO
CREATE OR ALTER VIEW pbi.vw_location   AS SELECT location_key, functional_location, region, portfolio, asset_type, building, [floor], unit FROM gold.dim_location;
GO
CREATE OR ALTER VIEW pbi.vw_category   AS SELECT category_key, category_1, category_2, category_3, category_4 FROM gold.dim_category;
GO
CREATE OR ALTER VIEW pbi.vw_channel    AS SELECT channel_key, source_id, app_name FROM gold.dim_channel;
GO
CREATE OR ALTER VIEW pbi.vw_technician AS SELECT technician_key, technician_name FROM gold.dim_technician;
GO

/* 3. Fact view: one row per ticket with SLA and backlog columns */
CREATE OR ALTER VIEW pbi.vw_fact_ticket AS
WITH t AS (
    SELECT f.ticket_number, f.created_date_key, f.completed_date_key, f.status_date_key,
           f.created_datetime, f.completed_datetime,
           f.priority_key, f.status_key, f.contractor_key, f.supervisor_key, f.location_key,
           f.category_key, f.channel_key, f.technician_key,
           f.resolution_hours, f.is_resolution_outlier, f.sms_rating, f.sms_rating_score,
           f.calls_last_90_days, f.calls_last_1_year,
           st.status_group, p.sla_target_hours
    FROM gold.fact_maintenance_ticket AS f
    JOIN pbi.vw_status        AS st ON st.status_key  = f.status_key
    JOIN gold.dim_priority    AS p  ON p.priority_key = f.priority_key
)
SELECT t.*,
       CAST(CASE WHEN t.status_group = N'Open' THEN 1 ELSE 0 END AS BIT)      AS is_open,
       CAST(CASE WHEN t.status_group = N'Completed' THEN 1 ELSE 0 END AS BIT) AS is_completed,
       /* day the ticket left the backlog: completion, else status date for closed / not executed */
       CASE WHEN t.status_group = N'Open' THEN NULL
            ELSE COALESCE(t.completed_date_key, t.status_date_key) END        AS resolved_date_key,
       /* valid for time KPIs: completed, not negative, not an outlier */
       CAST(CASE WHEN t.status_group = N'Completed' AND t.resolution_hours >= 0
                  AND t.is_resolution_outlier = 0 THEN 1 ELSE 0 END AS BIT)  AS is_time_valid,
       /* SLA judged on completed tickets only: 1 met, 0 breached, NULL not judged */
       CASE WHEN t.status_group = N'Completed' AND t.resolution_hours >= 0 AND t.sla_target_hours IS NOT NULL
            THEN CASE WHEN t.resolution_hours <= t.sla_target_hours THEN 1 ELSE 0 END END AS sla_met,
       CAST(CASE WHEN t.status_group = N'Open' AND t.sla_target_hours IS NOT NULL
                  AND DATEDIFF(HOUR, t.created_datetime, SYSDATETIME()) > t.sla_target_hours
                 THEN 1 ELSE 0 END AS BIT)                                    AS is_open_overdue,
       CASE WHEN t.status_group = N'Open'
            THEN DATEDIFF(HOUR, t.created_datetime, SYSDATETIME()) / 24.0 END AS open_age_days
FROM t;
GO

/* Checks:
SELECT status_group, COUNT(*) FROM pbi.vw_fact_ticket GROUP BY status_group;
SELECT p.priority_code, COUNT(*) n, AVG(CAST(sla_met AS FLOAT)) sla_pct
FROM pbi.vw_fact_ticket f JOIN pbi.vw_priority p ON p.priority_key = f.priority_key GROUP BY p.priority_code;
*/
