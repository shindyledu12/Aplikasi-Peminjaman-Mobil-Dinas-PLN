# Integrasi Driver dengan panel admin modin

Dokumen ini berisi hasil penelusuran **langsung ke file dan database server**,
bukan asumsi. Semua yang tertulis di sini sudah diverifikasi dengan data nyata.

---

## 1. Yang sudah terpasang

`alur_driver.php` sudah ada di:

```
\\localhost\htdocs\flutterpln_api\api\alur_driver.php
```

Endpoint-nya sudah terhubung ke database `modin` dan sudah dipakai untuk
menguji seluruh alur sampai tuntas.

---

## 2. Kontrak panel admin (dari `tablebbm.php` dan `adminpanel.php`)

Panel admin membaca tabel `dt_transaksi_bbm` dengan kolom:

| Kolom panel | Kolom database | Tipe |
|---|---|---|
| Kode Transaksi | `kd_transaksi_bbm` | varchar(6) |
| Kendaraan | `kd_kendaraan` | varchar(6) |
| Driver | `kd_driver` | varchar(6) |
| Tanggal Pengisian | `tanggal_bbm` + `jam_bbm` | date + time |
| KM / Liter / Biaya | `km` / `liter` / `rupiah` | |
| Foto KM | `foto_km` | text |
| Foto Indikator | `foto_indikator` | varchar(255) |
| Status Verifikasi | `status_verifikasi` | varchar(20) |
| Keterangan | `Keterangan` | varchar(150) |
| Alasan penolakan | `alasan_penolakan` | text |

**Penting: kolom status milik panel adalah `status_verifikasi` yang berisi
TEKS**, bukan kode satu huruf:

| Nilai | Arti | Warna badge |
|---|---|---|
| `Menunggu` | belum diverifikasi | warning |
| `Disetujui` | disetujui Admin | success |
| `Ditolak` | ditolak Admin | danger |
| `Selesai` | pengisian sudah diwujudkan | success |

Tombol Setujui / Tolak di panel mengirim `aksi_verifikasi_bbm` ke
`adminpanel.php`, yang menulis:

```sql
UPDATE dt_transaksi_bbm
   SET status_verifikasi = :status,   -- 'Disetujui' atau 'Ditolak'
       alasan_penolakan  = :alasan    -- wajib kalau ditolak
 WHERE id_transaksi_bbm = :id
   AND status_verifikasi = 'Menunggu'
```

Jadi panel **hanya bisa menyetujui baris yang `status_verifikasi = 'Menunggu'`**.

---

## 3. Yang ditulis `alur_driver.php`

| Aksi | Yang ditulis |
|---|---|
| `terima` | `dt_peminjaman.acc_driver = 'D'` |
| `pengajuan` | baris baru di `dt_transaksi_bbm` / `dt_transaksi_charging` dengan `status_verifikasi = 'Menunggu'` |
| `setujui` | `status_verifikasi = 'Disetujui'` |
| `tolak` | `status_verifikasi = 'Ditolak'` + `alasan_penolakan` |
| `mulai` | baris baru di `dt_perjalanan` dengan `status = 'BERANGKAT'` |
| `selesai` | `dt_perjalanan.status = 'SELESAI'`, `dt_peminjaman.status = 'S'`, `status_verifikasi = 'Selesai'` |

Kolom `status` (varchar 1) juga ikut ditulis dengan kode `P`/`D`/`S`/`T` supaya
aplikasi punya representasi singkat. Pembacaan aplikasi memetakan nilai panel
ke kode itu:

```sql
CASE status_verifikasi
  WHEN 'Disetujui' THEN 'D'
  WHEN 'Ditolak'   THEN 'T'
  WHEN 'Selesai'   THEN 'S'
  ELSE 'P'
END
```

### Nama kolom dideteksi otomatis

`alur_driver.php` mencari nama kolomnya sendiri lewat `information_schema`:
`status_verifikasi`, `foto_indikator`, `Keterangan`, `alasan_penolakan`, dan
sebagainya. Jadi kalau nama kolomnya diubah, endpoint ikut menyesuaikan.

### Foto disimpan sebagai URL lengkap

Panel membentuk URL foto seperti `'../../' . nama_berkas`, yang mengarah ke
folder `/modin/`. Foto Driver berada di `/flutterpln_api/uploads/`, jadi yang
disimpan adalah **URL lengkap**:

```
http://localhost/flutterpln_api/uploads/bukti_20261021030434_0e709632.jpg
```

Panel mengenali URL yang diawali `http://` dan memakainya langsung.

---

## 4. Dua tabel pengisian, dan cara memilihnya

Pengajuan Driver memakai **dua tabel yang sudah ada**, dipilih berdasarkan
`dt_kendaraan.jenis_bbm`:

| `dt_kendaraan.jenis_bbm` | Kendaraan | Tabel | Form |
|---|---|---|---|
| terisi (`Pertal`, `Pertam`) | bensin | `dt_transaksi_bbm` | Pengisian BBM (liter) |
| **kosong** | listrik | `dt_transaksi_charging` | Pengisian Daya (kWh) |

Data di server saat ini:

```
MT01  Alva N3    jenis_bbm = ''      -> listrik
M003  BF         jenis_bbm = ''      -> listrik
333   BMW        jenis_bbm = ''      -> listrik  (dipakai Joko)
M004  Avanza     jenis_bbm = Pertal  -> bensin
M007  Avanza 2   jenis_bbm = Pertal  -> bensin
111   Wow        jenis_bbm = Pertal  -> bensin  (dipakai Joko)
222   mantap     jenis_bbm = Pertam  -> bensin
M008  supraaa    jenis_bbm = Pertam  -> bensin
M009  BMW        jenis_bbm = Pertam  -> bensin
```

Jadi aturan di aplikasi: **jenis BBM kosong berarti listrik**.

### Perbedaan penting antara dua tabel

| | `dt_transaksi_bbm` | `dt_transaksi_charging` |
|---|---|---|
| Kolom status | `status` varchar(1) **dan** `status_verifikasi` varchar(20) | hanya `status` varchar(1) |
| Isi status | `status_verifikasi` = teks: 'Menunggu', 'Disetujui', 'Ditolak', 'Selesai' | `status` = kode: 'P', 'D', 'S', 'T' |
| Keterangan | `Keterangan` varchar(150) | `keterangan` text |
| Bukti (`foto`/`foto_km`) | `foto_km` | `foto` |
| Foto indikator | `foto_indikator` | `foto_indikator` |
| Bukti struk | `foto_struk` | `foto_struk` |
| Alasan penolakan | `alasan_penolakan` | tidak ada |

`alur_driver.php` membaca tipe kolomnya sendiri, jadi nilai yang ditulis
otomatis menyesuaikan:

- Kolom `status_verifikasi` (teks) diisi 'Menunggu' / 'Disetujui' / 'Ditolak' / 'Selesai'.
- Kolom `status` (satu huruf) diisi 'P' / 'D' / 'S' / 'T'.

---

## 5. Bukti alur lengkap (sudah dijalankan di server)

| Langkah | Perintah | Hasil |
|---|---|---|
| 1. Terima penugasan | `aksi=terima` | `acc_driver = 'D'` |
| 2. Unggah foto | `upload.php` | `bukti_20261021030434_0e709632.jpg` |
| 3. Ajukan pengisian | `aksi=pengajuan` | `TRX004`, `status_verifikasi = 'Menunggu'` |
| 4. Admin menyetujui | `aksi=setujui` | `status_verifikasi = 'Disetujui'` |
| 5. Mulai perjalanan | `aksi=mulai` | `PRJ2026102103102028`, `status = 'BERANGKAT'` |
| 6. Tutup perjalanan | `aksi=selesai` | `dt_perjalanan = 'SELESAI'`, `dt_peminjaman = 'S'` |

Yang terlihat dari sisi lain setelah langkah-langkah itu:

```
peminjaman.php (User) : status = 'selesai' (S)
                         perjalanan = SELESAI, km 241 -> 268
daftar (Driver)        : panel='Selesai' -> app='S'
foto                  : 200 OK, image/jpeg
```

### Hasil pengajuan di kedua tabel (dijalankan dengan data asli)

| Pengajuan | Kendaraan | Energi | Tabel | Isi |
|---|---|---|---|---|
| TRX001 | 111 (Wow) | bensin | `dt_transaksi_bbm` | liter 6, rupiah 60.000 (6 × 10.000) |
| CHG20261013004 | 333 (BMW) | listrik | `dt_transaksi_charging` | kWh 22, rupiah 29.744 (22 × 1.352), indikator 35% |

Keduanya: `status` = 'Menunggu' (atau 'P'), `foto`/`foto_km` kosong, `foto_indikator` terisi URL.

---

## 6. Status terverifikasi

| No | Yang diperiksa | Hasil |
|---|---|---|
| 1 | Akun `DRV001` / `joko` | **ADA** - role 3, `kd_driver` = 'A001' |
| 2 | `dt_transaksi_bbm` | 2 baris (TRX001, TRX002) |
| 3 | `dt_transaksi_charging` | 2 baris |
| 4 | `dt_kendaraan.jenis_bbm` | terisi = bensin, kosong = listrik |
| 5 | `dt_peminjaman` | 7 baris, 4 di antaranya milik Joko (A001) |

### Uji ulang alur setelah penyesuaian desain

Seluruh alur dijalankan ulang di server memakai data asli:

| Langkah | Hasil |
|---|---|
| `aksi=terima` PJM202610160001 | `acc_driver` = 'D' |
| `upload.php` foto indikator | `bukti_20261021054711_eb22af8d.jpg`, HTTP 200 `image/jpeg` |
| `aksi=pengajuan` | TRX002, `status_verifikasi` = 'Menunggu', `rupiah` terisi dari master `dt_bbm` |
| `aksi=setujui` | `status_verifikasi` = 'Disetujui' |
| `aksi=mulai` | PRJ2026102105480875, `status` = 'BERANGKAT' |
| `aksi=selesai` | `dt_perjalanan` = 'SELESAI', `dt_peminjaman` = 'S', panel = 'Selesai' |

Penolakan dari server juga diuji: `aksi=terima` dengan `kd_driver` yang salah
dibalas `403`, dan `aksi=pengajuan` tanpa foto indikator ditolak.

---

## 7. Sumber data halaman Driver: `aksi=tugas`

Semua halaman Driver membaca penugasan dari **satu endpoint** milik kita:

```
GET http://localhost/flutterpln_api/api/alur_driver.php?aksi=tugas&kd_driver=A001
```

Alasannya, `peminjaman.php` milik proyek awal tidak mengirim beberapa kolom
yang dibutuhkan Driver: `acc_driver`, `jarak_km`, `jenis_tugas`,
`lokasi_jemput`, jam rencana, dan status perjalanannya. Dengan satu endpoint,
kontraknya jelas dan tidak bergantung pada file yang tidak bisa diubah.

`kd_driver` **wajib** diisi. Tanpa kode driver, endpoint membalas `400` dengan
pesan "Kode driver wajib diisi." supaya penugasan milik driver lain tidak
bisa dibaca.

Kolom yang dikirim per penugasan:

| Kelompok | Kolom |
|---|---|
| Identitas | `kd_peminjaman`, `nama_peminjam`, `telp_peminjaman`, `kd_driver`, `nama_driver`, `telp_driver` |
| Kendaraan | `kd_kendaraan`, `nama_kendaraan`, `plat`, `jenis_kendaraan` (`mobil`/`motor`), `kapasitas`, `jenis_bbm`, `foto_kendaraan` |
| Penugasan | `tujuan`, `jenis_tugas`, `lokasi_jemput`, `jarak_km`, `keperluan`, `catatan`, `jumlah_penumpang` |
| Jadwal | `tanggal_mulai`, `jam_mulai`, `tanggal_selesai`, `jam_selesai`, `mulai`, `selesai` |
| Status | `status` (kode P/D/S/T), `acc_driver` (P/D) |
| Perjalanan | `kd_perjalanan`, `status_perjalanan`, `km_awal`, `km_akhir`, `tanggal_berangkat`, `jam_berangkat`, `tanggal_kembali`, `jam_kembali` |

`jenis_kendaraan` diseragamkan menjadi `mobil` atau `motor`. Di database,
`dt_kendaraan.jenis` menyimpan kode seperti `J001`, jadi namanya diambil dari
master `dt_jenis_kendaraan`.

### Perjalanan diambil dari baris terbaru

`dt_perjalanan` bisa punya lebih dari satu baris untuk satu peminjaman kalau
perjalanan pernah diulang. Karena itu `dt_perjalanan` tidak di-join langsung,
tapi diambil baris dengan `id_perjalanan` terbesar:

```sql
LEFT JOIN `dt_perjalanan` pr ON pr.id_perjalanan = (
      SELECT MAX(x.id_perjalanan)
        FROM `dt_perjalanan` x
       WHERE x.kd_peminjaman = p.kd_peminjaman
  )
```

Kalau tidak begini, satu penugasan akan muncul beberapa kali di daftar Driver.

### Kolom baru di `dt_peminjaman`

Empat kolom ditambahkan otomatis oleh bootstrap endpoint (idempotent, jadi
aman dipanggil berkali-kali):

| Kolom | Tipe | Isi |
|---|---|---|
| `jarak_km` | decimal(10,2) | perkiraan jarak tempuh, dihitung User |
| `jenis_tugas` | varchar(50) | mis. "Pengantaran Dokumen" |
| `lokasi_jemput` | varchar(100) | mis. "UP3 Magelang" |
| `jam_mulai` | time | jam rencana mulai |
| `jam_selesai` | time | jam rencana selesai |

Semuanya nullable, jadi baris lama tidak berubah.

### Menyimpan jadwal: `aksi=simpan_keberangkatan`

`peminjaman.php` hanya menyimpan tanggal, padahal form User sudah menanyakan
jamnya. Setelah pengajuan dibuat, aplikasi User mengirim satu request lagi:

```
POST alur_driver.php
aksi=simpan_keberangkatan
kd_peminjaman=PJM202610210001
jarak_km=5.07
jam_mulai=08:00
jam_selesai=10:00
```

Server menyimpan jarak dan jam tersebut, lalu Driver langsung melihat jadwal
lengkap di form penugasan. Aksi lama `simpan_jarak` masih diterima sebagai
alias.

---

## 8. Peta layar Driver ke alur desain

| Layar desain | File aplikasi | Endpoint |
|---|---|---|
| Beranda | `lib/pages/driver/driver_home_page.dart` | `aksi=tugas` |
| Detail Penugasan (Terima) | `lib/pages/driver/driver_task_detail_page.dart` | `aksi=tugas`, `aksi=terima` |
| Input Pengajuan BBM/Daya | `lib/pages/driver/fueling_request_page.dart` | `upload.php`, `aksi=pengajuan` |
| Menunggu ACC Admin | `lib/pages/driver/driver_waiting_page.dart` | `aksi=tugas` |
| Notifikasi | `lib/pages/driver/driver_notification_page.dart` | `notifikasi.php` |
| Mulai / Dalam Perjalanan | `lib/pages/driver/driver_trip_page.dart` | `aksi=mulai` |
| Konfirmasi Selesai | `lib/pages/driver/driver_trip_confirm_page.dart` | `upload.php` (bukti struk), `aksi=selesai` |
| Ringkasan Perjalanan | `lib/pages/driver/driver_trip_summary_page.dart` | `aksi=tugas` |
| Kendaraan | `lib/pages/driver/driver_vehicle_page.dart` | `aksi=tugas` |
| Profil | `lib/pages/driver/driver_profile_page.dart` | - |

Layar pendukung: `driver_task_list_page.dart` (daftar semua penugasan),
`driver_history_page.dart` (riwayat tugas), dan `driver_info_page.dart`
(pengaturan, bantuan, tentang aplikasi).

Komponen desain bersama ada di `lib/widgets/driver_ui.dart`: app bar, kartu,
kartu statistik, baris informasi, lencana status, dan tombol utama.

---

## 9. Master energi: harga dan tarif

Form pengajuan Driver menampilkan harga per liter dan tarif per kWh di dalam
dropdown, lalu menghitung total biaya otomatis. Harga **tidak** ditulis di
dalam aplikasi: semuanya dibaca dari master server.

| Master | Isi | Dipakai untuk |
|---|---|---|
| `dt_bbm` | `kd_bbm`, `jenis_bbm`, `harga_bbm` | dropdown jenis BBM + harga per liter |
| `dt_tarif_listrik` | `kd_tarif`, `golongan`, `tarif_per_kwh` | dropdown tarif listrik + tarif per kWh |

Sumbernya endpoint `referensi.php`, dibaca aplikasi lewat
`ApiReferenceService` (`lib/services/api_reference_service.dart`).

### Master yang ditambahkan

`server/php/seed_master_energi.php` (sudah dijalankan sekali pada 21 Oktober
2026) menambahkan dua baris yang belum ada:

| Tabel | Kode | Isi | Alasan |
|---|---|---|---|
| `dt_bbm` | `BBM003` | PERTAMAX TURBO, Rp 13.500 | jenis BBM ini ada di desain form tapi belum ada di master |
| `dt_tarif_listrik` | `TARIF002` | R1/1700, Rp 1.700/kWh | tarif sesuai desain form |

**Baris yang sudah ada tidak diubah.** `dt_transaksi_bbm` dan
`dt_transaksi_charging` memakai harga master saat baris dibuat, jadi
mengubah harga lama membuat riwayat transaksi tidak konsisten dengan nilai
`rupiah` yang sudah tercatat.

Skripnya idempotent: menjalankannya dua kali tidak menambah baris ganda.
Untuk mengubah harga, Admin cukup mengedit `dt_bbm` atau
`dt_tarif_listrik` di phpMyAdmin; aplikasinya langsung mengikuti.

### Harga dihitung server

Driver hanya mengirim **kode** jenis BBM (`kd_bbm`) atau tarif listrik
(`kd_tarif`), bukan harganya. Server membaca harga dari master:

```sql
SELECT harga_bbm FROM dt_bbm WHERE kd_bbm = ?   -- untuk BBM
SELECT tarif_per_kwh FROM dt_tarif_listrik WHERE kd_tarif = ?   -- untuk listrik
```

Jadi ringkasan biaya di layar dan nilai `rupiah` yang tersimpan di database
selalu berasal dari sumber yang sama. Bukti:

| Pengajuan | Master | Jumlah | `harga_bbm` / `tarif_per_kwh` | `rupiah` |
|---|---|---|---|---|
| TRX004 | BBM003 PERTAMAX TURBO | 119 liter | 13.500 | 1.606.500 |
| CHG20261013005 | TARIF001 R1/900 | 120 kWh | 1.352 | 162.240 |

---

## 10. Alur Driver setelah Admin menyetujui

| Tahap | Tombol di Beranda | Halaman tujuan |
|---|---|---|
| Driver belum menerima | "Terima Pengajuan" | form pengajuan pengisian |
| Pengajuan sudah dikirim | "Proses Pengisian" | form pengajuan pengisian |
| Admin menyetujui | "Mulai Perjalanan" | layar perjalanan (peta) |
| Perjalanan berjalan | "Selesaikan Perjalanan" | konfirmasi odometer + bukti struk |
| Perjalanan ditutup | "Lihat Ringkasan" | ringkasan perjalanan |

Tahapnya dihitung dari data nyata, bukan dari pilihan di layar:

- `dt_peminjaman.acc_driver` = 'D' berarti Driver sudah menerima tugas.
- `dt_transaksi_bbm.status_verifikasi` / `dt_transaksi_charging.status`
  bernilai 'Disetujui' (atau 'D') berarti pengajuan sudah disetujui Admin.
- `dt_perjalanan.status` = 'BERANGKAT' berarti perjalanan sedang berjalan.

Halaman detail penugasan dimuat ulang otomatis saat dibuka, supaya tombolnya
langsung sesuai tahap terbaru setelah Admin menyetujui di panel.

### Dua representasi status, satu arti

`dt_transaksi_bbm` punya **dua** kolom status:

| Kolom | Isi | Ditulis oleh |
|---|---|---|
| `status_verifikasi` | teks: 'Menunggu', 'Disetujui', 'Ditolak', 'Selesai' | **panel admin** |
| `status` | kode: 'P', 'D', 'S', 'T' | endpoint `alur_driver.php` |

Tombol Setuju / Tolak di panel **hanya** menulis `status_verifikasi`.
Kolom `status` kode satu huruf tetap 'P'. Karena itu pemeriksaan "sudah
disetujui?" membaca keduanya:

```sql
AND (status_verifikasi IN ('Disetujui', 'Selesai') OR status IN ('D', 'S'))
```

`dt_transaksi_charging` tidak punya `status_verifikasi`, jadi statusnya hanya
ada di kolom kode.

Sebelum pemeriksaan ini dibuat, perjalanan tidak bisa dimulai setelah Admin
menyetujui lewat panel: `aksi=mulai` membalas "Pengajuan pengisian harus
disetujui Admin sebelum memulai perjalanan." meskipun panel sudah
menyetujuinya.

### Jumlah dan biaya tidak hilang saat perjalanan ditutup

`aksi=selesai` hanya menulis ulang `liter` / `kwh` kalau Driver mengirim
jumlah realisasi. Kalau tidak, **jumlah yang diminta saat pengajuan tetap
dipertahankan** beserta biayanya. Kalau tidak begitu, panel kehilangan
angkanya begitu perjalanan ditutup.

### Notifikasi perjalanan selesai

`aksi=selesai` mengirim notifikasi "Perjalanan Selesai" ke dua pihak:

| Penerima | Sumber akun |
|---|---|
| Driver | `dt_user.kd_user` yang `kd_driver`-nya sama |
| Peminjam | `dt_peminjaman.kd_user` |

Tipe notifikasi `PERJALANAN_SELESAI`, jadi aplikasi memetakannya ke kategori
"Perjalanan" (`notifikasi.php` membaca `status_verifikasi` atau `status`).
Pesannya menyebut tujuan dan jarak tempuh.

---

## 11. Halaman antrean User hanya baca-saja

Di "Antrean Saya", status **"Menunggu Persetujuan Admin"** dan **"Menunggu
Driver Memulai"** ditampilkan sebagai keterangan, bukan tombol. Keduanya
tidak bisa ditekan.

Alasannya: persetujuan pengajuan dikendalikan Admin, dan memulai perjalanan
dikendalikan Driver. User tidak punya tindakan apa pun di antrean.

"Detail Perjalanan" tetap bisa ditekan karena isinya murni informasi
perjalanan, bukan tindakan. Jalur lain ke halaman yang sama tersedia dari
"Aktivitas" pada halaman beranda.

### Perjalanan yang sudah selesai tetap terlihat

Kalau Driver menutup perjalanan, `dt_peminjaman.status` menjadi 'S'. Supaya
User langsung tahu perjalanannya selesai, pemuat peminjaman mengembalikan
perjalanan terakhir yang sudah selesai ketika tidak ada peminjaman aktif.
Jadi antrean menampilkan lencana "Selesai" dan langkah terakhir pada progress
bar, bukan halaman kosong.

---

## 12. Cara memverifikasi sendiri

```
http://localhost/flutterpln_api/api/alur_driver.php?aksi=daftar&kd_driver=A001
http://localhost/flutterpln_api/api/alur_driver.php?aksi=tugas&kd_driver=A001
http://localhost/flutterpln_api/api/alur_driver.php?aksi=info_skema
http://localhost/flutterpln_api/api/referensi.php
```

`info_skema` menampilkan seluruh tabel beserta kolomnya - berguna untuk
mencocokkan dengan perubahan apa pun di sisi server.

Panel admin modin:

```
http://localhost/modin/pages/Users/loginpage.php   (Super / Admin)
http://localhost/modin/pages/SuperAdmin/adminpanel.php?page=bbm
```

Tombol Setuju / Tolak di panel mengirim `aksi_verifikasi_bbm` ke
`adminpanel.php` dengan `id_transaksi_bbm` (angka id, bukan kode transaksi).

---

## 13. Kalau ada masalah

| Gejala | Penyebab |
|---|---|
| "Koneksi database tidak tersedia." | File `config/database.php` tidak memuat, atau fungsi `db()` tidak ada |
| "Kode driver wajib diisi." | `aksi=tugas` dipanggil tanpa `kd_driver` |
| "Pengajuan ini sudah diputuskan." | `status_verifikasi` bukan `Menunggu` (sudah pernah diputuskan panel) |
| "Pengajuan pengisian harus disetujui Admin sebelum memulai perjalanan." | Belum ada baris pengisian untuk perjalanan itu dengan status `Disetujui` |
| "Peminjaman ini bukan milik driver tersebut." | `kd_driver` yang dikirim tidak sama dengan `dt_peminjaman.kd_driver` |
| "Perjalanan sudah dimulai." | Sudah ada baris `dt_perjalanan` berstatus `BERANGKAT` untuk peminjaman itu |
| "Sudah ada pengajuan pengisian untuk perjalanan ini." | Sudah ada baris pengisian dengan status 'P' atau 'D' untuk peminjaman yang sama |
| Dropdown jenis BBM kosong | `dt_bbm` kosong, atau `referensi.php` tidak bisa dibaca |

Semua pesan itu berasal dari pemeriksaan di server, bukan dari aplikasi.

---

## 14. Perjalanan berjalan: jarak dan waktu

Selama perjalanan berjalan, halaman Driver menampilkan:

| Kolom | Sumber |
|---|---|
| Jarak Ditempuh | waktu sejak berangkat × kecepatan rata-rata, dibatasi panjang rute |
| Waktu Berjalan | `jam_berangkat` + waktu berjalan, format `HH:MM:SS` |
| Rute direncanakan | `dt_peminjaman.jarak_km` |

Perhitungannya ada di `lib/utils/perjalanan_live.dart`. Aplikasi belum
terhubung GPS atau sensor odometer, jadi jarak diperkirakan dari waktu
berjalan (40 km/jam, sama dengan catatan perjalanan milik User).

Sumber waktunya adalah server: `dt_perjalanan.tanggal_berangkat` dan
`jam_berangkat`, jadi angkanya sama di perangkat Driver maupun peminjam.

### Bukti struk sebelum perjalanan ditutup

Di layar perjalanan yang sedang berjalan ada bagian "Bukti Struk
Pembelian". Driver bisa melampirkan foto struk BBM atau listrik di sana,
sebelum menekan "Selesaikan Perjalanan". Foto itu dibawa ke halaman
konfirmasi, diunggah ke server, lalu disimpan pada kolom `foto_struk` dan
`foto_km` - kolom yang dibaca panel admin.

Jadi panel tetap bisa menampilkan bukti pembeliannya.
