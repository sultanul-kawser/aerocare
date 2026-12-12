-- =====================================================================
-- AeroCare : 06_seed.sql
-- Demonstration dataset (fleet, people, parts, readings, work orders).
-- All dates are relative to CURDATE() so the demo never goes stale.
-- Password hashes are real bcrypt hashes (cost 12).
-- =====================================================================
USE aerocare;

SET @app_user_id = 1;

-- ---------------------------------------------------------------------
-- Technicians and skills
-- ---------------------------------------------------------------------
INSERT INTO technicians (id, employee_no, full_name, license_no, license_expiry, is_inspector, hourly_rate, phone, email) VALUES
 (1, 'EMP-001', 'Rafiq Hasan',      'BAN-AME-1041', DATE_ADD(CURDATE(), INTERVAL 2 YEAR),  TRUE,  55.00, '+8801711000101', 'rafiq.hasan@aerocare.local'),
 (2, 'EMP-002', 'Nusrat Jahan',     'BAN-AME-1088', DATE_ADD(CURDATE(), INTERVAL 14 MONTH), TRUE,  60.00, '+8801711000102', 'nusrat.jahan@aerocare.local'),
 (3, 'EMP-003', 'Tanvir Ahmed',     'BAN-AME-1120', DATE_ADD(CURDATE(), INTERVAL 9 MONTH),  FALSE, 45.00, '+8801711000103', 'tanvir.ahmed@aerocare.local'),
 (4, 'EMP-004', 'Farhana Akter',    'BAN-AME-1145', DATE_ADD(CURDATE(), INTERVAL 12 MONTH), FALSE, 42.00, '+8801711000104', 'farhana.akter@aerocare.local'),
 (5, 'EMP-005', 'Imran Chowdhury',  'BAN-AME-1015', DATE_SUB(CURDATE(), INTERVAL 30 DAY),   FALSE, 40.00, '+8801711000105', 'imran.chowdhury@aerocare.local'),
 (6, 'EMP-006', 'Sadia Islam',      'BAN-AME-1160', DATE_ADD(CURDATE(), INTERVAL 7 MONTH),  FALSE, 44.00, '+8801711000106', 'sadia.islam@aerocare.local'),
 (7, 'EMP-007', 'Kamal Uddin',      'BAN-AME-1002', DATE_ADD(CURDATE(), INTERVAL 2 YEAR),   TRUE,  58.00, '+8801711000107', 'kamal.uddin@aerocare.local');

INSERT INTO technician_skills (technician_id, skill_code, certified_on) VALUES
 (1, 'Engine',       '2018-04-10'), (1, 'Hydraulics', '2019-06-12'), (1, 'Airframe', '2016-02-01'),
 (2, 'Engine',       '2017-03-15'), (2, 'Avionics',   '2018-09-20'), (2, 'Airframe', '2015-07-11'), (2, 'APU', '2020-01-10'),
 (3, 'Engine',       '2020-08-01'), (3, 'Hydraulics', '2021-02-15'),
 (4, 'Avionics',     '2019-11-05'), (4, 'Airframe',   '2020-05-18'),
 (5, 'Engine',       '2016-01-20'), (5, 'Hydraulics', '2017-03-09'),
 (6, 'Brakes',       '2019-02-14'), (6, 'Landing Gear', '2020-10-30'),
 (7, 'Engine',       '2015-05-05'), (7, 'Brakes',     '2016-08-22'), (7, 'Landing Gear', '2014-12-01'), (7, 'APU', '2018-04-04');

-- ---------------------------------------------------------------------
-- Application users (role based access)
--   admin / admin123          (Admin)
--   engineer / engineer123    (Engineer)
--   tanvir / tech123          (Technician)
--   nusrat / inspect123       (Inspector)
--   store / store123          (Store Manager)
-- ---------------------------------------------------------------------
INSERT INTO users (id, username, password_hash, full_name, role, technician_id) VALUES
 (1, 'admin',    '$2y$12$MzVKoqtMDJvcTT9683IFTOckRm.Zdr6lzofSSHQW07Cujp22NcLE.', 'System Administrator', 'Admin',         NULL),
 (2, 'engineer', '$2y$12$ZwJq6uoQW7dDSvjI99oVeulin1Ew7F8Eo7vMEPl.X372pmBE6sPK.', 'Arif Mahmud',          'Engineer',      NULL),
 (3, 'tanvir',   '$2y$12$EuqvDmvLquHBTZx5vEHm5.hHisAufEfqfg5XiO9Gzw9PmQlsRXa8a', 'Tanvir Ahmed',         'Technician',    3),
 (4, 'nusrat',   '$2y$12$V17WVHC9WESEA197NFFEpOxOIrVG1HXn7ZVMI3e0/FUSEHJB/HdMa', 'Nusrat Jahan',         'Inspector',     2),
 (5, 'store',    '$2y$12$J49kNtZLmvfkMwdeFdaa4.w/3JqdX923w7PNnQ8Ffy9V2qxFp5PgC', 'Mahbub Rahman',        'Store Manager', NULL);

-- ---------------------------------------------------------------------
-- Fleet
-- ---------------------------------------------------------------------
INSERT INTO aircraft_models (id, manufacturer, model_name, aircraft_category) VALUES
 (1, 'Airbus',  'A320neo',  'Narrow-body'),
 (2, 'Boeing',  '737-800',  'Narrow-body'),
 (3, 'ATR',     'ATR 72-600', 'Turboprop'),
 (4, 'Boeing',  '787-9',    'Wide-body');

INSERT INTO aircraft (id, registration, model_id, msn, status, flight_hours, flight_cycles, entry_into_service) VALUES
 (1, 'S2-AKA', 1, 'MSN-7841', 'In Service',  18500.0, 9200,  '2019-03-14'),
 (2, 'S2-AKB', 1, 'MSN-7862', 'In Service',  15200.5, 7600,  '2020-01-22'),
 (3, 'S2-AKC', 2, 'MSN-4120', 'Maintenance', 22400.0, 12500, '2016-07-08'),
 (4, 'S2-AKD', 3, 'MSN-1188', 'In Service',   9800.0, 8800,  '2021-05-19'),
 (5, 'S2-AKE', 4, 'MSN-6610', 'Grounded',     6400.0, 1500,  '2022-09-01'),
 (6, 'S2-AKF', 2, 'MSN-4399', 'In Service',  31000.0, 16000, '2012-11-30');

-- ---------------------------------------------------------------------
-- Component types and sensor baselines
-- ---------------------------------------------------------------------
INSERT INTO component_types (id, type_name, category, service_limit_hours, service_limit_cycles, calendar_limit_days, required_skill, description) VALUES
 (1, 'CFM LEAP-1A Engine',      'Engine',       20000, 12000, 3650, 'Engine',        'High bypass turbofan engine'),
 (2, 'Landing Gear Assembly',   'Landing Gear', 30000, 20000, 7300, 'Landing Gear',  'Nose and main gear assembly'),
 (3, 'Hydraulic Pump',          'Hydraulics',    8000,  6000, 3650, 'Hydraulics',    'Engine driven hydraulic pump'),
 (4, 'Auxiliary Power Unit',    'APU',          12000,  8000, 5475, 'APU',           'APU and generator set'),
 (5, 'Avionics LRU',            'Avionics',     15000, 10000, 5475, 'Avionics',      'Line replaceable avionics unit'),
 (6, 'Brake Assembly',          'Brakes',        6000,  4000, 3650, 'Brakes',        'Carbon brake assembly'),
 (7, 'Airframe Structure',      'Airframe',     40000, 25000, NULL, 'Airframe',      'Primary airframe structure');

INSERT INTO sensor_baselines (component_type_id, sensor_type, unit, baseline_value, warning_low, warning_high, critical_low, critical_high) VALUES
 (1, 'vibration',   'mm/s',   4.50,  2.00,   6.50,  0.50,   8.50),
 (1, 'temperature', 'C',    650.00, 500.00, 780.00, 350.00, 850.00),
 (1, 'oil_pressure','psi',   55.00,  35.00,  70.00,  20.00,  85.00),
 (3, 'hydraulic_pressure','psi', 3000.00, 2400.00, 3300.00, 1800.00, 3600.00),
 (4, 'temperature', 'C',    420.00, 300.00, 550.00, 200.00, 650.00),
 (6, 'temperature', 'C',    250.00, 100.00, 400.00,  50.00, 500.00);

-- ---------------------------------------------------------------------
-- Components and installation history
-- ---------------------------------------------------------------------
INSERT INTO components (id, serial_number, component_type_id, manufacture_date, life_limit_date, accumulated_hours, accumulated_cycles, status, notes) VALUES
 (1,  'CFM-ENG-77120', 1, '2019-01-10', DATE_ADD(CURDATE(), INTERVAL 800 DAY),  16500, 8000, 'In Stock', 'Engine 1 of S2-AKA'),
 (2,  'CFM-ENG-77121', 1, '2020-01-05', DATE_ADD(CURDATE(), INTERVAL 1500 DAY),  8000, 4200, 'In Stock', 'Engine 1 of S2-AKB'),
 (3,  'CFM-ENG-78200', 1, '2023-06-15', DATE_ADD(CURDATE(), INTERVAL 2000 DAY),   500,  200, 'In Stock', 'Spare engine'),
 (4,  'CFM-ENG-79001', 1, '2018-02-20', DATE_ADD(CURDATE(), INTERVAL 600 DAY),  11000, 5600, 'In Stock', 'Engine 1 of S2-AKE'),
 (5,  'LG-4410',       2, '2018-05-11', DATE_ADD(CURDATE(), INTERVAL 1200 DAY), 15000, 9000, 'In Stock', 'Main landing gear'),
 (6,  'HYD-3310',      3, '2021-03-02', DATE_ADD(CURDATE(), INTERVAL 400 DAY),   5000, 2600, 'In Stock', 'Green hydraulic system'),
 (7,  'HYD-3312',      3, '2020-09-19', DATE_ADD(CURDATE(), INTERVAL 90 DAY),    6400, 3300, 'In Stock', 'Blue hydraulic system'),
 (8,  'APU-9001',      4, '2020-02-14', DATE_ADD(CURDATE(), INTERVAL 500 DAY),   8800, 4100, 'In Stock', 'APU of S2-AKB'),
 (9,  'AVN-5510',      5, '2022-11-08', DATE_ADD(CURDATE(), INTERVAL 1600 DAY),  3000, 1500, 'In Stock', 'Flight management computer'),
 (10, 'BRK-2201',      6, '2021-07-25', DATE_ADD(CURDATE(), INTERVAL 120 DAY),   4800, 3100, 'In Stock', 'Brake assembly wheel 1'),
 (11, 'BRK-2202',      6, '2022-04-30', DATE_ADD(CURDATE(), INTERVAL 700 DAY),   3000, 1900, 'In Stock', 'Brake assembly wheel 2'),
 (12, 'BRK-2299',      6, '2012-08-01', DATE_SUB(CURDATE(), INTERVAL 20 DAY),     200,  100, 'In Stock', 'Calendar limit exceeded'),
 (13, 'AFR-1001',      7, '2016-01-01', NULL,                                   20000, 12000, 'In Stock', 'ATR airframe structure'),
 (14, 'BRK-3301',      6, '2017-03-12', DATE_ADD(CURDATE(), INTERVAL 300 DAY),   3000, 1600, 'In Stock', 'B737 brake assembly'),
 (15, 'HYD-3313',      3, '2019-12-01', DATE_ADD(CURDATE(), INTERVAL 900 DAY),   3000, 1500, 'In Stock', 'System A pump');

INSERT INTO component_installations (id, component_id, aircraft_id, mount_position, installed_at, installed_hours, installed_cycles, remarks) VALUES
 (1,  1,  1, 'ENG-1',      DATE_SUB(CURDATE(), INTERVAL 400 DAY), 17500, 8700, 'installed'),
 (2,  2,  2, 'ENG-1',      DATE_SUB(CURDATE(), INTERVAL 520 DAY), 14000, 7000, 'installed'),
 (3,  4,  5, 'ENG-1',      DATE_SUB(CURDATE(), INTERVAL 300 DAY),  5000, 1200, 'installed'),
 (4,  5,  1, 'MAIN-LH',    DATE_SUB(CURDATE(), INTERVAL 650 DAY), 15000, 7600, 'installed'),
 (5,  6,  1, 'HYD-GREEN',  DATE_SUB(CURDATE(), INTERVAL 260 DAY), 17500, 8700, 'installed'),
 (6,  7,  2, 'HYD-BLUE',   DATE_SUB(CURDATE(), INTERVAL 280 DAY), 14000, 7000, 'installed'),
 (7,  8,  2, 'APU',        DATE_SUB(CURDATE(), INTERVAL 500 DAY), 14000, 7000, 'installed'),
 (8,  9,  1, 'FMC-1',      DATE_SUB(CURDATE(), INTERVAL 240 DAY), 17000, 8400, 'installed'),
 (9,  10, 1, 'WHEEL-1',    DATE_SUB(CURDATE(), INTERVAL 190 DAY), 17500, 8700, 'installed'),
 (10, 11, 2, 'WHEEL-2',    DATE_SUB(CURDATE(), INTERVAL 420 DAY), 14000, 7000, 'installed'),
 (11, 12, 6, 'WHEEL-3',    DATE_SUB(CURDATE(), INTERVAL 500 DAY), 31000, 16000, 'installed'),
 (12, 13, 4, 'FUSELAGE',   DATE_SUB(CURDATE(), INTERVAL 900 DAY),  9000, 8100, 'installed'),
 (13, 14, 3, 'WHEEL-1',    DATE_SUB(CURDATE(), INTERVAL 330 DAY), 22000, 12300, 'installed'),
 (14, 15, 6, 'HYD-A',      DATE_SUB(CURDATE(), INTERVAL 510 DAY), 31000, 16000, 'installed');

-- ---------------------------------------------------------------------
-- Suppliers and spare parts
-- ---------------------------------------------------------------------
INSERT INTO suppliers (id, supplier_name, contact_name, email, phone, country, lead_time_days) VALUES
 (1, 'AeroParts Global',   'Helena Ruiz',   'sales@aeroparts.example',    '+1-305-555-0110', 'USA',      9),
 (2, 'SkyLine Components', 'Marcus Lee',    'orders@skyline.example',     '+44-20-5550-221', 'UK',       7),
 (3, 'TurboTech Industries','Yuki Tanaka',  'support@turbotech.example',  '+81-3-5550-334',  'Japan',   14),
 (4, 'HydraFlow Systems',  'Ana Silva',     'info@hydraflow.example',     '+351-21-555-882', 'Portugal', 11);

INSERT INTO parts (id, part_number, part_name, component_type_id, supplier_id, unit_price, stock_qty, min_stock, bin_location) VALUES
 (1,  'P-LEAP-FILTER',    'Engine oil filter',            1, 1,  850.00, 12,  5, 'A-01'),
 (2,  'P-LEAP-IGNITER',   'Igniter plug',                 1, 3, 4200.00,  2,  4, 'A-02'),
 (3,  'P-LEAP-SEAL',      'Combustor seal',               1, 1,  650.00,  0,  3, 'A-03'),
 (4,  'P-LG-BUSH',        'Landing gear bushing',         2, 2, 1800.00, 10,  4, 'B-01'),
 (5,  'P-HYD-SEAL',       'Hydraulic pump seal kit',      3, 4,  320.00,  6, 10, 'C-01'),
 (6,  'P-APU-NOZZLE',     'APU fuel nozzle',              4, 3, 5200.00,  4,  2, 'D-01'),
 (7,  'P-AVN-CARD',       'FMC interface card',           5, 2, 9500.00,  3,  2, 'E-01'),
 (8,  'P-BRK-PAD',        'Brake pad set',                6, 2, 2200.00, 14,  6, 'F-01'),
 (9,  'P-BRK-DISC',       'Brake disc',                   6, 4, 6100.00,  5,  2, 'F-02'),
 (10, 'P-AFR-RIVET',      'Airframe rivet pack',          7, 1,   90.00, 500, 100, 'G-01');

INSERT INTO stock_movements (part_id, movement_type, quantity, unit_price, reference_note, created_by) VALUES
 (1, 'Receipt', 20, 850.00,  'initial stock', 5),
 (2, 'Receipt',  6, 4200.00, 'initial stock', 5),
 (8, 'Receipt', 20, 2200.00, 'initial stock', 5),
 (5, 'Receipt', 12, 320.00,  'initial stock', 5),
 (7, 'Receipt',  4, 9500.00, 'initial stock', 5);

-- fire the low-stock trigger for the seeded inventory
UPDATE parts SET stock_qty = stock_qty;

-- ---------------------------------------------------------------------
-- Maintenance programme
-- ---------------------------------------------------------------------
INSERT INTO maintenance_tasks (id, task_code, task_name, component_type_id, aircraft_model_id, interval_hours, interval_cycles, interval_days, is_mandatory, required_skill, description) VALUES
 (1, 'T-ENG-OIL',  'Engine oil and filter change',      1, 1,   500, NULL, NULL, TRUE,  'Engine',       'Scheduled engine servicing'),
 (2, 'T-ENG-BORO', 'Engine borescope inspection',       1, 1,  2000, NULL, NULL, TRUE,  'Engine',       'Hot section inspection'),
 (3, 'T-HYD-CHK',  'Hydraulic system pressure check',   3, NULL, 1000, NULL, NULL, TRUE,  'Hydraulics',   'System leak and pressure check'),
 (4, 'T-LG-CHK',   'Landing gear inspection',           2, NULL, NULL, 1500, NULL, TRUE,  'Landing Gear', 'Gear retraction and wear check'),
 (5, 'T-BRK-REPL', 'Brake assembly replacement',        6, NULL, 3000, 400, NULL, TRUE,  'Brakes',       'Replace worn brake assembly'),
 (6, 'T-AVN-SW',   'Avionics software update',          5, NULL, NULL, NULL, 180,  TRUE,  'Avionics',     'Mandatory software baseline'),
 (7, 'T-APU-SVC',  'APU scheduled service',             4, NULL, 1200, NULL, NULL, TRUE,  'APU',          'APU inspection and servicing');

INSERT INTO directives (id, directive_type, directive_number, title, aircraft_model_id, issue_date, due_date, description) VALUES
 (1, 'AD', 'AD 2024-ENG-11', 'Engine fuel nozzle inspection', 1, DATE_SUB(CURDATE(), INTERVAL 200 DAY), DATE_ADD(CURDATE(), INTERVAL 90 DAY),  'Inspect and replace affected nozzles'),
 (2, 'AD', 'AD 2023-57-08',  'Fuselage frame inspection',     2, DATE_SUB(CURDATE(), INTERVAL 400 DAY), DATE_SUB(CURDATE(), INTERVAL 10 DAY),  'Detailed visual inspection of frame fittings'),
 (3, 'SB', 'SB A320-29-015', 'Hydraulic line modification',   1, DATE_SUB(CURDATE(), INTERVAL 150 DAY), DATE_ADD(CURDATE(), INTERVAL 200 DAY), 'Install improved hydraulic line clamps'),
 (4, 'SB', 'SB 787-35-002',  'Cabin oxygen system update',    4, DATE_SUB(CURDATE(), INTERVAL 120 DAY), DATE_ADD(CURDATE(), INTERVAL 60 DAY),  'Update oxygen distribution components');

INSERT INTO directive_compliance (directive_id, aircraft_id, complied_at, note) VALUES
 (1, 1, DATE_SUB(CURDATE(), INTERVAL 30 DAY), 'Complied during A-check'),
 (3, 2, DATE_SUB(CURDATE(), INTERVAL 20 DAY), 'Complied during line maintenance'),
 (4, 5, DATE_SUB(CURDATE(), INTERVAL 15 DAY), 'Complied during cabin check');

INSERT INTO maintenance_schedules (id, aircraft_id, task_id, due_date, due_hours, due_cycles, completed_at) VALUES
 (1,  1, 1, DATE_ADD(CURDATE(), INTERVAL 12 DAY),  19000, NULL,  NULL),
 (2,  1, 4, DATE_ADD(CURDATE(), INTERVAL 60 DAY),  NULL, 10500, NULL),
 (3,  1, 5, DATE_ADD(CURDATE(), INTERVAL 30 DAY),  NULL, 9400,  NULL),
 (4,  2, 7, DATE_ADD(CURDATE(), INTERVAL 45 DAY),  16200, NULL,  NULL),
 (5,  2, 3, DATE_ADD(CURDATE(), INTERVAL 80 DAY),  15900, NULL,  NULL),
 (6,  2, 2, DATE_ADD(CURDATE(), INTERVAL 120 DAY), 17100, NULL,  NULL),
 (7,  3, 4, DATE_SUB(CURDATE(), INTERVAL 3 DAY),   NULL, 12600, NULL),
 (8,  3, 5, DATE_ADD(CURDATE(), INTERVAL 10 DAY),  NULL, 12800, NULL),
 (9,  4, 6, DATE_ADD(CURDATE(), INTERVAL 150 DAY), NULL, NULL,  NULL),
 (10, 5, 2, DATE_SUB(CURDATE(), INTERVAL 20 DAY),  7800, NULL,  NULL),
 (11, 6, 5, DATE_SUB(CURDATE(), INTERVAL 8 DAY),   NULL, 16200, NULL),
 (12, 2, 1, DATE_SUB(CURDATE(), INTERVAL 30 DAY),  14900, NULL, DATE_SUB(NOW(), INTERVAL 30 DAY));

-- ---------------------------------------------------------------------
-- Flight log (only In Service aircraft; trigger maintains totals)
-- ---------------------------------------------------------------------
INSERT INTO flights (id, aircraft_id, flight_number, flight_date, departure_airport, arrival_airport, flight_hours, flight_cycles, created_by) VALUES
 (1,  1, 'AC101', DATE_SUB(CURDATE(), INTERVAL 58 DAY), 'VGHS', 'VCBI', 3.20, 1, 2),
 (2,  1, 'AC102', DATE_SUB(CURDATE(), INTERVAL 52 DAY), 'VCBI', 'VGHS', 3.10, 1, 2),
 (3,  1, 'AC103', DATE_SUB(CURDATE(), INTERVAL 45 DAY), 'VGHS', 'VHHH', 4.40, 1, 2),
 (4,  1, 'AC104', DATE_SUB(CURDATE(), INTERVAL 38 DAY), 'VHHH', 'VGHS', 4.30, 1, 2),
 (5,  1, 'AC105', DATE_SUB(CURDATE(), INTERVAL 30 DAY), 'VGHS', 'VTBS', 2.60, 1, 2),
 (6,  1, 'AC106', DATE_SUB(CURDATE(), INTERVAL 21 DAY), 'VTBS', 'VGHS', 2.55, 1, 2),
 (7,  1, 'AC107', DATE_SUB(CURDATE(), INTERVAL 12 DAY), 'VGHS', 'VIDP', 2.90, 1, 2),
 (8,  1, 'AC108', DATE_SUB(CURDATE(), INTERVAL  4 DAY), 'VIDP', 'VGHS', 2.85, 1, 2),
 (9,  2, 'AC201', DATE_SUB(CURDATE(), INTERVAL 55 DAY), 'VGHS', 'VYYY', 1.80, 1, 2),
 (10, 2, 'AC202', DATE_SUB(CURDATE(), INTERVAL 48 DAY), 'VYYY', 'VGHS', 1.75, 1, 2),
 (11, 2, 'AC203', DATE_SUB(CURDATE(), INTERVAL 40 DAY), 'VGHS', 'VCBI', 3.15, 1, 2),
 (12, 2, 'AC204', DATE_SUB(CURDATE(), INTERVAL 33 DAY), 'VCBI', 'VGHS', 3.05, 1, 2),
 (13, 2, 'AC205', DATE_SUB(CURDATE(), INTERVAL 25 DAY), 'VGHS', 'VHHH', 4.20, 1, 2),
 (14, 2, 'AC206', DATE_SUB(CURDATE(), INTERVAL 16 DAY), 'VHHH', 'VGHS', 4.10, 1, 2),
 (15, 2, 'AC207', DATE_SUB(CURDATE(), INTERVAL  9 DAY), 'VGHS', 'VTBS', 2.50, 1, 2),
 (16, 2, 'AC208', DATE_SUB(CURDATE(), INTERVAL  2 DAY), 'VTBS', 'VGHS', 2.45, 1, 2),
 (17, 4, 'AC401', DATE_SUB(CURDATE(), INTERVAL 50 DAY), 'VGHS', 'VQPR', 1.30, 1, 2),
 (18, 4, 'AC402', DATE_SUB(CURDATE(), INTERVAL 43 DAY), 'VQPR', 'VGHS', 1.25, 1, 2),
 (19, 4, 'AC403', DATE_SUB(CURDATE(), INTERVAL 35 DAY), 'VGHS', 'VNSI', 2.10, 1, 2),
 (20, 4, 'AC404', DATE_SUB(CURDATE(), INTERVAL 27 DAY), 'VNSI', 'VGHS', 2.05, 1, 2),
 (21, 4, 'AC405', DATE_SUB(CURDATE(), INTERVAL 18 DAY), 'VGHS', 'VQPR', 1.35, 1, 2),
 (22, 4, 'AC406', DATE_SUB(CURDATE(), INTERVAL  6 DAY), 'VQPR', 'VGHS', 1.30, 1, 2),
 (23, 6, 'AC601', DATE_SUB(CURDATE(), INTERVAL 42 DAY), 'VGHS', 'VCBI', 3.00, 1, 2),
 (24, 6, 'AC602', DATE_SUB(CURDATE(), INTERVAL 34 DAY), 'VCBI', 'VGHS', 2.95, 1, 2),
 (25, 6, 'AC603', DATE_SUB(CURDATE(), INTERVAL 20 DAY), 'VGHS', 'VHHH', 4.15, 1, 2),
 (26, 6, 'AC604', DATE_SUB(CURDATE(), INTERVAL  8 DAY), 'VHHH', 'VGHS', 4.05, 1, 2);

-- ---------------------------------------------------------------------
-- Simulated sensor readings (crossing thresholds creates alerts)
-- ---------------------------------------------------------------------
-- S2-AKA engine : healthy baseline
INSERT INTO sensor_readings (component_id, aircraft_id, sensor_type, reading_value, recorded_at) VALUES
 (1, 1, 'vibration', 4.20, DATE_SUB(NOW(), INTERVAL 20 DAY)),
 (1, 1, 'vibration', 4.35, DATE_SUB(NOW(), INTERVAL 17 DAY)),
 (1, 1, 'vibration', 4.10, DATE_SUB(NOW(), INTERVAL 14 DAY)),
 (1, 1, 'vibration', 4.48, DATE_SUB(NOW(), INTERVAL 11 DAY)),
 (1, 1, 'vibration', 4.55, DATE_SUB(NOW(), INTERVAL  8 DAY)),
 (1, 1, 'vibration', 4.30, DATE_SUB(NOW(), INTERVAL  5 DAY)),
 (1, 1, 'vibration', 4.62, DATE_SUB(NOW(), INTERVAL  2 DAY)),
 (1, 1, 'vibration', 4.40, DATE_SUB(NOW(), INTERVAL  1 DAY));

-- S2-AKB engine : slowly rising but still normal
INSERT INTO sensor_readings (component_id, aircraft_id, sensor_type, reading_value, recorded_at) VALUES
 (2, 2, 'vibration', 4.10, DATE_SUB(NOW(), INTERVAL 20 DAY)),
 (2, 2, 'vibration', 4.30, DATE_SUB(NOW(), INTERVAL 16 DAY)),
 (2, 2, 'vibration', 4.55, DATE_SUB(NOW(), INTERVAL 12 DAY)),
 (2, 2, 'vibration', 4.70, DATE_SUB(NOW(), INTERVAL  8 DAY)),
 (2, 2, 'vibration', 4.85, DATE_SUB(NOW(), INTERVAL  4 DAY)),
 (2, 2, 'vibration', 4.95, DATE_SUB(NOW(), INTERVAL  1 DAY));

-- S2-AKB APU : temperature crossing the warning threshold -> High alert
INSERT INTO sensor_readings (component_id, aircraft_id, sensor_type, reading_value, recorded_at) VALUES
 (8, 2, 'temperature', 421.00, DATE_SUB(NOW(), INTERVAL 25 DAY)),
 (8, 2, 'temperature', 440.00, DATE_SUB(NOW(), INTERVAL 20 DAY)),
 (8, 2, 'temperature', 465.00, DATE_SUB(NOW(), INTERVAL 15 DAY)),
 (8, 2, 'temperature', 490.00, DATE_SUB(NOW(), INTERVAL 10 DAY)),
 (8, 2, 'temperature', 515.00, DATE_SUB(NOW(), INTERVAL  6 DAY)),
 (8, 2, 'temperature', 540.00, DATE_SUB(NOW(), INTERVAL  3 DAY)),
 (8, 2, 'temperature', 572.00, DATE_SUB(NOW(), INTERVAL  1 DAY));

-- S2-AKE engine : critical vibration -> Critical alert + automatic grounding
INSERT INTO sensor_readings (component_id, aircraft_id, sensor_type, reading_value, recorded_at) VALUES
 (4, 5, 'vibration', 4.60, DATE_SUB(NOW(), INTERVAL 18 DAY)),
 (4, 5, 'vibration', 5.20, DATE_SUB(NOW(), INTERVAL 15 DAY)),
 (4, 5, 'vibration', 5.90, DATE_SUB(NOW(), INTERVAL 12 DAY)),
 (4, 5, 'vibration', 6.60, DATE_SUB(NOW(), INTERVAL  9 DAY)),
 (4, 5, 'vibration', 7.30, DATE_SUB(NOW(), INTERVAL  6 DAY)),
 (4, 5, 'vibration', 8.10, DATE_SUB(NOW(), INTERVAL  3 DAY)),
 (4, 5, 'vibration', 8.90, DATE_SUB(NOW(), INTERVAL  1 DAY));

-- hydraulic pressures (healthy)
INSERT INTO sensor_readings (component_id, aircraft_id, sensor_type, reading_value, recorded_at) VALUES
 (6, 1, 'hydraulic_pressure', 2980.00, DATE_SUB(NOW(), INTERVAL 9 DAY)),
 (6, 1, 'hydraulic_pressure', 3010.00, DATE_SUB(NOW(), INTERVAL 4 DAY)),
 (6, 1, 'hydraulic_pressure', 2995.00, DATE_SUB(NOW(), INTERVAL 1 DAY)),
 (7, 2, 'hydraulic_pressure', 3020.00, DATE_SUB(NOW(), INTERVAL 9 DAY)),
 (7, 2, 'hydraulic_pressure', 3050.00, DATE_SUB(NOW(), INTERVAL 4 DAY)),
 (7, 2, 'hydraulic_pressure', 3010.00, DATE_SUB(NOW(), INTERVAL 1 DAY));

-- brake temperatures (normal, one High on the aircraft in Maintenance)
INSERT INTO sensor_readings (component_id, aircraft_id, sensor_type, reading_value, recorded_at) VALUES
 (10, 1, 'temperature', 245.00, DATE_SUB(NOW(), INTERVAL 8 DAY)),
 (10, 1, 'temperature', 268.00, DATE_SUB(NOW(), INTERVAL 5 DAY)),
 (10, 1, 'temperature', 259.00, DATE_SUB(NOW(), INTERVAL 2 DAY)),
 (14, 3, 'temperature', 310.00, DATE_SUB(NOW(), INTERVAL 6 DAY)),
 (14, 3, 'temperature', 388.00, DATE_SUB(NOW(), INTERVAL 3 DAY)),
 (14, 3, 'temperature', 435.00, DATE_SUB(NOW(), INTERVAL 1 DAY));

-- ---------------------------------------------------------------------
-- Work orders executed through the real procedures so timestamps,
-- audit entries, stock movements and costs stay consistent.
-- ---------------------------------------------------------------------
-- 1) S2-AKB brake pad replacement (closed)
CALL sp_create_work_order(2, 11, NULL, NULL, 'Unscheduled',
     'Brake pad replacement', 'Wear limit reached on brake assembly', 'Normal', @wo1);
CALL sp_add_work_order_part(@wo1, 8, 2);
CALL sp_assign_work_order(@wo1, 6, 1);
CALL sp_start_work_order(@wo1);
UPDATE work_orders SET labor_hours = 3.5 WHERE id = @wo1;
CALL sp_inspect_work_order(@wo1, 7, 'Pass', 'Pads replaced and tested', @insp1);
CALL sp_close_work_order(@wo1, 1, @total1);

-- 2) S2-AKA brake assembly service (closed)
CALL sp_create_work_order(1, 10, 5, NULL, 'Scheduled',
     'Brake assembly replacement', 'Scheduled brake replacement', 'Normal', @wo2);
CALL sp_add_work_order_part(@wo2, 8, 1);
CALL sp_add_work_order_part(@wo2, 9, 1);
CALL sp_assign_work_order(@wo2, 6, 1);
CALL sp_start_work_order(@wo2);
UPDATE work_orders SET labor_hours = 2.0 WHERE id = @wo2;
CALL sp_inspect_work_order(@wo2, 7, 'Pass', 'Assembly replaced, leak check OK', @insp2);
CALL sp_close_work_order(@wo2, 1, @total2);

-- 3) S2-AKB engine borescope (closed, linked to the incident)
CALL sp_create_work_order(2, 2, 2, NULL, 'Inspection',
     'Engine borescope inspection', 'Compressor blade inspection after vibration report', 'High', @wo3);
CALL sp_add_work_order_part(@wo3, 1, 1);
CALL sp_assign_work_order(@wo3, 3, 1);
CALL sp_start_work_order(@wo3);
UPDATE work_orders SET labor_hours = 5.0 WHERE id = @wo3;
CALL sp_inspect_work_order(@wo3, 2, 'Pass', 'Blades within limits, filter replaced', @insp3);
CALL sp_close_work_order(@wo3, 1, @total3);

-- 4) S2-AKC brake work order (open, waiting for assignment)
CALL sp_create_work_order(3, 14, 5, NULL, 'Scheduled',
     'Brake assembly replacement', 'Scheduled replacement due', 'High', @wo4);

-- 5) S2-AKE engine inspection (assigned to a technician)
CALL sp_create_work_order(5, 4, 2, NULL, 'Unscheduled',
     'Engine vibration investigation', 'Critical vibration alert raised', 'Critical', @wo5);
CALL sp_assign_work_order(@wo5, 3, 1);

-- 6) S2-AKF brake replacement (open, critical priority)
CALL sp_create_work_order(6, 12, 5, NULL, 'Scheduled',
     'Replace expired brake assembly', 'Calendar limit exceeded - grounded until replaced', 'Critical', @wo6);

-- ---------------------------------------------------------------------
-- Incidents and failures (root cause tracing)
-- ---------------------------------------------------------------------
INSERT INTO incidents (id, aircraft_id, incident_date, incident_type, severity, description, flight_id) VALUES
 (1, 2, DATE_SUB(NOW(), INTERVAL 22 DAY), 'Engine Failure', 'Major',
     'Engine vibration exceeded limits during climb; crew returned to base', 13),
 (2, 4, DATE_SUB(NOW(), INTERVAL 47 DAY), 'Hard Landing', 'Minor',
     'Firm landing reported, aircraft inspected after flight', 17);

INSERT INTO failures (id, aircraft_id, component_id, work_order_id, incident_id, failure_date, failure_mode, severity, root_cause, description) VALUES
 (1, 2, 2, @wo3, 1, DATE_SUB(NOW(), INTERVAL 22 DAY), 'Compressor blade fatigue', 'Major',
     'Foreign object damage on compressor blades', 'Vibration signature confirmed blade damage'),
 (2, 5, 4, NULL, NULL, DATE_SUB(NOW(), INTERVAL 12 DAY), 'Bearing wear', 'Critical',
     'Oil starvation due to blocked feed line', 'Metal particles found in oil sample'),
 (3, 1, 6, NULL, NULL, DATE_SUB(NOW(), INTERVAL 200 DAY), 'Hydraulic seal leak', 'Minor',
     'Age related seal degradation', 'Slow leak detected during walkaround'),
 (4, 6, 12, NULL, NULL, DATE_SUB(NOW(), INTERVAL 60 DAY), 'Brake overheating', 'Major',
     'Worn brake disc caused excessive heat', 'Thermal damage on wheel assembly'),
 (5, 4, 13, NULL, 2, DATE_SUB(NOW(), INTERVAL 47 DAY), 'Frame fitting crack', 'Minor',
     'Hard landing stress', 'Crack found during post incident inspection');

-- Close the "Generated" demo checkpoint
SET @app_user_id = NULL;
