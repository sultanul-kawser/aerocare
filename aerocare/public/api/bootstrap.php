<?php
declare(strict_types=1);

/**
 * AeroCare API bootstrap: config, session and shared libraries.
 */
$ROOT = dirname(__DIR__, 2);
$CONFIG = require $ROOT . '/config.php';

date_default_timezone_set($CONFIG['timezone'] ?? 'UTC');
mb_internal_encoding('UTF-8');

if (session_status() === PHP_SESSION_NONE) {
    session_set_cookie_params([
        'httponly' => true,
        'samesite' => 'Lax',
        'path'     => '/',
    ]);
    session_start();
}

require_once __DIR__ . '/lib/Http.php';
require_once __DIR__ . '/lib/Db.php';
require_once __DIR__ . '/lib/Auth.php';
