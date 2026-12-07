<?php
/**
 * Endpoint transaksi pengisian BBM (dan penutup perjalanan).
 *
 *   POST /transaksi_bbm.php
 *   { "kd_kendaraan": "...", "kd_bbm": "BBM001", "harga_bbm": 150000,
 *     "liter": 10, "km": 250, "tanggal": "2026-10-31", "keterangan": "...",
 *     "foto": "...", "selesai": true, "kd_peminjaman": "...",
 *     "km_awal": 100 }
 *
 * Jika `selesai` true, perjalanan pada `dt_perjalanan` ditutup, peminjaman
 * menjadi selesai, dan kendaraan kembali tersedia.
 */

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Accept');

if (isset($_SERVER['REQUEST_METHOD']) && $_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(204);
    exit;
}

// Endpoint ini menulis baris transaksi, jadi hanya POST yang diproses —
// sama seperti `transaksi_listrik.php`. Aplikasi selalu memakai POST,
// sehingga GET cukup dibalas 405, bukan "Transaksi BBM berhasil disimpan"
// yang seolah-olah ada data tersimpan.
if (($_SERVER['REQUEST_METHOD'] ?? 'GET') !== 'POST') {
    http_response_code(405);
    header('Allow: POST, OPTIONS');
    echo json_encode(
        array(
            'success' => false,
            'message' => 'Transaksi BBM hanya menerima POST.',
        ),
        JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES
    );
    exit;
}

require __DIR__ . '/../config/database.php';
$koneksi = db();

function transaksi_balasan(bool $sukses, string $pesan, array $data = null): void
{
    http_response_code($sukses ? 200 : 400);
    $balasan = array('success' => $sukses, 'message' => $pesan);
    if ($data !== null) {
        $balasan['data'] = $data;
        foreach ($data as $kunci => $nilai) {
            $balasan[$kunci] = $nilai;
        }
    }
    echo json_encode($balasan, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

$body = $_POST;
if (str_contains($_SERVER['CONTENT_TYPE'] ?? '', 'application/json')) {
    $raw = file_get_contents('php://input');
    $decoded = json_decode($raw, true);
    if (is_array($decoded)) {
        $body = $decoded;
    }
}

$selesai = isset($body['selesai']) && filter_var($body['selesai'], FILTER_VALIDATE_BOOLEAN);
$kdKendaraan = isset($body['kd_kendaraan']) ? trim((string) $body['kd_kendaraan']) : '';
$kdPeminjaman = (isset($body['kd_peminjaman']) && trim((string) $body['kd_peminjaman']) !== '')
    ? trim((string) $body['kd_peminjaman'])
    : null;
$kdDriver = (isset($body['kd_driver']) && trim((string) $body['kd_driver']) !== '')
    ? trim((string) $body['kd_driver'])
    : null;
$km = isset($body['km']) ? (int) $body['km'] : 0;
$kmAwal = (isset($body['km_awal']) && (int) $body['km_awal'] > 0) ? (int) $body['km_awal'] : null;

if ($kdPeminjaman !== null) {
    $stmtCek = $koneksi->prepare(
        "SELECT p.kd_peminjaman, p.kd_driver, COALESCE(j.jenis_kendaraan, k.jenis, '') AS jenis_kendaraan
           FROM dt_peminjaman p
           LEFT JOIN dt_kendaraan k ON p.kd_kendaraan = k.kd_kendaraan
           LEFT JOIN dt_jenis_kendaraan j ON j.kd_jenis_kendaraan = k.jenis
          WHERE p.kd_peminjaman = ? LIMIT 1"
    );
    $stmtCek->execute(array($kdPeminjaman));
    $pRow = $stmtCek->fetch(PDO::FETCH_ASSOC);
    if ($pRow) {
        $jk = strtolower(trim((string) ($pRow['jenis_kendaraan'] ?? '')));
        $isMotor = strpos($jk, 'motor') !== false || strpos($jk, 'k001') !== false;
        if (!$isMotor && empty($kdDriver)) {
            transaksi_balasan(false, 'Pencatatan BBM mobil merupakan tanggung jawab driver, bukan peminjam.');
        }
    }
}

$trip = null;
if ($kdPeminjaman !== null) {
    $stmt = $koneksi->prepare(
        'SELECT * FROM dt_perjalanan WHERE kd_peminjaman = ? ORDER BY id_perjalanan DESC LIMIT 1'
    );
    $stmt->execute(array($kdPeminjaman));
    $trip = $stmt->fetch(PDO::FETCH_ASSOC);
} elseif ($kdKendaraan !== '') {
    $stmt = $koneksi->prepare(
        "SELECT * FROM dt_perjalanan WHERE kd_kendaraan = ? AND status = 'BERANGKAT' ORDER BY created_at DESC LIMIT 1"
    );
    $stmt->execute(array($kdKendaraan));
    $trip = $stmt->fetch(PDO::FETCH_ASSOC);
}

$kdPerjalanan = null;
$selesaiBerjalan = false;
if ($selesai && $trip !== false && $trip !== null) {
    $selesaiBerjalan = true;
    $koneksi->prepare(
        'UPDATE dt_perjalanan SET status = \'S\', tanggal_kembali = CURDATE(), jam_kembali = TIME(NOW()), km_akhir = COALESCE(?, km_akhir) WHERE kd_perjalanan = ?'
    )->execute(array($km, $trip['kd_perjalanan']));
    if ($kdPeminjaman !== null) {
        $koneksi->prepare('UPDATE dt_peminjaman SET status = \'S\' WHERE kd_peminjaman = ?')
            ->execute(array($kdPeminjaman));
    }
    if ($kdKendaraan !== '') {
        $koneksi->prepare('UPDATE dt_kendaraan SET status_kendaraan = \'A\' WHERE kd_kendaraan = ?')
            ->execute(array($kdKendaraan));
    }
}

$kdTransaksi = '-';
$jenisBbm = '';
$kdBbm = isset($body['kd_bbm']) ? trim((string) $body['kd_bbm']) : '';
$hargaBbm = isset($body['harga_bbm']) ? (float) $body['harga_bbm'] : 0;
$liter = isset($body['liter']) ? (int) $body['liter'] : 0;
$total = (int) round($hargaBbm * max(0, $liter));
$tanggalBbm = isset($body['tanggal']) ? substr((string) $body['tanggal'], 0, 10) : date('Y-m-d');
$fotoBerkas = (isset($body['foto']) && trim((string) $body['foto']) !== '') ? trim((string) $body['foto']) : null;

if ($kdBbm !== '') {
    $kdTransaksi = 'TRX' . date('YmdHis');
    $koneksi->prepare(
        'INSERT INTO dt_transaksi_bbm
            (kd_transaksi_bbm, kd_kendaraan, kd_peminjaman, kd_driver, kd_user, kd_bbm, km, liter, indikator, rupiah, tanggal_bbm, jam_bbm, `Keterangan`, status, foto_indikator, foto_struk, status_verifikasi)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, NULL, ?, ?, TIME(NOW()), ?, ?, ?, ?, ?)'
    )->execute(array(
        $kdTransaksi,
        $kdKendaraan,
        $kdPeminjaman,
        $kdDriver,
        (isset($body['kd_user']) ? (string) $body['kd_user'] : ''),
        $kdBbm,
        $km,
        $liter,
        $total,
        $tanggalBbm,
        (isset($body['keterangan']) ? (string) $body['keterangan'] : ''),
        isset($body['status']) ? (string) $body['status'] : 'P',
        $fotoBerkas,
        $fotoBerkas,
        'Menunggu',
    ));
}

$stmtKendaraan = $koneksi->prepare('SELECT status_kendaraan FROM dt_kendaraan WHERE kd_kendaraan = ? LIMIT 1');
$stmtKendaraan->execute(array($kdKendaraan));
$kendaraan = $stmtKendaraan->fetch(PDO::FETCH_ASSOC);

$payload = array(
    'kd_transaksi_bbm' => $kdTransaksi,
    'jenis_bbm' => $jenisBbm,
    'harga_per_liter' => (int) $hargaBbm,
    'total' => (int) $total,
    'perjalanan' => array(
        'selesai' => $selesaiBerjalan,
        'kd_perjalanan' => $kdPerjalanan,
    ),
    'peminjaman' => $selesaiBerjalan ? 'S' : null,
    'kendaraan_status' => $kendaraan !== false ? (string) $kendaraan['status_kendaraan'] : 'A',
);

transaksi_balasan(true, $selesaiBerjalan ? 'Perjalanan berhasil diselesaikan.' : 'Transaksi BBM berhasil disimpan.', $payload);
