<?php
declare(strict_types=1);

function dashboard_data(): array
{
    $kpi = [
        'aircraft_total'   => (int) db_scalar('SELECT COUNT(*) FROM aircraft'),
        'in_service'       => (int) db_scalar("SELECT COUNT(*) FROM aircraft WHERE status = 'In Service'"),
        'grounded'         => (int) db_scalar("SELECT COUNT(*) FROM aircraft WHERE status = 'Grounded'"),
        'maintenance'      => (int) db_scalar("SELECT COUNT(*) FROM aircraft WHERE status = 'Maintenance'"),
        'open_alerts'      => (int) db_scalar("SELECT COUNT(*) FROM alerts WHERE status IN ('Open','Acknowledged')"),
        'critical_alerts'  => (int) db_scalar("SELECT COUNT(*) FROM alerts WHERE status IN ('Open','Acknowledged') AND severity = 'Critical'"),
        'open_work_orders' => (int) db_scalar("SELECT COUNT(*) FROM work_orders WHERE status NOT IN ('Closed','Void')"),
        'due_components'   => (int) db_scalar('SELECT COUNT(*) FROM v_component_life WHERE life_used_pct >= 90'),
        'low_stock'        => (int) db_scalar('SELECT COUNT(*) FROM v_inventory_status WHERE stock_state <> \'Healthy\''),
        'total_cost'       => (float) db_scalar("SELECT COALESCE(SUM(total_cost),0) FROM work_orders WHERE status = 'Closed'"),
        'overdue_tasks'    => (int) db_scalar("SELECT COUNT(*) FROM v_maintenance_due WHERE due_status = 'Overdue'"),
        'fleet_health'     => (float) db_scalar('SELECT COALESCE(ROUND(AVG(health_score),1),0) FROM v_aircraft_health'),
        'flight_hours'     => (float) db_scalar('SELECT COALESCE(SUM(flight_hours),0) FROM aircraft'),
        'incidents'        => (int) db_scalar('SELECT COUNT(*) FROM incidents'),
        'incident_rate'    => (float) db_scalar(
            "SELECT COALESCE(ROUND(COUNT(*) * 1000 / NULLIF((SELECT SUM(flight_hours) FROM aircraft),0), 2), 0)
               FROM incidents"
        ),
    ];

    $aircraft = db_all('SELECT * FROM v_aircraft_health ORDER BY health_score ASC, registration');
    $alertsBySeverity = db_all(
        "SELECT severity, COUNT(*) AS count FROM alerts
          WHERE status IN ('Open','Acknowledged') GROUP BY severity"
    );
    $alertsByCategory = db_all(
        "SELECT category, COUNT(*) AS count FROM alerts
          WHERE status IN ('Open','Acknowledged') GROUP BY category"
    );
    $riskTop = db_all(
        'SELECT component_id, serial_number, type_name, registration, life_used_pct,
                remaining_days, risk_score, risk_class
           FROM v_component_risk
          WHERE aircraft_id IS NOT NULL
          ORDER BY risk_score DESC LIMIT 8'
    );
    $riskDistribution = db_all(
        'SELECT risk_class, COUNT(*) AS count FROM v_component_risk GROUP BY risk_class'
    );
    $upcoming = db_all(
        "SELECT * FROM v_maintenance_due WHERE completed_at IS NULL ORDER BY due_date ASC LIMIT 10"
    );
    $inventory = db_all(
        "SELECT * FROM v_inventory_status WHERE stock_state <> 'Healthy'
          ORDER BY (stock_qty - min_stock) ASC LIMIT 8"
    );
    $costTrend = db_all(
        'SELECT period, SUM(total_cost) AS total_cost, SUM(labor_cost) AS labor_cost,
                SUM(parts_cost) AS parts_cost
           FROM v_maintenance_cost GROUP BY period ORDER BY period'
    );
    $incidentRate = db_all('SELECT * FROM v_incident_rate ORDER BY incidents_per_1000_fh DESC, registration');
    $riskAircraft = db_all(
        "SELECT aircraft_id, registration, status, health_score, open_alerts, critical_alerts,
                overdue_tasks, expired_components, airworthy
           FROM v_aircraft_health ORDER BY health_score ASC"
    );
    $recentAlerts = db_all('SELECT * FROM v_open_alerts ORDER BY created_at DESC LIMIT 10');
    $openWorkOrders = db_all(
        "SELECT id, wo_number, registration, title, status, priority, opened_at, technician_name
           FROM v_work_order_summary
          WHERE status NOT IN ('Closed','Void')
          ORDER BY FIELD(priority,'Critical','High','Normal','Low'), opened_at DESC LIMIT 10"
    );
    $latestReadings = db_all(
        'SELECT reading_id, component_id, serial_number, type_name, registration, sensor_type,
                unit, reading_value, reading_status, recorded_at, trend, moving_avg_5
           FROM v_sensor_trend ORDER BY recorded_at DESC LIMIT 12'
    );

    return compact(
        'kpi', 'aircraft', 'alertsBySeverity', 'alertsByCategory', 'riskTop',
        'riskDistribution', 'upcoming', 'inventory', 'costTrend', 'incidentRate',
        'riskAircraft', 'recentAlerts', 'openWorkOrders', 'latestReadings'
    );
}

function lookups(): array
{
    return [
        'models' => db_all('SELECT id, manufacturer, model_name, aircraft_category FROM aircraft_models ORDER BY model_name'),
        'component_types' => db_all(
            'SELECT id, type_name, category, service_limit_hours, service_limit_cycles, required_skill
               FROM component_types ORDER BY type_name'
        ),
        'aircraft' => db_all(
            'SELECT a.id, a.registration, a.model_id, a.status, a.flight_hours, a.flight_cycles,
                    m.model_name
               FROM aircraft a JOIN aircraft_models m ON m.id = a.model_id
              ORDER BY a.registration'
        ),
        'components' => db_all(
            'SELECT component_id AS id, serial_number, type_name, category, component_status,
                    aircraft_id, registration, mount_position, life_used_pct, life_state,
                    risk_score, risk_class, required_skill
               FROM v_component_risk ORDER BY serial_number'
        ),
        'technicians' => db_all(
            "SELECT t.id, t.full_name, t.employee_no, t.license_no, t.license_expiry,
                    t.is_inspector, t.is_active, t.hourly_rate,
                    CASE WHEN t.license_expiry < CURDATE() THEN 1 ELSE 0 END AS license_expired,
                    (SELECT GROUP_CONCAT(ts.skill_code ORDER BY ts.skill_code SEPARATOR ',')
                       FROM technician_skills ts WHERE ts.technician_id = t.id) AS skills
               FROM technicians t ORDER BY t.full_name"
        ),
        'parts' => db_all(
            'SELECT v.part_id AS id, v.part_number, v.part_name, v.component_type, p.component_type_id,
                    p.supplier_id, v.supplier_name, v.unit_price, v.stock_qty, v.min_stock, v.stock_state
               FROM v_inventory_status v
               JOIN parts p ON p.id = v.part_id
              ORDER BY v.part_number'
        ),
        'suppliers' => db_all('SELECT id, supplier_name FROM suppliers ORDER BY supplier_name'),
        'tasks' => db_all('SELECT id, task_code, task_name, component_type_id, aircraft_model_id, is_mandatory FROM maintenance_tasks ORDER BY task_code'),
        'directives' => db_all('SELECT id, directive_type, directive_number, title, aircraft_model_id, due_date FROM directives ORDER BY due_date'),
        'users' => db_all('SELECT id, username, full_name, role FROM users ORDER BY full_name'),
        'statuses' => [
            'aircraft' => ['In Service', 'Grounded', 'Maintenance', 'Retired'],
            'work_order' => ['Open', 'Assigned', 'In Progress', 'Inspected', 'Closed', 'Void'],
            'priority' => ['Low', 'Normal', 'High', 'Critical'],
            'severity' => ['Low', 'Medium', 'High', 'Critical'],
            'roles' => ['Admin', 'Engineer', 'Technician', 'Inspector', 'Store Manager'],
            'sensor_types' => ['vibration', 'temperature', 'oil_pressure', 'hydraulic_pressure'],
            'wo_types' => ['Scheduled', 'Unscheduled', 'Inspection', 'Directive', 'Repair'],
            'component_status' => ['In Stock', 'Installed', 'Removed', 'Scrapped', 'Expired'],
            'skills' => ['Engine', 'Landing Gear', 'Hydraulics', 'Avionics', 'APU', 'Brakes', 'Airframe'],
        ],
    ];
}

function report_catalog(): array
{
    return [
        ['key' => 'component-risk',    'title' => 'Component risk',        'description' => 'Explainable 60/20/20 risk score for every component.'],
        ['key' => 'aircraft-health',   'title' => 'Aircraft health',       'description' => 'Health score, alerts and airworthiness blockers.'],
        ['key' => 'sensor-trend',      'title' => 'Sensor trend',          'description' => 'Window functions: moving average, delta and deviation.'],
        ['key' => 'failure-statistics','title' => 'Failure statistics',    'description' => 'Failures per component type and mean time between failures.'],
        ['key' => 'supplier-quality',  'title' => 'Supplier quality',      'description' => 'Issued parts, linked failures and defect rate.'],
        ['key' => 'incident-rate',     'title' => 'Incident rate',         'description' => 'Incidents and failures per 1000 flight hours.'],
        ['key' => 'maintenance-cost',  'title' => 'Maintenance cost',      'description' => 'Monthly labor and parts cost with a running total.'],
        ['key' => 'inventory',         'title' => 'Inventory status',      'description' => 'Stock levels, minimums and reorder suggestions.'],
        ['key' => 'work-orders',       'title' => 'Work order register',   'description' => 'Full work order register with cost and sign-off.'],
        ['key' => 'technicians',       'title' => 'Technician roster',     'description' => 'Licenses, inspector status and skills.'],
    ];
}

function report_rows(string $name, array $query): array
{
    switch ($name) {
        case 'component-risk':
            return db_all('SELECT component_id, serial_number, type_name, registration, component_status,
                                  life_used_pct, remaining_days, failure_count, open_alert_count,
                                  risk_score, risk_class, risk_explanation
                             FROM v_component_risk
                            ORDER BY risk_score DESC LIMIT 200');

        case 'aircraft-health':
            return db_all('SELECT aircraft_id, registration, model_name, status, flight_hours,
                                  open_alerts, critical_alerts, high_alerts, open_work_orders,
                                  overdue_tasks, overdue_directives, expired_components,
                                  min_component_life, avg_component_risk, health_score,
                                  airworthy, blockers
                             FROM v_aircraft_health ORDER BY health_score ASC');

        case 'sensor-trend':
            $component = isset($query['component_id']) ? (int) $query['component_id'] : 0;
            if ($component > 0) {
                return db_all(
                    'SELECT reading_id, serial_number, type_name, registration, sensor_type, unit,
                            baseline_value, reading_value, deviation_from_baseline_pct,
                            reading_status, recorded_at, previous_value, delta, moving_avg_5, trend
                       FROM v_sensor_trend WHERE component_id = ?
                      ORDER BY recorded_at ASC LIMIT 500',
                    [$component]
                );
            }
            return db_all(
                'SELECT reading_id, serial_number, type_name, registration, sensor_type, unit,
                        baseline_value, reading_value, deviation_from_baseline_pct,
                        reading_status, recorded_at, previous_value, delta, moving_avg_5, trend
                   FROM v_sensor_trend ORDER BY recorded_at DESC LIMIT 200'
            );

        case 'failure-statistics':
            return db_all('SELECT * FROM v_failure_statistics ORDER BY failure_count DESC');

        case 'supplier-quality':
            return db_all('SELECT * FROM v_supplier_quality ORDER BY defect_rate_pct DESC');

        case 'incident-rate':
            return db_all('SELECT * FROM v_incident_rate ORDER BY incidents_per_1000_fh DESC');

        case 'maintenance-cost':
            return db_all('SELECT * FROM v_maintenance_cost ORDER BY period DESC, registration');

        case 'inventory':
            return db_all('SELECT * FROM v_inventory_status
                            ORDER BY FIELD(stock_state, \'Out of Stock\', \'Below Minimum\', \'Near Minimum\', \'Healthy\'),
                                     part_number');

        case 'work-orders':
            return db_all('SELECT * FROM v_work_order_summary ORDER BY opened_at DESC LIMIT 300');

        case 'technicians':
            return db_all(
                "SELECT t.id, t.employee_no, t.full_name, t.license_no, t.license_expiry,
                        t.is_inspector, t.is_active, t.hourly_rate,
                        CASE WHEN t.license_expiry < CURDATE() THEN 'Expired' ELSE 'Valid' END AS license_state,
                        (SELECT GROUP_CONCAT(ts.skill_code ORDER BY ts.skill_code SEPARATOR ', ')
                           FROM technician_skills ts WHERE ts.technician_id = t.id) AS skills
                   FROM technicians t ORDER BY t.full_name"
            );

        default:
            throw new ApiException('Unknown report: ' . $name, 404);
    }
}
