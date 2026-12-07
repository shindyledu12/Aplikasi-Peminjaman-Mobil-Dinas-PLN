<?php
/**
 * Endpoint unggahan berkas (bukti BBM / bukti charging / foto profil).
 *
 *   POST /upload.php
 *   Multipart: file + field `kd_user`, `kd_peminjaman`, `jenis`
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

$kdUser = isset($_POST['kd_user']) ? trim((string) $_POST['kd_user']) : '';
$kdPeminjaman = isset($_POST['kd_peminjaman']) ? trim((string) $_POST['kd_peminjaman']) : '';
$jenis = isset($_POST['jenis']) ? trim((string) $_POST['jenis']) : 'bukti_bbm';

function upload_balasan(bool $sukses, string $pesan, $data = null): void
{
    http_response_code($sukses ? 200 : 400);
    $balasan = array('success' => $sukses, 'message' => $pesan);
    if ($data !== null) {
        $balasan['data'] = $data;
        if (is_array($data)) {
            $namaFile = $data['nama_file'] ?? ($data[0]['nama_file'] ?? '');
            if ($namaFile !== '') {
                $balasan['nama_file'] = $namaFile;
            }
            $namaAsli = $data['nama_file_asli'] ?? ($data[0]['nama_file_asli'] ?? '');
            if ($namaAsli !== '') {
                $balasan['nama_file_asli'] = $namaAsli;
            }
            $ukuran = $data['ukuran'] ?? ($data[0]['ukuran'] ?? 0);
            if ($ukuran > 0) {
                $balasan['ukuran'] = $ukuran;
            }
            $url = $data['url'] ?? ($data[0]['url'] ?? '');
            if ($url !== '') {
                $balasan['url'] = $url;
            }
            foreach ($data as $kunci => $nilai) {
                $balasan[$kunci] = $nilai;
            }
        }
    }
    echo json_encode($balasan, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    upload_balasan(false, 'Metode tidak didukung.', null);
}

if (!isset($_FILES['file']) || !is_array($_FILES['file'])) {
    upload_balasan(false, 'Berkas tidak ditemukan.', null);
}

$berkas = $_FILES['file'];
if ($berkas['error'] !== UPLOAD_ERR_OK) {
    upload_balasan(false, 'Berkas tidak dapat diunggah.', null);
}

$ukuran = (int) $berkas['size'];
if ($ukuran <= 0 || $ukuran > (5 * 1024 * 1024)) {
    upload_balasan(false, 'Ukuran berkas melebihi batas yang diperbolehkan.', null);
}

$ekstensi = strtolower(pathinfo((string) $berkas['name'], PATHINFO_EXTENSION));
if (!in_array($ekstensi, array('jpg', 'jpeg', 'png', 'webp'), true)) {
    upload_balasan(false, 'Ekstensi berkas tidak didukung.', null);
}

$namaFile = uniqid('berkas_', true) . '.' . $ekstensi;
$tujuanFolder = dirname(__DIR__) . '/uploads/';
if (!is_dir($tujuanFolder)) {
    @mkdir($tujuanFolder, 0777, true);
}
$tujuan = $tujuanFolder . $namaFile;
if (!move_uploaded_file($berkas['tmp_name'], $tujuan)) {
    upload_balasan(false, 'Berkas gagal disimpan ke server.', null);
}

// Cek validitas kd_peminjaman untuk foreign key constraint
$validPeminjaman = null;
if ($kdPeminjaman !== '') {
    try {
        $cekPem = $koneksi->prepare('SELECT kd_peminjaman FROM dt_peminjaman WHERE kd_peminjaman = ? LIMIT 1');
        $cekPem->execute(array($kdPeminjaman));
        if ($cekPem->fetch()) {
            $validPeminjaman = $kdPeminjaman;
        }
    } catch (Exception $e) {
        $validPeminjaman = null;
    }
}

// Cek validitas kd_user untuk foreign key constraint
$validUser = null;
if ($kdUser !== '') {
    try {
        $cekUsr = $koneksi->prepare('SELECT kd_user FROM dt_user WHERE kd_user = ? LIMIT 1');
        $cekUsr->execute(array($kdUser));
        if ($cekUsr->fetch()) {
            $validUser = $kdUser;
        } else {
            $cekDrv = $koneksi->prepare('SELECT kd_user FROM dt_user WHERE kd_driver = ? LIMIT 1');
            $cekDrv->execute(array($kdUser));
            $rowDrv = $cekDrv->fetch(PDO::FETCH_ASSOC);
            if ($rowDrv && !empty($rowDrv['kd_user'])) {
                $validUser = $rowDrv['kd_user'];
            }
        }
    } catch (Exception $e) {
        $validUser = null;
    }
}

$kdUpload = 'UPL' . date('YmdHis') . rand(0, 99);
try {
    $stmtUpload = $koneksi->prepare(
        'INSERT INTO dt_upload (kd_upload, kd_peminjaman, kd_user, nama_file, nama_file_asli, path_file, tipe_file, ukuran_file) VALUES (?, ?, ?, ?, ?, ?, ?, ?)'
    );
    $stmtUpload->execute(array(
        $kdUpload,
        $validPeminjaman,
        $validUser,
        $namaFile,
        (string) $berkas['name'],
        $namaFile,
        $ekstensi,
        $ukuran,
    ));
} catch (Exception $e) {
    // Abaikan jika insert ke dt_upload gagal, berkas fisik tetap tersimpan
}

if ($jenis === 'foto_profil' && !empty($validUser)) {
    try {
        $koneksi->prepare('UPDATE dt_user SET foto = ? WHERE kd_user = ?')->execute(array($namaFile, $validUser));
    } catch (Exception $e) {
        // Abaikan jika update gagal
    }
}

    $skema = (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off') ? 'https' : 'http';
    $host = $_SERVER['HTTP_HOST'] ?? 'localhost';
    $payload = array(
        'nama_file' => $namaFile,
        'nama_file_asli' => (string) $berkas['name'],
        'ukuran' => $ukuran,
        'url' => $skema . '://' . $host . '/flutterpln_api/uploads/' . $namaFile,
    );

upload_balasan(true, 'Berkas berhasil diunggah.', $payload);
