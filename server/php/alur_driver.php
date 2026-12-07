<?php
/**
 * Endpoint alur Driver.
 *
 * Satu file ini menangani seluruh alur kerja Driver:
 *   - terima      : Driver menerima penugasannya
 *   - pengajuan   : Driver mengajukan pengisian BBM atau daya
 *   - setujui     : Admin menyetujui pengajuan pengisian
 *   - tolak       : Admin menolak pengajuan pengisian
 *   - mulai       : Driver memulai perjalanan
 *   - selesai     : Driver menutup perjalanan
 *   - simpan_keberangkatan: User menyimpan jarak tempuh dan jam rencana
 *   - ambil_jarak : membaca perkiraan jarak tempuh
 *   - daftar      : daftar pengajuan pengisian
 *   - info_skema  : diagnosticar struktur tabel (untuk development)
 *
 * Cara pakai:
 *   1. Salin file ini ke folder `flutterpln_api/api/` (namanya tetap
 *      `alur_driver.php`).
 *   2. Tidak perlu menjalankan SQL terpisah. Kolom yang dibutuhkan dibuat
 *      otomatis saat file ini dipanggil pertama kali.
 *
 * Catatan penting:
 *   - Pengajuan pengisian disimpan di tabel yang SUDAH ADA:
 *     `dt_transaksi_bbm` untuk BBM dan `dt_transaksi_charging` untuk daya
 *     listrik. Jadi tabel yang sudah tampil di Admin otomatis ikut
 *     menampilkan foto buktinya.
 *   - Tidak ada kredensial database di file ini. Koneksi diambil dari
 *     `config/database.php` milik backend.
 *   - Semua pemeriksaan status dicek ulang di server. Menyembunyikan tombol
 *     di aplikasi bukan pengaman; pemeriksaannya ada di sini.
 */

ini_set('display_errors', '0');
error_reporting(E_ALL);

header('Content-Type: application/json; charset=utf-8');

register_shutdown_function(function () {
    $error = error_get_last();
    if ($error !== null && in_array($error['type'], [E_ERROR, E_PARSE, E_CORE_ERROR, E_COMPILE_ERROR], true)) {
        if (!headers_sent()) {
            http_response_code(500);
            header('Content-Type: application/json; charset=utf-8');
        }
        echo json_encode([
            'success' => false,
            'message' => 'PHP Fatal Error: ' . $error['message'] . ' di baris ' . $error['line'],
        ], JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    }
});

/* ------------------------------------------------------------------ */
/* CORS                                                                */
/* ------------------------------------------------------------------ */
/* Header CORS mungkin sudah dipasang oleh .htaccess. Kalau sudah ada,  */
/* jangan ditambah lagi supaya tidak jadi dobel.                      */
$__sudahAda = array_map('strtolower', array_keys(headers_list()));
if (!in_array('access-control-allow-origin', $__sudahAda, true)) {
    header('Access-Control-Allow-Origin: *');
}
if (!in_array('access-control-allow-methods', $__sudahAda, true)) {
    header('Access-Control-Allow-Methods: GET, POST, OPTIONS');
}
if (!in_array('access-control-allow-headers', $__sudahAda, true)) {
    header('Access-Control-Allow-Headers: Content-Type, Accept');
}

if (isset($_SERVER['REQUEST_METHOD']) && $_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(204);
    exit;
}

/* ------------------------------------------------------------------ */
/* Helpers                                                             */
/* ------------------------------------------------------------------ */

function alur_balasan($sukses, $pesan, $data = null, $kode = 200)
{
    http_response_code($kode);
    $balasan = array('success' => (bool) $sukses, 'message' => $pesan);
    if ($data !== null) {
        $balasan['data'] = $data;
    }
    echo json_encode($balasan, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

function alur_teks($nilai, $bawaan = '')
{
    if ($nilai === null) {
        return $bawaan;
    }
    $teks = trim((string) $nilai);
    return $teks === '' ? $bawaan : $teks;
}

function alur_angka($nilai)
{
    if ($nilai === null || $nilai === '') {
        return null;
    }
    return is_numeric($nilai) ? (float) $nilai : null;
}

/* ------------------------------------------------------------------ */
/* Koneksi database                                                    */
/* ------------------------------------------------------------------ */
/* Config milik backend dimuat lebih dulu. File config di folder        */
/* config sudah bisa membuat koneksi sendiri, atau hanya menyimpan       */
/* pengaturan. Dua-duanya ditangani di sini.                            */

$__config = __DIR__ . '/../config/database.php';
if (file_exists($__config)) {
    require_once $__config;
}

/**
 * Mencari koneksi database dari berbagai kemungkinan bentuk config.
 *
 * Urutan:
 *   1. Objek mysqli atau PDO yang sudah dibuat oleh config.
 *   2. Variabel pengaturan (host, user, password, nama database).
 */
function alur_koneksi()
{
    // 1. Fungsi `db()` milik backend. Config-nya sudah menyediakan
    //    koneksi PDO, jadi ini cara paling tepat dan paling konsisten
    //    dengan endpoint lain.
    if (function_exists('db')) {
        try {
            $pdo = db();
            if ($pdo instanceof PDO) {
                return array('tipe' => 'pdo', 'conn' => $pdo);
            }
        } catch (Exception $e) {
            // Lanjut ke cara lain di bawah.
        }
    }

    // 2. Konstanta konfigurasi milik backend (DB_HOST, DB_NAME, ...).
    if (defined('DB_HOST') && defined('DB_NAME')) {
        $port = defined('DB_PORT') ? (int) DB_PORT : 3306;
        $user = defined('DB_USER') ? DB_USER : '';
        $sandi = defined('DB_PASS') ? DB_PASS : '';
        $charset = defined('DB_CHARSET') ? DB_CHARSET : 'utf8mb4';

        if (class_exists('PDO')) {
            try {
                $dsn = sprintf(
                    'mysql:host=%s;port=%d;dbname=%s;charset=%s',
                    DB_HOST,
                    $port,
                    DB_NAME,
                    $charset
                );
                $conn = new PDO($dsn, $user, $sandi, array(
                    PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
                    PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
                    PDO::ATTR_EMULATE_PREPARES => false,
                ));
                return array('tipe' => 'pdo', 'conn' => $conn);
            } catch (Exception $e) {
                return null;
            }
        }
    }

    $vars = get_defined_vars();

    // 3. Koneksi yang sudah jadi.
    foreach ($vars as $nilai) {
        if ($nilai instanceof mysqli) {
            return array('tipe' => 'mysqli', 'conn' => $nilai);
        }
        if ($nilai instanceof PDO) {
            return array('tipe' => 'pdo', 'conn' => $nilai);
        }
    }

    // 2. Dari variabel pengaturan.
    $ambil = function ($nama) use ($vars) {
        foreach ($nama as $kunci) {
            if (isset($vars[$kunci]) && is_string($vars[$kunci]) && $vars[$kunci] !== '') {
                return $vars[$kunci];
            }
        }
        return '';
    };

    $host = $ambil(array('host', 'db_host', 'dbhost', 'server', 'db_server', 'dbserver'));
    $user = $ambil(array('user', 'db_user', 'dbuser', 'username', 'db_username', 'dbusername'));
    $sandi = $ambil(array('pass', 'password', 'db_pass', 'dbpass', 'db_password', 'dbpassword', 'passwd'));
    $db = $ambil(array('db', 'db_name', 'dbname', 'database', 'nama_database', 'db_database'));
    $port = $ambil(array('port', 'db_port', 'dbport'));

    if ($host === '' || $db === '') {
        return null;
    }
    if ($port === '') {
        $port = '3306';
    }

    // Coba mysqli lebih dulu, lalu PDO.
    if (class_exists('mysqli')) {
        $conn = @new mysqli($host, $user, $sandi, $db, (int) $port);
        if (!$conn->connect_error) {
            $conn->set_charset('utf8mb4');
            return array('tipe' => 'mysqli', 'conn' => $conn);
        }
    }

    if (class_exists('PDO')) {
        try {
            $dsn = 'mysql:host=' . $host . ';port=' . $port . ';dbname=' . $db . ';charset=utf8mb4';
            $conn = new PDO($dsn, $user, $sandi, array(
                PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
            ));
            return array('tipe' => 'pdo', 'conn' => $conn);
        } catch (Exception $e) {
            return null;
        }
    }

    return null;
}

/** Menjalankan query dengan prepared statement. */
function alur_query($koneksi, $sql, $params = array())
{
    if ($koneksi['tipe'] === 'pdo') {
        $stmt = $koneksi['conn']->prepare($sql);
        $stmt->execute($params);
        return $stmt->fetchAll(PDO::FETCH_ASSOC);
    }

    $stmt = $koneksi['conn']->prepare($sql);
    $tipe = str_repeat('s', count($params));
    if (!empty($params)) {
        $stmt->bind_param($tipe, ...$params);
    }
    $stmt->execute();
    $hasil = $stmt->get_result();
    $baris = array();
    if ($hasil) {
        while ($row = $hasil->fetch_assoc()) {
            $baris[] = $row;
        }
    }
    $stmt->close();
    return $baris;
}

/** Menjalankan query tanpa hasil. Mengembalikan jumlah baris yang terpengaruh. */
function alur_exec($koneksi, $sql, $params = array())
{
    if ($koneksi['tipe'] === 'pdo') {
        $stmt = $koneksi['conn']->prepare($sql);
        $stmt->execute($params);
        return $stmt->rowCount();
    }

    $stmt = $koneksi['conn']->prepare($sql);
    $tipe = str_repeat('s', count($params));
    if (!empty($params)) {
        $stmt->bind_param($tipe, ...$params);
    }
    $stmt->execute();
    $jumlah = $stmt->affected_rows;
    $stmt->close();
    return $jumlah;
}

/** Mengambil satu baris. */
function alur_satu($koneksi, $sql, $params = array())
{
    $baris = alur_query($koneksi, $sql, $params);
    return empty($baris) ? null : $baris[0];
}

/* ------------------------------------------------------------------ */
/* Skema                                                               */
/* ------------------------------------------------------------------ */
/* Dijalankan sekali saja. Aman dipanggil berulang kali karena        */
/* setiap perubahan dicek lebih dulu lewat information_schema.          */

/** Menambah kolom kalau belum ada. */
function alur_tambah_kolom($koneksi, $tabel, $kolom, $definisi, $setelah = null)
{
    $ada = alur_satu(
        $koneksi,
        "SELECT COUNT(*) AS j FROM information_schema.COLUMNS
          WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND COLUMN_NAME = ?",
        array($tabel, $kolom)
    );

    if ($ada && (int) $ada['j'] > 0) {
        return;
    }

    $sql = "ALTER TABLE `$tabel` ADD COLUMN `$kolom` $definisi";
    // Posisi kolom hanya dipakai kalau acuannya benar-benar ada. Nama acuan
    // mengikuti versi skema — mis. `foto_km` yang sudah tidak ada pada
    // database yang berjalan — dan `AFTER` pada kolom tak dikenal membuat
    // seluruh ALTER gagal, sehingga endpoint error sebelum sempat memproses
    // apa pun.
    if ($setelah !== null && alur_kolom_ada($koneksi, $tabel, array($setelah)) !== null) {
        $sql .= " AFTER `$setelah`";
    }
    alur_exec($koneksi, $sql);
}

/** Menambah indeks kalau belum ada. */
function alur_tambah_indeks($koneksi, $tabel, $indeks, $kolom)
{
    $ada = alur_satu(
        $koneksi,
        "SELECT COUNT(*) AS j FROM information_schema.STATISTICS
          WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND INDEX_NAME = ?",
        array($tabel, $indeks)
    );

    if ($ada && (int) $ada['j'] > 0) {
        return;
    }

    alur_exec(
        $koneksi,
        "ALTER TABLE `$tabel` ADD KEY `$indeks` (`$kolom`)"
    );
}

/**
 * Mencari nama kolom yang benar-benar ada di tabel.
 *
 * Panel admin (MobiPLN) sudah punya tampilan "Data Transaksi BBM" yang
 * membaca tabel ini. Nama kolomnya bisa saja berbeda dari yang dipakai di
 * sini, jadi nama yang dipakai adalah nama yang benar-benar ada di database.
 *
 * Kandidat pertama yang ditemukan dipakai, jadi tidak perlu menebak.
 * Mengembalikan null kalau tidak ada kandidat yang cocok.
 */
function alur_kolom_ada($koneksi, $tabel, $kandidat)
{
    foreach ($kandidat as $kolom) {
        $ada = alur_satu(
            $koneksi,
            "SELECT COUNT(*) AS j FROM information_schema.COLUMNS
              WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND COLUMN_NAME = ?",
            array($tabel, $kolom)
        );
        if ($ada && (int) $ada['j'] > 0) {
            return $kolom;
        }
    }
    return null;
}

/**
 * Nama kolom status yang dipakai panel untuk memverifikasi pengajuan.
 *
 * Panel admin (MobiPLN) memakai `status_verifikasi` yang berisi teks:
 * 'Menunggu', 'Disetujui', 'Ditolak'. Kolom itu yang jadi acuan, supaya
 * tombol Setujui/Tolak di panel dan aplikasi ini saling mengenal.
 */
function alur_kolom_status($koneksi, $tabel)
{
    $ada = alur_kolom_ada(
        $koneksi,
        $tabel,
        array('status_verifikasi', 'status', 'status_pengisian', 'verifikasi')
    );
    return $ada === null ? 'status' : $ada;
}

/**
 * Nama kolom catatan yang dipakai panel.
 *
 * Tabel BBM memakai `Keterangan` (huruf besar), tabel listrik memakai
 * `keterangan`.
 */
function alur_kolom_catatan($koneksi, $tabel)
{
    return alur_kolom_ada($koneksi, $tabel, array('Keterangan', 'keterangan'));
}

/**
 * Nama kolom alasan penolakan milik panel.
 */
function alur_kolom_alasan($koneksi, $tabel)
{
    return alur_kolom_ada($koneksi, $tabel, array('alasan_penolakan'));
}

/**
 * Terjemahkan status panel (teks) menjadi kode aplikasi.
 *
 * Panel menyimpan 'Menunggu', 'Disetujui', 'Ditolak', dan 'Selesai'.
 * Aplikasi memakai kode satu huruf supaya sama dengan master `ref_status`.
 * Kode satu huruf juga diterima, jadi aman kalau kolomnya diisi kode.
 */
function alur_status_ke_kode($nilai)
{
    $teks = trim((string) $nilai);
    $kecil = strtolower($teks);

    if ($kecil === 'disetujui' || $kecil === 'approved' || $kecil === 'd') {
        return 'D';
    }
    if ($kecil === 'ditolak' || $kecil === 'rejected' || $kecil === 't') {
        return 'T';
    }
    if ($kecil === 'selesai' || $kecil === 'done' || $kecil === 's') {
        return 'S';
    }
    return 'P';
}

/**
 * Nilai status yang harus ditulis ke sebuah kolom.
 *
 * Tabel BBM punya `status_verifikasi` varchar(20) yang berisi teks milik
 * panel ('Menunggu', 'Disetujui', ...). Tabel listrik hanya punya `status`
 * varchar(1), jadi isinya harus kode satu huruf ('P', 'D', 'S', 'T').
 *
 * Tanpa pemeriksaan ini, nilai teks akan terpotong jadi satu huruf dan
 * panel tidak pernah membaca status yang benar.
 */
function alur_nilai_status($koneksi, $tabel, $kode, $teks)
{
    $kolom = alur_kolom_status($koneksi, $tabel);
    if ($kolom === 'status') {
        // Kolom satu huruf: pakai kode.
        return $kode;
    }

    return $teks;
}

/**
 * URL lengkap berkas foto yang tersimpan di folder uploads.
 *
 * Panel admin membentuk URL seperti '../../' + nama berkas, yang mengarah ke
 * folder `/modin/`. Foto Driver berada di folder uploads milik API, jadi
 * URL lengkap dipakai agar panel bisa menampilkannya.
 */
function alur_url_upload($namaFile)
{
    $nama = trim((string) $namaFile);
    if ($nama === '' || $nama === '-' || strtolower($nama) === 'null') {
        return '';
    }

    $skema = (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off')
        ? 'https'
        : 'http';
    $host = isset($_SERVER['HTTP_HOST']) && $_SERVER['HTTP_HOST'] !== ''
        ? $_SERVER['HTTP_HOST']
        : '10.4.70.31';

    $path = parse_url($nama, PHP_URL_PATH);
    $namaBerkas = basename(str_replace('\\', '/', ($path !== null && $path !== false) ? $path : $nama));
    if ($namaBerkas === '' || $namaBerkas === '.' || $namaBerkas === '..') {
        return '';
    }

    $dasar = basename(str_replace('\\', '/', dirname(__DIR__)));

    return $skema . '://' . $host . '/' . $dasar . '/uploads/' . rawurlencode(rawurldecode($namaBerkas));
}

/**
 * Nama kolom foto indikator.
 *
 * Panel menampilkannya sebagai kolom "Foto Indikator", terpisah dari
 * "Foto KM".
 */
function alur_kolom_foto_indikator($koneksi, $tabel)
{
    $ada = alur_kolom_ada(
        $koneksi,
        $tabel,
        array('foto_indikator', 'foto_indikator_bbm', 'foto_bbm')
    );
    return $ada === null ? 'foto_indikator' : $ada;
}

/**
 * Ekspresi SQL untuk MEMBACA bukti akhir sebuah transaksi (untuk SELECT).
 *
 * Skema yang berjalan memakai `foto_struk`; skema lama memakai `foto_km`
 * (BBM) atau `foto` (charging). `foto_indikator` tidak ikut: foto itu
 * diambil saat pengajuan, bukan bukti penutupan perjalanan.
 * Memakai `kolomFotoBukti()` milik config supaya artinya sama persis dengan
 * endpoint riwayat dan ekspor panel.
 *
 * @return string Ekspresi SQL siap dipakai di SELECT.
 */
function alur_foto_bukti($koneksi, $tabel)
{
    if (function_exists('kolomFotoBukti')) {
        return kolomFotoBukti($tabel);
    }

    $ada = array();
    foreach (array('foto_struk', 'foto_km', 'foto') as $kolom) {
        if (alur_kolom_ada($koneksi, $tabel, array($kolom)) !== null) {
            $ada[] = $kolom;
        }
    }

    if ($ada === array()) {
        return 'NULL';
    }
    if (count($ada) === 1) {
        return '`' . $ada[0] . '`';
    }

    $bagian = array();
    foreach ($ada as $kolom) {
        $bagian[] = "NULLIF(`$kolom`, '')";
    }

    return 'COALESCE(' . implode(', ', $bagian) . ')';
}

/**
 * Nama kolom yang dipakai untuk MENULIS bukti foto, atau null bila tabelnya
 * tidak punya kolom foto sama sekali.
 *
 * Pilihan kolomnya sama dengan endpoint riwayat (`foto_struk` lebih dulu),
 * jadi bukti yang ditulis Driver langsung terbaca oleh panel maupun halaman
 * riwayat tanpa perlu dipetakan ulang. `foto_indikator` tidak pernah jadi
 * target: kolom itu milik foto pengajuan dan tidak boleh ditimpa struk.
 */
function alur_foto_tulis($koneksi, $tabel)
{
    if (function_exists('kolomFotoTulis')) {
        return kolomFotoTulis($tabel);
    }

    return alur_kolom_ada(
        $koneksi,
        $tabel,
        array('foto_struk', 'foto_km', 'foto')
    );
}

function alur_siapkan_skema($koneksi)
{
    // 1. Persetujuan Driver dan perkiraan jarak pada dt_peminjaman.
    alur_tambah_kolom(
        $koneksi,
        'dt_peminjaman',
        'acc_driver',
        "varchar(1) NOT NULL DEFAULT 'P'",
        'status'
    );
    alur_tambah_kolom(
        $koneksi,
        'dt_peminjaman',
        'jarak_km',
        'decimal(10,2) DEFAULT NULL',
        'tujuan'
    );

    // 3. Jenis tugas dan lokasi jemput.
    //
    // Dua kolom ini dipakai form penugasan Driver: "Jenis Tugas" (mis.
    // Pengantaran Dokumen) dan titik awal perjalanan (mis. UP3 Magelang).
    // Keduanya opsional, jadi baris lama tetap utuh.
    alur_tambah_kolom(
        $koneksi,
        'dt_peminjaman',
        'jenis_tugas',
        'varchar(50) DEFAULT NULL',
        'tujuan'
    );
    alur_tambah_kolom(
        $koneksi,
        'dt_peminjaman',
        'lokasi_jemput',
        'varchar(100) DEFAULT NULL',
        'tujuan'
    );

    // 4. Jam rencana mulai dan selesai.
    //
    // `peminjaman.php` hanya menyimpan tanggal, padahal form pengajuan User
    // sudah menanyakan jamnya. Dua kolom ini menyimpan jam rencananya supaya
    // Driver melihat jadwal lengkap di form penugasannya.
    alur_tambah_kolom(
        $koneksi,
        'dt_peminjaman',
        'jam_mulai',
        'time DEFAULT NULL',
        'tanggal_mulai'
    );
    alur_tambah_kolom(
        $koneksi,
        'dt_peminjaman',
        'jam_selesai',
        'time DEFAULT NULL',
        'tanggal_selesai'
    );

    // 2. Tabel pengisian BBM. Penambahan kolom ini yang membuat pengajuan
    // Driver bisa punya status dan terhubung ke perjalanannya.
    //
    // `status` memakai nilai bawaan 'B' (sudah diisi) supaya baris lama
    // tetap dibaca sebagai pengisian yang sudah terjadi.
    alur_tambah_kolom(
        $koneksi,
        'dt_transaksi_bbm',
        'kd_peminjaman',
        'varchar(20) DEFAULT NULL',
        'kd_kendaraan'
    );
    alur_tambah_kolom(
        $koneksi,
        'dt_transaksi_bbm',
        'kd_user',
        'varchar(6) DEFAULT NULL',
        'kd_driver'
    );
    alur_tambah_kolom(
        $koneksi,
        'dt_transaksi_bbm',
        'status',
        "varchar(1) NOT NULL DEFAULT 'P'",
        'Keterangan'
    );
    alur_tambah_kolom(
        $koneksi,
        'dt_transaksi_bbm',
        'indikator',
        'decimal(5,2) DEFAULT NULL',
        'liter'
    );
    alur_tambah_kolom(
        $koneksi,
        'dt_transaksi_bbm',
        'foto_indikator',
        'varchar(255) DEFAULT NULL',
        'foto_km'
    );
    alur_tambah_kolom(
        $koneksi,
        'dt_transaksi_bbm',
        'foto_struk',
        'varchar(255) DEFAULT NULL',
        'foto_indikator'
    );
    alur_tambah_indeks($koneksi, 'dt_transaksi_bbm', 'ix_trx_bbm_peminjaman', 'kd_peminjaman');
    alur_tambah_indeks($koneksi, 'dt_transaksi_bbm', 'ix_trx_bbm_driver', 'kd_driver');

    // 3. Tabel pengisian daya listrik. Sama seperti BBM, hanya menambah
    //    kolom yang belum ada.
    alur_tambah_kolom(
        $koneksi,
        'dt_transaksi_charging',
        'kd_peminjaman',
        'varchar(20) DEFAULT NULL',
        'kd_kendaraan'
    );
    alur_tambah_kolom(
        $koneksi,
        'dt_transaksi_charging',
        'kd_user',
        'varchar(6) DEFAULT NULL',
        'kd_driver'
    );
    alur_tambah_kolom(
        $koneksi,
        'dt_transaksi_charging',
        'status',
        "varchar(1) NOT NULL DEFAULT 'P'",
        'keterangan'
    );
    alur_tambah_kolom(
        $koneksi,
        'dt_transaksi_charging',
        'indikator',
        'decimal(5,2) DEFAULT NULL',
        'kwh'
    );
    alur_tambah_kolom(
        $koneksi,
        'dt_transaksi_charging',
        'foto_indikator',
        'varchar(255) DEFAULT NULL',
        'foto'
    );
    alur_tambah_kolom(
        $koneksi,
        'dt_transaksi_charging',
        'foto_struk',
        'varchar(255) DEFAULT NULL',
        'foto_indikator'
    );
    alur_tambah_indeks($koneksi, 'dt_transaksi_charging', 'ix_trx_chg_peminjaman', 'kd_peminjaman');
    alur_tambah_indeks($koneksi, 'dt_transaksi_charging', 'ix_trx_chg_driver', 'kd_driver');

    // 5. Pelacakan perjalanan untuk peta.
    //
    // Tiga kolom di dt_peminjaman menyimpan titik jemput dan tujuan yang
    // dipilih User di form pengajuan (dulu hanya teks, jadi peta tidak
    // punya titik awal). Tiga kolom di dt_perjalanan menyimpan posisi
    // terkini kendaraan beserta waktu pembaruannya. Semuanya NULL-able,
    // jadi peminjaman lama dan perjalanan yang tidak dilacak tetap utuh.
    alur_tambah_kolom($koneksi, 'dt_peminjaman', 'lat_jemput', 'decimal(10,7) DEFAULT NULL', 'lokasi_jemput');
    alur_tambah_kolom($koneksi, 'dt_peminjaman', 'lng_jemput', 'decimal(10,7) DEFAULT NULL', 'lat_jemput');
    alur_tambah_kolom($koneksi, 'dt_peminjaman', 'lat_tujuan', 'decimal(10,7) DEFAULT NULL', 'tujuan');
    alur_tambah_kolom($koneksi, 'dt_peminjaman', 'lng_tujuan', 'decimal(10,7) DEFAULT NULL', 'lat_tujuan');
    alur_tambah_kolom($koneksi, 'dt_perjalanan', 'lat_posisi', 'decimal(10,7) DEFAULT NULL', 'keterangan');
    alur_tambah_kolom($koneksi, 'dt_perjalanan', 'lng_posisi', 'decimal(10,7) DEFAULT NULL', 'lat_posisi');
    alur_tambah_kolom($koneksi, 'dt_perjalanan', 'posisi_diperbarui', 'datetime DEFAULT NULL', 'lng_posisi');

    // Peminjaman tanpa driver (motor) tidak memiliki driver bertugas,
    // jadi kolom kd_driver harus mengizinkan NULL.
    try {
        alur_exec(
            $koneksi,
            "ALTER TABLE `dt_perjalanan` MODIFY `kd_driver` varchar(20) DEFAULT NULL"
        );
    } catch (Exception $e) {
        // Abaikan jika tidak diizinkan atau sudah nullable.
    }

    // Jejak GPS: satu baris per kiriman lokasi Driver, dipakai peta
    // menggambar jalur yang benar-benar dilalui (bukan rute rencana).
    alur_exec(
        $koneksi,
        "CREATE TABLE IF NOT EXISTS `dt_perjalanan_jejak` (
            `id_jejak` int(11) NOT NULL AUTO_INCREMENT,
            `kd_perjalanan` varchar(20) NOT NULL,
            `lat` decimal(10,7) NOT NULL,
            `lng` decimal(10,7) NOT NULL,
            `diperbarui_pada` datetime NOT NULL,
            PRIMARY KEY (`id_jejak`),
            KEY `idx_jejak_perjalanan` (`kd_perjalanan`, `diperbarui_pada`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4"
    );
}

/* ------------------------------------------------------------------ */
/* Input                                                               */
/* ------------------------------------------------------------------ */

$method = isset($_SERVER['REQUEST_METHOD']) ? $_SERVER['REQUEST_METHOD'] : 'GET';
$body = array();
if ($method === 'POST') {
    $raw = file_get_contents('php://input');
    $decoded = json_decode($raw, true);
    if (is_array($decoded)) {
        $body = $decoded;
    } else {
        $body = $_POST;
    }
}

$aksi = alur_teks(
    isset($body['aksi']) ? $body['aksi'] : (isset($_GET['aksi']) ? $_GET['aksi'] : '')
);

$koneksi = alur_koneksi();
if ($koneksi === null) {
    alur_balasan(false, 'Koneksi database tidak tersedia.', null, 500);
}

try {
    alur_siapkan_skema($koneksi);
} catch (Exception $e) {
    alur_balasan(false, 'Skema database belum siap: ' . $e->getMessage(), null, 500);
}

/* ------------------------------------------------------------------ */
/* Tabel pengisian                                                     */
/* ------------------------------------------------------------------ */
/* Pengajuan Driver memakai tabel yang sudah ada supaya tabel yang      */
/* sudah tampil di Admin ikut menampilkan foto buktinya.                 */

const TABEL_BBM = 'dt_transaksi_bbm';
const TABEL_LISTRIK = 'dt_transaksi_charging';

/** Nama tabel dan kolom kodenya untuk satu jenis energi. */
function alur_tabel_energi($energi)
{
    return $energi === 'listrik'
        ? array('tabel' => TABEL_LISTRIK, 'kolom_kode' => 'kd_charging')
        : array('tabel' => TABEL_BBM, 'kolom_kode' => 'kd_transaksi_bbm');
}

/** Membuat kode transaksi baru yang belum dipakai. */
function alur_kode_transaksi($koneksi, $tabel, $kolomKode, $prefix)
{
    $terakhir = alur_satu(
        $koneksi,
        "SELECT MAX(`$kolomKode`) AS kode FROM `$tabel`"
    );

    $angka = 0;
    if ($terakhir && $terakhir['kode']) {
        $bagian = substr((string) $terakhir['kode'], strlen($prefix));
        if (is_numeric($bagian)) {
            $angka = (int) $bagian;
        }
    }

    do {
        $angka++;
        $kode = $prefix . str_pad((string) $angka, 3, '0', STR_PAD_LEFT);
    } while (alur_satu(
        $koneksi,
        "SELECT `$kolomKode` FROM `$tabel` WHERE `$kolomKode` = ? LIMIT 1",
        array($kode)
    ));

    return $kode;
}

/* ------------------------------------------------------------------ */
/* ACTIONS                                                             */
/* ------------------------------------------------------------------ */

/**
 * Driver menerima penugasannya.
 *
 * Pemeriksaan status ada di server: peminjaman harus sudah disetujui Admin
 * (`status = 'D'`) dan drivernya harus cocok dengan akun yang sedang login.
 */
function alur_terima($koneksi, $body)
{
    $kdPeminjaman = alur_teks(isset($body['kd_peminjaman']) ? $body['kd_peminjaman'] : '');
    $kdDriver = alur_teks(isset($body['kd_driver']) ? $body['kd_driver'] : '');
    $kdUser = alur_teks(isset($body['kd_user']) ? $body['kd_user'] : '');

    if ($kdPeminjaman === '') {
        alur_balasan(false, 'Nomor peminjaman tidak tersedia.');
    }
    if ($kdDriver === '') {
        alur_balasan(false, 'Kode driver tidak tersedia.');
    }

    // Akun harus terbukti milik driver peminjaman ini.
    //
    // Peminjaman sendiri sudah diikat ke `$kdDriver` pada pemeriksaan di
    // bawah — sama seperti aksi `pengajuan` dan `mulai`, yang tidak
    // memeriksa akun sama sekali. Pemeriksaan ini hanya lapisan tambahan,
    // jadi tidak boleh menghalangi akun yang tautannya belum terisi di
    // `dt_user.kd_driver`: tautan itu belum selalu terisi (akun bisa dibuat
    // sebelum dihubungkan ke `dt_driver`), dan aplikasi juga menyelesaikan
    // kode driver lewat nama serta nomor telepon. Kalau identitas akun
    // cocok dengan baris `dt_driver` yang dituju, tautannya ditulis balik
    // supaya pemeriksaan berikutnya langsung lulus.
    if ($kdUser !== '') {
        $akun = alur_satu(
            $koneksi,
            "SELECT kd_driver, nama, no_telp FROM dt_user WHERE kd_user = ? LIMIT 1",
            array($kdUser)
        );

        if ($akun && alur_teks($akun['kd_driver']) !== $kdDriver) {
            $driver = alur_satu(
                $koneksi,
                "SELECT nama, no_telp FROM dt_driver WHERE kd_driver = ? LIMIT 1",
                array($kdDriver)
            );

            $telpAkun = alur_teks($akun['no_telp']);
            $namaAkun = alur_teks($akun['nama']);
            $telpDriver = $driver ? alur_teks($driver['no_telp']) : '';
            $namaDriver = $driver ? alur_teks($driver['nama']) : '';

            $telpCocok = $telpAkun !== '' && $telpAkun === $telpDriver;
            $namaCocok = $namaAkun !== '' && $namaAkun === $namaDriver;

            if ($telpCocok || $namaCocok) {
                alur_exec(
                    $koneksi,
                    "UPDATE dt_user SET kd_driver = ? WHERE kd_user = ?",
                    array($kdDriver, $kdUser)
                );
            }
        }
    }

    $pinjaman = alur_satu(
        $koneksi,
        "SELECT kd_peminjaman, kd_driver, status, acc_driver
           FROM dt_peminjaman WHERE kd_peminjaman = ? LIMIT 1",
        array($kdPeminjaman)
    );
    if (!$pinjaman) {
        alur_balasan(false, 'Peminjaman tidak ditemukan.', null, 404);
    }
    if ($pinjaman['kd_driver'] !== $kdDriver) {
        alur_balasan(false, 'Peminjaman ini bukan milik driver tersebut.', null, 403);
    }
    if ($pinjaman['status'] !== 'D') {
        alur_balasan(false, 'Peminjaman belum disetujui Admin.');
    }

    alur_exec(
        $koneksi,
        "UPDATE dt_peminjaman SET acc_driver = 'D' WHERE kd_peminjaman = ?",
        array($kdPeminjaman)
    );

    alur_balasan(true, 'Penugasan diterima.', array(
        'kd_peminjaman' => $kdPeminjaman,
        'acc_driver' => 'D',
    ));
}

/**
 * Driver mengajukan pengisian BBM atau daya.
 *
 * Pengajuan disimpan di tabel pengisian yang sudah ada, dengan status 'P'
 * (menunggu persetujuan). Foto bukti disimpan di kolom foto tabel itu,
 * sehingga tabel yang sudah tampil di Admin langsung menampilkannya.
 */
function alur_pengajuan($koneksi, $body)
{
    $kdPeminjaman = alur_teks(isset($body['kd_peminjaman']) ? $body['kd_peminjaman'] : '');
    $kdDriver = alur_teks(isset($body['kd_driver']) ? $body['kd_driver'] : '');
    $kdUser = alur_teks(isset($body['kd_user']) ? $body['kd_user'] : '');
    $energi = alur_teks(isset($body['energi']) ? $body['energi'] : 'bbm', 'bbm');
    $fotoIndikator = alur_teks(isset($body['foto']) ? $body['foto'] : '');
    $keterangan = alur_teks(isset($body['catatan']) ? $body['catatan'] : '');

    if ($kdPeminjaman === '') {
        alur_balasan(false, 'Nomor peminjaman tidak tersedia.');
    }
    if ($energi !== 'bbm' && $energi !== 'listrik') {
        alur_balasan(false, 'Jenis energi tidak dikenal.');
    }
    if ($fotoIndikator === '') {
        // Foto indikator adalah bukti utama, jadi wajib ada.
        alur_balasan(false, 'Foto indikator wajib diunggah.');
    }

    $pinjaman = alur_satu(
        $koneksi,
        "SELECT p.kd_peminjaman, p.kd_kendaraan, p.kd_driver, p.kd_user, p.status, p.acc_driver,
                COALESCE(j.jenis_kendaraan, k.jenis, '') AS jenis_kendaraan
           FROM dt_peminjaman p
           LEFT JOIN dt_kendaraan k ON p.kd_kendaraan = k.kd_kendaraan
           LEFT JOIN dt_jenis_kendaraan j ON j.kd_jenis_kendaraan = k.jenis
          WHERE p.kd_peminjaman = ? LIMIT 1",
        array($kdPeminjaman)
    );
    if (!$pinjaman) {
        alur_balasan(false, 'Peminjaman tidak ditemukan.', null, 404);
    }

    $jk = strtolower(trim((string) ($pinjaman['jenis_kendaraan'] ?? '')));
    $isMotor = strpos($jk, 'motor') !== false || strpos($jk, 'k001') !== false;

    // Peminjaman MOBIL: Pencatatan BBM/listrik tetap menjadi tanggung jawab driver.
    // Jika diajukan tanpa driver (atau oleh user peminjam), tolak.
    if (!$isMotor) {
        if ($kdDriver === '' || empty($pinjaman['kd_driver'])) {
            alur_balasan(false, 'Pencatatan BBM mobil merupakan tanggung jawab driver, bukan peminjam.', null, 403);
        }
    }

    // Peminjaman berdriver divalidasi lewat kd_driver + acc_driver.
    // Peminjaman tanpa driver (motor) divalidasi lewat kd_user, karena
    // tidak ada driver yang bertugas dan acc_driver tidak dipakai.
    $adaDriver = alur_teks($pinjaman['kd_driver']) !== '';
    if ($adaDriver) {
        if ($pinjaman['kd_driver'] !== $kdDriver) {
            alur_balasan(false, 'Peminjaman ini bukan milik driver tersebut.', null, 403);
        }
        if ($pinjaman['acc_driver'] !== 'D') {
            alur_balasan(false, 'Terima penugasan sebelum mengajukan pengisian.');
        }
    } else {
        if ($kdUser === '') {
            alur_balasan(false, 'Pengguna tidak dikenal.', null, 403);
        }
        if (alur_teks($pinjaman['kd_user']) !== $kdUser) {
            alur_balasan(false, 'Peminjaman ini bukan milik pengguna tersebut.', null, 403);
        }
    }
    if ($pinjaman['status'] !== 'D') {
        alur_balasan(false, 'Peminjaman belum disetujui Admin.');
    }

    $tabel = alur_tabel_energi($energi);
    $kolomKode = $tabel['kolom_kode'];

    // Cegah pengajuan ganda untuk perjalanan yang sama. Untuk peminjaman
    // tanpa driver, baris disimpan dengan kd_driver NULL atau kosong, jadi
    // pencariannya dibuat cocok untuk kedua kasus.
    $sudah = alur_satu(
        $koneksi,
        "SELECT `$kolomKode` FROM `{$tabel['tabel']}`
          WHERE kd_peminjaman = ? AND status IN ('P','D')
          LIMIT 1",
        array($kdPeminjaman)
    );
    if ($sudah) {
        alur_balasan(false, 'Sudah ada pengajuan pengisian untuk perjalanan ini.', $sudah);
    }

    $indikator = alur_angka(isset($body['indikator']) ? $body['indikator'] : null);
    $liter = alur_angka(isset($body['liter']) ? $body['liter'] : null);
    $kwh = alur_angka(isset($body['kwh']) ? $body['kwh'] : null);
    $kode = alur_kode_transaksi(
        $koneksi,
        $tabel['tabel'],
        $kolomKode,
        $energi === 'listrik' ? 'CHG' : 'TRX'
    );

    // Nama kolom status dan foto mengikuti yang benar-benar ada di database,
    // supaya panel admin membaca data yang sama.
    $kolomStatus = alur_kolom_status($koneksi, $tabel['tabel']);
    $kolomFoto = alur_kolom_foto_indikator($koneksi, $tabel['tabel']);
    $kolomKode = alur_kolom_ada($koneksi, $tabel['tabel'], array('status'));

    // Nilai status yang ditulis menyesuaikan kolomnya:
    //   - `status_verifikasi` varchar(20) -> teks milik panel ('Menunggu')
    //   - `status` varchar(1)               -> kode satu huruf ('P')
    $nilaiStatusPanel = alur_nilai_status(
        $koneksi,
        $tabel['tabel'],
        'P',
        'Menunggu'
    );
    $nilaiKode = 'P';

    // Foto indikator disimpan sebagai URL lengkap supaya panel bisa
    // menampilkannya langsung, bukan hanya nama berkasnya.
    //
    // Bukti odometer sengaja belum ditulis saat pengajuan: kolomnya
    // (`foto_struk`) baru diisi saat perjalanan ditutup, jadi panel
    // menampilkannya sebagai "Belum ada foto" sampai saat itu.
    $urlFoto = alur_url_upload($fotoIndikator);

    // Catatan driver disimpan di kolom Keterangan yang panjangnya terbatas.
    $catatanPanel = mb_substr($keterangan, 0, 140);

    if ($energi === 'listrik') {
        // Tabel daya listrik: tarif diambil dari master, dan kWh yang
        // diajukan Driver langsung disimpan. Biayanya dihitung dari tarif
        // per kWh di master.
        //
        // Tarif yang dipilih Driver dipakai kalau kodenya ada di master.
        // Kalau tidak, dipakai tarif aktif yang paling baru.
        $kdTarifDiminta = alur_teks(
            isset($body['kd_tarif']) ? $body['kd_tarif'] : ''
        );

        $tarif = null;
        if ($kdTarifDiminta !== '') {
            $tarif = alur_satu(
                $koneksi,
                "SELECT kd_tarif, tarif_per_kwh FROM dt_tarif_listrik
                  WHERE kd_tarif = ? LIMIT 1",
                array($kdTarifDiminta)
            );
        }
        if (!$tarif) {
            $tarif = alur_satu(
                $koneksi,
                "SELECT kd_tarif, tarif_per_kwh FROM dt_tarif_listrik
                  ORDER BY (status = 'A') DESC, id_tarif DESC LIMIT 1"
            );
        }

        $kdTarif = $tarif ? $tarif['kd_tarif'] : 'TARIF001';
        $tarifPerKwh = $tarif ? (float) $tarif['tarif_per_kwh'] : 0;
        $kwhFinal = $kwh === null ? 0 : $kwh;

        // Kolom `foto` (bukti) pada skema lama tidak dipakai lagi: bukti
        // pengisian tersimpan di `foto_indikator`, dan menulis nama kolom
        // yang tidak ada membuat INSERT pengajuan gagal.
        $kolom = "kd_charging, kd_kendaraan, kd_driver, kd_peminjaman, kd_user,
                  kd_tarif, tanggal_charging, jam_charging, kwh, rupiah,
                  keterangan, `$kolomFoto`, `$kolomStatus`, indikator";
        $nilai = "?, ?, ?, ?, ?, ?, CURDATE(), CURTIME(), ?, ?, ?, ?, ?, ?";
        $args = array(
            $kode,
            $pinjaman['kd_kendaraan'],
            // Kolom kd_driver di tabel listrik ber-FK ke dt_driver, jadi
            // peminjaman tanpa driver harus menyimpan NULL, bukan string
            // kosong (INSERT-nya ditolak).
            $adaDriver ? $kdDriver : null,
            $kdPeminjaman,
            $kdUser,
            $kdTarif,
            $kwhFinal,
            $kwhFinal * $tarifPerKwh,
            $catatanPanel,
            $urlFoto,
            $nilaiStatusPanel,
            $indikator,
        );

        // Kolom kode hanya ditambahkan kalau kolomnya beda dari kolom status.
        // Di tabel listrik keduanya menunjuk `status`, jadi menambahkannya
        // lagi akan membuat kolom itu dobel.
        if ($kolomKode !== null && $kolomKode !== $kolomStatus) {
            $kolom .= ", `$kolomKode`";
            $nilai .= ', ?';
            $args[] = $nilaiKode;
        }

        alur_exec(
            $koneksi,
            "INSERT INTO `dt_transaksi_charging` ($kolom) VALUES ($nilai)",
            $args
        );
    } else {
        // Tabel BBM. Bukti pengisian disimpan di kolom foto indikator yang
        // berisi URL lengkap, supaya tabel yang sudah tampil di Admin
        // langsung menampilkannya; bukti odometer menyusul di `foto_struk`
        // ketika perjalanan ditutup.
        $kdBbm = alur_teks(isset($body['kd_bbm']) ? $body['kd_bbm'] : '', 'BBM001');
        $harga = alur_satu(
            $koneksi,
            "SELECT harga_bbm FROM dt_bbm WHERE kd_bbm = ? LIMIT 1",
            array($kdBbm)
        );
        $hargaBbm = $harga ? (float) $harga['harga_bbm'] : 0;
        // Kolom `liter` di `dt_transaksi_bbm` bertipe int(10) — berbeda dari
        // tabel listrik yang memakai desimal. Jumlah liter dibulatkan dulu
        // supaya penulisan tidak ditolak (mode strict) atau terpotong
        // diam-diam (mode longgar).
        $literFinal = $liter === null ? 0 : (int) round($liter);

        // Kolom `foto_km` (bukti odometer) pada skema lama tidak dipakai
        // lagi: bukti odometer baru ditulis ke `foto_struk` saat perjalanan
        // ditutup. Menulis nama kolom yang tidak ada membuat INSERT
        // pengajuan BBM gagal.
        $kolom = "kd_transaksi_bbm, kd_kendaraan, kd_driver, kd_peminjaman, kd_user,
                  kd_bbm, km, liter, rupiah, tanggal_bbm, jam_bbm,
                  Keterangan, `$kolomFoto`, `$kolomStatus`, indikator";
        $nilai = "?, ?, ?, ?, ?, ?, 0, ?, ?, CURDATE(), CURTIME(), ?, ?, ?, ?";
        $args = array(
            $kode,
            $pinjaman['kd_kendaraan'],
            $kdDriver,
            $kdPeminjaman,
            $kdUser,
            $kdBbm,
            $literFinal,
            $literFinal * $hargaBbm,
            $catatanPanel,
            $urlFoto,
            $nilaiStatusPanel,
            $indikator,
        );

        // Sama seperti tabel listrik: kolom kode hanya ditambahkan kalau
        // berbeda dari kolom status.
        if ($kolomKode !== null && $kolomKode !== $kolomStatus) {
            $kolom .= ", `$kolomKode`";
            $nilai .= ', ?';
            $args[] = $nilaiKode;
        }

        alur_exec(
            $koneksi,
            "INSERT INTO `dt_transaksi_bbm` ($kolom) VALUES ($nilai)",
            $args
        );
    }

    alur_balasan(true, 'Pengajuan pengisian tersimpan dan menunggu persetujuan Admin.', array(
        'kd_pengisian' => $kode,
        'kd_peminjaman' => $kdPeminjaman,
        'energi' => $energi,
        'status' => 'P',
        'tanggal' => date('Y-m-d'),
    ));
}

/** Admin menyetujui pengajuan pengisian. */
/**
 * Pengisian BBM Mandiri oleh Driver (tanpa penugasan / peminjaman dari Admin).
 */
function alur_pengajuan_mandiri($koneksi, $body)
{
    $kdDriver = alur_teks(isset($body['kd_driver']) ? $body['kd_driver'] : '');
    $kdKendaraan = alur_teks(isset($body['kd_kendaraan']) ? $body['kd_kendaraan'] : '');
    $kdUser = alur_teks(isset($body['kd_user']) ? $body['kd_user'] : '');
    $energi = alur_teks(isset($body['energi']) ? $body['energi'] : 'bbm');
    $foto = alur_teks(isset($body['foto']) ? $body['foto'] : (isset($body['foto_indikator']) ? $body['foto_indikator'] : ''));
    $fotoStruk = alur_teks(isset($body['foto_struk']) ? $body['foto_struk'] : '');
    $keterangan = alur_teks(isset($body['catatan']) ? $body['catatan'] : (isset($body['keterangan']) ? $body['keterangan'] : ''));
    $km = alur_angka(isset($body['km']) ? $body['km'] : 0);
    $indikator = alur_angka(isset($body['indikator']) ? $body['indikator'] : null);

    if ($kdDriver === '') {
        alur_balasan(false, 'Kode driver tidak tersedia.');
    }
    if ($kdKendaraan === '') {
        alur_balasan(false, 'Kode kendaraan tidak tersedia.');
    }
    if ($foto === '') {
        alur_balasan(false, 'Foto bukti pengisian wajib diunggah.');
    }

    if ($energi === 'listrik') {
        $kwh = alur_angka(isset($body['kwh']) ? $body['kwh'] : (isset($body['liter']) ? $body['liter'] : null));
        if ($kwh === null || $kwh <= 0) {
            alur_balasan(false, 'Jumlah daya listrik (kWh) harus lebih dari 0.');
        }

        $kdTarif = alur_teks(isset($body['kd_tarif']) ? $body['kd_tarif'] : '', 'TARIF001');
        $tabel = TABEL_LISTRIK;
        $kolomKode = 'kd_charging';
        $kode = alur_kode_transaksi($koneksi, $tabel, $kolomKode, 'CHG');

        $kolomStatus = alur_kolom_status($koneksi, $tabel);
        $kolomFoto = alur_kolom_foto_indikator($koneksi, $tabel);
        $kolomKodeStatus = alur_kolom_ada($koneksi, $tabel, array('status'));

        $nilaiStatusPanel = alur_nilai_status($koneksi, $tabel, 'P', 'Menunggu');
        $nilaiKode = 'P';
        $urlFoto = alur_url_upload($foto);

        $tarif = alur_satu(
            $koneksi,
            "SELECT kd_tarif, tarif_per_kwh FROM dt_tarif_listrik WHERE kd_tarif = ? LIMIT 1",
            array($kdTarif)
        );
        if (!$tarif) {
            $tarif = alur_satu(
                $koneksi,
                "SELECT kd_tarif, tarif_per_kwh FROM dt_tarif_listrik ORDER BY (status = 'A') DESC, id_tarif DESC LIMIT 1"
            );
        }
        $tarifPerKwh = $tarif ? (float) $tarif['tarif_per_kwh'] : 0;
        if ($tarifPerKwh <= 0 && isset($body['tarif_per_kwh']) && is_numeric($body['tarif_per_kwh'])) {
            $tarifPerKwh = (float) $body['tarif_per_kwh'];
        }
        $totalRupiah = (int) round($kwh * $tarifPerKwh);
        $catatanPanel = mb_substr($keterangan !== '' ? $keterangan : 'Pengisian Listrik Mandiri Driver', 0, 140);

        $kolom = "kd_charging, kd_kendaraan, kd_driver, kd_peminjaman, kd_user,
                  kd_tarif, tanggal_charging, jam_charging, kwh, rupiah,
                  keterangan, `{$kolomFoto}`, `{$kolomStatus}`, indikator";
        $nilai = "?, ?, ?, NULL, ?, ?, CURDATE(), CURTIME(), ?, ?, ?, ?, ?, ?";
        $args = array(
            $kode,
            $kdKendaraan,
            $kdDriver,
            $kdUser !== '' ? $kdUser : null,
            $kdTarif,
            $kwh,
            $totalRupiah,
            $catatanPanel,
            $urlFoto,
            $nilaiStatusPanel,
            $indikator,
        );

        if ($kolomKodeStatus !== null && $kolomKodeStatus !== '' && $kolomKodeStatus !== $kolomStatus) {
            $kolom .= ", `{$kolomKodeStatus}`";
            $nilai .= ', ?';
            $args[] = $nilaiKode;
        }

        $kolomStruk = alur_foto_tulis($koneksi, $tabel);
        if ($fotoStruk !== '' && $kolomStruk !== null && $kolomStruk !== '' && $kolomStruk !== $kolomFoto) {
            $urlFotoStruk = alur_url_upload($fotoStruk);
            if ($urlFotoStruk !== '') {
                $kolom .= ", `{$kolomStruk}`";
                $nilai .= ', ?';
                $args[] = $urlFotoStruk;
            }
        }

        alur_exec(
            $koneksi,
            "INSERT INTO `dt_transaksi_charging` ($kolom) VALUES ($nilai)",
            $args
        );

        alur_balasan(true, 'Pengisian daya listrik mandiri berhasil disimpan.', array(
            'kd_pengisian' => $kode,
            'kd_charging' => $kode,
            'kd_peminjaman' => '',
            'kd_kendaraan' => $kdKendaraan,
            'kd_driver' => $kdDriver,
            'energi' => 'listrik',
            'status' => 'P',
            'kwh' => $kwh,
            'rupiah' => $totalRupiah,
            'tanggal' => date('Y-m-d'),
            'jam' => date('H:i:s'),
        ));
    }

    $kdBbm = alur_teks(isset($body['kd_bbm']) ? $body['kd_bbm'] : '', 'BBM001');
    $liter = alur_angka(isset($body['liter']) ? $body['liter'] : null);
    if ($liter === null || $liter <= 0) {
        alur_balasan(false, 'Jumlah liter harus lebih dari 0.');
    }
    if ($foto === '') {
        alur_balasan(false, 'Foto bukti pengisian BBM wajib diunggah.');
    }

    $tabel = TABEL_BBM;
    $kolomKode = 'kd_transaksi_bbm';
    $kode = alur_kode_transaksi($koneksi, $tabel, $kolomKode, 'TRX');

    $kolomStatus = alur_kolom_status($koneksi, $tabel);
    $kolomFoto = alur_kolom_foto_indikator($koneksi, $tabel);
    $kolomKodeStatus = alur_kolom_ada($koneksi, $tabel, array('status'));

    $nilaiStatusPanel = alur_nilai_status($koneksi, $tabel, 'P', 'Menunggu');
    $nilaiKode = 'P';
    $urlFoto = alur_url_upload($foto);

    $harga = alur_satu(
        $koneksi,
        "SELECT harga_bbm, jenis_bbm FROM dt_bbm WHERE kd_bbm = ? LIMIT 1",
        array($kdBbm)
    );
    $hargaBbm = $harga ? (float) $harga['harga_bbm'] : 0;
    if ($hargaBbm <= 0 && isset($body['harga_bbm']) && is_numeric($body['harga_bbm'])) {
        $hargaBbm = (float) $body['harga_bbm'];
    }
    $literFinal = (int) round($liter);
    $totalRupiah = (int) round($liter * $hargaBbm);

    $catatanPanel = mb_substr($keterangan !== '' ? $keterangan : 'Pengisian BBM Mandiri Driver', 0, 140);
    $kmFinal = $km !== null ? (int) round($km) : 0;

    $kolom = "kd_transaksi_bbm, kd_kendaraan, kd_driver, kd_peminjaman, kd_user,
              kd_bbm, km, liter, rupiah, tanggal_bbm, jam_bbm,
              Keterangan";
    $nilai = "?, ?, ?, NULL, ?, ?, ?, ?, ?, CURDATE(), CURTIME(), ?";
    $args = array(
        $kode,
        $kdKendaraan,
        $kdDriver,
        $kdUser !== '' ? $kdUser : null,
        $kdBbm,
        $kmFinal,
        $literFinal,
        $totalRupiah,
        $catatanPanel,
    );

    if ($kolomFoto !== null && $kolomFoto !== '') {
        $kolom .= ", `$kolomFoto`";
        $nilai .= ', ?';
        $args[] = $urlFoto;
    }

    $kolomStruk = alur_foto_tulis($koneksi, $tabel);
    if ($fotoStruk !== '' && $kolomStruk !== null && $kolomStruk !== '' && $kolomStruk !== $kolomFoto) {
        $urlFotoStruk = alur_url_upload($fotoStruk);
        if ($urlFotoStruk !== '') {
            $kolom .= ", `$kolomStruk`";
            $nilai .= ', ?';
            $args[] = $urlFotoStruk;
        }
    }

    if ($kolomStatus !== null && $kolomStatus !== '') {
        $kolom .= ", `$kolomStatus`";
        $nilai .= ', ?';
        $args[] = $nilaiStatusPanel;
    }

    if ($kolomKodeStatus !== null && $kolomKodeStatus !== '' && $kolomKodeStatus !== $kolomStatus) {
        $kolom .= ", `$kolomKodeStatus`";
        $nilai .= ', ?';
        $args[] = $nilaiKode;
    }

    $kolomIndikator = alur_kolom_ada($koneksi, $tabel, array('indikator'));
    if ($kolomIndikator !== null && $kolomIndikator !== '') {
        $kolom .= ", `$kolomIndikator`";
        $nilai .= ', ?';
        $args[] = $indikator;
    }

    alur_exec(
        $koneksi,
        "INSERT INTO `dt_transaksi_bbm` ($kolom) VALUES ($nilai)",
        $args
    );

    alur_balasan(true, 'Pengisian BBM mandiri berhasil disimpan.', array(
        'kd_pengisian' => $kode,
        'kd_transaksi_bbm' => $kode,
        'kd_peminjaman' => '',
        'kd_kendaraan' => $kdKendaraan,
        'kd_driver' => $kdDriver,
        'energi' => 'bbm',
        'status' => 'P',
        'liter' => $liter,
        'rupiah' => $totalRupiah,
        'tanggal' => date('Y-m-d'),
        'jam' => date('H:i:s'),
    ));
}

function alur_setujui($koneksi, $body)
{
    $kode = alur_teks(isset($body['kd_pengisian']) ? $body['kd_pengisian'] : '');
    if ($kode === '') {
        alur_balasan(false, 'Kode pengajuan tidak tersedia.');
    }

    $baris = alur_cari_pengajuan($koneksi, $kode);
    if (!$baris) {
        alur_balasan(false, 'Pengajuan tidak ditemukan.', null, 404);
    }
    if ($baris['status'] !== 'P') {
        alur_balasan(false, 'Pengajuan ini sudah diputuskan.');
    }

    alur_exec(
        $koneksi,
        "UPDATE `{$baris['tabel']}` SET `{$baris['kolom_status']}` = ? WHERE `{$baris['kolom_kode']}` = ?",
        array(
            alur_nilai_status($koneksi, $baris['tabel'], 'D', 'Disetujui'),
            $kode,
        )
    );

    // Kolom kode satu huruf ikut diperbarui supaya aplikasi membaca status
    // yang sama dengan panel.
    $kolomKode = alur_kolom_ada($koneksi, $baris['tabel'], array('status'));
    if ($kolomKode !== null && $kolomKode !== $baris['kolom_status']) {
        alur_exec(
            $koneksi,
            "UPDATE `{$baris['tabel']}` SET `$kolomKode` = ? WHERE `{$baris['kolom_kode']}` = ?",
            array('D', $kode)
        );
    }

    // Kirim notifikasi ke Driver bahwa pengisian disetujui
    try {
        $kdDriver = (string) ($baris['kd_driver'] ?? '');
        $driverUser = null;
        if ($kdDriver !== '') {
            $u = alur_satu($koneksi, "SELECT kd_user FROM dt_user WHERE kd_driver = ? OR kd_user = ? LIMIT 1", array($kdDriver, $kdDriver));
            if ($u && !empty($u['kd_user'])) {
                $driverUser = $u['kd_user'];
            }
        }
        if (!$driverUser) {
            $driverUser = $kdDriver;
        }
        if ($driverUser !== '') {
            alur_exec(
                $koneksi,
                "INSERT INTO dt_notifikasi (kd_notifikasi, kd_user, kd_peminjaman, judul, pesan, tipe, dibaca)
                 VALUES (?, ?, ?, 'Pengisian Disetujui', 'Pengajuan pengisian energi Anda telah disetujui Admin.', 'pengisian_disetujui', 0)",
                array(
                    'NOT' . date('YmdHis') . str_pad((string) random_int(0, 999), 3, '0', STR_PAD_LEFT),
                    $driverUser,
                    !empty($baris['kd_peminjaman']) ? $baris['kd_peminjaman'] : $kode,
                )
            );
        }
    } catch (Throwable $ignored) {}

    alur_balasan(true, 'Pengajuan pengisian disetujui.', array(
        'kd_pengisian' => $kode,
        'status' => 'D',
    ));
}

/** Admin menolak pengajuan pengisian, dengan alasan. */
function alur_tolak($koneksi, $body)
{
    $kode = alur_teks(isset($body['kd_pengisian']) ? $body['kd_pengisian'] : '');
    $catatan = alur_teks(isset($body['catatan_admin']) ? $body['catatan_admin'] : '');

    if ($kode === '') {
        alur_balasan(false, 'Kode pengajuan tidak tersedia.');
    }
    if ($catatan === '') {
        alur_balasan(false, 'Alasan penolakan wajib diisi.');
    }

    $baris = alur_cari_pengajuan($koneksi, $kode);
    if (!$baris) {
        alur_balasan(false, 'Pengajuan tidak ditemukan.', null, 404);
    }
    if ($baris['status'] !== 'P') {
        alur_balasan(false, 'Pengajuan ini sudah diputuskan.');
    }

    // Alasan penolakan disimpan di kolom milik panel supaya_driver dan Admin
    // melihat alasan yang sama.
    $kolomAlasan = alur_kolom_alasan($koneksi, $baris['tabel']);

    $sets = "`{$baris['kolom_status']}` = ?";
    $args = array(alur_nilai_status($koneksi, $baris['tabel'], 'T', 'Ditolak'));
    $kolomKode = alur_kolom_ada($koneksi, $baris['tabel'], array('status'));

    if ($kolomKode !== null && $kolomKode !== $baris['kolom_status']) {
        $sets .= ", `$kolomKode` = ?";
        $args[] = 'T';
    }
    if ($kolomAlasan !== null) {
        $sets .= ", `$kolomAlasan` = ?";
        $args[] = $catatan;
    }

    $args[] = $kode;

    alur_exec(
        $koneksi,
        "UPDATE `{$baris['tabel']}` SET $sets WHERE `{$baris['kolom_kode']}` = ?",
        $args
    );

    // Kirim notifikasi ke Driver bahwa pengisian ditolak
    try {
        $kdDriver = (string) ($baris['kd_driver'] ?? '');
        $driverUser = null;
        if ($kdDriver !== '') {
            $u = alur_satu($koneksi, "SELECT kd_user FROM dt_user WHERE kd_driver = ? OR kd_user = ? LIMIT 1", array($kdDriver, $kdDriver));
            if ($u && !empty($u['kd_user'])) {
                $driverUser = $u['kd_user'];
            }
        }
        if (!$driverUser) {
            $driverUser = $kdDriver;
        }
        if ($driverUser !== '') {
            alur_exec(
                $koneksi,
                "INSERT INTO dt_notifikasi (kd_notifikasi, kd_user, kd_peminjaman, judul, pesan, tipe, dibaca)
                 VALUES (?, ?, ?, 'Pengisian Ditolak', ?, 'pengisian_ditolak', 0)",
                array(
                    'NOT' . date('YmdHis') . str_pad((string) random_int(0, 999), 3, '0', STR_PAD_LEFT),
                    $driverUser,
                    !empty($baris['kd_peminjaman']) ? $baris['kd_peminjaman'] : $kode,
                    'Pengajuan pengisian energi Anda ditolak Admin.' . ($catatan !== '' ? ' Alasan: ' . $catatan : '')
                )
            );
        }
    } catch (Throwable $ignored) {}

    alur_balasan(true, 'Pengajuan ditolak.', array(
        'kd_pengisian' => $kode,
        'status' => 'T',
        'catatan_admin' => $catatan,
    ));
}

/** Mencari baris pengajuan di kedua tabel pengisian. */
function alur_cari_pengajuan($koneksi, $kode)
{
    foreach (array(TABEL_BBM, TABEL_LISTRIK) as $tabel) {
        $kolomKode = $tabel === TABEL_LISTRIK ? 'kd_charging' : 'kd_transaksi_bbm';
        $kolomStatus = alur_kolom_status($koneksi, $tabel);
        $kolomKodeSatu = alur_kolom_ada($koneksi, $tabel, array('status'));
        $selectKodeSatu = ($kolomKodeSatu !== null && $kolomKodeSatu !== $kolomStatus)
            ? ", `$kolomKodeSatu` AS status_kode"
            : '';

        $baris = alur_satu(
            $koneksi,
            "SELECT `$kolomKode` AS kd_pengisian, `$kolomStatus` AS status, kd_peminjaman, kd_driver, kd_kendaraan$selectKodeSatu
               FROM `$tabel` WHERE `$kolomKode` = ? LIMIT 1",
            array($kode)
        );
        if ($baris) {
            $baris['tabel'] = $tabel;
            $baris['kolom_kode'] = $kolomKode;
            $baris['kolom_status'] = $kolomStatus;
            // Nilai mentah kolom panel berupa teks ('Menunggu'), jadi
            // diterjemahkan dulu ke kode satu huruf. Jika kolom `status`
            // terpisah sudah bernilai 'D'/'S'/'T', ikut dipertimbangkan.
            $statusPanel = alur_status_ke_kode($baris['status']);
            $statusSatu = isset($baris['status_kode']) ? alur_status_ke_kode($baris['status_kode']) : $statusPanel;
            if ($statusPanel === 'S' || $statusSatu === 'S') {
                $baris['status'] = 'S';
            } elseif ($statusPanel === 'D' || $statusSatu === 'D') {
                $baris['status'] = 'D';
            } elseif ($statusPanel === 'T' || $statusSatu === 'T') {
                $baris['status'] = 'T';
            } else {
                $baris['status'] = 'P';
            }
            return $baris;
        }
    }
    return null;
}

/**
 * Driver memulai perjalanan.
 *
 * Syaratnya diperiksa di server: peminjaman disetujui, Driver sudah
 * menerimanya, dan ada pengajuan pengisian yang sudah disetujui.
 */
/**
 * Mengirim notifikasi "Perjalanan Selesai" ke Driver dan peminjam.
 *
 * Penerimanya:
 *   - Driver: akun `dt_user` yang `kd_driver`-nya sama, atau akun yang
 *     tercatat pada baris pengajuan pengisian.
 *   - Peminjam: akun pada `dt_peminjaman.kd_user`.
 *
 * Notifikasi gagal tidak boleh membatalkan penutupan perjalanan, jadi
 * kesalahannya ditelan diam-diam.
 */
function alur_notifikasi_selesai($koneksi, $kdPeminjaman, $kdDriver)
{
    try {
        $pinjaman = alur_satu(
            $koneksi,
            "SELECT kd_user, tujuan FROM dt_peminjaman WHERE kd_peminjaman = ? LIMIT 1",
            array($kdPeminjaman)
        );
        if (!$pinjaman) {
            return;
        }

        // Jarak tempuh dicatat di dt_perjalanan supaya pesannya punya angka.
        $perjalanan = alur_satu(
            $koneksi,
            "SELECT km_awal, km_akhir FROM dt_perjalanan
              WHERE kd_peminjaman = ? LIMIT 1",
            array($kdPeminjaman)
        );
        $jarak = 0.0;
        if ($perjalanan && $perjalanan['km_awal'] !== null && $perjalanan['km_akhir'] !== null) {
            $jarak = (float) $perjalanan['km_akhir'] - (float) $perjalanan['km_awal'];
        }

        $pesan = 'Perjalanan ke ' . $pinjaman['tujuan'] . ' sudah selesai';
        if ($jarak > 0) {
            $pesan .= ', jarak tempuh ' . rtrim(rtrim(number_format($jarak, 1, ',', '.'), '0'), ',') . ' km';
        }
        $pesan .= '.';

        $penerima = array();

        // Akun Driver.
        $akunDriver = alur_satu(
            $koneksi,
            "SELECT kd_user FROM dt_user WHERE kd_driver = ? AND kd_user IS NOT NULL LIMIT 1",
            array($kdDriver)
        );
        if ($akunDriver && $akunDriver['kd_user'] !== '') {
            $penerima[] = $akunDriver['kd_user'];
        }

        // Akun peminjam.
        if ($pinjaman['kd_user'] !== '') {
            $penerima[] = $pinjaman['kd_user'];
        }

        // Akun Admin.
        $penerima[] = 'USR001';

        $penerima = array_values(array_unique($penerima));

        foreach ($penerima as $kdUser) {
            // "NOT" + timestamp + nomor urut, pas 20 karakter.
            alur_exec(
                $koneksi,
                "INSERT INTO dt_notifikasi
                   (kd_notifikasi, kd_user, kd_peminjaman, judul, pesan, tipe, dibaca)
                 VALUES (?, ?, ?, ?, ?, 'PERJALANAN_SELESAI', 0)",
                array(
                    'NOT' . date('YmdHis') . str_pad((string) random_int(0, 999), 3, '0', STR_PAD_LEFT),
                    $kdUser,
                    $kdPeminjaman,
                    'Perjalanan Selesai',
                    $pesan,
                )
            );
        }
    } catch (Throwable $e) {
        // Notifikasi gagal tidak membatalkan penutupan perjalanan. Kesalahannya
        // dicatat supaya bisa ditelusuri di log PHP.
        error_log('Gagal membuat notifikasi perjalanan selesai: ' . $e->getMessage());
    }
}

/**
 * Memeriksa apakah pengajuan pengisian sebuah perjalanan sudah disetujui.
 *
 * Dua tabel memakai dua representasi berbeda:
 *
 * - `dt_transaksi_bbm` punya kolom status teks `status_verifikasi`, yang
 *   justru yang ditulis panel admin (`adminpanel.php`). Panel tidak menyentuh
 *   kolom status kode satu huruf, jadi kolom itu bisa masih 'P' walaupun
 *   pengajuannya sudah disetujui.
 * - `dt_transaksi_charging` tidak punya `status_verifikasi`, jadi statusnya
 *   hanya ada di kolom kode satu huruf.
 *
 * Karena itu keduanya diperiksa: kalau salah satu menyatakan disetujui,
 * perjalanan boleh dimulai.
 *
 * @return array|null Baris pengajuannya, atau null kalau belum disetujui.
 */
function alur_pengisian_disetujui($koneksi, $kdPeminjaman, $kdDriver)
{
    $adaVerifikasi = alur_kolom_ada(
        $koneksi,
        TABEL_BBM,
        array('status_verifikasi')
    );

    // Untuk peminjaman tanpa driver (motor), baris pengisian disimpan dengan
    // `kd_driver` NULL (kolom ber-FK) atau string kosong (kolom NOT NULL).
    // Klausa `(? = '' AND kd_driver IS NULL)` membuat pencarian tetap cocok
    // untuk kedua kasus itu, sekaligus tidak mengubah perilaku peminjaman
    // berdriver (kodenya tidak kosong).
    $klausaDriver = '(kd_driver = ? OR (? = \'\' AND kd_driver IS NULL))';

    if ($adaVerifikasi !== null) {
        $baris = alur_satu(
            $koneksi,
            "SELECT kd_transaksi_bbm FROM `dt_transaksi_bbm`
              WHERE kd_peminjaman = ? AND (status_verifikasi IN ('Disetujui', 'Selesai')
                     OR status IN ('D', 'S'))
              LIMIT 1",
            array($kdPeminjaman)
        );
        if ($baris) {
            return $baris;
        }
    }

    return alur_satu(
        $koneksi,
        "SELECT kd_charging FROM `dt_transaksi_charging`
          WHERE kd_peminjaman = ? AND status IN ('D', 'S')
          LIMIT 1",
        array($kdPeminjaman)
    );
}

/**
 * True kalau ada pengajuan pengisian yang masih menunggu persetujuan Admin.
 *
 * Dipakai peminjaman tanpa driver: user boleh melewati pengisian sama
 * sekali, tapi kalau sudah mengajukan dan masih 'Menunggu'/'P', perjalanan
 * belum boleh dimulai sampai Admin memutuskan.
 */
function alur_pengisian_menunggu($koneksi, $kdPeminjaman, $kdDriver)
{
    $adaVerifikasi = alur_kolom_ada(
        $koneksi,
        TABEL_BBM,
        array('status_verifikasi')
    );

    $klausaDriver = '(kd_driver = ? OR (? = \'\' AND kd_driver IS NULL))';

    if ($adaVerifikasi !== null) {
        $baris = alur_satu(
            $koneksi,
            "SELECT kd_transaksi_bbm FROM `dt_transaksi_bbm`
              WHERE kd_peminjaman = ? AND (status_verifikasi IN ('Menunggu') OR status IN ('P'))
              LIMIT 1",
            array($kdPeminjaman)
        );
        if ($baris) {
            return $baris;
        }
    }

    return alur_satu(
        $koneksi,
        "SELECT kd_charging FROM `dt_transaksi_charging`
          WHERE kd_peminjaman = ? AND status IN ('P')
          LIMIT 1",
        array($kdPeminjaman)
    );
}

function alur_mulai($koneksi, $body)
{
    $kdPeminjaman = alur_teks(isset($body['kd_peminjaman']) ? $body['kd_peminjaman'] : '');
    $kdDriver = alur_teks(isset($body['kd_driver']) ? $body['kd_driver'] : '');
    $kdUser = alur_teks(isset($body['kd_user']) ? $body['kd_user'] : '');

    if ($kdPeminjaman === '') {
        alur_balasan(false, 'Nomor peminjaman tidak tersedia.');
    }

    $pinjaman = alur_satu(
        $koneksi,
        "SELECT p.kd_peminjaman, p.kd_kendaraan, p.kd_driver, p.kd_user, p.status, p.acc_driver, p.tujuan,
                COALESCE(j.jenis_kendaraan, k.jenis, '') AS jenis_kendaraan
           FROM dt_peminjaman p
           LEFT JOIN dt_kendaraan k ON p.kd_kendaraan = k.kd_kendaraan
           LEFT JOIN dt_jenis_kendaraan j ON j.kd_jenis_kendaraan = k.jenis
          WHERE p.kd_peminjaman = ? LIMIT 1",
        array($kdPeminjaman)
    );
    if (!$pinjaman) {
        alur_balasan(false, 'Peminjaman tidak ditemukan.', null, 404);
    }

    $jk = strtolower(trim((string) ($pinjaman['jenis_kendaraan'] ?? '')));
    $kdKendaraan = strtolower(trim((string) ($pinjaman['kd_kendaraan'] ?? '')));
    $isMotor = strpos($jk, 'motor') !== false || strpos($jk, 'k001') !== false || preg_match('/^k\d+$/', $jk) === 1 || strpos($kdKendaraan, 'm') === 0;
    $adaDriver = alur_teks($pinjaman['kd_driver']) !== '';

    // Peminjaman motor: perjalanan dimulai oleh user peminjam sendiri.
    // Peminjaman mobil: perjalanan dimulai oleh driver yang ditugaskan.
    if ($isMotor) {
        if ($kdUser !== '' && alur_teks($pinjaman['kd_user']) !== '' && alur_teks($pinjaman['kd_user']) !== $kdUser) {
            alur_balasan(false, 'Peminjaman motor ini bukan milik pengguna tersebut.', null, 403);
        }
    } else {
        if (!$adaDriver || $kdDriver === '') {
            alur_balasan(false, 'Perjalanan mobil harus dimulai oleh Driver.', null, 403);
        }
        if ($pinjaman['kd_driver'] !== $kdDriver) {
            alur_balasan(false, 'Peminjaman ini bukan milik driver tersebut.', null, 403);
        }
        if ($pinjaman['acc_driver'] !== 'D') {
            alur_balasan(false, 'Terima penugasan sebelum memulai perjalanan.');
        }
    }
    if ($pinjaman['status'] !== 'D') {
        alur_balasan(false, 'Peminjaman belum disetujui Admin.');
    }

    // Pengajuan pengisian: Driver boleh memulai perjalanan tanpa mengisi
    // pengajuan BBM/daya terlebih dahulu. Hanya diblokir apabila pengajuan
    // sudah dikirim dan masih menunggu persetujuan Admin.
    $menunggu = alur_pengisian_menunggu($koneksi, $kdPeminjaman, $kdDriver);
    if ($menunggu) {
        alur_balasan(
            false,
            'Pengisian masih menunggu persetujuan Admin.'
        );
    }

    // Perjalanan yang sudah berjalan tidak boleh dimulai dua kali.
    $perjalanan = alur_satu(
        $koneksi,
        "SELECT kd_perjalanan, status FROM dt_perjalanan
          WHERE kd_peminjaman = ? AND status = 'BERANGKAT' LIMIT 1",
        array($kdPeminjaman)
    );
    if ($perjalanan) {
        alur_balasan(true, 'Perjalanan sudah dimulai.', $perjalanan);
    }

    // Kilometer awal dicatat otomatis dari perjalanan terakhir kendaraan
    // ini, supaya odometer Driver tetap nyambung tanpa perlu diketik ulang
    // saat perjalanan ditutup.
    $terakhir = alur_satu(
        $koneksi,
        "SELECT km_akhir FROM dt_perjalanan
          WHERE kd_kendaraan = ? AND km_akhir IS NOT NULL
          ORDER BY id_perjalanan DESC LIMIT 1",
        array($pinjaman['kd_kendaraan'])
    );
    $kmAwal = $terakhir ? alur_angka($terakhir['km_akhir']) : null;

    $driverVal = ($isMotor || empty($kdDriver)) ? null : $kdDriver;
    $kdPerjalanan = 'PRJ' . date('YmdHis') . rand(10, 99);
    alur_exec(
        $koneksi,
        "INSERT INTO dt_perjalanan
            (id_perjalanan, kd_perjalanan, kd_peminjaman, kd_kendaraan, kd_driver,
             tanggal_berangkat, jam_berangkat, tujuan, km_awal, status)
         VALUES (NULL, ?, ?, ?, ?, CURDATE(), CURTIME(), ?, ?, 'BERANGKAT')",
        array(
            $kdPerjalanan,
            $kdPeminjaman,
            $pinjaman['kd_kendaraan'],
            // Kolom kd_driver ber-FK ke dt_driver; peminjaman tanpa driver
            // menyimpan NULL.
            $driverVal,
            $pinjaman['tujuan'],
            $kmAwal,
        )
    );

    alur_balasan(true, 'Perjalanan dimulai.', array(
        'kd_perjalanan' => $kdPerjalanan,
        'kd_peminjaman' => $kdPeminjaman,
        'status' => 'BERANGKAT',
        'tanggal_berangkat' => date('Y-m-d'),
        'jam_berangkat' => date('H:i:s'),
        'km_awal' => $kmAwal,
    ));
}

/**
 * Driver menutup perjalanan.
 *
 * Menyimpan odometer, waktu selesai, dan bukti struk ke baris pengajuan
 * pengisian yang sudah ada, lalu menutup perjalanan dan menandai peminjaman
 * selesai sehingga aplikasi User dan Admin langsung melihatnya.
 */
function alur_selesai($koneksi, $body)
{
    $kdPeminjaman = alur_teks(isset($body['kd_peminjaman']) ? $body['kd_peminjaman'] : '');
    $kdDriver = alur_teks(isset($body['kd_driver']) ? $body['kd_driver'] : '');
    $kdUser = alur_teks(isset($body['kd_user']) ? $body['kd_user'] : '');
    $kmAwal = alur_angka(isset($body['km_awal']) ? $body['km_awal'] : null);
    $kmAkhir = alur_angka(isset($body['km_akhir']) ? $body['km_akhir'] : null);
    $tanggal = alur_teks(isset($body['tanggal']) ? $body['tanggal'] : (isset($body['tanggal_kembali']) ? $body['tanggal_kembali'] : date('Y-m-d')));
    $jam = alur_teks(isset($body['jam']) ? $body['jam'] : (isset($body['jam_kembali']) ? $body['jam_kembali'] : date('H:i:s')));
    $keterangan = alur_teks(isset($body['keterangan']) ? $body['keterangan'] : '');
    $fotoStruk = alur_teks(isset($body['foto_struk']) ? $body['foto_struk'] : '');

    if ($kdPeminjaman === '') {
        alur_balasan(false, 'Nomor peminjaman tidak tersedia.');
    }

    // Kepemilikan diperiksa paling dulu: pengirim yang bukan driver
    // bertugas (atau peminjam yang bukan user atas) langsung ditolak,
    // sebelum validasi apa pun yang lain.
    $pinjaman = alur_satu(
        $koneksi,
        "SELECT p.kd_peminjaman, p.kd_kendaraan, p.kd_driver, p.kd_user, p.status, p.jarak_km,
                COALESCE(j.jenis_kendaraan, k.jenis, '') AS jenis_kendaraan
           FROM dt_peminjaman p
           LEFT JOIN dt_kendaraan k ON p.kd_kendaraan = k.kd_kendaraan
           LEFT JOIN dt_jenis_kendaraan j ON j.kd_jenis_kendaraan = k.jenis
          WHERE p.kd_peminjaman = ? LIMIT 1",
        array($kdPeminjaman)
    );
    if (!$pinjaman) {
        alur_balasan(false, 'Peminjaman tidak ditemukan.', null, 404);
    }

    $jk = strtolower(trim((string) ($pinjaman['jenis_kendaraan'] ?? '')));
    $kdKendaraan = strtolower(trim((string) ($pinjaman['kd_kendaraan'] ?? '')));
    $isMotor = strpos($jk, 'motor') !== false || strpos($jk, 'k001') !== false || preg_match('/^k\d+$/', $jk) === 1 || strpos($kdKendaraan, 'm') === 0;

    // Peminjaman berdriver divalidasi lewat kd_driver; tanpa driver
    // (motor) divalidasi lewat kd_user karena tidak ada driver bertugas.
    $adaDriver = alur_teks($pinjaman['kd_driver']) !== '';
    $milikDriver = ($kdDriver !== '' && alur_teks($pinjaman['kd_driver']) === $kdDriver);
    $milikUser = ($kdUser !== '' && alur_teks($pinjaman['kd_user']) === $kdUser);

    if (!$isMotor) {
        // Untuk mobil, penyelesaian perjalanan harus dilakukan oleh driver bertugas
        if (!$milikDriver) {
            alur_balasan(false, 'Penyelesaian perjalanan dan pencatatan BBM mobil dilakukan oleh Driver.', null, 403);
        }
    } else {
        // Untuk motor, dilakukan oleh user peminjam
        if ($kdUser !== '' && alur_teks($pinjaman['kd_user']) !== '' && !$milikUser && !$milikDriver) {
            alur_balasan(false, 'Peminjaman ini bukan milik Anda.', null, 403);
        }
    }
    if ($pinjaman['status'] === 'S') {
        alur_balasan(false, 'Perjalanan ini sudah selesai.');
    }
    if ($kmAwal === null) {
        $terakhir = alur_satu(
            $koneksi,
            "SELECT km_akhir FROM dt_perjalanan WHERE kd_kendaraan = ? AND km_akhir IS NOT NULL ORDER BY id_perjalanan DESC LIMIT 1",
            array($pinjaman['kd_kendaraan'])
        );
        $kmAwal = ($terakhir && $terakhir['km_akhir'] !== null) ? (float) $terakhir['km_akhir'] : 0.0;
    }
    if ($kmAkhir === null) {
        $jarakTempuh = (isset($pinjaman['jarak_km']) && $pinjaman['jarak_km'] !== null) ? (float) $pinjaman['jarak_km'] : 0.0;
        $kmAkhir = $kmAwal + $jarakTempuh;
    }
    if ($kmAkhir < $kmAwal) {
        $kmAkhir = $kmAwal;
    }

    // Tutup baris perjalanan yang sedang berjalan.
    $diperbarui = alur_exec(
        $koneksi,
        "UPDATE dt_perjalanan
            SET tanggal_kembali = ?, jam_kembali = ?, km_awal = ?, km_akhir = ?,
                keterangan = ?, status = 'SELESAI'
          WHERE kd_peminjaman = ? AND status = 'BERANGKAT'",
        array($tanggal, $jam, $kmAwal, $kmAkhir, $keterangan, $kdPeminjaman)
    );

    // Kalau tidak ada baris yang berjalan, buat satu supaya riwayat tetap
    // lengkap.
    if (!$diperbarui) {
        $kdPerjalanan = 'PRJ' . date('YmdHis') . rand(10, 99);
        alur_exec(
            $koneksi,
            "INSERT INTO dt_perjalanan
                (id_perjalanan, kd_perjalanan, kd_peminjaman, kd_kendaraan, kd_driver,
                 tanggal_berangkat, jam_berangkat, tanggal_kembali, jam_kembali,
                 km_awal, km_akhir, tujuan, keterangan, status)
             VALUES (NULL, ?, ?, ?, ?, CURDATE(), CURTIME(), ?, ?, ?, ?, NULL, ?, 'SELESAI')",
            array(
                $kdPerjalanan,
                $kdPeminjaman,
                $pinjaman['kd_kendaraan'],
                // Kolom kd_driver ber-FK ke dt_driver; peminjaman tanpa
                // driver menyimpan NULL.
                ($isMotor || empty($kdDriver)) ? null : $kdDriver,
                $tanggal,
                $jam,
                $kmAwal,
                $kmAkhir,
                $keterangan,
            )
        );
    }

    // Realisasi pengisian: baris pengajuan yang sudah ada diperbarui,
    // bukan membuat baris baru. Jadi tabel Admin tetap satu baris per
    // pengisian, dan fotonya ikut terisi.
    $liter = alur_angka(isset($body['liter']) ? $body['liter'] : null);
    $kwh = alur_angka(isset($body['kwh']) ? $body['kwh'] : null);

    // Untuk peminjaman tanpa driver, baris disimpan dengan kd_driver NULL
    // atau kosong; pencariannya dibuat cocok untuk kedua kasus.
    $klausaDriver = '(kd_driver = ? OR (? = \'\' AND kd_driver IS NULL))';

    $baris = alur_satu(
        $koneksi,
        "SELECT kd_transaksi_bbm, kd_bbm, liter, rupiah FROM `dt_transaksi_bbm`
          WHERE kd_peminjaman = ? LIMIT 1",
        array($kdPeminjaman)
    );
    if ($baris) {
        $harga = alur_satu(
            $koneksi,
            "SELECT harga_bbm FROM dt_bbm WHERE kd_bbm = ? LIMIT 1",
            array($baris['kd_bbm'])
        );
        $hargaBbm = $harga ? (float) $harga['harga_bbm'] : 0;

        // Jumlah liter yang dicatat. Kalau Driver mengirim jumlah realisasi,
        // angka itu yang dipakai dan biayanya dihitung ulang. Kalau tidak,
        // jumlah yang diminta saat pengajuan tetap dipertahankan, supaya
        // panel tidak kehilangan angkanya.
        //
        // Kolom `liter` dan `km` di `dt_transaksi_bbm` bertipe int(10),
        // jadi dibulatkan dulu. `dt_perjalanan` tetap memakai desimal
        // penuh (decimal(10,2)) supaya jarak tempuh tidak kehilangan
        // pecahan.
        $literFinal = $liter === null
            ? (float) $baris['liter']
            : (int) round($liter);
        $rupiahFinal = $liter === null
            ? (float) $baris['rupiah']
            : $literFinal * $hargaBbm;

        // Status jadi 'Selesai' sesuai nilai yang dipakai panel, jadi kolom
        // "Status Verifikasi" di panel ikut berubah.
        $kolomStatusBbm = alur_kolom_status($koneksi, TABEL_BBM);
        $kolomStatusListrik = alur_kolom_status($koneksi, TABEL_LISTRIK);
        $kolomKodeBbm = alur_kolom_ada($koneksi, TABEL_BBM, array('status'));
        $kolomKodeListrik = alur_kolom_ada($koneksi, TABEL_LISTRIK, array('status'));

        // Kolom bukti foto dipilih dari yang benar-benar ada di tabel.
        // `foto_km` pada skema lama sudah tidak tersedia, dan menulisnya
        // membuat UPDATE penutupan perjalanan gagal.
        $kolomFotoBbm = alur_foto_tulis($koneksi, TABEL_BBM);

        $setsBbm = "km = ?, liter = ?, rupiah = ?, `$kolomStatusBbm` = ?";
        $argsBbm = array(
            // Odometer ditulis ke kolom `km` yang bertipe int(10).
            (int) round($kmAkhir),
            $literFinal,
            $rupiahFinal,
            alur_nilai_status($koneksi, TABEL_BBM, 'S', 'Selesai'),
        );

        // Bukti hanya ditulis kalau Driver benar-benar mengunggahnya, supaya
        // bukti yang sudah tersimpan tidak tertimpa nilai kosong.
        if ($kolomFotoBbm !== null && $fotoStruk !== '') {
            $urlFotoStruk = alur_url_upload($fotoStruk);
            if ($urlFotoStruk !== '') {
                $setsBbm .= ", `$kolomFotoBbm` = ?";
                $argsBbm[] = $urlFotoStruk;
            }
        }

        if ($kolomKodeBbm !== null && $kolomKodeBbm !== $kolomStatusBbm) {
            $setsBbm .= ", `$kolomKodeBbm` = 'S'";
        }

        $argsBbm[] = $baris['kd_transaksi_bbm'];

        alur_exec(
            $koneksi,
            "UPDATE `dt_transaksi_bbm` SET $setsBbm WHERE kd_transaksi_bbm = ?",
            $argsBbm
        );
    }

    $barisListrik = alur_satu(
        $koneksi,
        "SELECT kd_charging, kd_tarif, kwh, rupiah FROM `dt_transaksi_charging`
          WHERE kd_peminjaman = ? LIMIT 1",
        array($kdPeminjaman)
    );
    if ($barisListrik) {
        // Sama seperti BBM: jumlah yang diminta tetap dipertahankan kalau
        // Driver tidak mengirim jumlah realisasi.
        $kwhFinal = $kwh === null ? (float) $barisListrik['kwh'] : $kwh;

        // Sama seperti BBM: kolom bukti foto mengikuti skema yang berjalan,
        // bukan nama kolom lama `foto` yang sudah tidak ada.
        $kolomStatusListrik = alur_kolom_status($koneksi, TABEL_LISTRIK);
        $kolomKodeListrik = alur_kolom_ada($koneksi, TABEL_LISTRIK, array('status'));
        $kolomFotoListrik = alur_foto_tulis($koneksi, TABEL_LISTRIK);

        $setsListrik = "kwh = ?, `$kolomStatusListrik` = ?";
        $argsListrik = array(
            $kwhFinal,
            alur_nilai_status($koneksi, TABEL_LISTRIK, 'S', 'Selesai'),
        );

        if ($kolomFotoListrik !== null && $fotoStruk !== '') {
            $urlFotoStruk = alur_url_upload($fotoStruk);
            if ($urlFotoStruk !== '') {
                $setsListrik .= ", `$kolomFotoListrik` = ?";
                $argsListrik[] = $urlFotoStruk;
            }
        }

        $argsListrik[] = $barisListrik['kd_charging'];

        // Biaya dihitung ulang hanya kalau Driver mengirim jumlah
        // realisasi. Kalau tidak, nilai yang sudah tercatat tetap dipakai.
        if ($kwh !== null) {
            $tarif = alur_satu(
                $koneksi,
                "SELECT tarif_per_kwh FROM dt_tarif_listrik WHERE kd_tarif = ? LIMIT 1",
                array($barisListrik['kd_tarif'])
            );
            $tarifPerKwh = $tarif ? (float) $tarif['tarif_per_kwh'] : 0;

            $setsListrik = 'rupiah = ?, ' . $setsListrik;
            array_unshift($argsListrik, $kwhFinal * $tarifPerKwh);
        }

        if ($kolomKodeListrik !== null && $kolomKodeListrik !== $kolomStatusListrik) {
            $setsListrik .= ", `$kolomKodeListrik` = 'S'";
        }

        alur_exec(
            $koneksi,
            "UPDATE `dt_transaksi_charging` SET $setsListrik WHERE kd_charging = ?",
            $argsListrik
        );
    }

    // Peminjaman selesai dan kendaraan kembali bisa dipesan.
    alur_exec(
        $koneksi,
        "UPDATE dt_peminjaman SET status = 'S' WHERE kd_peminjaman = ?",
        array($kdPeminjaman)
    );
    alur_exec(
        $koneksi,
        "UPDATE dt_kendaraan SET status_kendaraan = 'A' WHERE kd_kendaraan = ?",
        array($pinjaman['kd_kendaraan'])
    );

    // Beri tahu Driver dan peminjam bahwa perjalanannya sudah selesai.
    alur_notifikasi_selesai($koneksi, $kdPeminjaman, $kdDriver);

    alur_balasan(true, 'Perjalanan selesai.', array(
        'kd_peminjaman' => $kdPeminjaman,
        'status' => 'S',
        'tanggal_kembali' => $tanggal,
        'jam_kembali' => $jam,
        'km_awal' => $kmAwal,
        'km_akhir' => $kmAkhir,
    ));
}

/**
 * Menyimpan data keberangkatan sebuah peminjaman.
 *
 * Dipanggil User setelah pengajuan dibuat: perkiraan jarak tempuh (dihitung
 * dari titik jemput ke tujuan) dan jam rencana mulai serta selesai. Ketiganya
 * dipakai Driver di form penugasan.
 */
function alur_simpan_keberangkatan($koneksi, $body)
{
    $kdPeminjaman = alur_teks(isset($body['kd_peminjaman']) ? $body['kd_peminjaman'] : '');
    $jarak = alur_angka(isset($body['jarak_km']) ? $body['jarak_km'] : null);
    $jamMulai = alur_teks(isset($body['jam_mulai']) ? $body['jam_mulai'] : '');
    $jamSelesai = alur_teks(isset($body['jam_selesai']) ? $body['jam_selesai'] : '');

    if ($kdPeminjaman === '') {
        alur_balasan(false, 'Nomor peminjaman tidak tersedia.');
    }
    if ($jarak === null || $jarak < 0) {
        alur_balasan(false, 'Jarak tempuh tidak valid.');
    }

    $pinjaman = alur_satu(
        $koneksi,
        "SELECT kd_peminjaman FROM dt_peminjaman WHERE kd_peminjaman = ? LIMIT 1",
        array($kdPeminjaman)
    );
    if (!$pinjaman) {
        alur_balasan(false, 'Peminjaman tidak ditemukan.', null, 404);
    }

    $sets = 'jarak_km = ?';
    $args = array($jarak);

    // Jam disimpan hanya kalau formatnya benar, supaya_schedule tidak rusak.
    if ($jamMulai !== '' && preg_match('/^\d{1,2}:\d{2}(:\d{2})?$/', $jamMulai)) {
        $sets .= ', jam_mulai = ?';
        $args[] = strlen($jamMulai) === 5 ? $jamMulai . ':00' : $jamMulai;
    }
    if ($jamSelesai !== '' && preg_match('/^\d{1,2}:\d{2}(:\d{2})?$/', $jamSelesai)) {
        $sets .= ', jam_selesai = ?';
        $args[] = strlen($jamSelesai) === 5 ? $jamSelesai . ':00' : $jamSelesai;
    }

    // Titik peta yang dipilih User di form pengajuan. Semuanya opsional;
    // pasangan koordinat hanya ditulis kalau lengkap dan berada di rentang
    // valid, supaya peta tidak pernah menerima setengah titik. Kalau kolom
    // belum ada (skema lama), tulisan dilewatkan supaya penyimpanan jarak
    // dan jam tetap berjalan seperti biasa.
    $lokasiJemput = alur_teks(isset($body['lokasi_jemput']) ? $body['lokasi_jemput'] : '');
    $latJemput = alur_angka(isset($body['lat_jemput']) ? $body['lat_jemput'] : null);
    $lngJemput = alur_angka(isset($body['lng_jemput']) ? $body['lng_jemput'] : null);
    $latTujuan = alur_angka(isset($body['lat_tujuan']) ? $body['lat_tujuan'] : null);
    $lngTujuan = alur_angka(isset($body['lng_tujuan']) ? $body['lng_tujuan'] : null);

    if ($latJemput === null || $lngJemput === null
        || $latJemput < -90 || $latJemput > 90 || $lngJemput < -180 || $lngJemput > 180) {
        $latJemput = $lngJemput = null;
    }
    if ($latTujuan === null || $lngTujuan === null
        || $latTujuan < -90 || $latTujuan > 90 || $lngTujuan < -180 || $lngTujuan > 180) {
        $latTujuan = $lngTujuan = null;
    }

    $kolomPetaAda = alur_kolom_ada($koneksi, 'dt_peminjaman', array('lat_jemput')) !== null;
    if ($kolomPetaAda) {
        if ($lokasiJemput !== '') {
            $sets .= ', lokasi_jemput = ?';
            $args[] = $lokasiJemput;
        }
        if ($latJemput !== null) {
            $sets .= ', lat_jemput = ?, lng_jemput = ?';
            $args[] = $latJemput;
            $args[] = $lngJemput;
        }
        if ($latTujuan !== null) {
            $sets .= ', lat_tujuan = ?, lng_tujuan = ?';
            $args[] = $latTujuan;
            $args[] = $lngTujuan;
        }
    }

    $args[] = $kdPeminjaman;

    alur_exec(
        $koneksi,
        "UPDATE dt_peminjaman SET $sets WHERE kd_peminjaman = ?",
        $args
    );

    alur_balasan(true, 'Data keberangkatan tersimpan.', array(
        'kd_peminjaman' => $kdPeminjaman,
        'jarak_km' => $jarak,
        'jam_mulai' => $jamMulai,
        'jam_selesai' => $jamSelesai,
    ));
}

/**
 * Membaca perkiraan jarak tempuh sebuah peminjaman.
 */
function alur_ambil_jarak($koneksi, $body)
{
    $kdPeminjaman = alur_teks(
        isset($body['kd_peminjaman']) ? $body['kd_peminjaman'] : (isset($_GET['kd_peminjaman']) ? $_GET['kd_peminjaman'] : '')
    );

    if ($kdPeminjaman === '') {
        alur_balasan(false, 'Nomor peminjaman tidak tersedia.');
    }

    $baris = alur_satu(
        $koneksi,
        "SELECT jarak_km FROM dt_peminjaman WHERE kd_peminjaman = ? LIMIT 1",
        array($kdPeminjaman)
    );

    alur_balasan(true, 'Jarak tempuh berhasil dimuat.', array(
        'kd_peminjaman' => $kdPeminjaman,
        'jarak_km' => $baris ? $baris['jarak_km'] : null,
    ));
}

/**
 * Driver mengirim posisi kendaraan selama perjalanan berjalan.
 *
 * Posisi terakhir ditulis ke `dt_perjalanan`, dan tiap kiriman juga
 * dicatat ke `dt_perjalanan_jejak` supaya peta bisa menggambar jalur
 * yang benar-benar dilalui. Semua pemeriksaan dilakukan di sini —
 * bukan hanya menyembunyikan tombol di aplikasi:
 *
 *   1. Peminjaman harus ada dan `kd_driver`-nya sama dengan pengirim.
 *   2. Peminjaman harus disetujui Admin (`status = 'D'`).
 *   3. Driver sudah menerima penugasan (`acc_driver = 'D'`).
 *   4. Perjalanan sedang berjalan (`dt_perjalanan.status = 'BERANGKAT'`).
 *      Kiriman setelah selesai atau sebelum mulai ditolak.
 *   5. Koordinat berada di rentang valid (lintang -90..90, bujur -180..180).
 */
function alur_kirim_lokasi($koneksi, $body)
{
    $kdPeminjaman = alur_teks(isset($body['kd_peminjaman']) ? $body['kd_peminjaman'] : '');
    $kdDriver = alur_teks(isset($body['kd_driver']) ? $body['kd_driver'] : '');
    $lat = alur_angka(isset($body['lat']) ? $body['lat'] : null);
    $lng = alur_angka(isset($body['lng']) ? $body['lng'] : null);

    if ($kdPeminjaman === '' || $kdDriver === '') {
        alur_balasan(false, 'Nomor peminjaman dan kode driver wajib diisi.', null, 400);
    }
    if ($lat === null || $lng === null
        || $lat < -90 || $lat > 90 || $lng < -180 || $lng > 180) {
        alur_balasan(false, 'Koordinat lokasi tidak valid.', null, 400);
    }

    $pinjaman = alur_satu(
        $koneksi,
        "SELECT kd_peminjaman, kd_driver, status, acc_driver
           FROM dt_peminjaman WHERE kd_peminjaman = ? LIMIT 1",
        array($kdPeminjaman)
    );
    if (!$pinjaman) {
        alur_balasan(false, 'Peminjaman tidak ditemukan.', null, 404);
    }
    if ($pinjaman['kd_driver'] !== $kdDriver) {
        alur_balasan(false, 'Peminjaman ini bukan milik driver tersebut.', null, 403);
    }
    if ($pinjaman['status'] !== 'D') {
        alur_balasan(false, 'Peminjaman belum disetujui Admin.', null, 403);
    }
    if ($pinjaman['acc_driver'] !== 'D') {
        alur_balasan(false, 'Terima penugasan sebelum mengirim lokasi.', null, 403);
    }

    // Hanya perjalanan yang sedang berjalan yang boleh mengirim lokasi.
    // Posisi terakhir tidak boleh berubah setelah perjalanan ditutup.
    $perjalanan = alur_satu(
        $koneksi,
        "SELECT kd_perjalanan FROM dt_perjalanan
          WHERE kd_peminjaman = ? AND status = 'BERANGKAT' LIMIT 1",
        array($kdPeminjaman)
    );
    if (!$perjalanan) {
        alur_balasan(
            false,
            'Perjalanan tidak sedang berjalan. Lokasi hanya dapat dikirim selama perjalanan aktif.',
            null,
            409
        );
    }

    alur_exec(
        $koneksi,
        "UPDATE dt_perjalanan
            SET lat_posisi = ?, lng_posisi = ?, posisi_diperbarui = NOW()
          WHERE kd_perjalanan = ?",
        array($lat, $lng, $perjalanan['kd_perjalanan'])
    );
    alur_exec(
        $koneksi,
        "INSERT INTO dt_perjalanan_jejak (kd_perjalanan, lat, lng, diperbarui_pada)
         VALUES (?, ?, ?, NOW())",
        array($perjalanan['kd_perjalanan'], $lat, $lng)
    );

    alur_balasan(true, 'Lokasi kendaraan diperbarui.', array(
        'kd_peminjaman' => $kdPeminjaman,
        'kd_perjalanan' => $perjalanan['kd_perjalanan'],
        'lat' => $lat,
        'lng' => $lng,
        'diperbarui_pada' => date('Y-m-d H:i:s'),
    ));
}

/**
 * Daftar penugasan milik seorang driver.
 *
 * Semua data yang dipakai halaman Driver dikirim dari sini, supaya tidak
 * bergantung pada endpoint lain yang tidak bisa diubah. Yang dikirim:
 * identitas peminjam, kendaraan, jadwal, jenis tugas, lokasi jemput, jarak
 * tempuh, persetujuan Driver, dan status perjalanannya.
 */
function alur_daftar_tugas($koneksi, $body)
{
    $kdDriver = alur_teks(
        isset($body['kd_driver']) ? $body['kd_driver'] : (isset($_GET['kd_driver']) ? $_GET['kd_driver'] : '')
    );
    $kdPeminjaman = alur_teks(
        isset($body['kd_peminjaman']) ? $body['kd_peminjaman'] : (isset($_GET['kd_peminjaman']) ? $_GET['kd_peminjaman'] : '')
    );

    // Kode driver wajib diisi. Tanpa filter ini, penugasan milik semua
    // driver bisa dibaca oleh siapa saja yang memanggil endpoint ini.
    if ($kdDriver === '') {
        alur_balasan(false, 'Kode driver wajib diisi.', null, 400);
    }

    // Perjalanan diambil dari baris terbaru saja. Kalau tidak, satu
    // peminjaman yang pernah punya beberapa perjalanan akan muncul beberapa
    // kali di daftar Driver.
    //
    // Jenis kendaraan disimpan sebagai kode di `dt_kendaraan.jenis`, jadi
    // namanya diambil dari master `dt_jenis_kendaraan`.
    $sql = "SELECT p.kd_peminjaman, p.kd_user, p.kd_kendaraan, p.kd_driver,
                   p.tanggal_mulai, p.jam_mulai, p.tanggal_selesai, p.jam_selesai,
                   p.tujuan, p.jenis_tugas, p.lokasi_jemput, p.jarak_km,
                   p.keperluan, p.jumlah_penumpang, p.status, p.acc_driver, p.catatan,
                   u.nama AS nama_peminjam, u.no_telp AS telp_peminjam,
                   d.nama AS nama_driver, d.no_telp AS telp_driver,
                   k.nama AS nama_kendaraan, k.plat_no AS plat, k.jenis AS jenis_kendaraan,
                   j.jenis_kendaraan AS nama_jenis_kendaraan,
                   k.kapasitas, k.jenis_bbm, k.foto AS foto_kendaraan,
                   pr.kd_perjalanan, pr.status AS status_perjalanan,
                   pr.km_awal, pr.km_akhir,
                   pr.tanggal_berangkat, pr.jam_berangkat,
                   pr.tanggal_kembali, pr.jam_kembali
              FROM `dt_peminjaman` p
              LEFT JOIN `dt_user` u ON u.kd_user = p.kd_user
              LEFT JOIN `dt_driver` d ON d.kd_driver = p.kd_driver
              LEFT JOIN `dt_kendaraan` k ON k.kd_kendaraan = p.kd_kendaraan
              LEFT JOIN `dt_jenis_kendaraan` j ON j.kd_jenis_kendaraan = k.jenis
              LEFT JOIN `dt_perjalanan` pr ON pr.id_perjalanan = (
                    SELECT MAX(x.id_perjalanan)
                      FROM `dt_perjalanan` x
                     WHERE x.kd_peminjaman = p.kd_peminjaman
                )
             WHERE p.kd_driver = ?";
    $params = array($kdDriver);

    if ($kdPeminjaman !== '') {
        $sql .= " AND p.kd_peminjaman = ?";
        $params[] = $kdPeminjaman;
    }
    $sql .= " ORDER BY p.tanggal_mulai DESC, p.kd_peminjaman DESC";

    $hasil = array();
    foreach (alur_query($koneksi, $sql, $params) as $row) {
        $hasil[] = alur_rapikan_tugas($row);
    }

    alur_balasan(true, 'Penugasan berhasil dimuat.', $hasil);
}

/**
 * Menggabungkan tanggal dan jam jadi satu teks jadwal.
 *
 * Jam boleh kosong pada peminjaman lama, jadi hasilnya tidak boleh
 * menyisakan spasi di akhir.
 */
function alur_gabung_jadwal($tanggal, $jam)
{
    $tanggal = (string) $tanggal;
    $jam = (string) $jam;

    if ($jam === '' || $jam === '00:00:00') {
        return $tanggal;
    }
    if ($tanggal === '') {
        return $jam;
    }

    return $tanggal . ' ' . $jam;
}

/**
 * Menentukan jenis kendaraan: "mobil" atau "motor".
 *
 * `dt_kendaraan.jenis` menyimpan kode seperti "J001", jadi nama aslinya
 * diambil dari master `dt_jenis_kendaraan`. Kalau master-nya tidak ada,
 * dipakai aturan yang sama dengan endpoint `kendaraan.php`: nama yang
 * mengandung "motor" berarti motor, selain itu mobil.
 */
function alur_tipe_kendaraan($row)
{
    $nama = isset($row['nama_jenis_kendaraan']) ? (string) $row['nama_jenis_kendaraan'] : '';
    if ($nama === '') {
        $nama = isset($row['jenis_kendaraan']) ? (string) $row['jenis_kendaraan'] : '';
    }

    return str_contains(strtolower($nama), 'motor') ? 'motor' : 'mobil';
}

/**
 * Menyeragamkan bentuk satu baris penugasan.
 */
function alur_rapikan_tugas($row)
{
    // Jam boleh kosong, jadi digabung tanpa spasi atau "null" di akhir.
    $mulai = alur_gabung_jadwal($row['tanggal_mulai'], $row['jam_mulai']);
    $selesai = alur_gabung_jadwal($row['tanggal_selesai'], $row['jam_selesai']);

    return array(
        'kd_peminjaman' => $row['kd_peminjaman'],
        'nama_peminjam' => $row['nama_peminjam'],
        'telp_peminjam' => $row['telp_peminjam'],
        'kd_kendaraan' => $row['kd_kendaraan'],
        'nama_kendaraan' => $row['nama_kendaraan'],
        'plat' => $row['plat'],
        'jenis_kendaraan' => alur_tipe_kendaraan($row),
        'kapasitas' => $row['kapasitas'],
        'jenis_bbm' => $row['jenis_bbm'],
        'foto_kendaraan' => $row['foto_kendaraan'],
        'kd_driver' => $row['kd_driver'],
        'nama_driver' => $row['nama_driver'],
        'telp_driver' => $row['telp_driver'],
        'tujuan' => $row['tujuan'],
        'jenis_tugas' => $row['jenis_tugas'],
        'lokasi_jemput' => $row['lokasi_jemput'],
        'jarak_km' => $row['jarak_km'],
        'keperluan' => $row['keperluan'],
        'catatan' => $row['catatan'],
        'jumlah_penumpang' => $row['jumlah_penumpang'],
        'tanggal_mulai' => $row['tanggal_mulai'],
        'jam_mulai' => $row['jam_mulai'],
        'tanggal_selesai' => $row['tanggal_selesai'],
        'jam_selesai' => $row['jam_selesai'],
        'mulai' => $mulai,
        'selesai' => $selesai,
        'status' => $row['status'],
        'acc_driver' => $row['acc_driver'],
        'kd_perjalanan' => $row['kd_perjalanan'],
        'status_perjalanan' => $row['status_perjalanan'],
        'km_awal' => $row['km_awal'],
        'km_akhir' => $row['km_akhir'],
        'tanggal_berangkat' => $row['tanggal_berangkat'],
        'jam_berangkat' => $row['jam_berangkat'],
        'tanggal_kembali' => $row['tanggal_kembali'],
        'jam_kembali' => $row['jam_kembali'],
    );
}

/**
 * Daftar pengajuan pengisian, digabung dari kedua tabel pengisian.
 */
function alur_daftar($koneksi, $body)
{
    $kdDriver = alur_teks(
        isset($body['kd_driver']) ? $body['kd_driver'] : (isset($_GET['kd_driver']) ? $_GET['kd_driver'] : '')
    );
    $kdPeminjaman = alur_teks(
        isset($body['kd_peminjaman']) ? $body['kd_peminjaman'] : (isset($_GET['kd_peminjaman']) ? $_GET['kd_peminjaman'] : '')
    );

    $data = array();

    // Nama kolom status dan foto mengikuti yang ada di database, supaya
    // panel admin dan aplikasi ini membaca kolom yang sama.
    $statusBbm = alur_kolom_status($koneksi, TABEL_BBM);
    $fotoBbm = alur_kolom_foto_indikator($koneksi, TABEL_BBM);
    $statusListrik = alur_kolom_status($koneksi, TABEL_LISTRIK);
    $fotoListrik = alur_kolom_foto_indikator($koneksi, TABEL_LISTRIK);

    // Status dibaca dari kolom milik panel ('Menunggu', 'Disetujui', ...) lalu
    // diterjemahkan jadi kode satu huruf supaya aplikasinya konsisten dengan
    // master `ref_status`.
    $catatanBbm = alur_kolom_catatan($koneksi, TABEL_BBM);
    $catatanListrik = alur_kolom_catatan($koneksi, TABEL_LISTRIK);
    $alasanBbm = alur_kolom_alasan($koneksi, TABEL_BBM);
    $alasanListrik = alur_kolom_alasan($koneksi, TABEL_LISTRIK);

    // Kolom alasan penolakan hanya ada di tabel BBM, jadi ikut dideteksi.
    $alasanBbmSql = $alasanBbm === null ? 'NULL' : "t.`$alasanBbm`";
    $alasanListrikSql = $alasanListrik === null ? 'NULL' : "t.`$alasanListrik`";
    // Terjemahan status ke kode aplikasi.
    //
    // Tabel BBM menyimpan statusnya sebagai TEKS di `status_verifikasi`
    // ('Menunggu', 'Disetujui', ...). Tabel listrik hanya punya `status`
    // varchar(1) yang isinya sudah kode ('P', 'D', 'S', 'T'). Jadi
    // penerjemahannya menyesuaikan tabelnya.
    $ekspresiBbm = $statusBbm === 'status'
        ? "t.`$statusBbm`"
        : "(CASE t.`$statusBbm`
            WHEN 'Disetujui' THEN 'D'
            WHEN 'Ditolak' THEN 'T'
            WHEN 'Selesai' THEN 'S'
            ELSE 'P' END)";

    $ekspresiListrik = $statusListrik === 'status'
        ? "t.`$statusListrik`"
        : "(CASE t.`$statusListrik`
            WHEN 'Disetujui' THEN 'D'
            WHEN 'Ditolak' THEN 'T'
            WHEN 'Selesai' THEN 'S'
            ELSE 'P' END)";

    // 1. Pengisian BBM.
    //
    // Kolom bukti disusun dari nama yang benar-benar ada di tabel, supaya
    // daftar pengisian tetap terbaca walau skemanya berbeda versi.
    $buktiBbm    = alur_foto_bukti($koneksi, TABEL_BBM);
    $strukBbm    = alur_foto_tulis($koneksi, TABEL_BBM);
    $strukBbmSql = $strukBbm === null ? 'NULL' : 't.`' . $strukBbm . '`';

    $sql = "SELECT t.kd_transaksi_bbm AS kd_pengisian, t.kd_peminjaman,
                   t.kd_kendaraan, t.kd_driver, t.kd_user, 'bbm' AS energi,
                   t.kd_bbm AS jenis_bbm, t.indikator, t.liter, NULL AS kwh,
                   t.`$catatanBbm` AS keterangan, t.`$fotoBbm` AS foto_indikator,
                   {$strukBbmSql} AS foto_struk,
                   $alasanBbmSql AS alasan_penolakan, t.`$statusBbm` AS status_panel,
                   {$buktiBbm} AS foto,
                   $ekspresiBbm AS status,
                   DATE_FORMAT(t.tanggal_bbm, '%Y-%m-%d') AS tanggal,
                   u.nama AS nama_peminjam, d.nama AS nama_driver,
                   t.rupiah,
                   COALESCE(k.nama, t.kd_kendaraan) AS nama_kendaraan,
                   COALESCE(k.plat_no, m.kd_kendaraan) AS plat
              FROM `dt_transaksi_bbm` t
              LEFT JOIN `dt_peminjaman` m ON m.kd_peminjaman = t.kd_peminjaman
              LEFT JOIN `dt_user` u ON u.kd_user = m.kd_user
              LEFT JOIN `dt_driver` d ON d.kd_driver = t.kd_driver
              LEFT JOIN `dt_kendaraan` k ON k.kd_kendaraan = t.kd_kendaraan
             WHERE 1 = 1";
    $params = array();

    if ($kdDriver !== '') {
        $sql .= " AND t.kd_driver = ?";
        $params[] = $kdDriver;
    }
    if ($kdPeminjaman !== '') {
        $sql .= " AND t.kd_peminjaman = ?";
        $params[] = $kdPeminjaman;
    }
    $sql .= " ORDER BY (t.`$statusBbm` = 'P') DESC, t.kd_transaksi_bbm DESC";

    foreach (alur_query($koneksi, $sql, $params) as $row) {
        $row['energi'] = 'bbm';
        $data[] = alur_rapikan_pengajuan($row);
    }

    // 2. Pengisian daya listrik.
    //
    // Sama seperti BBM: kolom bukti mengikuti skema yang berjalan.
    $buktiListrik    = alur_foto_bukti($koneksi, TABEL_LISTRIK);
    $strukListrik    = alur_foto_tulis($koneksi, TABEL_LISTRIK);
    $strukListrikSql = $strukListrik === null ? 'NULL' : 't.`' . $strukListrik . '`';

    $sql2 = "SELECT t.kd_charging AS kd_pengisian, t.kd_peminjaman,
                    t.kd_kendaraan, t.kd_driver, t.kd_user, 'listrik' AS energi,
                    NULL AS jenis_bbm, t.indikator, NULL AS liter, t.kwh,
                    t.`$catatanListrik` AS keterangan, t.`$fotoListrik` AS foto_indikator,
                    {$strukListrikSql} AS foto_struk,
                    $alasanListrikSql AS alasan_penolakan, t.`$statusListrik` AS status_panel,
                    {$buktiListrik} AS foto,
                    $ekspresiListrik AS status,
                    DATE_FORMAT(t.tanggal_charging, '%Y-%m-%d') AS tanggal,
                    u.nama AS nama_peminjam, d.nama AS nama_driver,
                    t.rupiah,
                    COALESCE(k.nama, t.kd_kendaraan) AS nama_kendaraan,
                    COALESCE(k.plat_no, m.kd_kendaraan) AS plat
               FROM `dt_transaksi_charging` t
               LEFT JOIN `dt_peminjaman` m ON m.kd_peminjaman = t.kd_peminjaman
               LEFT JOIN `dt_user` u ON u.kd_user = m.kd_user
               LEFT JOIN `dt_driver` d ON d.kd_driver = t.kd_driver
               LEFT JOIN `dt_kendaraan` k ON k.kd_kendaraan = t.kd_kendaraan
              WHERE 1 = 1";
    $params2 = array();

    if ($kdDriver !== '') {
        $sql2 .= " AND t.kd_driver = ?";
        $params2[] = $kdDriver;
    }
    if ($kdPeminjaman !== '') {
        $sql2 .= " AND t.kd_peminjaman = ?";
        $params2[] = $kdPeminjaman;
    }
    $sql2 .= " ORDER BY (t.`$statusListrik` = 'P') DESC, t.kd_charging DESC";

    foreach (alur_query($koneksi, $sql2, $params2) as $row) {
        $row['energi'] = 'listrik';
        $data[] = alur_rapikan_pengajuan($row);
    }

    // Yang menunggu persetujuan didahulukan.
    usort($data, function ($a, $b) {
        $aTunggu = $a['status'] === 'P' ? 0 : 1;
        $bTunggu = $b['status'] === 'P' ? 0 : 1;
        if ($aTunggu !== $bTunggu) {
            return $aTunggu - $bTunggu;
        }
        return strcmp((string) $b['kd_pengisian'], (string) $a['kd_pengisian']);
    });

    alur_balasan(true, 'Pengajuan pengisian berhasil dimuat.', $data);
}

/** Menyeragamkan bentuk satu baris pengajuan. */
function alur_rapikan_pengajuan($row)
{
    $normalisasiFoto = function ($nilai) {
        $teks = trim((string) ($nilai ?? ''));
        if ($teks === '' || $teks === '-' || strtolower($teks) === 'null') {
            return $nilai;
        }
        if (stripos($teks, '/flutterpln-main/server/uploads/') !== false) {
            return alur_url_upload($teks);
        }
        return $nilai;
    };

    return array(
        'kd_pengisian' => $row['kd_pengisian'],
        'kd_peminjaman' => $row['kd_peminjaman'],
        'kd_kendaraan' => $row['kd_kendaraan'],
        'kd_driver' => $row['kd_driver'],
        'nama_driver' => $row['nama_driver'],
        'nama_peminjam' => $row['nama_peminjam'],
        'plat' => $row['plat'],
        'energi' => $row['energi'],
        'jenis_bbm' => $row['jenis_bbm'],
        'indikator' => $row['indikator'],
        'liter' => $row['liter'],
        'kwh' => $row['kwh'],
        'nama_kendaraan' => isset($row['nama_kendaraan']) ? $row['nama_kendaraan'] : (isset($row['kd_kendaraan']) ? $row['kd_kendaraan'] : '-'),
        'rupiah' => isset($row['rupiah']) ? (int) $row['rupiah'] : null,
        'nama_kendaraan' => isset($row['nama_kendaraan']) ? $row['nama_kendaraan'] : (isset($row['kd_kendaraan']) ? $row['kd_kendaraan'] : '-'),

        'rupiah' => isset($row['rupiah']) ? (int) $row['rupiah'] : null,

        'catatan' => isset($row['keterangan']) ? $row['keterangan'] : '',
        'catatan_admin' => isset($row['alasan_penolakan'])
            ? $row['alasan_penolakan']
            : null,
        // Nilai mentah dari kolom panel, jadi mudah dicek kalau kode statusnya
        // berubah.
        'status_panel' => isset($row['status_panel'])
            ? $row['status_panel']
            : '',
        'foto_indikator' => $normalisasiFoto($row['foto_indikator']),
        'foto_odometer' => null,
        'foto_struk' => $normalisasiFoto($row['foto_struk']),
        'foto' => $normalisasiFoto($row['foto']),
        'status' => $row['status'],
        'tanggal' => $row['tanggal'],
    );
}

/**
 * Diagnostik: mengirim daftar tabel dan kolomnya.
 *
 * Dipakai saat memasang endpoint untuk memastikan strukturnya benar.
 */
function alur_info_skema($koneksi)
{
    $tabel = alur_query(
        $koneksi,
        "SELECT TABLE_NAME AS nama, TABLE_ROWS AS baris
           FROM information_schema.TABLES
          WHERE TABLE_SCHEMA = DATABASE()
          ORDER BY TABLE_NAME"
    );

    foreach ($tabel as $i => $t) {
        $kolom = alur_query(
            $koneksi,
            "SELECT COLUMN_NAME AS nama, COLUMN_TYPE AS tipe, IS_NULLABLE AS nullable, COLUMN_DEFAULT AS bawaan
               FROM information_schema.COLUMNS
              WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ?
              ORDER BY ORDINAL_POSITION",
            array($t['nama'])
        );
        $tabel[$i]['kolom'] = $kolom;
    }

    alur_balasan(true, 'Struktur database berhasil dimuat.', $tabel);
}

/**
 * Menyimpan foto bukti struk pembelian BBM / daya listrik setelah pengajuan
 * disetujui Admin.
 */
function alur_simpan_struk($koneksi, $body)
{
    $kdPengisian = alur_teks(isset($body['kd_pengisian']) ? $body['kd_pengisian'] : '');
    $kdPeminjaman = alur_teks(isset($body['kd_peminjaman']) ? $body['kd_peminjaman'] : '');
    $kdDriver = alur_teks(isset($body['kd_driver']) ? $body['kd_driver'] : '');
    $fotoStruk = alur_teks(isset($body['foto_struk']) ? $body['foto_struk'] : '');

    if ($fotoStruk === '') {
        alur_balasan(false, 'Bukti struk wajib diisi.');
    }
    if ($kdPengisian === '' && $kdPeminjaman === '') {
        alur_balasan(false, 'Kode pengajuan atau nomor peminjaman wajib diisi.');
    }

    $target = null;

    if ($kdPengisian !== '') {
        $baris = alur_cari_pengajuan($koneksi, $kdPengisian);
        if ($baris) {
            $pemilik = alur_teks(isset($baris['kd_driver']) ? $baris['kd_driver'] : '');
            if ($kdDriver !== '' && $pemilik !== '' && strcasecmp($pemilik, $kdDriver) !== 0) {
                alur_balasan(false, 'Pengajuan ini bukan milik driver tersebut.', null, 403);
            }
            $target = $baris;
        }
    } else {
        foreach (array(TABEL_BBM, TABEL_LISTRIK) as $tabel) {
            $kolomKode = $tabel === TABEL_LISTRIK ? 'kd_charging' : 'kd_transaksi_bbm';
            $kolomStatus = alur_kolom_status($koneksi, $tabel);
            $kolomKodeSatu = alur_kolom_ada($koneksi, $tabel, array('status'));
            $selectKodeSatu = ($kolomKodeSatu !== null && $kolomKodeSatu !== $kolomStatus)
                ? ", `$kolomKodeSatu` AS status_kode"
                : '';

            $sql = "SELECT `$kolomKode` AS kd_pengisian, `$kolomStatus` AS status, kd_peminjaman$selectKodeSatu
                      FROM `$tabel`
                     WHERE kd_peminjaman = ?";
            $params = array($kdPeminjaman);
            if ($kdDriver !== '') {
                $sql .= " AND (kd_driver = ? OR kd_driver IS NULL OR kd_driver = '')";
                $params[] = $kdDriver;
            }
            $sql .= " ORDER BY `$kolomKode` DESC LIMIT 1";

            $row = alur_satu($koneksi, $sql, $params);
            if ($row) {
                $row['tabel'] = $tabel;
                $row['kolom_kode'] = $kolomKode;
                $row['kolom_status'] = $kolomStatus;
                $statusPanel = alur_status_ke_kode($row['status']);
                $statusSatu = isset($row['status_kode']) ? alur_status_ke_kode($row['status_kode']) : $statusPanel;
                if ($statusPanel === 'S' || $statusSatu === 'S') {
                    $row['status'] = 'S';
                } elseif ($statusPanel === 'D' || $statusSatu === 'D') {
                    $row['status'] = 'D';
                } elseif ($statusPanel === 'T' || $statusSatu === 'T') {
                    $row['status'] = 'T';
                } else {
                    $row['status'] = 'P';
                }
                $target = $row;
                if ($target['status'] === 'D') {
                    break;
                }
            }
        }
    }

    if (!$target) {
        alur_balasan(false, 'Pengajuan pengisian tidak ditemukan.', null, 404);
    }
    if ($target['status'] !== 'D' && $target['status'] !== 'S') {
        alur_balasan(false, 'Pengajuan pengisian belum disetujui Admin.');
    }

    $kolomStruk = alur_foto_tulis($koneksi, $target['tabel']);
    if ($kolomStruk === null || $kolomStruk === '') {
        alur_balasan(false, 'Kolom bukti struk tidak tersedia di tabel transaksi.', null, 500);
    }

    $urlStruk = alur_url_upload($fotoStruk);
    $sets = "`$kolomStruk` = ?";
    $args = array($urlStruk);

    $peminjamanTeks = alur_teks($target['kd_peminjaman']);
    $isMandiri = $peminjamanTeks === '' || $peminjamanTeks === '-';
    if ($isMandiri && $target['status'] === 'D') {
        $sets .= ", `{$target['kolom_status']}` = ?";
        $args[] = alur_nilai_status($koneksi, $target['tabel'], 'S', 'Selesai');

        $kolomKodeStatus = alur_kolom_ada($koneksi, $target['tabel'], array('status'));
        if ($kolomKodeStatus !== null && $kolomKodeStatus !== $target['kolom_status']) {
            $sets .= ", `$kolomKodeStatus` = 'S'";
        }
    }

    $args[] = $target['kd_pengisian'];
    alur_exec(
        $koneksi,
        "UPDATE `{$target['tabel']}` SET $sets WHERE `{$target['kolom_kode']}` = ?",
        $args
    );

    alur_balasan(true, 'Bukti struk berhasil disimpan.', array(
        'kd_pengisian' => $target['kd_pengisian'],
        'kd_peminjaman' => $peminjamanTeks,
        'foto_struk' => $urlStruk,
        'status' => $isMandiri ? 'S' : $target['status'],
    ));
}

/* ------------------------------------------------------------------ */
/* Dispatcher                                                          */
/* ------------------------------------------------------------------ */

/*
 * Semua aksi dibungkus try/catch.
 *
 * Tanpa pembungkus ini, satu kesalahan SQL membuat halaman error PHP
 *-mentah, yang tidak bisa dibaca aplikasi. Dengan pembungkus ini, error
 * dikembalikan sebagai JSON dengan pesan yang bisa ditampilkan.
 */
try {
    if ($aksi === 'terima') {
        alur_terima($koneksi, $body);
    } elseif ($aksi === 'pengajuan') {
        alur_pengajuan($koneksi, $body);
    } elseif ($aksi === 'pengajuan_mandiri' || $aksi === 'bbm_mandiri') {
        alur_pengajuan_mandiri($koneksi, $body);
    } elseif ($aksi === 'setujui') {
        alur_setujui($koneksi, $body);
    } elseif ($aksi === 'tolak') {
        alur_tolak($koneksi, $body);
    } elseif ($aksi === 'simpan_struk') {
        alur_simpan_struk($koneksi, $body);
    } elseif ($aksi === 'mulai') {
        alur_mulai($koneksi, $body);
    } elseif ($aksi === 'selesai') {
        alur_selesai($koneksi, $body);
    } elseif ($aksi === 'simpan_keberangkatan' || $aksi === 'simpan_jarak') {
        alur_simpan_keberangkatan($koneksi, $body);
    } elseif ($aksi === 'ambil_jarak') {
        alur_ambil_jarak($koneksi, $body);
    } elseif ($aksi === 'lokasi') {
        // Posisi kendaraan: hanya POST, hanya Driver bertugas, hanya
        // selama perjalanan berjalan (dicek di alur_kirim_lokasi).
        alur_kirim_lokasi($koneksi, $body);
    } elseif ($aksi === 'info_skema') {
        alur_info_skema($koneksi);
    } elseif ($aksi === 'tugas') {
        alur_daftar_tugas($koneksi, $body);
    } elseif ($aksi === '' || $aksi === 'daftar') {
        alur_daftar($koneksi, $body);
    } else {
        alur_balasan(false, 'Aksi tidak dikenal: ' . $aksi, null, 400);
    }
} catch (PDOException $e) {
    error_log('alur_driver.php: ' . $e->getMessage());
    alur_balasan(false, 'Operasi database gagal: ' . $e->getMessage(), null, 500);
} catch (Throwable $e) {
    error_log('alur_driver.php: ' . $e->getMessage());
    alur_balasan(false, 'Terjadi kesalahan: ' . $e->getMessage(), null, 500);
}
