<?php
/**
 * Endpoint data driver (dt_driver) + penugasan tugas milik driver.
 *
 *   GET /driver.php?kd_user=USR001 -> daftar driver milik akun
 *   GET /driver.php?status_driver=A -> daftar driver (status)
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

$kdUser = isset($_GET['kd_user']) ? trim((string) $_GET['kd_user']) : '';
$statusDriver = isset($_GET['status_driver']) ? trim((string) $_GET['status_driver']) : '';

$rows = array();

if ($kdUser !== '') {
    $stmt = $koneksi->prepare(
        'SELECT d.id_driver AS id, d.kd_driver, d.nama, d.no_telp, d.alamat, d.status_driver
           FROM dt_driver d
           JOIN dt_user u ON u.kd_driver = d.kd_driver
          WHERE u.kd_user = ?
          LIMIT 5'
    );
    $stmt->execute(array($kdUser));
    $rows = $stmt->fetchAll(PDO::FETCH_ASSOC);
} elseif ($statusDriver !== '') {
    $stmt = $koneksi->prepare('SELECT * FROM dt_driver WHERE status_driver = ? LIMIT 50');
    $stmt->execute(array($statusDriver));
    $rows = $stmt->fetchAll(PDO::FETCH_ASSOC);
} else {
    $stmt = $koneksi->query('SELECT * FROM dt_driver LIMIT 50');
    $rows = $stmt->fetchAll(PDO::FETCH_ASSOC);
}

$data = array();
foreach ($rows as $baris) {
    $statusKode = (string) ($baris['status_driver'] ?? 'A');
    $data[] = array(
        'id' => (string) ($baris['id'] ?? $baris['kd_driver'] ?? ''),
        'kd_driver' => (string) ($baris['kd_driver'] ?? ''),
        'nama' => (string) ($baris['nama'] ?? ''),
        'no_telp' => (string) ($baris['no_telp'] ?? ''),
        'alamat' => (string) ($baris['alamat'] ?? ''),
        'status' => ($statusKode === 'A') ? 'Tersedia' : 'Busy',
        'status_driver' => $statusKode,
    );
}

http_response_code(200);
echo json_encode(
    array('success' => true, 'message' => 'Data driver berhasil dimuat.', 'data' => $data),
    JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES
);
exit;
