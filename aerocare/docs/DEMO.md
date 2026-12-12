# AeroCare — Chapter 7 Demonstration Script

**Scenario:** an engine vibration reading crosses the critical threshold. The database grounds the aircraft automatically, the release gate refuses to return it to service, a work order is executed through its full lifecycle, and the close transaction restores airworthiness.

Everything below is performed by **real triggers, functions and stored procedures**. The Demo page is a thin script over the same SQL objects the UI uses.

---

## 0. Preparation (2 minutes before the viva)

```bat
cd C:\Users\User\Downloads\aerospace
C:\xampp\php\php.exe database\install.php --fresh
C:\xampp\php\php.exe -S 127.0.0.1:8000 -t public router.php
```

or simply double-click `start.bat`.

1. Open <http://127.0.0.1:8000>.
2. Sign in as **admin / admin123** (or **engineer / engineer123**).
3. Open **Demo scenario** in the sidebar.
4. Confirm the header says the aircraft is airworthy and the eight-step plan is visible.

> Reset immediately before presenting. The demo is repeatable, but a clean seed makes the before/after obvious. The **Reset database** button is Admin-only and rebuilds only `aerocare`.

**Seed identifiers used by the script** (from `config.php`):

| Item | Value |
|---|---|
| Aircraft | id `1`, registration `S2-AKA` (Airbus A320neo) |
| Component | id `1` (engine, vibration sensor) |
| Performing technician | id `2`, Nusrat Jahan |
| Independent inspector | id `7`, Kamal Uddin |
| Part | id `1`, engine oil filter |
| Reading | `9.80 mm/s` vibration |

---

## 1. Walkthrough

Press **▶ Run demo**. The page executes all steps server-side in one request and renders the result cards. Use **Show database result** on any card to display the actual JSON returned by the SQL layer.

### Step 1 — Abnormal vibration recorded
`INSERT INTO sensor_readings (…, 'vibration', 9.80, NOW())`

`trg_reading_before_insert` compares the value with `sensor_baselines` for the component type, computes the deviation from baseline and sets `reading_status = 'Critical'`.

**Point to make:** classification is not application code. Insert the same row in phpMyAdmin and it is classified identically.

### Step 2 — Aircraft automatically grounded
`trg_reading_after_insert` creates a `Critical` / `Sensor` alert linked to the reading. `trg_alert_after_insert` changes `aircraft.status` from `In Service` to `Grounded` and writes the audit entry.

**Show:** Fleet badge turns red; the alert appears in the Alert centre.

### Step 3 — Release blocked (expected failure)
`CALL sp_release_aircraft(1, @user)`

The procedure calls `fn_airworthiness_reason(1)`, which finds the open Critical alert (and any other blocker) and raises an SQL error. The card is marked **expected failure / safety gate** — this is a successful demonstration of a failed operation.

**Point to make:** the same check protects direct updates. `trg_aircraft_before_release` rejects any attempt to set status to `In Service` while a blocker exists.

### Step 4 — Work order created
`CALL sp_create_work_order(1, 1, NULL, NULL, 'Unscheduled', 'Demo: engine vibration rectification', …, 'Critical')`

The procedure inserts the work order in `Open` status, generates `WO-YYYYMM-nnnnn`, and writes the audit row — one transaction.

### Step 5 — Compatible part allocated
`CALL sp_add_work_order_part(wo_id, 1, 1)`

`trg_wop_before_insert` verifies that the part's component type matches the work order's component. A filter for a different engine type is rejected.

### Step 6 — Technician assigned
`CALL sp_assign_work_order(wo_id, 2, @user)`

Checks: technician active, licence not expired, technician holds the component type's required skill (`Engine`), and the work order is still `Open`. Status becomes `Assigned`.

### Step 7 — Work started
`CALL sp_start_work_order(wo_id)`

`trg_wo_before_update` enforces the forward-only transition `Assigned → In Progress`. The script records `4.00` labour hours.

### Step 8 — Independent inspection passed
`CALL sp_inspect_work_order(wo_id, 7, 'Pass', '…')`

Dual sign-off: the inspector must be a different technician, licensed and flagged `is_inspector`. A SHA-256 signature hash is stored. Status becomes `Inspected`.

### Step 9 — Close transaction
`CALL sp_close_work_order(wo_id, @user)`

One transaction performs all of the following:

1. checks the order is `Inspected` and has a passing inspection,
2. deducts every allocated part from `parts.stock_qty`,
3. writes `Issue` rows to `stock_movements`,
4. captures labour rate and computes `parts_cost + labor_cost = total_cost`,
5. resolves alerts linked to the work order,
6. completes the linked maintenance schedule/directive compliance if present,
7. updates component accumulated hours,
8. sets `status = 'Closed'` and writes the audit trail.

**Show:** the cost breakdown in the card and the new `Issue` row in **Inventory → Stock ledger**.

### Step 10 — Aircraft released
`CALL sp_release_aircraft(1, @user)`

The alert is resolved, the work order is closed, no mandatory task or directive is overdue, so `fn_airworthiness_reason` returns `NULL` and the status changes to `In Service`.

**Point to make:** this is the *same procedure* that failed in step 3. The only thing that changed is the database state.

### Step 11 — Audit evidence
The final card lists the audit rows: reading-driven grounding, alert creation, work-order inserts and status changes, inspection signature, stock and cost posting, release. Each row carries `changed_by` (the signed-in user), `changed_at`, old/new values and a reason.

**Show:** **Audit trail** page, filter by `work_orders` or `aircraft`, and search for `S2-AKA`.

---

## 2. What the examiner should notice

| Observation | Where to prove it |
|---|---|
| Rules live in the database, not the browser | Insert a bad row in phpMyAdmin and watch it fail; the API error text is the trigger/procedure message |
| Transactions are atomic | Close a work order with a part whose stock is insufficient → nothing is partially posted |
| No destructive edits | There is no Delete button for work orders, inspections, stock movements or audit rows; triggers also block SQL `DELETE` |
| Forward-only workflow | Try `Assigned → Closed`; `trg_wo_before_update` rejects it |
| Dual sign-off | Assign the performing technician as inspector on another order; `sp_inspect_work_order` rejects it |
| Role-based access | Log in as `tanvir` (Technician): no Users page, no Void/Close; `store` sees inventory only |
| Passwords are hashed | `SELECT username, password_hash FROM users` — bcrypt `$2y$12$…` |
| Privileges | `SHOW GRANTS FOR 'aerocare_store'@'%'` |
| Analytical SQL | `sql/07_queries.sql` — JOIN, subquery, HAVING, window functions |
| Auditability | Every safety decision has a row in `audit_log` |

---

## 3. Optional live checks (phpMyAdmin or MySQL CLI)

Run these after the demo; they are read-only.

```sql
USE aerocare;

-- Reading and classification
SELECT id, sensor_type, reading_value, reading_status, deviation_pct, recorded_at
FROM sensor_readings ORDER BY id DESC LIMIT 3;

-- Alert and grounding
SELECT id, severity, category, status, message FROM alerts ORDER BY id DESC LIMIT 5;
SELECT registration, status FROM aircraft WHERE id = 1;

-- Work order and cost
SELECT wo_number, status, priority, labor_hours, parts_cost, labor_cost, total_cost
FROM v_work_order_summary WHERE aircraft_id = 1 ORDER BY id DESC LIMIT 3;

-- Stock ledger written by the close transaction
SELECT part_id, movement_type, quantity, unit_price, work_order_id, created_at
FROM stock_movements ORDER BY id DESC LIMIT 3;

-- Airworthiness gate
SELECT registration, health_score, airworthy, blockers
FROM v_aircraft_health WHERE aircraft_id = 1;

-- Audit evidence
SELECT table_name, record_id, action, field_name, old_value, new_value, changed_by, reason
FROM audit_log ORDER BY id DESC LIMIT 20;
```

Try to break it (safe, because you can reset):

```sql
-- Should fail: forward-only status transition
UPDATE work_orders SET status = 'Closed' WHERE status = 'Open' LIMIT 1;

-- Should fail: delete a safety record
DELETE FROM inspections WHERE id = 1;

-- Should fail: release with an open critical alert
CALL sp_release_aircraft(1, 1);

-- Should fail: assign a technician without the required skill
CALL sp_assign_work_order(<open_wo_id>, 3, 1);
```

---

## 4. Reset and repeat

- **UI:** Demo scenario → **Reset database** (Admin only).
- **CLI:** `C:\xampp\php\php.exe database\install.php --fresh`.

Both rebuild the `aerocare` database from `sql/01…08`. After a reset, sign in again only if the page asks; then run the demo from step 1.

If the demo was run several times during testing, reset before the final presentation so the "before" state is clean.

---

## 5. Likely viva questions

**Why put logic in triggers instead of PHP?**
The rules must hold for every writer — the web app, phpMyAdmin, a future mobile client or a batch import. Triggers and procedures centralise safety invariants and make them auditable.

**What if a trigger raises an error in the middle of the close transaction?**
The procedure runs inside a transaction; the exception rolls back every statement, so stock, costs and alerts cannot be partially updated.

**How is the work order number generated?**
`sp_create_work_order` builds `WO-YYYYMM-####` from the current date and the next sequence value inside the same transaction; the column is `UNIQUE`.

**How do you prevent a technician from inspecting their own work?**
`sp_inspect_work_order` checks `inspector_id <> assigned_technician_id`, and the inspector must be active, licensed and flagged `is_inspector`.

**What makes an aircraft unairworthy?**
`fn_airworthiness_reason` aggregates: open Critical/High alerts, an open Critical work order, expired calendar life, exceeded service limits, overdue mandatory tasks, overdue directives without compliance, and an expired technician licence on an open job. The function returns the first blocking reason, which the API displays verbatim.

**Why is `audit_log` append-only?**
`trg_audit_block_update` and `trg_audit_block_delete` reject modifications. Audit evidence that can be edited is not evidence.

**Where are window functions used?**
`v_sensor_trend` (`LAG`, moving average), `v_maintenance_cost` (running total), `v_component_risk` (rank/percent) and the report queries in `sql/07_queries.sql`.
