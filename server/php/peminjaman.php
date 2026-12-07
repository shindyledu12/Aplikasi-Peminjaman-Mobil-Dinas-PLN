<?php
/**
 * API peminjaman kendaraan.
 *
 * URL : http://localhost/flutterpln_api/api/peminjaman.php
 *
 * GET  : ?kd_user=USR002       -> pengajuan milik seorang user
 * GET  : ?kd_peminjaman=PJM001 -> satu pengajuan
 * GET  : ?status=P             -> filter status (P/D/S/T)
 * POST : buat pengajuan baru (status otomatis 'P')
 * PUT  : ubah status / tentukan driver  { "kd_peminjaman": "...", "action": "approve|reject|complete|driver", ... }
 *
 * Kolom status mengikuti ref_status grup 'transaksi':
 *   P = Pengajuan, D = Disetujui, S = Selesai, T = Ditolak
 */

declare(strict_types=1);

require __DIR__ . '/../config/database.php';

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Headers: Content-Type');
header('Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS');

if (($_SERVER['REQUEST_METHOD'] ?? 'GET') === 'OPTIONS') {
    http_response_code(204);
    exit;
}

function kirim(int $httpCode, array $body): void
{
    http_response_code($httpCode);
    echo json_encode($body, JSON_UNESCAPED_UNICODE | JSON_PRETTY_PRINT);
    exit;
}

function ambilInput(): array
{
    $input = $_POST;

    if (str_contains($_SERVER['CONTENT_TYPE'] ?? '', 'application/json')) {
        $raw = file_get_contents('php://input');
        if ($raw !== false && $raw !== '') {
            $decoded = json_decode($raw, true);
            if (is_array($decoded)) {
                $input = $decoded;
            }
        }
    }

    return $input + $_GET;
}

/** "2026-09-14" -> "14 Sep 2026" */
function tanggalIndo(?string $tanggal): string
{
    if ($tanggal === null || $tanggal === '' || str_starts_with($tanggal, '0000')) {
        return '-';
    }

    $ts = strtotime($tanggal);

    return $ts === false ? '-' : date('d M Y', $ts);
}

/** "08:00:00" -> "08:00" */
function jamSingkat(?string $jam): string
{
    return ($jam !== null && strlen($jam) >= 5) ? substr($jam, 0, 5) : '-';
}

/**
 * Jenis kendaraan dari nama jenisnya ("Mobil ", "Motor") atau, bila tabel
 * jenis tidak ikut terbaca, dari kode jenisnya (`J001` mobil, `K001` motor).
 *
 * Hasilnya selalu "mobil" atau "motor" — bentuk yang dipakai field
 * `vehicleType` dan pemeriksaan "mobil wajib driver".
 *
 * Fungsi ini wajib ada: tanpanya setiap GET/PUT `peminjaman.php` melempar
 * "Call to undefined function tipeKendaraan()" dan berakhir HTTP 500,
 * sehingga daftar peminjaman di aplikasi tidak pernah termuat.
 */
if (!function_exists('tipeKendaraan')) {
function tipeKendaraan(mixed $jenis): string
{
    $teks = strtolower(trim((string) ($jenis ?? '')));

    if (str_contains($teks, 'motor')) {
        return 'motor';
    }

    // Kode jenis `K001` (motor). Sisanya wajib angka supaya nama kendaraan
    // yang diawali huruf K tidak salah terbaca sebagai motor.
    if (preg_match('/^k\d+$/', $teks) === 1) {
        return 'motor';
    }

    return 'mobil';
}
}

function statusPeminjaman(?string $kode): string
{
    return match (strtoupper((string) $kode)) {
        'D'       => 'disetujui',
        'S'       => 'selesai',
        'T'       => 'ditolak',
        default   => 'menunggu',
    };
}

/**
 * Nama driver yang tersimpan pada sebuah peminjaman.
 *
 * Mengembalikan string kosong kalau peminjaman tidak punya driver, jadi
 * teks notifikasi bisa langsung disusun tanpa cek dua kali.
 */
function driverTersimpan(array $data): string
{
    $kdDriver = trim((string) ($data['kd_driver'] ?? ''));

    if ($kdDriver === '') {
        return '';
    }

    $stmt = db()->prepare('SELECT nama FROM dt_driver WHERE kd_driver = ?');
    $stmt->execute([$kdDriver]);
    $nama = $stmt->fetchColumn();

    return $nama === false ? '' : (string) $nama;
}

/**
 * Membaca nilai koordinat dari input, atau null bila tidak valid.
 *
 * Hanya angka di dalam rentang yang diterima; nilai kosong, teks, atau
 * di luar rentang dianggap tidak ada (null) supaya peta tidak pernah
 * menerima titik yang mustahil.
 */
function koordinat($nilai, float $batasMin, float $batasMax): ?float
{
    if ($nilai === null || $nilai === '') {
        return null;
    }
    if (!is_numeric($nilai)) {
        return null;
    }

    $angka = (float) $nilai;

    return ($angka < $batasMin || $angka > $batasMax) ? null : $angka;
}

/** Membuat nomor peminjaman berikutnya, mis. PJM202609140001. */
function nomorBerikutnya(): string
{
    $prefix = 'PJM' . date('Ymd');

    $stmt = db()->prepare(
        'SELECT COUNT(*) FROM dt_peminjaman WHERE kd_peminjaman LIKE ?'
    );
    $stmt->execute([$prefix . '%']);

    return $prefix . str_pad(
        (string) ((int) $stmt->fetchColumn() + 1),
        4,
        '0',
        STR_PAD_LEFT
    );
}


/**
 * Kirim notifikasi ke satu user (kd_user).
 *
 * Kegagalan INSERT tidak membatalkan aksi utama -- exception ditelan.
 */
if (!function_exists('kirimNotifikasi')) {
function kirimNotifikasi(
    string $kdUser,
    string $judul,
    string $pesan,
    string $tipe,
    string $kdPeminjaman
): void {
    try {
        $kd = 'NOT' . date('YmdHis') . substr(md5(uniqid('', true)), 0, 6);
        $stmt = db()->prepare(
            "INSERT INTO dt_notifikasi
                 (kd_notifikasi, kd_user, kd_peminjaman, judul, pesan, tipe, dibaca)
             VALUES (?, ?, ?, ?, ?, ?, 0)"
        );
        $stmt->execute([$kd, $kdUser, $kdPeminjaman, $judul, $pesan, strtoupper($tipe)]);
    } catch (\Throwable $ignored) {
        // Notifikasi gagal tidak boleh membatalkan aksi utama.
    }
}
}

/**
 * Kirim notifikasi ke akun Admin.
 *
 * Mencari user dengan role='admin'; fallback ke USR001 bila kolom tidak ada.
 */
if (!function_exists('kirimNotifikasiKeAdmin')) {
function kirimNotifikasiKeAdmin(
    string $judul,
    string $pesan,
    string $tipe,
    string $kdPeminjaman
): void {
    try {
        $adminIds = [];
        try {
            $rows = db()->query("SELECT kd_user FROM dt_user WHERE role = 'admin'");
            if ($rows !== false) {
                foreach ($rows->fetchAll() as $row) {
                    $adminIds[] = $row['kd_user'];
                }
            }
        } catch (\Throwable $e2) {}
        if (empty($adminIds)) {
            $adminIds = ['USR001'];
        }
        foreach ($adminIds as $kdUser) {
            kirimNotifikasi($kdUser, $judul, $pesan, $tipe, $kdPeminjaman);
        }
    } catch (\Throwable $ignored) {}
}
}

/**
 * Terjemahkan satu baris pengisian menjadi kode status singkat.
 *
 * Kolom status berbeda antar skema: `status_verifikasi` berisi teks panel
 * ('Menunggu', 'Disetujui', 'Ditolak', 'Selesai'), `status` berisi kode
 * satu huruf ('P', 'D', 'T', 'S'). Keduanya dibaca kalau ada.
 */
function statusDariBarisPengisian(array $baris): string
{
    $kandidat = [];
    if (array_key_exists('status_verifikasi', $baris)) {
        $kandidat[] = $baris['status_verifikasi'];
    }
    if (array_key_exists('status', $baris)) {
        $kandidat[] = $baris['status'];
    }

    foreach ($kandidat as $nilai) {
        $t = strtolower(trim((string) $nilai));
        if ($t === '' || $t === 'null') {
            continue;
        }
        if (in_array($t, ['menunggu', 'p'], true)) {
            return 'menunggu';
        }
        if (in_array($t, ['disetujui', 'approved', 'd'], true)) {
            return 'disetujui';
        }
        if (in_array($t, ['selesai', 's'], true)) {
            return 'selesai';
        }
        if (in_array($t, ['ditolak', 'rejected', 't'], true)) {
            return 'ditolak';
        }
    }

    return 'tidak_ada';
}

/**
 * Status pengisian (BBM/listrik) untuk satu peminjaman.
 *
 * Dipakai kartu antrean user untuk menentukan apakah "Mulai Perjalanan"
 * boleh ditekan: 'menunggu' memblokir, sedangkan 'disetujui'/'selesai'/
 * 'tidak_ada' (di-skip) mengizinkan. SELECT * dipakai supaya kolom yang
 * belum ada di skema tertentu tidak membuat query gagal.
 */
function statusPengisianUntukPeminjaman(string $kdPeminjaman): string
{
    $urutan = ['menunggu', 'disetujui', 'selesai', 'ditolak'];

    $gabungan = 'tidak_ada';
    foreach (['dt_transaksi_bbm', 'dt_transaksi_charging'] as $t) {
        try {
            $stmt = db()->prepare("SELECT * FROM `$t` WHERE kd_peminjaman = ? LIMIT 5");
            $stmt->execute([$kdPeminjaman]);
            foreach ($stmt->fetchAll() as $baris) {
                $s = statusDariBarisPengisian($baris);
                $idxGabungan = array_search($gabungan, $urutan, true);
                $idxS = array_search($s, $urutan, true);
                if ($idxS !== false && ($idxGabungan === false || $idxS < $idxGabungan)) {
                    $gabungan = $s;
                }
            }
        } catch (Throwable $e) {
            // Skema mungkin belum punya tabel/kolomnya; abaikan supaya
            // daftar peminjaman tetap bisa dimuat.
        }
    }

    return $gabungan;
}

$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';

try {
    // ================================================================
    // POST: buat pengajuan baru
    // ================================================================
    if ($method === 'POST') {
        $input = ambilInput();

        $kdUser         = trim((string) ($input['kd_user'] ?? ''));
        $kdKendaraan    = trim((string) ($input['kd_kendaraan'] ?? ''));
        $tanggalMulai   = trim((string) ($input['tanggal_mulai'] ?? ''));
        $tanggalSelesai = trim((string) ($input['tanggal_selesai'] ?? ''));
        $jamMulai       = trim((string) ($input['jam_mulai'] ?? '08:00:00'));
        $jamSelesai     = trim((string) ($input['jam_selesai'] ?? '16:00:00'));
        $tujuan         = trim((string) ($input['tujuan'] ?? ''));
        $keperluan      = trim((string) ($input['keperluan'] ?? ''));
        $penumpang      = (int) ($input['jumlah_penumpang'] ?? 0);

        // Titik jemput dan tujuan untuk peta. Semuanya opsional —
        // pengajuan yang dibuat tanpa peta tetap diterima (NULL).
        $lokasiJemput   = trim((string) ($input['lokasi_jemput'] ?? ''));
        $latJemput      = koordinat($input['lat_jemput'] ?? null, -90, 90);
        $lngJemput      = koordinat($input['lng_jemput'] ?? null, -180, 180);
        $latTujuan      = koordinat($input['lat_tujuan'] ?? null, -90, 90);
        $lngTujuan      = koordinat($input['lng_tujuan'] ?? null, -180, 180);

        // Koordinat hanya disimpan kalau lengkap pasangannya, supaya peta
        // tidak pernah menerima setengah titik.
        if ($latJemput === null || $lngJemput === null) {
            $latJemput = $lngJemput = null;
        }
        if ($latTujuan === null || $lngTujuan === null) {
            $latTujuan = $lngTujuan = null;
        }

        foreach ([
            'kd_user'         => $kdUser,
            'kd_kendaraan'    => $kdKendaraan,
            'tanggal_mulai'   => $tanggalMulai,
            'tanggal_selesai' => $tanggalSelesai,
            'tujuan'          => $tujuan,
        ] as $nama => $nilai) {
            if ($nilai === '') {
                kirim(400, [
                    'success' => false,
                    'message' => "Field '$nama' wajib diisi.",
                ]);
            }
        }

        // Kendaraan harus ada dan berstatus tersedia.
        $cek = db()->prepare(
            'SELECT kd_kendaraan, status_kendaraan FROM dt_kendaraan WHERE kd_kendaraan = ?'
        );
        $cek->execute([$kdKendaraan]);
        $kendaraan = $cek->fetch();

        if ($kendaraan === false) {
            kirim(404, ['success' => false, 'message' => 'Kendaraan tidak ditemukan.']);
        }

        if (strtoupper((string) $kendaraan['status_kendaraan']) !== 'A') {
            kirim(409, [
                'success' => false,
                'message' => 'Kendaraan sedang dipakai atau dalam perawatan.',
            ]);
        }

        // Pastikan tidak ada peminjaman lain yang sedang aktif/disetujui (D) untuk kendaraan ini
        $cekDipakai = db()->prepare(
            "SELECT COUNT(*) FROM dt_peminjaman 
              WHERE kd_kendaraan = ? AND status = 'D'"
        );
        $cekDipakai->execute([$kdKendaraan]);
        if ((int) $cekDipakai->fetchColumn() > 0) {
            kirim(409, [
                'success' => false,
                'message' => 'Kendaraan sedang dipinjam dan telah disetujui untuk peminjam lain.',
            ]);
        }

        $kdPeminjaman = nomorBerikutnya();

        // Kolom koordinat ditulis hanya kalau skemanya sudah punya kolom
        // tersebut (hasil migrasi pelacakan). Kalau belum, pengajuan tetap
        // tersimpan tanpa titik peta.
        $kolomTambahan = '';
        $nilaiTambahan = [];
        try {
            $adaKolom = db()->prepare(
                "SELECT COUNT(*) FROM information_schema.COLUMNS
                  WHERE TABLE_SCHEMA = DATABASE()
                    AND TABLE_NAME = 'dt_peminjaman'
                    AND COLUMN_NAME IN ('lokasi_jemput','lat_jemput','lng_jemput','lat_tujuan','lng_tujuan')"
            );
            $adaKolom->execute();
            if ((int) $adaKolom->fetchColumn() === 5) {
                $kolomTambahan = ', lokasi_jemput, lat_jemput, lng_jemput, lat_tujuan, lng_tujuan';
                $nilaiTambahan = [
                    $lokasiJemput === '' ? null : $lokasiJemput,
                    $latJemput,
                    $lngJemput,
                    $latTujuan,
                    $lngTujuan,
                ];
            }
        } catch (Throwable $ignored) {
            // Skema tidak terbaca: jalankan tanpa kolom peta.
        }

        $stmt = db()->prepare(
            "INSERT INTO dt_peminjaman
                (kd_peminjaman, kd_user, kd_kendaraan, kd_driver,
                 tanggal_pengajuan, jam_pengajuan, tanggal_mulai, tanggal_selesai,
                 tujuan, keperluan, jumlah_penumpang, status$kolomTambahan)
             VALUES (?, ?, ?, NULL, CURDATE(), CURTIME(), ?, ?, ?, ?, ?, 'P'"
             . ($nilaiTambahan === [] ? '' : ', ?, ?, ?, ?, ?') . ')'
        );
        $stmt->execute(array_merge([
            $kdPeminjaman,
            $kdUser,
            $kdKendaraan,
            $tanggalMulai,
            $tanggalSelesai,
            $tujuan,
            $keperluan === '' ? null : $keperluan,
            $penumpang > 0 ? $penumpang : null,
        ], $nilaiTambahan));

        // Notifikasi otomatis untuk Admin.
        try {
            $notif = db()->prepare(
                "INSERT INTO dt_notifikasi (kd_notifikasi, kd_user, kd_peminjaman, judul, pesan, tipe, dibaca)
                 VALUES (?, 'USR001', ?, ?, ?, 'PENGAJUAN_BARU', 0)"
            );
            $notif->execute([
                'NOT' . date('YmdHis'),
                $kdPeminjaman,
                'Pengajuan Peminjaman Baru',
                'Ada pengajuan peminjaman kendaraan baru yang perlu ditinjau.',
            ]);
        } catch (Throwable $ignored) {
            // Notifikasi gagal tidak boleh membatalkan pengajuan.
        }

        kirim(201, [
            'success' => true,
            'message' => 'Pengajuan berhasil dikirim.',
            'data'    => ['kd_peminjaman' => $kdPeminjaman, 'status' => 'menunggu'],
        ]);
    }

    // ================================================================
    // PUT: ubah status / tentukan driver
    // ================================================================
    if ($method === 'PUT') {
        $input = ambilInput();

        $kdPeminjaman = trim((string) ($input['kd_peminjaman'] ?? ''));
        $action       = strtolower(trim((string) ($input['action'] ?? '')));

        if ($kdPeminjaman === '' || $action === '') {
            kirim(400, [
                'success' => false,
                'message' => 'kd_peminjaman dan action wajib diisi.',
            ]);
        }

        $cek = db()->prepare(
            'SELECT p.id_peminjaman, p.kd_peminjaman, p.kd_user, p.kd_kendaraan, p.status,
                    u.nama AS nama_peminjam,
                    k.nama AS nama_kendaraan
               FROM dt_peminjaman p
               LEFT JOIN dt_user u      ON u.kd_user = p.kd_user
               LEFT JOIN dt_kendaraan k ON k.kd_kendaraan = p.kd_kendaraan
              WHERE p.kd_peminjaman = ?'
        );
        $cek->execute([$kdPeminjaman]);
        $data = $cek->fetch();

        if ($data === false) {
            kirim(404, ['success' => false, 'message' => 'Peminjaman tidak ditemukan.']);
        }

        if ($action === 'approve') {
            $driverId = trim((string) ($input['kd_driver'] ?? ''));
            $driverId = $driverId === '' ? null : $driverId;

            // Kendaraan roda empat wajib punya driver, motor tidak wajib.
            $cekTipe = db()->prepare(
                'SELECT COALESCE(j.jenis_kendaraan, k.jenis) AS jenis, k.kd_driver AS default_driver
                   FROM dt_kendaraan k
                   LEFT JOIN dt_jenis_kendaraan j ON j.kd_jenis_kendaraan = k.jenis
                  WHERE k.kd_kendaraan = ?'
            );
            $cekTipe->execute([$data['kd_kendaraan']]);
            $tipeRow = $cekTipe->fetch() ?: [];
            $tipe = tipeKendaraan($tipeRow['jenis'] ?? '');
            $defaultDriver = trim((string) ($tipeRow['default_driver'] ?? ''));

            // Jika driver belum dipilih, otomatis gunakan driver kendaraan
            if ($driverId === null && $defaultDriver !== '') {
                $driverId = $defaultDriver;
            }

            if ($tipe === 'mobil' && $driverId === null) {
                kirim(409, [
                    'success' => false,
                    'message' => 'Peminjaman mobil harus punya driver.',
                ]);
            }

            $namaDriver = '';
            if ($driverId !== null) {
                $cekDriver = db()->prepare(
                    'SELECT kd_driver, nama FROM dt_driver WHERE kd_driver = ?'
                );
                $cekDriver->execute([$driverId]);
                $driverRow = $cekDriver->fetch();
                if ($driverRow === false) {
                    kirim(404, ['success' => false, 'message' => 'Driver tidak ditemukan.']);
                }
                $namaDriver = (string) ($driverRow['nama'] ?? '');
            }

            $stmt = db()->prepare(
                "UPDATE dt_peminjaman
                    SET status = 'D', kd_driver = COALESCE(?, kd_driver), catatan = ?
                  WHERE kd_peminjaman = ?"
            );
            $stmt->execute([
                $driverId,
                trim((string) ($input['catatan'] ?? '')) ?: null,
                $kdPeminjaman,
            ]);
            // Persetujuan belum berarti perjalanan dimulai. Status kendaraan
            // berubah menjadi dipakai saat Driver memulai perjalanan.

            // Otomatis tolak peminjam lain untuk kendaraan yang sama yang masih berstatus menunggu ('P') atau antrean ('A')
            $stmtLain = db()->prepare(
                "SELECT kd_peminjaman, kd_user FROM dt_peminjaman 
                  WHERE kd_kendaraan = ? AND kd_peminjaman != ? AND status IN ('P', 'A')"
            );
            $stmtLain->execute([$data['kd_kendaraan'], $kdPeminjaman]);
            $pengajuanLain = $stmtLain->fetchAll(PDO::FETCH_ASSOC);

            if (!empty($pengajuanLain)) {
                $tolakLain = db()->prepare(
                    "UPDATE dt_peminjaman 
                        SET status = 'T', catatan = 'Otomatis ditolak: kendaraan telah disetujui untuk peminjaman lain.' 
                      WHERE kd_kendaraan = ? AND kd_peminjaman != ? AND status IN ('P', 'A')"
                );
                $tolakLain->execute([$data['kd_kendaraan'], $kdPeminjaman]);

                foreach ($pengajuanLain as $lain) {
                    kirimNotifikasi(
                        (string) $lain['kd_user'],
                        'Peminjaman Ditolak',
                        'Pengajuan peminjaman ' . ((string) ($data['nama_kendaraan'] ?? $data['kd_kendaraan'])) . ' Anda otomatis ditolak karena kendaraan telah disetujui untuk peminjam lain.',
                        'pengajuan_ditolak',
                        (string) $lain['kd_peminjaman']
                    );
                    kirimNotifikasiKeAdmin(
                        'Peminjaman Otomatis Ditolak',
                        'Pengajuan ' . (string) $lain['kd_peminjaman'] . ' untuk ' . ((string) ($data['nama_kendaraan'] ?? $data['kd_kendaraan'])) . ' otomatis ditolak karena kendaraan disetujui untuk peminjam lain.',
                        'pengajuan_ditolak',
                        (string) $lain['kd_peminjaman']
                    );
                }
            }

            // User diberi tahu peminjamannya disetujui, dan Admin juga
            // diberi tahu pengajuan ini sudah ditangani.
            $namaKendaraan = (string) ($data['nama_kendaraan'] ?? $data['kd_kendaraan']);
            if ($namaDriver === '') {
                $namaDriver = driverTersimpan($data);
            }

            kirimNotifikasi(
                (string) $data['kd_user'],
                'Peminjaman Disetujui',
                'Pengajuan peminjaman ' . $namaKendaraan . ' Anda telah disetujui'
                    . ($namaDriver === '' ? '.' : ' dengan driver ' . $namaDriver . '.'),
                'pengajuan_disetujui',
                $kdPeminjaman
            );

            kirimNotifikasiKeAdmin(
                'Peminjaman Disetujui',
                'Peminjaman ' . $namaKendaraan . ' oleh '
                    . ($data['nama_peminjam'] ?? $data['kd_user'])
                    . ($namaDriver === '' ? ' telah disetujui.' : ' disetujui dengan driver ' . $namaDriver . '.'),
                'pengajuan_disetujui',
                $kdPeminjaman
            );

            kirim(200, [
                'success' => true,
                'message' => 'Peminjaman disetujui.',
                'status'  => 'disetujui',
                'notifikasi' => true,
            ]);
        }

        if ($action === 'reject') {
            $stmt = db()->prepare(
                "UPDATE dt_peminjaman SET status = 'T', catatan = ? WHERE kd_peminjaman = ?"
            );
            $stmt->execute([
                trim((string) ($input['catatan'] ?? '')) ?: null,
                $kdPeminjaman,
            ]);

            // Kendaraan yang sebelumnya ditandai dipakai (mis. sudah
            // disetujui lalu dibatalkan) dikembalikan ke pool.
            if ($data['status'] === 'D') {
                kembalikanKendaraan((string) $data['kd_kendaraan']);
            }

            $catatan = trim((string) ($input['catatan'] ?? ''));
            $namaKendaraan = (string) ($data['nama_kendaraan'] ?? $data['kd_kendaraan']);

            kirimNotifikasi(
                (string) $data['kd_user'],
                'Peminjaman Ditolak',
                'Pengajuan peminjaman ' . $namaKendaraan . ' Anda ditolak'
                    . ($catatan === '' ? '.' : '. Catatan: ' . $catatan),
                'pengajuan_ditolak',
                $kdPeminjaman
            );

            kirimNotifikasiKeAdmin(
                'Peminjaman Ditolak',
                'Peminjaman ' . $namaKendaraan . ' oleh '
                    . ($data['nama_peminjam'] ?? $data['kd_user']) . ' ditolak.',
                'pengajuan_ditolak',
                $kdPeminjaman
            );

            kirim(200, [
                'success' => true,
                'message' => 'Peminjaman ditolak.',
                'status'  => 'ditolak',
            ]);
        }

        if ($action === 'complete') {
            db()->prepare(
                "UPDATE dt_peminjaman SET status = 'S' WHERE kd_peminjaman = ?"
            )->execute([$kdPeminjaman]);

            // Memakai helper yang sama dengan form energi, jadi kode status
            // "Tersedia" selalu sama di semua endpoint.
            kembalikanKendaraan((string) $data['kd_kendaraan']);

            $namaKendaraan = (string) ($data['nama_kendaraan'] ?? $data['kd_kendaraan']);

            kirimNotifikasiKeAdmin(
                'Perjalanan Selesai',
                'Perjalanan ' . $namaKendaraan . ' oleh '
                    . ($data['nama_peminjam'] ?? $data['kd_user'])
                    . ' sudah selesai. Kendaraan kembali tersedia.',
                'perjalanan_selesai',
                $kdPeminjaman
            );

            kirimNotifikasi(
                (string) $data['kd_user'],
                'Perjalanan Selesai',
                'Perjalanan ' . $namaKendaraan
                    . ' Anda sudah selesai. Kendaraan sudah dikembalikan.',
                'perjalanan_selesai',
                $kdPeminjaman
            );

            kirim(200, [
                'success' => true,
                'message' => 'Peminjaman ditandai selesai.',
                'status'  => 'selesai',
            ]);
        }

        if ($action === 'driver') {
            $driverId = trim((string) ($input['kd_driver'] ?? ''));
            if ($driverId === '') {
                kirim(400, ['success' => false, 'message' => 'kd_driver wajib diisi.']);
            }

            $cekDriver = db()->prepare('SELECT kd_driver FROM dt_driver WHERE kd_driver = ?');
            $cekDriver->execute([$driverId]);
            if ($cekDriver->fetch() === false) {
                kirim(404, ['success' => false, 'message' => 'Driver tidak ditemukan.']);
            }

            $stmt = db()->prepare(
                'UPDATE dt_peminjaman SET kd_driver = ? WHERE kd_peminjaman = ?'
            );
            $stmt->execute([$driverId, $kdPeminjaman]);

            kirim(200, [
                'success' => true,
                'message' => 'Driver berhasil ditentukan.',
            ]);
        }

        kirim(400, [
            'success' => false,
            'message' => "Action '$action' tidak dikenal.",
        ]);
    }

    // ================================================================
    // GET: daftar peminjaman
    // ================================================================
    $where  = [];
    $params = [];

    $kdUser = trim((string) ($_GET['kd_user'] ?? ''));
    if ($kdUser !== '') {
        $where[]   = 'p.kd_user = ?';
        $params[]  = $kdUser;
    }

    $kdPeminjaman = trim((string) ($_GET['kd_peminjaman'] ?? ''));
    if ($kdPeminjaman !== '') {
        $where[]  = 'p.kd_peminjaman = ?';
        $params[] = $kdPeminjaman;
    }

    $status = trim((string) ($_GET['status'] ?? ''));
    if ($status !== '') {
        $where[]  = 'p.status = ?';
        $params[] = strtoupper($status);
    }

    $limit = max(1, min(200, (int) ($_GET['limit'] ?? 100)));

    $sql = 'SELECT p.kd_peminjaman, p.kd_user, p.kd_kendaraan,
                   COALESCE(p.kd_driver, k.kd_driver) AS kd_driver,
                   p.tanggal_pengajuan, p.jam_pengajuan,
                   p.tanggal_mulai, p.tanggal_selesai,
                   p.tujuan, p.keperluan, p.jumlah_penumpang, p.status, p.catatan,
                   p.lokasi_jemput, p.lat_jemput, p.lng_jemput, p.lat_tujuan, p.lng_tujuan, p.jarak_km,
                   u.nama AS nama_peminjam, u.no_telp, u.email,
                   k.plat_no, k.nama AS nama_kendaraan, k.merek, k.kapasitas,
                   k.kd_driver AS kd_driver_kendaraan,
                   k.jenis_bbm,
                   COALESCE(j.jenis_kendaraan, k.jenis) AS jenis_kendaraan,
                   d.nama AS nama_driver, d.no_telp AS no_telp_driver,
                   pr.kd_perjalanan, pr.km_awal, pr.km_akhir,
                   pr.tanggal_berangkat, pr.jam_berangkat,
                   pr.tanggal_kembali, pr.jam_kembali,
                   pr.status AS status_perjalanan,
                   pr.keterangan AS keterangan_perjalanan
              FROM dt_peminjaman p
              LEFT JOIN dt_user u      ON u.kd_user = p.kd_user
              LEFT JOIN dt_kendaraan k ON k.kd_kendaraan = p.kd_kendaraan
              LEFT JOIN dt_driver d   ON d.kd_driver = COALESCE(p.kd_driver, k.kd_driver)
              LEFT JOIN dt_jenis_kendaraan j ON j.kd_jenis_kendaraan = k.jenis
              LEFT JOIN dt_perjalanan pr ON pr.id_perjalanan = (
                    SELECT x.id_perjalanan FROM dt_perjalanan x
                     WHERE x.kd_peminjaman = p.kd_peminjaman
                     ORDER BY x.id_perjalanan DESC LIMIT 1
              )';

    if ($where !== []) {
        $sql .= ' WHERE ' . implode(' AND ', $where);
    }

    $sql .= ' ORDER BY p.tanggal_pengajuan DESC, p.jam_pengajuan DESC LIMIT ' . $limit;

    $stmt = db()->prepare($sql);
    $stmt->execute($params);

    $result = [];
    foreach ($stmt->fetchAll() as $row) {
        $result[] = [
            'kd_peminjaman'    => $row['kd_peminjaman'],
            'kd_user'          => $row['kd_user'],
            'kd_kendaraan'     => $row['kd_kendaraan'],
            'kd_driver'        => $row['kd_driver'] ?: ($row['kd_driver_kendaraan'] ?? null),
            'borrowerName'     => $row['nama_peminjam'] ?: '-',
            'borrowerPhone'    => $row['no_telp'] ?: '-',
            'vehicleName'      => $row['nama_kendaraan'] ?: '-',
            'vehicleCode'      => $row['kd_kendaraan'],
            'plateNumber'      => $row['plat_no'] ?: '-',
            'vehicleType'      => tipeKendaraan($row['jenis_kendaraan']),
            'startDate'        => tanggalIndo($row['tanggal_mulai']),
            'startTime'        => jamSingkat($row['jam_pengajuan']),
            'returnDate'       => tanggalIndo($row['tanggal_selesai']),
            'returnTime'       => jamSingkat($row['jam_selesai'] ?? null),
            'tujuan'           => $row['tujuan'] ?: '-',
            'lokasi_jemput'    => $row['lokasi_jemput'] ?? '',
            'jarak_km'         => $row['jarak_km'] !== null ? (float) $row['jarak_km'] : null,
            'lat_jemput'       => $row['lat_jemput'] !== null ? (float) $row['lat_jemput'] : null,
            'lng_jemput'       => $row['lng_jemput'] !== null ? (float) $row['lng_jemput'] : null,
            'lat_tujuan'       => $row['lat_tujuan'] !== null ? (float) $row['lat_tujuan'] : null,
            'lng_tujuan'       => $row['lng_tujuan'] !== null ? (float) $row['lng_tujuan'] : null,
            'keperluan'        => $row['keperluan'],
            'jumlah_penumpang' => $row['jumlah_penumpang'] === null
                ? null
                : (int) $row['jumlah_penumpang'],
            'status'           => statusPeminjaman($row['status']),
            'status_kode'      => $row['status'],
            'catatan'          => $row['catatan'],
            'driverName'       => $row['nama_driver'],
            'driverPhone'      => $row['no_telp_driver'] ?: '-',
            'kapasitas'        => $row['kapasitas'] === null
                ? null
                : (int) $row['kapasitas'],
            'jenisBbmKendaraan' => $row['jenis_bbm'],
            'perjalanan'       => [
                'id'            => $row['kd_perjalanan'],
                'kmAwal'        => $row['km_awal'] === null ? null : (float) $row['km_awal'],
                'kmAkhir'       => $row['km_akhir'] === null ? null : (float) $row['km_akhir'],
                'tanggalBerangkat' => tanggalIndo($row['tanggal_berangkat']),
                'jamBerangkat'  => jamSingkat($row['jam_berangkat'] ?? null),
                'tanggalKembali' => tanggalIndo($row['tanggal_kembali']),
                'jamKembali'    => jamSingkat($row['jam_kembali'] ?? null),
                'status'        => $row['status_perjalanan'],
                'keterangan'    => $row['keterangan_perjalanan'],
            ],
            'submittedAt'      => tanggalIndo($row['tanggal_pengajuan'])
                . ' ' . jamSingkat($row['jam_pengajuan']),
            // Status pengisian BBM/listrik. Hanya dihitung untuk peminjaman
            // aktif (sudah disetujui) karena hanya di situ kartu antrean
            // perlu tahu apakah "Mulai Perjalanan" masih diblokir menunggu
            // persetujuan Admin.
            'statusPengisian'  => $row['status'] === 'D'
                ? statusPengisianUntukPeminjaman($row['kd_peminjaman'])
                : 'tidak_ada',
        ];
    }

    kirim(200, [
        'success' => true,
        'message' => 'Peminjaman berhasil dimuat.',
        'data'    => $result,
        'total'   => count($result),
    ]);
} catch (Throwable $e) {
    // Penyebab asli dicatat ke log. Aplikasi hanya menampilkan field
    // `message` (pesan umum), jadi tanpa log ini kegagalan tidak pernah
    // bisa dilacak dari sisi klien.
    $detail = sprintf(
        "%s | %s %s | %s:%d | %s | %s\n",
        date('Y-m-d H:i:s'),
        $method,
        $_SERVER['REQUEST_URI'] ?? '',
        $e->getFile(),
        $e->getLine(),
        $e->getMessage(),
        (string) file_get_contents('php://input')
    );

    @error_log($detail, 3, __DIR__ . '/peminjaman_error.log');

    kirim(500, [
        'success' => false,
        'message' => 'Gagal memproses peminjaman.',
        'error'   => $e->getMessage(),
    ]);
}

