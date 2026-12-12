# AeroCare — Aircraft Maintenance & Safety Management

A complete database-management course project: a normalized MySQL/MariaDB schema, business rules enforced in the database itself, a PHP REST API, and a single-page operations dashboard.

The application models a small airline maintenance organisation. Aircraft, components, technicians, parts, sensor readings, work orders, inspections and airworthiness directives are all stored in 25 normalized tables. Safety-critical rules are **not** implemented in the browser — they live in SQL triggers, stored procedures, functions and views, so they still hold if the data is changed through phpMyAdmin or another client.

```
Browser (HTML/CSS/JS + Chart.js)
        │  JSON over /api
PHP 8 API (PDO, bcrypt, role checks)
        │  prepared statements
MariaDB 10.11 ── schema · triggers · procedures · functions · views · grants
```

---

## 1. Quick start (Windows + XAMPP)

**Requirements:** XAMPP with PHP 8.1+ and MariaDB/MySQL 10.4+ (tested on PHP 8.5.13 and MariaDB 10.11.19).

1. Start **MySQL** in the XAMPP Control Panel.
2. Double-click **`start.bat`** in this folder. It verifies PHP and MySQL, installs the database on first run, starts the web server and opens the browser.
3. Sign in with any seed account (below).

Manual alternative:

```bat
C:\xampp\php\php.exe database\install.php
C:\xampp\php\php.exe -S 127.0.0.1:8000 -t public router.php
```

Then open <http://127.0.0.1:8000>.

To rebuild the database from scratch at any time:

```bat
C:\xampp\php\php.exe database\install.php --fresh
```

`--fresh` drops **only** the `aerocare` database; other databases on the same server are untouched. The same operation is available to an Admin from the **Demo scenario** page.

### Seed accounts

| Username | Password | Role | What they can do |
|---|---|---|---|
| `admin` | `admin123` | Admin | Everything, including users, audit trail and database reset |
| `engineer` | `engineer123` | Engineer | Fleet, work orders, components, maintenance, audit |
| `tanvir` | `tech123` | Technician | Dashboard, fleet, work orders, alerts, monitoring, reports |
| `nusrat` | `inspect123` | Inspector | Above plus independent inspection sign-off and audit |
| `store` | `store123` | Store Manager | Inventory, stock receipts, alerts, reports |

Passwords are hashed with **bcrypt** (cost 12). The API compares them with `password_verify()`; plaintext passwords are never stored.

---

## 2. What the application does

### Operations
- **Dashboard** — fleet KPIs, readiness, cost trend, top component risk, open work orders, latest alerts, upcoming maintenance, stock attention list.
- **Fleet** — aircraft register, live health/airworthiness, release and ground actions, aircraft history.
- **Components** — serialised component register, life consumption, install/remove with aircraft hours snapshots.
- **Work orders** — forward-only workflow `Open → Assigned → In Progress → Inspected → Closed`, plus `Void`; parts allocation, dual-sign-off inspection, cost posting, audit history.
- **Alerts** — automatic sensor/inventory/life/maintenance alerts, severity filters, resolution with audit entry.
- **Condition monitoring** — vibration/temperature/pressure readings, thresholds, trend and moving-average chart.

### Resources
- **Inventory** — parts, bin locations, reorder suggestions, stock ledger, manual receipts.
- **Maintenance** — schedules, task library (hours/cycles/days), airworthiness directives and compliance.
- **People & suppliers** — licensed technicians and skills, application users, approved suppliers.

### Insights
- **Reports** — 8 reporting views with CSV export.
- **Audit trail** — every trigger/procedure change with old and new values, user and reason.
- **Demo scenario** — the chapter-7 script runs end-to-end against the real database.

---

## 3. Project layout

```
aerospace/
├── start.bat                  one-click launcher for XAMPP
├── config.php                 DB credentials, timezone, demo IDs
├── router.php                 PHP built-in server router (/api → front controller)
├── database/
│   └── install.php            delimiter-aware installer, --fresh reset
├── sql/
│   ├── 01_schema.sql          25 tables, PK/FK/CHECK/UNIQUE, indexes
│   ├── 02_functions.sql       life %, remaining days, airworthiness reason
│   ├── 03_triggers.sql        alerts, grounding, workflow, audit, immutability
│   ├── 04_procedures.sql      transactions for logging, closing, release
│   ├── 05_views.sql           12 reporting/health views
│   ├── 06_seed.sql            realistic fleet and demo data
│   ├── 07_queries.sql         JOIN / subquery / GROUP BY / window-function queries
│   └── 08_grants.sql          database roles and least-privilege grants
├── docs/
│   ├── ER-DIAGRAM.md          Mermaid ER diagram + data dictionary
│   ├── DEMO.md                chapter-7 presentation script
│   └── REQUIREMENTS.md        feature → SQL/API/UI traceability matrix
└── public/
    ├── index.html             SPA shell
    ├── style.css              design system
    ├── js/                    core + one file per page group
    ├── vendor/chart.umd.js    Chart.js 4.4.1 (local, works offline)
    └── api/
        ├── index.php          REST router
        ├── bootstrap.php      session, DB, errors
        ├── resources.php      CRUD resource definitions
        └── lib/               Auth, Crud, Db, Http, Actions, Analytics, Demo
```

---

## 4. Database design

- **25 tables**, third normal form, InnoDB, `utf8mb4`.
- Primary keys, foreign keys, `UNIQUE` natural keys (registration, MSN, serial number, part number, task code, directive number, username, employee number), `CHECK` constraints for positive hours/prices, valid percentages and date order.
- Enumerations for statuses so invalid states cannot be stored.
- Indexes on every foreign key and common filter columns (status, dates, severity).
- Seed dates are relative to `CURDATE()`, so maintenance due dates never go stale.

See **[docs/ER-DIAGRAM.md](docs/ER-DIAGRAM.md)** for the full diagram and table-by-table description.

### Database-enforced business rules

| Rule | Object |
|---|---|
| Sensor reading outside baseline → `Low/Medium/High/Critical` classification | `trg_reading_before_insert` |
| Threshold crossing raises an alert | `trg_reading_after_insert` |
| A `Critical` alert automatically grounds the aircraft | `trg_alert_after_insert` |
| An aircraft may only become `In Service` when airworthy | `trg_aircraft_before_release` |
| Work orders start `Open`; status transitions are forward-only | `trg_wo_before_insert`, `trg_wo_before_update` |
| No deletion of work orders, parts allocations, inspections, failures, stock movements, audit rows | `trg_*_block_delete` |
| Work-order part must match the component type | `trg_wop_before_insert` |
| Low stock raises an inventory alert and clears it on receipt | `trg_part_stock_alert` |
| Every status change is written to `audit_log` with the acting user | `trg_*_audit_status`, procedures |
| Component installation keeps an immutable history | `trg_install_*` |

### Stored procedures and transactions

- `sp_create_work_order` — creates the record and audit entry atomically.
- `sp_assign_work_order` — rejects expired licences and missing skills.
- `sp_start_work_order`, `sp_inspect_work_order` — enforce role, stage and dual sign-off.
- `sp_close_work_order` — **single transaction**: deduct stock, write stock movements, compute parts + labour cost, update component hours, resolve linked alerts, complete the schedule, audit.
- `sp_release_aircraft` — calls `fn_airworthiness_reason` and refuses release when any blocker exists.
- `sp_ground_aircraft`, `sp_log_flight`, `sp_receive_stock`, `sp_resolve_alert`, `sp_add_work_order_part`, `sp_install_component`, `sp_remove_component`.

### Views and analytical SQL

`v_component_life`, `v_component_risk`, `v_aircraft_health`, `v_sensor_trend`, `v_failure_statistics`, `v_supplier_quality`, `v_incident_rate`, `v_maintenance_cost`, `v_inventory_status`, `v_work_order_summary`, `v_open_alerts`, `v_maintenance_due`.

`sql/07_queries.sql` contains ten standalone queries demonstrating:

- multi-table `JOIN` and correlated subqueries,
- derived tables and CTEs,
- `GROUP BY … HAVING`,
- `LAG`, `AVG … ROWS BETWEEN`, `RANK` and running `SUM() OVER` window functions,
- scalar function calls inside a select list.

### Roles and privileges

`sql/08_grants.sql` creates five database roles (`aerocare_admin`, `aerocare_engineer`, `aerocare_technician`, `aerocare_inspector`, `aerocare_store`) with least-privilege `GRANT`s, plus example service accounts. The web app runs as XAMPP `root` by default for convenience; point `config.php` (or the `AEROCARE_DB_*` environment variables) at a role account to run least-privilege.

---

## 5. API

All responses use `{ "ok": true, "data": … }` or `{ "ok": false, "error": "…" }`. Authentication is a PHP session cookie; the API sets `SET @app_user_id` so audit triggers know who acted.

| Method | Route | Purpose |
|---|---|---|
| `POST` | `/api/login`, `/api/logout` | Session |
| `GET` | `/api/me`, `/api/health` | Session / health check |
| `GET` | `/api/dashboard`, `/api/lookups` | Dashboard payload and select options |
| `GET` | `/api/reports`, `/api/reports/{key}` | Report catalogue and rows |
| `GET/POST/PUT/DELETE` | `/api/resources/{resource}[/{id}]` | Config-driven CRUD |
| `POST` | `/api/work-orders` | Create via `sp_create_work_order` |
| `GET` | `/api/work-orders/{id}` | Full work-order detail |
| `POST` | `/api/work-orders/{id}/{assign\|start\|inspect\|close\|void\|parts}` | Workflow actions |
| `GET` | `/api/aircraft/{id}/{airworthiness\|history}` | Release gate / history |
| `POST` | `/api/aircraft/{id}/{release\|ground}` | Airworthiness actions |
| `POST` | `/api/alerts/{id}/resolve` | Resolve with note |
| `POST` | `/api/parts/{id}/receive` | Stock receipt |
| `POST` | `/api/flights` | Flight log transaction |
| `GET/POST` | `/api/readings` | Sensor readings |
| `POST` | `/api/components/{id}/{install\|remove}` | Component lifecycle |
| `GET/POST` | `/api/demo/{state\|run\|reset}` | Demonstration |

The API validates input server-side (required fields, lengths, enums, numeric ranges, foreign keys) and checks the role for each action — the UI is not the security boundary.

---

## 6. The chapter-7 demonstration

Open **Demo scenario** as `admin` or `engineer` and press **Run demo**. The script performs:

1. Inserts an abnormal vibration reading → classified **Critical** by trigger.
2. Trigger raises a Critical alert and **grounds** the aircraft.
3. Release is attempted and **refused** by `sp_release_aircraft` / `fn_airworthiness_reason`.
4. A Critical work order is created, a compatible part allocated, technician assigned and work started.
5. A different authorised inspector signs the inspection **Pass** (dual sign-off).
6. Close transaction deducts stock, writes the ledger, posts labour + parts cost and resolves the alert.
7. Release succeeds and the aircraft returns to **In Service**.
8. The audit trail shows every automatic and manual step with the acting user.

Step **Show database result** expands the actual JSON returned by the SQL layer, which is useful for the viva. See **[docs/DEMO.md](docs/DEMO.md)** for the full narration and reset instructions.

> Run the demo as `admin`/`engineer`, not as a technician: assignment, inspection and close are role-gated exactly as they would be in production.

---

## 7. Verification

The project was exercised end-to-end in a headless Chromium session:

- every page renders for `admin`, `engineer`, `tanvir`, `nusrat` and `store` with the correct navigation for each role;
- every CRUD resource returns data;
- all 8 reports run;
- the demo completes: critical reading → alert → grounding → blocked release → work order lifecycle → inspection → close → release → audit evidence;
- write paths were tested for aircraft, components, installations, work orders, parts, stock receipts, readings, schedules, technicians and suppliers.

Useful checks:

```bat
curl http://127.0.0.1:8000/api/health
C:\xampp\php\php.exe database\install.php --fresh
```

---

## 8. Troubleshooting

| Symptom | Fix |
|---|---|
| `[ERROR] MySQL is not reachable` | Start MySQL in XAMPP; confirm port 3306 |
| `Access denied for user 'root'` | Set the MySQL root password in `config.php` or `AEROCARE_DB_PASS` |
| Port 8000 already in use | `php -S 127.0.0.1:8080 -t public router.php` |
| Page loads but API returns 500 | Check the PHP error log; usually a missing database (run the installer) |
| Charts do not render | `public/vendor/chart.umd.js` must exist; it is vendored, no internet needed |
| Login fails after changing seed data | Reset with `php database\install.php --fresh` |

---

## 9. Notes for submission

- No frameworks or build step: plain PHP + vanilla JS, so the whole project is readable and runs from a USB stick with XAMPP.
- Chart.js is bundled locally, so the demo works without internet.
- The SQL files are ordered for execution and repeatable; `database/install.php` handles `DELIMITER` blocks correctly.
- The interface is responsive (desktop, tablet, mobile) and includes keyboard-friendly modals, focus states and reduced-motion support.

---

## 10. Deploying on Render

This repository includes a Docker setup for Render. AeroCare uses **PHP and MySQL/MariaDB**; Render's built-in database is PostgreSQL and cannot run this schema unchanged. Before deploying, create an external MySQL-compatible database that allows remote connections and supports stored procedures, functions, triggers and views. Create a blank database named `aerocare` (or use the database name supplied by your provider) and keep its host, port, database name, username and password.

1. Push `Dockerfile`, `render.yaml` and `public/.htaccess` to GitHub.
2. In Render, choose **New → Blueprint**, connect this GitHub repository and apply the blueprint. It creates a Docker web service and asks for the five `AEROCARE_DB_*` values.
3. Before the first deploy completes, initialize the blank external database from this repository on a machine with PHP 8.1+ and `pdo_mysql`, using the provider credentials in the environment. For example, in PowerShell:

   ```powershell
   $env:AEROCARE_DB_HOST = "your-db-host"
   $env:AEROCARE_DB_PORT = "3306"
   $env:AEROCARE_DB_NAME = "aerocare"
   $env:AEROCARE_DB_USER = "your-db-user"
   $env:AEROCARE_DB_PASS = "your-db-password"
   php database/install.php --existing-db --skip-grants
   ```

   The database must be blank. `--existing-db` preserves the provider-created database instead of dropping and recreating it; `--skip-grants` avoids provider-level role/user creation, which is not needed for the web app. The account still needs privileges to create tables, views, routines and triggers.
4. Let Render finish the deployment. The `/api/health` check confirms the app can connect to the database. Open the service's `onrender.com` URL and sign in with a demo account from the table above.

Set these same five `AEROCARE_DB_*` values in the Render service environment. Keep passwords in Render's environment settings, not in the repository. Redeploy after changing environment values. This is a course project setup: the seeded demo accounts and passwords remain unchanged.

The Render blueprint sets `AEROCARE_ALLOW_DEMO_RESET=false` so the course demo's **Reset database** action cannot drop and rebuild the hosted database. Local XAMPP setups keep that feature enabled by default.

If your database provider requires a TLS certificate or blocks Render's outbound connections, follow that provider's connection instructions; the database must accept connections from the Render service. Schema initialization is a one-time manual step and is not run automatically on each web-service start.
