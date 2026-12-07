-- =====================================================================
--  Role Driver — PLN UP3 Magelang
-- ---------------------------------------------------------------------
--  Jalankan script ini SATU KALI di database MySQL yang dipakai backend
--  (XAMPP di localhost, database `nama_database_anda`).
--
--  Fungsi script ini:
--  1. Menambah kolom `kd_driver` ke `dt_user` supaya akun Driver bisa
--     ditautkan ke baris miliknya di `dt_driver`.
--  2. Membuat akun Driver dengan username `driver` / password
--     `driver123`.
--
--  Yang SENGAJA tidak diubah: `dt_notifikasi`. Notifikasi Driver memakai
--  kolom `kd_user` yang sudah ada, jadi tidak perlu tabel atau kolom baru.
--
--  Setelah script ini dijalankan, TIDAK ada perubahan PHP yang wajib ada:
--  `login.php` sudah mengirim `role` apa adanya, dan aplikasinya yang
--  membaca role `3` untuk membuka area Driver. Kolom `kd_driver` bersifat
--  opsional — kalau backend belum mengirimnya, akun Driver tetap bisa login
--  dan membuka notifikasinya sendiri.
-- =====================================================================

-- ---------------------------------------------------------------------
--  1. Kolom penghubung dt_user -> dt_driver
-- ---------------------------------------------------------------------
--  Dibuat nullable supaya baris user yang sudah ada tidak perlu diubah
--  dan rollback cukup `DROP COLUMN`.
--
--  Catatan panjang kolom `kd_user` adalah varchar(6), jadi `kd_driver`
--  (`A001`, `UP3.00`) muat di dalamnya.

ALTER TABLE `dt_user`
  ADD COLUMN `kd_driver` varchar(6) DEFAULT NULL AFTER `role`;

-- Membantu pencarian Driver lewat kode kendaraannya.
ALTER TABLE `dt_user`
  ADD KEY `ix_dt_user_kd_driver` (`kd_driver`);

-- ---------------------------------------------------------------------
--  2. Akun Driver
-- ---------------------------------------------------------------------
--  role  : '3' = Driver. Nilai ini dibaca aplikasi Flutter untuk membuka
--          area Driver. ('1' = Admin, '2' = user biasa)
--  status: 'A' = aktif, sama seperti user lain.
--
--  Password disimpan polos, mengikuti data yang sudah ada di tabel ini
--  (contohnya user `budi` / `budi123`).

INSERT INTO `dt_user`
  (`id_user`, `kd_user`, `nama`, `user`, `password`, `email`, `no_telp`,
   `unit_kerja`, `nip`, `foto`, `role`, `kd_driver`, `status_user`, `created_at`)
VALUES
  (3, 'DRV001', 'Joko', 'driver', 'driver123', NULL, '089888009889',
   'Driver UP3 Magelang', NULL, NULL, '3', 'A001', 'A', current_timestamp());

-- ---------------------------------------------------------------------
--  3. Verifikasi
-- ---------------------------------------------------------------------
--  Jalankan dua SELECT di bawah; hasil yang diharapkan:
--    akun     -> DRV001 | driver | 3
--    driver   -> A001   | Joko
--
-- SELECT `kd_user`, `user`, `role`, `kd_driver`
--   FROM `dt_user` WHERE `user` = 'driver';
--
-- SELECT `kd_driver`, `nama` FROM `dt_driver` WHERE `nama` = 'Joko';


-- =====================================================================
--  CATATAN: notifikasi untuk Driver
-- ---------------------------------------------------------------------
--  `notifikasi.php` sudah bisa mengirim notifikasi ke akun Driver karena
--  tabel `dt_notifikasi` punya kolom `kd_user`. Agar Driver menerima
--  notifikasi, backend cukup menulis satu baris dengan `kd_user` = 'DRV001'.
--
--  File PHP tidak ada di repo Flutter ini, jadi bagian di bawah harus
--  diterapkan langsung di XAMPP (folder `flutterpln_api/api`).
--
--  ---------------------------------------------------------------------
--  1. WAJIB: kirim `kd_peminjaman` di respons notifikasi.php
--  ---------------------------------------------------------------------
--  Saat ini respons `notifikasi.php` tidak memuat `kd_peminjaman`, padahal
--  kolomnya ada di `dt_notifikasi`. Aplikasi memakai kolom ini sebagai
--  referensi untuk membuka detail penugasan yang benar. Tanpa ini, tombol
--  "Lihat Penugasan" tidak muncul (halaman tetap aman, hanya tombolnya
--  disembunyikan).
--
--  Tambahkan `kd_peminjaman` ke SELECT dan ke array JSON-nya, misalnya:
--
--    SELECT id_notifikasi AS id,
--           kd_notifikasi AS kd_notifikasi,
--           kd_peminjaman,          <-- tambahkan baris ini
--           ...
--
--    'kd_peminjaman' => $row['kd_peminjaman'],
--
--  Tidak ada perubahan skema database untuk bagian ini.
--
--  ---------------------------------------------------------------------
--  2. Menulis notifikasi penugasan saat Admin menugaskan Driver
--  ---------------------------------------------------------------------
--  Sisipkan baris berikut SETELAH status `dt_peminjaman` dan `kd_driver`
--  benar-benar tersimpan, supaya Driver tidak menerima penugasan yang
--  ternyata gagal disimpan.
--
--    INSERT INTO dt_notifikasi
--      (kd_notifikasi, kd_user, kd_peminjaman, judul, pesan, tipe, dibaca)
--    VALUES
--      (CONCAT('NTF', DATE_FORMAT(NOW(), '%Y%m%d%H%i%s')),
--       :kd_driver_user,          -- 'DRV001', dari dt_user.kd_driver
--       :kd_peminjaman,
--       'Penugasan Baru',
--       CONCAT('Anda ditugaskan mengendarai ', :nama_kendaraan,
--              ' (', :plat, ') pada ', :jadwal),
--       'driver_ditugaskan',
--       0);
--
--  Peristiwa lain memakai baris serupa, hanya `judul`, `pesan`, dan `tipe`:
--
--    Admin mengganti driver   -> 'Penugasan Diubah'     / 'penugasan_diubah'
--    Admin membatalkan tugas  -> 'Penugasan Dibatalkan' / 'penugasan_dibatalkan'
--    Pengisian disetujui      -> 'Pengisian Disetujui'  / 'pengisian_disetujui'
--    Pengisian ditolak        -> 'Pengisian Ditolak'    / 'pengisian_ditolak'
--    Perjalanan selesai       -> 'Perjalanan Selesai'   / 'perjalanan_selesai'
--
--  Untuk "Tandai Semua Dibaca" tidak perlu endpoint baru: aplikasinya
--  memanggil endpoint per-notifikasi yang sudah ada satu per satu.
--
--  ---------------------------------------------------------------------
--  3. Cegah notifikasi duplikat untuk satu peristiwa
--  ---------------------------------------------------------------------
--  Kode `kd_notifikasi` sudah punya UNIQUE KEY, jadi dua request dengan
--  kode yang sama tidak akan tersimpan dua kali. Untuk mencegah satu
--  peristiwa menghasilkan banyak baris, penjaga berikut dipakai di PHP
--  sebelum INSERT:
--
--    SELECT COUNT(*) FROM dt_notifikasi
--     WHERE kd_peminjaman = :kd_peminjaman
--       AND kd_user       = :kd_driver_user
--       AND tipe          = :tipe;
--    -- kalau > 0, lewati INSERT.
--
--  Cara ini cukup karena pengunlikean dilakukan di sisi PHP, tanpa perlu
--  menambah constraint baru yang bisa menggagalkan penulisan notifikasi.
-- =====================================================================