<?php
/**
 * Endpoint data diri / profil (dt_user).
 *
 *   GET  /profil.php?kd_user=USR001 -> data diri
 *   PUT  /profil.php                -> perbarui data diri
 */

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Accept');

if (isset($_SERVER['REQUEST_METHOD']) && $_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(204);
    exit;
}

require __DIR__ . '/../config/database.php';
$koneksi = db();

function profil_balasan(bool $sukses, string $pesan, array $data = null): void
{
    http_response_code($sukses ? 200 : 400);
    $balasan = array('success' => $sukses, 'message' => $pesan);
    if ($data !== null) {
        $balasan['data'] = $data;
    }
    echo json_encode($balasan, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

function profil_baca($koneksi, string $kdUser): array
{
    $stmt = $koneksi->prepare(
        'SELECT kd_user, nama, user, email, no_telp, unit_kerja, nip, foto, role, kd_driver, status_user
           FROM dt_user
          WHERE kd_user = ?
          LIMIT 1'
    );
    $stmt->execute(array($kdUser));
    $akun = $stmt->fetch(PDO::FETCH_ASSOC);

    if ($akun === false) {
        return array();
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

    return array(
        'kd_user' => (string) ($akun['kd_user'] ?? ''),
        'nama' => (string) ($akun['nama'] ?? ''),
        'user' => (string) ($akun['user'] ?? ''),
        'jabatan' => ((string) ($akun['role'] ?? '')) === '1' ? 'Administrator' : 'Pegawai',
        'email' => $akun['email'] === null ? null : (string) $akun['email'],
        'no_telp' => $akun['no_telp'] === null ? null : (string) $akun['no_telp'],
        'unit_kerja' => $akun['unit_kerja'] === null ? null : (string) $akun['unit_kerja'],
        'nip' => $akun['nip'] === null ? null : (string) $akun['nip'],
        'foto' => $foto,
        'role' => (string) ($akun['role'] ?? ''),
        'kd_driver' => $akun['kd_driver'] === null ? null : (string) $akun['kd_driver'],
        'status_user' => (string) ($akun['status_user'] ?? 'A'),
    );
}

$metode = $_SERVER['REQUEST_METHOD'] ?? 'GET';
$kdUser = isset($_GET['kd_user']) ? trim((string) $_GET['kd_user']) : '';

if ($metode === 'GET') {
    if ($kdUser === '') {
        profil_balasan(false, 'Kode user wajib diisi.', null);
    }
    $data = profil_baca($koneksi, $kdUser);
    if ($data === array()) {
        profil_balasan(false, 'Data profil tidak ditemukan.', null);
    }
    profil_balasan(true, 'Data diri berhasil dimuat.', $data);
}

if ($metode === 'PUT' || $metode === 'POST') {
    $body = $_POST;
    if (str_contains($_SERVER['CONTENT_TYPE'] ?? '', 'application/json') || empty($body)) {
        $raw = file_get_contents('php://input');
        $decoded = json_decode($raw, true);
        if (is_array($decoded)) {
            $body = $decoded;
        }
    }

    $kdUser = isset($body['kd_user']) ? trim((string) $body['kd_user']) : '';
    if ($kdUser === '') {
        profil_balasan(false, 'Kode user wajib diisi.', null);
    }

    $dataDiperbarui = array();
    $field = array();
    $param = array();

    $daftarField = array(
        'nama' => 'nama',
        'no_telp' => 'no_telp',
        'email' => 'email',
        'unit_kerja' => 'unit_kerja',
        'nip' => 'nip',
        'foto' => 'foto',
    );
    foreach ($daftarField as $kunci => $kolom) {
        if (!array_key_exists($kunci, $body)) {
            continue;
        }
        $nilai = trim((string) $body[$kunci]);
        if ($nilai === '') {
            continue;
        }
        $field[] = $kolom . ' = ?';
        $param[] = $nilai;
    }

    if ($field !== array()) {
        $param[] = $kdUser;
        $koneksi->prepare('UPDATE dt_user SET ' . implode(', ', $field) . ' WHERE kd_user = ?')->execute($param);
    }

    $data = profil_baca($koneksi, $kdUser);
    if ($data === array()) {
        profil_balasan(false, 'Data profil tidak ditemukan.', null);
    }
    profil_balasan(true, 'Data diri berhasil diperbarui.', $data);
}

profil_balasan(false, 'Metode tidak didukung.', null);
