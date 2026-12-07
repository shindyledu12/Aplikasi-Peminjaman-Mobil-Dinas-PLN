import 'package:flutter/material.dart';

import '../models/history_models.dart';
import '../models/recent_activity.dart';
import '../pages/energy_transaction_detail_page.dart';
import '../pages/queue_page.dart';
import '../pages/trip_detail_page.dart';

/// Membuka halaman yang tepat untuk satu baris "Aktivitas Terakhir".
///
/// Satu fungsi dipakai bersama oleh Beranda dan halaman seluruh riwayat,
/// supaya ketukan di kedua tempat selalu membuka halaman yang sama untuk
/// aktivitas yang sama.
///
/// Penentuan halaman memakai [RecentActivity.id] milik baris yang diketuk:
/// - `PJM...` → nomor peminjaman dari `dt_peminjaman`.
/// - `TRX...` → kode transaksi dari `dt_transaksi_bbm`.
/// - `CHG...` → kode transaksi dari `dt_transaksi_charging`.
///
/// Nomor itu diteruskan sebagai parameter halaman tujuan, jadi detail yang
/// terbuka mengambil data berdasarkan kode yang dipilih. Tidak ada indeks
/// daftar yang dipakai, dan halaman seluruh riwayat tidak dipakai sebagai
/// pengganti detail.
void openActivityDetail(BuildContext context, RecentActivity item) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => switch (item.jenisAktivitas) {
        // Pengisian BBM/daya listrik: detail satu transaksi, dicari lewat
        // kode transaksinya. Riwayat lengkap kendaraannya tetap bisa
        // dibuka dari halaman detail itu.
        RecentActivityJenisAktivitas.bbm => EnergyTransactionDetailPage(
          idTransaksi: item.id,
          type: HistoryEnergyType.bbm,
          kdKendaraan: item.kdKendaraan,
          labelKendaraan: item.labelKendaraan,
        ),
        RecentActivityJenisAktivitas.listrik => EnergyTransactionDetailPage(
          idTransaksi: item.id,
          type: HistoryEnergyType.listrik,
          kdKendaraan: item.kdKendaraan,
          labelKendaraan: item.labelKendaraan,
        ),
        // Perjalanan yang sudah ditutup membuka Detail Perjalanan; yang
        // masih berjalan membuka Antrean Saya untuk peminjaman itu saja,
        // sehingga alur Pengajuan -> Antrean -> Selesai tetap terlihat.
        RecentActivityJenisAktivitas.peminjaman =>
          item.status.perjalananDitutup
              ? TripDetailPage(kdPeminjaman: item.id)
              : QueuePage(kdPeminjaman: item.id),
      },
    ),
  );
}
