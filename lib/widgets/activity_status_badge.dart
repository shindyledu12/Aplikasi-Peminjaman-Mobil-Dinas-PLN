import 'package:flutter/material.dart';

import '../models/recent_activity.dart';

/// Warna latar dan teks untuk badge status aktivitas.
///
/// Dipakai bersama oleh section "Aktivitas Terakhir" di Beranda dan
/// halaman "Aktivitas Terakhir", supaya satu status selalu tampil sama
/// di kedua tempat.
({Color background, Color foreground}) activityStatusColors(
  RecentActivityStatus status,
) => switch (status) {
  RecentActivityStatus.menunggu => (
    background: const Color(0xFFEAF3FF),
    foreground: const Color(0xFF0B75D1),
  ),
  RecentActivityStatus.antrean => (
    background: const Color(0xFFFFE7A8),
    foreground: const Color(0xFF9A6A00),
  ),
  RecentActivityStatus.disetujui => (
    background: const Color(0xFFC8F0CE),
    foreground: const Color(0xFF1E9B3B),
  ),
  RecentActivityStatus.dalamPerjalanan => (
    background: const Color(0xFFE0F2FE),
    foreground: const Color(0xFF0284C7),
  ),
  RecentActivityStatus.selesai => (
    background: const Color(0xFFE3E7EB),
    foreground: const Color(0xFF6B7680),
  ),
  RecentActivityStatus.ditolak => (
    background: const Color(0xFFF8D7DA),
    foreground: const Color(0xFFB02A37),
  ),
};

/// Ikon untuk satu baris "Aktivitas Terakhir".
///
/// Peminjaman dibedakan mobil/motor; pengisian BBM memakai ikon pompa dan
/// pengisian daya listrik memakai ikon petir supaya ketiganya cepat
/// dikenali di daftar.
IconData activityIcon(RecentActivity item) => switch (item.jenisAktivitas) {
  RecentActivityJenisAktivitas.bbm => Icons.local_gas_station,
  RecentActivityJenisAktivitas.listrik => Icons.bolt,
  RecentActivityJenisAktivitas.peminjaman =>
    item.jenis == RecentActivityJenis.motor
        ? Icons.two_wheeler
        : Icons.directions_car,
};
