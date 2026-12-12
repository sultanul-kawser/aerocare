# AeroCare — Entity–Relationship Diagram

The schema is in third normal form: every non-key attribute depends on the whole key and nothing else. Natural keys are protected by `UNIQUE` constraints and every relationship is enforced by a foreign key. All tables are InnoDB / `utf8mb4`.

```mermaid
erDiagram
    aircraft_models ||--o{ aircraft : "has"
    aircraft_models ||--o{ maintenance_tasks : "applies to"
    aircraft_models ||--o{ directives : "applies to"
    aircraft ||--o{ component_installations : "carries"
    aircraft ||--o{ flights : "operates"
    aircraft ||--o{ incidents : "suffers"
    aircraft ||--o{ failures : "records"
    aircraft ||--o{ maintenance_schedules : "is scheduled for"
    aircraft ||--o{ directive_compliance : "complies with"
    aircraft ||--o{ work_orders : "has"
    aircraft ||--o{ sensor_readings : "produces"
    aircraft ||--o{ alerts : "raises"

    component_types ||--o{ components : "classifies"
    component_types ||--o{ parts : "fits"
    component_types ||--o{ sensor_baselines : "defines limits for"
    component_types ||--o{ maintenance_tasks : "targets"
    components ||--o{ component_installations : "is mounted"
    components ||--o{ sensor_readings : "reports"
    components ||--o{ failures : "fails"
    components ||--o{ work_orders : "is repaired by"
    components ||--o{ alerts : "triggers"

    technicians ||--o{ technician_skills : "holds"
    technicians ||--o{ work_orders : "is assigned"
    technicians ||--o{ inspections : "signs"
    technicians ||--o{ users : "may log in as"

    users ||--o{ work_orders : "creates"
    users ||--o{ flights : "logs"
    users ||--o{ stock_movements : "posts"
    users ||--o{ alerts : "resolves"
    users ||--o{ audit_log : "changes"

    suppliers ||--o{ parts : "supplies"
    parts ||--o{ work_order_parts : "is allocated"
    parts ||--o{ stock_movements : "moves"
    parts ||--o{ alerts : "triggers stock alerts"

    maintenance_tasks ||--o{ maintenance_schedules : "instantiates"
    maintenance_schedules }o--o| work_orders : "completed by"
    directives ||--o{ directive_compliance : "is complied with"
    directives ||--o{ work_orders : "raises"
    directive_compliance }o--o| work_orders : "evidence"

    work_orders ||--o{ work_order_parts : "consumes"
    work_orders ||--o{ inspections : "requires"
    work_orders ||--o{ stock_movements : "issues"
    work_orders ||--o{ failures : "explains"
    work_orders ||--o{ directive_compliance : "records"
    work_orders ||--o{ maintenance_schedules : "closes"
    work_orders ||--o{ alerts : "clears"

    incidents ||--o{ failures : "contains"
    flights ||--o{ incidents : "may cause"

    aircraft_models {
        bigint id PK
        varchar manufacturer
        varchar model_name UK
        enum aircraft_category
    }
    aircraft {
        bigint id PK
        varchar registration UK
        bigint model_id FK
        varchar msn UK
        enum status
        decimal flight_hours
        int flight_cycles
        date entry_into_service
    }
    component_types {
        bigint id PK
        varchar type_name UK
        enum category
        decimal service_limit_hours
        int service_limit_cycles
        int calendar_limit_days
        varchar required_skill
    }
    components {
        bigint id PK
        varchar serial_number UK
        bigint component_type_id FK
        date manufacture_date
        date life_limit_date
        decimal accumulated_hours
        int accumulated_cycles
        enum status
    }
    component_installations {
        bigint id PK
        bigint component_id FK
        bigint aircraft_id FK
        varchar mount_position
        date installed_at
        decimal installed_hours
        int installed_cycles
        date removed_at
    }
    technicians {
        bigint id PK
        varchar employee_no UK
        varchar full_name
        varchar license_no UK
        date license_expiry
        boolean is_inspector
        decimal hourly_rate
    }
    technician_skills {
        bigint technician_id PK,FK
        varchar skill_code PK
        date certified_on
    }
    users {
        bigint id PK
        varchar username UK
        varchar password_hash
        enum role
        bigint technician_id FK,UK
        boolean is_active
    }
    flights {
        bigint id PK
        bigint aircraft_id FK
        varchar flight_number
        date flight_date
        char departure_airport
        char arrival_airport
        decimal flight_hours
        int flight_cycles
        bigint created_by FK
    }
    incidents {
        bigint id PK
        bigint aircraft_id FK
        bigint flight_id FK
        datetime incident_date
        enum incident_type
        enum severity
    }
    failures {
        bigint id PK
        bigint aircraft_id FK
        bigint component_id FK
        bigint work_order_id FK
        bigint incident_id FK
        datetime failure_date
        varchar failure_mode
        enum severity
    }
    suppliers {
        bigint id PK
        varchar supplier_name UK
        varchar country
        int lead_time_days
    }
    parts {
        bigint id PK
        varchar part_number UK
        varchar part_name
        bigint component_type_id FK
        bigint supplier_id FK
        decimal unit_price
        int stock_qty
        int min_stock
        varchar bin_location
    }
    maintenance_tasks {
        bigint id PK
        varchar task_code UK
        varchar task_name
        bigint component_type_id FK
        bigint aircraft_model_id FK
        int interval_hours
        int interval_cycles
        int interval_days
        boolean is_mandatory
    }
    maintenance_schedules {
        bigint id PK
        bigint aircraft_id FK
        bigint task_id FK
        date due_date
        decimal due_hours
        int due_cycles
        datetime completed_at
        bigint work_order_id FK
    }
    directives {
        bigint id PK
        enum directive_type
        varchar directive_number UK
        bigint aircraft_model_id FK
        date issue_date
        date due_date
    }
    directive_compliance {
        bigint id PK
        bigint directive_id FK
        bigint aircraft_id FK
        date complied_at
        bigint work_order_id FK
    }
    work_orders {
        bigint id PK
        varchar wo_number UK
        bigint aircraft_id FK
        bigint component_id FK
        bigint task_id FK
        bigint directive_id FK
        enum wo_type
        varchar title
        enum status
        enum priority
        bigint assigned_technician_id FK
        bigint inspector_id FK
        datetime opened_at
        datetime closed_at
        decimal labor_hours
        decimal parts_cost
        decimal labor_cost
        decimal total_cost
    }
    work_order_parts {
        bigint id PK
        bigint work_order_id FK
        bigint part_id FK
        int quantity
        decimal unit_price
        datetime added_at
    }
    inspections {
        bigint id PK
        bigint work_order_id FK
        bigint inspector_id FK
        datetime inspected_at
        enum result
        char signature_hash
    }
    stock_movements {
        bigint id PK
        bigint part_id FK
        enum movement_type
        int quantity
        decimal unit_price
        bigint work_order_id FK
        bigint created_by FK
        datetime created_at
    }
    sensor_baselines {
        bigint id PK
        bigint component_type_id FK
        enum sensor_type
        decimal baseline_value
        decimal warning_low
        decimal warning_high
        decimal critical_low
        decimal critical_high
    }
    sensor_readings {
        bigint id PK
        bigint component_id FK
        bigint aircraft_id FK
        enum sensor_type
        decimal reading_value
        enum reading_status
        decimal deviation_pct
        datetime recorded_at
    }
    alerts {
        bigint id PK
        bigint aircraft_id FK
        bigint component_id FK
        bigint part_id FK
        bigint reading_id FK
        bigint work_order_id FK
        enum severity
        enum category
        varchar message
        enum status
        datetime created_at
        bigint resolved_by FK
    }
    audit_log {
        bigint id PK
        varchar table_name
        bigint record_id
        enum action
        varchar field_name
        varchar old_value
        varchar new_value
        bigint changed_by FK
        datetime changed_at
        varchar reason
    }
```

---

## Table dictionary

### Fleet
| Table | Purpose |
|---|---|
| `aircraft_models` | Manufacturer/model catalogue (A320neo, 737-800, ATR 72-600, 787-9) used by aircraft, tasks and directives. |
| `aircraft` | Serialised fleet register. `flight_hours` and `flight_cycles` are the counters used by component life, schedules and flights. Status is constrained to `In Service`, `Grounded`, `Maintenance`, `Retired`. |

### Components
| Table | Purpose |
|---|---|
| `component_types` | Type catalogue with service limits and the required technician skill. |
| `components` | Serialised parts with accumulated hours/cycles, calendar life and status. |
| `component_installations` | Immutable installation history: which component sat on which aircraft, where, and the aircraft hour/cycle snapshot. Removal fills `removed_at` and the closing counters instead of deleting the row. |

### People and access
| Table | Purpose |
|---|---|
| `technicians` | Licensed staff. `license_expiry` and `is_inspector` drive assignment and dual sign-off rules. |
| `technician_skills` | Many-to-many capability matrix; assignment rejects a technician without the component type's required skill. |
| `users` | Application logins with bcrypt hashes, a role enum and an optional 1:1 link to a technician. |

### Maintenance programme
| Table | Purpose |
|---|---|
| `maintenance_tasks` | Reusable task library with hour/cycle/day intervals and a mandatory flag. |
| `maintenance_schedules` | A task applied to an aircraft with due date/hours/cycles. Completing it links the work order that closed it. |
| `directives` | Airworthiness Directives (AD) and Service Bulletins (SB) per aircraft model, with a compliance deadline. |
| `directive_compliance` | Proof that an aircraft complied, optionally linked to the closing work order. Overdue directives without a compliance row block release. |

### Work execution
| Table | Purpose |
|---|---|
| `work_orders` | The maintenance job. Forward-only status, priority, assignee, inspector, timestamps and cost columns. |
| `work_order_parts` | Parts allocated to a job with the price captured at allocation time. Insertion is blocked unless the part is compatible and the order is active. |
| `inspections` | Independent sign-off records. `signature_hash` is a SHA-256 digest of the work order, inspector and timestamp. Append-only. |
| `stock_movements` | Inventory ledger: receipt, issue, adjustment, return, with unit price, optional work order and posting user. |

### Condition monitoring and safety
| Table | Purpose |
|---|---|
| `sensor_baselines` | Per component type and sensor: baseline, warning and critical thresholds. |
| `sensor_readings` | Time-series readings. A `BEFORE INSERT` trigger classifies each row and computes deviation from baseline. |
| `alerts` | Polymorphic safety/inventory/maintenance alerts linked to aircraft, component, part, reading or work order. Critical alerts ground aircraft. |
| `incidents` | Operational incidents, optionally tied to a flight. |
| `failures` | Component failures with mode, severity and root cause; optionally linked to an incident and the rectifying work order. |
| `audit_log` | Append-only change history: table, record, action, field, old/new value, acting user, timestamp and reason. Update and delete are blocked by triggers. |

---

## Normalisation notes

- **1NF** — every column is atomic; no repeating groups. Skills and parts are separate tables, not comma lists.
- **2NF** — `technician_skills` uses the composite key `(technician_id, skill_code)`; no non-key attribute depends on only part of it.
- **3NF** — prices, model names, type names and supplier details are stored once and referenced by id. Work-order line prices are intentionally denormalised snapshots (the price at the time of allocation), which is a business requirement rather than a transitive dependency.
- **Integrity** — foreign keys use `RESTRICT`/`CASCADE` deliberately; safety records are protected by delete-blocking triggers as well as by application rules. `CHECK` constraints cover positive quantities, non-negative costs, valid life percentages and chronological dates.
