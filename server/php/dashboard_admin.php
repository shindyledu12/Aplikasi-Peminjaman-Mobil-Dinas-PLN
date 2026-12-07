<?php
/**
 * Endpoint ringkasan Beranda Admin — membaca dashboard dari database `modin`.
 *
 *   GET /dashboard_admin.php?limit=8 -> ringkasan admin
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

// Hitung peminjaman berdasarkan status
$pengajuanAktif = (int) $koneksi->query(
    "SELECT COUNT(*) FROM dt_peminjaman WHERE status IN ('P', 'D')"
)->fetchColumn();
$pengajuanMenunggu = (int) $koneksi->query(
    "SELECT COUNT(*) FROM dt_peminjaman WHERE status = 'P'"
)->fetchColumn();
$pengajuanDisetujui = (int) $koneksi->query(
    "SELECT COUNT(*) FROM dt_peminjaman WHERE status = 'D'"
)->fetchColumn();
$pengajuanDitolak = (int) $koneksi->query(
    "SELECT COUNT(*) FROM dt_peminjaman WHERE status = 'T'"
)->fetchColumn();

// Peminjaman mobil vs motor yang menunggu persetujuan
$peminjamanMobil = 0;
$peminjamanMotor = 0;
$menungguDriver = 0;
$disetujuiHariIni = 0;

try {
    $peminjamanMobil = (int) $koneksi->query(
        "SELECT COUNT(*) FROM dt_peminjaman p
           LEFT JOIN dt_kendaraan k ON k.kd_kendaraan = p.kd_kendaraan
           LEFT JOIN dt_jenis_kendaraan j ON j.kd_jenis_kendaraan = k.jenis
          WHERE p.status = 'P'
            AND (LOWER(COALESCE(j.jenis_kendaraan, k.jenis, 'mobil')) NOT LIKE '%motor%')"
    )->fetchColumn();

    $peminjamanMotor = (int) $koneksi->query(
        "SELECT COUNT(*) FROM dt_peminjaman p
           LEFT JOIN dt_kendaraan k ON k.kd_kendaraan = p.kd_kendaraan
           LEFT JOIN dt_jenis_kendaraan j ON j.kd_jenis_kendaraan = k.jenis
          WHERE p.status = 'P'
            AND (LOWER(COALESCE(j.jenis_kendaraan, k.jenis, '')) LIKE '%motor%')"
    )->fetchColumn();

    $menungguDriver = (int) $koneksi->query(
        "SELECT COUNT(*) FROM dt_peminjaman p
           LEFT JOIN dt_kendaraan k ON k.kd_kendaraan = p.kd_kendaraan
           LEFT JOIN dt_jenis_kendaraan j ON j.kd_jenis_kendaraan = k.jenis
          WHERE p.status = 'P'
            AND (LOWER(COALESCE(j.jenis_kendaraan, k.jenis, 'mobil')) NOT LIKE '%motor%')
            AND (p.kd_driver IS NULL OR TRIM(p.kd_driver) = '')"
    )->fetchColumn();

    $disetujuiHariIni = (int) $koneksi->query(
        "SELECT COUNT(*) FROM dt_peminjaman
          WHERE status = 'D'
            AND (DATE(tanggal_pengajuan) = CURDATE() OR DATE(created_at) = CURDATE())"
    )->fetchColumn();
} catch (Throwable $e) {
    // Abaikan jika query join bermasalah
}

// Hitung pengajuan BBM & Daya yang menunggu verifikasi admin
$menungguBbm = 0;
$menungguDaya = 0;
try {
    $menungguBbm = (int) $koneksi->query(
        "SELECT COUNT(*) FROM dt_transaksi_bbm WHERE status_verifikasi IN ('Menunggu', 'P')"
    )->fetchColumn();
} catch (Throwable $e) {
    // Abaikan jika kolom/tabel berbeda
}
try {
    $menungguDaya = (int) $koneksi->query(
        "SELECT COUNT(*) FROM dt_transaksi_charging WHERE status_verifikasi IN ('Menunggu', 'P') OR status = 'P'"
    )->fetchColumn();
} catch (Throwable $e) {
    // Abaikan jika kolom/tabel berbeda
}

// Data kendaraan
$kdnTersedia = 0;
$kdnDigunakan = 0;
$kdnPerawatan = 0;
$kdnTotal = 0;
try {
    $kdnTotal = (int) $koneksi->query("SELECT COUNT(*) FROM dt_kendaraan")->fetchColumn();
    // Status kendaraan lama dapat tertinggal setelah persetujuan Admin.
    // Sumber kebenaran kendaraan dipakai adalah perjalanan BERANGKAT yang
    // belum selesai, bukan status D pada dt_peminjaman.
    $kdnDigunakan = (int) $koneksi->query(
        "SELECT COUNT(DISTINCT p.kd_kendaraan)
           FROM dt_perjalanan tr
           JOIN dt_peminjaman p ON p.kd_peminjaman = tr.kd_peminjaman
          WHERE tr.status = 'BERANGKAT'"
    )->fetchColumn();
    $kdnPerawatan = (int) $koneksi->query("SELECT COUNT(*) FROM dt_kendaraan WHERE status_kendaraan = 'M'")->fetchColumn();
    $kdnTersedia = max(0, $kdnTotal - $kdnDigunakan - $kdnPerawatan);
} catch (Throwable $e) {
}

// Data driver
$drvTersedia = 0;
$drvTotal = 0;
try {
    $drvTotal = (int) $koneksi->query("SELECT COUNT(*) FROM dt_driver")->fetchColumn();
    $drvTersedia = (int) $koneksi->query("SELECT COUNT(*) FROM dt_driver WHERE status_driver = 'A'")->fetchColumn();
} catch (Throwable $e) {
}

// Notifikasi & Perjalanan
$notifikasiBelumDibaca = 0;
$notifikasiTotal = 0;
try {
    $notifikasiBelumDibaca = (int) $koneksi->query('SELECT COUNT(*) FROM dt_notifikasi WHERE dibaca = 0')->fetchColumn();
    $notifikasiTotal = (int) $koneksi->query('SELECT COUNT(*) FROM dt_notifikasi')->fetchColumn();
} catch (Throwable $e) {
}

$sedangBerjalan = 0;
try {
    // Hanya perjalanan yang benar-benar dibuat Driver dan berstatus
    // BERANGKAT yang masuk Perjalanan Aktif.
    $sedangBerjalan = (int) $koneksi->query(
        "SELECT COUNT(*) FROM dt_perjalanan WHERE status = 'BERANGKAT'"
    )->fetchColumn();
} catch (Throwable $e) {
}

$limit = isset($_GET['limit']) ? (int) $_GET['limit'] : 8;
if ($limit <= 0) {
    $limit = 8;
}

$stmt = $koneksi->prepare(
    "SELECT p.id_peminjaman, p.kd_peminjaman, p.kd_user, p.kd_kendaraan, p.kd_driver,
            p.tanggal_pengajuan, p.jam_pengajuan, p.tanggal_mulai, p.jam_mulai,
            p.tujuan, p.status, p.acc_driver, p.created_at,
            u.nama AS nama_peminjam,
            k.nama AS nama_kendaraan,
            k.plat_no AS plat_nomor,
            COALESCE(j.jenis_kendaraan, k.jenis) AS jenis_kendaraan,
            d.nama AS nama_driver
       FROM dt_peminjaman p
       LEFT JOIN dt_user u ON u.kd_user = p.kd_user
       LEFT JOIN dt_kendaraan k ON k.kd_kendaraan = p.kd_kendaraan
       LEFT JOIN dt_jenis_kendaraan j ON j.kd_jenis_kendaraan = k.jenis
       LEFT JOIN dt_driver d ON d.kd_driver = p.kd_driver
      ORDER BY p.id_peminjaman DESC
      LIMIT ?"
);
$stmt->execute(array($limit));
$rawPinjaman = $stmt->fetchAll(PDO::FETCH_ASSOC);

$peminjamanTerbaru = array();
foreach ($rawPinjaman as $p) {
    $jk = strtolower(trim((string)($p['jenis_kendaraan'] ?? '')));
    $tipe = (str_contains($jk, 'motor') || str_contains($jk, 'k001')) ? 'motor' : 'mobil';

    $st = strtoupper(trim((string)($p['status'] ?? 'P')));
    $statusTeks = match ($st) {
        'D', 'DISETUJUI' => 'disetujui',
        'T', 'DITOLAK' => 'ditolak',
        'S', 'SELESAI' => 'selesai',
        default => 'menunggu',
    };

    $tgl = !empty($p['tanggal_mulai']) ? $p['tanggal_mulai'] : (!empty($p['tanggal_pengajuan']) ? $p['tanggal_pengajuan'] : date('d M Y'));
    $jam = !empty($p['jam_mulai']) ? $p['jam_mulai'] : (!empty($p['jam_pengajuan']) ? $p['jam_pengajuan'] : '');
    $dateTime = trim($tgl . ' ' . $jam);

    $peminjamanTerbaru[] = array(
        'kd_peminjaman' => (string)($p['kd_peminjaman'] ?? ''),
        'vehicleName' => (string)($p['nama_kendaraan'] ?? $p['kd_kendaraan'] ?? 'Kendaraan'),
        'vehicleType' => $tipe,
        'plateNumber' => (string)($p['plat_nomor'] ?? '-'),
        'borrowerName' => (string)($p['nama_peminjam'] ?? $p['kd_user'] ?? 'Peminjam'),
        'dateTime' => $dateTime,
        'destination' => (string)($p['tujuan'] ?? '-'),
        'status' => $statusTeks,
        'driverName' => (string)($p['nama_driver'] ?? '-'),
    );
}

$data = array(
    'statistik' => array(
        'peminjaman_mobil' => $peminjamanMobil,
        'peminjaman_motor' => $peminjamanMotor,
        'menunggu_driver' => $menungguDriver,
        'disetujui_hari_ini' => $disetujuiHariIni,
        'menunggu_bbm' => $menungguBbm,
        'menunggu_daya' => $menungguDaya,
    ),
    'kendaraan' => array(
        'tersedia' => $kdnTersedia,
        'digunakan' => $kdnDigunakan,
        'perawatan' => $kdnPerawatan,
        'total' => $kdnTotal,
    ),
    'driver' => array(
        'tersedia' => $drvTersedia,
        'total' => $drvTotal,
    ),
    'pengajuan' => array(
        'aktif' => $pengajuanAktif,
        'menunggu_persetujuan' => $pengajuanMenunggu,
        'disetujui' => $pengajuanDisetujui,
        'ditolak' => $pengajuanDitolak,
        'menunggu_bbm' => $menungguBbm,
    ),
    'perjalanan' => array(
        'riwayat' => 0,
        'sedang_berjalan' => $sedangBerjalan,
        'total_km' => 0.0,
    ),
    'notifikasi' => array(
        'belum_dibaca' => $notifikasiBelumDibaca,
        'total' => $notifikasiTotal,
    ),
    'peminjaman_terbaru' => $peminjamanTerbaru,
    'daftar_peminjaman' => $rawPinjaman,
);

http_response_code(200);
echo json_encode(
    array('success' => true, 'message' => 'Dashboard admin berhasil dimuat.', 'data' => $data),
    JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES
);
exit;
