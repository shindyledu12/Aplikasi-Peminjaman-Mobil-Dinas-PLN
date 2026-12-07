<?php
/**
 * Endpoint transaksi pengisian Daya Listrik (dan penutup perjalanan).
 *
 *   POST /transaksi_listrik.php
 *   { "kd_kendaraan": "...", "kd_tarif": "TARIF001", "kwh": 22.5,
 *     "km_akhir": 250, "tanggal": "2026-10-31", "foto": "...",
 *     "keterangan": "...", "selesai": true, "kd_peminjaman": "...",
 *     "km_awal": 100 }
 */

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Accept');

if (isset($_SERVER['REQUEST_METHOD']) && $_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(204);
    exit;
}

// Endpoint ini menulis baris transaksi, jadi hanya POST yang diproses.
// Tanpa pembatasan ini permintaan GET (prefetch, penjelajah, uji coba)
// ikut membuat transaksi kosong — aplikasi selalu memakai POST.
if (($_SERVER['REQUEST_METHOD'] ?? 'GET') !== 'POST') {
    http_response_code(405);
    header('Allow: POST, OPTIONS');
    echo json_encode(
        array(
            'success' => false,
            'message' => 'Transaksi daya listrik hanya menerima POST.',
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
$km = isset($body['km_akhir']) ? (int) $body['km_akhir'] : 0;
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
            transaksi_balasan(false, 'Pencatatan daya listrik mobil merupakan tanggung jawab driver, bukan peminjam.');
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

$kdTarif = isset($body['kd_tarif']) ? trim((string) $body['kd_tarif']) : '';
$kwh = isset($body['kwh']) ? (float) $body['kwh'] : 0;
$tanggalCharging = isset($body['tanggal']) ? substr((string) $body['tanggal'], 0, 10) : date('Y-m-d');
$fotoBerkas = (isset($body['foto']) && trim((string) $body['foto']) !== '') ? trim((string) $body['foto']) : null;

$golongan = '';
$tarifPerKwh = 0;
if ($kdTarif !== '') {
    $stmtTarif = $koneksi->prepare(
        'SELECT kd_tarif, golongan, tarif_per_kwh FROM dt_tarif_listrik WHERE kd_tarif = ? LIMIT 1'
    );
    $stmtTarif->execute(array($kdTarif));
    $tarif = $stmtTarif->fetch(PDO::FETCH_ASSOC);
    if ($tarif !== false) {
        $golongan = (string) ($tarif['golongan'] ?? '');
        $tarifPerKwh = (float) ($tarif['tarif_per_kwh'] ?? 0);
    }
}

$kdCharging = 'CHG' . date('YmdHis');
$total = (int) round($tarifPerKwh * max(0, $kwh));

$koneksi->prepare(
    'INSERT INTO dt_transaksi_charging
        (kd_charging, kd_kendaraan, kd_peminjaman, kd_driver, kd_user, kd_tarif, tanggal_charging, jam_charging, kwh, indikator, rupiah, keterangan, status, foto_indikator, foto_struk, created_at)
     VALUES (?, ?, ?, NULL, ?, ?, ?, TIME(NOW()), ?, NULL, ?, ?, ?, ?, ?, NOW())'
)->execute(array(
    $kdCharging,
    $kdKendaraan,
    $kdPeminjaman,
    (isset($body['kd_user']) ? (string) $body['kd_user'] : ''),
    $kdTarif,
    // Urutan ini harus persis mengikuti kolom pada VALUES. `tanggal_charging`
    // sempat hilang sehingga jumlah nilai (11) kurang dari placeholder (12)
    // dan setiap penyimpanan gagal dengan "Invalid parameter number".
    $tanggalCharging,
    $kwh,
    $total,
    (isset($body['keterangan']) ? (string) $body['keterangan'] : ''),
    isset($body['status']) ? (string) $body['status'] : 'P',
    $fotoBerkas,
    $fotoBerkas,
));

$stmtKendaraan = $koneksi->prepare('SELECT status_kendaraan FROM dt_kendaraan WHERE kd_kendaraan = ? LIMIT 1');
$stmtKendaraan->execute(array($kdKendaraan));
$kendaraan = $stmtKendaraan->fetch(PDO::FETCH_ASSOC);

$payload = array(
    'kd_charging' => $kdCharging,
    'golongan' => $golongan,
    'tarif_per_kwh' => (int) $tarifPerKwh,
    'total' => (int) $total,
    'perjalanan' => array(
        'selesai' => $selesaiBerjalan,
        'kd_perjalanan' => $kdPerjalanan,
    ),
    'peminjaman' => $selesaiBerjalan ? 'S' : null,
    'kendaraan_status' => $kendaraan !== false ? (string) $kendaraan['status_kendaraan'] : 'A',
);

transaksi_balasan(true, $selesaiBerjalan ? 'Perjalanan berhasil diselesaikan.' : 'Transaksi daya listrik berhasil disimpan.', $payload);
