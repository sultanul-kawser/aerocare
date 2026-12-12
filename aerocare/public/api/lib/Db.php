<?php
declare(strict_types=1);

/** Shared PDO connection. */
function db(): PDO
{
    static $pdo = null;

    if ($pdo === null) {
        global $CONFIG;
        $db = $CONFIG['db'];
        $dsn = sprintf(
            'mysql:host=%s;port=%d;dbname=%s;charset=utf8mb4',
            $db['host'], $db['port'], $db['name']
        );
        try {
            $pdo = new PDO($dsn, $db['user'], $db['pass'], [
                PDO::ATTR_ERRMODE            => PDO::ERRMODE_EXCEPTION,
                PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
                PDO::ATTR_EMULATE_PREPARES   => false,
            ]);
        } catch (PDOException $e) {
            Http::error('Database connection failed: ' . Http::dbMessage($e), 500);
        }
        $pdo->exec("SET SESSION sql_mode = 'STRICT_TRANS_TABLES,NO_ENGINE_SUBSTITUTION'");
    }

    return $pdo;
}

/** Make the current application user visible to triggers (audit log). */
function db_actor(?int $userId): void
{
    $pdo = db();
    $pdo->exec('SET @app_user_id = ' . ($userId === null ? 'NULL' : (string) $userId));
}

function db_one(string $sql, array $params = []): ?array
{
    $stmt = db()->prepare($sql);
    $stmt->execute($params);
    $row = $stmt->fetch();
    return $row === false ? null : $row;
}

function db_all(string $sql, array $params = []): array
{
    $stmt = db()->prepare($sql);
    $stmt->execute($params);
    return $stmt->fetchAll();
}

function db_scalar(string $sql, array $params = [])
{
    $stmt = db()->prepare($sql);
    $stmt->execute($params);
    $value = $stmt->fetchColumn();
    return $value === false ? null : $value;
}

/** Call a stored procedure with IN / OUT parameters. */
function db_call(string $procedure, array $in = [], array $out = []): array
{
    $pdo = db();
    $parts = [];
    foreach ($in as $_) {
        $parts[] = '?';
    }
    $outVars = [];
    foreach (array_values($out) as $i => $name) {
        $var = '@out_' . preg_replace('/\W/', '', $name) . '_' . $i;
        $parts[] = $var;
        $outVars[$name] = $var;
    }

    $stmt = $pdo->prepare('CALL ' . $procedure . '(' . implode(', ', $parts) . ')');
    $stmt->execute(array_values($in));
    $stmt->closeCursor();

    foreach ($outVars as $name => $var) {
        $outVars[$name] = $pdo->query('SELECT ' . $var)->fetchColumn();
    }
    return $outVars;
}
