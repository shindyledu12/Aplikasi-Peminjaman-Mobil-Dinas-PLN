import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/app_notification.dart';
import '../../utils/constants.dart';
import '../../widgets/notification_card.dart';
import '../../widgets/route_map_placeholder.dart';
import '../trip_detail_page.dart';

/// Halaman detail satu notifikasi Driver.
///
/// Halaman ini dipakai untuk semua kategori (Penugasan, Pengisian,
/// Perjalanan) supaya tidak ada satu halaman per kategori. Yang berbeda
/// hanya isi yang ditampilkan, dan semuanya diambil dari notifikasi itu
/// saja: tidak ada data dari notifikasi lain yang ikut tampil.
///
/// Kalau notifikasi punya referensi peminjaman (`kdPeminjaman`), tersedia
/// tombol untuk membuka detail perjalanan yang terkait.
class DriverNotificationDetailPage extends StatefulWidget {
  const DriverNotificationDetailPage({super.key, required this.notification});

  final AppNotification notification;

  @override
  State<DriverNotificationDetailPage> createState() =>
      _DriverNotificationDetailPageState();
}

class _DriverNotificationDetailPageState
    extends State<DriverNotificationDetailPage> {
  @override
  Widget build(BuildContext context) {
    final AppNotification item = widget.notification;
    final style = notificationStyle(item.type);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.white,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: true,
          leading: IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back, size: 20),
            tooltip: 'Kembali',
          ),
          title: const Text(
            'Detail Notifikasi',
            style: TextStyle(
              color: AppColors.textStrong,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        body: SafeArea(top: false, child: _isi(item, style)),
      ),
    );
  }

  Widget _isi(AppNotification item, ({Color color, IconData icon}) style) {
    final String? kdPeminjaman = item.kdPeminjaman;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xxl,
        AppSpacing.xl,
        AppSpacing.xxl,
        AppSpacing.pageBottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.xl),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppRadius.large),
              border: Border.all(color: AppColors.border),
              boxShadow: AppShadows.card,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: style.color,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(style.icon, color: Colors.white, size: 20),
                    ),
                    const SizedBox(width: AppSpacing.xl),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            style: const TextStyle(
                              color: AppColors.textStrong,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${item.kategori.label} - ${item.waktuRelatif}',
                            style: const TextStyle(
                              color: AppColors.textSubtle,
                              fontSize: 8.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xl),
                const Divider(height: 1, color: Color(0xFFE7EAED)),
                const SizedBox(height: AppSpacing.xl),
                Text(
                  item.description,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 9.5,
                    height: 1.45,
                  ),
                ),
                if (kdPeminjaman != null && kdPeminjaman.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xl),
                  _Baris(label: 'Nomor Peminjaman', value: kdPeminjaman),
                ],
                if (item.destination != null &&
                    item.destination!.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  _Baris(label: 'Tujuan', value: item.destination!),
                ],
                if (item.dateRange != null && item.dateRange!.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  _Baris(label: 'Jadwal Tugas', value: item.dateRange!),
                ],
                if (item.vehicle != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  _Baris(
                    label: 'Kendaraan',
                    value:
                        '${item.vehicle!.brand} '
                        '(${item.vehicle!.plateNumber})',
                  ),
                ],
                if (item.driver != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  _Baris(
                    label: 'Driver',
                    value: item.driver!.name == '-'
                        ? '-'
                        : '${item.driver!.name} - ${item.driver!.phone}',
                  ),
                ],
              ],
            ),
          ),
          if (kdPeminjaman != null && kdPeminjaman.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xxl),
            _Tombol(
              label: 'Lihat Penugasan',
              icon: Icons.directions_car_rounded,
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => TripDetailPage(kdPeminjaman: kdPeminjaman),
                  ),
                );
              },
            ),
            const SizedBox(height: AppSpacing.md),
            SizedBox(height: 130, child: const RouteMapPlaceholder()),
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              height: 34,
              child: OutlinedButton.icon(
                onPressed: () {},
                icon: const Icon(Icons.map_outlined, size: 15),
                label: const Text('Buka rute di peta'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: AppColors.primary),
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.small),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Baris "label: nilai" di halaman detail.
class _Baris extends StatelessWidget {
  const _Baris({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 100,
          child: Text(
            label,
            style: const TextStyle(color: AppColors.textSubtle, fontSize: 9),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              color: AppColors.textStrong,
              fontSize: 9,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

/// Tombol aksi biru di bawah detail.
class _Tombol extends StatelessWidget {
  const _Tombol({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 16),
        label: Text(label),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.medium),
          ),
          textStyle: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
