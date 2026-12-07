import 'package:flutter/material.dart';

import '../models/app_notification.dart';
import '../utils/constants.dart';

/// Kartu satu notifikasi pada halaman Notifikasi Driver.
///
/// Isinya: ikon sesuai kategori, judul, ringkasan, waktu relatif, dan titik
/// biru penanda belum dibaca. Kartu yang belum dibaca diberi latar sedikit
/// lebih biru dan garis tepi biru supaya terlihat berbeda tanpa harus
/// membaca teksnya.
class DriverNotificationCard extends StatelessWidget {
  const DriverNotificationCard({
    super.key,
    required this.notification,
    this.onTap,
  });

  final AppNotification notification;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final style = driverNotificationStyle(notification.kategori);
    final belumDibaca = !notification.isRead;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(AppRadius.large),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.large),
        child: Ink(
          padding: const EdgeInsets.all(AppSpacing.xl),
          decoration: BoxDecoration(
            color: belumDibaca ? AppColors.primarySoft : Colors.white,
            borderRadius: BorderRadius.circular(AppRadius.large),
            border: Border.all(
              color: belumDibaca ? AppColors.borderBlue : AppColors.border,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: style.background,
                  shape: BoxShape.circle,
                ),
                child: Icon(style.icon, color: style.foreground, size: 19),
              ),
              const SizedBox(width: AppSpacing.xl),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            notification.title,
                            style: TextStyle(
                              color: AppColors.textStrong,
                              fontSize: 10,
                              fontWeight: belumDibaca
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                        // Titik penanda belum dibaca.
                        if (belumDibaca) ...[
                          const SizedBox(width: AppSpacing.sm),
                          Container(
                            margin: const EdgeInsets.only(top: 4),
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      notification.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 8.5,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: style.background,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Text(
                            notification.kategori.label,
                            style: TextStyle(
                              color: style.foreground,
                              fontSize: 7,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            notification.waktuRelatif,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textSubtle,
                              fontSize: 7.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Warna dan ikon untuk satu kategori notifikasi.
({Color background, Color foreground, IconData icon}) driverNotificationStyle(
  NotificationCategory kategori,
) => switch (kategori) {
  // Penugasan biru: tugas baru, perubahan, dan pembatalan.
  NotificationCategory.penugasan => (
    background: AppColors.primarySoft,
    foreground: AppColors.primary,
    icon: Icons.assignment_ind_rounded,
  ),
  // Pengisian hijau: mengisi kendaraan.
  NotificationCategory.pengisian => (
    background: AppColors.successSoft,
    foreground: AppColors.successText,
    icon: Icons.local_gas_station_rounded,
  ),
  // Perjalanan ungu: perjalanan dan=rute.
  NotificationCategory.perjalanan => (
    background: const Color(0xFFF4F1FF),
    foreground: const Color(0xFF7B61FF),
    icon: Icons.alt_route_rounded,
  ),
  NotificationCategory.semua => (
    background: AppColors.primarySoft,
    foreground: AppColors.primary,
    icon: Icons.notifications_none,
  ),
};
