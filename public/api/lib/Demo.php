<?php
declare(strict_types=1);

/**
 * The scripted demonstration of chapter 7.
 *
 * Everything here goes through the real triggers and stored procedures, so the
 * steps returned to the UI are the actual database behaviour, not a mock-up.
 */
function demo_config(): array
{
    global $CONFIG;
    return $CONFIG['demo'];
}

function demo_step(array &$steps, string $key, string $title, string $detail, $data = null, bool $success = true, bool $expected = false): void
{
    $steps[] = [
        'key'      => $key,
        'title'    => $title,
        'detail'   => $detail,
        'data'     => $data,
        'success'  => $success,
        'expected' => $expected,
        'at'       => date('Y-m-d H:i:s'),
    ];
}

function demo_state(): array
{
    global $CONFIG;
    $demo = demo_config();
    $aircraftId = (int) $demo['aircraft_id'];

    $health = db_one('SELECT * FROM v_aircraft_health WHERE aircraft_id = ?', [$aircraftId]);
    $alerts = db_all(
        "SELECT id, severity, category, message, status, created_at
           FROM alerts WHERE aircraft_id = ? ORDER BY id DESC LIMIT 8",
        [$aircraftId]
    );
    $readings = db_all(
        'SELECT reading_id, sensor_type, unit, reading_value, reading_status, recorded_at,
                deviation_from_baseline_pct, trend, moving_avg_5
           FROM v_sensor_trend
          WHERE component_id = ?
          ORDER BY recorded_at DESC LIMIT 12',
        [(int) $demo['component_id']]
    );
    $workOrders = db_all(
        'SELECT id, wo_number, title, status, priority, technician_name, opened_at, closed_at, total_cost
           FROM v_work_order_summary
          WHERE aircraft_id = ? ORDER BY id DESC LIMIT 8',
        [$aircraftId]
    );
    $audit = db_all(
        "SELECT al.id, al.table_name, al.record_id, al.action, al.field_name,
                al.old_value, al.new_value, al.changed_at, al.reason, u.username
           FROM audit_log al LEFT JOIN users u ON u.id = al.changed_by
          WHERE (al.table_name = 'aircraft' AND al.record_id = ?)
             OR (al.table_name = 'work_orders' AND al.record_id IN (
                   SELECT id FROM work_orders WHERE aircraft_id = ?))
          ORDER BY al.id DESC LIMIT 25",
        [$aircraftId, $aircraftId]
    );

    return compact('health', 'alerts', 'readings', 'workOrders', 'audit') + [
        'allow_demo_reset' => $CONFIG['allow_demo_reset'] ?? true,
    ];
}

function demo_run(array $user): array
{
    require_role(['Admin', 'Engineer']);
    $demo = demo_config();
    $aircraftId  = (int) $demo['aircraft_id'];
    $componentId = (int) $demo['component_id'];
    $techId      = (int) $demo['technician_id'];
    $inspectorId = (int) $demo['inspector_id'];
    $partId      = (int) $demo['part_id'];
    $value       = (float) $demo['reading_value'];
    $steps = [];

    // ---------------------------------------------------------------
    // 1. Abnormal sensor reading. The BEFORE trigger classifies it and
    //    the AFTER trigger creates the alert (and grounds the aircraft).
    // ---------------------------------------------------------------
    $stmt = db()->prepare(
        'INSERT INTO sensor_readings (component_id, aircraft_id, sensor_type, reading_value, recorded_at)
         VALUES (?, ?, ?, ?, NOW())'
    );
    $stmt->execute([$componentId, $aircraftId, 'vibration', $value]);
    $readingId = (int) db()->lastInsertId();

    $reading = db_one('SELECT * FROM sensor_readings WHERE id = ?', [$readingId]);
    $alert = db_one(
        'SELECT * FROM alerts WHERE reading_id = ? ORDER BY id DESC LIMIT 1',
        [$readingId]
    );
    $aircraftAfterReading = db_one('SELECT id, registration, status FROM aircraft WHERE id = ?', [$aircraftId]);

    demo_step(
        $steps,
        'sensor',
        'Abnormal vibration recorded',
        'INSERT sensor_readings: ' . $value . ' mm/s. The classification trigger marked it '
            . $reading['reading_status'] . ' and the alert trigger created a '
            . ($alert['severity'] ?? 'new') . ' alert.',
        ['reading' => $reading, 'alert' => $alert],
        $reading['reading_status'] === 'Critical'
    );

    demo_step(
        $steps,
        'ground',
        'Aircraft automatically grounded',
        'The alert trigger changed ' . $aircraftAfterReading['registration']
            . ' from In Service to ' . $aircraftAfterReading['status'] . '.',
        $aircraftAfterReading,
        $aircraftAfterReading['status'] === 'Grounded',
        true
    );

    // ---------------------------------------------------------------
    // 2. A release attempt must fail while the critical alert is open.
    // ---------------------------------------------------------------
    $failedReason = null;
    try {
        db_call('sp_release_aircraft', [$aircraftId, (int) $user['id']]);
    } catch (PDOException $e) {
        $failedReason = Http::dbMessage($e);
    }

    demo_step(
        $steps,
        'release-blocked',
        'Release blocked by the airworthiness rule',
        $failedReason !== null
            ? 'sp_release_aircraft raised: ' . $failedReason
            : 'Unexpectedly released (the aircraft had no blocking condition).',
        ['reason' => $failedReason],
        $failedReason !== null,
        true
    );

    // ---------------------------------------------------------------
    // 3. Create, assign, start, inspect and close a work order.
    // ---------------------------------------------------------------
    $wo = db_call('sp_create_work_order', [
        $aircraftId,
        $componentId,
        null,
        null,
        'Unscheduled',
        'Demo: engine vibration rectification',
        'Scripted demonstration: inspect engine, replace oil filter and return aircraft to service.',
        'Critical',
    ], ['wo_id']);
    $workOrderId = (int) $wo['wo_id'];
    $woRow = db_one('SELECT * FROM v_work_order_summary WHERE id = ?', [$workOrderId]);
    demo_step(
        $steps,
        'work-order',
        'Work order created',
        'sp_create_work_order inserted ' . $woRow['wo_number'] . ' in Open status as one transaction.',
        $woRow
    );

    db_call('sp_add_work_order_part', [$workOrderId, $partId, 1]);
    $part = db_one(
        'SELECT wop.part_id, wop.quantity, wop.unit_price, p.part_number, p.part_name
           FROM work_order_parts wop JOIN parts p ON p.id = wop.part_id
          WHERE wop.work_order_id = ?',
        [$workOrderId]
    );
    demo_step(
        $steps,
        'part',
        'Compatible part allocated',
        'The compatibility trigger accepted ' . $part['part_number'] . ' for the engine component type.',
        $part
    );

    db_call('sp_assign_work_order', [$workOrderId, $techId, (int) $user['id']]);
    $assigned = db_one('SELECT status, technician_name FROM v_work_order_summary WHERE id = ?', [$workOrderId]);
    demo_step(
        $steps,
        'assign',
        'Technician assigned',
        'License and skill checks passed. Work order is now ' . $assigned['status']
            . ' for ' . $assigned['technician_name'] . '.',
        $assigned
    );

    db_call('sp_start_work_order', [$workOrderId]);
    db()->prepare('UPDATE work_orders SET labor_hours = 4.00 WHERE id = ?')->execute([$workOrderId]);
    $started = db_one('SELECT status, labor_hours FROM work_orders WHERE id = ?', [$workOrderId]);
    demo_step(
        $steps,
        'start',
        'Work started',
        'The work order advanced to ' . $started['status'] . ' and 4.00 labour hours were entered.',
        $started
    );

    $inspection = db_call('sp_inspect_work_order', [
        $workOrderId,
        $inspectorId,
        'Pass',
        'Demo inspection: fan blades within limits, oil filter replaced, vibration sensor checked.',
    ], ['inspection_id']);
    $inspected = db_one(
        'SELECT status, inspector_name, inspected_at FROM v_work_order_summary WHERE id = ?',
        [$workOrderId]
    );
    demo_step(
        $steps,
        'inspect',
        'Independent inspection passed',
        'Dual sign-off enforced: inspector ' . $inspected['inspector_name']
            . ' is not the performing technician. Signature hash stored.',
        ['inspection_id' => (int) $inspection['inspection_id']] + $inspected
    );

    $closed = db_call('sp_close_work_order', [$workOrderId, (int) $user['id']], ['total_cost']);
    $closedRow = db_one('SELECT * FROM v_work_order_summary WHERE id = ?', [$workOrderId]);
    $movement = db_one(
        'SELECT part_id, movement_type, quantity, unit_price, reference_note
           FROM stock_movements WHERE work_order_id = ? ORDER BY id DESC LIMIT 1',
        [$workOrderId]
    );
    $stock = db_one('SELECT stock_qty FROM parts WHERE id = ?', [$partId]);
    demo_step(
        $steps,
        'close',
        'Work order closed in one transaction',
        'Stock deducted, stock movement written, labour + parts cost calculated, related alerts resolved.',
        [
            'work_order' => $closedRow,
            'total_cost' => (float) $closed['total_cost'],
            'stock_movement' => $movement,
            'remaining_stock' => (int) $stock['stock_qty'],
        ]
    );

    // ---------------------------------------------------------------
    // 4. Now the same release call succeeds.
    // ---------------------------------------------------------------
    db_call('sp_release_aircraft', [$aircraftId, (int) $user['id']]);
    $released = db_one('SELECT id, registration, status FROM aircraft WHERE id = ?', [$aircraftId]);
    demo_step(
        $steps,
        'release',
        'Aircraft released',
        'All blockers were cleared, so sp_release_aircraft moved ' . $released['registration']
            . ' back to ' . $released['status'] . '.',
        $released,
        $released['status'] === 'In Service'
    );

    // ---------------------------------------------------------------
    // 5. Show the audit trail created along the way.
    // ---------------------------------------------------------------
    $audit = db_all(
        "SELECT al.id, al.table_name, al.record_id, al.action, al.field_name,
                al.old_value, al.new_value, al.changed_at, al.reason, u.username
           FROM audit_log al LEFT JOIN users u ON u.id = al.changed_by
          WHERE (al.table_name = 'work_orders' AND al.record_id = ?)
             OR (al.table_name = 'aircraft' AND al.record_id = ?)
             OR (al.table_name = 'alerts' AND al.record_id = ?)
          ORDER BY al.id DESC LIMIT 30",
        [$workOrderId, $aircraftId, (int) ($alert['id'] ?? 0)]
    );
    demo_step(
        $steps,
        'audit',
        'Audit trail',
        count($audit) . ' audit entries recorded the automatic and manual changes, including the acting user.',
        $audit
    );

    return [
        'steps' => $steps,
        'work_order_id' => $workOrderId,
        'aircraft' => $released,
        'state' => demo_state(),
    ];
}

function demo_reset(array $user): array
{
    require_role(['Admin']);
    global $CONFIG;
    if (!($CONFIG['allow_demo_reset'] ?? true)) {
        throw new ApiException('Database reset is disabled for this deployment', 403);
    }
    $installer = dirname(__DIR__, 3) . '/database/install.php';
    if (!is_file($installer)) {
        throw new ApiException('Installer not found', 500);
    }

    $command = escapeshellarg(PHP_BINARY) . ' ' . escapeshellarg($installer) . ' --fresh 2>&1';
    $output = [];
    $code = 0;
    exec($command, $output, $code);
    if ($code !== 0) {
        throw new ApiException('Database reset failed: ' . implode(' | ', array_slice($output, -4)), 500);
    }

    return [
        'message' => 'Database rebuilt from the seed script.',
        'output'  => $output,
    ];
}
