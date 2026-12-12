-- =====================================================================
-- AeroCare : 08_grants.sql
-- Role based database privileges (FR-25).
--
-- The web application can run as "root" for an easy local XAMPP setup.
-- These roles and users demonstrate the least-privilege design and can be
-- used instead by changing config.php.
-- =====================================================================
USE aerocare;

-- ---------------------------------------------------------------------
-- Database roles
-- ---------------------------------------------------------------------
CREATE ROLE IF NOT EXISTS 'aerocare_admin';
CREATE ROLE IF NOT EXISTS 'aerocare_engineer';
CREATE ROLE IF NOT EXISTS 'aerocare_technician';
CREATE ROLE IF NOT EXISTS 'aerocare_inspector';
CREATE ROLE IF NOT EXISTS 'aerocare_store';

GRANT ALL PRIVILEGES ON aerocare.* TO 'aerocare_admin';

GRANT SELECT ON aerocare.* TO 'aerocare_engineer';
GRANT INSERT, UPDATE, DELETE ON aerocare.* TO 'aerocare_engineer';
GRANT EXECUTE ON aerocare.* TO 'aerocare_engineer';

GRANT SELECT ON aerocare.* TO 'aerocare_technician';
GRANT INSERT ON aerocare.sensor_readings TO 'aerocare_technician';
GRANT INSERT ON aerocare.audit_log TO 'aerocare_technician';
GRANT EXECUTE ON aerocare.* TO 'aerocare_technician';

GRANT SELECT ON aerocare.* TO 'aerocare_inspector';
GRANT INSERT ON aerocare.inspections TO 'aerocare_inspector';
GRANT INSERT ON aerocare.audit_log TO 'aerocare_inspector';
GRANT EXECUTE ON aerocare.* TO 'aerocare_inspector';

GRANT SELECT ON aerocare.* TO 'aerocare_store';
GRANT INSERT, UPDATE ON aerocare.parts TO 'aerocare_store';
GRANT INSERT, UPDATE ON aerocare.suppliers TO 'aerocare_store';
GRANT INSERT ON aerocare.stock_movements TO 'aerocare_store';
GRANT INSERT ON aerocare.work_order_parts TO 'aerocare_store';
GRANT INSERT ON aerocare.audit_log TO 'aerocare_store';
GRANT EXECUTE ON aerocare.* TO 'aerocare_store';

-- ---------------------------------------------------------------------
-- Example service accounts (password: AeroCare#2026)
-- ---------------------------------------------------------------------
CREATE USER IF NOT EXISTS 'ac_admin'@'localhost'      IDENTIFIED BY 'AeroCare#2026';
CREATE USER IF NOT EXISTS 'ac_engineer'@'localhost'   IDENTIFIED BY 'AeroCare#2026';
CREATE USER IF NOT EXISTS 'ac_technician'@'localhost' IDENTIFIED BY 'AeroCare#2026';
CREATE USER IF NOT EXISTS 'ac_inspector'@'localhost'  IDENTIFIED BY 'AeroCare#2026';
CREATE USER IF NOT EXISTS 'ac_store'@'localhost'      IDENTIFIED BY 'AeroCare#2026';

GRANT 'aerocare_admin'      TO 'ac_admin'@'localhost';
GRANT 'aerocare_engineer'   TO 'ac_engineer'@'localhost';
GRANT 'aerocare_technician' TO 'ac_technician'@'localhost';
GRANT 'aerocare_inspector'  TO 'ac_inspector'@'localhost';
GRANT 'aerocare_store'      TO 'ac_store'@'localhost';

SET DEFAULT ROLE 'aerocare_admin'      FOR 'ac_admin'@'localhost';
SET DEFAULT ROLE 'aerocare_engineer'   FOR 'ac_engineer'@'localhost';
SET DEFAULT ROLE 'aerocare_technician' FOR 'ac_technician'@'localhost';
SET DEFAULT ROLE 'aerocare_inspector'  FOR 'ac_inspector'@'localhost';
SET DEFAULT ROLE 'aerocare_store'      FOR 'ac_store'@'localhost';

FLUSH PRIVILEGES;
