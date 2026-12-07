# Alur Driver — perubahan database dan API

Dokumen ini berisi persis apa yang perlu ditambahkan di backend MySQL/PHP
(XAMPP `localhost`) supaya alur Driver bekerja utuh.

Semua file PHP ada di server, **bukan** di repo Flutter ini, jadi bagian ini
harus diterapkan langsung di XAMPP. Aplikasi Flutter-nya sudah lengkap dan
menunggu endpoint berikut.

> Status: belum diuji end-to-end. Semua di sisi Flutter sudah diuji dengan
> fake service (571 test lulus).

---

## 1. Alur yang harus berjalan

```
Admin setujui peminjaman + pilih driver
        │  status peminjaman = 'D'
        ▼
Driver menerima penugasan          →  acc_driver = 'D'
        │
        ▼
Driver mengajukan pengisian         →  dt_pengisian dibuat, status = 'P'
        │
        ▼
Admin menyetujui pengajuan          →  dt_pengisian.status = 'D'
        │
        ▼
Driver memulai perjalanan            →  dt_perjalanan dibuat, status = 'BERANGKAT'
        │
        ▼
Driver menyelesaikan perjalanan       →  dt_perjalanan.status = 'SELESAI'
                                        dt_peminjaman.status = 'S'
```

Setiap langkah hanya boleh terjadi kalau langkah sebelumnya sudah tersimpan.

---

## 2. Perubahan skema

### 2.1 Persetujuan Driver pada `dt_peminjaman`

Disetujui Admin belum cukup: Driver juga harus menerima penugasannya.

```sql
ALTER TABLE `dt_peminjaman`
  ADD COLUMN `acc_driver` varchar(1) NOT NULL DEFAULT 'P' AFTER `status`;

-- 'P' = belum diterima Driver (nilai bawaan, jadi peminjaman lama aman)
-- 'D' = sudah diterima Driver
```

> Baris peminjaman yang sudah ada tidak perlu diubah: nilai bakanya `'P'`,
> artinya Driver belum menerima — persis kondisi yang benar saat fitur baru
> dinyalakan.

### 2.2 Tabel pengajuan pengisian

`dt_transaksi_bbm` dan `dt_transaksi_charging` **tidak** bisa dipakai untuk
menyimpan pengajuan: keduanya tidak punya kolom status, jadi tidak bisa
membedakan "diajukan" dari "disetujui" dan "sudah diisi".

Perlu tabel terpisah:

```sql
CREATE TABLE `dt_pengisian` (
  `id_pengisian` int(11) NOT NULL AUTO_INCREMENT,
  `kd_pengisian` varchar(20) NOT NULL,
  `kd_peminjaman` varchar(20) NOT NULL,
  `kd_kendaraan` varchar(10) NOT NULL,
  `kd_driver` varchar(6) DEFAULT NULL,
  `energi` varchar(10) NOT NULL DEFAULT 'bbm',   -- 'bbm' atau 'listrik'
  `jenis_bbm` varchar(20) DEFAULT NULL,
  `indikator` decimal(5,2) DEFAULT NULL,          -- sisa BBM (%) atau daya (%)
  `liter` decimal(10,2) DEFAULT NULL,
  `kwh` decimal(10,2) DEFAULT NULL,
  `catatan` text DEFAULT NULL,
  `catatan_admin` text DEFAULT NULL,
  `foto_indikator` varchar(255) DEFAULT NULL,     -- nama file di server
  `foto_struk` varchar(255) DEFAULT NULL,         -- diisi saat perjalanan selesai
  `status` varchar(1) NOT NULL DEFAULT 'P',       -- P = menunggu, D = disetujui, T = ditolak, B = sudah diisi
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  `updated_at` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp(),
  PRIMARY KEY (`id_pengisian`),
  UNIQUE KEY `uq_dt_pengisian_kd` (`kd_pengisian`),
  KEY `ix_dt_pengisian_peminjaman` (`kd_peminjaman`),
  KEY `ix_dt_pengisian_driver` (`kd_driver`),
  CONSTRAINT `fk_dt_pengisian_peminjaman`
    FOREIGN KEY (`kd_peminjaman`) REFERENCES `dt_peminjaman` (`kd_peminjaman`)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;
```

### 2.3 Foto

Foto memakai penyimpanan yang sudah dipakai project: folder
`flutterpln_api/uploads/` dan tabel `dt_upload`.

- `dt_pengisian.foto_indikator` dan `foto_struk` berisi **nama file saja**,
  bukan path lengkap dan bukan data biner.
- Daftarkan juga filenya di `dt_upload` supaya jejakanya lengkap:

```sql
INSERT INTO `dt_upload`
  (`kd_upload`, `kd_peminjaman`, `kd_user`, `nama_file`, `nama_file_asli`,
   `path_file`, `tipe_file`, `ukuran_file`)
VALUES
  ('UP20261019001', :kd_peminjaman, :kd_user, :nama_file, :nama_asli,
   CONCAT('flutterpln_api/uploads/', :nama_file), :tipe, :ukuran);
```

`kd_user` diisi dengan kode akun Driver (`DRV001`), supaya Admin dan User
tetap bisa melihat fotonya dari perangkat lain.

---

## 3. Endpoint baru

### 3.1 `pengisian.php`

**GET** — daftar pengajuan milik seorang driver.

```
GET pengisian.php?kd_driver=A001
```

Respons:

```json
{
  "success": true,
  "message": "Pengisian berhasil dimuat.",
  "data": [
    {
      "kd_pengisian": "PGB202610190001",
      "kd_peminjaman": "PJM202610160001",
      "kd_kendaraan": "M007",
      "kd_driver": "A001",
      "energi": "bbm",
      "jenis_bbm": "Pertal",
      "indikator": 25,
      "liter": 10,
      "kwh": null,
      "catatan": "Sisa BBM seperempat",
      "catatan_admin": null,
      "foto_indikator": "indikator_202610190001.jpg",
      "foto_struk": null,
      "status": "P",
      "tanggal": "2026-10-19"
    }
  ]
}
```

Aturan server:

- Hanya baris dengan `kd_driver` yang diminta yang dikembalikan.
- `status` dikirim sebagai kode satu huruf; aplikasi yang mengubahnya jadi
  label panjang.

**POST** — membuat pengajuan baru.

```
POST pengisian.php
Content-Type: application/json

{
  "kd_peminjaman": "PJM202610160001",
  "kd_kendaraan": "M007",
  "kd_driver": "A001",
  "energi": "bbm",
  "jenis_bbm": "Pertal",
  "indikator": 25,
  "liter": 10,
  "catatan": "Sisa BBM seperempat",
  "foto": "indikator_202610190001.jpg"
}
```

Validasi wajib (gagal dengan `success: false`):

1. `kd_peminjaman` wajib diisi dan ada di `dt_peminjaman`.
2. `acc_driver` peminjaman itu harus `'D'` — Driver belum menerima, tidak
   boleh mengajukan.
3. `status` peminjaman harus `'D'` — peminjaman sudah disetujui Admin.
4. `foto` wajib. Foto indikator adalah bukti utama, jadi tanpanya pengajuan
   ditolak.
5. `energi` harus `'bbm'` atau `'listrik'`, dan `liter`/`kwh` harus sesuai
   energinya (liter untuk BBM, kWh untuk listrik).

Cegah pengajuan ganda untuk satu perjalanan:

```sql
SELECT COUNT(*) FROM `dt_pengisian`
 WHERE `kd_peminjaman` = :kd_peminjaman
   AND `kd_driver`     = :kd_driver
   AND `status` IN ('P', 'D');
-- kalau > 0, tolak dengan pesan "Sudah ada pengajuan pengisian untuk perjalanan ini."
```

Respons berhasil:

```json
{
  "success": true,
  "message": "Pengajuan pengisian tersimpan.",
  "data": { "kd_pengisian": "PGB202610190002", "status": "P", "tanggal": "2026-10-19" }
}
```

**Endpoint untuk Admin** (dipakai halaman Admin, lihat bagian 4):

```
POST pengisian.php?aksi=setujui   body: { "kd_pengisian": "PGB202610190001" }
POST pengisian.php?aksi=tolak      body: { "kd_pengisian": "PGB202610190001", "catatan_admin": "..." }
```

`setujui` mengubah `status` jadi `'D'`. `tolak` mengubah jadi `'T'` dan
mengisi `catatan_admin`.

### 3.2 `penugasan.php`

**POST** — Driver menerima penugasannya.

```
POST penugasan.php
Content-Type: application/json

{ "aksi": "terima", "kd_peminjaman": "PJM202610160001" }
```

Yang dilakukan server:

```sql
UPDATE `dt_peminjaman`
   SET `acc_driver` = 'D'
 WHERE `kd_peminjaman` = :kd_peminjaman
   AND `kd_driver`     = :kd_driver
   AND `status`        = 'D';
```

- `kd_driver` diambil dari sesi Driver, **bukan** dari body request.
- Kalau `affected_rows` = 0, balas `success: false` dengan pesan
  "Penugasan tidak bisa diterima."

### 3.3 `perjalanan.php`

**POST** — mulai perjalanan.

```
POST perjalanan.php
{ "aksi": "mulai", "kd_peminjaman": "PJM202610160001", "kd_kendaraan": "M007" }
```

Server:

1. Pastikan `status` peminjaman = `'D'` dan `acc_driver` = `'D'`.
2. Pastikan ada pengajuan pengisian dengan `status` = `'D'` (atau `'B'`).
   Tanpa ini perjalanan tidak boleh dimulai.
3. Upsert baris `dt_perjalanan`:

```sql
INSERT INTO `dt_perjalanan`
  (`id_perjalanan`, `kd_perjalanan`, `kd_peminjaman`, `kd_kendaraan`, `kd_driver`,
   `tanggal_berangkat`, `jam_berangkat`, `tujuan`, `status`)
VALUES
  (NULL, :kd_perjalanan, :kd_peminjaman, :kd_kendaraan, :kd_driver,
   CURDATE(), CURTIME(), :tujuan, 'BERANGKAT')
ON DUPLICATE KEY UPDATE
  `tanggal_berangkat` = CURDATE(),
  `jam_berangkat`     = CURTIME(),
  `status`            = 'BERANGKAT';
```

`dt_perjalanan.status` sudah punya nilai bawaan `'BERANGKAT'`, jadi tidak
perlu kolom atau status baru.

**POST** — selesai perjalanan.

```
POST perjalanan.php
{
  "aksi": "selesai",
  "kd_peminjaman": "PJM202610160001",
  "kd_kendaraan": "M007",
  "km_awal": 241,
  "km_akhir": 268,
  "tanggal_kembali": "2026-10-20",
  "jam_kembali": "17:30",
  "keterangan": "Selesai tanpa pengisian tambahan",
  "foto_struk": "struk_20261020173000.jpg"
}
```

Server:

```sql
UPDATE `dt_perjalanan`
   SET `tanggal_kembali` = :tanggal_kembali,
       `jam_kembali`     = :jam_kembali,
       `km_awal`         = :km_awal,
       `km_akhir`        = :km_akhir,
       `keterangan`      = :keterangan,
       `status`          = 'SELESAI'
 WHERE `kd_peminjaman` = :kd_peminjaman;

UPDATE `dt_peminjaman`
   SET `status` = 'S'
 WHERE `kd_peminjaman` = :kd_peminjaman;

-- Kendaraan kembali bisa dipesan.
UPDATE `dt_kendaraan`
   SET `status_kendaraan` = 'A'
 WHERE `kd_kendaraan` = :kd_kendaraan;
```

Validasi: `km_akhir` tidak boleh lebih kecil dari `km_awal`.

Bukti struk bersifat opsional — kalau tidak ada pengisian selama perjalanan,
tidak ada struk yang perlu diunggah. `foto_struk` hanya wajib kalau
`dt_pengisian` untuk perjalanan itu punya baris pengisian.

---

## 4. Perubahan pada endpoint yang sudah ada

### 4.1 `peminjaman.php` — kirim `acc_driver`

Tambahkan `acc_driver` ke SELECT dan ke array JSON, supaya aplikasi bisa
membedakan "menunggu persetujuan Driver" dari "sudah diterima".

```php
$row['acc_driver'] = $row['acc_driver'] ?? 'P';
```

### 4.2 `peminjaman.php` — kirim `perjalanan` untuk perjalanan berjalan

Endpoint ini **sudah** mengirim objek `perjalanan` (dengan `status`). Yang
perlu dicek hanya nilai `status`-nya: `BERANGKAT` saat perjalanan berjalan,
`SELESAI` setelah ditutup. Aplikasi User memakai nilai ini untuk menampilkan
status "Dalam Perjalanan" tanpa tombol manual.

### 4.3 `notifikasi.php` — kirim `kd_peminjaman`

Respons sekarang tidak memuat `kd_peminjaman`, padahal kolomnya ada di
`dt_notifikasi`. Tanpa ini, notifikasi penugasan tidak bisa membuka detail
tugas yang benar.

```php
'kd_peminjaman' => $row['kd_peminjaman'],
```

### 4.4 `notifikasi.php` — tulis notifikasi untuk Driver

Setiap penugasan menghasilkan notifikasi untuk akun Driver. Sisipkan **setelah**
status peminjaman dan `kd_driver` benar-benar tersimpan:

```sql
INSERT INTO `dt_notifikasi`
  (`kd_notifikasi`, `kd_user`, `kd_peminjaman`, `judul`, `pesan`, `tipe`, `dibaca`)
VALUES
  (CONCAT('NTF', DATE_FORMAT(NOW(), '%Y%m%d%H%i%s')),
   :kd_driver_user,        -- 'DRV001', kode akun dari dt_user.kd_driver
   :kd_peminjaman,
   'Penugasan Baru',
   CONCAT('Anda ditugaskan mengendarai ', :nama_kendaraan,
          ' (', :plat, ') pada ', :jadwal),
   'driver_ditugaskan',
   0);
```

Pemicu notifikasi:

| Peristiwa | `tipe` | Judul |
|---|---|---|
| Admin menugaskan Driver | `driver_ditugaskan` | Penugasan Baru |
| Admin mengganti driver | `penugasan_diubah` | Penugasan Diubah |
| Admin membatalkan tugas | `penugasan_dibatalkan` | Penugasan Dibatalkan |
| Admin menyetujui pengajuan pengisian | `pengisian_disetujui` | Pengisian Disetujui |
| Admin menolak pengajuan pengisian | `pengisian_ditolak` | Pengisian Ditolak |
| Perjalanan selesai | `perjalanan_selesai` | Perjalanan Selesai |

Cegah notifikasi duplikat untuk satu peristiwa (cek dulu, baru sisipkan):

```sql
SELECT COUNT(*) FROM `dt_notifikasi`
 WHERE `kd_peminjaman` = :kd_peminjaman
   AND `kd_user`       = :kd_driver_user
   AND `tipe`          = :tipe;
-- kalau > 0, lewati INSERT.
```

---

## 5. Ringkasan urutan penerapan

1. Jalankan `ALTER TABLE dt_peminjaman ADD COLUMN acc_driver ...`.
2. Jalankan `CREATE TABLE dt_pengisian ...`.
3. Buat `pengisian.php` (GET + POST + aksi setujui/tolak).
4. Buat `penugasan.php` (POST aksi terima).
5. Buat `perjalanan.php` (POST aksi mulai + selesai).
6. Ubah `peminjaman.php` supaya mengirim `acc_driver`.
7. Ubah `notifikasi.php` supaya mengirim `kd_peminjaman` dan menulis
   notifikasi penugasan.
8. Uji dengan akun `driver` / `driver123`.

---

## 6. Yang sudah selesai di sisi Flutter

Sudah siap dan menunggu endpoint di atas:

- Shell Driver 3 menu (Beranda, Kendaraan Saya, Profil) + lonceng notifikasi
  dengan badge.
- Beranda: status tugas hari ini, Penugasan Terbaru, Tugas Aktif, tombol aksi
  sesuai tahap, empty state "Belum Ada Penugasan".
- Tahap tugas: menunggu persetujuan Driver -> perlu pengisian -> menunggu
  persetujuan pengisian -> siap berangkat -> perjalanan berlangsung -> selesai.
- Form pengajuan pengisian BBM dan listrik, terpisah sesuai jenis energi,
  lengkap dengan foto indikator (kamera/galeri), preview, dan validasi.
- Form penyelesaian perjalanan: odometer awal/akhir, total kilometer
  dihitung otomatis, validasi odometer akhir >= awal, bukti struk opsional.
- Halaman User: tombol "Mulai Perjalanan", input kilometer, dan form
  pengisian sudah dilepas. Status "Dalam Perjalanan" User sekarang dibaca
  dari server.
- `dt_peminjaman.acc_driver` dan `dt_pengisian` dipakai lewat service
  terpisah, jadi tidak ada kredensial database di aplikasi.
