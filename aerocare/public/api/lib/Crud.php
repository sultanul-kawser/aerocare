<?php
declare(strict_types=1);

function resource_config(string $name): array
{
    $all = resources();
    if (!isset($all[$name])) {
        throw new ApiException('Unknown resource: ' . $name, 404);
    }
    return $all[$name];
}

function normalize_value(string $type, $value)
{
    if ($value === null) {
        return null;
    }
    switch ($type) {
        case 'int':
            if ($value === '') return null;
            if (!is_numeric($value)) throw new ApiException('Expected a number, got: ' . $value);
            return (int) $value;
        case 'decimal':
            if ($value === '') return null;
            if (!is_numeric($value)) throw new ApiException('Expected a decimal number, got: ' . $value);
            return (float) $value;
        case 'bool':
            if ($value === '' || $value === null) return null;
            $parsed = filter_var($value, FILTER_VALIDATE_BOOLEAN, FILTER_NULL_ON_FAILURE);
            return $parsed === null ? null : ($parsed ? 1 : 0);
        case 'date':
            return $value === '' ? null : substr((string) $value, 0, 10);
        case 'datetime':
            if ($value === '') return null;
            return str_replace('T', ' ', (string) $value);
        default:
            return is_string($value) ? trim($value) : $value;
    }
}

function resource_list(string $name, array $config): array
{
    $sql = $config['list'];
    $params = [];

    $q = trim((string) Http::query('q', ''));
    if ($q !== '' && !empty($config['search'])) {
        $clauses = [];
        foreach ($config['search'] as $col) {
            $clauses[] = $col . ' LIKE ?';
            $params[] = '%' . $q . '%';
        }
        $sql .= ' AND (' . implode(' OR ', $clauses) . ')';
    }

    $sql .= ' ORDER BY ' . $config['order'];
    $limit = (int) Http::query('limit', 300);
    $limit = max(1, min($limit, 1000));
    $sql .= ' LIMIT ' . $limit;

    return db_all($sql, $params);
}

function resource_get(string $name, array $config, $id): array
{
    if (!ctype_digit((string) $id)) {
        throw new ApiException('Invalid id', 400);
    }
    $row = db_one($config['list'] . ' AND ' . $config['id'] . ' = ? LIMIT 1', [(int) $id]);
    if ($row === null) {
        throw new ApiException(($config['label'] ?? $name) . ' not found', 404);
    }
    return $row;
}

function resource_create(string $name, array $config, array $data, array $user): array
{
    require_role($config['write_roles']);

    $fields = $config['fields'] ?? [];
    if (!$fields) {
        throw new ApiException('This resource is read only', 405);
    }

    $columns = [];
    $values  = [];
    foreach ($fields as $field => $type) {
        if (array_key_exists($field, $data)) {
            $columns[] = $field;
            $values[]  = normalize_value($type, $data[$field]);
        }
    }

    foreach ($config['required'] ?? [] as $req) {
        if (!array_key_exists($req, $data) || $data[$req] === '' || $data[$req] === null) {
            throw new ApiException('Field is required: ' . $req);
        }
    }

    if (!empty($config['password'])) {
        if (empty($data['password'])) {
            throw new ApiException('Password is required for a new user');
        }
        $columns[] = 'password_hash';
        $values[]  = password_hash((string) $data['password'], PASSWORD_BCRYPT);
    }

    if (!$columns) {
        throw new ApiException('No writable fields supplied');
    }

    $pdo = db();
    $pdo->beginTransaction();
    try {
        $sql = 'INSERT INTO ' . $config['table'] . ' (' . implode(', ', $columns)
             . ') VALUES (' . implode(', ', array_fill(0, count($columns), '?')) . ')';
        $stmt = $pdo->prepare($sql);
        $stmt->execute($values);
        $id = (int) $pdo->lastInsertId();

        if (!empty($config['skills']) && isset($data['skills'])) {
            save_technician_skills($id, $data['skills']);
        }

        $pdo->commit();
    } catch (Throwable $e) {
        if ($pdo->inTransaction()) $pdo->rollBack();
        throw $e;
    }

    return resource_get($name, $config, $id);
}

function resource_update(string $name, array $config, $id, array $data, array $user): array
{
    require_role($config['write_roles']);
    if (!ctype_digit((string) $id)) {
        throw new ApiException('Invalid id', 400);
    }
    $id = (int) $id;

    $fields = $config['fields'] ?? [];
    $sets = [];
    $values = [];
    foreach ($fields as $field => $type) {
        if (array_key_exists($field, $data)) {
            $sets[] = $field . ' = ?';
            $values[] = normalize_value($type, $data[$field]);
        }
    }

    if (!empty($config['password']) && !empty($data['password'])) {
        $sets[] = 'password_hash = ?';
        $values[] = password_hash((string) $data['password'], PASSWORD_BCRYPT);
    }

    $pdo = db();
    $pdo->beginTransaction();
    try {
        if ($sets) {
            $values[] = $id;
            $stmt = $pdo->prepare('UPDATE ' . $config['table'] . ' SET ' . implode(', ', $sets) . ' WHERE id = ?');
            $stmt->execute($values);
        }

        if (!empty($config['skills']) && array_key_exists('skills', $data)) {
            save_technician_skills($id, $data['skills']);
        }

        $pdo->commit();
    } catch (Throwable $e) {
        if ($pdo->inTransaction()) $pdo->rollBack();
        throw $e;
    }

    return resource_get($name, $config, $id);
}

function resource_delete(string $name, array $config, $id, array $user): void
{
    require_role($config['write_roles']);
    if (empty($config['delete'])) {
        throw new ApiException('Deleting ' . ($config['label'] ?? $name) . ' records is not allowed', 405);
    }
    if (!ctype_digit((string) $id)) {
        throw new ApiException('Invalid id', 400);
    }
    $stmt = db()->prepare('DELETE FROM ' . $config['table'] . ' WHERE id = ?');
    $stmt->execute([(int) $id]);
    if ($stmt->rowCount() === 0) {
        throw new ApiException('Record not found', 404);
    }
}

/** Replace the skill list of a technician. */
function save_technician_skills(int $technicianId, $skills): void
{
    if (is_string($skills)) {
        $skills = array_filter(array_map('trim', explode(',', $skills)));
    }
    if (!is_array($skills)) {
        throw new ApiException('skills must be a list or comma separated string');
    }

    $pdo = db();
    $pdo->prepare('DELETE FROM technician_skills WHERE technician_id = ?')->execute([$technicianId]);
    $insert = $pdo->prepare(
        'INSERT INTO technician_skills (technician_id, skill_code, certified_on) VALUES (?, ?, CURDATE())'
    );
    foreach (array_unique($skills) as $skill) {
        $skill = trim((string) $skill);
        if ($skill === '') continue;
        if (mb_strlen($skill) > 40) {
            throw new ApiException('Skill name is too long: ' . $skill);
        }
        $insert->execute([$technicianId, $skill]);
    }
}
