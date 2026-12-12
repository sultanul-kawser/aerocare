<?php
declare(strict_types=1);

/**
 * AeroCare REST API front controller.
 *
 * Routes
 *   POST   /api/login | /api/logout
 *   GET    /api/me | /api/health
 *   GET    /api/dashboard | /api/lookups
 *   GET    /api/reports | /api/reports/{key}
 *   GET    /api/resources/{resource}[/{id}]
 *   POST   /api/resources/{resource}
 *   PUT    /api/resources/{resource}/{id}
 *   DELETE /api/resources/{resource}/{id}
 *   POST   /api/work-orders
 *   GET    /api/work-orders/{id}
 *   POST   /api/work-orders/{id}/{assign|start|inspect|close|void|parts}
 *   POST   /api/aircraft/{id}/{release|ground}
 *   GET    /api/aircraft/{id}/airworthiness
 *   GET    /api/aircraft/{id}/history
 *   POST   /api/alerts/{id}/resolve
 *   POST   /api/parts/{id}/receive
 *   POST   /api/flights
 *   GET    /api/readings | POST /api/readings
 *   POST   /api/components/{id}/{install|remove}
 *   GET    /api/demo/state | POST /api/demo/run | POST /api/demo/reset
 */

require __DIR__ . '/bootstrap.php';
require_once __DIR__ . '/resources.php';
require_once __DIR__ . '/lib/Crud.php';
require_once __DIR__ . '/lib/Actions.php';
require_once __DIR__ . '/lib/Analytics.php';
require_once __DIR__ . '/lib/Demo.php';

$method = Http::method();
$path = parse_url($_SERVER['REQUEST_URI'] ?? '/', PHP_URL_PATH) ?: '/';
$path = preg_replace('#^/api#', '', $path);
$path = trim((string) $path, '/');
$segments = $path === '' ? [] : explode('/', $path);

try {
    // ---------------------------------------------------------------
    // Session endpoints
    // ---------------------------------------------------------------
    if ($segments === ['health']) {
        Http::ok([
            'status' => 'ok',
            'database' => db_scalar('SELECT DATABASE()'),
            'time' => date('c'),
        ]);
    }

    if ($segments === ['login'] && $method === 'POST') {
        $body = Http::body();
        $username = trim((string) ($body['username'] ?? ''));
        $password = (string) ($body['password'] ?? '');
        if ($username === '' || $password === '') {
            throw new ApiException('Username and password are required', 422);
        }
        if (strlen($username) > 40 || strlen($password) > 200) {
            throw new ApiException('Invalid credentials', 401);
        }
        $user = do_login($username, $password);
        Http::ok(['user' => $user, 'permissions' => permissions_for($user['role'])]);
    }

    if ($segments === ['logout'] && $method === 'POST') {
        do_logout();
        Http::ok(['logged_out' => true]);
    }

    $user = current_user();
    if ($user !== null) {
        db_actor((int) $user['id']);
    }

    if ($segments === ['me']) {
        $user = require_login();
        Http::ok(['user' => $user, 'permissions' => permissions_for($user['role'])]);
    }

    if ($segments === ['dashboard'] && $method === 'GET') {
        require_login();
        Http::ok(dashboard_data());
    }

    if ($segments === ['lookups'] && $method === 'GET') {
        require_login();
        Http::ok(lookups());
    }

    if ($segments === ['reports'] && $method === 'GET') {
        require_login();
        Http::ok(report_catalog());
    }

    if (($segments[0] ?? '') === 'reports' && isset($segments[1]) && $method === 'GET') {
        require_login();
        Http::ok(report_rows($segments[1], $_GET));
    }

    // ---------------------------------------------------------------
    // Generic CRUD resources
    // ---------------------------------------------------------------
    if (($segments[0] ?? '') === 'resources' && isset($segments[1])) {
        require_login();
        $resource = $segments[1];
        $config = resource_config($resource);

        // Read restrictions for sensitive registers.
        if ($resource === 'users' && $user['role'] !== 'Admin') {
            throw new ApiException('Only administrators can read user accounts', 403);
        }
        if ($resource === 'audit_log' && !in_array($user['role'], ['Admin', 'Engineer', 'Inspector'], true)) {
            throw new ApiException('Your role cannot read the audit trail', 403);
        }

        $id = $segments[2] ?? null;
        if ($method === 'GET' && $id === null) {
            Http::ok(resource_list($resource, $config));
        }
        if ($method === 'GET' && $id !== null) {
            Http::ok(resource_get($resource, $config, $id));
        }
        if ($method === 'POST' && $id === null) {
            Http::ok(resource_create($resource, $config, Http::body(), $user), 201);
        }
        if ($method === 'PUT' && $id !== null) {
            Http::ok(resource_update($resource, $config, $id, Http::body(), $user));
        }
        if ($method === 'DELETE' && $id !== null) {
            resource_delete($resource, $config, $id, $user);
            Http::ok(['deleted' => true]);
        }
        throw new ApiException('Method not allowed for this resource', 405);
    }

    // ---------------------------------------------------------------
    // Work orders
    // ---------------------------------------------------------------
    if ($segments[0] === 'work-orders') {
        require_login();
        if ($method === 'POST' && !isset($segments[1])) {
            Http::ok(create_work_order(Http::body(), $user), 201);
        }
        if (isset($segments[1]) && ctype_digit($segments[1])) {
            $id = (int) $segments[1];
            if ($method === 'GET' && !isset($segments[2])) {
                Http::ok(work_order_detail($id));
            }
            $action = $segments[2] ?? null;
            if ($method === 'POST' && $action !== null) {
                $body = Http::body();
                $result = match ($action) {
                    'assign'  => assign_work_order($id, $body, $user),
                    'start'   => start_work_order($id, $body, $user),
                    'inspect' => inspect_work_order($id, $body, $user),
                    'close'   => close_work_order($id, $body, $user),
                    'void'    => void_work_order($id, $body, $user),
                    'parts'   => add_work_order_part($id, $body, $user),
                    default   => throw new ApiException('Unknown work order action', 404),
                };
                Http::ok($result);
            }
        }
        throw new ApiException('Work order endpoint not found', 404);
    }

    // ---------------------------------------------------------------
    // Aircraft actions
    // ---------------------------------------------------------------
    if ($segments[0] === 'aircraft' && isset($segments[1]) && ctype_digit($segments[1])) {
        require_login();
        $id = (int) $segments[1];
        $action = $segments[2] ?? null;

        if ($method === 'GET' && $action === 'airworthiness') {
            Http::ok(airworthiness($id));
        }
        if ($method === 'GET' && $action === 'history') {
            Http::ok([
                'health' => db_one('SELECT * FROM v_aircraft_health WHERE aircraft_id = ?', [$id]),
                'work_orders' => db_all(
                    'SELECT * FROM v_work_order_summary WHERE aircraft_id = ? ORDER BY opened_at DESC',
                    [$id]
                ),
                'alerts' => db_all('SELECT * FROM alerts WHERE aircraft_id = ? ORDER BY id DESC LIMIT 30', [$id]),
                'components' => db_all('SELECT * FROM v_component_life WHERE aircraft_id = ?', [$id]),
                'flights' => db_all(
                    'SELECT * FROM flights WHERE aircraft_id = ? ORDER BY flight_date DESC LIMIT 20',
                    [$id]
                ),
                'audit' => db_all(
                    "SELECT al.*, u.username FROM audit_log al LEFT JOIN users u ON u.id = al.changed_by
                      WHERE al.table_name = 'aircraft' AND al.record_id = ?
                      ORDER BY al.id DESC LIMIT 30",
                    [$id]
                ),
            ]);
        }
        if ($method === 'POST' && $action === 'release') {
            Http::ok(release_aircraft($id, $user));
        }
        if ($method === 'POST' && $action === 'ground') {
            Http::ok(ground_aircraft($id, Http::body(), $user));
        }
        throw new ApiException('Aircraft endpoint not found', 404);
    }

    // ---------------------------------------------------------------
    // Alerts, parts, flights, readings, components
    // ---------------------------------------------------------------
    if ($segments[0] === 'alerts' && isset($segments[1]) && ctype_digit($segments[1])
        && ($segments[2] ?? '') === 'resolve' && $method === 'POST') {
        require_login();
        Http::ok(resolve_alert((int) $segments[1], Http::body(), $user));
    }

    if ($segments[0] === 'parts' && isset($segments[1]) && ctype_digit($segments[1])
        && ($segments[2] ?? '') === 'receive' && $method === 'POST') {
        require_login();
        Http::ok(receive_stock((int) $segments[1], Http::body(), $user));
    }

    if ($segments === ['flights'] && $method === 'POST') {
        require_login();
        Http::ok(log_flight(Http::body(), $user), 201);
    }

    if ($segments === ['readings'] && $method === 'POST') {
        require_login();
        Http::ok(add_reading(Http::body(), $user), 201);
    }

    if ($segments === ['readings'] && $method === 'GET') {
        require_login();
        $component = (int) Http::query('component_id', 0);
        $sql = 'SELECT * FROM v_sensor_trend WHERE 1 = 1';
        $params = [];
        if ($component > 0) {
            $sql .= ' AND component_id = ?';
            $params[] = $component;
        }
        $sql .= ' ORDER BY recorded_at DESC LIMIT 300';
        Http::ok(db_all($sql, $params));
    }

    if ($segments[0] === 'components' && isset($segments[1]) && ctype_digit($segments[1])
        && $method === 'POST' && isset($segments[2])) {
        require_login();
        $componentId = (int) $segments[1];
        if ($segments[2] === 'install') {
            Http::ok(install_component($componentId, Http::body(), $user));
        }
        if ($segments[2] === 'remove') {
            Http::ok(remove_component($componentId, Http::body(), $user));
        }
        throw new ApiException('Unknown component action', 404);
    }

    // ---------------------------------------------------------------
    // Demonstration
    // ---------------------------------------------------------------
    if ($segments === ['demo', 'state'] && $method === 'GET') {
        require_login();
        Http::ok(demo_state());
    }
    if ($segments === ['demo', 'run'] && $method === 'POST') {
        require_login();
        Http::ok(demo_run($user));
    }
    if ($segments === ['demo', 'reset'] && $method === 'POST') {
        require_login();
        Http::ok(demo_reset($user));
    }

    throw new ApiException('API endpoint not found: /' . implode('/', $segments), 404);
} catch (ApiException $e) {
    Http::error($e->getMessage(), $e->status);
} catch (PDOException $e) {
    Http::error(Http::dbMessage($e), 422);
} catch (Throwable $e) {
    Http::error('Server error: ' . $e->getMessage(), 500);
}
