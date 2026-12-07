import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/fueling_request.dart';
import '../../state/driver_task_state.dart';
import '../../utils/constants.dart';
import '../../utils/driver_identity.dart';
import '../../widgets/driver_auto_sync.dart';
import '../../widgets/state_views.dart';
import 'driver_receipt_page.dart';
import 'driver_self_fueling_page.dart';

/// Halaman tab "Pengisian Energi" milik Driver.
///
/// Menampilkan pintasan pengajuan pengisian energi mandiri dan daftar riwayat/
/// status pengajuan pengisian BBM atau daya listrik mandiri Driver, termasuk
/// tombol unggah bukti struk setelah pengajuan disetujui Admin.
class DriverEnergyPage extends StatefulWidget {
  const DriverEnergyPage({super.key});

  @override
  State<DriverEnergyPage> createState() => _DriverEnergyPageState();
}

class _DriverEnergyPageState extends State<DriverEnergyPage>
    with WidgetsBindingObserver, DriverAutoSyncMixin<DriverEnergyPage> {
  bool _sudahMuat = false;

  @override
  Duration get intervalAutoSync => const Duration(seconds: 3);

  @override
  bool get perluAutoSync {
    final DriverTaskState? state = DriverTaskStateScope.maybeOf(context);
    return state?.pengajuanMandiri.any((FillingRequest r) => r.menunggu) ??
        false;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_sudahMuat) {
      return;
    }
    _sudahMuat = true;

    final DriverTaskState state = DriverTaskStateScope.of(context);
    if (!state.isLoaded && !state.isLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _muat());
    }
  }

  Future<void> _muat({bool paksa = false}) async {
    if (!mounted) {
      return;
    }
    final DriverTaskState state = DriverTaskStateScope.of(context);
    final identity = driverIdentity(context);
    await state.load(
      kdDriver: identity.kdDriver,
      kdUser: identity.kdUser,
      nama: identity.nama,
      noTelp: identity.noTelp,
      paksa: paksa,
    );
  }

  Future<void> _refresh() => _muat(paksa: true);

  void _bukaAjukanMandiri() {
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => const DriverSelfFuelingPage(),
          ),
        )
        .then((_) => syncStatusSekarang());
  }

  void _bukaUploadStruk(FillingRequest request) {
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => DriverReceiptPage(request: request),
          ),
        )
        .then((_) => syncStatusSekarang());
  }

  @override
  Widget build(BuildContext context) {
    final DriverTaskState state = DriverTaskStateScope.of(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.white,
        statusBarIconBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const _Header(),
              Expanded(child: _isi(state)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _isi(DriverTaskState state) {
    final List<FillingRequest> daftar = state.pengajuanMandiri;

    if (state.isLoading && !state.isLoaded && daftar.isEmpty) {
      return const LoadingStateView();
    }

    if (state.error != null && daftar.isEmpty) {
      return ErrorStateView(message: state.error!, onRetry: _refresh);
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      color: AppColors.primary,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageHorizontal,
          AppSpacing.xl,
          AppSpacing.pageHorizontal,
          AppSpacing.pageBottom,
        ),
        physics: const AlwaysScrollableScrollPhysics(),
        children: <Widget>[
          _KartuAjukanMandiri(onTap: _bukaAjukanMandiri),
          const SizedBox(height: AppSpacing.xl),
          _SectionHeader(jumlah: daftar.length),
          const SizedBox(height: AppSpacing.md),
          if (daftar.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: AppSpacing.xl),
              child: EmptyStateView(
                title: 'Belum Ada Pengisian Mandiri',
                description:
                    'Pengajuan pengisian BBM atau daya listrik mandiri Anda akan muncul di sini.',
                icon: Icons.local_gas_station_outlined,
              ),
            )
          else
            for (final FillingRequest request in daftar)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _KartuPengisianMandiri(
                  request: request,
                  onUploadStruk: () => _bukaUploadStruk(request),
                ),
              ),
        ],
      ),
    );
  }
}

/// Header halaman tab "Pengisian Energi".
class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageHorizontal,
        AppSpacing.xl,
        AppSpacing.pageHorizontal,
        AppSpacing.xl,
      ),
      child: const Row(
        children: <Widget>[
          Icon(
            Icons.local_gas_station_outlined,
            size: 20,
            color: AppColors.textStrong,
          ),
          SizedBox(width: AppSpacing.md),
          Text(
            'Pengisian Energi',
            style: TextStyle(
              color: AppColors.textStrong,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Kartu aksi cepat untuk membuat pengajuan pengisian energi mandiri baru.
class _KartuAjukanMandiri extends StatelessWidget {
  const _KartuAjukanMandiri({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(AppRadius.large),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.large),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xl,
            vertical: AppSpacing.lg,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.large),
            border: Border.all(color: const Color(0xFFBFDBFE)),
            gradient: const LinearGradient(
              colors: <Color>[Color(0xFFF0F7FF), Colors.white],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: AppShadows.card,
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.bolt_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Ajukan Pengisian Energi Mandiri',
                      style: TextStyle(
                        color: AppColors.textStrong,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Isi BBM / daya listrik kendaraan dinas tanpa menunggu penugasan Admin',
                      style: TextStyle(
                        color: AppColors.textSubtle,
                        fontSize: 8.5,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.all(5),
                decoration: const BoxDecoration(
                  color: Color(0xFFE4F0FF),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.add_rounded,
                  size: 14,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Judul bagian daftar "Pengisian Energi Mandiri" beserta badge jumlahnya.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.jumlah});

  final int jumlah;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Container(
          width: 3.5,
          height: 16,
          decoration: BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        const Flexible(
          child: Text(
            'Pengisian Energi Mandiri',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.textStrong,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '$jumlah',
            style: const TextStyle(
              color: AppColors.primary,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

/// Kartu status pengajuan pengisian energi mandiri oleh Driver.
class _KartuPengisianMandiri extends StatelessWidget {
  const _KartuPengisianMandiri({
    required this.request,
    required this.onUploadStruk,
  });

  final FillingRequest request;
  final VoidCallback onUploadStruk;

  @override
  Widget build(BuildContext context) {
    final bool perluStruk = request.disetujui && !request.punyaFotoStruk;
    final bool sudahStruk = request.punyaFotoStruk || request.selesai;

    final (Color bg, Color fg, String statusLabel) = switch ((
      request.menunggu,
      perluStruk,
      sudahStruk,
      request.ditolak,
    )) {
      (true, _, _, _) => (
        const Color(0xFFFEF3C7),
        const Color(0xFFB45309),
        'Menunggu ACC',
      ),
      (_, true, _, _) => (
        const Color(0xFFE3F5EA),
        const Color(0xFF14803C),
        'Disetujui • Perlu Struk',
      ),
      (_, _, true, _) => (
        const Color(0xFFEFF6FF),
        AppColors.primary,
        'Struk Tersimpan',
      ),
      (_, _, _, true) => (
        const Color(0xFFFDECEC),
        AppColors.danger,
        'Ditolak',
      ),
      _ => (
        const Color(0xFFF1F5F9),
        AppColors.textMuted,
        request.status.label,
      ),
    };

    final String kendaraan = (request.namaKendaraan ?? '').isNotEmpty
        ? request.namaKendaraan!
        : request.kdKendaraan;
    final String plat = (request.plat ?? '').isNotEmpty
        ? ' • ${request.plat}'
        : '';
    final String jumlah = request.kebutuhan != null
        ? '${request.kebutuhan} ${request.satuanKebutuhan}'
        : '-';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: perluStruk ? const Color(0xFF86EFAC) : const Color(0xFFE2E8F0),
        ),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                request.isListrik
                    ? Icons.bolt_rounded
                    : Icons.local_gas_station_rounded,
                size: 16,
                color: AppColors.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '$kendaraan$plat',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textStrong,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    color: fg,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${request.energi.label} • $jumlah • ${request.rupiahLabel}',
            style: const TextStyle(color: AppColors.textMuted, fontSize: 10.5),
          ),
          if (request.ditolak &&
              (request.catatanAdmin ?? '').isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              'Alasan: ${request.catatanAdmin}',
              style: const TextStyle(color: AppColors.danger, fontSize: 10),
            ),
          ],
          if (perluStruk) ...<Widget>[
            const SizedBox(height: 10),
            SizedBox(
              height: 36,
              child: ElevatedButton.icon(
                onPressed: onUploadStruk,
                icon: const Icon(Icons.receipt_long_rounded, size: 15),
                label: const Text('Masukkan Bukti Struk'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 11.5,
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
