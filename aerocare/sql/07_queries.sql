-- =====================================================================
-- AeroCare : 07_queries.sql
-- Analytical queries used in the report chapter.
--
-- These are read-only queries. They demonstrate JOIN, correlated and
-- derived-table subqueries, GROUP BY / HAVING, CTEs and window functions
-- over the normalized schema. Run individual blocks in phpMyAdmin or:
--
--   mysql -u root aerocare < sql/07_queries.sql
-- =====================================================================
USE aerocare;

-- ---------------------------------------------------------------------
-- Q1. Fleet roster: joins + correlated subqueries for live workload.
-- ---------------------------------------------------------------------
SELECT a.registration,
       am.manufacturer,
       am.model_name,
       a.status,
       a.flight_hours,
       (SELECT COUNT(*) FROM component_installations ci
         WHERE ci.aircraft_id = a.id AND ci.removed_at IS NULL) AS installed_components,
       (SELECT COUNT(*) FROM work_orders wo
         WHERE wo.aircraft_id = a.id AND wo.status NOT IN ('Closed','Void')) AS open_work_orders,
       (SELECT COUNT(*) FROM alerts al
         WHERE al.aircraft_id = a.id AND al.status IN ('Open','Acknowledged')) AS open_alerts
FROM aircraft a
JOIN aircraft_models am ON am.id = a.model_id
ORDER BY a.registration;

-- ---------------------------------------------------------------------
-- Q2. Component life, grouped by aircraft with HAVING.
--     Only aircraft carrying at least two components with >= 50% life.
-- ---------------------------------------------------------------------
SELECT a.registration,
       COUNT(*)                                   AS tracked_components,
       ROUND(AVG(cl.life_used_pct), 1)            AS avg_life_used,
       ROUND(MAX(cl.life_used_pct), 1)            AS worst_life_used,
       SUM(cl.life_state = 'Expired')             AS expired_components
FROM v_component_life cl
JOIN aircraft a ON a.id = cl.aircraft_id
WHERE cl.life_used_pct >= 50
GROUP BY a.id, a.registration
HAVING COUNT(*) >= 2
ORDER BY worst_life_used DESC;

-- ---------------------------------------------------------------------
-- Q3. Technician capability matrix: joins + GROUP BY / HAVING.
-- ---------------------------------------------------------------------
SELECT t.employee_no,
       t.full_name,
       t.license_no,
       t.license_expiry,
       COUNT(ts.skill_code)                       AS skill_count,
       GROUP_CONCAT(ts.skill_code ORDER BY ts.skill_code SEPARATOR ', ') AS skills,
       COUNT(DISTINCT wo.id)                      AS open_assignments
FROM technicians t
LEFT JOIN technician_skills ts ON ts.technician_id = t.id
LEFT JOIN work_orders wo ON wo.assigned_technician_id = t.id
                        AND wo.status NOT IN ('Closed','Void')
WHERE t.is_active = 1
GROUP BY t.id, t.employee_no, t.full_name, t.license_no, t.license_expiry
HAVING COUNT(ts.skill_code) >= 2
ORDER BY skill_count DESC, t.full_name;

-- ---------------------------------------------------------------------
-- Q4. Sensor trend: CTE + LAG and moving average window functions.
-- ---------------------------------------------------------------------
WITH reading_history AS (
  SELECT r.component_id,
         c.serial_number,
         r.sensor_type,
         r.reading_value,
         r.recorded_at,
         LAG(r.reading_value, 1) OVER (
           PARTITION BY r.component_id, r.sensor_type
           ORDER BY r.recorded_at
         ) AS previous_value,
         AVG(r.reading_value) OVER (
           PARTITION BY r.component_id, r.sensor_type
           ORDER BY r.recorded_at
           ROWS BETWEEN 4 PRECEDING AND CURRENT ROW
         ) AS moving_avg_5
  FROM sensor_readings r
  JOIN components c ON c.id = r.component_id
)
SELECT serial_number,
       sensor_type,
       recorded_at,
       reading_value,
       previous_value,
       ROUND(reading_value - previous_value, 2) AS delta,
       ROUND(moving_avg_5, 2)                   AS moving_avg_5
FROM reading_history
WHERE previous_value IS NOT NULL
ORDER BY recorded_at DESC
LIMIT 50;

-- ---------------------------------------------------------------------
-- Q5. Work-order cost league table per aircraft (window RANK).
-- ---------------------------------------------------------------------
SELECT registration,
       wo_number,
       title,
       status,
       total_cost,
       RANK() OVER (PARTITION BY registration ORDER BY total_cost DESC) AS cost_rank
FROM v_work_order_summary
WHERE total_cost IS NOT NULL
ORDER BY registration, cost_rank;

-- ---------------------------------------------------------------------
-- Q6. Failure statistics by component type: GROUP BY / HAVING.
-- ---------------------------------------------------------------------
SELECT ct.type_name,
       COUNT(*)                                  AS failures,
       SUM(f.severity = 'Critical')              AS critical_failures,
       SUM(f.severity = 'Major')                 AS major_failures,
       COUNT(DISTINCT f.component_id)            AS components_affected,
       ROUND(AVG(DATEDIFF(f.failure_date,
             (SELECT MIN(f2.failure_date) FROM failures f2
               WHERE f2.component_id = f.component_id))), 1) AS avg_days_since_first
FROM failures f
JOIN components c ON c.id = f.component_id
JOIN component_types ct ON ct.id = c.component_type_id
GROUP BY ct.id, ct.type_name
HAVING COUNT(*) >= 1
ORDER BY failures DESC, critical_failures DESC;

-- ---------------------------------------------------------------------
-- Q7. Supplier quality: derived table + correlated subqueries.
-- ---------------------------------------------------------------------
SELECT s.supplier_name,
       s.country,
       s.lead_time_days,
       (SELECT COUNT(*) FROM parts p WHERE p.supplier_id = s.id) AS parts_supplied,
       (SELECT COALESCE(SUM(sm.quantity), 0)
          FROM stock_movements sm
          JOIN parts p ON p.id = sm.part_id
         WHERE p.supplier_id = s.id AND sm.movement_type = 'Issue') AS units_issued,
       (SELECT COUNT(DISTINCT f.id)
          FROM failures f
          JOIN work_order_parts wop ON wop.work_order_id = f.work_order_id
          JOIN parts p ON p.id = wop.part_id
         WHERE p.supplier_id = s.id) AS linked_failures
FROM suppliers s
ORDER BY linked_failures DESC, s.supplier_name;

-- ---------------------------------------------------------------------
-- Q8. Maintenance cost with a running total (SUM OVER).
-- ---------------------------------------------------------------------
SELECT registration,
       period,
       work_orders,
       labor_cost,
       parts_cost,
       total_cost,
       SUM(total_cost) OVER (PARTITION BY aircraft_id ORDER BY period) AS cumulative_cost
FROM v_maintenance_cost
ORDER BY registration, period;

-- ---------------------------------------------------------------------
-- Q9. Airworthiness blockers for every aircraft (scalar function call).
-- ---------------------------------------------------------------------
SELECT aircraft_id,
       registration,
       status,
       health_score,
       fn_airworthiness_reason(aircraft_id) AS blocker
FROM v_aircraft_health
ORDER BY airworthy ASC, health_score ASC;

-- ---------------------------------------------------------------------
-- Q10. Incident and failure rate per 1000 flight hours.
-- ---------------------------------------------------------------------
SELECT registration,
       flight_hours,
       incident_count,
       failure_count,
       ROUND(incident_count * 1000 / NULLIF(flight_hours, 0), 2) AS incidents_per_1000_fh,
       ROUND(failure_count  * 1000 / NULLIF(flight_hours, 0), 2) AS failures_per_1000_fh
FROM v_incident_rate
ORDER BY incidents_per_1000_fh DESC, registration;
