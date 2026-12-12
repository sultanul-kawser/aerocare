-- =====================================================================
-- AeroCare : Aircraft Maintenance & Safety Management System
-- 01_schema.sql : Database, tables, keys, constraints (3NF)
-- Target: MySQL 8.0 / MariaDB 10.4+ (tested on MariaDB 10.11)
-- =====================================================================

DROP DATABASE IF EXISTS aerocare;
CREATE DATABASE aerocare
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;
USE aerocare;

SET NAMES utf8mb4;
SET FOREIGN_KEY_CHECKS = 1;

-- ---------------------------------------------------------------------
-- 1. Fleet
-- ---------------------------------------------------------------------
CREATE TABLE aircraft_models (
  id              BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  manufacturer    VARCHAR(60)  NOT NULL,
  model_name      VARCHAR(60)  NOT NULL,
  aircraft_category ENUM('Narrow-body','Wide-body','Regional','Turboprop') NOT NULL,
  CONSTRAINT uq_model_name UNIQUE (model_name),
  CONSTRAINT chk_model_name CHECK (CHAR_LENGTH(model_name) >= 2)
) ENGINE=InnoDB;

CREATE TABLE aircraft (
  id              BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  registration    VARCHAR(12)  NOT NULL,
  model_id        BIGINT UNSIGNED NOT NULL,
  msn             VARCHAR(20)  NOT NULL,
  status          ENUM('In Service','Grounded','Maintenance','Retired') NOT NULL DEFAULT 'In Service',
  flight_hours    DECIMAL(10,1) NOT NULL DEFAULT 0,
  flight_cycles   INT UNSIGNED  NOT NULL DEFAULT 0,
  entry_into_service DATE NULL,
  created_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT uq_aircraft_reg UNIQUE (registration),
  CONSTRAINT uq_aircraft_msn UNIQUE (msn),
  CONSTRAINT fk_aircraft_model FOREIGN KEY (model_id) REFERENCES aircraft_models(id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT chk_aircraft_hours  CHECK (flight_hours >= 0),
  CONSTRAINT chk_aircraft_cycles CHECK (flight_cycles >= 0)
) ENGINE=InnoDB;
CREATE INDEX ix_aircraft_model_status ON aircraft (model_id, status);

-- ---------------------------------------------------------------------
-- 2. Components / life limited parts
-- ---------------------------------------------------------------------
CREATE TABLE component_types (
  id                    BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  type_name             VARCHAR(80) NOT NULL,
  category              ENUM('Engine','Landing Gear','Hydraulics','Avionics','APU','Brakes','Airframe','Other') NOT NULL,
  service_limit_hours   DECIMAL(10,1) NOT NULL,
  service_limit_cycles  INT UNSIGNED  NOT NULL,
  calendar_limit_days   INT UNSIGNED  NULL,
  required_skill        VARCHAR(40) NULL,
  description           VARCHAR(255) NULL,
  CONSTRAINT uq_component_type UNIQUE (type_name),
  CONSTRAINT chk_type_limits CHECK (service_limit_hours > 0 AND service_limit_cycles > 0)
) ENGINE=InnoDB;

CREATE TABLE components (
  id                 BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  serial_number      VARCHAR(40) NOT NULL,
  component_type_id  BIGINT UNSIGNED NOT NULL,
  manufacture_date   DATE NULL,
  life_limit_date    DATE NULL,
  accumulated_hours  DECIMAL(10,1) NOT NULL DEFAULT 0,
  accumulated_cycles INT UNSIGNED NOT NULL DEFAULT 0,
  status             ENUM('Installed','In Stock','Removed','Scrapped','Expired') NOT NULL DEFAULT 'In Stock',
  notes              VARCHAR(255) NULL,
  created_at         DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT uq_component_serial UNIQUE (serial_number),
  CONSTRAINT fk_component_type FOREIGN KEY (component_type_id) REFERENCES component_types(id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT chk_component_hours  CHECK (accumulated_hours >= 0),
  CONSTRAINT chk_component_cycles CHECK (accumulated_cycles >= 0)
) ENGINE=InnoDB;
CREATE INDEX ix_component_type_status ON components (component_type_id, status);

CREATE TABLE component_installations (
  id                    BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  component_id          BIGINT UNSIGNED NOT NULL,
  aircraft_id           BIGINT UNSIGNED NOT NULL,
  mount_position        VARCHAR(40) NOT NULL,
  installed_at          DATE NOT NULL,
  installed_hours       DECIMAL(10,1) NOT NULL,
  installed_cycles      INT UNSIGNED  NOT NULL,
  removed_at            DATE NULL,
  removed_hours         DECIMAL(10,1) NULL,
  removed_cycles        INT UNSIGNED  NULL,
  remarks               VARCHAR(255) NULL,
  CONSTRAINT fk_install_component FOREIGN KEY (component_id) REFERENCES components(id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_install_aircraft FOREIGN KEY (aircraft_id) REFERENCES aircraft(id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT chk_install_removed CHECK (removed_at IS NULL OR removed_at >= installed_at),
  CONSTRAINT chk_install_hours CHECK (removed_hours IS NULL OR removed_hours >= installed_hours)
) ENGINE=InnoDB;
CREATE INDEX ix_install_aircraft ON component_installations (aircraft_id, removed_at);
CREATE INDEX ix_install_component ON component_installations (component_id, removed_at);

-- ---------------------------------------------------------------------
-- 3. People, skills and application users
-- ---------------------------------------------------------------------
CREATE TABLE technicians (
  id             BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  employee_no    VARCHAR(20) NOT NULL,
  full_name      VARCHAR(80) NOT NULL,
  license_no     VARCHAR(30) NOT NULL,
  license_expiry DATE NOT NULL,
  is_inspector   BOOLEAN NOT NULL DEFAULT FALSE,
  hourly_rate    DECIMAL(8,2) NOT NULL DEFAULT 40.00,
  phone          VARCHAR(25) NULL,
  email          VARCHAR(80) NULL,
  is_active      BOOLEAN NOT NULL DEFAULT TRUE,
  created_at     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT uq_tech_employee UNIQUE (employee_no),
  CONSTRAINT uq_tech_license  UNIQUE (license_no),
  CONSTRAINT chk_tech_rate CHECK (hourly_rate >= 0)
) ENGINE=InnoDB;

CREATE TABLE technician_skills (
  technician_id BIGINT UNSIGNED NOT NULL,
  skill_code    VARCHAR(40) NOT NULL,
  certified_on  DATE NOT NULL,
  PRIMARY KEY (technician_id, skill_code),
  CONSTRAINT fk_skill_tech FOREIGN KEY (technician_id) REFERENCES technicians(id)
    ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE users (
  id             BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  username       VARCHAR(40) NOT NULL,
  password_hash  VARCHAR(255) NOT NULL,
  full_name      VARCHAR(80) NOT NULL,
  role           ENUM('Admin','Engineer','Technician','Inspector','Store Manager') NOT NULL,
  technician_id  BIGINT UNSIGNED NULL,
  is_active      BOOLEAN NOT NULL DEFAULT TRUE,
  created_at     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT uq_user_username UNIQUE (username),
  CONSTRAINT uq_user_technician UNIQUE (technician_id),
  CONSTRAINT fk_user_technician FOREIGN KEY (technician_id) REFERENCES technicians(id)
    ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE flights (
  id                BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  aircraft_id       BIGINT UNSIGNED NOT NULL,
  flight_number     VARCHAR(12) NOT NULL,
  flight_date       DATE NOT NULL,
  departure_airport CHAR(4) NOT NULL,
  arrival_airport   CHAR(4) NOT NULL,
  flight_hours      DECIMAL(5,2) NOT NULL,
  flight_cycles     INT UNSIGNED NOT NULL DEFAULT 1,
  created_by        BIGINT UNSIGNED NULL,
  created_at        DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_flight_aircraft FOREIGN KEY (aircraft_id) REFERENCES aircraft(id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_flight_user FOREIGN KEY (created_by) REFERENCES users(id)
    ON UPDATE CASCADE ON DELETE SET NULL,
  CONSTRAINT chk_flight_hours CHECK (flight_hours > 0 AND flight_hours <= 20),
  CONSTRAINT chk_flight_cycles CHECK (flight_cycles >= 1)
) ENGINE=InnoDB;
CREATE INDEX ix_flight_aircraft_date ON flights (aircraft_id, flight_date);

-- ---------------------------------------------------------------------
-- 4. Suppliers, parts and stock
-- ---------------------------------------------------------------------
CREATE TABLE suppliers (
  id             BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  supplier_name  VARCHAR(100) NOT NULL,
  contact_name   VARCHAR(80) NULL,
  email          VARCHAR(80) NULL,
  phone          VARCHAR(25) NULL,
  country        VARCHAR(50) NULL,
  lead_time_days INT UNSIGNED NOT NULL DEFAULT 7,
  created_at     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT uq_supplier_name UNIQUE (supplier_name)
) ENGINE=InnoDB;

CREATE TABLE parts (
  id                BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  part_number       VARCHAR(30) NOT NULL,
  part_name         VARCHAR(100) NOT NULL,
  component_type_id BIGINT UNSIGNED NOT NULL,
  supplier_id       BIGINT UNSIGNED NOT NULL,
  unit_price        DECIMAL(10,2) NOT NULL,
  stock_qty         INT NOT NULL DEFAULT 0,
  min_stock         INT NOT NULL DEFAULT 0,
  bin_location      VARCHAR(20) NULL,
  is_active         BOOLEAN NOT NULL DEFAULT TRUE,
  CONSTRAINT uq_part_number UNIQUE (part_number),
  CONSTRAINT fk_part_type FOREIGN KEY (component_type_id) REFERENCES component_types(id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_part_supplier FOREIGN KEY (supplier_id) REFERENCES suppliers(id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT chk_part_price CHECK (unit_price >= 0),
  CONSTRAINT chk_part_stock CHECK (stock_qty >= 0),
  CONSTRAINT chk_part_min   CHECK (min_stock >= 0)
) ENGINE=InnoDB;
CREATE INDEX ix_part_type ON parts (component_type_id);

-- ---------------------------------------------------------------------
-- 5. Maintenance programme (tasks, directives)
-- ---------------------------------------------------------------------
CREATE TABLE maintenance_tasks (
  id                BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  task_code         VARCHAR(20) NOT NULL,
  task_name         VARCHAR(120) NOT NULL,
  component_type_id BIGINT UNSIGNED NULL,
  aircraft_model_id BIGINT UNSIGNED NULL,
  interval_hours    INT UNSIGNED NULL,
  interval_cycles   INT UNSIGNED NULL,
  interval_days     INT UNSIGNED NULL,
  is_mandatory      BOOLEAN NOT NULL DEFAULT TRUE,
  required_skill    VARCHAR(40) NULL,
  description       VARCHAR(255) NULL,
  CONSTRAINT uq_task_code UNIQUE (task_code),
  CONSTRAINT fk_task_type  FOREIGN KEY (component_type_id) REFERENCES component_types(id)
    ON UPDATE CASCADE ON DELETE SET NULL,
  CONSTRAINT fk_task_model FOREIGN KEY (aircraft_model_id) REFERENCES aircraft_models(id)
    ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE directives (
  id                BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  directive_type    ENUM('AD','SB') NOT NULL,
  directive_number  VARCHAR(30) NOT NULL,
  title             VARCHAR(160) NOT NULL,
  aircraft_model_id BIGINT UNSIGNED NOT NULL,
  issue_date        DATE NOT NULL,
  due_date          DATE NOT NULL,
  description       VARCHAR(500) NULL,
  CONSTRAINT uq_directive UNIQUE (directive_type, directive_number, aircraft_model_id),
  CONSTRAINT fk_directive_model FOREIGN KEY (aircraft_model_id) REFERENCES aircraft_models(id)
    ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT chk_directive_due CHECK (due_date >= issue_date)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 6. Work orders and inspections
-- ---------------------------------------------------------------------
CREATE TABLE work_orders (
  id                    BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  wo_number             VARCHAR(20) NOT NULL,
  aircraft_id           BIGINT UNSIGNED NOT NULL,
  component_id          BIGINT UNSIGNED NULL,
  task_id               BIGINT UNSIGNED NULL,
  directive_id          BIGINT UNSIGNED NULL,
  wo_type               ENUM('Scheduled','Unscheduled','Inspection','Directive','Repair') NOT NULL DEFAULT 'Unscheduled',
  title                 VARCHAR(160) NOT NULL,
  description           VARCHAR(500) NULL,
  status                ENUM('Open','Assigned','In Progress','Inspected','Closed','Void') NOT NULL DEFAULT 'Open',
  priority              ENUM('Low','Normal','High','Critical') NOT NULL DEFAULT 'Normal',
  created_by            BIGINT UNSIGNED NULL,
  assigned_technician_id BIGINT UNSIGNED NULL,
  inspector_id          BIGINT UNSIGNED NULL,
  opened_at             DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  started_at            DATETIME NULL,
  inspected_at          DATETIME NULL,
  closed_at             DATETIME NULL,
  labor_hours           DECIMAL(6,2) NOT NULL DEFAULT 0,
  labor_rate            DECIMAL(8,2) NOT NULL DEFAULT 40.00,
  parts_cost            DECIMAL(12,2) NOT NULL DEFAULT 0,
  labor_cost            DECIMAL(12,2) NOT NULL DEFAULT 0,
  total_cost            DECIMAL(12,2) NOT NULL DEFAULT 0,
  void_reason           VARCHAR(255) NULL,
  closure_notes         VARCHAR(500) NULL,
  CONSTRAINT uq_wo_number UNIQUE (wo_number),
  CONSTRAINT fk_wo_aircraft FOREIGN KEY (aircraft_id) REFERENCES aircraft(id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_wo_component FOREIGN KEY (component_id) REFERENCES components(id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_wo_task FOREIGN KEY (task_id) REFERENCES maintenance_tasks(id)
    ON UPDATE CASCADE ON DELETE SET NULL,
  CONSTRAINT fk_wo_directive FOREIGN KEY (directive_id) REFERENCES directives(id)
    ON UPDATE CASCADE ON DELETE SET NULL,
  CONSTRAINT fk_wo_creator FOREIGN KEY (created_by) REFERENCES users(id)
    ON UPDATE CASCADE ON DELETE SET NULL,
  CONSTRAINT fk_wo_technician FOREIGN KEY (assigned_technician_id) REFERENCES technicians(id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_wo_inspector FOREIGN KEY (inspector_id) REFERENCES technicians(id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT chk_wo_labor CHECK (labor_hours >= 0),
  CONSTRAINT chk_wo_cost  CHECK (total_cost >= 0)
) ENGINE=InnoDB;
CREATE INDEX ix_wo_aircraft_status ON work_orders (aircraft_id, status);
CREATE INDEX ix_wo_tech_status ON work_orders (assigned_technician_id, status);
CREATE INDEX ix_wo_opened ON work_orders (opened_at);

CREATE TABLE maintenance_schedules (
  id            BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  aircraft_id   BIGINT UNSIGNED NOT NULL,
  task_id       BIGINT UNSIGNED NOT NULL,
  due_date      DATE NOT NULL,
  due_hours     DECIMAL(10,1) NULL,
  due_cycles    INT UNSIGNED NULL,
  completed_at  DATETIME NULL,
  work_order_id BIGINT UNSIGNED NULL,
  CONSTRAINT uq_schedule UNIQUE (aircraft_id, task_id, due_date),
  CONSTRAINT fk_sched_aircraft FOREIGN KEY (aircraft_id) REFERENCES aircraft(id)
    ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_sched_task FOREIGN KEY (task_id) REFERENCES maintenance_tasks(id)
    ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_sched_wo FOREIGN KEY (work_order_id) REFERENCES work_orders(id)
    ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB;
CREATE INDEX ix_sched_due ON maintenance_schedules (aircraft_id, completed_at, due_date);

CREATE TABLE directive_compliance (
  id            BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  directive_id  BIGINT UNSIGNED NOT NULL,
  aircraft_id   BIGINT UNSIGNED NOT NULL,
  complied_at   DATE NOT NULL,
  work_order_id BIGINT UNSIGNED NULL,
  note          VARCHAR(255) NULL,
  CONSTRAINT uq_directive_compliance UNIQUE (directive_id, aircraft_id),
  CONSTRAINT fk_compliance_directive FOREIGN KEY (directive_id) REFERENCES directives(id)
    ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_compliance_aircraft FOREIGN KEY (aircraft_id) REFERENCES aircraft(id)
    ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_compliance_wo FOREIGN KEY (work_order_id) REFERENCES work_orders(id)
    ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE work_order_parts (
  id            BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  work_order_id BIGINT UNSIGNED NOT NULL,
  part_id       BIGINT UNSIGNED NOT NULL,
  quantity      INT UNSIGNED NOT NULL,
  unit_price    DECIMAL(10,2) NOT NULL DEFAULT 0,
  added_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT uq_wo_part UNIQUE (work_order_id, part_id),
  CONSTRAINT fk_wop_wo FOREIGN KEY (work_order_id) REFERENCES work_orders(id)
    ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_wop_part FOREIGN KEY (part_id) REFERENCES parts(id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT chk_wop_qty CHECK (quantity > 0)
) ENGINE=InnoDB;

CREATE TABLE stock_movements (
  id             BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  part_id        BIGINT UNSIGNED NOT NULL,
  movement_type  ENUM('Receipt','Issue','Adjustment','Return') NOT NULL,
  quantity       INT UNSIGNED NOT NULL,
  unit_price     DECIMAL(10,2) NOT NULL DEFAULT 0,
  work_order_id  BIGINT UNSIGNED NULL,
  reference_note VARCHAR(200) NULL,
  created_by     BIGINT UNSIGNED NULL,
  created_at     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_movement_part FOREIGN KEY (part_id) REFERENCES parts(id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_movement_wo FOREIGN KEY (work_order_id) REFERENCES work_orders(id)
    ON UPDATE CASCADE ON DELETE SET NULL,
  CONSTRAINT fk_movement_user FOREIGN KEY (created_by) REFERENCES users(id)
    ON UPDATE CASCADE ON DELETE SET NULL,
  CONSTRAINT chk_movement_qty CHECK (quantity > 0)
) ENGINE=InnoDB;
CREATE INDEX ix_movement_part ON stock_movements (part_id, created_at);
CREATE INDEX ix_movement_wo ON stock_movements (work_order_id);

CREATE TABLE inspections (
  id            BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  work_order_id BIGINT UNSIGNED NOT NULL,
  inspector_id  BIGINT UNSIGNED NOT NULL,
  inspected_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  result        ENUM('Pass','Fail') NOT NULL,
  remarks       VARCHAR(500) NULL,
  signature_hash CHAR(64) NOT NULL,
  CONSTRAINT fk_insp_wo FOREIGN KEY (work_order_id) REFERENCES work_orders(id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_insp_inspector FOREIGN KEY (inspector_id) REFERENCES technicians(id)
    ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;
CREATE INDEX ix_insp_wo ON inspections (work_order_id);
-- ---------------------------------------------------------------------
-- 7. Simulated health monitoring
-- ---------------------------------------------------------------------
CREATE TABLE sensor_baselines (
  id                BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  component_type_id BIGINT UNSIGNED NOT NULL,
  sensor_type       ENUM('vibration','temperature','oil_pressure','hydraulic_pressure') NOT NULL,
  unit              VARCHAR(12) NOT NULL,
  baseline_value    DECIMAL(10,2) NOT NULL,
  warning_low       DECIMAL(10,2) NOT NULL,
  warning_high      DECIMAL(10,2) NOT NULL,
  critical_low      DECIMAL(10,2) NOT NULL,
  critical_high     DECIMAL(10,2) NOT NULL,
  CONSTRAINT uq_baseline UNIQUE (component_type_id, sensor_type),
  CONSTRAINT fk_baseline_type FOREIGN KEY (component_type_id) REFERENCES component_types(id)
    ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT chk_baseline_order CHECK (critical_low < warning_low
                                       AND warning_low < warning_high
                                       AND warning_high < critical_high)
) ENGINE=InnoDB;

CREATE TABLE sensor_readings (
  id             BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  component_id   BIGINT UNSIGNED NOT NULL,
  aircraft_id    BIGINT UNSIGNED NOT NULL,
  sensor_type    ENUM('vibration','temperature','oil_pressure','hydraulic_pressure') NOT NULL,
  reading_value  DECIMAL(10,2) NOT NULL,
  reading_status ENUM('Normal','High','Critical') NOT NULL DEFAULT 'Normal',
  deviation_pct  DECIMAL(8,2) NULL,
  recorded_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_reading_component FOREIGN KEY (component_id) REFERENCES components(id)
    ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_reading_aircraft FOREIGN KEY (aircraft_id) REFERENCES aircraft(id)
    ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB;
CREATE INDEX ix_reading_comp_time ON sensor_readings (component_id, sensor_type, recorded_at);
CREATE INDEX ix_reading_ac_time   ON sensor_readings (aircraft_id, recorded_at);

-- ---------------------------------------------------------------------
-- 8. Alerts, incidents and failures
-- ---------------------------------------------------------------------
CREATE TABLE alerts (
  id          BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  aircraft_id BIGINT UNSIGNED NULL,
  component_id BIGINT UNSIGNED NULL,
  part_id     BIGINT UNSIGNED NULL,
  reading_id  BIGINT UNSIGNED NULL,
  work_order_id BIGINT UNSIGNED NULL,
  severity    ENUM('Low','Medium','High','Critical') NOT NULL,
  category    ENUM('Sensor','Inventory','Maintenance','Directive','Component Life','Airworthiness') NOT NULL,
  message     VARCHAR(500) NOT NULL,
  status      ENUM('Open','Acknowledged','Resolved') NOT NULL DEFAULT 'Open',
  created_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  resolved_at DATETIME NULL,
  resolved_by BIGINT UNSIGNED NULL,
  CONSTRAINT fk_alert_aircraft FOREIGN KEY (aircraft_id) REFERENCES aircraft(id)
    ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_alert_component FOREIGN KEY (component_id) REFERENCES components(id)
    ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_alert_part FOREIGN KEY (part_id) REFERENCES parts(id)
    ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_alert_reading FOREIGN KEY (reading_id) REFERENCES sensor_readings(id)
    ON UPDATE CASCADE ON DELETE SET NULL,
  CONSTRAINT fk_alert_wo FOREIGN KEY (work_order_id) REFERENCES work_orders(id)
    ON UPDATE CASCADE ON DELETE SET NULL,
  CONSTRAINT fk_alert_resolver FOREIGN KEY (resolved_by) REFERENCES users(id)
    ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB;
CREATE INDEX ix_alert_aircraft_status ON alerts (aircraft_id, status, severity);
CREATE INDEX ix_alert_component_status ON alerts (component_id, status);

CREATE TABLE incidents (
  id            BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  aircraft_id   BIGINT UNSIGNED NOT NULL,
  incident_date DATETIME NOT NULL,
  incident_type ENUM('Engine Failure','Hydraulic Failure','Bird Strike','Hard Landing','System Malfunction','Other') NOT NULL,
  severity      ENUM('Minor','Major','Critical') NOT NULL,
  description   VARCHAR(500) NOT NULL,
  flight_id     BIGINT UNSIGNED NULL,
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_incident_aircraft FOREIGN KEY (aircraft_id) REFERENCES aircraft(id)
    ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_incident_flight FOREIGN KEY (flight_id) REFERENCES flights(id)
    ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE failures (
  id            BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  aircraft_id   BIGINT UNSIGNED NOT NULL,
  component_id  BIGINT UNSIGNED NOT NULL,
  work_order_id BIGINT UNSIGNED NULL,
  incident_id   BIGINT UNSIGNED NULL,
  failure_date  DATETIME NOT NULL,
  failure_mode  VARCHAR(120) NOT NULL,
  severity      ENUM('Minor','Major','Critical') NOT NULL,
  root_cause    VARCHAR(500) NULL,
  description   VARCHAR(500) NULL,
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_failure_aircraft FOREIGN KEY (aircraft_id) REFERENCES aircraft(id)
    ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_failure_component FOREIGN KEY (component_id) REFERENCES components(id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_failure_wo FOREIGN KEY (work_order_id) REFERENCES work_orders(id)
    ON UPDATE CASCADE ON DELETE SET NULL,
  CONSTRAINT fk_failure_incident FOREIGN KEY (incident_id) REFERENCES incidents(id)
    ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB;
CREATE INDEX ix_failure_component_date ON failures (component_id, failure_date);
CREATE INDEX ix_failure_aircraft_date ON failures (aircraft_id, failure_date);

-- ---------------------------------------------------------------------
-- 9. Flights and audit trail
-- ---------------------------------------------------------------------
CREATE TABLE audit_log (
  id          BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  table_name  VARCHAR(40) NOT NULL,
  record_id   BIGINT UNSIGNED NOT NULL,
  action      ENUM('INSERT','UPDATE','DELETE','RELEASE','GROUND','CLOSE','ASSIGN','LOGIN') NOT NULL,
  field_name  VARCHAR(60) NULL,
  old_value   VARCHAR(500) NULL,
  new_value   VARCHAR(500) NULL,
  changed_by  BIGINT UNSIGNED NULL,
  changed_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  reason      VARCHAR(255) NULL,
  CONSTRAINT fk_audit_user FOREIGN KEY (changed_by) REFERENCES users(id)
    ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB;
CREATE INDEX ix_audit_time ON audit_log (changed_at);
CREATE INDEX ix_audit_table_record ON audit_log (table_name, record_id);
