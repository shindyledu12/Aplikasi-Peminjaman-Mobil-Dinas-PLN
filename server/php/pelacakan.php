<?php
/**
 * Endpoint pelacakan (GPS) perjalanan.
 *
 *   GET /pelacakan.php?kd_peminjaman=PJM...&kd_user=...&kd_driver=...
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

$kdPeminjaman = isset($_GET['kd_peminjaman']) ? trim((string) $_GET['kd_peminjaman']) : '';
$kdUser = isset($_GET['kd_user']) ? trim((string) $_GET['kd_user']) : '';
$kdDriver = isset($_GET['kd_driver']) ? trim((string) $_GET['kd_driver']) : '';

if ($kdPeminjaman === '') {
    http_response_code(400);
    echo json_encode(array('success' => false, 'message' => 'Kode peminjaman wajib diisi.'), JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

$stmt = $koneksi->prepare(
    'SELECT p.kd_peminjaman, p.status AS status_peminjaman, p.tujuan,
            p.lat_jemput, p.lng_jemput, p.lat_tujuan, p.lng_tujuan, p.jarak_km,
            p.jam_berangkat, p.jam_kembali,
            k.kd_kendaraan, k.nama AS kendaraan_nama, k.plat_no, k.foto AS kendaraan_foto,
            d.kd_driver, d.nama AS driver_nama, d.no_telp AS driver_no_telp
       FROM dt_peminjaman p
       LEFT JOIN dt_kendaraan k ON k.kd_kendaraan = p.kd_kendaraan
       LEFT JOIN dt_driver d ON d.kd_driver = p.kd_driver
      WHERE p.kd_peminjaman = ?
      LIMIT 1'
);
$stmt->execute(array($kdPeminjaman));
$baris = $stmt->fetch(PDO::FETCH_ASSOC);

if ($baris === false) {
    http_response_code(404);
    echo json_encode(array('success' => false, 'message' => 'Peminjaman tidak ditemukan.'), JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

$stmtTrip = $koneksi->prepare(
    'SELECT * FROM dt_perjalanan WHERE kd_peminjaman = ? ORDER BY id_perjalanan DESC LIMIT 1'
);
$stmtTrip->execute(array($kdPeminjaman));
$trip = $stmtTrip->fetch(PDO::FETCH_ASSOC);

$jejak = array();
if ($trip !== false && $trip !== null) {
    $stmtJejak = $koneksi->prepare('SELECT lat, lng FROM dt_perjalanan_jejak WHERE kd_perjalanan = ? ORDER BY diperbarui_pada ASC');
    $stmtJejak->execute(array($trip['kd_perjalanan']));
    foreach ($stmtJejak->fetchAll(PDO::FETCH_ASSOC) as $jejakBaris) {
        $jejak[] = array((float) $jejakBaris['lat'], (float) $jejakBaris['lng']);
    }
}

$posisi = null;
if ($trip !== false && $trip !== null && $trip['status'] === 'BERANGKAT') {
    $posisi = array(
        'lat' => (float) ($trip['lat_posisi'] ?? 0),
        'lng' => (float) ($trip['lng_posisi'] ?? 0),
        'pada' => $trip['posisi_diperbarui'] instanceof DateTimeInterface ? $trip['posisi_diperbarui']->format('Y-m-d H:i:s') : (string) ($trip['posisi_diperbarui'] ?? ''),
    );
}

$data = array(
    'kd_peminjaman' => (string) ($baris['kd_peminjaman'] ?? ''),
    'status_peminjaman' => (string) ($baris['status_peminjaman'] ?? ''),
    'status_perjalanan' => ($trip !== false && $trip !== null && $trip['status'] === 'BERANGKAT')
        ? 'BERANGKAT'
        : (($trip !== false && $trip !== null && $trip['status'] === 'SELESAI') ? 'SELESAI' : null),
    'nama_driver' => $baris['driver_nama'] === null ? null : (string) $baris['driver_nama'],
    'no_telp_driver' => $baris['driver_no_telp'] === null ? null : (string) $baris['driver_no_telp'],
    'lokasi_jemput' => $baris['lokasi_jemput'] === null ? null : (string) $baris['lokasi_jemput'],
    'tujuan' => $baris['tujuan'] === null ? null : (string) $baris['tujuan'],
    'jarak_km' => isset($baris['jarak_km']) && $baris['jarak_km'] !== null ? (float) $baris['jarak_km'] : null,
    'lat_jemput' => $baris['lat_jemput'] === null ? null : (float) $baris['lat_jemput'],
    'lng_jemput' => $baris['lng_jemput'] === null ? null : (float) $baris['lng_jemput'],
    'lat_tujuan' => $baris['lat_tujuan'] === null ? null : (float) $baris['lat_tujuan'],
    'lng_tujuan' => $baris['lng_tujuan'] === null ? null : (float) $baris['lng_tujuan'],
    'lat_posisi' => $posisi !== null ? (float) $posisi['lat'] : null,
    'lng_posisi' => $posisi !== null ? (float) $posisi['lng'] : null,
    'posisi_diperbarui' => $posisi !== null ? $posisi['pada'] : null,
    'jam_berangkat' => $trip !== false && $trip !== null && $trip['jam_berangkat'] !== null ? (string) $trip['jam_berangkat'] : null,
    'jam_kembali' => $trip !== false && $trip !== null && $trip['jam_kembali'] !== null ? (string) $trip['jam_kembali'] : null,
    'jejak' => $jejak,
);

http_response_code(200);
echo json_encode(
    array('success' => true, 'message' => 'Data pelacakan berhasil dimuat.', 'data' => $data),
    JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES
);
exit;
