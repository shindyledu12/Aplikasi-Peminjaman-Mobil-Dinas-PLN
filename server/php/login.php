<?php
/**
 * Endpoint login.
 *
 * Dipakai aplikasi Flutter lewat `ApiAuthService.login...`, yang mengirim:
 *
 *   POST /login.php
 *   Content-Type: application/json
 *
 *   { "user": "Super", "password": "Admin" }
 *
 * Respons sukses:
 *
 * {
 *   "success": true,
 *   "message": "Login berhasil.",
 *   "data": {
 *     "kd_user": "USR001",
 *     "nama": "SuperAdmin",
 *     "user": "Super",
 *     "email": null,
 *     "no_telp": null,
 *     "unit_kerja": null,
 *     "nip": null,
 *     "foto": "",
 *     "role": "1",
 *     "kd_driver": null,
 *     "status_user": "A",
 *     "is_admin": true
 *   }
 * }
 *
 * Respons gagal (username/password tidak cocok):
 *
 * { "success": false, "message": "Username atau password salah." }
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

function login_balasan(bool $sukses, string $pesan, ?array $data = null, int $httpCode = 0): void
{
    if ($httpCode === 0) {
        $httpCode = $sukses ? 200 : 401;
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

    $user = trim((string) ($body['user'] ?? ($body['username'] ?? ($body['email'] ?? ''))));
    $password = (string) ($body['password'] ?? '');

    if ($user === '' || $password === '') {
        login_balasan(false, 'Username dan password wajib diisi.', null, 400);
    }

    $stmt = db()->prepare(
        'SELECT kd_user, nama, user, email, no_telp, unit_kerja, nip, foto, role, kd_driver, status_user, password
           FROM dt_user
          WHERE (user = ? OR email = ?) LIMIT 1'
    );
    $stmt->execute(array($user, $user));
    $akun = $stmt->fetch(PDO::FETCH_ASSOC);

    if ($akun === false) {
        login_balasan(false, 'Username atau password salah.', null, 401);
    }

    $dbPass = (string) ($akun['password'] ?? '');
    $validPassword = ($password === $dbPass)
        || ($dbPass !== '' && md5($password) === $dbPass)
        || ($dbPass !== '' && password_verify($password, $dbPass));

    if (!$validPassword) {
        login_balasan(false, 'Username atau password salah.', null, 401);
    }

    if (isset($akun['status_user']) && strtoupper((string) $akun['status_user']) !== 'A') {
        login_balasan(false, 'Akun Anda tidak aktif. Silakan hubungi administrator.', null, 403);
    }

    $foto = (string) ($akun['foto'] ?? '');
    if (
        $foto !== '' &&
        strpos($foto, 'http://') !== 0 &&
        strpos($foto, 'https://') !== 0 &&
        strpos($foto, 'asset/') !== 0 &&
        strpos($foto, '/') !== 0
    ) {
        $skema = (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off') ? 'https' : 'http';
        $host = $_SERVER['HTTP_HOST'] ?? 'localhost';
        $foto = $skema . '://' . $host . '/flutterpln_api/uploads/' . $foto;
    }

    $data = array(
        'kd_user' => (string) ($akun['kd_user'] ?? ''),
        'nama' => (string) ($akun['nama'] ?? ''),
        'user' => (string) ($akun['user'] ?? ''),
        'email' => $akun['email'] === null ? null : (string) $akun['email'],
        'no_telp' => $akun['no_telp'] === null ? null : (string) $akun['no_telp'],
        'unit_kerja' => $akun['unit_kerja'] === null ? null : (string) $akun['unit_kerja'],
        'nip' => $akun['nip'] === null ? null : (string) $akun['nip'],
        'foto' => $foto,
        'role' => (string) ($akun['role'] ?? ''),
        'kd_driver' => $akun['kd_driver'] === null ? null : (string) $akun['kd_driver'],
        'status_user' => (string) ($akun['status_user'] ?? 'A'),
        'is_admin' => ((string) ($akun['role'] ?? '')) === '1',
    );

    login_balasan(true, 'Login berhasil.', $data, 200);
} catch (Throwable $e) {
    login_balasan(false, 'Terjadi kesalahan di server: ' . $e->getMessage(), null, 500);
}
