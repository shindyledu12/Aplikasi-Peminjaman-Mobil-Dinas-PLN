<?php
/**
 * Endpoint notifikasi.
 *
 *   GET  /notifikasi.php?kd_user=...            -> daftar notifikasi user
 *   PUT  /notifikasi.php                       -> tandai satu / semua sudah dibaca
 *   DELETE /notifikasi.php?kd_user=...         -> hapus notifikasi user
 */

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Accept');

if (isset($_SERVER['REQUEST_METHOD']) && $_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(204);
    exit;
}

require_once __DIR__ . '/../config/database.php';

$koneksi = db();

function notifikasi_balasan(bool $sukses, string $pesan, ?array $data = null, int $httpCode = 0): void
{
    if ($httpCode === 0) {
        $httpCode = $sukses ? 200 : 400;
    }
    http_response_code($httpCode);
    $balasan = array('success' => $sukses, 'message' => $pesan);
    if ($data !== null) {
        $balasan['data'] = $data;
    }
    echo json_encode($balasan, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';
$kdUser = isset($_GET['kd_user']) ? trim((string) $_GET['kd_user']) : '';

if ($method === 'GET') {
    if ($kdUser === '') {
        notifikasi_balasan(false, 'Kode user wajib diisi.', null, 400);
    }

    try {
        $stmt = $koneksi->prepare(
            'SELECT n.id_notifikasi, n.kd_notifikasi, n.kd_peminjaman, n.kd_user, n.judul, n.pesan, n.tipe, n.dibaca, n.created_at,
                    p.tujuan, p.tanggal_mulai, p.tanggal_selesai,
                    u.nama AS nama_peminjam,
                    k.nama AS nama_kendaraan, k.plat_no,
                    d.nama AS nama_driver
               FROM dt_notifikasi n
               LEFT JOIN dt_peminjaman p ON p.kd_peminjaman = n.kd_peminjaman
               LEFT JOIN dt_user u ON u.kd_user = p.kd_user
               LEFT JOIN dt_kendaraan k ON k.kd_kendaraan = p.kd_kendaraan
               LEFT JOIN dt_driver d ON d.kd_driver = p.kd_driver
              WHERE n.kd_user = ?
              ORDER BY n.created_at DESC, n.id_notifikasi DESC
              LIMIT 100'
        );
        $stmt->execute(array($kdUser));
        $baris = $stmt->fetchAll(PDO::FETCH_ASSOC);

        $data = array();
        foreach ($baris as $n) {
            $idStr = (string) ($n['kd_notifikasi'] ?: $n['id_notifikasi']);
            $judul = (string) ($n['judul'] ?? '');
            $pesan = (string) ($n['pesan'] ?? '');
            $waktu = (string) ($n['created_at'] ?? '');
            $isRead = ((int) ($n['dibaca'] ?? 0)) === 1;
            $kdPeminjaman = $n['kd_peminjaman'] === null ? null : (string) $n['kd_peminjaman'];

            $dateRange = '';
            if (!empty($n['tanggal_mulai'])) {
                $dateRange = (string) $n['tanggal_mulai'];
                if (!empty($n['tanggal_selesai']) && $n['tanggal_selesai'] !== $n['tanggal_mulai']) {
                    $dateRange .= ' s/d ' . $n['tanggal_selesai'];
                }
            }

            $item = array(
                'id_notifikasi' => (int) ($n['id_notifikasi'] ?? 0),
                'kd_notifikasi' => (string) ($n['kd_notifikasi'] ?? ''),
                'kd_peminjaman' => $kdPeminjaman,
                'kd_user' => (string) ($n['kd_user'] ?? ''),
                'judul' => $judul,
                'pesan' => $pesan,
                'tipe' => $n['tipe'] === null ? null : (string) $n['tipe'],
                'dibaca' => $isRead ? 1 : 0,
                'created_at' => $waktu,

                // Standard field compatibility for client models
                'id' => $idStr,
                'title' => $judul,
                'description' => $pesan,
                'time' => $waktu,
                'type' => $n['tipe'] === null ? null : (string) $n['tipe'],
                'isRead' => $isRead,
                'loanId' => $kdPeminjaman,
                'destination' => (string) ($n['tujuan'] ?? ''),
                'dateRange' => $dateRange,
            );

            if (!empty($n['nama_kendaraan']) || !empty($n['plat_no'])) {
                $item['vehicle'] = array(
                    'name' => (string) ($n['nama_kendaraan'] ?? ''),
                    'plateNumber' => (string) ($n['plat_no'] ?? ''),
                );
            }

            if (!empty($n['nama_driver'])) {
                $item['driver'] = array(
                    'name' => (string) $n['nama_driver'],
                );
            }

            if (!empty($n['nama_peminjam'])) {
                $item['borrower'] = array(
                    'name' => (string) $n['nama_peminjam'],
                );
            }

            $data[] = $item;
        }

        notifikasi_balasan(true, 'Notifikasi berhasil dimuat.', $data);
    } catch (Throwable $e) {
        notifikasi_balasan(false, 'Gagal memuat notifikasi: ' . $e->getMessage(), null, 500);
    }
}

if ($method === 'PUT') {
    $body = $_POST;
    if (str_contains($_SERVER['CONTENT_TYPE'] ?? '', 'application/json') || empty($body)) {
        $raw = file_get_contents('php://input');
        if (!empty($raw)) {
            $decoded = json_decode($raw, true);
            if (is_array($decoded)) {
                $body = $decoded;
            }
        }
    }

    $idNotifikasi = isset($body['id_notifikasi']) ? (int) $body['id_notifikasi'] : 0;
    $kdNotif = trim((string) ($body['kd_notifikasi'] ?? ($body['id'] ?? '')));
    $kdUser = trim((string) ($body['kd_user'] ?? ''));
    $tandaiSemua = !empty($body['tandai_semua']) || !empty($body['semua']) || ($kdUser !== '' && $idNotifikasi <= 0 && $kdNotif === '');

    try {
        if ($tandaiSemua && $kdUser !== '') {
            $stmt = $koneksi->prepare('UPDATE dt_notifikasi SET dibaca = 1 WHERE kd_user = ?');
            $stmt->execute(array($kdUser));
            notifikasi_balasan(true, 'Semua notifikasi ditandai dibaca.');
        }

        if ($kdNotif !== '') {
            $stmt = $koneksi->prepare('UPDATE dt_notifikasi SET dibaca = 1 WHERE kd_notifikasi = ? OR id_notifikasi = ?');
            $stmt->execute(array($kdNotif, (int) $kdNotif));
            notifikasi_balasan(true, 'Notifikasi ditandai dibaca.');
        }

        if ($idNotifikasi > 0) {
            $stmt = $koneksi->prepare('UPDATE dt_notifikasi SET dibaca = 1 WHERE id_notifikasi = ?');
            $stmt->execute(array($idNotifikasi));
            notifikasi_balasan(true, 'Notifikasi ditandai dibaca.');
        }

        notifikasi_balasan(false, 'Parameter notifikasi tidak valid.', null, 400);
    } catch (Throwable $e) {
        notifikasi_balasan(false, 'Gagal menandai notifikasi: ' . $e->getMessage(), null, 500);
    }
}

if ($method === 'DELETE') {
    if ($kdUser === '') {
        notifikasi_balasan(false, 'Kode user wajib diisi.', null, 400);
    }
    try {
        $stmt = $koneksi->prepare('DELETE FROM dt_notifikasi WHERE kd_user = ?');
        $stmt->execute(array($kdUser));
        notifikasi_balasan(true, 'Notifikasi dihapus.', array('terhapus' => true));
    } catch (Throwable $e) {
        notifikasi_balasan(false, 'Gagal menghapus notifikasi: ' . $e->getMessage(), null, 500);
    }
}

notifikasi_balasan(false, 'Metode tidak didukung.', null, 405);
