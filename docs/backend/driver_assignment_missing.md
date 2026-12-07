# Perbaikan: penugasan Driver tidak muncul

Dokumen ini menjelaskan **penyebab sebenarnya** penugasan tidak muncul di
Beranda Driver, dan langkah yang harus dilakukan di backend.

> Status: bagian PHP di bawah **belum diterapkan** di server, jadi alur
> end-to-end **belum bisa diuji**. Yang sudah selesai dan teruji adalah sisi
> Flutter (592 test lulus).

---

## 1. Penyebab yang ditemukan

Ada dua, keduanya nyata dan sudah diverifikasi langsung ke server
`localhost`.

### Penyebab A - `login.php` tidak mengirim `kd_driver`

Respons login tidak punya key `kd_driver` sama sekali:

```json
{
  "kd_user": "DRV001",
  "nama": "Joko",
  "no_telp": "089888009889",
  "role": "3",
  "is_admin": false
}
```

Akibatnya di aplikasi:

1. `AuthState.kdDriver` selalu `null` untuk akun Driver.
2. `DriverTaskState` menyaring penugasan dengan `kd_driver` akun tersebut.
3. Filter dengan kode kosong menghasilkan **nol baris**.
4. Halaman menampilkan "Belum Ada Penugasan" - padahal penugasannya **ada**.

Data penugasan yang sebenarnya ada di server (dari `peminjaman.php`):

| kd_peminjaman | kd_driver | driver | status |
|---|---|---|---|
| PJM202610200001 | A001 | Joko | disetujui (D) |
| PJM202610190002 | UP3.00 | Yoyon | disetujui (D) |
| PJM202610190001 | A001 | Joko | disetujui (D) |
| PJM202610160001 | A001 | Joko | disetujui (D) |

Jadi bug-nya **bukan** di query penugasan dan **bukan** di relasi data.
Relasi `dt_peminjaman.kd_driver` sudah benar. Yang rusak adalah cara
aplikasi mengetahui "akun ini = driver A001".

### Penyebab B - `driver.php` mengabaikan `kd_user`

`GET driver.php?kd_user=DRV001` mengembalikan **semua** driver (2 baris),
bukan hanya driver milik akun tersebut. Jadi endpoint itu tidak bisa dipakai
apa adanya untuk memetakan akun ke driver.

### Gejala yang menutupi masalah

Aplikasi sebelumnya menampilkan "Belum Ada Penugasan" untuk dua kondisi yang
sangat berbeda:

- Driver memang belum punya tugas.
- Driver punya tugas, tapi kodenya tidak diketahui aplikasi.

Kondisi kedua sekarang ditampilkan terpisah sebagai **"Akun Belum Terhubung"**
dengan keterangan yang jelas, supaya masalah serupa tidak muncul diam-diam lagi.

---


## 2. Yang harus diterapkan di backend (opsional, tapi disarankan)

Perbaikan di backend membuat penautannya resmi. TETAP AKAN jalan tanpa
perubahan backend apa pun karena memakai pencocokan nama dan nomor
telepon sebagai cadangan.
## 2. Yang harus diterapkan di backend

### 2.1 `login.php` - kirim `kd_driver`

Ini bagian terpenting. Tanpa ini, Driver tidak akan pernah melihat
penugasannya.

Cari di `login.php` bagian SELECT ke `dt_user`, lalu tambahkan:

```php
// SEBELUM
SELECT kd_user, nama, email, no_telp, unit_kerja, nip, role, status_user, foto
  FROM dt_user
 WHERE user = ? AND password = ? LIMIT 1

// SESUDAH
SELECT kd_user, nama, email, no_telp, unit_kerja, nip, role, kd_driver,
       status_user, foto
  FROM dt_user
 WHERE user = ? AND password = ? LIMIT 1
```

Lalu di array JSON yang dikembalikan:

```php
'kd_driver' => $row['kd_driver'],
```

Setelah itu respons login untuk Driver akan berisi:

```json
{
  "kd_user": "DRV001",
  "nama": "Joko",
  "role": "3",
  "kd_driver": "A001",
  "is_admin": false
}
```

### 2.2 `driver.php` - dukung pencarian lewat `kd_user` (cadangan)

Aplikasi memakai ini sebagai cadangan kalau `login.php` belum mengirim
`kd_driver`. Tanpa dukungan ini, fallback tidak bisa dipakai.

```php
// Tambahkan filter bila parameter kd_user dikirim.
$kdUser = isset($_GET['kd_user']) ? trim($_GET['kd_user']) : '';

if ($kdUser !== '') {
    // Hanya driver yang tertaut ke akun ini.
    $sql .= " AND d.kd_driver = (SELECT kd_driver FROM dt_user WHERE kd_user = ? LIMIT 1)";
    $params[] = $kdUser;
}
```

Setelah itu `GET driver.php?kd_user=DRV001` mengembalikan **hanya** baris
`A001` (Joko), bukan semua driver.

> Penting: filter ini harus benar. Kalau backend mengembalikan semua driver,
> aplikasi akan mengambil yang pertama dan bisa salah orang.

### 2.3 `peminjaman.php` - kirim `acc_driver`

Pemetaan status peminjaman (`P`/`D`/`S`/`T`) sudah ada dan **sudah benar** -
tidak perlu diubah. Yang perlu ditambahkan hanya kolom persetujuan Driver:

```php
'kd_driver'   => $row['kd_driver'],
'acc_driver'  => $row['acc_driver'] ?? 'P',
```

Kolom `acc_driver` dibuat di `docs/backend/driver_flow.md` bagian 2.1:

```sql
ALTER TABLE `dt_peminjaman`
  ADD COLUMN `acc_driver` varchar(1) NOT NULL DEFAULT 'P' AFTER `status`;
```

Tanpa kolom ini, Driver yang sudah menerima tugas dan Driver yang belum
menerima akan terlihat sama.

---

## 3. Urutan perbaikan dan cara mengujinya

> **Penting:** dengan perubahan di aplikasi (bagian 5), penugasan **sudah
> terlihat sekarang**, tanpa menunggu backend. Yang masih dibutuhkan backend
> hanya supaya penautannya jadi resmi dan tidak bergantung pencocokan nama.

1. Login di aplikasi. Beranda Driver harus menampilkan 3 penugasan Joko:
   PJM202610200001, PJM202610190001, dan PJM202610160001.
2. Driver membuka salah satu tugas, menekan **Proses Pengisian Awal**, lalu
   mengirim pengajuan dengan foto indikator.
3. Pengajuan harus muncul di **Detail Peminjaman** Admin untuk peminjaman
   tersebut, dengan tombol **Setujui Pengisian** dan **Tolak Pengajuan**.
4. Setelah Admin menyetujui, status Driver berubah menjadi "Siap Berangkat"
   dan tombol **Mulai Perjalanan** aktif.
5. Setelah Driver menekan **Mulai Perjalanan**, aplikasi User untuk peminjaman
   yang sama menampilkan status **Dalam Perjalanan**.

### Opsional: membuat penautannya resmi

Terapkan 2.1 (`login.php` mengirim `kd_driver`) dan 2.2 (`driver.php`
memfilter). Setelah itu:

```
POST http://localhost/flutterpln_api/api/login.php
{"user":"joko","password":"joko123"}
```

Harus ada `"kd_driver": "A001"`. Kalau sudah ada, aplikasi memakai jalur
tersebut dan tidak lagi bergantung pada pencocokan nama.

> Akun Driver yang aktif sekarang memakai username `joko` / password
> `joko123` (bukan `driver` / `driver123`). Sesuaikan dengan yang Anda buat.

---

## 4. Yang sudah diperbaiki di sisi Flutter

| Masalah | Perbaikan |
|---|---|
| "Belum Ada Penugasan" tampil padahal ada tugas | Kode driver diselesaikan dari `kd_driver` di respons login, atau dari `driver.php?kd_user=` sebagai cadangan |
| Kondisi "akun belum tertaut" tersamar jadi empty state | Ada status `akunBelumTerhubung` yang menampilkan "Akun Belum Terhubung" beserta keterangan dan nama driver yang perlu diperbaiki |
| Data tidak dimuat ulang | `DriverTaskState.load()` dipanggil ulang saat Beranda dibuka, saat pull-to-refresh, dan setelah setiap aksi Driver |
| Satu tugas tampil membingungkan di dua bagian | "Penugasan Terbaru" memakai kartu ringkasan dengan tombol **Lihat Penugasan**; "Tugas Aktif" memakai tombol aksi sesuai tahap. Keduanya menampilkan jumlah |
| Form pengisian tidak punya foto odometer | Ditambah field foto odometer awal yang terpisah dari foto indikator, dan dikirim sebagai `foto_odometer` |
| Admin tidak bisa menilai pengajuan | Ditambah bagian "Pengajuan Pengisian Driver" di Detail Peminjaman Admin, lengkap dengan foto, tombol Setujui/Tolak, dan dialog alasan penolakan |
| Menunggu Driver memulai perjalanan | `DriverTaskStage.menungguPersetujuanDriver` - perjalanan baru boleh dimulai setelah Driver menerima tugas |

Backend yang masih awaited oleh aplikasi:

- `pengisian.php` (GET daftar, POST kirim, `aksi=setujui`, `aksi=tolak`)
- `penugasan.php` (POST `aksi=terima`)
- `perjalanan.php` (POST `aksi=mulai`, `aksi=selesai`)
- `notifikasi.php` mengirim `kd_peminjaman`

Rinciannya ada di `docs/backend/driver_flow.md`.

---

## 5. Status verifikasi di server (per 20 Okt 2026)

| No | Yang diperiksa | Hasil |
|---|---|---|
| 1 | Akun `joko` / `joko123` | **ADA** - `kd_user=DRV001`, `role=3` |
| 2 | `login.php` mengirim `kd_driver` | **BELUM** - key-nya tidak ada di respons |
| 3 | `driver.php?kd_user=` memfilter | **BELUM** - masih mengembalikan 2 driver |
| 4 | `peminjaman.php` mengirim `acc_driver` | **BELUM** - kolomnya belum ada |
| 5 | Penugasan milik A001 (Joko) | **ADA** - 3 penugasan, semuanya status `D` |
| 6 | Pencocokan nama + nomor telepon | **1 kandidat** - `A001` |

Poin 5 membuktikan relasi penugasan **sudah benar** di database. Yang rusak
hanya cara aplikasi mengetahui kode driver milik akun yang login.

Aplikasi sengaja **tidak menebak** kode driver kalau backend mengembalikan
lebih dari satu driver dan kandidat pencocokan lebih dari satu. Kalau tidak
begitu, Yoyon (`UP3.00`) bisa melihat tugas Joko hanya karena urutan baris
kebetulan berbeda. Karena itu, kalau tidak ada kandidat yang unik, Beranda
Driver menampilkan "Akun Belum Terhubung" beserta keterangannya - bukan
"Belum Ada Penugasan" yang menyesatkan.

### Ringkasan resolusi kode driver

Aplikasi mencari kode driver dengan urutan ini:

1. `kd_driver` dari respons login (jalur resmi, paling dipercaya).
2. `driver.php?kd_user=` - dipakai kalau backend sudah memfilter dan
   mengembalikan tepat satu driver.
3. Pencocokan `nama` + `no_telp` akun dengan `dt_driver` - jalur cadangan
   yang sedang dipakai sekarang, dan menghasilkan tepat satu kandidat.

Kalau tidak ada satu pun yang menghasilkan kandidat unik, aplikasi
menampilkan "Akun Belum Terhubung" dan **tidak** menampilkan penugasan
sama sekali. Ini penting: lebih baik tidak menampilkan apa pun daripada
menampilkan tugas milik driver yang salah.
