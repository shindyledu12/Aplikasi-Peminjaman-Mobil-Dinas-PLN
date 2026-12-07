<?php
/**
 * Endpoint kesehatan / diagnostik koneksi backend ke database.
 *
 *   GET /test.php              -> status layanan
 *   GET /test.php?test_db=1   -> status koneksi database + nama databasenya
 *
 * Respons contoh (`?test_db=1`):
 *
 * {
 *   "success": true,
 *   "message": "Koneksi database berhasil.",
 *   "database_terhubung": true,
 *   "database": "modin"
 * }
 */

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Accept');

if (isset($_SERVER['REQUEST_METHOD']) && $_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(204);
    exit;
}

require __DIR__ . '/../config/database.php';

function test_balasan(bool $sukses, string $pesan, array $data = []): void
{
    http_response_code(200);
    echo json_encode(
        array_merge(array('success' => $sukses, 'message' => $pesan), $data),
        JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES
    );
    exit;
}

$terhubung = true;
try {
    db()->query('SELECT 1');
} catch (Throwable $e) {
    $terhubung = false;
}

if (isset($_GET['test_db'])) {
    test_balasan(
        $terhubung,
        $terhubung ? 'Koneksi database berhasil.' : 'Koneksi database gagal.',
        array(
            'database_terhubung' => $terhubung,
            'database' => $terhubung ? DB_NAME : null,
        )
    );
}

test_balasan(true, 'Service berjalan.', array('service' => 'ok'));
