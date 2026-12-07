import 'package:flutter/material.dart';

import '../models/driver_task.dart';
import '../utils/constants.dart';
import 'driver_task_stage_badge.dart';

/// Kartu satu penugasan Driver.
///
/// Menampilkan kendaraan, peminjam, tujuan, jadwal, tahap tugas, dan tombol
/// aksi utama. Tombol aksi sengaja memakai nilai [aksiLabel] dari luar supaya
/// labelnya selalu sesuai tahap yang dihitung dari data.
class DriverTaskCard extends StatelessWidget {
  const DriverTaskCard({
    super.key,
    required this.task,
    required this.stage,
    this.onTap,
    this.aksiLabel,
    this.onAksi,
    this.lihatPenugasan = false,
  });

  final DriverTask task;
  final DriverTaskStage stage;
  final VoidCallback? onTap;

  /// Label tombol aksi, mis. "Mulai Perjalanan".
  final String? aksiLabel;

  final VoidCallback? onAksi;

  /// True kalau kartu ini hanya ringkasan penugasan.
  ///
  /// Dipakai di bagian "Penugasan Terbaru": kartu di sana belum bisa
  /// dikerjakan, jadi yang ditampilkan hanya tombol "Lihat Penugasan". Bagian
  /// "Tugas Aktif" memakai tombol aksi sesuai tahap, jadi kedua bagian tidak
  /// menampilkan tombol yang sama.
  final bool lihatPenugasan;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(AppRadius.large),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.large),
        child: Ink(
          padding: const EdgeInsets.all(AppSpacing.xl),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppRadius.large),
            border: Border.all(color: AppColors.border),
            boxShadow: AppShadows.card,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  DriverTaskStageIcon(stage, ukuran: 38),
                  const SizedBox(width: AppSpacing.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          task.vehicleName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textStrong,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${task.plateNumber} • ${task.vehicleCode}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textSubtle,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  DriverTaskStageChip(stage),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              _Baris(
                ikon: Icons.person_outline_rounded,
                label: task.borrowerName,
              ),
              const SizedBox(height: AppSpacing.sm),
              _Baris(ikon: Icons.place_outlined, label: task.tujuan),
              const SizedBox(height: AppSpacing.sm),
              _Baris(
                ikon: Icons.event_outlined,
                label: '${task.jadwalMulai} s.d ${task.returnDate}',
              ),
              if (lihatPenugasan) ...<Widget>[
                const SizedBox(height: AppSpacing.md),
                const Divider(height: 1, color: AppColors.border),
                const SizedBox(height: AppSpacing.md),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    const Text(
                      'Lihat Penugasan',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 3),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: AppColors.primary,
                    ),
                  ],
                ),
              ] else if (aksiLabel != null && onAksi != null) ...<Widget>[
                const SizedBox(height: AppSpacing.lg),
                SizedBox(
                  height: 38,
                  child: ElevatedButton.icon(
                    onPressed: onAksi,
                    icon: Icon(_ikonAksi(stage), size: 16),
                    label: Text(aksiLabel!),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _warnaAksi(stage),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.small),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static IconData _ikonAksi(DriverTaskStage tahap) => switch (tahap) {
    DriverTaskStage.menungguPersetujuanDriver => Icons.how_to_reg_rounded,
    DriverTaskStage.perluPengisian => Icons.local_gas_station_rounded,
    DriverTaskStage.menungguPersetujuanPengisian => Icons.hourglass_top_rounded,
    DriverTaskStage.siapBerangkat => Icons.play_arrow_rounded,
    DriverTaskStage.sedangBerjalan => Icons.flag_rounded,
    DriverTaskStage.selesai => Icons.receipt_long_rounded,
  };

  static Color _warnaAksi(DriverTaskStage tahap) => switch (tahap) {
    // Menunggu pengisian memakai oranye, sama dengan tahapnya.
    DriverTaskStage.perluPengisian => const Color(0xFFD97706),
    DriverTaskStage.menungguPersetujuanPengisian => const Color(0xFFCA8A04),
    DriverTaskStage.siapBerangkat => const Color(0xFF16A34A),
    DriverTaskStage.sedangBerjalan => const Color(0xFF7C3AED),
    _ => AppColors.primary,
  };
}

/// Baris kecil: ikon, label, dan nilai.
class _Baris extends StatelessWidget {
  const _Baris({required this.ikon, required this.label});

  final IconData ikon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(ikon, size: 14, color: AppColors.textSubtle),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
        ),
      ],
    );
  }
}
