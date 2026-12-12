# AeroCare — Feature Coverage & Requirements Traceability

This matrix links each capability to the database object that enforces it, the API route that exposes it and the screen where it can be demonstrated. Requirement tags used in the SQL comments (`FR-n`) are shown where they apply.

---

## 1. Fleet and component management

| Capability | Database | API | UI |
|---|---|---|---|
| Aircraft model catalogue | `aircraft_models`, `UNIQUE(model_name)` | `GET/POST/PUT /resources/models` | Fleet → aircraft form; Maintenance → task/directive forms |
| Aircraft register with status, hours and cycles | `aircraft`, `CHECK` on counters, status enum | `/resources/aircraft` | Fleet |
| Live aircraft health and blocker explanation | `v_aircraft_health`, `fn_airworthiness_reason` | `GET /aircraft/{id}/airworthiness`, `/dashboard` | Fleet detail, Dashboard |
| Release an aircraft only when airworthy (FR-21) | `sp_release_aircraft`, `trg_aircraft_before_release` | `POST /aircraft/{id}/release` | Fleet → Release |
| Manual grounding with reason | `sp_ground_aircraft` | `POST /aircraft/{id}/ground` | Fleet → Ground |
| Component type catalogue and service limits | `component_types` | `/resources/component_types` | Components form, Maintenance |
| Serialised components with accumulated life (FR-4) | `components`, `fn_component_life_pct` | `/resources/components`, `v_component_life` | Components |
| Install / remove component with hour snapshots (FR-3) | `component_installations`, `sp_install_component`, `sp_remove_component`, `trg_install_*` | `POST /components/{id}/install\|remove` | Components → Install/Remove |
| Component risk score (FR-19) | `v_component_risk` | `GET /reports/component-risk` | Reports, Dashboard top-risk list |

## 2. Work-order lifecycle (FR-6, FR-7, FR-10, FR-11, FR-13, FR-15, FR-26)

| Capability | Database | API | UI |
|---|---|---|---|
| Create work order (starts `Open`) | `sp_create_work_order`, `trg_wo_before_insert` | `POST /work-orders` | Work orders → New |
| Forward-only status machine | `trg_wo_before_update` | — | Status tabs; invalid transitions are refused |
| Assign licensed, skilled technician (FR-10) | `sp_assign_work_order` | `POST /work-orders/{id}/assign` | Detail → Assign |
| Start work | `sp_start_work_order` | `/start` | Detail → Start work |
| Independent inspection with dual sign-off (FR-11) | `inspections`, `sp_inspect_work_order`, signature hash | `/inspect` | Detail → Record inspection |
| Allocate compatible part (FR-13, FR-15) | `work_order_parts`, `trg_wop_before_insert` | `/parts` | Detail → Add part |
| Close as one transaction (FR-7) | `sp_close_work_order` | `/close` | Detail → Close |
| Void with reason, never delete (FR-26) | `void_reason`, `trg_wo_block_delete` | `/void` | Detail → Void |
| Cost posting (labour + parts) | `work_orders.parts_cost/labor_cost/total_cost` | detail payload | Detail, Reports |
| Work-order register and history | `v_work_order_summary`, `audit_log` | `GET /resources/work_orders` | Work orders |

## 3. Maintenance programme (FR-5, FR-8)

| Capability | Database | API | UI |
|---|---|---|---|
| Reusable task library with intervals | `maintenance_tasks` | `/resources/tasks` | Maintenance → Task library |
| Aircraft schedules and due status | `maintenance_schedules`, `v_maintenance_due` | `/resources/schedules` | Maintenance → Schedules |
| Complete a schedule | `completed_at`, optional `work_order_id` | `PUT /resources/schedules/{id}` | Schedules → Complete |
| Airworthiness directives / service bulletins | `directives`, `directive_compliance` | `/resources/directives` | Maintenance → Directives |
| Overdue directive blocks release | `fn_airworthiness_reason` | release endpoint | Fleet detail error text |

## 4. Condition monitoring and alerts (FR-16, FR-17, FR-20, FR-24)

| Capability | Database | API | UI |
|---|---|---|---|
| Sensor thresholds per component type | `sensor_baselines` | `/resources` (read) | Monitoring form context |
| Reading classification and deviation | `trg_reading_before_insert`, `deviation_pct` | `POST /readings` | Monitoring → Add reading |
| Automatic alert on threshold crossing | `trg_reading_after_insert` | returned with reading | Alerts |
| Critical alert grounds the aircraft | `trg_alert_after_insert` | — | Fleet badge, Demo |
| Alert lifecycle with resolution and audit | `sp_resolve_alert`, `trg_alert_audit_status` | `POST /alerts/{id}/resolve` | Alerts → Resolve |
| Trend and moving average (FR-18) | `v_sensor_trend` (`LAG`, `AVG … ROWS BETWEEN`) | `GET /readings` | Monitoring chart |
| Stock alert raised/cleared by triggers | `trg_part_stock_alert` | `POST /parts/{id}/receive` | Inventory, Alerts |

## 5. Inventory (FR-12, FR-14)

| Capability | Database | API | UI |
|---|---|---|---|
| Part catalogue and stock levels | `parts`, `CHECK (stock_qty >= 0)` | `/resources/parts` | Inventory → Parts |
| Reorder suggestion and stock state | `v_inventory_status` | via parts list | Inventory table |
| Receive stock in a transaction | `sp_receive_stock`, `stock_movements` | `POST /parts/{id}/receive` | Inventory → Receive |
| Issue stock on work-order close | `sp_close_work_order` | `/work-orders/{id}/close` | Detail → Close |
| Immutable stock ledger | `stock_movements`, `trg_stock_block_delete` | `/resources/stock_movements` | Inventory → Stock ledger |

## 6. People, suppliers and access (FR-25)

| Capability | Database | API | UI |
|---|---|---|---|
| Technician register, licence and skills | `technicians`, `technician_skills` | `/resources/technicians` | People → Technicians |
| Assignment eligibility | `sp_assign_work_order` | assign endpoint | Detail → Assign |
| Application users with bcrypt passwords | `users.password_hash` | `/resources/users` (Admin) | People → Users |
| Role-based navigation and API guards | role enum + `permissions_for()` | every route | Sidebar per login |
| Database roles / least privilege | `sql/08_grants.sql` | — | — |

## 7. Reporting and audit (FR-23, FR-27)

| Capability | Database | API | UI |
|---|---|---|---|
| Aircraft health and readiness | `v_aircraft_health` | `/dashboard` | Dashboard |
| Component risk | `v_component_risk` | `/reports/component-risk` | Reports |
| Failure statistics by type | `v_failure_statistics`, `GROUP BY … HAVING` | `/reports/failure-statistics` | Reports |
| Supplier quality | `v_supplier_quality` | `/reports/supplier-quality` | Reports |
| Incident/failure rate per 1000 h | `v_incident_rate` | `/reports/incident-rate` | Reports |
| Maintenance cost with running total | `v_maintenance_cost`, `SUM() OVER` | `/reports/maintenance-cost` | Reports, Dashboard cost chart |
| Sensor trend analysis | `v_sensor_trend` | `/reports/sensor-trends` | Reports, Monitoring |
| Inventory status | `v_inventory_status` | `/reports/inventory-status` | Reports, Inventory |
| Work-order summary | `v_work_order_summary` | `/reports/work-orders` | Reports |
| CSV export | — | rows from report endpoint | Reports → Export CSV |
| Append-only audit trail | `audit_log`, `trg_audit_block_*` | `/resources/audit_log` | Audit trail, Demo |

## 8. Non-functional requirements

| Requirement | How it is met |
|---|---|
| **3NF schema** | 25 tables, natural keys, no repeating groups; see `docs/ER-DIAGRAM.md` |
| **Referential integrity** | Foreign keys on every relationship, deliberate `RESTRICT`/`CASCADE` |
| **Domain integrity** | `ENUM` statuses, `CHECK` constraints, `UNIQUE` natural keys, `NOT NULL` |
| **Transactions** | Work-order close, stock receipt, flight logging, release, work-order creation |
| **Concurrency safety** | `SELECT … FOR UPDATE` on stock rows inside the close transaction; unique work-order numbers |
| **Security** | Prepared statements everywhere, bcrypt (cost 12), server-side validation, role checks, session cookies, `HttpOnly`/`SameSite` |
| **Auditability** | Every status change stores old/new value, user, timestamp and reason; audit table is append-only |
| **Data retention** | Delete-blocking triggers for work orders, allocations, inspections, failures, stock movements and audit rows |
| **Explainability** | `fn_airworthiness_reason` returns the exact blocking reason shown to the user |
| **Usability** | Responsive layout, keyboard-friendly modals, focus states, empty states, inline validation errors, toast feedback |
| **Offline demo** | Chart.js vendored locally; no CDN or internet required |
| **Portability** | Plain PHP 8 + vanilla JS; runs from XAMPP on Windows, Linux or macOS |
| **Reproducibility** | Ordered SQL files + delimiter-aware installer + relative seed dates |

---

## 9. Screens by role

| Screen | Admin | Engineer | Technician | Inspector | Store Manager |
|---|:--:|:--:|:--:|:--:|:--:|
| Dashboard | ✓ | ✓ | ✓ | ✓ | ✓ |
| Fleet | ✓ | ✓ | ✓ | ✓ | — |
| Components | ✓ | ✓ | ✓ | ✓ | — |
| Work orders | ✓ | ✓ | ✓ | ✓ | — |
| Alerts | ✓ | ✓ | ✓ | ✓ | ✓ |
| Condition monitoring | ✓ | ✓ | ✓ | ✓ | — |
| Inventory | ✓ | ✓ | — | — | ✓ |
| Maintenance | ✓ | ✓ | — | — | — |
| People & suppliers | ✓ | ✓ | — | — | ✓ |
| Reports | ✓ | ✓ | ✓ | ✓ | ✓ |
| Audit trail | ✓ | ✓ | — | ✓ | — |
| Demo scenario | ✓ | ✓ | — | — | — |
| Reset database | ✓ | — | — | — | — |

The sidebar is filtered by `state.permissions`, but the API independently enforces the same rules — hiding a button is not the security control.

---

## 10. Chapter mapping (suggested report structure)

| Report chapter | Evidence in this project |
|---|---|
| 1. Introduction | `README.md` §1–2 |
| 2. Requirement analysis | This document, §1–8 |
| 3. System design | `docs/ER-DIAGRAM.md`, project layout |
| 4. Database implementation | `sql/01_schema.sql`, `02_functions.sql`, `03_triggers.sql`, `04_procedures.sql` |
| 5. Query implementation | `sql/05_views.sql`, `sql/07_queries.sql` |
| 6. Application implementation | `public/` (API + SPA), `docs/ER-DIAGRAM.md` |
| 7. Demonstration | `docs/DEMO.md` |
| 8. Testing | README §7, this matrix, role/screen table |
| 9. Conclusion | — |
