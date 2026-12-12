<?php
declare(strict_types=1);

class Http
{
    public static function json($data, int $status = 200): void
    {
        http_response_code($status);
        header('Content-Type: application/json; charset=utf-8');
        header('Cache-Control: no-store, max-age=0');
        echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
        exit;
    }

    public static function ok($data = null): void
    {
        self::json(['ok' => true, 'data' => $data]);
    }

    public static function error(string $message, int $status = 422, $extra = null): void
    {
        $payload = ['ok' => false, 'error' => $message];
        if ($extra !== null) {
            $payload['details'] = $extra;
        }
        self::json($payload, $status);
    }

    public static function body(): array
    {
        $raw = file_get_contents('php://input');
        if ($raw === false || trim($raw) === '') {
            return $_POST;
        }
        $data = json_decode($raw, true);
        if (!is_array($data)) {
            self::error('Request body must be valid JSON', 400);
        }
        return $data;
    }

    public static function query(string $key, $default = null)
    {
        return $_GET[$key] ?? $default;
    }

    public static function method(): string
    {
        return strtoupper($_SERVER['REQUEST_METHOD'] ?? 'GET');
    }

    /** Turn a PDO error into the underlying MariaDB message. */
    public static function dbMessage(PDOException $e): string
    {
        $msg = $e->errorInfo[2] ?? $e->getMessage();
        $msg = preg_replace('/^SQLSTATE\[[^\]]+\][^:]*:\s*\d*\s*/', '', (string) $msg);
        return trim((string) $msg);
    }
}

class ApiException extends RuntimeException
{
    public int $status;

    public function __construct(string $message, int $status = 422)
    {
        parent::__construct($message);
        $this->status = $status;
    }
}

function fail(string $message, int $status = 422): void
{
    throw new ApiException($message, $status);
}
