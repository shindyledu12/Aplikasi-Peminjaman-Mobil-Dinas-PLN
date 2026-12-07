import 'package:flutter/material.dart';

import '../utils/constants.dart';

/// Baris informasi perkiraan jarak tempuh.
///
/// Dipakai di form pengajuan peminjaman User, supaya jarak antara titik
/// jemput dan tujuan terlihat sejak awal dan tidak perlu dihitung ulang
/// oleh Driver.
class JarakInfo extends StatelessWidget {
  const JarakInfo({super.key, required this.jarak});

  /// Perkiraan jarak dalam kilometer.
  final double jarak;

  @override
  Widget build(BuildContext context) {
    final String label = '${jarak.toStringAsFixed(1)} km';

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.route_rounded, size: 14, color: AppColors.primary),
          const SizedBox(width: AppSpacing.sm),
          const Expanded(
            child: Text(
              'Perkiraan jarak tempuh',
              style: TextStyle(color: AppColors.textMuted, fontSize: 8.5),
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.primary,
              fontSize: 9,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
