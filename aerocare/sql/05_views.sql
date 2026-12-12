-- =====================================================================
-- AeroCare : 05_views.sql
-- Reporting / dashboard views (risk, health, trends, costs, ...)
-- =====================================================================
USE aerocare;

-- ---------------------------------------------------------------------
-- Component life (FR-4)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_component_life AS
SELECT
  c.id                                   AS component_id,
  c.serial_number,
  c.status                               AS component_status,
  ct.id                                  AS component_type_id,
  ct.type_name,
  ct.category,
  ct.required_skill,
  ct.service_limit_hours,
  ct.service_limit_cycles,
  ci.id                                  AS installation_id,
  ci.aircraft_id,
  a.registration,
  a.model_id,
  ci.mount_position,
  ci.installed_at,
  ROUND(fn_component_life_pct(c.id), 1)  AS life_used_pct,
  ROUND(GREATEST(ct.service_limit_hours
        * (1 - fn_component_life_pct(c.id) / 100), 0), 1) AS remaining_hours,
  fn_component_remaining_days(c.id)      AS remaining_days,
  c.life_limit_date,
  CASE
    WHEN fn_component_life_pct(c.id) >= 100
      OR (c.life_limit_date IS NOT NULL AND c.life_limit_date < CURDATE()) THEN 'Expired'
    WHEN fn_component_life_pct(c.id) >= 90 THEN 'Due Soon'
    ELSE 'Serviceable'
  END                                    AS life_state
FROM components c
JOIN component_types ct ON ct.id = c.component_type_id
LEFT JOIN component_installations ci
       ON ci.component_id = c.id AND ci.removed_at IS NULL
LEFT JOIN aircraft a ON a.id = ci.aircraft_id;

-- ---------------------------------------------------------------------
-- Explainable component risk score (FR-19)
--   score = 60% life used + failure history (max 20) + open alerts (max 20)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_component_risk AS
SELECT
  b.*,
  ROUND(
      LEAST(b.life_used_pct, 100) * 0.60
    + LEAST(b.failure_count * 8, 20)
    + LEAST(b.open_alert_count * 7 + b.critical_alert_count * 5, 20)
  , 1) AS risk_score,
  CASE
    WHEN ROUND(LEAST(b.life_used_pct, 100) * 0.60
             + LEAST(b.failure_count * 8, 20)
             + LEAST(b.open_alert_count * 7 + b.critical_alert_count * 5, 20), 1) >= 75 THEN 'Critical'
    WHEN ROUND(LEAST(b.life_used_pct, 100) * 0.60
             + LEAST(b.failure_count * 8, 20)
             + LEAST(b.open_alert_count * 7 + b.critical_alert_count * 5, 20), 1) >= 50 THEN 'High'
    WHEN ROUND(LEAST(b.life_used_pct, 100) * 0.60
             + LEAST(b.failure_count * 8, 20)
             + LEAST(b.open_alert_count * 7 + b.critical_alert_count * 5, 20), 1) >= 25 THEN 'Medium'
    ELSE 'Low'
  END AS risk_class,
  CONCAT('Life used ', ROUND(b.life_used_pct, 1), '% (weight 60%); failures last 12m: ',
         b.failure_count, ' (max 20 pts); open high/critical alerts: ',
         b.open_alert_count, ' of which critical: ', b.critical_alert_count, ' (max 20 pts)') AS risk_explanation
FROM (
  SELECT
    cl.*,
    (SELECT COUNT(*) FROM failures f
      WHERE f.component_id = cl.component_id
        AND f.failure_date >= DATE_SUB(NOW(), INTERVAL 12 MONTH)) AS failure_count,
    (SELECT COUNT(*) FROM alerts al
      WHERE al.component_id = cl.component_id
        AND al.status IN ('Open','Acknowledged')
        AND al.severity IN ('High','Critical')) AS open_alert_count,
    (SELECT COUNT(*) FROM alerts al
      WHERE al.component_id = cl.component_id
        AND al.status IN ('Open','Acknowledged')
        AND al.severity = 'Critical') AS critical_alert_count,
    (SELECT MAX(f.failure_date) FROM failures f
      WHERE f.component_id = cl.component_id) AS last_failure_at
  FROM v_component_life cl
) b;

-- ---------------------------------------------------------------------
-- Aircraft health dashboard (FR-21, FR-27)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_aircraft_health AS
SELECT
  h.*,
  fn_airworthiness_reason(h.aircraft_id) AS blockers,
  CASE WHEN fn_airworthiness_reason(h.aircraft_id) IS NULL THEN 1 ELSE 0 END AS airworthy,
  ROUND(GREATEST(0, LEAST(100,
      100
    - 18 * h.critical_alerts
    -  8 * h.high_alerts
    -  6 * h.overdue_tasks
    -  6 * h.overdue_directives
    - 10 * h.expired_components
    - (100 - LEAST(100, COALESCE(h.min_component_life, 100))) * 0.20
  )), 1) AS health_score
FROM (
  SELECT
    a.id                AS aircraft_id,
    a.registration,
    a.model_id,
    am.model_name,
    am.manufacturer,
    a.status,
    a.flight_hours,
    a.flight_cycles,
    (SELECT COUNT(*) FROM alerts al
      WHERE al.aircraft_id = a.id AND al.status IN ('Open','Acknowledged')) AS open_alerts,
    (SELECT COUNT(*) FROM alerts al
      WHERE al.aircraft_id = a.id AND al.status IN ('Open','Acknowledged')
        AND al.severity = 'Critical') AS critical_alerts,
    (SELECT COUNT(*) FROM alerts al
      WHERE al.aircraft_id = a.id AND al.status IN ('Open','Acknowledged')
        AND al.severity = 'High') AS high_alerts,
    (SELECT COUNT(*) FROM work_orders wo
      WHERE wo.aircraft_id = a.id AND wo.status NOT IN ('Closed','Void')) AS open_work_orders,
    (SELECT COUNT(*) FROM maintenance_schedules ms
       JOIN maintenance_tasks t ON t.id = ms.task_id
      WHERE ms.aircraft_id = a.id AND ms.completed_at IS NULL AND t.is_mandatory = 1
        AND (ms.due_date < CURDATE()
             OR (ms.due_hours  IS NOT NULL AND ms.due_hours  < a.flight_hours)
             OR (ms.due_cycles IS NOT NULL AND ms.due_cycles < a.flight_cycles))) AS overdue_tasks,
    (SELECT COUNT(*) FROM directives d
      WHERE d.aircraft_model_id = a.model_id AND d.due_date < CURDATE()
        AND NOT EXISTS (SELECT 1 FROM directive_compliance dc
                         WHERE dc.directive_id = d.id AND dc.aircraft_id = a.id)) AS overdue_directives,
    (SELECT COUNT(*) FROM components c
       JOIN component_installations ci ON ci.component_id = c.id AND ci.removed_at IS NULL
      WHERE ci.aircraft_id = a.id
        AND (fn_component_life_pct(c.id) >= 100
             OR (c.life_limit_date IS NOT NULL AND c.life_limit_date < CURDATE()))) AS expired_components,
    (SELECT ROUND(MIN(cl.life_used_pct), 1) FROM v_component_life cl
      WHERE cl.aircraft_id = a.id) AS min_component_life,
    (SELECT ROUND(AVG(cr.risk_score), 1) FROM v_component_risk cr
      WHERE cr.aircraft_id = a.id) AS avg_component_risk
  FROM aircraft a
  JOIN aircraft_models am ON am.id = a.model_id
) h;

-- ---------------------------------------------------------------------
-- Sensor trend analysis with window functions (FR-18)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_sensor_trend AS
SELECT
  r.id                AS reading_id,
  r.component_id,
  c.serial_number,
  ct.type_name,
  r.aircraft_id,
  a.registration,
  r.sensor_type,
  b.unit,
  b.baseline_value,
  r.reading_value,
  r.deviation_pct     AS deviation_from_baseline_pct,
  r.reading_status,
  r.recorded_at,
  LAG(r.reading_value) OVER w AS previous_value,
  ROUND(r.reading_value - LAG(r.reading_value) OVER w, 2) AS delta,
  ROUND(AVG(r.reading_value) OVER (PARTITION BY r.component_id, r.sensor_type
                                   ORDER BY r.recorded_at
                                   ROWS BETWEEN 4 PRECEDING AND CURRENT ROW), 2) AS moving_avg_5,
  CASE
    WHEN LAG(r.reading_value) OVER w IS NULL THEN 'No trend'
    WHEN r.reading_value > LAG(r.reading_value) OVER w THEN 'Rising'
    WHEN r.reading_value < LAG(r.reading_value) OVER w THEN 'Falling'
    ELSE 'Stable'
  END AS trend
FROM sensor_readings r
JOIN components c ON c.id = r.component_id
JOIN component_types ct ON ct.id = c.component_type_id
JOIN aircraft a ON a.id = r.aircraft_id
JOIN sensor_baselines b
  ON b.component_type_id = c.component_type_id
 AND b.sensor_type = r.sensor_type
WINDOW w AS (PARTITION BY r.component_id, r.sensor_type ORDER BY r.recorded_at);

-- ---------------------------------------------------------------------
-- Failure statistics by component type (FR-23)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_failure_statistics AS
SELECT
  x.component_type_id,
  x.type_name,
  COUNT(*)                                   AS failure_count,
  SUM(x.severity = 'Critical')               AS critical_failures,
  SUM(x.severity = 'Major')                  AS major_failures,
  COUNT(DISTINCT x.component_id)             AS components_affected,
  ROUND(AVG(DATEDIFF(x.failure_date, x.prev_failure_date)), 1) AS avg_days_between_failures,
  MAX(x.failure_date)                        AS last_failure_at
FROM (
  SELECT
    f.*,
    c.component_type_id,
    ct.type_name,
    LAG(f.failure_date) OVER (PARTITION BY f.component_id ORDER BY f.failure_date) AS prev_failure_date
  FROM failures f
  JOIN components c ON c.id = f.component_id
  JOIN component_types ct ON ct.id = c.component_type_id
) x
GROUP BY x.component_type_id, x.type_name;

-- ---------------------------------------------------------------------
-- Supplier quality (FR-27)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_supplier_quality AS
SELECT
  x.*,
  ROUND(x.linked_failures * 100 / NULLIF(x.units_issued, 0), 2) AS defect_rate_pct
FROM (
  SELECT
    s.id AS supplier_id,
    s.supplier_name,
    s.lead_time_days,
    (SELECT COUNT(*) FROM parts p WHERE p.supplier_id = s.id) AS parts_supplied,
    (SELECT COALESCE(SUM(sm.quantity), 0)
       FROM stock_movements sm JOIN parts p ON p.id = sm.part_id
      WHERE p.supplier_id = s.id AND sm.movement_type = 'Issue') AS units_issued,
    (SELECT COALESCE(ROUND(AVG(p.unit_price), 2), 0)
       FROM parts p WHERE p.supplier_id = s.id) AS avg_part_price,
    (SELECT COUNT(DISTINCT f.id)
       FROM failures f
       JOIN work_order_parts wop ON wop.work_order_id = f.work_order_id
       JOIN parts p ON p.id = wop.part_id
      WHERE p.supplier_id = s.id) AS linked_failures
  FROM suppliers s
) x;

-- ---------------------------------------------------------------------
-- Incident rate per 1000 flight hours (FR-27)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_incident_rate AS
SELECT
  x.*,
  ROUND(x.incident_count * 1000 / NULLIF(x.flight_hours, 0), 2) AS incidents_per_1000_fh,
  ROUND(x.failure_count  * 1000 / NULLIF(x.flight_hours, 0), 2) AS failures_per_1000_fh
FROM (
  SELECT
    a.id AS aircraft_id,
    a.registration,
    am.model_name,
    a.status,
    COALESCE((SELECT SUM(f.flight_hours) FROM flights f WHERE f.aircraft_id = a.id), 0) AS flight_hours,
    (SELECT COUNT(*) FROM incidents i WHERE i.aircraft_id = a.id) AS incident_count,
    (SELECT COUNT(*) FROM failures fa WHERE fa.aircraft_id = a.id)  AS failure_count
  FROM aircraft a
  JOIN aircraft_models am ON am.id = a.model_id
) x;

-- ---------------------------------------------------------------------
-- Maintenance cost per aircraft / month with running total (FR-27)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_maintenance_cost AS
SELECT
  x.*,
  ROUND(SUM(x.total_cost) OVER (PARTITION BY x.aircraft_id ORDER BY x.period), 2) AS cumulative_cost
FROM (
  SELECT
    wo.aircraft_id,
    a.registration,
    DATE_FORMAT(wo.closed_at, '%Y-%m') AS period,
    COUNT(*)            AS work_orders,
    SUM(wo.labor_cost)  AS labor_cost,
    SUM(wo.parts_cost)  AS parts_cost,
    SUM(wo.total_cost)  AS total_cost
  FROM work_orders wo
  JOIN aircraft a ON a.id = wo.aircraft_id
  WHERE wo.status = 'Closed'
  GROUP BY wo.aircraft_id, a.registration, DATE_FORMAT(wo.closed_at, '%Y-%m')
) x;

-- ---------------------------------------------------------------------
-- Inventory status (FR-12 / FR-14)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_inventory_status AS
SELECT
  p.id AS part_id,
  p.part_number,
  p.part_name,
  ct.type_name AS component_type,
  s.supplier_name,
  p.stock_qty,
  p.min_stock,
  p.unit_price,
  ROUND(p.stock_qty * p.unit_price, 2) AS stock_value,
  GREATEST(p.min_stock * 2 - p.stock_qty, 0) AS suggested_reorder_qty,
  CASE
    WHEN p.stock_qty = 0 THEN 'Out of Stock'
    WHEN p.stock_qty < p.min_stock THEN 'Below Minimum'
    WHEN p.stock_qty < p.min_stock * 1.25 THEN 'Near Minimum'
    ELSE 'Healthy'
  END AS stock_state
FROM parts p
JOIN component_types ct ON ct.id = p.component_type_id
JOIN suppliers s ON s.id = p.supplier_id;

-- ---------------------------------------------------------------------
-- Work order summary for the UI
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_work_order_summary AS
SELECT
  wo.id,
  wo.wo_number,
  wo.aircraft_id,
  a.registration,
  am.model_name,
  wo.component_id,
  c.serial_number,
  ct.type_name AS component_type,
  wo.task_id,
  t.task_code,
  wo.directive_id,
  d.directive_number,
  wo.wo_type,
  wo.title,
  wo.description,
  wo.status,
  wo.priority,
  wo.assigned_technician_id,
  tech.full_name AS technician_name,
  wo.inspector_id,
  insp.full_name AS inspector_name,
  wo.opened_at,
  wo.started_at,
  wo.inspected_at,
  wo.closed_at,
  wo.labor_hours,
  wo.labor_rate,
  wo.parts_cost,
  wo.labor_cost,
  wo.total_cost,
  wo.void_reason,
  (SELECT COUNT(*) FROM work_order_parts wop WHERE wop.work_order_id = wo.id) AS part_lines
FROM work_orders wo
JOIN aircraft a ON a.id = wo.aircraft_id
JOIN aircraft_models am ON am.id = a.model_id
LEFT JOIN components c ON c.id = wo.component_id
LEFT JOIN component_types ct ON ct.id = c.component_type_id
LEFT JOIN maintenance_tasks t ON t.id = wo.task_id
LEFT JOIN directives d ON d.id = wo.directive_id
LEFT JOIN technicians tech ON tech.id = wo.assigned_technician_id
LEFT JOIN technicians insp ON insp.id = wo.inspector_id;

-- ---------------------------------------------------------------------
-- Open alerts with context
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_open_alerts AS
SELECT
  al.id,
  al.aircraft_id,
  a.registration,
  al.component_id,
  c.serial_number,
  al.part_id,
  p.part_number,
  al.work_order_id,
  wo.wo_number,
  al.severity,
  al.category,
  al.message,
  al.status,
  al.created_at
FROM alerts al
LEFT JOIN aircraft a ON a.id = al.aircraft_id
LEFT JOIN components c ON c.id = al.component_id
LEFT JOIN parts p ON p.id = al.part_id
LEFT JOIN work_orders wo ON wo.id = al.work_order_id
WHERE al.status IN ('Open','Acknowledged');

-- ---------------------------------------------------------------------
-- Maintenance due list
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_maintenance_due AS
SELECT
  ms.id AS schedule_id,
  ms.aircraft_id,
  a.registration,
  ms.task_id,
  t.task_code,
  t.task_name,
  t.is_mandatory,
  ms.due_date,
  ms.due_hours,
  ms.due_cycles,
  ms.completed_at,
  CASE
    WHEN ms.completed_at IS NOT NULL THEN 'Completed'
    WHEN ms.due_date < CURDATE() THEN 'Overdue'
    WHEN ms.due_date <= DATE_ADD(CURDATE(), INTERVAL 30 DAY) THEN 'Due Soon'
    ELSE 'Scheduled'
  END AS due_status
FROM maintenance_schedules ms
JOIN aircraft a ON a.id = ms.aircraft_id
JOIN maintenance_tasks t ON t.id = ms.task_id;
