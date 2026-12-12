-- =====================================================================
-- AeroCare : 03_triggers.sql
-- Safety rules enforced inside the database (not only in the app).
-- Session variable @app_user_id is set by the API / seed script and is
-- written to the audit log so every change has a responsible user.
-- =====================================================================
USE aerocare;
SET @app_user_id = COALESCE(@app_user_id, NULL);

DELIMITER $$

-- =====================================================================
-- A. AIRCRAFT
-- =====================================================================

-- FR-21: an aircraft may only become "In Service" when it is airworthy.
DROP TRIGGER IF EXISTS trg_aircraft_before_release$$
CREATE TRIGGER trg_aircraft_before_release
BEFORE UPDATE ON aircraft
FOR EACH ROW
BEGIN
  DECLARE v_reason VARCHAR(1000);
  DECLARE v_msg    VARCHAR(128);

  IF NEW.status = 'In Service' AND OLD.status <> 'In Service' THEN
    IF OLD.status = 'Retired' THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A retired aircraft cannot return to service';
    END IF;

    SET v_reason = fn_airworthiness_reason(NEW.id);
    IF v_reason IS NOT NULL AND v_reason <> '' THEN
      SET v_msg = LEFT(CONCAT('Aircraft not airworthy: ', v_reason), 128);
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
  END IF;

  IF OLD.status = 'Retired' AND NEW.status <> 'Retired' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A retired aircraft cannot change status';
  END IF;
END$$

-- FR-24: audit every aircraft status change.
DROP TRIGGER IF EXISTS trg_aircraft_audit_status$$
CREATE TRIGGER trg_aircraft_audit_status
AFTER UPDATE ON aircraft
FOR EACH ROW
BEGIN
  IF NEW.status <> OLD.status THEN
    INSERT INTO audit_log (table_name, record_id, action, field_name, old_value, new_value, changed_by, reason)
    VALUES ('aircraft', NEW.id, 'UPDATE', 'status', OLD.status, NEW.status, @app_user_id, 'status change');
  END IF;
END$$

-- =====================================================================
-- B. FLIGHTS  (FR-22)
-- =====================================================================
DROP TRIGGER IF EXISTS trg_flight_before_insert$$
CREATE TRIGGER trg_flight_before_insert
BEFORE INSERT ON flights
FOR EACH ROW
BEGIN
  DECLARE v_status VARCHAR(20);

  SELECT status INTO v_status FROM aircraft WHERE id = NEW.aircraft_id;
  IF v_status IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Aircraft does not exist';
  END IF;
  IF v_status <> 'In Service' THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Aircraft is not In Service; flight logging is blocked';
  END IF;

  IF NEW.flight_cycles IS NULL OR NEW.flight_cycles < 1 THEN
    SET NEW.flight_cycles = 1;
  END IF;
END$$

-- Accumulate aircraft hours / cycles from the flight log.
DROP TRIGGER IF EXISTS trg_flight_after_insert$$
CREATE TRIGGER trg_flight_after_insert
AFTER INSERT ON flights
FOR EACH ROW
BEGIN
  UPDATE aircraft
     SET flight_hours  = flight_hours + NEW.flight_hours,
         flight_cycles = flight_cycles + NEW.flight_cycles
   WHERE id = NEW.aircraft_id;
END$$

-- =====================================================================
-- C. COMPONENT INSTALLATION HISTORY (FR-3, FR-4)
-- =====================================================================
DROP TRIGGER IF EXISTS trg_install_before_insert$$
CREATE TRIGGER trg_install_before_insert
BEFORE INSERT ON component_installations
FOR EACH ROW
BEGIN
  DECLARE v_ac_status VARCHAR(20);
  DECLARE v_comp_status VARCHAR(20);
  DECLARE v_ac_hours DECIMAL(10,1);
  DECLARE v_ac_cycles INT UNSIGNED;
  DECLARE v_open_install INT;

  SELECT status, flight_hours, flight_cycles
    INTO v_ac_status, v_ac_hours, v_ac_cycles
    FROM aircraft WHERE id = NEW.aircraft_id;

  IF v_ac_status IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Aircraft does not exist';
  END IF;
  IF v_ac_status = 'Retired' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cannot install a component on a retired aircraft';
  END IF;

  SELECT status INTO v_comp_status FROM components WHERE id = NEW.component_id;
  IF v_comp_status IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Component does not exist';
  END IF;
  IF v_comp_status = 'Scrapped' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A scrapped component cannot be installed';
  END IF;

  -- a component can only have one open installation
  SELECT COUNT(*) INTO v_open_install
    FROM component_installations
   WHERE component_id = NEW.component_id AND removed_at IS NULL;
  IF v_open_install > 0 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Component already has an open installation';
  END IF;

  IF NEW.installed_hours IS NULL THEN
    SET NEW.installed_hours = v_ac_hours;
  END IF;
  IF NEW.installed_cycles IS NULL THEN
    SET NEW.installed_cycles = v_ac_cycles;
  END IF;
END$$

DROP TRIGGER IF EXISTS trg_install_after_insert$$
CREATE TRIGGER trg_install_after_insert
AFTER INSERT ON component_installations
FOR EACH ROW
BEGIN
  UPDATE components SET status = 'Installed' WHERE id = NEW.component_id;
END$$

-- On removal: roll the flown hours/cycles into the component and raise a
-- life alert when the part is near or past its limit.
DROP TRIGGER IF EXISTS trg_install_after_update$$
CREATE TRIGGER trg_install_after_update
AFTER UPDATE ON component_installations
FOR EACH ROW
BEGIN
  DECLARE v_life DECIMAL(8,2);

  IF NEW.removed_at IS NOT NULL AND OLD.removed_at IS NULL THEN
    UPDATE components
       SET accumulated_hours  = accumulated_hours
                                + GREATEST(COALESCE(NEW.removed_hours, 0) - NEW.installed_hours, 0),
           accumulated_cycles = accumulated_cycles
                                + GREATEST(COALESCE(NEW.removed_cycles, 0) - NEW.installed_cycles, 0),
           status             = 'Removed'
     WHERE id = NEW.component_id;

    SET v_life = fn_component_life_pct(NEW.component_id);

    IF v_life >= 90 THEN
      INSERT INTO alerts (aircraft_id, component_id, severity, category, message)
      VALUES (NEW.aircraft_id, NEW.component_id,
              IF(v_life >= 100, 'Critical', 'High'),
              'Component Life',
              CONCAT('Component life used is ', v_life, '% - replacement required'));
    END IF;
  END IF;
END$$

-- FR-24: audit component status changes.
DROP TRIGGER IF EXISTS trg_component_audit_status$$
CREATE TRIGGER trg_component_audit_status
AFTER UPDATE ON components
FOR EACH ROW
BEGIN
  IF NEW.status <> OLD.status THEN
    INSERT INTO audit_log (table_name, record_id, action, field_name, old_value, new_value, changed_by, reason)
    VALUES ('components', NEW.id, 'UPDATE', 'status', OLD.status, NEW.status, @app_user_id, 'component status');
  END IF;
END$$

-- =====================================================================
-- D. WORK ORDERS (FR-6, FR-10, FR-11, FR-26)
-- =====================================================================
DROP TRIGGER IF EXISTS trg_wo_before_insert$$
CREATE TRIGGER trg_wo_before_insert
BEFORE INSERT ON work_orders
FOR EACH ROW
BEGIN
  IF NEW.status <> 'Open' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A work order must start in Open status';
  END IF;

  IF NEW.wo_number IS NULL OR NEW.wo_number = '' THEN
    SET NEW.wo_number = CONCAT('WO-', DATE_FORMAT(NOW(), '%Y%m%d'), '-',
                               LPAD(FLOOR(RAND() * 100000), 5, '0'));
  END IF;

  IF NEW.created_by IS NULL THEN
    SET NEW.created_by = @app_user_id;
  END IF;
END$$

DROP TRIGGER IF EXISTS trg_wo_before_update$$
CREATE TRIGGER trg_wo_before_update
BEFORE UPDATE ON work_orders
FOR EACH ROW
BEGIN
  DECLARE v_tech_active    BOOLEAN;
  DECLARE v_tech_expiry    DATE;
  DECLARE v_tech_is_insp   BOOLEAN;
  DECLARE v_req_skill      VARCHAR(40);
  DECLARE v_ok             INT;
  DECLARE v_msg            VARCHAR(128);

  -- identity of a work order is immutable
  IF NEW.aircraft_id <> OLD.aircraft_id
     OR (OLD.component_id IS NOT NULL AND NEW.component_id IS NOT NULL
         AND NEW.component_id <> OLD.component_id) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Aircraft/component of a work order cannot be changed';
  END IF;

  -- ---------- status workflow: forward only, Void allowed ----------
  IF NEW.status <> OLD.status THEN
    IF OLD.status IN ('Closed','Void') THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Closed or void work orders are immutable';
    END IF;

    IF NEW.status = 'Void' THEN
      IF NEW.void_reason IS NULL OR NEW.void_reason = '' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Voiding a work order requires a reason';
      END IF;
    ELSEIF NOT (
         (OLD.status = 'Open'        AND NEW.status = 'Assigned')
      OR (OLD.status = 'Assigned'    AND NEW.status = 'In Progress')
      OR (OLD.status = 'In Progress' AND NEW.status = 'Inspected')
      OR (OLD.status = 'Inspected'   AND NEW.status = 'Closed')
    ) THEN
      SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Illegal transition: only Open->Assigned->In Progress->Inspected->Closed (or Void)';
    END IF;
  END IF;

  -- ---------- technician assignment rules (FR-10) ----------
  IF NEW.assigned_technician_id IS NOT NULL
     AND (OLD.assigned_technician_id IS NULL
          OR NEW.assigned_technician_id <> OLD.assigned_technician_id) THEN

    IF OLD.status NOT IN ('Open','Assigned') THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Technician cannot be changed after work has started';
    END IF;

    SELECT is_active, license_expiry INTO v_tech_active, v_tech_expiry
      FROM technicians WHERE id = NEW.assigned_technician_id;

    IF v_tech_active IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Technician does not exist';
    END IF;
    IF v_tech_active = 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Technician is inactive';
    END IF;
    IF v_tech_expiry < CURDATE() THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Technician license has expired - assignment blocked';
    END IF;

    -- required skill comes from the component type, otherwise the task
    SET v_req_skill = NULL;
    IF NEW.component_id IS NOT NULL THEN
      SELECT ct.required_skill INTO v_req_skill
        FROM components c JOIN component_types ct ON ct.id = c.component_type_id
       WHERE c.id = NEW.component_id;
    END IF;
    IF v_req_skill IS NULL AND NEW.task_id IS NOT NULL THEN
      SELECT required_skill INTO v_req_skill FROM maintenance_tasks WHERE id = NEW.task_id;
    END IF;

    IF v_req_skill IS NOT NULL THEN
      SELECT COUNT(*) INTO v_ok FROM technician_skills
       WHERE technician_id = NEW.assigned_technician_id AND skill_code = v_req_skill;
      IF v_ok = 0 THEN
        SET v_msg = CONCAT('Required skill missing: ', v_req_skill);
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
      END IF;
    END IF;

    -- assigning a technician automatically moves Open -> Assigned
    IF OLD.status = 'Open' AND NEW.status = 'Open' THEN
      SET NEW.status = 'Assigned';
    END IF;
  END IF;

  IF NEW.status = 'Assigned' AND NEW.assigned_technician_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assign a technician before moving to Assigned';
  END IF;

  IF NEW.status = 'In Progress' AND NEW.assigned_technician_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A work order cannot start without a technician';
  END IF;

  -- ---------- inspector rules / dual sign-off (FR-11) ----------
  IF NEW.inspector_id IS NOT NULL
     AND (OLD.inspector_id IS NULL OR NEW.inspector_id <> OLD.inspector_id) THEN
    SELECT is_inspector, license_expiry INTO v_tech_is_insp, v_tech_expiry
      FROM technicians WHERE id = NEW.inspector_id;

    IF v_tech_is_insp IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inspector does not exist';
    END IF;
    IF v_tech_is_insp = 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Selected technician is not a certified inspector';
    END IF;
    IF v_tech_expiry < CURDATE() THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inspector license has expired';
    END IF;
    IF NEW.assigned_technician_id IS NOT NULL
       AND NEW.inspector_id = NEW.assigned_technician_id THEN
      SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Dual sign-off violated: inspector cannot be the performing technician';
    END IF;
  END IF;

  IF NEW.status = 'Inspected' THEN
    IF NEW.inspector_id IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'An inspection must be signed by an inspector';
    END IF;
    IF NEW.inspector_id = NEW.assigned_technician_id THEN
      SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Dual sign-off violated: inspector cannot be the performing technician';
    END IF;
  END IF;

  -- ---------- closing guards ----------
  IF NEW.status = 'Closed' AND OLD.status <> 'Closed' THEN
    IF NEW.inspector_id IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cannot close a work order without an inspector';
    END IF;
    SELECT COUNT(*) INTO v_ok FROM inspections
     WHERE work_order_id = NEW.id AND result = 'Pass';
    IF v_ok = 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cannot close: no passed inspection on record';
    END IF;
    SET NEW.closed_at = COALESCE(NEW.closed_at, NOW());
  END IF;

  IF OLD.status = 'Closed' AND (
       NEW.total_cost <> OLD.total_cost
    OR NEW.parts_cost <> OLD.parts_cost
    OR NEW.labor_cost <> OLD.labor_cost
    OR NEW.labor_hours <> OLD.labor_hours) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Costs of a closed work order are immutable';
  END IF;

  -- timestamps
  IF NEW.status = 'In Progress' AND OLD.status = 'Assigned' AND NEW.started_at IS NULL THEN
    SET NEW.started_at = NOW();
  END IF;
  IF NEW.status = 'Inspected' AND NEW.inspected_at IS NULL THEN
    SET NEW.inspected_at = NOW();
  END IF;
END$$

DROP TRIGGER IF EXISTS trg_wo_after_insert_audit$$
CREATE TRIGGER trg_wo_after_insert_audit
AFTER INSERT ON work_orders
FOR EACH ROW
BEGIN
  INSERT INTO audit_log (table_name, record_id, action, field_name, old_value, new_value, changed_by, reason)
  VALUES ('work_orders', NEW.id, 'INSERT', 'status', NULL, NEW.status, @app_user_id,
          CONCAT('work order opened: ', NEW.wo_number));
END$$

DROP TRIGGER IF EXISTS trg_wo_audit_status$$
CREATE TRIGGER trg_wo_audit_status
AFTER UPDATE ON work_orders
FOR EACH ROW
BEGIN
  IF NEW.status <> OLD.status THEN
    INSERT INTO audit_log (table_name, record_id, action, field_name, old_value, new_value, changed_by, reason)
    VALUES ('work_orders', NEW.id,
            IF(NEW.status = 'Closed', 'CLOSE', 'UPDATE'),
            'status', OLD.status, NEW.status, @app_user_id,
            CONCAT('work order ', NEW.wo_number));
  END IF;
END$$

DROP TRIGGER IF EXISTS trg_wo_block_delete$$
CREATE TRIGGER trg_wo_block_delete
BEFORE DELETE ON work_orders
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000'
    SET MESSAGE_TEXT = 'Safety records cannot be deleted; void the work order instead';
END$$

-- =====================================================================
-- E. WORK ORDER PARTS (FR-13, FR-15)
-- =====================================================================
DROP TRIGGER IF EXISTS trg_wop_before_insert$$
CREATE TRIGGER trg_wop_before_insert
BEFORE INSERT ON work_order_parts
FOR EACH ROW
BEGIN
  DECLARE v_part_type BIGINT UNSIGNED;
  DECLARE v_wo_type   BIGINT UNSIGNED DEFAULT NULL;
  DECLARE v_stock     INT;
  DECLARE v_price     DECIMAL(10,2);

  SELECT component_type_id, stock_qty, unit_price
    INTO v_part_type, v_stock, v_price
    FROM parts WHERE id = NEW.part_id;

  IF v_part_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Part does not exist';
  END IF;

  SELECT c.component_type_id INTO v_wo_type
    FROM work_orders wo
    LEFT JOIN components c ON c.id = wo.component_id
   WHERE wo.id = NEW.work_order_id;

  IF v_wo_type IS NOT NULL AND v_wo_type <> v_part_type THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Part is not compatible with the component type of this work order';
  END IF;

  IF NEW.quantity > v_stock THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Requested quantity exceeds available stock';
  END IF;

  -- price snapshot at the moment the part is allocated to the work order
  IF NEW.unit_price IS NULL OR NEW.unit_price = 0 THEN
    SET NEW.unit_price = v_price;
  END IF;
END$$

DROP TRIGGER IF EXISTS trg_wop_block_delete$$
CREATE TRIGGER trg_wop_block_delete
BEFORE DELETE ON work_order_parts
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Work order part lines cannot be deleted';
END$$

-- =====================================================================
-- F. SENSOR MONITORING (FR-16, FR-17)
-- =====================================================================
DROP TRIGGER IF EXISTS trg_reading_before_insert$$
CREATE TRIGGER trg_reading_before_insert
BEFORE INSERT ON sensor_readings
FOR EACH ROW
BEGIN
  DECLARE v_type_id BIGINT UNSIGNED;
  DECLARE v_base    DECIMAL(10,2);
  DECLARE v_wl      DECIMAL(10,2);
  DECLARE v_wh      DECIMAL(10,2);
  DECLARE v_cl      DECIMAL(10,2);
  DECLARE v_ch      DECIMAL(10,2);
  DECLARE v_installed INT;

  SELECT c.component_type_id INTO v_type_id
    FROM components c WHERE c.id = NEW.component_id;
  IF v_type_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Component does not exist';
  END IF;

  SELECT COUNT(*) INTO v_installed
    FROM component_installations
   WHERE component_id = NEW.component_id
     AND aircraft_id = NEW.aircraft_id
     AND removed_at IS NULL;
  IF v_installed = 0 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Component is not installed on that aircraft';
  END IF;

  SELECT baseline_value, warning_low, warning_high, critical_low, critical_high
    INTO v_base, v_wl, v_wh, v_cl, v_ch
    FROM sensor_baselines
   WHERE component_type_id = v_type_id AND sensor_type = NEW.sensor_type;

  IF v_base IS NULL THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'No sensor baseline defined for this component type and sensor';
  END IF;

  SET NEW.deviation_pct = ROUND((NEW.reading_value - v_base) / v_base * 100, 2);

  IF NEW.reading_value >= v_ch OR NEW.reading_value <= v_cl THEN
    SET NEW.reading_status = 'Critical';
  ELSEIF NEW.reading_value >= v_wh OR NEW.reading_value <= v_wl THEN
    SET NEW.reading_status = 'High';
  ELSE
    SET NEW.reading_status = 'Normal';
  END IF;
END$$

-- FR-17: crossing a threshold automatically raises an alert.
DROP TRIGGER IF EXISTS trg_reading_after_insert$$
CREATE TRIGGER trg_reading_after_insert
AFTER INSERT ON sensor_readings
FOR EACH ROW
BEGIN
  DECLARE v_base DECIMAL(10,2);
  DECLARE v_unit VARCHAR(12);
  DECLARE v_msg  VARCHAR(500);

  IF NEW.reading_status <> 'Normal' THEN
    SELECT b.baseline_value, b.unit INTO v_base, v_unit
      FROM components c
      JOIN sensor_baselines b
        ON b.component_type_id = c.component_type_id
       AND b.sensor_type = NEW.sensor_type
     WHERE c.id = NEW.component_id;

    SET v_msg = CONCAT(NEW.sensor_type, ' reading ', NEW.reading_value, ' ', v_unit,
                       ' is ', NEW.reading_status, ' (baseline ', v_base, ' ', v_unit, ')');

    INSERT INTO alerts (aircraft_id, component_id, reading_id, severity, category, message)
    VALUES (NEW.aircraft_id, NEW.component_id, NEW.id, NEW.reading_status, 'Sensor', v_msg);
  END IF;
END$$

-- FR-20: a Critical alert automatically grounds the aircraft.
DROP TRIGGER IF EXISTS trg_alert_after_insert$$
CREATE TRIGGER trg_alert_after_insert
AFTER INSERT ON alerts
FOR EACH ROW
BEGIN
  IF NEW.severity = 'Critical' AND NEW.aircraft_id IS NOT NULL THEN
    UPDATE aircraft
       SET status = 'Grounded'
     WHERE id = NEW.aircraft_id
       AND status = 'In Service';
  END IF;
END$$

-- FR-24: audit alert status changes.
DROP TRIGGER IF EXISTS trg_alert_audit_status$$
CREATE TRIGGER trg_alert_audit_status
AFTER UPDATE ON alerts
FOR EACH ROW
BEGIN
  IF NEW.status <> OLD.status THEN
    INSERT INTO audit_log (table_name, record_id, action, field_name, old_value, new_value, changed_by, reason)
    VALUES ('alerts', NEW.id, 'UPDATE', 'status', OLD.status, NEW.status, @app_user_id,
            CONCAT('alert ID ', NEW.id));
  END IF;
END$$

-- =====================================================================
-- G. INVENTORY (FR-14)
-- =====================================================================
DROP TRIGGER IF EXISTS trg_part_stock_alert$$
CREATE TRIGGER trg_part_stock_alert
AFTER UPDATE ON parts
FOR EACH ROW
BEGIN
  IF NEW.stock_qty < NEW.min_stock THEN
    IF NOT EXISTS (SELECT 1 FROM alerts
                    WHERE part_id = NEW.id
                      AND category = 'Inventory'
                      AND status IN ('Open','Acknowledged')) THEN
      INSERT INTO alerts (part_id, severity, category, message)
      VALUES (NEW.id, 'High', 'Inventory',
              CONCAT('Stock for part ', NEW.part_number, ' is ', NEW.stock_qty,
                     ' which is below the minimum of ', NEW.min_stock));
    END IF;
  ELSEIF NEW.stock_qty >= NEW.min_stock AND OLD.stock_qty < OLD.min_stock THEN
    UPDATE alerts
       SET status = 'Resolved', resolved_at = NOW(), resolved_by = @app_user_id
     WHERE part_id = NEW.id AND category = 'Inventory'
       AND status IN ('Open','Acknowledged');
  END IF;
END$$

-- =====================================================================
-- H. IMMUTABLE SAFETY / AUDIT RECORDS (FR-26)
-- =====================================================================
DROP TRIGGER IF EXISTS trg_insp_block_delete$$
CREATE TRIGGER trg_insp_block_delete
BEFORE DELETE ON inspections
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inspection records cannot be deleted';
END$$

DROP TRIGGER IF EXISTS trg_failure_block_delete$$
CREATE TRIGGER trg_failure_block_delete
BEFORE DELETE ON failures
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Failure records cannot be deleted';
END$$

DROP TRIGGER IF EXISTS trg_stock_block_delete$$
CREATE TRIGGER trg_stock_block_delete
BEFORE DELETE ON stock_movements
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Stock movement records cannot be deleted';
END$$

DROP TRIGGER IF EXISTS trg_audit_block_update$$
CREATE TRIGGER trg_audit_block_update
BEFORE UPDATE ON audit_log
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Audit log is immutable';
END$$

DROP TRIGGER IF EXISTS trg_audit_block_delete$$
CREATE TRIGGER trg_audit_block_delete
BEFORE DELETE ON audit_log
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Audit log is immutable';
END$$

DELIMITER ;
