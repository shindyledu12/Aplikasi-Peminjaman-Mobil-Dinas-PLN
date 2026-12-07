<?php
/**
 * API riwayat kendaraan (perjalanan, BBM, charging listrik).
 *
 * URL : http://10.4.70.31/flutterpln_api/api/riwayat.php
 * GET : ?jenis=perjalanan&kd_user=USR002  -> riwayat perjalanan user
 * GET : ?jenis=bbm&kd_user=USR002         -> riwayat BBM user
 * GET : ?jenis=listrik&kd_user=USR002     -> riwayat charging listrik user
 *
 * Parameter:
 *   - jenis: 'perjalanan' | 'bbm' | 'listrik' (opsional, default: perjalanan)
 *   - kd_user: filter user (opsional)
 *   - kd_kendaraan: filter kendaraan (opsional)
 *   - limit: batas jumlah data (default 100)
 */

declare(strict_types=1);

require __DIR__ . '/../config/database.php';

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Headers: Content-Type, Accept');
header('Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS');

if (($_SERVER['REQUEST_METHOD'] ?? 'GET') === 'OPTIONS') {
    http_response_code(204);
    exit;
}

function kirim(int $httpCode, array $body): void
{
    http_response_code($httpCode);
    echo json_encode($body, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

function angka(int|float|null $nilai): string
{
    return number_format((float) ($nilai ?? 0), 0, ',', '.');
}

function rupiah(int|float|null $nilai): string
{
    return 'Rp ' . angka($nilai);
}

function waktuIndo(?string $tanggal, ?string $jam = null): string
{
    if ($tanggal === null || $tanggal === '' || str_starts_with($tanggal, '0000')) {
        return '-';
    }

    $waktu = ($jam !== null && $jam !== '' && !str_starts_with($jam, '00:00:00'))
        ? $tanggal . ' ' . $jam
        : $tanggal;

    $ts = strtotime($waktu);
    if ($ts === false) {
        return '-';
    }

    return date('d M Y - H.i', $ts) . ' WIB';
}

function jarak(?float $kmAwal, ?float $kmAkhir, ?float $jarakKm = null): string
{
    if ($kmAwal !== null && $kmAkhir !== null && $kmAkhir >= $kmAwal) {
        $selisih = $kmAkhir - $kmAwal;
        return round($selisih, 1) . ' km';
    }

    if ($jarakKm !== null && $jarakKm > 0) {
        return round($jarakKm, 1) . ' km';
    }

    return '-';
}

function durasi(?string $tglAwal, ?string $jamAwal, ?string $tglAkhir, ?string $jamAkhir): string
{
    if (!$tglAwal || !$tglAkhir || str_starts_with($tglAwal, '0000') || str_starts_with($tglAkhir, '0000')) {
        return '-';
    }

    $waktuAwal = ($jamAwal && !str_starts_with($jamAwal, '00:00:00')) ? "$tglAwal $jamAwal" : $tglAwal;
    $waktuAkhir = ($jamAkhir && !str_starts_with($jamAkhir, '00:00:00')) ? "$tglAkhir $jamAkhir" : $tglAkhir;

    $tsAwal = strtotime($waktuAwal);
    $tsAkhir = strtotime($waktuAkhir);

    if ($tsAwal === false || $tsAkhir === false || $tsAkhir <= $tsAwal) {
        return '-';
    }

    $menit = (int) round(($tsAkhir - $tsAwal) / 60);
    return $menit >= 60
        ? intdiv($menit, 60) . ' jam ' . ($menit % 60) . ' menit'
        : $menit . ' menit';
}

function formatFotoUrl(?string $foto, string $baseUrl): string
{
    $f = trim((string) ($foto ?? ''));
    if ($f === '' || $f === '-' || strtolower($f) === 'null') {
        return '';
    }
    if (str_starts_with($f, 'http://') || str_starts_with($f, 'https://')) {
        return $f;
    }
    $namaBerkas = basename(str_replace('\\', '/', $f));
    return $baseUrl . rawurlencode($namaBerkas);
}

try {
    $koneksi = db();

    $jenis = isset($_GET['jenis']) ? strtolower(trim((string) $_GET['jenis'])) : '';
    $kdKendaraan = isset($_GET['kd_kendaraan']) ? trim((string) $_GET['kd_kendaraan']) : '';
    $kdUser = isset($_GET['kd_user']) ? trim((string) $_GET['kd_user']) : '';
    $limit = max(1, min(200, (int) ($_GET['limit'] ?? 100)));

    $skema = (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off') ? 'https' : 'http';
    $host = $_SERVER['HTTP_HOST'] ?? '10.4.70.31';
    $uploadsUrl = $skema . '://' . $host . '/flutterpln_api/uploads/';

    // 1. Riwayat Perjalanan
    if ($jenis === 'perjalanan' || $jenis === 'trip') {
        $where = [];
        $params = [];

        if ($kdKendaraan !== '') {
            $where[] = 'p.kd_kendaraan = ?';
            $params[] = $kdKendaraan;
        }

        if ($kdUser !== '') {
            $where[] = 'p.kd_user = ?';
            $params[] = $kdUser;
        }

        $whereSql = $where ? 'WHERE ' . implode(' AND ', $where) : '';

        $sql = "SELECT
                    p.kd_peminjaman,
                    p.kd_user,
                    p.kd_kendaraan,
                    p.tanggal_pengajuan,
                    p.jam_pengajuan,
                    p.tanggal_mulai,
                    p.jam_mulai,
                    p.tanggal_selesai,
                    p.jam_selesai,
                    p.lokasi_jemput,
                    p.tujuan,
                    p.jarak_km,
                    p.status,
                    k.nama AS nama_kendaraan,
                    k.plat_no,
                    pr.kd_perjalanan,
                    pr.km_awal,
                    pr.km_akhir,
                    pr.tanggal_berangkat,
                    pr.jam_berangkat,
                    pr.tanggal_kembali,
                    pr.jam_kembali,
                    pr.status AS status_perjalanan,
                    pr.keterangan AS keterangan_perjalanan
                  FROM dt_peminjaman p
                  LEFT JOIN dt_kendaraan k ON k.kd_kendaraan = p.kd_kendaraan
                  LEFT JOIN dt_perjalanan pr ON pr.id_perjalanan = (
                      SELECT x.id_perjalanan FROM dt_perjalanan x
                       WHERE x.kd_peminjaman = p.kd_peminjaman
                       ORDER BY x.id_perjalanan DESC LIMIT 1
                  )
                  $whereSql
                  ORDER BY p.tanggal_pengajuan DESC, p.jam_pengajuan DESC
                  LIMIT $limit";

        $stmt = $koneksi->prepare($sql);
        $stmt->execute($params);
        $rows = $stmt->fetchAll(PDO::FETCH_ASSOC);

        $hasil = [];
        foreach ($rows as $r) {
            $tglBerangkat = $r['tanggal_berangkat'] ?: $r['tanggal_mulai'] ?: $r['tanggal_pengajuan'];
            $jamBerangkat = $r['jam_berangkat'] ?: $r['jam_mulai'] ?: $r['jam_pengajuan'];
            $tglKembali = $r['tanggal_kembali'] ?: $r['tanggal_selesai'];
            $jamKembali = $r['jam_kembali'] ?: $r['jam_selesai'];

            $kmAwalVal = $r['km_awal'] !== null ? (float) $r['km_awal'] : null;
            $kmAkhirVal = $r['km_akhir'] !== null ? (float) $r['km_akhir'] : null;
            $jarakKmVal = $r['jarak_km'] !== null ? (float) $r['jarak_km'] : null;

            $hasil[] = [
                'id' => $r['kd_perjalanan'] ?: $r['kd_peminjaman'],
                'kd_peminjaman' => $r['kd_peminjaman'],
                'kd_perjalanan' => $r['kd_perjalanan'] ?: '',
                'date' => waktuIndo($tglBerangkat, $jamBerangkat),
                'origin' => $r['lokasi_jemput'] ?: 'Kantor PLN',
                'destination' => $r['tujuan'] ?: '-',
                'distanceKm' => jarak($kmAwalVal, $kmAkhirVal, $jarakKmVal),
                'duration' => durasi($tglBerangkat, $jamBerangkat, $tglKembali, $jamKembali),
                'vehicleName' => $r['nama_kendaraan'] ?: ($r['kd_kendaraan'] ?: '-'),
                'plateNumber' => $r['plat_no'] ?: '-',
                'status' => $r['status_perjalanan'] ?: $r['status'] ?: 'menunggu',
                'keterangan' => $r['keterangan_perjalanan'] ?: '',
            ];
        }

        kirim(200, [
            'success' => true,
            'message' => 'Riwayat perjalanan berhasil dimuat.',
            'jenis' => 'perjalanan',
            'data' => $hasil,
            'total' => count($hasil),
        ]);
    }

    // 2. Riwayat BBM
    if ($jenis === 'bbm') {
        $where = [];
        $params = [];

        if ($kdKendaraan !== '') {
            $where[] = 't.kd_kendaraan = ?';
            $params[] = $kdKendaraan;
        }

        if ($kdUser !== '') {
            $where[] = '(t.kd_user = ? OR p.kd_user = ?)';
            $params[] = $kdUser;
            $params[] = $kdUser;
        }

        $whereSql = $where ? 'WHERE ' . implode(' AND ', $where) : '';

        $sql = "SELECT
                    t.kd_transaksi_bbm,
                    t.kd_kendaraan,
                    t.kd_peminjaman,
                    t.kd_driver,
                    t.kd_user,
                    t.kd_bbm,
                    t.km,
                    t.liter,
                    t.indikator,
                    t.rupiah,
                    t.tanggal_bbm,
                    t.jam_bbm,
                    t.Keterangan AS Keterangan,
                    t.status_verifikasi,
                    t.foto_indikator,
                    t.foto_struk,
                    k.nama AS nama_kendaraan,
                    k.plat_no,
                    b.jenis_bbm,
                    b.harga_bbm
                  FROM dt_transaksi_bbm t
                  LEFT JOIN dt_peminjaman p ON p.kd_peminjaman = t.kd_peminjaman
                  LEFT JOIN dt_kendaraan k ON k.kd_kendaraan = t.kd_kendaraan
                  LEFT JOIN dt_bbm b ON b.kd_bbm = t.kd_bbm
                  $whereSql
                  ORDER BY t.tanggal_bbm DESC, t.jam_bbm DESC
                  LIMIT $limit";

        $stmt = $koneksi->prepare($sql);
        $stmt->execute($params);
        $rows = $stmt->fetchAll(PDO::FETCH_ASSOC);

        $hasil = [];
        foreach ($rows as $r) {
            $fotoRaw = $r['foto_struk'] ?: $r['foto_indikator'];
            $fotoUrl = formatFotoUrl($fotoRaw, $uploadsUrl);

            $literVal = (float) ($r['liter'] ?? 0);
            $hargaVal = (float) ($r['harga_bbm'] ?? 0);
            $rupiahVal = (float) ($r['rupiah'] ?? 0);
            $kmVal = (float) ($r['km'] ?? 0);

            $hasil[] = array_merge($r, [
                'id' => $r['kd_transaksi_bbm'],
                'name' => $r['jenis_bbm'] ?: 'BBM',
                'date' => waktuIndo($r['tanggal_bbm'], $r['jam_bbm']),
                'amount' => angka($literVal),
                'unit' => 'L',
                'pricePerUnit' => rupiah($hargaVal),
                'totalCost' => rupiah($rupiahVal),
                'distanceKm' => $kmVal > 0 ? angka($kmVal) . ' km' : '-',
                'vehicleName' => $r['nama_kendaraan'] ?: ($r['kd_kendaraan'] ?: '-'),
                'plateNumber' => $r['plat_no'] ?: '-',
                'location' => $r['Keterangan'] ?: 'SPBU',
                'foto' => $fotoUrl,
            ]);
        }

        kirim(200, [
            'success' => true,
            'message' => 'Riwayat transaksi BBM berhasil dimuat.',
            'jenis' => 'bbm',
            'data' => $hasil,
            'total' => count($hasil),
        ]);
    }

    // 3. Riwayat Listrik
    if ($jenis === 'listrik' || $jenis === 'charging') {
        $where = [];
        $params = [];

        if ($kdKendaraan !== '') {
            $where[] = 't.kd_kendaraan = ?';
            $params[] = $kdKendaraan;
        }

        if ($kdUser !== '') {
            $where[] = '(t.kd_user = ? OR p.kd_user = ?)';
            $params[] = $kdUser;
            $params[] = $kdUser;
        }

        $whereSql = $where ? 'WHERE ' . implode(' AND ', $where) : '';

        $sql = "SELECT
                    t.kd_charging,
                    t.kd_kendaraan,
                    t.kd_peminjaman,
                    t.kd_driver,
                    t.kd_user,
                    t.kd_tarif,
                    t.tanggal_charging,
                    t.jam_charging,
                    t.kwh,
                    t.indikator,
                    t.rupiah,
                    t.keterangan,
                    t.status,
                    t.status_verifikasi,
                    t.foto_indikator,
                    t.foto_struk,
                    k.nama AS nama_kendaraan,
                    k.plat_no,
                    tl.golongan,
                    tl.tarif_per_kwh
                  FROM dt_transaksi_charging t
                  LEFT JOIN dt_peminjaman p ON p.kd_peminjaman = t.kd_peminjaman
                  LEFT JOIN dt_kendaraan k ON k.kd_kendaraan = t.kd_kendaraan
                  LEFT JOIN dt_tarif_listrik tl ON tl.kd_tarif = t.kd_tarif
                  $whereSql
                  ORDER BY t.tanggal_charging DESC, t.jam_charging DESC
                  LIMIT $limit";

        $stmt = $koneksi->prepare($sql);
        $stmt->execute($params);
        $rows = $stmt->fetchAll(PDO::FETCH_ASSOC);

        $hasil = [];
        foreach ($rows as $r) {
            $fotoRaw = $r['foto_struk'] ?: $r['foto_indikator'];
            $fotoUrl = formatFotoUrl($fotoRaw, $uploadsUrl);

            $kwhVal = (float) ($r['kwh'] ?? 0);
            $tarifVal = (float) ($r['tarif_per_kwh'] ?? 0);
            $rupiahVal = (float) ($r['rupiah'] ?? 0);

            $hasil[] = array_merge($r, [
                'id' => $r['kd_charging'],
                'name' => $r['golongan'] ?: 'Daya Listrik',
                'date' => waktuIndo($r['tanggal_charging'], $r['jam_charging']),
                'amount' => angka($kwhVal),
                'unit' => 'kWh',
                'pricePerUnit' => rupiah($tarifVal),
                'totalCost' => rupiah($rupiahVal),
                'distanceKm' => $r['indikator'] !== null ? (string) $r['indikator'] . '%' : '-',
                'vehicleName' => $r['nama_kendaraan'] ?: ($r['kd_kendaraan'] ?: '-'),
                'plateNumber' => $r['plat_no'] ?: '-',
                'location' => $r['keterangan'] ?: 'Stasiun Pengisian Listrik',
                'foto' => $fotoUrl,
            ]);
        }

        kirim(200, [
            'success' => true,
            'message' => 'Riwayat pengisian listrik berhasil dimuat.',
            'jenis' => 'listrik',
            'data' => $hasil,
            'total' => count($hasil),
        ]);
    }

    // 4. Default: Semua Riwayat dalam Map
    $data = [];

    // Pengajuan
    $whereP = ($kdUser !== '') ? "WHERE p.kd_user = ?" : "";
    $paramP = ($kdUser !== '') ? [$kdUser] : [];
    $stmtP = $koneksi->prepare(
        "SELECT
            p.kd_peminjaman,
            p.kd_user,
            p.kd_kendaraan,
            p.kd_driver,
            p.tanggal_pengajuan,
            p.jam_pengajuan,
            p.tujuan,
            p.status,
            p.acc_driver,
            p.created_at
          FROM dt_peminjaman p
          $whereP
          ORDER BY p.created_at DESC
          LIMIT 50"
    );
    $stmtP->execute($paramP);
    $data['pengajuan'] = $stmtP->fetchAll(PDO::FETCH_ASSOC);

    // Transaksi BBM
    $whereB = ($kdUser !== '') ? "WHERE (t.kd_user = ? OR p.kd_user = ?)" : "";
    $paramB = ($kdUser !== '') ? [$kdUser, $kdUser] : [];
    $stmtB = $koneksi->prepare(
        "SELECT
            t.kd_transaksi_bbm,
            t.kd_kendaraan,
            t.kd_peminjaman,
            t.kd_driver,
            t.kd_user,
            t.kd_bbm,
            t.km,
            t.liter,
            t.indikator,
            t.rupiah,
            t.tanggal_bbm,
            t.jam_bbm,
            t.Keterangan AS Keterangan,
            t.status_verifikasi,
            t.foto_indikator,
            t.foto_struk,
            k.nama AS nama_kendaraan,
            k.plat_no,
            b.jenis_bbm,
            b.harga_bbm
          FROM dt_transaksi_bbm t
          LEFT JOIN dt_peminjaman p ON p.kd_peminjaman = t.kd_peminjaman
          LEFT JOIN dt_kendaraan k ON k.kd_kendaraan = t.kd_kendaraan
          LEFT JOIN dt_bbm b ON b.kd_bbm = t.kd_bbm
          $whereB
          ORDER BY t.tanggal_bbm DESC
          LIMIT 50"
    );
    $stmtB->execute($paramB);
    $transaksiBbm = $stmtB->fetchAll(PDO::FETCH_ASSOC);

    $dataBbm = [];
    foreach ($transaksiBbm as $r) {
        $fotoRaw = $r['foto_struk'] ?: $r['foto_indikator'];
        $dataBbm[] = array_merge($r, [
            'id' => $r['kd_transaksi_bbm'],
            'name' => $r['jenis_bbm'] ?: 'BBM',
            'date' => waktuIndo($r['tanggal_bbm'], $r['jam_bbm']),
            'amount' => (string) ($r['liter'] ?? '-'),
            'unit' => 'L',
            'pricePerUnit' => rupiah((float) ($r['harga_bbm'] ?? 0)),
            'totalCost' => rupiah((float) ($r['rupiah'] ?? 0)),
            'distanceKm' => $r['km'] !== null ? angka((float) $r['km']) . ' km' : '-',
            'vehicleName' => $r['nama_kendaraan'] ?: ($r['kd_kendaraan'] ?: '-'),
            'plateNumber' => $r['plat_no'] ?: '-',
            'location' => $r['Keterangan'] ?: 'SPBU',
            'foto' => formatFotoUrl($fotoRaw, $uploadsUrl),
        ]);
    }
    $data['transaksi_bbm'] = $dataBbm;

    // Transaksi Charging
    $whereC = ($kdUser !== '') ? "WHERE (t.kd_user = ? OR p.kd_user = ?)" : "";
    $paramC = ($kdUser !== '') ? [$kdUser, $kdUser] : [];
    $stmtC = $koneksi->prepare(
        "SELECT
            t.kd_charging,
            t.kd_kendaraan,
            t.kd_peminjaman,
            t.kd_driver,
            t.kd_user,
            t.kd_tarif,
            t.tanggal_charging,
            t.jam_charging,
            t.kwh,
            t.indikator,
            t.rupiah,
            t.keterangan,
            t.status,
            t.status_verifikasi,
            t.foto_indikator,
            t.foto_struk,
            k.nama AS nama_kendaraan,
            k.plat_no,
            tl.golongan,
            tl.tarif_per_kwh
          FROM dt_transaksi_charging t
          LEFT JOIN dt_peminjaman p ON p.kd_peminjaman = t.kd_peminjaman
          LEFT JOIN dt_kendaraan k ON k.kd_kendaraan = t.kd_kendaraan
          LEFT JOIN dt_tarif_listrik tl ON tl.kd_tarif = t.kd_tarif
          $whereC
          ORDER BY t.tanggal_charging DESC
          LIMIT 50"
    );
    $stmtC->execute($paramC);
    $transaksiListrik = $stmtC->fetchAll(PDO::FETCH_ASSOC);

    $dataListrik = [];
    foreach ($transaksiListrik as $r) {
        $fotoRaw = $r['foto_struk'] ?: $r['foto_indikator'];
        $dataListrik[] = array_merge($r, [
            'id' => $r['kd_charging'],
            'name' => $r['golongan'] ?: 'Daya Listrik',
            'date' => waktuIndo($r['tanggal_charging'], $r['jam_charging']),
            'amount' => (string) ($r['kwh'] ?? '-'),
            'unit' => 'kWh',
            'pricePerUnit' => rupiah((float) ($r['tarif_per_kwh'] ?? 0)),
            'totalCost' => rupiah((float) ($r['rupiah'] ?? 0)),
            'distanceKm' => $r['indikator'] !== null ? (string) $r['indikator'] . '%' : '-',
            'vehicleName' => $r['nama_kendaraan'] ?: ($r['kd_kendaraan'] ?: '-'),
            'plateNumber' => $r['plat_no'] ?: '-',
            'location' => $r['keterangan'] ?: 'Stasiun Pengisian Listrik',
            'foto' => formatFotoUrl($fotoRaw, $uploadsUrl),
        ]);
    }
    $data['transaksi_listrik'] = $dataListrik;

    kirim(200, [
        'success' => true,
        'message' => 'Daftar riwayat berhasil dimuat.',
        'data' => $data,
    ]);
} catch (Throwable $e) {
    kirim(500, [
        'success' => false,
        'message' => 'Terjadi kesalahan di server: ' . $e->getMessage(),
        'error' => $e->getMessage(),
    ]);
}
