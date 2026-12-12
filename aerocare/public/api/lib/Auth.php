<?php
declare(strict_types=1);

function current_user(): ?array
{
    return $_SESSION['user'] ?? null;
}

function require_login(): array
{
    $user = current_user();
    if ($user === null) {
        Http::error('Authentication required', 401);
    }
    return $user;
}

function require_role(array $roles): array
{
    $user = require_login();
    if (!in_array($user['role'], $roles, true)) {
        Http::error('Your role (' . $user['role'] . ') is not allowed to perform this action', 403);
    }
    return $user;
}

function public_user(array $row): array
{
    return [
        'id'            => (int) $row['id'],
        'username'      => $row['username'],
        'full_name'     => $row['full_name'],
        'role'          => $row['role'],
        'technician_id' => $row['technician_id'] !== null ? (int) $row['technician_id'] : null,
    ];
}

function do_login(string $username, string $password): array
{
    $row = db_one(
        'SELECT id, username, password_hash, full_name, role, technician_id
           FROM users WHERE username = ? AND is_active = 1',
        [$username]
    );

    if ($row === null || !password_verify($password, $row['password_hash'])) {
        throw new ApiException('Invalid username or password', 401);
    }

    $user = public_user($row);
    $_SESSION['user'] = $user;
    db_actor($user['id']);

    db()->prepare(
        "INSERT INTO audit_log (table_name, record_id, action, changed_by, reason)
         VALUES ('users', ?, 'LOGIN', ?, 'session login')"
    )->execute([$user['id'], $user['id']]);

    return $user;
}

function do_logout(): void
{
    $user = current_user();
    if ($user !== null) {
        db_actor($user['id']);
        db()->prepare(
            "INSERT INTO audit_log (table_name, record_id, action, changed_by, reason)
             VALUES ('users', ?, 'LOGIN', ?, 'session logout')"
        )->execute([$user['id'], $user['id']]);
    }
    $_SESSION = [];
    if (session_status() === PHP_SESSION_ACTIVE) {
        session_destroy();
    }
}

/** Which navigation sections the role can see (used by the UI). */
function permissions_for(string $role): array
{
    $all = ['dashboard', 'fleet', 'components', 'workorders', 'alerts', 'monitoring',
            'inventory', 'maintenance', 'people', 'reports', 'audit', 'demo'];

    switch ($role) {
        case 'Admin':
            return $all;
        case 'Engineer':
            return ['dashboard', 'fleet', 'components', 'workorders', 'alerts', 'monitoring',
                    'inventory', 'maintenance', 'people', 'reports', 'audit', 'demo'];
        case 'Technician':
            return ['dashboard', 'fleet', 'components', 'workorders', 'alerts', 'monitoring', 'reports'];
        case 'Inspector':
            return ['dashboard', 'fleet', 'components', 'workorders', 'alerts', 'monitoring',
                    'reports', 'audit'];
        case 'Store Manager':
            return ['dashboard', 'inventory', 'alerts', 'reports'];
        default:
            return ['dashboard'];
    }
}
