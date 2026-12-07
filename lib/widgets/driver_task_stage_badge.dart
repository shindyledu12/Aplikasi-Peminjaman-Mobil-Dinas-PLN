import 'package:flutter/material.dart';

import '../models/driver_task.dart';
import '../utils/constants.dart';

/// Warna dan ikon untuk satu tahap tugas Driver.
///
/// Warna dibuat berbeda jelas antar tahap supaya Driver bisa tahu apa yang
/// harus dilakukan tanpa harus membaca teksnya.
({Color background, Color foreground, IconData icon}) driverTaskStageStyle(
  DriverTaskStage tahap,
) => switch (tahap) {
  // Biru: Admin sudah menyetujui, Driver belum menerima penugasannya.
  DriverTaskStage.menungguPersetujuanDriver => (
    background: AppColors.primarySoft,
    foreground: AppColors.primary,
    icon: Icons.how_to_reg_rounded,
  ),

  // Oranye: Driver sudah menerima, tapi belum mengajukan pengisian.
  DriverTaskStage.perluPengisian => (
    background: const Color(0xFFFFF4E5),
    foreground: const Color(0xFFB26A00),
    icon: Icons.local_gas_station_rounded,
  ),

  // Kuning: pengajuan sudah dikirim, menunggu keputusan Admin.
  DriverTaskStage.menungguPersetujuanPengisian => (
    background: const Color(0xFFFFF9DB),
    foreground: const Color(0xFF8A6D00),
    icon: Icons.hourglass_top_rounded,
  ),

  // Hijau: sudah boleh berangkat.
  DriverTaskStage.siapBerangkat => (
    background: AppColors.successSoft,
    foreground: AppColors.successText,
    icon: Icons.play_arrow_rounded,
  ),

  // Ungu: perjalanan sedang berjalan.
  DriverTaskStage.sedangBerjalan => (
    background: const Color(0xFFF4F1FF),
    foreground: const Color(0xFF7B61FF),
    icon: Icons.alt_route_rounded,
  ),

  // Abu-abu: sudah selesai.
  DriverTaskStage.selesai => (
    background: AppColors.surfaceMuted,
    foreground: AppColors.textMuted,
    icon: Icons.check_circle_outline,
  ),
};

/// Lingkaran berisi ikon tahap tugas.
class DriverTaskStageIcon extends StatelessWidget {
  const DriverTaskStageIcon(this.tahap, {super.key, this.ukuran = 46});

  final DriverTaskStage tahap;
  final double ukuran;

  @override
  Widget build(BuildContext context) {
    final style = driverTaskStageStyle(tahap);

    return Container(
      width: ukuran,
      height: ukuran,
      decoration: BoxDecoration(
        color: style.background,
        shape: BoxShape.circle,
      ),
      child: Icon(style.icon, color: style.foreground, size: ukuran * 0.48),
    );
  }
}

/// Pil kecil berisi nama tahap tugas.
class DriverTaskStageChip extends StatelessWidget {
  const DriverTaskStageChip(this.tahap, {super.key});

  final DriverTaskStage tahap;

  @override
  Widget build(BuildContext context) {
    final style = driverTaskStageStyle(tahap);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(
          color: style.foreground.withValues(alpha: 0.25),
          width: 0.8,
        ),
      ),
      child: Text(
        tahap.label,
        style: TextStyle(
          color: style.foreground,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
