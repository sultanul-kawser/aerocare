-- =====================================================================
-- AeroCare : 02_functions.sql
-- Helper functions used by triggers, procedures and views.
-- =====================================================================
USE aerocare;

DELIMITER $$

-- ---------------------------------------------------------------------
-- Life used (%) of a component.
-- Installed component : accumulated + (aircraft hours - hours at install)
-- Removed / stocked   : accumulated hours only
-- Returns the worst of the hour-based and cycle-based utilisation.
-- ---------------------------------------------------------------------
DROP FUNCTION IF EXISTS fn_component_life_pct$$
CREATE FUNCTION fn_component_life_pct(p_component_id BIGINT UNSIGNED)
RETURNS DECIMAL(8,2)
READS SQL DATA
BEGIN
  DECLARE v_acc_h      DECIMAL(10,1);
  DECLARE v_acc_c      INT UNSIGNED;
  DECLARE v_lim_h      DECIMAL(10,1);
  DECLARE v_lim_c      INT UNSIGNED;
  DECLARE v_used_h     DECIMAL(12,1);
  DECLARE v_used_c     BIGINT;
  DECLARE v_pct_h      DECIMAL(12,4);
  DECLARE v_pct_c      DECIMAL(12,4);
  DECLARE v_ac_id      BIGINT UNSIGNED DEFAULT NULL;
  DECLARE v_inst_h     DECIMAL(10,1) DEFAULT 0;
  DECLARE v_inst_c     INT UNSIGNED DEFAULT 0;
  DECLARE v_ac_hours   DECIMAL(10,1) DEFAULT 0;
  DECLARE v_ac_cycles  INT UNSIGNED DEFAULT 0;

  SELECT c.accumulated_hours, c.accumulated_cycles,
         ct.service_limit_hours, ct.service_limit_cycles
    INTO v_acc_h, v_acc_c, v_lim_h, v_lim_c
    FROM components c
    JOIN component_types ct ON ct.id = c.component_type_id
   WHERE c.id = p_component_id;

  IF v_lim_h IS NULL THEN
    RETURN NULL;
  END IF;

  SELECT ci.aircraft_id, ci.installed_hours, ci.installed_cycles,
         a.flight_hours, a.flight_cycles
    INTO v_ac_id, v_inst_h, v_inst_c, v_ac_hours, v_ac_cycles
    FROM component_installations ci
    JOIN aircraft a ON a.id = ci.aircraft_id
   WHERE ci.component_id = p_component_id
     AND ci.removed_at IS NULL
   LIMIT 1;

  IF v_ac_id IS NULL THEN
    SET v_used_h = v_acc_h;
    SET v_used_c = v_acc_c;
  ELSE
    SET v_used_h = v_acc_h + GREATEST(v_ac_hours - v_inst_h, 0);
    SET v_used_c = v_acc_c + GREATEST(v_ac_cycles - v_inst_c, 0);
  END IF;

  SET v_pct_h = (v_used_h / v_lim_h) * 100;
  SET v_pct_c = (v_used_c / v_lim_c) * 100;

  RETURN LEAST(GREATEST(GREATEST(v_pct_h, v_pct_c), 0), 999.99);
END$$

-- ---------------------------------------------------------------------
-- Estimated remaining days before the component reaches its service
-- limit. Uses the aircraft's average daily utilisation over 90 days
-- (fallback 6.0 h/day).
-- ---------------------------------------------------------------------
DROP FUNCTION IF EXISTS fn_component_remaining_days$$
CREATE FUNCTION fn_component_remaining_days(p_component_id BIGINT UNSIGNED)
RETURNS INT
READS SQL DATA
BEGIN
  DECLARE v_life          DECIMAL(8,2);
  DECLARE v_lim_h         DECIMAL(10,1);
  DECLARE v_remaining_h   DECIMAL(12,1);
  DECLARE v_avg_daily     DECIMAL(8,2) DEFAULT 6.00;
  DECLARE v_ac_id         BIGINT UNSIGNED DEFAULT NULL;

  SELECT fn_component_life_pct(p_component_id),
         (SELECT ct.service_limit_hours
            FROM components c JOIN component_types ct ON ct.id = c.component_type_id
           WHERE c.id = p_component_id)
    INTO v_life, v_lim_h;

  IF v_life IS NULL OR v_lim_h IS NULL THEN
    RETURN NULL;
  END IF;

  SET v_remaining_h = GREATEST(v_lim_h * (1 - v_life / 100), 0);

  SELECT ci.aircraft_id INTO v_ac_id
    FROM component_installations ci
   WHERE ci.component_id = p_component_id AND ci.removed_at IS NULL
   LIMIT 1;

  IF v_ac_id IS NOT NULL THEN
    SELECT COALESCE(SUM(flight_hours) / 90, 6.00) INTO v_avg_daily
      FROM flights
     WHERE aircraft_id = v_ac_id
       AND flight_date >= DATE_SUB(CURDATE(), INTERVAL 90 DAY);
  END IF;

  IF v_avg_daily IS NULL OR v_avg_daily < 0.05 THEN
    SET v_avg_daily = 6.00;
  END IF;

  RETURN FLOOR(v_remaining_h / v_avg_daily);
END$$

-- ---------------------------------------------------------------------
-- Airworthiness check (FR-21).
-- Returns an empty string when the aircraft may be released, otherwise a
-- human readable list of blockers. Used by the release trigger, the
-- release procedure and the health views, so the rule lives in the DB.
-- ---------------------------------------------------------------------
DROP FUNCTION IF EXISTS fn_airworthiness_reason$$
CREATE FUNCTION fn_airworthiness_reason(p_aircraft_id BIGINT UNSIGNED)
RETURNS VARCHAR(1000)
READS SQL DATA
BEGIN
  DECLARE v_reason VARCHAR(1000) DEFAULT '';
  DECLARE v_part   VARCHAR(400)  DEFAULT NULL;

  -- 1. open High / Critical alerts
  SELECT GROUP_CONCAT(CONCAT(a.severity, ' alert ', a.id) SEPARATOR ', ')
    INTO v_part
    FROM alerts a
   WHERE a.aircraft_id = p_aircraft_id
     AND a.status IN ('Open', 'Acknowledged')
     AND a.severity IN ('High', 'Critical');
  IF v_part IS NOT NULL THEN
    SET v_reason = CONCAT(v_reason, 'Open high/critical alerts (', v_part, '). ');
  END IF;

  -- 2. overdue mandatory maintenance tasks
  SET v_part = NULL;
  SELECT GROUP_CONCAT(DISTINCT t.task_code SEPARATOR ', ')
    INTO v_part
    FROM maintenance_schedules ms
    JOIN maintenance_tasks t ON t.id = ms.task_id
    JOIN aircraft a ON a.id = ms.aircraft_id
   WHERE ms.aircraft_id = p_aircraft_id
     AND ms.completed_at IS NULL
     AND t.is_mandatory = 1
     AND (ms.due_date < CURDATE()
          OR (ms.due_hours  IS NOT NULL AND ms.due_hours  < a.flight_hours)
          OR (ms.due_cycles IS NOT NULL AND ms.due_cycles < a.flight_cycles));
  IF v_part IS NOT NULL THEN
    SET v_reason = CONCAT(v_reason, 'Overdue mandatory tasks (', v_part, '). ');
  END IF;

  -- 3. overdue airworthiness directives / service bulletins
  SET v_part = NULL;
  SELECT GROUP_CONCAT(DISTINCT d.directive_number SEPARATOR ', ')
    INTO v_part
    FROM directives d
    JOIN aircraft a ON a.model_id = d.aircraft_model_id
   WHERE a.id = p_aircraft_id
     AND d.due_date < CURDATE()
     AND NOT EXISTS (SELECT 1 FROM directive_compliance dc
                      WHERE dc.directive_id = d.id AND dc.aircraft_id = p_aircraft_id);
  IF v_part IS NOT NULL THEN
    SET v_reason = CONCAT(v_reason, 'Overdue directives (', v_part, '). ');
  END IF;

  -- 4. expired / life-exhausted components
  SET v_part = NULL;
  SELECT GROUP_CONCAT(DISTINCT c.serial_number SEPARATOR ', ')
    INTO v_part
    FROM components c
    JOIN component_installations ci ON ci.component_id = c.id AND ci.removed_at IS NULL
   WHERE ci.aircraft_id = p_aircraft_id
     AND (fn_component_life_pct(c.id) >= 100
          OR (c.life_limit_date IS NOT NULL AND c.life_limit_date < CURDATE()));
  IF v_part IS NOT NULL THEN
    SET v_reason = CONCAT(v_reason, 'Expired components (', v_part, '). ');
  END IF;

  -- 5. open work orders
  SET v_part = NULL;
  SELECT GROUP_CONCAT(wo_number SEPARATOR ', ')
    INTO v_part
    FROM work_orders
   WHERE aircraft_id = p_aircraft_id
     AND status NOT IN ('Closed', 'Void');
  IF v_part IS NOT NULL THEN
    SET v_reason = CONCAT(v_reason, 'Open work orders (', v_part, '). ');
  END IF;

  RETURN NULLIF(v_reason, '');
END$$

DELIMITER ;
