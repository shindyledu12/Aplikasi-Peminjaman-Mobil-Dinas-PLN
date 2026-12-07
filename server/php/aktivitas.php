<?php
/**
 * Endpoint aktivitas terakhir (gabungan peminjaman, BBM, dan charging).
 *
 *   GET /aktivitas.php?kd_user=USR001&limit=500 -> daftar ber-group per tanggal
 */

declare(strict_types=1);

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
$limit = isset($_GET['limit']) ? (int) $_GET['limit'] : 500;
if ($limit <= 0) {
    $limit = 500;
}

$bulanSingkat = array(
    'jan' => 'Jan', 'feb' => 'Feb', 'mar' => 'Mar', 'apr' => 'Apr', 'may' => 'May', 'jun' => 'Jun',
    'jul' => 'Jul', 'aug' => 'Aug', 'sep' => 'Sep', 'okt' => 'Oct', 'nov' => 'Nov', 'des' => 'Dec',
);

function aktivitas_teks_status(string $status, ?string $statusPerjalanan = null): string
{
    $sp = strtolower(trim((string) $statusPerjalanan));
    if ($sp === 'selesai' || $sp === 's') {
        return 'Selesai';
    }
    if ($sp === 'berangkat' || $sp === 'berjalan' || $sp === 'running') {
        return 'Dalam Perjalanan';
    }

    $nilai = strtolower(trim($status));
    if ($nilai === 'selesai' || $nilai === 's') {
        return 'Selesai';
    }
    if ($nilai === 'dalam perjalanan' || $nilai === 'berjalan' || $nilai === 'berangkat') {
        return 'Dalam Perjalanan';
    }
    if ($nilai === 'disetujui' || $nilai === 'd') {
        return 'Disetujui';
    }
    if ($nilai === 'ditolak' || $nilai === 't' || $nilai === 'r') {
        return 'Ditolak';
    }
    if ($nilai === 'antrean') {
        return 'Antrean';
    }
    return 'Menunggu';
}

function aktivitas_tanggal_jam(string $tanggal, string $jam): string
{
    $bagianTanggal = substr($tanggal ?? '', 0, 10);
    if ($bagianTanggal === '' || str_starts_with($bagianTanggal, '0000')) {
        $bagianTanggal = date('Y-m-d');
    }
    $bagianJam = isset($jam) && trim($jam) !== '' && !str_starts_with($jam, '00:00:00') ? substr((string) $jam, 0, 5) : '00:00';
    $pecah = explode('-', $bagianTanggal);
    $hari = isset($pecah[2]) ? (int) $pecah[2] : (int) date('j');
    $bulan = isset($pecah[1]) ? strtolower($pecah[1]) : date('n');
    $tahun = isset($pecah[0]) ? (int) $pecah[0] : (int) date('Y');
    global $bulanSingkat;
    $singkatanBulan = isset($bulanSingkat[$bulan]) ? $bulanSingkat[$bulan] : date('M', strtotime($bagianTanggal));

    return sprintf('%d %s %d, %s', $hari, $singkatanBulan, $tahun, $bagianJam);
}

$aktivitas = array();

// 1. Peminjaman
$sqlPeminjaman = 'SELECT p.kd_peminjaman, p.kd_user, p.kd_kendaraan, p.kd_driver, p.tujuan, p.status, p.catatan, p.tanggal_pengajuan, p.jam_pengajuan, p.jumlah_penumpang, p.keperluan,
                         k.nama AS kendaraan_nama, k.plat_no, jk.jenis_kendaraan AS kendaraan_jenis,
                         pr.status AS status_perjalanan, pr.tanggal_kembali
                    FROM dt_peminjaman p
                    LEFT JOIN dt_kendaraan k ON k.kd_kendaraan = p.kd_kendaraan
                    LEFT JOIN dt_jenis_kendaraan jk ON jk.kd_jenis_kendaraan = k.jenis
                    LEFT JOIN dt_perjalanan pr ON pr.id_perjalanan = (
                        SELECT x.id_perjalanan FROM dt_perjalanan x
                         WHERE x.kd_peminjaman = p.kd_peminjaman
                         ORDER BY x.id_perjalanan DESC LIMIT 1
                    )';

$paramPeminjaman = array();
if ($kdUser !== '') {
    $sqlPeminjaman .= ' WHERE p.kd_user = ?';
    $paramPeminjaman[] = $kdUser;
}
$sqlPeminjaman .= " ORDER BY CASE WHEN UPPER(p.status) IN ('P', 'D') AND (pr.status IS NULL OR UPPER(pr.status) NOT IN ('SELESAI', 'S')) THEN 0 ELSE 1 END ASC, p.created_at DESC LIMIT " . (int) $limit;

$stmtPeminjaman = $koneksi->prepare($sqlPeminjaman);
$stmtPeminjaman->execute($paramPeminjaman);

foreach ($stmtPeminjaman->fetchAll(PDO::FETCH_ASSOC) as $p) {
    $jenisKendaraan = strtolower((string) ($p['kendaraan_jenis'] ?? ''));
    $statusPerjalanan = $p['status_perjalanan'] ?? null;
    $statusTeks = aktivitas_teks_status((string) ($p['status'] ?? ''), $statusPerjalanan);
    $catatan = trim((string) ($p['catatan'] ?? ''));
    $detailPeminjaman = (string) ($p['tujuan'] ?? '');
    if ($statusTeks === 'Ditolak' && $catatan !== '') {
        $detailPeminjaman = $detailPeminjaman !== '' ? ($detailPeminjaman . ' • ' . $catatan) : $catatan;
    }
    $aktivitas[] = array(
        'id' => (string) ($p['kd_peminjaman'] ?? ''),
        'kind' => 'peminjaman',
        'vehicleName' => (string) ($p['kendaraan_nama'] ?: ($p['kd_kendaraan'] ?: '-')),
        'plateNumber' => (string) ($p['plat_no'] ?: '-'),
        'type' => (strpos($jenisKendaraan, 'motor') !== false) ? 'motor' : 'mobil',
        'destination' => (string) ($p['tujuan'] ?: '-'),
        'dateTime' => aktivitas_tanggal_jam((string) ($p['tanggal_pengajuan'] ?? ''), (string) ($p['jam_pengajuan'] ?? '')),
        'status' => $statusTeks,
        'detail' => $detailPeminjaman,
        'catatan' => $catatan !== '' ? $catatan : null,
        'kdKendaraan' => (string) ($p['kd_kendaraan'] ?? ''),
    );
}

// 2. Transaksi BBM
$whereBbm = '';
$paramBbm = array();
if ($kdUser !== '') {
    $whereBbm = 'WHERE (t.kd_user = ? OR p.kd_user = ?)';
    $paramBbm = array($kdUser, $kdUser);
}

$sqlBbm = "SELECT t.kd_transaksi_bbm, t.kd_kendaraan, t.kd_peminjaman, t.kd_driver, t.kd_user, t.kd_bbm,
                  b.jenis_bbm AS jenis_bbm, t.liter, t.rupiah, t.tanggal_bbm, t.jam_bbm, t.status_verifikasi,
                  t.keterangan, k.nama AS kendaraan_nama, k.plat_no, jk.jenis_kendaraan AS kendaraan_jenis
             FROM dt_transaksi_bbm t
             LEFT JOIN dt_peminjaman p ON p.kd_peminjaman = t.kd_peminjaman
             LEFT JOIN dt_bbm b ON b.kd_bbm = t.kd_bbm
             LEFT JOIN dt_kendaraan k ON k.kd_kendaraan = t.kd_kendaraan
             LEFT JOIN dt_jenis_kendaraan jk ON jk.kd_jenis_kendaraan = k.jenis
             $whereBbm
             ORDER BY t.tanggal_bbm DESC, t.jam_bbm DESC
             LIMIT " . (int) $limit;

$stmtBbm = $koneksi->prepare($sqlBbm);
$stmtBbm->execute($paramBbm);

foreach ($stmtBbm->fetchAll(PDO::FETCH_ASSOC) as $t) {
    $detail = 'Pengisian ' . (string) ($t['jenis_bbm'] ?: 'BBM') . ' ' . (int) ($t['liter'] ?? 0) . ' L (Rp' . number_format((float) ($t['rupiah'] ?? 0), 0, ',', '.') . ')';
    $jenisKendaraan = strtolower((string) ($t['kendaraan_jenis'] ?? ''));
    $aktivitas[] = array(
        'id' => (string) ($t['kd_transaksi_bbm'] ?? ''),
        'kind' => 'bbm',
        'vehicleName' => (string) ($t['kendaraan_nama'] ?: ($t['kd_kendaraan'] ?: '-')),
        'plateNumber' => (string) ($t['plat_no'] ?: '-'),
        'type' => (strpos($jenisKendaraan, 'motor') !== false) ? 'motor' : 'mobil',
        'destination' => (string) ($t['keterangan'] ?: '-'),
        'dateTime' => aktivitas_tanggal_jam((string) ($t['tanggal_bbm'] ?? ''), (string) ($t['jam_bbm'] ?? '')),
        'status' => aktivitas_teks_status((string) ($t['status_verifikasi'] ?? 'Selesai')),
        'detail' => $detail,
        'kdKendaraan' => (string) ($t['kd_kendaraan'] ?? ''),
    );
}

// 3. Transaksi Charging Listrik
$whereChg = '';
$paramChg = array();
if ($kdUser !== '') {
    $whereChg = 'WHERE (t.kd_user = ? OR p.kd_user = ?)';
    $paramChg = array($kdUser, $kdUser);
}

$sqlCharging = "SELECT t.kd_charging, t.kd_kendaraan, t.kd_peminjaman, t.kd_driver, t.kd_user, t.kd_tarif,
                       g.golongan, t.kwh, t.rupiah, t.tanggal_charging, t.jam_charging, t.status,
                       t.keterangan, k.nama AS kendaraan_nama, k.plat_no, jk.jenis_kendaraan AS kendaraan_jenis
                  FROM dt_transaksi_charging t
                  LEFT JOIN dt_peminjaman p ON p.kd_peminjaman = t.kd_peminjaman
                  LEFT JOIN dt_tarif_listrik g ON g.kd_tarif = t.kd_tarif
                  LEFT JOIN dt_kendaraan k ON k.kd_kendaraan = t.kd_kendaraan
                  LEFT JOIN dt_jenis_kendaraan jk ON jk.kd_jenis_kendaraan = k.jenis
                  $whereChg
                  ORDER BY t.tanggal_charging DESC, t.jam_charging DESC
                  LIMIT " . (int) $limit;

$stmtCharging = $koneksi->prepare($sqlCharging);
$stmtCharging->execute($paramChg);

foreach ($stmtCharging->fetchAll(PDO::FETCH_ASSOC) as $t) {
    $detail = 'Pengisian daya listrik ' . (float) ($t['kwh'] ?? 0) . ' kWh (Rp' . number_format((float) ($t['rupiah'] ?? 0), 0, ',', '.') . ')';
    $jenisKendaraan = strtolower((string) ($t['kendaraan_jenis'] ?? ''));
    $aktivitas[] = array(
        'id' => (string) ($t['kd_charging'] ?? ''),
        'kind' => 'listrik',
        'vehicleName' => (string) ($t['kendaraan_nama'] ?: ($t['kd_kendaraan'] ?: '-')),
        'plateNumber' => (string) ($t['plat_no'] ?: '-'),
        'type' => (strpos($jenisKendaraan, 'motor') !== false) ? 'motor' : 'mobil',
        'destination' => (string) ($t['keterangan'] ?: '-'),
        'dateTime' => aktivitas_tanggal_jam((string) ($t['tanggal_charging'] ?? ''), (string) ($t['jam_charging'] ?? '')),
        'status' => aktivitas_teks_status((string) ($t['status'] ?? 'Selesai')),
        'detail' => $detail,
        'kdKendaraan' => (string) ($t['kd_kendaraan'] ?? ''),
    );
}

$grup = array();
foreach ($aktivitas as $a) {
    $koma = strpos($a['dateTime'], ',');
    $kunciTanggal = trim($koma === false ? $a['dateTime'] : substr($a['dateTime'], 0, $koma));
    if ($kunciTanggal === '') {
        continue;
    }
    $grup[$kunciTanggal][] = $a;
}

$isAktivitasAktif = function (array $item): bool {
    $s = strtolower(trim((string) ($item['status'] ?? '')));
    return !in_array($s, ['selesai', 'ditolak', 's', 't', 'r'], true);
};

$grupPunyaAktif = function (array $items) use ($isAktivitasAktif): bool {
    foreach ($items as $item) {
        if ($isAktivitasAktif($item)) {
            return true;
        }
    }
    return false;
};

$kunciUrut = array_keys($grup);
usort($kunciUrut, function ($a, $b) use ($grup, $grupPunyaAktif) {
    $aAktif = $grupPunyaAktif($grup[$a]);
    $bAktif = $grupPunyaAktif($grup[$b]);
    if ($aAktif !== $bAktif) {
        return $aAktif ? -1 : 1;
    }
    return strtotime($b) <=> strtotime($a);
});

$hariIndonesia = array('Minggu', 'Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu');
$daftarGrup = array();

foreach ($kunciUrut as $kunci) {
    $items = $grup[$kunci];
    usort($items, function ($a, $b) use ($isAktivitasAktif) {
        $aAktif = $isAktivitasAktif($a);
        $bAktif = $isAktivitasAktif($b);
        if ($aAktif !== $bAktif) {
            return $aAktif ? -1 : 1;
        }
        return strcmp($b['dateTime'], $a['dateTime']);
    });

    $waktu = strtotime($kunci);
    $judul = date('Y-m-d', $waktu) === date('Y-m-d')
        ? 'Hari ini, ' . date('d M Y', $waktu)
        : $hariIndonesia[(int) date('w', $waktu)] . ', ' . date('d M Y', $waktu);

    $daftarGrup[] = array(
        'title' => $judul,
        'items' => array_values($items),
    );
}

http_response_code(200);
echo json_encode(
    array(
        'success' => true,
        'message' => 'Aktivitas berhasil dimuat.',
        'data' => $daftarGrup,
        'total' => count($aktivitas),
    ),
    JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES
);
exit;
