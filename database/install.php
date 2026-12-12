<?php
declare(strict_types=1);

/**
 * AeroCare database installer.
 *
 *   php database/install.php            create the database if missing
 *   php database/install.php --fresh    drop and rebuild everything
 *
 * The SQL files keep their DELIMITER blocks, so this script contains a small
 * MySQL-aware statement splitter instead of relying on multi statements.
 */

if (PHP_SAPI !== 'cli') {
    fwrite(STDERR, "This script must be run from the command line.\n");
    exit(1);
}

$root = dirname(__DIR__);
$config = require $root . '/config.php';
$fresh = in_array('--fresh', $argv, true);
$existingDb = in_array('--existing-db', $argv, true);
$skipGrants = in_array('--skip-grants', $argv, true);
$db = $config['db'];

if ($fresh && $existingDb) {
    fwrite(STDERR, "Use either --fresh or --existing-db, not both.\n");
    exit(1);
}

$dsn = sprintf('mysql:host=%s;port=%d;charset=utf8mb4', $db['host'], $db['port']);

try {
    $pdo = new PDO($dsn, $db['user'], $db['pass'], [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_EMULATE_PREPARES => false,
    ]);
    $pdo->exec("SET SESSION sql_mode = 'STRICT_TRANS_TABLES,NO_ENGINE_SUBSTITUTION'");

    if ($fresh) {
        echo "Dropping database {$db['name']} ...\n";
        $pdo->exec('DROP DATABASE IF EXISTS `' . $db['name'] . '`');
    }
    if (!$existingDb) {
        $pdo->exec('CREATE DATABASE IF NOT EXISTS `' . $db['name'] . '` '
            . 'CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci');
    }
    $pdo->exec('USE `' . $db['name'] . '`');
} catch (PDOException $e) {
    fwrite(STDERR, "Cannot connect to MySQL: " . $e->getMessage() . "\n");
    exit(1);
}

/**
 * Split a SQL script into statements. Understands DELIMITER directives,
 * quoted strings/identifiers, line comments and block comments.
 *
 * @return array{0: string[], 1: string} [complete statements, remainder]
 */
function split_sql(string $sql, string $delimiter): array
{
    $statements = [];
    $length = strlen($sql);
    $start = 0;
    $i = 0;
    $state = 'normal';
    $quote = '';
    $delimLength = strlen($delimiter);

    while ($i < $length) {
        $char = $sql[$i];
        $next = $i + 1 < $length ? $sql[$i + 1] : '';

        if ($state === 'normal') {
            if ($char === '-' && $next === '-' &&
                ($i + 2 >= $length || ctype_space($sql[$i + 2]))) {
                $state = 'line-comment';
                $i += 2;
                continue;
            }
            if ($char === '#') {
                $state = 'line-comment';
                $i++;
                continue;
            }
            if ($char === '/' && $next === '*') {
                $state = 'block-comment';
                $i += 2;
                continue;
            }
            if ($char === "'" || $char === '"' || $char === '`') {
                $state = 'quote';
                $quote = $char;
                $i++;
                continue;
            }
            if (substr($sql, $i, $delimLength) === $delimiter) {
                $piece = trim(substr($sql, $start, $i - $start));
                if ($piece !== '') {
                    $statements[] = $piece;
                }
                $i += $delimLength;
                $start = $i;
                continue;
            }
            $i++;
            continue;
        }

        if ($state === 'quote') {
            if ($char === '\\') {
                $i += 2;
                continue;
            }
            if ($char === $quote) {
                if ($next === $quote) {
                    $i += 2;
                    continue;
                }
                $state = 'normal';
            }
            $i++;
            continue;
        }

        if ($state === 'line-comment') {
            if ($char === "\n") {
                $state = 'normal';
            }
            $i++;
            continue;
        }

        // block comment
        if ($char === '*' && $next === '/') {
            $state = 'normal';
            $i += 2;
            continue;
        }
        $i++;
    }

    return [$statements, substr($sql, $start)];
}

function is_effectively_empty(string $sql): bool
{
    $stripped = preg_replace('/^\s*(?:--[^\n]*\n|#[^\n]*\n|\/\*.*?\*\/\s*)*/s', '', $sql);
    return trim((string) $stripped) === '';
}

function run_file(PDO $pdo, string $path): void
{
    $name = basename($path);
    echo "Running {$name} ...\n";
    $sql = file_get_contents($path);
    if ($sql === false) {
        throw new RuntimeException("Cannot read {$path}");
    }

    $delimiter = ';';
    $buffer = '';
    $lines = preg_split('/\R/', $sql);

    foreach ($lines as $line) {
        if (trim($buffer) === '' && preg_match('/^\s*DELIMITER\s+(\S+)\s*$/i', $line, $m)) {
            $delimiter = $m[1];
            $buffer = '';
            continue;
        }

        $buffer .= $line . "\n";
        [$statements, $buffer] = split_sql($buffer, $delimiter);

        foreach ($statements as $statement) {
            if (is_effectively_empty($statement)) {
                continue;
            }
            try {
                $pdo->exec($statement);
            } catch (PDOException $e) {
                $preview = preg_replace('/\s+/', ' ', substr($statement, 0, 180));
                fwrite(STDERR, "FAILED in {$name}\n  {$preview}\n  " . $e->getMessage() . "\n");
                throw $e;
            }
        }
    }

    if (trim($buffer) !== '' && !is_effectively_empty($buffer)) {
        throw new RuntimeException("Unterminated statement at end of {$name}");
    }
}

$files = [
    '01_schema.sql',
    '02_functions.sql',
    '03_triggers.sql',
    '04_procedures.sql',
    '05_views.sql',
    '06_seed.sql',
    '08_grants.sql',
];

foreach ($files as $file) {
    if ($skipGrants && $file === '08_grants.sql') {
        continue;
    }
    $path = $root . '/sql/' . $file;
    if (!is_file($path)) {
        fwrite(STDERR, "Missing SQL file: {$path}\n");
        exit(1);
    }
    try {
        if ($file === '01_schema.sql' && $existingDb) {
            // The course schema script normally drops/recreates `aerocare`.
            // In existing-db mode preserve the provider-created database and
            // run only the schema statements inside the configured database.
            $sql = file_get_contents($path);
            if ($sql === false) {
                throw new RuntimeException("Cannot read {$path}");
            }
            $sql = preg_replace('/^DROP DATABASE IF EXISTS aerocare;\s*/m', '', $sql, 1);
            $sql = preg_replace('/^CREATE DATABASE aerocare\s+CHARACTER SET utf8mb4\s+COLLATE utf8mb4_unicode_ci;\s*/m', '', $sql, 1);
            $sql = preg_replace('/^USE aerocare;\s*/m', '', $sql, 1);
            $tmp = tempnam(sys_get_temp_dir(), 'aerocare-schema-');
            if ($tmp === false || file_put_contents($tmp, $sql) === false) {
                throw new RuntimeException('Cannot prepare schema for existing database');
            }
            try {
                run_file($pdo, $tmp);
            } finally {
                @unlink($tmp);
            }
        } else {
            run_file($pdo, $path);
        }
    } catch (Throwable $e) {
        fwrite(STDERR, "Installation aborted.\n");
        exit(1);
    }
}

echo "\nAeroCare database is ready.\n";
echo "  Database : {$db['name']}\n";
echo "  Login    : admin / admin123\n";
echo "  URL      : http://127.0.0.1:8000\n";
