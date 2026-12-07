<?php
/**
 * Endpoint ringkasan Beranda (user).
 *
 *   GET /dashboard.php            -> ringkasan seluruh data
 *   GET /dashboard.php?kd_user=.. -> ringkasan milik satu user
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

function bg_jumlah_kendaraan($koneksi, ?string $jenis = null): array
{
    if ($jenis === null) {
        $stmt = $koneksi->query(
            'SELECT
                SUM(CASE WHEN status_kendaraan = \'A\' THEN 1 ELSE 0 END) AS tersedia,
                SUM(CASE WHEN status_kendaraan IN (\'W\', \'D\', \'P\') THEN 1 ELSE 0 END) AS digunakan,
                SUM(CASE WHEN status_kendaraan = \'M\' THEN 1 ELSE 0 END) AS perawatan,
                COUNT(*) AS total
              FROM dt_kendaraan'
        );
    } else {
        // `dt_kendaraan.jenis` berisi kode jenis (`J001`, `K001`), bukan
        // teks "mobil"/"motor", jadi dicocokkan lewat tabel jenisnya.
        // TRIM + LOWER dipakai karena nama jenis di database ada yang
        // menyimpan spasi di belakang ("Mobil ") dan kapitalisasinya bebas.
        $stmt = $koneksi->prepare(
            'SELECT
                SUM(CASE WHEN status_kendaraan = \'A\' THEN 1 ELSE 0 END) AS tersedia,
                SUM(CASE WHEN status_kendaraan IN (\'W\', \'D\', \'P\') THEN 1 ELSE 0 END) AS digunakan,
                SUM(CASE WHEN status_kendaraan = \'M\' THEN 1 ELSE 0 END) AS perawatan,
                COUNT(*) AS total
              FROM dt_kendaraan k
              JOIN dt_jenis_kendaraan j ON j.kd_jenis_kendaraan = k.jenis
             WHERE LOWER(TRIM(j.jenis_kendaraan)) = ?'
        );
        $stmt->execute(array(strtolower($jenis)));
    }
    $baris = $stmt->fetch(PDO::FETCH_ASSOC);

    return array(
        'tersedia' => (int) ($baris['tersedia'] ?? 0),
        'digunakan' => (int) ($baris['digunakan'] ?? 0),
        'perawatan' => (int) ($baris['perawatan'] ?? 0),
        'total' => (int) ($baris['total'] ?? 0),
    );
}

$kdUser = isset($_GET['kd_user']) ? trim((string) $_GET['kd_user']) : null;

$kendaraan = bg_jumlah_kendaraan($koneksi);
$mobil = bg_jumlah_kendaraan($koneksi, 'mobil');
$motor = bg_jumlah_kendaraan($koneksi, 'motor');

$pengajuan = array('aktif' => 0, 'menunggu_persetujuan' => 0, 'disetujui' => 0, 'ditolak' => 0);
$perjalanan = array('riwayat' => 0, 'sedang_berjalan' => 0, 'total_km' => 0.0);
$notifikasi = array('belum_dibaca' => 0, 'total' => 0);

if ($kdUser === null || $kdUser === '') {
    $stmt = $koneksi->query(
        'SELECT
            COUNT(*) AS aktif,
            SUM(CASE WHEN status = \'P\' THEN 1 ELSE 0 END) AS menunggu_persetujuan,
            SUM(CASE WHEN status = \'D\' THEN 1 ELSE 0 END) AS disetujui,
            SUM(CASE WHEN status = \'T\' THEN 1 ELSE 0 END) AS ditolak
          FROM dt_peminjaman
         WHERE status IN (\'P\', \'D\')'
    );
    $pengajuan = $stmt->fetch(PDO::FETCH_ASSOC);
} else {
    $stmt = $koneksi->prepare(
        'SELECT
            COUNT(*) AS aktif,
            SUM(CASE WHEN status = \'P\' THEN 1 ELSE 0 END) AS menunggu_persetujuan,
            SUM(CASE WHEN status = \'D\' THEN 1 ELSE 0 END) AS disetujui,
            SUM(CASE WHEN status = \'T\' THEN 1 ELSE 0 END) AS ditolak
          FROM dt_peminjaman
         WHERE kd_user = ? AND status IN (\'P\', \'D\')'
    );
    $stmt->execute(array($kdUser));
    $pengajuan = $stmt->fetch(PDO::FETCH_ASSOC);
}

if ($kdUser === null || $kdUser === '') {
    $perjalanan['riwayat'] = (int) $koneksi->query('SELECT COUNT(*) FROM dt_perjalanan')->fetchColumn();
    $perjalanan['sedang_berjalan'] = (int) $koneksi->query(
        'SELECT COUNT(*) FROM dt_perjalanan WHERE status = \'BERANGKAT\''
    )->fetchColumn();
    $perjalanan['total_km'] = (float) $koneksi->query(
        'SELECT COALESCE(SUM(km_akhir - km_awal), 0) FROM dt_perjalanan'
    )->fetchColumn();
} else {
    $stmtPerjalanan = $koneksi->prepare(
        'SELECT
            COUNT(pr.id_perjalanan) AS riwayat,
            SUM(CASE WHEN pr.status = \'BERANGKAT\' THEN 1 ELSE 0 END) AS sedang_berjalan,
            COALESCE(SUM(pr.km_akhir - pr.km_awal), 0) AS total_km
          FROM dt_perjalanan pr
          JOIN dt_peminjaman p ON p.kd_peminjaman = pr.kd_peminjaman
         WHERE p.kd_user = ?'
    );
    $stmtPerjalanan->execute(array($kdUser));
    $barisPerjalanan = $stmtPerjalanan->fetch(PDO::FETCH_ASSOC);
    if ($barisPerjalanan) {
        $perjalanan['riwayat'] = (int) ($barisPerjalanan['riwayat'] ?? 0);
        $perjalanan['sedang_berjalan'] = (int) ($barisPerjalanan['sedang_berjalan'] ?? 0);
        $perjalanan['total_km'] = (float) ($barisPerjalanan['total_km'] ?? 0.0);
    }
}

if ($kdUser !== null && $kdUser !== '') {
    // Placeholder `?` harus dijalankan lewat prepare + execute; `query()`
    // tidak menerima nilai parameter sehingga PDO melempar "No data
    // supplied for parameters" dan seluruh respons jadi halaman galat.
    // `fetchColumn()` juga tanpa argumen — argumennya adalah nomor kolom,
    // bukan nilai parameter.
    $stmtBelumDibaca = $koneksi->prepare(
        'SELECT COUNT(*) FROM dt_notifikasi WHERE kd_user = ? AND dibaca = 0'
    );
    $stmtBelumDibaca->execute(array($kdUser));
    $notifikasi['belum_dibaca'] = (int) $stmtBelumDibaca->fetchColumn();

    $stmtTotalNotif = $koneksi->prepare(
        'SELECT COUNT(*) FROM dt_notifikasi WHERE kd_user = ?'
    );
    $stmtTotalNotif->execute(array($kdUser));
    $notifikasi['total'] = (int) $stmtTotalNotif->fetchColumn();
}

http_response_code(200);
echo json_encode(
    array(
        'success' => true,
        'message' => 'Ringkasan dashboard berhasil dimuat.',
        'data' => array(
            'kendaraan' => array(
                'tersedia' => $kendaraan['tersedia'],
                'digunakan' => $kendaraan['digunakan'],
                'perawatan' => $kendaraan['perawatan'],
                'total' => $kendaraan['total'],
                'mobil' => array(
                    'tersedia' => $mobil['tersedia'],
                    'digunakan' => $mobil['digunakan'],
                    'perawatan' => $mobil['perawatan'],
                    'total' => $mobil['total'],
                ),
                'motor' => array(
                    'tersedia' => $motor['tersedia'],
                    'digunakan' => $motor['digunakan'],
                    'perawatan' => $motor['perawatan'],
                    'total' => $motor['total'],
                ),
            ),
            'pengajuan' => $pengajuan,
            'perjalanan' => $perjalanan,
            'notifikasi' => $notifikasi,
        ),
    ),
    JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES
);
exit;
