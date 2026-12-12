<?php
declare(strict_types=1);

/**
 * Router for the PHP built-in server.
 *
 *   php -S 127.0.0.1:8000 -t public router.php
 *
 * Everything under /api goes to the API front controller, all other paths
 * are served as static files from the public directory by the built-in server.
 */
$path = parse_url($_SERVER['REQUEST_URI'] ?? '/', PHP_URL_PATH) ?: '/';

if ($path === '/api' || str_starts_with($path, '/api/')) {
    require __DIR__ . '/public/api/index.php';
    return true;
}

return false;
