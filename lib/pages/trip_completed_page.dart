import 'package:flutter/material.dart';

import '../models/app_notification.dart';
import '../models/user_loan.dart';
import '../services/api_user_loan_service.dart';
import '../state/auth_state.dart';
import '../utils/app_navigation.dart';
import '../utils/constants.dart';
import '../widgets/detail_widgets.dart';
import '../widgets/notification_detail_scaffold.dart';
import '../widgets/notification_status_card.dart';
import '../widgets/vehicle_info_card.dart';
import 'queue_page.dart';

/// Halaman detail notifikasi (Perjalanan Selesai / Pengajuan Ditolak).
class TripCompletedPage extends StatefulWidget {
  const TripCompletedPage({super.key, required this.notification});

  final AppNotification notification;

  @override
  State<TripCompletedPage> createState() => _TripCompletedPageState();
}

class _TripCompletedPageState extends State<TripCompletedPage> {
  String? _catatanPenolakan;
  bool _sudahMuatCatatan = false;

  bool get _isDitolak =>
      widget.notification.type == NotificationType.pengajuanDitolak;

  static ({String summary, String? catatan}) _parseRejectionDescription(
    String raw,
  ) {
    final trimmed = raw.trim();
    final match = RegExp(
      r'^(?:(.*?)(?:\.\s*|\s+))?(?:Catatan|Alasan)\s*:\s*(.+)$',
      caseSensitive: false,
      dotAll: true,
    ).firstMatch(trimmed);
    if (match == null) {
      return (summary: trimmed, catatan: null);
    }
    var summary = (match.group(1) ?? '').trim();
    if (summary.isNotEmpty && !summary.endsWith('.')) {
      summary = '$summary.';
    }
    final catatan = (match.group(2) ?? '').trim();
    return (
      summary: summary.isEmpty
          ? 'Pengajuan peminjaman kendaraan Anda ditolak.'
          : summary,
      catatan: catatan.isEmpty ? null : catatan,
    );
  }

  @override
  void didUpdateWidget(covariant TripCompletedPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.notification.id != widget.notification.id ||
        oldWidget.notification.kdPeminjaman != widget.notification.kdPeminjaman) {
      _catatanPenolakan = null;
      _sudahMuatCatatan = false;
      _muatCatatanPenolakan();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _muatCatatanPenolakan();
  }

  void _muatCatatanPenolakan() {
    if (_sudahMuatCatatan || !_isDitolak) {
      return;
    }
    _sudahMuatCatatan = true;
    final kdPeminjaman = (widget.notification.kdPeminjaman ?? '').trim();
    if (kdPeminjaman.isEmpty) {
      return;
    }
    final kdUser = AuthStateScope.maybeOf(context)?.kdUser;
    ApiUserLoanService.create(kdUser).loadLoans(kdPeminjaman: kdPeminjaman).then((res) {
      if (!mounted) {
        return;
      }
      final UserLoan? loan = (res.data?.isNotEmpty ?? false) ? res.data!.first : null;
      final catatan = loan?.catatanLabel ?? '';
      if (catatan.isNotEmpty) {
        setState(() {
          _catatanPenolakan = catatan;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final notification = widget.notification;
    final kdPeminjaman = (notification.kdPeminjaman ?? '').trim();
    final parsed = _isDitolak
        ? _parseRejectionDescription(notification.description)
        : (summary: notification.description, catatan: null);
    final loadedCatatan = (_catatanPenolakan ?? '').trim();
    final effectiveCatatan = loadedCatatan.isNotEmpty
        ? loadedCatatan
        : (parsed.catatan ?? '');

    return NotificationDetailScaffold(
      title: _isDitolak ? 'Peminjaman Ditolak' : 'Perjalanan Selesai',
      selectedTab: AppTab.notifikasi,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NotificationStatusCard(
            icon: _isDitolak ? Icons.cancel_rounded : Icons.check_rounded,
            accentColor: _isDitolak ? AppColors.danger : AppColors.success,
            title: notification.title,
            description: parsed.summary,
            meta: notification.time,
            filled: !_isDitolak,
          ),
          if (_isDitolak && effectiveCatatan.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            _RejectionReasonCard(keterangan: effectiveCatatan),
          ],
          if (notification.vehicle != null) ...[
            const SizedBox(height: AppSpacing.lg),
            VehicleInfoCard(vehicle: notification.vehicle!),
          ],
          if (notification.driver != null) ...[
            const SizedBox(height: AppSpacing.lg),
            _DriverSummary(driver: notification.driver!),
          ],
          if (notification.travel != null) ...[
            const SizedBox(height: AppSpacing.lg),
            TravelDetailCard(travel: notification.travel!),
          ],
          if (_isDitolak && kdPeminjaman.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xl),
            SizedBox(
              height: 44,
              child: OutlinedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => QueuePage(kdPeminjaman: kdPeminjaman),
                    ),
                  );
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: AppColors.primary),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.small),
                  ),
                ),
                child: const Text(
                  'Lihat Detail Peminjaman',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RejectionReasonCard extends StatelessWidget {
  const _RejectionReasonCard({required this.keterangan});

  final String keterangan;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: const Color(0xFFFDECEC),
        borderRadius: BorderRadius.circular(AppRadius.large),
        border: Border.all(color: const Color(0xFFF5C6CB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 16,
                color: Color(0xFFB02A37),
              ),
              SizedBox(width: 6),
              Text(
                'Keterangan Penolakan',
                style: TextStyle(
                  color: Color(0xFFB02A37),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            keterangan,
            style: const TextStyle(
              color: Color(0xFF842029),
              fontSize: 10.5,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class _DriverSummary extends StatelessWidget {
  const _DriverSummary({required this.driver});

  final NotificationDriver driver;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.large),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const InfoSectionTitle(title: 'Driver'),
          const SizedBox(height: AppSpacing.lg),
          InfoRow(label: 'Nama Driver', value: driver.name),
          InfoRow(label: 'Nomor HP', value: driver.phone, isLast: true),
        ],
      ),
    );
  }
}
