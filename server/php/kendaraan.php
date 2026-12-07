<?php
/**
 * Endpoint daftar & pengelolaan kendaraan backend MobiPLN.
 *
 *   GET /kendaraan.php                 -> daftar semua kendaraan
 *   GET /kendaraan.php?kd_driver=...   -> kendaraan milik driver
 *   GET /kendaraan.php?kd_kendaraan=.. -> satu kendaraan spesifik
 *   GET /kendaraan.php?status_kendaraan=A -> filter status
 *   POST /kendaraan.php                -> tambah kendaraan
 *   PUT /kendaraan.php                 -> ubah kendaraan
 *   DELETE /kendaraan.php              -> hapus kendaraan
 */

declare(strict_types=1);

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Accept, Authorization');

if (isset($_SERVER['REQUEST_METHOD']) && $_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(204);
    exit;
}

require_once __DIR__ . '/../config/database.php';

function respon(int $statusCode, array $payload): void {
    http_response_code($statusCode);
    echo json_encode($payload, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

function resolveTipeKendaraan(?string $jenisRaw, ?string $namaJenis): string {
    $combined = strtolower(trim(($namaJenis ?? '') . ' ' . ($jenisRaw ?? '')));
    if (str_contains($combined, 'motor') || str_contains($combined, 'k001')) {
        return 'motor';
    }
    return 'mobil';
}

function resolveStatus(?string $statusRaw): string {
    $s = strtoupper(trim((string) $statusRaw));
    return match ($s) {
        'A', 'TERSEDIA' => 'tersedia',
        'W', 'P', 'D', 'DIGUNAKAN', 'DIPAKAI' => 'digunakan',
        'M', 'PERAWATAN', 'MAINTENANCE' => 'perawatan',
        default => 'tersedia',
    };
}

function resolveEnergyAndFuel(?string $bbmRaw, string $nama, string $merek): array {
    $raw = strtolower(trim((string) $bbmRaw));
    $namaLower = strtolower($nama . ' ' . $merek);
    $isListrik = str_contains($raw, 'listrik') || str_contains($raw, 'ev') || ($raw === '' && str_contains($namaLower, 'alva'));
    if ($isListrik) {
        return ['listrik', 'pertamax'];
    }
    $fuel = 'pertamax';
    if (str_contains($raw, 'pertal')) {
        $fuel = 'pertalite';
    } elseif (str_contains($raw, 'turbo')) {
        $fuel = 'pertamax_turbo';
    } elseif (str_contains($raw, 'solar')) {
        $fuel = 'solar';
    } elseif (str_contains($raw, 'dex')) {
        $fuel = 'dexlite';
    }
    return ['bbm', $fuel];
}

$method = strtoupper($_SERVER['REQUEST_METHOD'] ?? 'GET');

$body = [];
$rawInput = file_get_contents('php://input');
if ($rawInput !== false && $rawInput !== '') {
    $decoded = json_decode($rawInput, true);
    if (is_array($decoded)) {
        $body = $decoded;
    }
}

try {
    $koneksi = db();

    if ($method === 'GET') {
        $kdDriver = isset($_GET['kd_driver']) ? trim((string) $_GET['kd_driver']) : null;
        $kdKendaraan = isset($_GET['kd_kendaraan']) ? trim((string) $_GET['kd_kendaraan']) : null;
        $statusKendaraan = isset($_GET['status_kendaraan']) ? trim((string) $_GET['status_kendaraan']) : null;
        $limit = isset($_GET['limit']) ? max(1, min(500, (int) $_GET['limit'])) : 200;

        $sql = 'SELECT
            k.id_kendaraan,
            k.kd_kendaraan,
            k.jenis,
            jk.jenis_kendaraan AS nama_jenis,
            k.merek,
            k.nama,
            k.plat_no,
            k.bpkb_kendaraan,
            k.foto,
            k.kd_driver,
            d.nama AS nama_driver,
            k.kapasitas,
            k.status_kendaraan,
            k.jenis_bbm,
            k.kd_booking,
            k.created_at,
            k.jadwal_servis_berikutnya
          FROM dt_kendaraan k
          LEFT JOIN dt_jenis_kendaraan jk ON jk.kd_jenis_kendaraan = k.jenis
          LEFT JOIN dt_driver d ON d.kd_driver = k.kd_driver
         WHERE 1=1';

        $params = [];

        if ($kdKendaraan !== null && $kdKendaraan !== '') {
            $sql .= ' AND k.kd_kendaraan = ?';
            $params[] = $kdKendaraan;
        }

        if ($kdDriver !== null && $kdDriver !== '') {
            $sql .= ' AND k.kd_driver = ?';
            $params[] = $kdDriver;
        }

        if ($statusKendaraan !== null && $statusKendaraan !== '') {
            $sUpper = strtoupper($statusKendaraan);
            if ($sUpper === 'TERSEDIA' || $sUpper === 'A') {
                $sql .= " AND k.status_kendaraan = 'A'";
            } elseif ($sUpper === 'DIGUNAKAN' || $sUpper === 'DIPAKAI' || $sUpper === 'W' || $sUpper === 'P' || $sUpper === 'D') {
                $sql .= " AND k.status_kendaraan IN ('W', 'P', 'D')";
            } elseif ($sUpper === 'PERAWATAN' || $sUpper === 'MAINTENANCE' || $sUpper === 'M') {
                $sql .= " AND k.status_kendaraan = 'M'";
            } else {
                $sql .= ' AND k.status_kendaraan = ?';
                $params[] = $statusKendaraan;
            }
        }

        $sql .= " ORDER BY k.id_kendaraan DESC LIMIT " . (int) $limit;

        $stmt = $koneksi->prepare($sql);
        $stmt->execute($params);
        $baris = $stmt->fetchAll(PDO::FETCH_ASSOC);

        $data = [];
        foreach ($baris as $b) {
            $tipe = resolveTipeKendaraan($b['jenis'] ?? null, $b['nama_jenis'] ?? null);
            $status = resolveStatus($b['status_kendaraan'] ?? null);
            [$energyType, $fuelType] = resolveEnergyAndFuel(
                $b['jenis_bbm'] ?? null,
                (string) ($b['nama'] ?? ''),
                (string) ($b['merek'] ?? '')
            );

            $data[] = [
                // Field yang diharapkan aplikasi Flutter (camelCase)
                'id' => (int) ($b['id_kendaraan'] ?? 0),
                'code' => (string) ($b['kd_kendaraan'] ?? ''),
                'name' => (string) ($b['nama'] ?? $b['merek'] ?? ''),
                'plateNumber' => (string) ($b['plat_no'] ?? ''),
                'type' => $tipe,
                'status' => $status,
                'imageUrl' => (string) ($b['foto'] ?? ''),
                'capacity' => $b['kapasitas'] === null ? null : (int) $b['kapasitas'],
                'energyType' => $energyType,
                'fuelType' => $fuelType,
                'kd_driver' => $b['kd_driver'] === null ? null : (string) $b['kd_driver'],
                'driver' => $b['kd_driver'] !== null ? [
                    'id' => (string) $b['kd_driver'],
                    'kd_driver' => (string) $b['kd_driver'],
                    'nama' => (string) ($b['nama_driver'] ?? ''),
                ] : null,

                // Field asli database (snake_case)
                'id_kendaraan' => (int) ($b['id_kendaraan'] ?? 0),
                'kd_kendaraan' => (string) ($b['kd_kendaraan'] ?? ''),
                'jenis' => (string) ($b['jenis'] ?? ''),
                'nama_jenis' => (string) ($b['nama_jenis'] ?? ''),
                'merek' => (string) ($b['merek'] ?? ''),
                'nama' => (string) ($b['nama'] ?? ''),
                'plat_no' => (string) ($b['plat_no'] ?? ''),
                'bpkb_kendaraan' => $b['bpkb_kendaraan'] === null ? null : (string) $b['bpkb_kendaraan'],
                'foto' => (string) ($b['foto'] ?? ''),
                'kapasitas' => $b['kapasitas'] === null ? null : (int) $b['kapasitas'],
                'status_kendaraan' => (string) ($b['status_kendaraan'] ?? 'A'),
                'jenis_bbm' => $b['jenis_bbm'] === null ? null : (string) $b['jenis_bbm'],
                'kd_booking' => $b['kd_booking'] === null ? null : (int) $b['kd_booking'],
                'created_at' => $b['created_at'] === null ? null : (string) $b['created_at'],
                'jadwal_servis_berikutnya' => $b['jadwal_servis_berikutnya'] === null ? null : (string) $b['jadwal_servis_berikutnya'],
            ];
        }

        respon(200, [
            'success' => true,
            'message' => 'Kendaraan berhasil dimuat.',
            'data' => $data,
        ]);
    }

    if ($method === 'POST') {
        $nama = trim((string) ($body['nama'] ?? $body['name'] ?? ''));
        $merek = trim((string) ($body['merek'] ?? ''));
        if ($merek === '' && $nama !== '') {
            $merek = explode(' ', $nama)[0];
        }
        $platNo = trim((string) ($body['plat_no'] ?? $body['plateNumber'] ?? ''));
        $tipe = strtolower(trim((string) ($body['type'] ?? $body['jenis'] ?? 'mobil')));
        $isMotor = str_contains($tipe, 'motor') || $tipe === 'k001';
        $jenis = $isMotor ? 'K001' : 'J001';

        $statusRaw = strtolower(trim((string) ($body['status'] ?? $body['status_kendaraan'] ?? 'tersedia')));
        $statusKendaraan = match ($statusRaw) {
            'digunakan', 'dipakai', 'w', 'p', 'd' => 'W',
            'perawatan', 'maintenance', 'm' => 'M',
            default => 'A',
        };

        $bbmRaw = strtolower(trim((string) ($body['fuelType'] ?? $body['jenis_bbm'] ?? 'pertamax')));
        $jenisBbm = match ($bbmRaw) {
            'pertalite' => 'Pertal',
            'pertamax_turbo' => 'Pertam',
            'solar' => 'Solar',
            'dexlite' => 'Dex',
            'listrik' => null,
            default => 'Pertam',
        };

        $kapasitas = isset($body['capacity']) || isset($body['kapasitas'])
            ? (int) ($body['capacity'] ?? $body['kapasitas'])
            : ($isMotor ? 2 : 7);

        $foto = trim((string) ($body['imageUrl'] ?? $body['foto'] ?? ''));

        // Buat kd_kendaraan jika belum dikirim
        $kdKendaraan = trim((string) ($body['kd_kendaraan'] ?? $body['code'] ?? ''));
        if ($kdKendaraan === '') {
            $prefix = $isMotor ? 'MT' : 'M';
            $stmtCek = $koneksi->query("SELECT kd_kendaraan FROM dt_kendaraan WHERE kd_kendaraan LIKE '{$prefix}%' ORDER BY id_kendaraan DESC LIMIT 1");
            $last = $stmtCek->fetchColumn();
            if ($last && preg_match('/(\d+)$/', (string) $last, $m)) {
                $nextNum = ((int) $m[1]) + 1;
                $kdKendaraan = sprintf('%s%02d', $prefix, $nextNum);
            } else {
                $kdKendaraan = $prefix . '01';
            }
        }

        $stmtInsert = $koneksi->prepare(
            'INSERT INTO dt_kendaraan (kd_kendaraan, jenis, merek, nama, plat_no, foto, kapasitas, status_kendaraan, jenis_bbm, kd_booking, created_at)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 0, NOW())'
        );
        $stmtInsert->execute([
            $kdKendaraan,
            $jenis,
            $merek,
            $nama,
            $platNo,
            $foto,
            $kapasitas,
            $statusKendaraan,
            $jenisBbm,
        ]);

        respon(201, [
            'success' => true,
            'message' => 'Kendaraan berhasil ditambahkan.',
            'data' => [
                'kd_kendaraan' => $kdKendaraan,
                'code' => $kdKendaraan,
                'nama' => $nama,
                'name' => $nama,
                'plat_no' => $platNo,
                'plateNumber' => $platNo,
                'status' => resolveStatus($statusKendaraan),
                'type' => $isMotor ? 'motor' : 'mobil',
            ],
        ]);
    }

    if ($method === 'PUT') {
        $kdKendaraan = trim((string) ($body['kd_kendaraan'] ?? $body['code'] ?? $_GET['kd_kendaraan'] ?? ''));
        if ($kdKendaraan === '') {
            respon(400, ['success' => false, 'message' => 'Kode kendaraan wajib diisi.']);
        }

        $nama = isset($body['nama']) || isset($body['name']) ? trim((string) ($body['nama'] ?? $body['name'])) : null;
        $merek = isset($body['merek']) ? trim((string) $body['merek']) : null;
        $platNo = isset($body['plat_no']) || isset($body['plateNumber']) ? trim((string) ($body['plat_no'] ?? $body['plateNumber'])) : null;
        $kapasitas = isset($body['capacity']) || isset($body['kapasitas']) ? (int) ($body['capacity'] ?? $body['kapasitas']) : null;
        $foto = isset($body['imageUrl']) || isset($body['foto']) ? trim((string) ($body['imageUrl'] ?? $body['foto'])) : null;

        $updates = [];
        $params = [];

        if ($nama !== null && $nama !== '') {
            $updates[] = 'nama = ?';
            $params[] = $nama;
            if ($merek === null || $merek === '') {
                $merek = explode(' ', $nama)[0];
            }
        }
        if ($merek !== null && $merek !== '') {
            $updates[] = 'merek = ?';
            $params[] = $merek;
        }
        if ($platNo !== null && $platNo !== '') {
            $updates[] = 'plat_no = ?';
            $params[] = $platNo;
        }
        if ($kapasitas !== null) {
            $updates[] = 'kapasitas = ?';
            $params[] = $kapasitas;
        }
        if ($foto !== null) {
            $updates[] = 'foto = ?';
            $params[] = $foto;
        }
        if (isset($body['status']) || isset($body['status_kendaraan'])) {
            $statusRaw = strtolower(trim((string) ($body['status'] ?? $body['status_kendaraan'])));
            $statusKendaraan = match ($statusRaw) {
                'digunakan', 'dipakai', 'w', 'p', 'd' => 'W',
                'perawatan', 'maintenance', 'm' => 'M',
                default => 'A',
            };
            $updates[] = 'status_kendaraan = ?';
            $params[] = $statusKendaraan;
        }
        if (isset($body['fuelType']) || isset($body['jenis_bbm'])) {
            $bbmRaw = strtolower(trim((string) ($body['fuelType'] ?? $body['jenis_bbm'])));
            $jenisBbm = match ($bbmRaw) {
                'pertalite' => 'Pertal',
                'pertamax_turbo' => 'Pertam',
                'solar' => 'Solar',
                'dexlite' => 'Dex',
                'listrik' => null,
                default => 'Pertam',
            };
            $updates[] = 'jenis_bbm = ?';
            $params[] = $jenisBbm;
        }

        if (empty($updates)) {
            respon(200, ['success' => true, 'message' => 'Tidak ada data yang diubah.']);
        }

        $params[] = $kdKendaraan;
        $sql = 'UPDATE dt_kendaraan SET ' . implode(', ', $updates) . ' WHERE kd_kendaraan = ?';
        $stmt = $koneksi->prepare($sql);
        $stmt->execute($params);

        respon(200, [
            'success' => true,
            'message' => 'Data kendaraan berhasil diperbarui.',
            'data' => ['kd_kendaraan' => $kdKendaraan, 'code' => $kdKendaraan],
        ]);
    }

    if ($method === 'DELETE') {
        $kdKendaraan = trim((string) ($body['kd_kendaraan'] ?? $body['code'] ?? $_GET['kd_kendaraan'] ?? ''));
        if ($kdKendaraan === '') {
            respon(400, ['success' => false, 'message' => 'Kode kendaraan wajib diisi.']);
        }

        $stmt = $koneksi->prepare('DELETE FROM dt_kendaraan WHERE kd_kendaraan = ?');
        $stmt->execute([$kdKendaraan]);

        respon(200, [
            'success' => true,
            'message' => 'Kendaraan berhasil dihapus.',
        ]);
    }

    respon(405, ['success' => false, 'message' => 'Metode HTTP tidak didukung.']);
} catch (Throwable $e) {
    respon(500, [
        'success' => false,
        'message' => 'Terjadi kesalahan server: ' . $e->getMessage(),
    ]);
}
