<?php
declare(strict_types=1);

/** Read a required field from a request body. */
function req_field(array $data, string $key)
{
    if (!array_key_exists($key, $data) || $data[$key] === '' || $data[$key] === null) {
        throw new ApiException('Field is required: ' . $key, 422);
    }
    return $data[$key];
}

function wo_row(int $id): array
{
    $row = db_one('SELECT * FROM v_work_order_summary WHERE id = ?', [$id]);
    if ($row === null) {
        throw new ApiException('Work order not found', 404);
    }
    return $row;
}

function work_order_detail(int $id): array
{
    $row = wo_row($id);
    $row['parts'] = db_all(
        "SELECT wop.id, wop.part_id, wop.quantity, wop.unit_price, wop.added_at,
                p.part_number, p.part_name, p.stock_qty, p.unit_price AS current_price,
                ct.type_name AS component_type
           FROM work_order_parts wop
           JOIN parts p ON p.id = wop.part_id
           JOIN component_types ct ON ct.id = p.component_type_id
          WHERE wop.work_order_id = ?",
        [$id]
    );
    $row['inspections'] = db_all(
        "SELECT i.*, t.full_name AS inspector_name
           FROM inspections i JOIN technicians t ON t.id = i.inspector_id
          WHERE i.work_order_id = ? ORDER BY i.id DESC",
        [$id]
    );
    $row['history'] = db_all(
        "SELECT al.id, al.action, al.field_name, al.old_value, al.new_value,
                al.changed_at, al.reason, u.username
           FROM audit_log al LEFT JOIN users u ON u.id = al.changed_by
          WHERE al.table_name = 'work_orders' AND al.record_id = ?
          ORDER BY al.id DESC LIMIT 40",
        [$id]
    );
    $row['aircraft_health'] = db_one(
        'SELECT aircraft_id, registration, status, health_score, airworthy, blockers
           FROM v_aircraft_health WHERE aircraft_id = ?',
        [$row['aircraft_id']]
    );
    return $row;
}

function create_work_order(array $data, array $user): array
{
    require_role(['Admin', 'Engineer']);
    $aircraftId = (int) req_field($data, 'aircraft_id');
    $title = trim((string) req_field($data, 'title'));

    $out = db_call('sp_create_work_order', [
        $aircraftId,
        isset($data['component_id']) && $data['component_id'] !== '' ? (int) $data['component_id'] : null,
        isset($data['task_id']) && $data['task_id'] !== '' ? (int) $data['task_id'] : null,
        isset($data['directive_id']) && $data['directive_id'] !== '' ? (int) $data['directive_id'] : null,
        $data['wo_type'] ?? 'Unscheduled',
        mb_substr($title, 0, 160),
        isset($data['description']) ? mb_substr((string) $data['description'], 0, 500) : null,
        $data['priority'] ?? 'Normal',
    ], ['wo_id']);

    return work_order_detail((int) $out['wo_id']);
}

function assign_work_order(int $id, array $data, array $user): array
{
    require_role(['Admin', 'Engineer']);
    $techId = (int) req_field($data, 'technician_id');
    wo_row($id);
    db_call('sp_assign_work_order', [$id, $techId, (int) $user['id']]);
    return work_order_detail($id);
}

function start_work_order(int $id, array $data, array $user): array
{
    $wo = wo_row($id);
    if ($user['role'] === 'Technician') {
        if ((int) ($wo['assigned_technician_id'] ?? 0) !== (int) ($user['technician_id'] ?? -1)) {
            throw new ApiException('Technicians can only start work orders assigned to them', 403);
        }
    } elseif (!in_array($user['role'], ['Admin', 'Engineer'], true)) {
        throw new ApiException('Your role cannot start work orders', 403);
    }
    db_call('sp_start_work_order', [$id]);
    return work_order_detail($id);
}

function inspect_work_order(int $id, array $data, array $user): array
{
    require_role(['Admin', 'Engineer', 'Inspector']);
    $inspectorId = (int) req_field($data, 'inspector_id');
    $result = (string) req_field($data, 'result');
    if (!in_array($result, ['Pass', 'Fail'], true)) {
        throw new ApiException('result must be Pass or Fail');
    }
    if ($user['role'] === 'Inspector' && (int) ($user['technician_id'] ?? 0) !== $inspectorId) {
        throw new ApiException('Inspectors can only sign inspections as themselves', 403);
    }
    wo_row($id);

    if (isset($data['labor_hours']) && $data['labor_hours'] !== '') {
        $hours = (float) $data['labor_hours'];
        if ($hours < 0 || $hours > 500) throw new ApiException('Invalid labor hours');
        db()->prepare('UPDATE work_orders SET labor_hours = ? WHERE id = ?')->execute([$hours, $id]);
    }

    $out = db_call('sp_inspect_work_order', [
        $id, $inspectorId, $result,
        isset($data['remarks']) ? mb_substr((string) $data['remarks'], 0, 500) : null,
    ], ['inspection_id']);

    $detail = work_order_detail($id);
    $detail['inspection_id'] = (int) $out['inspection_id'];
    return $detail;
}

function close_work_order(int $id, array $data, array $user): array
{
    require_role(['Admin', 'Engineer']);
    wo_row($id);

    if (isset($data['labor_hours']) && $data['labor_hours'] !== '') {
        $hours = (float) $data['labor_hours'];
        if ($hours < 0 || $hours > 500) throw new ApiException('Invalid labor hours');
        db()->prepare('UPDATE work_orders SET labor_hours = ? WHERE id = ?')->execute([$hours, $id]);
    }

    $out = db_call('sp_close_work_order', [$id, (int) $user['id']], ['total_cost']);
    $detail = work_order_detail($id);
    $detail['total_cost'] = (float) $out['total_cost'];
    return $detail;
}

function void_work_order(int $id, array $data, array $user): array
{
    require_role(['Admin', 'Engineer']);
    $reason = trim((string) req_field($data, 'reason'));
    $wo = wo_row($id);
    if (in_array($wo['status'], ['Closed', 'Void'], true)) {
        throw new ApiException('This work order can no longer be voided');
    }
    db()->prepare("UPDATE work_orders SET status = 'Void', void_reason = ? WHERE id = ?")
        ->execute([mb_substr($reason, 0, 255), $id]);
    return work_order_detail($id);
}

function add_work_order_part(int $id, array $data, array $user): array
{
    require_role(['Admin', 'Engineer', 'Technician', 'Store Manager']);
    $partId = (int) req_field($data, 'part_id');
    $qty = (int) req_field($data, 'quantity');
    wo_row($id);
    db_call('sp_add_work_order_part', [$id, $partId, $qty]);
    return work_order_detail($id);
}

function resolve_alert(int $id, array $data, array $user): array
{
    require_role(['Admin', 'Engineer', 'Inspector', 'Store Manager']);
    $note = isset($data['note']) ? mb_substr((string) $data['note'], 0, 200) : 'resolved from dashboard';
    db_call('sp_resolve_alert', [$id, (int) $user['id'], $note]);
    $row = db_one('SELECT * FROM alerts WHERE id = ?', [$id]);
    if ($row === null) throw new ApiException('Alert not found', 404);
    return $row;
}

function release_aircraft(int $id, array $user): array
{
    require_role(['Admin', 'Engineer']);
    db_call('sp_release_aircraft', [$id, (int) $user['id']]);
    return db_one('SELECT * FROM v_aircraft_health WHERE aircraft_id = ?', [$id]);
}

function ground_aircraft(int $id, array $data, array $user): array
{
    require_role(['Admin', 'Engineer']);
    $reason = isset($data['reason']) ? (string) $data['reason'] : 'manual grounding';
    db_call('sp_ground_aircraft', [$id, mb_substr($reason, 0, 200), (int) $user['id']]);
    return db_one('SELECT * FROM v_aircraft_health WHERE aircraft_id = ?', [$id]);
}

function airworthiness(int $id): array
{
    $ac = db_one('SELECT id, registration, status FROM aircraft WHERE id = ?', [$id]);
    if ($ac === null) throw new ApiException('Aircraft not found', 404);
    $reason = db_scalar('SELECT fn_airworthiness_reason(?)', [$id]);
    return [
        'aircraft_id' => (int) $ac['id'],
        'registration' => $ac['registration'],
        'status' => $ac['status'],
        'airworthy' => $reason === null || $reason === '',
        'reason' => $reason,
        'health' => db_one('SELECT * FROM v_aircraft_health WHERE aircraft_id = ?', [$id]),
    ];
}

function receive_stock(int $partId, array $data, array $user): array
{
    require_role(['Admin', 'Store Manager']);
    $qty = (int) req_field($data, 'quantity');
    $note = isset($data['note']) ? mb_substr((string) $data['note'], 0, 200) : 'manual receipt';
    db_call('sp_receive_stock', [$partId, $qty, (int) $user['id'], $note]);
    $row = db_one('SELECT * FROM v_inventory_status WHERE part_id = ?', [$partId]);
    if ($row === null) throw new ApiException('Part not found', 404);
    return $row;
}

function log_flight(array $data, array $user): array
{
    require_role(['Admin', 'Engineer']);
    $aircraftId = (int) req_field($data, 'aircraft_id');
    $hours = (float) req_field($data, 'flight_hours');
    if ($hours <= 0 || $hours > 20) {
        throw new ApiException('flight_hours must be between 0 and 20');
    }
    $cycles = isset($data['flight_cycles']) ? (int) $data['flight_cycles'] : 1;

    $out = db_call('sp_log_flight', [
        $aircraftId,
        mb_substr((string) req_field($data, 'flight_number'), 0, 12),
        $data['flight_date'] ?? date('Y-m-d'),
        strtoupper(substr((string) req_field($data, 'departure_airport'), 0, 4)),
        strtoupper(substr((string) req_field($data, 'arrival_airport'), 0, 4)),
        $hours,
        max(1, $cycles),
        (int) $user['id'],
    ], ['flight_id']);

    $row = db_one(
        'SELECT f.*, a.registration FROM flights f JOIN aircraft a ON a.id = f.aircraft_id WHERE f.id = ?',
        [(int) $out['flight_id']]
    );
    $row['aircraft'] = db_one('SELECT flight_hours, flight_cycles FROM aircraft WHERE id = ?', [$aircraftId]);
    return $row;
}

function add_reading(array $data, array $user): array
{
    require_role(['Admin', 'Engineer', 'Technician']);
    $componentId = (int) req_field($data, 'component_id');
    $aircraftId  = (int) req_field($data, 'aircraft_id');
    $sensorType  = (string) req_field($data, 'sensor_type');
    $value       = (float) req_field($data, 'reading_value');

    $allowed = ['vibration', 'temperature', 'oil_pressure', 'hydraulic_pressure'];
    if (!in_array($sensorType, $allowed, true)) {
        throw new ApiException('Unknown sensor type');
    }

    $stmt = db()->prepare(
        'INSERT INTO sensor_readings (component_id, aircraft_id, sensor_type, reading_value, recorded_at)
         VALUES (?, ?, ?, ?, ?)'
    );
    $stmt->execute([
        $componentId, $aircraftId, $sensorType, $value,
        !empty($data['recorded_at']) ? str_replace('T', ' ', (string) $data['recorded_at']) : date('Y-m-d H:i:s'),
    ]);

    $reading = db_one('SELECT * FROM sensor_readings WHERE id = ?', [(int) db()->lastInsertId()]);
    $alert = db_one(
        'SELECT * FROM alerts WHERE reading_id = ? ORDER BY id DESC LIMIT 1',
        [(int) $reading['id']]
    );
    $aircraft = db_one('SELECT id, registration, status FROM aircraft WHERE id = ?', [$aircraftId]);

    return ['reading' => $reading, 'alert' => $alert, 'aircraft' => $aircraft];
}

function install_component(int $componentId, array $data, array $user): array
{
    require_role(['Admin', 'Engineer']);
    $aircraftId = (int) req_field($data, 'aircraft_id');
    $position = mb_substr((string) req_field($data, 'position'), 0, 40);
    $out = db_call('sp_install_component', [
        $componentId, $aircraftId, $position,
        $data['installed_at'] ?? date('Y-m-d'),
        (int) $user['id'],
    ], ['install_id']);
    return db_one(
        'SELECT cl.* FROM v_component_life cl WHERE cl.component_id = ? LIMIT 1',
        [$componentId]
    );
}

function remove_component(int $componentId, array $data, array $user): array
{
    require_role(['Admin', 'Engineer']);
    $install = db_one(
        'SELECT id, aircraft_id FROM component_installations
          WHERE component_id = ? AND removed_at IS NULL LIMIT 1',
        [$componentId]
    );
    if ($install === null) {
        throw new ApiException('Component has no open installation');
    }
    db_call('sp_remove_component', [
        (int) $install['id'], (int) $install['aircraft_id'], (int) $user['id'],
    ]);
    return db_one('SELECT cl.* FROM v_component_life cl WHERE cl.component_id = ? LIMIT 1', [$componentId]);
}
