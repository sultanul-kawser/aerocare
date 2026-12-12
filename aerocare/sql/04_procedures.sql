-- =====================================================================
-- AeroCare : 04_procedures.sql
-- Transactions and business operations (flight logging, assignments,
-- inspection, work order closing, aircraft release, stock receipt).
-- =====================================================================
USE aerocare;

DELIMITER $$

-- ---------------------------------------------------------------------
-- Create a work order (always starts in Open).
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_create_work_order$$
CREATE PROCEDURE sp_create_work_order(
  IN  p_aircraft_id   BIGINT UNSIGNED,
  IN  p_component_id  BIGINT UNSIGNED,
  IN  p_task_id       BIGINT UNSIGNED,
  IN  p_directive_id  BIGINT UNSIGNED,
  IN  p_wo_type       VARCHAR(20),
  IN  p_title         VARCHAR(160),
  IN  p_description   VARCHAR(500),
  IN  p_priority      VARCHAR(10),
  OUT p_wo_id         BIGINT UNSIGNED
)
BEGIN
  DECLARE v_number VARCHAR(20);
  DECLARE v_next   BIGINT UNSIGNED;

  IF NOT EXISTS (SELECT 1 FROM aircraft WHERE id = p_aircraft_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Aircraft does not exist';
  END IF;

  SELECT COALESCE(MAX(id), 0) + 1 INTO v_next FROM work_orders;
  SET v_number = CONCAT('WO-', DATE_FORMAT(NOW(), '%Y%m'), '-', LPAD(v_next, 5, '0'));

  INSERT INTO work_orders
    (wo_number, aircraft_id, component_id, task_id, directive_id,
     wo_type, title, description, status, priority, created_by)
  VALUES
    (v_number, p_aircraft_id, p_component_id, p_task_id, p_directive_id,
     COALESCE(p_wo_type, 'Unscheduled'), p_title, p_description, 'Open',
     COALESCE(p_priority, 'Normal'), @app_user_id);

  SET p_wo_id = LAST_INSERT_ID();
END$$

-- ---------------------------------------------------------------------
-- FR-10 : assign a technician. Rejects expired licenses and missing
-- skills (the trigger enforces the same rule for direct SQL updates).
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_assign_work_order$$
CREATE PROCEDURE sp_assign_work_order(
  IN p_wo_id   BIGINT UNSIGNED,
  IN p_tech_id BIGINT UNSIGNED,
  IN p_user_id BIGINT UNSIGNED
)
BEGIN
  DECLARE v_status  VARCHAR(20);
  DECLARE v_comp    BIGINT UNSIGNED;
  DECLARE v_task    BIGINT UNSIGNED;
  DECLARE v_skill   VARCHAR(40);
  DECLARE v_name    VARCHAR(80);
  DECLARE v_rate    DECIMAL(8,2);
  DECLARE v_expiry  DATE;
  DECLARE v_active  BOOLEAN;
  DECLARE v_msg     VARCHAR(128);

  SELECT status, component_id, task_id INTO v_status, v_comp, v_task
    FROM work_orders WHERE id = p_wo_id FOR UPDATE;

  IF v_status IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Work order does not exist';
  END IF;
  IF v_status <> 'Open' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only Open work orders can be assigned';
  END IF;

  SELECT full_name, hourly_rate, license_expiry, is_active
    INTO v_name, v_rate, v_expiry, v_active
    FROM technicians WHERE id = p_tech_id;

  IF v_name IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Technician does not exist';
  END IF;
  IF v_active = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Technician is inactive';
  END IF;
  IF v_expiry < CURDATE() THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Technician license has expired - assignment blocked';
  END IF;

  SET v_skill = NULL;
  IF v_comp IS NOT NULL THEN
    SELECT ct.required_skill INTO v_skill
      FROM components c JOIN component_types ct ON ct.id = c.component_type_id
     WHERE c.id = v_comp;
  END IF;
  IF v_skill IS NULL AND v_task IS NOT NULL THEN
    SELECT required_skill INTO v_skill FROM maintenance_tasks WHERE id = v_task;
  END IF;
  IF v_skill IS NOT NULL AND NOT EXISTS (
       SELECT 1 FROM technician_skills
        WHERE technician_id = p_tech_id AND skill_code = v_skill) THEN
    SET v_msg = CONCAT('Required skill missing: ', v_skill);
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  UPDATE work_orders
     SET assigned_technician_id = p_tech_id,
         labor_rate = v_rate,
         status = 'Assigned'
   WHERE id = p_wo_id;

  INSERT INTO audit_log (table_name, record_id, action, field_name, old_value, new_value, changed_by, reason)
  VALUES ('work_orders', p_wo_id, 'ASSIGN', 'assigned_technician_id', NULL, v_name,
          p_user_id, 'technician assigned');
END$$

-- ---------------------------------------------------------------------
-- Assign -> In Progress
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_start_work_order$$
CREATE PROCEDURE sp_start_work_order(
  IN p_wo_id BIGINT UNSIGNED
)
BEGIN
  DECLARE v_status VARCHAR(20);
  SELECT status INTO v_status FROM work_orders WHERE id = p_wo_id FOR UPDATE;
  IF v_status IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Work order does not exist';
  END IF;
  IF v_status <> 'Assigned' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only Assigned work orders can be started';
  END IF;

  UPDATE work_orders SET status = 'In Progress', started_at = NOW() WHERE id = p_wo_id;
END$$

-- ---------------------------------------------------------------------
-- FR-11 : dual sign-off. The inspector must be certified, licensed and
-- must not be the technician who performed the work.
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_inspect_work_order$$
CREATE PROCEDURE sp_inspect_work_order(
  IN  p_wo_id       BIGINT UNSIGNED,
  IN  p_inspector_id BIGINT UNSIGNED,
  IN  p_result      VARCHAR(10),
  IN  p_remarks     VARCHAR(500),
  OUT p_inspection_id BIGINT UNSIGNED
)
BEGIN
  DECLARE v_status   VARCHAR(20);
  DECLARE v_tech     BIGINT UNSIGNED;
  DECLARE v_aircraft BIGINT UNSIGNED;
  DECLARE v_comp     BIGINT UNSIGNED;
  DECLARE v_number   VARCHAR(20);
  DECLARE v_is_insp  BOOLEAN;
  DECLARE v_expiry   DATE;
  DECLARE v_active   BOOLEAN;
  DECLARE v_sig      CHAR(64);

  SELECT status, assigned_technician_id, aircraft_id, component_id, wo_number
    INTO v_status, v_tech, v_aircraft, v_comp, v_number
    FROM work_orders WHERE id = p_wo_id FOR UPDATE;

  IF v_status IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Work order does not exist';
  END IF;
  IF v_status <> 'In Progress' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only In Progress work orders can be inspected';
  END IF;

  SELECT is_inspector, license_expiry, is_active
    INTO v_is_insp, v_expiry, v_active
    FROM technicians WHERE id = p_inspector_id;

  IF v_is_insp IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inspector does not exist';
  END IF;
  IF v_is_insp = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Selected technician is not a certified inspector';
  END IF;
  IF v_active = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inspector is inactive';
  END IF;
  IF v_expiry < CURDATE() THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inspector license has expired';
  END IF;
  IF p_inspector_id = v_tech THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Dual sign-off violated: inspector cannot be the performing technician';
  END IF;

  SET v_sig = SHA2(CONCAT(p_wo_id, '|', p_inspector_id, '|', NOW(), '|',
                          COALESCE(p_result, ''), '|', COALESCE(p_remarks, '')), 256);

  INSERT INTO inspections (work_order_id, inspector_id, result, remarks, signature_hash)
  VALUES (p_wo_id, p_inspector_id, p_result, p_remarks, v_sig);

  SET p_inspection_id = LAST_INSERT_ID();

  IF p_result = 'Pass' THEN
    UPDATE work_orders
       SET status = 'Inspected',
           inspector_id = p_inspector_id,
           inspected_at = NOW()
     WHERE id = p_wo_id;
  ELSE
    INSERT INTO alerts (aircraft_id, component_id, work_order_id, severity, category, message)
    VALUES (v_aircraft, v_comp, p_wo_id, 'High', 'Maintenance',
            CONCAT('Inspection failed for work order ', v_number, ' - rework required'));
  END IF;
END$$

-- ---------------------------------------------------------------------
-- FR-7 : close a work order as ONE transaction.
--   * verify a passed inspection exists
--   * verify stock for every allocated part
--   * deduct stock + write stock movements (price snapshot)
--   * calculate labor / parts / total cost
--   * resolve related alerts
--   * close the order, complete the schedule and record compliance
-- Any failure rolls everything back.
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_close_work_order$$
CREATE PROCEDURE sp_close_work_order(
  IN  p_wo_id     BIGINT UNSIGNED,
  IN  p_user_id   BIGINT UNSIGNED,
  OUT p_total_cost DECIMAL(12,2)
)
BEGIN
  DECLARE v_status    VARCHAR(20);
  DECLARE v_aircraft  BIGINT UNSIGNED;
  DECLARE v_comp      BIGINT UNSIGNED;
  DECLARE v_task      BIGINT UNSIGNED;
  DECLARE v_directive BIGINT UNSIGNED;
  DECLARE v_number    VARCHAR(20);
  DECLARE v_hours     DECIMAL(6,2);
  DECLARE v_rate      DECIMAL(8,2);
  DECLARE v_labor     DECIMAL(12,2);
  DECLARE v_parts     DECIMAL(12,2);
  DECLARE v_short     INT;
  DECLARE v_inspector BIGINT UNSIGNED;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  SELECT status, aircraft_id, component_id, task_id, directive_id, wo_number,
         labor_hours, labor_rate, inspector_id
    INTO v_status, v_aircraft, v_comp, v_task, v_directive, v_number,
         v_hours, v_rate, v_inspector
    FROM work_orders WHERE id = p_wo_id FOR UPDATE;

  IF v_status IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Work order does not exist';
  END IF;
  IF v_status <> 'Inspected' THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Only Inspected work orders can be closed';
  END IF;
  IF v_inspector IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Work order has no inspector sign-off';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM inspections
                  WHERE work_order_id = p_wo_id AND result = 'Pass') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No passed inspection on record';
  END IF;

  -- stock availability check
  SELECT COUNT(*) INTO v_short
    FROM work_order_parts wop
    JOIN parts p ON p.id = wop.part_id
   WHERE wop.work_order_id = p_wo_id
     AND p.stock_qty < wop.quantity;
  IF v_short > 0 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Insufficient stock for one or more allocated parts';
  END IF;

  -- issue stock, writing a movement row with the price snapshot
  INSERT INTO stock_movements
    (part_id, movement_type, quantity, unit_price, work_order_id, reference_note, created_by)
  SELECT wop.part_id, 'Issue', wop.quantity, wop.unit_price, p_wo_id,
         CONCAT('Issued to work order ', v_number), p_user_id
    FROM work_order_parts wop
   WHERE wop.work_order_id = p_wo_id;

  UPDATE parts p
    JOIN (SELECT part_id, SUM(quantity) AS qty
            FROM work_order_parts
           WHERE work_order_id = p_wo_id
           GROUP BY part_id) d ON d.part_id = p.id
     SET p.stock_qty = p.stock_qty - d.qty;

  -- cost calculation
  SELECT COALESCE(SUM(quantity * unit_price), 0) INTO v_parts
    FROM work_order_parts WHERE work_order_id = p_wo_id;
  SET v_labor = ROUND(v_hours * v_rate, 2);
  SET p_total_cost = ROUND(v_parts + v_labor, 2);

  UPDATE work_orders
     SET status = 'Closed',
         parts_cost = v_parts,
         labor_cost = v_labor,
         total_cost = p_total_cost,
         closed_at = NOW()
   WHERE id = p_wo_id;

  -- complete the linked maintenance schedule (FR-5)
  IF v_task IS NOT NULL THEN
    UPDATE maintenance_schedules
       SET completed_at = NOW(), work_order_id = p_wo_id
     WHERE aircraft_id = v_aircraft
       AND task_id = v_task
       AND completed_at IS NULL;
  END IF;

  -- record directive compliance (FR-8)
  IF v_directive IS NOT NULL THEN
    INSERT INTO directive_compliance (directive_id, aircraft_id, complied_at, work_order_id, note)
    VALUES (v_directive, v_aircraft, CURDATE(), p_wo_id, CONCAT('Closed via ', v_number))
    ON DUPLICATE KEY UPDATE complied_at = VALUES(complied_at),
                            work_order_id = VALUES(work_order_id);
  END IF;

  -- resolve every open alert that relates to this component / work order
  UPDATE alerts
     SET status = 'Resolved',
         resolved_at = NOW(),
         resolved_by = p_user_id,
         work_order_id = COALESCE(work_order_id, p_wo_id)
   WHERE status IN ('Open', 'Acknowledged')
     AND aircraft_id = v_aircraft
     AND (work_order_id = p_wo_id
          OR (v_comp IS NOT NULL AND component_id = v_comp));

  INSERT INTO audit_log (table_name, record_id, action, old_value, new_value, changed_by, reason)
  VALUES ('work_orders', p_wo_id, 'CLOSE', 'Inspected', 'Closed', p_user_id,
          CONCAT('closed transaction, total cost ', p_total_cost));

  COMMIT;
END$$

-- ---------------------------------------------------------------------
-- FR-21 : release an aircraft, but only when the database says it is
-- airworthy. The BEFORE UPDATE trigger repeats the same check.
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_release_aircraft$$
CREATE PROCEDURE sp_release_aircraft(
  IN p_aircraft_id BIGINT UNSIGNED,
  IN p_user_id     BIGINT UNSIGNED
)
BEGIN
  DECLARE v_status VARCHAR(20);
  DECLARE v_reason VARCHAR(1000);
  DECLARE v_msg    VARCHAR(128);

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  SELECT status INTO v_status FROM aircraft WHERE id = p_aircraft_id FOR UPDATE;
  IF v_status IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Aircraft does not exist';
  END IF;
  IF v_status = 'Retired' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A retired aircraft cannot be released';
  END IF;

  SET v_reason = fn_airworthiness_reason(p_aircraft_id);
  IF v_reason IS NOT NULL AND v_reason <> '' THEN
    SET v_msg = LEFT(CONCAT('Aircraft not airworthy: ', v_reason), 128);
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  UPDATE aircraft SET status = 'In Service' WHERE id = p_aircraft_id;

  INSERT INTO audit_log (table_name, record_id, action, old_value, new_value, changed_by, reason)
  VALUES ('aircraft', p_aircraft_id, 'RELEASE', v_status, 'In Service', p_user_id,
          'released after airworthiness check');

  COMMIT;
END$$

-- ---------------------------------------------------------------------
-- Manual grounding with an audit reason.
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_ground_aircraft$$
CREATE PROCEDURE sp_ground_aircraft(
  IN p_aircraft_id BIGINT UNSIGNED,
  IN p_reason      VARCHAR(200),
  IN p_user_id     BIGINT UNSIGNED
)
BEGIN
  DECLARE v_status VARCHAR(20);

  SELECT status INTO v_status FROM aircraft WHERE id = p_aircraft_id FOR UPDATE;
  IF v_status IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Aircraft does not exist';
  END IF;
  IF v_status = 'Retired' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A retired aircraft cannot be grounded';
  END IF;

  UPDATE aircraft SET status = 'Grounded' WHERE id = p_aircraft_id;

  INSERT INTO audit_log (table_name, record_id, action, old_value, new_value, changed_by, reason)
  VALUES ('aircraft', p_aircraft_id, 'GROUND', v_status, 'Grounded', p_user_id,
          LEFT(COALESCE(p_reason, 'manual grounding'), 255));
END$$

-- ---------------------------------------------------------------------
-- FR-22 : log a flight through a transaction. Blocked unless In Service.
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_log_flight$$
CREATE PROCEDURE sp_log_flight(
  IN  p_aircraft_id   BIGINT UNSIGNED,
  IN  p_flight_number VARCHAR(12),
  IN  p_date          DATE,
  IN  p_departure     CHAR(4),
  IN  p_arrival       CHAR(4),
  IN  p_hours         DECIMAL(5,2),
  IN  p_cycles        INT UNSIGNED,
  IN  p_user_id       BIGINT UNSIGNED,
  OUT p_flight_id     BIGINT UNSIGNED
)
BEGIN
  DECLARE v_status VARCHAR(20);

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  SELECT status INTO v_status FROM aircraft WHERE id = p_aircraft_id FOR UPDATE;
  IF v_status IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Aircraft does not exist';
  END IF;
  IF v_status <> 'In Service' THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Aircraft is not In Service; flight logging is blocked';
  END IF;

  INSERT INTO flights (aircraft_id, flight_number, flight_date, departure_airport,
                       arrival_airport, flight_hours, flight_cycles, created_by)
  VALUES (p_aircraft_id, p_flight_number, COALESCE(p_date, CURDATE()),
          p_departure, p_arrival, p_hours, COALESCE(p_cycles, 1), p_user_id);

  SET p_flight_id = LAST_INSERT_ID();

  INSERT INTO audit_log (table_name, record_id, action, field_name, old_value, new_value, changed_by, reason)
  VALUES ('flights', p_flight_id, 'INSERT', 'flight_hours', NULL, p_hours, p_user_id,
          CONCAT('flight ', p_flight_number, ' logged'));

  COMMIT;
END$$

-- ---------------------------------------------------------------------
-- Stock receipt (inventory replenishment).
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_receive_stock$$
CREATE PROCEDURE sp_receive_stock(
  IN p_part_id BIGINT UNSIGNED,
  IN p_qty     INT,
  IN p_user_id BIGINT UNSIGNED,
  IN p_note    VARCHAR(200)
)
BEGIN
  DECLARE v_price DECIMAL(10,2);

  IF p_qty <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Receipt quantity must be positive';
  END IF;

  SELECT unit_price INTO v_price FROM parts WHERE id = p_part_id FOR UPDATE;
  IF v_price IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Part does not exist';
  END IF;

  START TRANSACTION;
  UPDATE parts SET stock_qty = stock_qty + p_qty WHERE id = p_part_id;
  INSERT INTO stock_movements (part_id, movement_type, quantity, unit_price,
                               reference_note, created_by)
  VALUES (p_part_id, 'Receipt', p_qty, v_price, COALESCE(p_note, 'manual receipt'), p_user_id);
  COMMIT;
END$$

-- ---------------------------------------------------------------------
-- Resolve / acknowledge an alert.
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_resolve_alert$$
CREATE PROCEDURE sp_resolve_alert(
  IN p_alert_id BIGINT UNSIGNED,
  IN p_user_id  BIGINT UNSIGNED,
  IN p_note     VARCHAR(200)
)
BEGIN
  IF NOT EXISTS (SELECT 1 FROM alerts WHERE id = p_alert_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Alert does not exist';
  END IF;

  UPDATE alerts
     SET status = 'Resolved', resolved_at = NOW(), resolved_by = p_user_id
   WHERE id = p_alert_id AND status <> 'Resolved';

  INSERT INTO audit_log (table_name, record_id, action, field_name, old_value, new_value, changed_by, reason)
  VALUES ('alerts', p_alert_id, 'UPDATE', 'status', 'Open', 'Resolved', p_user_id,
          LEFT(COALESCE(p_note, 'alert resolved'), 255));
END$$

-- ---------------------------------------------------------------------
-- Allocate a part to a work order (compatibility checked by trigger).
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_add_work_order_part$$
CREATE PROCEDURE sp_add_work_order_part(
  IN p_wo_id   BIGINT UNSIGNED,
  IN p_part_id BIGINT UNSIGNED,
  IN p_qty     INT
)
BEGIN
  DECLARE v_status VARCHAR(20);
  DECLARE v_stock  INT;
  DECLARE v_alloc  INT;

  IF p_qty IS NULL OR p_qty <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Quantity must be positive';
  END IF;

  SELECT status INTO v_status FROM work_orders WHERE id = p_wo_id;
  IF v_status IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Work order does not exist';
  END IF;
  IF v_status NOT IN ('Open','Assigned','In Progress') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Parts can only be added before inspection';
  END IF;

  SELECT stock_qty INTO v_stock FROM parts WHERE id = p_part_id;
  IF v_stock IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Part does not exist';
  END IF;

  SELECT COALESCE(quantity, 0) INTO v_alloc
    FROM work_order_parts WHERE work_order_id = p_wo_id AND part_id = p_part_id
   LIMIT 1;
  SET v_alloc = COALESCE(v_alloc, 0);

  IF v_alloc + p_qty > v_stock THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Allocation exceeds available stock';
  END IF;

  INSERT INTO work_order_parts (work_order_id, part_id, quantity, unit_price)
  SELECT p_wo_id, p.id, p_qty, p.unit_price FROM parts p WHERE p.id = p_part_id
  ON DUPLICATE KEY UPDATE quantity = quantity + p_qty;
END$$

-- ---------------------------------------------------------------------
-- Install / remove a component (keeps the history + life counters).
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_install_component$$
CREATE PROCEDURE sp_install_component(
  IN  p_component_id BIGINT UNSIGNED,
  IN  p_aircraft_id  BIGINT UNSIGNED,
  IN  p_position     VARCHAR(40),
  IN  p_date         DATE,
  IN  p_user_id      BIGINT UNSIGNED,
  OUT p_install_id   BIGINT UNSIGNED
)
BEGIN
  DECLARE v_hours  DECIMAL(10,1);
  DECLARE v_cycles INT UNSIGNED;

  SELECT flight_hours, flight_cycles INTO v_hours, v_cycles
    FROM aircraft WHERE id = p_aircraft_id;
  IF v_hours IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Aircraft does not exist';
  END IF;

  INSERT INTO component_installations
    (component_id, aircraft_id, mount_position, installed_at,
     installed_hours, installed_cycles, remarks)
  VALUES
    (p_component_id, p_aircraft_id, p_position, COALESCE(p_date, CURDATE()),
     v_hours, v_cycles, 'installed');

  SET p_install_id = LAST_INSERT_ID();

  INSERT INTO audit_log (table_name, record_id, action, field_name, old_value, new_value, changed_by, reason)
  VALUES ('component_installations', p_install_id, 'INSERT', 'aircraft_id', NULL, p_aircraft_id,
          p_user_id, CONCAT('component ', p_component_id, ' installed at ', p_position));
END$$

DROP PROCEDURE IF EXISTS sp_remove_component$$
CREATE PROCEDURE sp_remove_component(
  IN p_install_id BIGINT UNSIGNED,
  IN p_aircraft_id BIGINT UNSIGNED,
  IN p_user_id    BIGINT UNSIGNED
)
BEGIN
  DECLARE v_hours  DECIMAL(10,1);
  DECLARE v_cycles INT UNSIGNED;

  SELECT flight_hours, flight_cycles INTO v_hours, v_cycles
    FROM aircraft WHERE id = p_aircraft_id;

  UPDATE component_installations
     SET removed_at = CURDATE(), removed_hours = v_hours, removed_cycles = v_cycles
   WHERE id = p_install_id AND removed_at IS NULL;

  IF ROW_COUNT() = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Open installation not found';
  END IF;

  INSERT INTO audit_log (table_name, record_id, action, field_name, old_value, new_value, changed_by, reason)
  VALUES ('component_installations', p_install_id, 'UPDATE', 'removed_at', NULL, CURDATE(),
          p_user_id, 'component removed from aircraft');
END$$

DELIMITER ;
