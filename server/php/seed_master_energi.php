<?php
/**
 * Migrasi master energi: satu kali jalan, 21 Oktober 2026.
 *
 * Latar belakang: form "Pengajuan Pengisian BBM" pada aplikasi Driver
 * menampilkan dropdown jenis BBM lengkap dengan harga per liter, dan
 * ringkasan biaya dihitung dari harga master itu. Master `dt_bbm` di server
 * baru berisi dua produk (PERTAMAX dan PERTALITE), sedangkan desain memakai
 * tiga jenis BBM plus satu produk tambahan.
 *
 * Yang dilakukan:
 *   - Menambah `BBM003` PERTAMAX TURBO kalau belum ada.
 *   - Menambah tarif listrik `TARIF002` kalau belum ada.
 *
 * Baris yang sudah ada TIDAK diubah. `dt_transaksi_bbm` dan
 * `dt_transaksi_charging` memakai harga master saat baris dibuat, jadi
 * mengubah harga lama akan membuat riwayat transaksi tidak konsisten dengan
 * nilai `rupiah` yang sudah tercatat.
 *
 * Cara menjalankan: salin ke `\\localhost\htdocs\flutterpln_api\api\`,
 * buka `http://localhost/flutterpln_api/api/seed_master_energi.php`, lalu
 * hapus file dari server.
 */

declare(strict_types=1);

require __DIR__ . '/../config/database.php';

header('Content-Type: application/json; charset=utf-8');

/**
 * Menambahkan baris master kalau kodenya belum ada.
 *
 * @return string 'ditambahkan' atau 'sudah ada'.
 */
function seed_master(
    PDO $pdo,
    string $tabel,
    string $kodeKolom,
    string $kode,
    array $nilai
): string {
    $stmt = $pdo->prepare(
        "SELECT COUNT(*) FROM `$tabel` WHERE `$kodeKolom` = ?"
    );
    $stmt->execute(array($kode));
    if ((int) $stmt->fetchColumn() > 0) {
        return 'sudah ada';
    }

    $kolom = array_keys($nilai);
    $placeholder = implode(', ', array_fill(0, count($kolom), '?'));
    $sql = "INSERT INTO `$tabel` (" . implode(', ', $kolom) . ")
            VALUES ($placeholder)";

    $stmt = $pdo->prepare($sql);
    $stmt->execute(array_values($nilai));

    return 'ditambahkan';
}

$hasil = array();

try {
    $hasil['dt_bbm'] = array(
        // PERTAMAX TURBO. Harga 13.500 mengikuti desain form Driver. Admin
        // bisa mengubahnya di phpMyAdmin tanpa menyentuh kode aplikasi.
        'BBM003' => seed_master(
            db(),
            'dt_bbm',
            'kd_bbm',
            'BBM003',
            array(
                'kd_bbm' => 'BBM003',
                'jenis_bbm' => 'PERTAMAX TURBO',
                'harga_bbm' => 13500,
            )
        ),
    );

    $hasil['dt_tarif_listrik'] = array(
        // Tariff mengikuti desain form Driver: Rp 1.700 per kWh.
        'TARIF002' => seed_master(
            db(),
            'dt_tarif_listrik',
            'kd_tarif',
            'TARIF002',
            array(
                'kd_tarif' => 'TARIF002',
                'golongan' => 'R1/1700',
                'tarif_per_kwh' => 1700,
                'berlaku_mulai' => '2026-10-21',
                'berlaku_sampai' => null,
                'status' => 'A',
            )
        ),
    );

    $hasil['isi_sekarang'] = array(
        'dt_bbm' => db()
            ->query('SELECT kd_bbm, jenis_bbm, harga_bbm FROM dt_bbm ORDER BY kd_bbm')
            ->fetchAll(PDO::FETCH_ASSOC),
        'dt_tarif_listrik' => db()
            ->query('SELECT kd_tarif, golongan, tarif_per_kwh, status FROM dt_tarif_listrik ORDER BY kd_tarif')
            ->fetchAll(PDO::FETCH_ASSOC),
    );
} catch (Throwable $e) {
    $hasil['error'] = $e->getMessage();
}

echo json_encode($hasil, JSON_UNESCAPED_UNICODE | JSON_PRETTY_PRINT);
