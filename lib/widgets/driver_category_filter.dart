import 'package:flutter/material.dart';

import '../models/app_notification.dart';
import '../utils/constants.dart';

/// Baris tab filter kategori pada halaman Notifikasi Driver.
///
/// Kategorinya mengikuti kategori notifikasi yang tersimpan di server:
/// Semua, Penugasan, Pengisian, dan Perjalanan. Baris ini berbentuk tab
/// bergaris bawah supayafiltration mudah dibaca, dan label panjang tidak
/// pernah terpotong karena tab memakai [Expanded].
class DriverCategoryFilter extends StatelessWidget {
  const DriverCategoryFilter({
    super.key,
    required this.selected,
    required this.onChanged,
    required this.jumlahPerKategori,
  });

  final NotificationCategory selected;
  final ValueChanged<NotificationCategory> onChanged;

  /// Jumlah notifikasi tiap kategori, dipakai sebagai angka pada tab.
  final Map<NotificationCategory, int> jumlahPerKategori;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.pageHorizontal,
      ),
      child: Row(
        children: <Widget>[
          for (final NotificationCategory kategori
              in NotificationCategory.values)
            Expanded(
              child: _Tab(
                // Label kategori juga dipakai sebagai badge pada kartu, jadi
                // tab memakai key sendiri supaya tidak pernah tertukar saat
                // ditekan.
                key: ValueKey<String>('driver_filter_${kategori.name}'),
                label: kategori.label,
                jumlah: jumlahPerKategori[kategori] ?? 0,
                aktif: kategori == selected,
                onTap: () => onChanged(kategori),
              ),
            ),
        ],
      ),
    );
  }
}

/// Satu tab kategori.
class _Tab extends StatelessWidget {
  const _Tab({
    super.key,
    required this.label,
    required this.jumlah,
    required this.aktif,
    required this.onTap,
  });

  final String label;
  final int jumlah;
  final bool aktif;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.only(top: AppSpacing.md),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: aktif ? AppColors.primary : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: aktif ? AppColors.primary : AppColors.textMuted,
                fontSize: 9.5,
                fontWeight: aktif ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            // Angka kategori disembunyikan saat nol supaya tab tidak ramai
            // dengan angka yang tidak berarti.
            if (jumlah > 0)
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: AppSpacing.sm),
                child: Text(
                  '$jumlah',
                  style: TextStyle(
                    color: aktif ? AppColors.primary : AppColors.textSubtle,
                    fontSize: 8,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              )
            else
              const SizedBox(height: AppSpacing.sm + 10),
          ],
        ),
      ),
    );
  }
}
