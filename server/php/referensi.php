<?php
/**
 * Endpoint master data yang dipakai form input energi (BBM + tarif listrik).
 *
 *   GET /referensi.php -> { bbm: [...], tarif: [...] }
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

$bbm = array();
$stmtBbm = $koneksi->query(
    'SELECT kd_bbm, jenis_bbm AS nama, harga_bbm AS harga_int FROM dt_bbm ORDER BY kd_bbm'
);
foreach ($stmtBbm->fetchAll(PDO::FETCH_ASSOC) as $baris) {
    $bbm[] = array(
        'kode' => (string) ($baris['kd_bbm'] ?? ''),
        'nama' => (string) ($baris['nama'] ?? ''),
        'harga_int' => (isset($baris['harga_int']) && $baris['harga_int'] !== null) ? (int) round((float) $baris['harga_int']) : 0,
    );
}

$tarif = array();
$stmtTarif = $koneksi->query(
    'SELECT kd_tarif, golongan, tarif_per_kwh AS tarif_int FROM dt_tarif_listrik WHERE status = \'A\' ORDER BY kd_tarif'
);
foreach ($stmtTarif->fetchAll(PDO::FETCH_ASSOC) as $baris) {
    $tarif[] = array(
        'kode' => (string) ($baris['kd_tarif'] ?? ''),
        'golongan' => (string) ($baris['golongan'] ?? ''),
        'tarif_int' => (isset($baris['tarif_int']) && $baris['tarif_int'] !== null) ? (int) round((float) $baris['tarif_int']) : 0,
    );
}

http_response_code(200);
echo json_encode(
    array(
        'success' => true,
        'message' => 'Referensi berhasil dimuat.',
        'data' => array('bbm' => $bbm, 'tarif' => $tarif),
        'bbm' => $bbm,
        'tarif' => $tarif,
    ),
    JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES
);
exit;
