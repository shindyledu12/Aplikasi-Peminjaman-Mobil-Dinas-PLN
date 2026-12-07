<?php
/**
 * Endpoint register.
 *
 *   POST /register.php
 *   Content-Type: application/json
 *
 *   { "username": "andi", "email": "andi@example.com", "password": "password123" }
 */

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Accept');

if (isset($_SERVER['REQUEST_METHOD']) && $_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(204);
    exit;
}

require_once __DIR__ . '/../config/database.php';

function register_balasan(bool $sukses, string $pesan, ?array $data = null, int $httpCode = 0): void
{
    if ($httpCode === 0) {
        $httpCode = $sukses ? 200 : 400;
    }
    http_response_code($httpCode);
    $balasan = array('success' => $sukses, 'message' => $pesan);
    if ($data !== null) {
        $balasan['data'] = $data;
    }
    echo json_encode($balasan, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

try {
    $body = $_POST;

    $contentType = $_SERVER['CONTENT_TYPE'] ?? $_SERVER['HTTP_CONTENT_TYPE'] ?? '';
    if (str_contains($contentType, 'application/json') || empty($body)) {
        $raw = file_get_contents('php://input');
        if (!empty($raw)) {
            $decoded = json_decode($raw, true);
            if (is_array($decoded)) {
                $body = $decoded;
            }
        }
    }

    $username = trim((string) ($body['username'] ?? ($body['user'] ?? '')));
    $email = trim((string) ($body['email'] ?? ''));
    $password = (string) ($body['password'] ?? '');

    if ($username === '') {
        register_balasan(false, 'Username wajib diisi.', null, 400);
    }

    if ($email === '') {
        register_balasan(false, 'Email wajib diisi.', null, 400);
    }

    if (!filter_var($email, FILTER_VALIDATE_EMAIL)) {
        register_balasan(false, 'Format email tidak valid.', null, 400);
    }

    if ($password === '') {
        register_balasan(false, 'Password wajib diisi.', null, 400);
    }

    $koneksi = db();

    // Cek apakah username sudah dipakai
    $stmt = $koneksi->prepare('SELECT id_user FROM dt_user WHERE user = ? LIMIT 1');
    $stmt->execute(array($username));
    if ($stmt->fetch()) {
        register_balasan(false, 'Username sudah digunakan. Silakan gunakan username lain.', null, 400);
    }

    // Cek apakah email sudah dipakai
    $stmt = $koneksi->prepare('SELECT id_user FROM dt_user WHERE email = ? LIMIT 1');
    $stmt->execute(array($email));
    if ($stmt->fetch()) {
        register_balasan(false, 'Email sudah terdaftar. Silakan gunakan email lain atau login.', null, 400);
    }

    // Generate kd_user baru (format USR001, USR002, ...)
    $stmt = $koneksi->query("SELECT kd_user FROM dt_user WHERE kd_user LIKE 'USR%' ORDER BY kd_user DESC LIMIT 1");
    $lastKd = $stmt->fetchColumn();
    $nextNumber = 1;
    if ($lastKd) {
        $numberPart = (int) substr($lastKd, 3);
        $nextNumber = $numberPart + 1;
    }
    $kdUser = sprintf('USR%03d', $nextNumber);

    // Double check agar kd_user benar-benar unik
    while (true) {
        $stmt = $koneksi->prepare('SELECT id_user FROM dt_user WHERE kd_user = ? LIMIT 1');
        $stmt->execute(array($kdUser));
        if (!$stmt->fetch()) {
            break;
        }
        $nextNumber++;
        $kdUser = sprintf('USR%03d', $nextNumber);
    }

    // Simpan user baru (role = '2' untuk user biasa, status_user = 'A' untuk aktif)
    $nama = ucfirst($username);
    $stmt = $koneksi->prepare(
        'INSERT INTO dt_user (kd_user, nama, user, password, email, role, status_user)
         VALUES (?, ?, ?, ?, ?, ?, ?)'
    );
    $stmt->execute(array(
        $kdUser,
        $nama,
        $username,
        $password,
        $email,
        '2',
        'A',
    ));

    $data = array(
        'kd_user' => $kdUser,
        'user' => $username,
        'nama' => $nama,
        'email' => $email,
        'role' => '2',
        'status_user' => 'A',
    );

    register_balasan(true, 'Registrasi berhasil. Silakan login.', $data, 201);
} catch (Throwable $e) {
    register_balasan(false, 'Terjadi kesalahan di server: ' . $e->getMessage(), null, 500);
}
