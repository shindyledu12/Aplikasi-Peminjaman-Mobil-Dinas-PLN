import 'package:flutter/material.dart';

import '../utils/constants.dart';

/// Ikon lonceng dengan badge jumlah notifikasi belum dibaca.
///
/// Dipakai di Beranda Driver untuk membuka halaman Notifikasi. Badge
/// menampilkan angka, atau `99+` kalau jumlahnya lewat 99 supaya tidak pernah
/// membuat lonceng jadi lebar.
class NotificationBell extends StatelessWidget {
  const NotificationBell({
    super.key,
    required this.onTap,
    this.unreadCount = 0,
  });

  final VoidCallback onTap;
  final int unreadCount;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        IconButton(
          onPressed: onTap,
          tooltip: 'Notifikasi',
          icon: const Icon(
            Icons.notifications_none,
            color: AppColors.textStrong,
          ),
        ),
        if (unreadCount > 0)
          Positioned(
            right: 2,
            top: 2,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
              constraints: const BoxConstraints(minWidth: 14),
              decoration: BoxDecoration(
                color: AppColors.danger,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: Text(
                unreadCount > 99 ? '99+' : '$unreadCount',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 7,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
