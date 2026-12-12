<?php
declare(strict_types=1);

/**
 * Generic CRUD resources. Every write goes through the database, so CHECK
 * constraints and triggers remain the single source of truth.
 */
function resources(): array
{
    return [
        'aircraft' => [
            'table'   => 'aircraft',
            'label'   => 'Aircraft',
            'list'    => "SELECT a.id, a.registration, a.model_id, m.model_name, m.manufacturer,
                                 a.msn, a.status, a.flight_hours, a.flight_cycles, a.entry_into_service,
                                 (SELECT COUNT(*) FROM component_installations ci
                                   WHERE ci.aircraft_id = a.id AND ci.removed_at IS NULL) AS component_count,
                                 (SELECT COUNT(*) FROM work_orders wo
                                   WHERE wo.aircraft_id = a.id AND wo.status NOT IN ('Closed','Void')) AS open_work_orders,
                                 (SELECT COUNT(*) FROM alerts al
                                   WHERE al.aircraft_id = a.id AND al.status IN ('Open','Acknowledged')) AS open_alerts
                            FROM aircraft a
                            JOIN aircraft_models m ON m.id = a.model_id
                           WHERE 1 = 1",
            'id'      => 'a.id',
            'order'   => 'a.registration',
            'search'  => ['a.registration', 'a.msn', 'm.model_name'],
            'fields'  => [
                'registration' => 'text', 'model_id' => 'int', 'msn' => 'text',
                'status' => 'text', 'entry_into_service' => 'date',
            ],
            'required' => ['registration', 'model_id', 'msn'],
            'write_roles' => ['Admin', 'Engineer'],
            'delete' => true,
        ],

        'models' => [
            'table'  => 'aircraft_models',
            'label'  => 'Aircraft model',
            'list'   => "SELECT m.*, (SELECT COUNT(*) FROM aircraft a WHERE a.model_id = m.id) AS aircraft_count
                           FROM aircraft_models m WHERE 1 = 1",
            'id'     => 'm.id',
            'order'  => 'm.model_name',
            'search' => ['m.model_name', 'm.manufacturer'],
            'fields' => ['manufacturer' => 'text', 'model_name' => 'text', 'aircraft_category' => 'text'],
            'required' => ['manufacturer', 'model_name', 'aircraft_category'],
            'write_roles' => ['Admin', 'Engineer'],
            'delete' => true,
        ],

        'component_types' => [
            'table'  => 'component_types',
            'label'  => 'Component type',
            'list'   => "SELECT ct.*, (SELECT COUNT(*) FROM components c WHERE c.component_type_id = ct.id) AS component_count
                           FROM component_types ct WHERE 1 = 1",
            'id'     => 'ct.id',
            'order'  => 'ct.type_name',
            'search' => ['ct.type_name', 'ct.category'],
            'fields' => [
                'type_name' => 'text', 'category' => 'text', 'service_limit_hours' => 'decimal',
                'service_limit_cycles' => 'int', 'calendar_limit_days' => 'int',
                'required_skill' => 'text', 'description' => 'text',
            ],
            'required' => ['type_name', 'category', 'service_limit_hours', 'service_limit_cycles'],
            'write_roles' => ['Admin', 'Engineer'],
            'delete' => true,
        ],

        'components' => [
            'table'  => 'components',
            'label'  => 'Component',
            'list'   => "SELECT cl.component_id AS id, cl.serial_number, cl.component_type_id, cl.type_name,
                                 cl.category, cl.component_status, cl.aircraft_id, cl.registration,
                                 cl.mount_position, cl.installed_at, cl.life_used_pct, cl.remaining_hours,
                                 cl.remaining_days, cl.life_limit_date, cl.life_state,
                                 COALESCE(cr.risk_score, 0) AS risk_score,
                                 COALESCE(cr.risk_class, 'Low') AS risk_class,
                                 c.accumulated_hours, c.accumulated_cycles, c.notes,
                                 cl.required_skill
                            FROM v_component_life cl
                            JOIN components c ON c.id = cl.component_id
                            LEFT JOIN v_component_risk cr ON cr.component_id = cl.component_id
                           WHERE 1 = 1",
            'id'     => 'cl.component_id',
            'order'  => 'cl.serial_number',
            'search' => ['cl.serial_number', 'cl.type_name', 'cl.registration'],
            'fields' => [
                'serial_number' => 'text', 'component_type_id' => 'int',
                'manufacture_date' => 'date', 'life_limit_date' => 'date',
                'accumulated_hours' => 'decimal', 'accumulated_cycles' => 'int',
                'status' => 'text', 'notes' => 'text',
            ],
            'required' => ['serial_number', 'component_type_id'],
            'write_roles' => ['Admin', 'Engineer'],
            'delete' => true,
        ],

        'technicians' => [
            'table'  => 'technicians',
            'label'  => 'Technician',
            'list'   => "SELECT t.*,
                                 (SELECT GROUP_CONCAT(ts.skill_code ORDER BY ts.skill_code SEPARATOR ', ')
                                    FROM technician_skills ts WHERE ts.technician_id = t.id) AS skills,
                                 (SELECT COUNT(*) FROM work_orders wo
                                   WHERE wo.assigned_technician_id = t.id
                                     AND wo.status NOT IN ('Closed','Void')) AS open_assignments,
                                 CASE WHEN t.license_expiry < CURDATE() THEN 1 ELSE 0 END AS license_expired
                            FROM technicians t WHERE 1 = 1",
            'id'     => 't.id',
            'order'  => 't.full_name',
            'search' => ['t.full_name', 't.employee_no', 't.license_no'],
            'fields' => [
                'employee_no' => 'text', 'full_name' => 'text', 'license_no' => 'text',
                'license_expiry' => 'date', 'is_inspector' => 'bool', 'hourly_rate' => 'decimal',
                'phone' => 'text', 'email' => 'text', 'is_active' => 'bool',
            ],
            'required' => ['employee_no', 'full_name', 'license_no', 'license_expiry'],
            'write_roles' => ['Admin', 'Engineer'],
            'delete' => true,
            'skills' => true,
        ],

        'users' => [
            'table'  => 'users',
            'label'  => 'User account',
            'list'   => "SELECT u.id, u.username, u.full_name, u.role, u.technician_id,
                                 u.is_active, u.created_at, t.full_name AS technician_name
                            FROM users u LEFT JOIN technicians t ON t.id = u.technician_id
                           WHERE 1 = 1",
            'id'     => 'u.id',
            'order'  => 'u.username',
            'search' => ['u.username', 'u.full_name', 'u.role'],
            'fields' => [
                'username' => 'text', 'full_name' => 'text', 'role' => 'text',
                'technician_id' => 'int', 'is_active' => 'bool',
            ],
            'required' => ['username', 'full_name', 'role'],
            'write_roles' => ['Admin'],
            'delete' => false,
            'password' => true,
        ],

        'suppliers' => [
            'table'  => 'suppliers',
            'label'  => 'Supplier',
            'list'   => "SELECT s.*, (SELECT COUNT(*) FROM parts p WHERE p.supplier_id = s.id) AS part_count
                            FROM suppliers s WHERE 1 = 1",
            'id'     => 's.id',
            'order'  => 's.supplier_name',
            'search' => ['s.supplier_name', 's.country', 's.contact_name'],
            'fields' => [
                'supplier_name' => 'text', 'contact_name' => 'text', 'email' => 'text',
                'phone' => 'text', 'country' => 'text', 'lead_time_days' => 'int',
            ],
            'required' => ['supplier_name'],
            'write_roles' => ['Admin', 'Store Manager'],
            'delete' => true,
        ],

        'parts' => [
            'table'  => 'parts',
            'label'  => 'Part',
            'list'   => "SELECT v.part_id AS id, v.*, p.component_type_id, p.supplier_id, p.bin_location, p.is_active
                            FROM v_inventory_status v JOIN parts p ON p.id = v.part_id
                           WHERE 1 = 1",
            'id'     => 'v.part_id',
            'order'  => 'v.part_number',
            'search' => ['v.part_number', 'v.part_name', 'v.supplier_name', 'v.component_type'],
            'fields' => [
                'part_number' => 'text', 'part_name' => 'text', 'component_type_id' => 'int',
                'supplier_id' => 'int', 'unit_price' => 'decimal', 'stock_qty' => 'int',
                'min_stock' => 'int', 'bin_location' => 'text', 'is_active' => 'bool',
            ],
            'required' => ['part_number', 'part_name', 'component_type_id', 'supplier_id', 'unit_price'],
            'write_roles' => ['Admin', 'Store Manager'],
            'delete' => true,
        ],

        'tasks' => [
            'table'  => 'maintenance_tasks',
            'label'  => 'Maintenance task',
            'list'   => "SELECT t.*, ct.type_name AS component_type,
                                 am.model_name,
                                 (SELECT COUNT(*) FROM maintenance_schedules ms WHERE ms.task_id = t.id) AS schedule_count
                            FROM maintenance_tasks t
                            LEFT JOIN component_types ct ON ct.id = t.component_type_id
                            LEFT JOIN aircraft_models am ON am.id = t.aircraft_model_id
                           WHERE 1 = 1",
            'id'     => 't.id',
            'order'  => 't.task_code',
            'search' => ['t.task_code', 't.task_name', 'ct.type_name'],
            'fields' => [
                'task_code' => 'text', 'task_name' => 'text', 'component_type_id' => 'int',
                'aircraft_model_id' => 'int', 'interval_hours' => 'int', 'interval_cycles' => 'int',
                'interval_days' => 'int', 'is_mandatory' => 'bool',
                'required_skill' => 'text', 'description' => 'text',
            ],
            'required' => ['task_code', 'task_name'],
            'write_roles' => ['Admin', 'Engineer'],
            'delete' => true,
        ],

        'directives' => [
            'table'  => 'directives',
            'label'  => 'Directive / bulletin',
            'list'   => "SELECT d.*, am.model_name,
                                 (SELECT COUNT(*) FROM directive_compliance dc
                                   WHERE dc.directive_id = d.id) AS complied_aircraft,
                                 CASE WHEN d.due_date < CURDATE() THEN 1 ELSE 0 END AS overdue
                            FROM directives d
                            JOIN aircraft_models am ON am.id = d.aircraft_model_id
                           WHERE 1 = 1",
            'id'     => 'd.id',
            'order'  => 'd.due_date',
            'search' => ['d.directive_number', 'd.title', 'am.model_name'],
            'fields' => [
                'directive_type' => 'text', 'directive_number' => 'text', 'title' => 'text',
                'aircraft_model_id' => 'int', 'issue_date' => 'date', 'due_date' => 'date',
                'description' => 'text',
            ],
            'required' => ['directive_type', 'directive_number', 'title', 'aircraft_model_id', 'issue_date', 'due_date'],
            'write_roles' => ['Admin', 'Engineer'],
            'delete' => true,
        ],

        'schedules' => [
            'table'  => 'maintenance_schedules',
            'label'  => 'Maintenance schedule',
            'list'   => "SELECT v.* FROM v_maintenance_due v WHERE 1 = 1",
            'id'     => 'v.schedule_id',
            'order'  => 'v.due_date',
            'search' => ['v.registration', 'v.task_code', 'v.task_name'],
            'fields' => [
                'aircraft_id' => 'int', 'task_id' => 'int', 'due_date' => 'date',
                'due_hours' => 'decimal', 'due_cycles' => 'int', 'completed_at' => 'datetime',
                'work_order_id' => 'int',
            ],
            'required' => ['aircraft_id', 'task_id', 'due_date'],
            'write_roles' => ['Admin', 'Engineer'],
            'delete' => true,
        ],

        'failures' => [
            'table'  => 'failures',
            'label'  => 'Failure',
            'list'   => "SELECT f.*, a.registration, c.serial_number, ct.type_name AS component_type,
                                 wo.wo_number, i.incident_type
                            FROM failures f
                            JOIN aircraft a ON a.id = f.aircraft_id
                            JOIN components c ON c.id = f.component_id
                            JOIN component_types ct ON ct.id = c.component_type_id
                            LEFT JOIN work_orders wo ON wo.id = f.work_order_id
                            LEFT JOIN incidents i ON i.id = f.incident_id
                           WHERE 1 = 1",
            'id'     => 'f.id',
            'order'  => 'f.failure_date DESC',
            'search' => ['c.serial_number', 'f.failure_mode', 'a.registration', 'f.root_cause'],
            'fields' => [
                'aircraft_id' => 'int', 'component_id' => 'int', 'work_order_id' => 'int',
                'incident_id' => 'int', 'failure_date' => 'datetime', 'failure_mode' => 'text',
                'severity' => 'text', 'root_cause' => 'text', 'description' => 'text',
            ],
            'required' => ['aircraft_id', 'component_id', 'failure_date', 'failure_mode', 'severity'],
            'write_roles' => ['Admin', 'Engineer', 'Inspector'],
            'delete' => false,
        ],

        'incidents' => [
            'table'  => 'incidents',
            'label'  => 'Incident',
            'list'   => "SELECT i.*, a.registration, f.flight_number
                            FROM incidents i
                            JOIN aircraft a ON a.id = i.aircraft_id
                            LEFT JOIN flights f ON f.id = i.flight_id
                           WHERE 1 = 1",
            'id'     => 'i.id',
            'order'  => 'i.incident_date DESC',
            'search' => ['a.registration', 'i.incident_type', 'i.description'],
            'fields' => [
                'aircraft_id' => 'int', 'incident_date' => 'datetime', 'incident_type' => 'text',
                'severity' => 'text', 'description' => 'text', 'flight_id' => 'int',
            ],
            'required' => ['aircraft_id', 'incident_date', 'incident_type', 'severity', 'description'],
            'write_roles' => ['Admin', 'Engineer', 'Inspector'],
            'delete' => false,
        ],

        'work_orders' => [
            'table'  => 'work_orders',
            'label'  => 'Work order',
            'list'   => "SELECT * FROM v_work_order_summary WHERE 1 = 1",
            'id'     => 'id',
            'order'  => 'opened_at DESC',
            'search' => ['wo_number', 'registration', 'title', 'technician_name', 'component_type'],
            'fields' => [],
            'required' => [],
            'write_roles' => [],
            'delete' => false,
        ],

        'alerts' => [
            'table'  => 'alerts',
            'label'  => 'Alert',
            'list'   => "SELECT al.*, a.registration, c.serial_number, p.part_number, wo.wo_number
                            FROM alerts al
                            LEFT JOIN aircraft a ON a.id = al.aircraft_id
                            LEFT JOIN components c ON c.id = al.component_id
                            LEFT JOIN parts p ON p.id = al.part_id
                            LEFT JOIN work_orders wo ON wo.id = al.work_order_id
                           WHERE 1 = 1",
            'id'     => 'al.id',
            'order'  => 'al.created_at DESC',
            'search' => ['al.message', 'a.registration', 'c.serial_number', 'p.part_number'],
            'fields' => [],
            'required' => [],
            'write_roles' => [],
            'delete' => false,
        ],

        'flights' => [
            'table'  => 'flights',
            'label'  => 'Flight',
            'list'   => "SELECT f.*, a.registration, u.full_name AS logged_by
                            FROM flights f
                            JOIN aircraft a ON a.id = f.aircraft_id
                            LEFT JOIN users u ON u.id = f.created_by
                           WHERE 1 = 1",
            'id'     => 'f.id',
            'order'  => 'f.flight_date DESC, f.id DESC',
            'search' => ['f.flight_number', 'a.registration', 'f.departure_airport', 'f.arrival_airport'],
            'fields' => [],
            'required' => [],
            'write_roles' => [],
            'delete' => false,
        ],

        'stock_movements' => [
            'table'  => 'stock_movements',
            'label'  => 'Stock movement',
            'list'   => "SELECT sm.*, p.part_number, p.part_name, wo.wo_number, u.full_name AS created_by_name
                            FROM stock_movements sm
                            JOIN parts p ON p.id = sm.part_id
                            LEFT JOIN work_orders wo ON wo.id = sm.work_order_id
                            LEFT JOIN users u ON u.id = sm.created_by
                           WHERE 1 = 1",
            'id'     => 'sm.id',
            'order'  => 'sm.created_at DESC',
            'search' => ['p.part_number', 'p.part_name', 'sm.reference_note'],
            'fields' => [],
            'required' => [],
            'write_roles' => [],
            'delete' => false,
        ],

        'inspections' => [
            'table'  => 'inspections',
            'label'  => 'Inspection',
            'list'   => "SELECT i.*, wo.wo_number, t.full_name AS inspector_name,
                                 a.registration
                            FROM inspections i
                            JOIN work_orders wo ON wo.id = i.work_order_id
                            JOIN technicians t ON t.id = i.inspector_id
                            JOIN aircraft a ON a.id = wo.aircraft_id
                           WHERE 1 = 1",
            'id'     => 'i.id',
            'order'  => 'i.inspected_at DESC',
            'search' => ['wo.wo_number', 't.full_name', 'a.registration'],
            'fields' => [],
            'required' => [],
            'write_roles' => [],
            'delete' => false,
        ],

        'audit_log' => [
            'table'  => 'audit_log',
            'label'  => 'Audit entry',
            'list'   => "SELECT al.*, u.username, u.full_name AS changed_by_name
                            FROM audit_log al LEFT JOIN users u ON u.id = al.changed_by
                           WHERE 1 = 1",
            'id'     => 'al.id',
            'order'  => 'al.changed_at DESC, al.id DESC',
            'search' => ['al.table_name', 'al.field_name', 'al.reason', 'al.old_value', 'al.new_value', 'u.username'],
            'fields' => [],
            'required' => [],
            'write_roles' => [],
            'delete' => false,
        ],
    ];
}
