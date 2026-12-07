import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/user_loan.dart';
import '../services/api_user_loan_service.dart';
import '../state/auth_state.dart';
import '../state/loan_state.dart';
import '../widgets/state_views.dart';
import 'trip_completion_page.dart';

/// Halaman "Detail Perjalanan" untuk satu peminjaman.
///
/// Data diambil dari `peminjaman.php` memakai [kdPeminjaman], jadi yang
/// tampil adalah jadwal, tujuan, driver, dan angka jarak yang benar-benar
/// ada di database. Tombol "Selesai Perjalanan" hanya muncul kalau
/// kendaraan sedang dipinjam user ini.
class TripDetailPage extends StatefulWidget {
  const TripDetailPage({super.key, this.kdPeminjaman, this.loan, this.service});

  /// Nomor peminjaman yang dibuka.
  ///
  /// Boleh kosong kalau [loan] sudah tersedia (mis. dari Antrean Saya),
  /// supaya tidak perlu request kedua.
  final String? kdPeminjaman;

  /// Data peminjaman yang sudah dimuat; dipakai Antrean Saya dan test.
  final UserLoan? loan;

  /// Sumber data; kalau null diambil dari server.
  final UserLoanService? service;

  @override
  State<TripDetailPage> createState() => _TripDetailPageState();
}

class _TripDetailPageState extends State<TripDetailPage> {
  UserLoanService? _cache;

  /// True selama halaman ini terlihat, supaya tidak request berulang.
  bool _sudahMuat = false;

  /// Data yang sedang tampil. Awalnya dari [TripDetailPage.loan].
  late UserLoan? _loan = widget.loan;

  /// Jarak tempuh atau estimasi jarak yang tampil.
  String _jarakTeks = '-';

  /// Cache state supaya pembacaan tidak memanggil
  /// `dependOnInheritedWidgetOfExactType` di luar masa build.
  LoanState? _loanState;

  UserLoanService _service() =>
      widget.service ??
      (_cache ??= ApiUserLoanService.create(
        AuthStateScope.maybeOf(context)?.kdUser,
      ));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Catatan "Mulai Perjalanan" dibaca supaya data jarak yang tampil
    // sudah benar walau halaman ini dibuka langsung dari deep link.
    LoanStateScope.maybeOf(context)?.muatCatatan();

    // Kalau peminjaman sudah diberikan pemanggil, tidak perlu request.
    if (_sudahMuat || widget.loan != null) {
      _sudahMuat = true;
      return;
    }

    _sudahMuat = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _load();
      }
    });
  }

  Future<void> _load() async {
    final kdPeminjaman = widget.kdPeminjaman ?? '';
    if (kdPeminjaman.isEmpty) {
      return;
    }

    final result = await _service().loadLoans(kdPeminjaman: kdPeminjaman);

    if (!mounted) {
      return;
    }

    setState(() {
      _loan = (result.data?.isNotEmpty ?? false) ? result.data!.first : null;
    });
  }

  /// Menghitung jarak atau mengambil jarak tempuh/estimasi dari peminjaman.
  String _hitungJarak(UserLoan? loan, LoanState? loanState) {
    if (loan == null) {
      return '-';
    }

    // 1. Odometer nyata setelah perjalanan selesai
    if (loan.trip.jarakKm != null) {
      final double nilai = loan.trip.jarakKm!;
      final String angka = nilai == nilai.roundToDouble()
          ? '${nilai.round()}'
          : nilai.toStringAsFixed(1);
      return '$angka Km';
    }

    if (loan.trip.jarakLabel != '-') {
      return loan.trip.jarakLabel;
    }

    // 2. Perkiraan jarak rute dari jemput & tujuan yang ditentukan saat pengajuan
    if (loan.jarakKm != null && loan.jarakKm! > 0) {
      final double nilai = loan.jarakKm!;
      final String angka = nilai == nilai.roundToDouble()
          ? '${nilai.round()}'
          : nilai.toStringAsFixed(1);
      return '$angka Km';
    }

    // 3. Catatan perjalanan lokal
    final catatan = loanState?.catatanPerjalanan.ambil(loan.kdPeminjaman);
    if (catatan != null) {
      final double nilai = catatan.jarak();
      if (nilai > 0) {
        final String angka = nilai == nilai.roundToDouble()
            ? '${nilai.round()}'
            : nilai.toStringAsFixed(1);
        return '$angka Km';
      }
    }

    return '-';
  }

  void _showRouteDetails(BuildContext context) {
    final loan = _loan;

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.alt_route_rounded,
                      size: 20,
                      color: Color(0xFF0B75D1),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Detail Rute Perjalanan',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Color(0xFF20252B),
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _RouteInfoRow(
                  label: 'Asal',
                  value: (loan?.lokasiJemput?.isNotEmpty ?? false)
                      ? loan!.lokasiJemput!
                      : 'Kantor PLN UP3 Magelang',
                ),
                const SizedBox(height: 8),
                _RouteInfoRow(label: 'Tujuan', value: loan?.tujuanLabel ?? '-'),
                const SizedBox(height: 8),
                _RouteInfoRow(label: 'Jarak', value: _jarakTeks),
                const SizedBox(height: 8),
                _RouteInfoRow(
                  label: 'Estimasi',
                  value: loan == null ? '-' : loan.jadwalKembali,
                ),
                if (loan != null && loan.punyaDriver) ...[
                  const SizedBox(height: 8),
                  _RouteInfoRow(
                    label: 'Driver',
                    value: loan.punyaDriverPhone
                        ? '${loan.driverLabel} (${loan.driverPhoneLabel})'
                        : loan.driverLabel,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final loan = _loan;

    // Dibaca sekali di sini supaya jarak selalu segar tiap halaman
    // dibangun, sekaligus memasang dependensi ke LoanState.
    _loanState = LoanStateScope.maybeOf(context);
    _jarakTeks = _hitungJarak(loan, _loanState);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.white,
        statusBarIconBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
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
            'Detail Perjalanan',
            style: TextStyle(
              color: Color(0xFF20252B),
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        body: SafeArea(top: false, child: _isi(loan)),
      ),
    );
  }

  Widget _isi(UserLoan? loan) {
    Widget kosong() => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EmptyStateView(
            title: 'Perjalanan tidak ditemukan',
            description: 'Data peminjaman ini sudah tidak tersedia.',
            icon: Icons.route_outlined,
          ),
        ],
      ),
    );

    // Belum selesai memuat dan belum ada data dari pemanggil.
    if (loan == null && _sudahMuat && widget.kdPeminjaman != null) {
      return kosong();
    }

    if (loan == null) {
      // Loading hanya ditampilkan kalau masih ada permintaan ke server.
      // Tanpa nomor peminjaman tidak ada yang bisa dimuat, jadi langsung
      // tampilkan empty state; kalau tidak, loading berputar tanpa henti.
      final kdPeminjaman = widget.kdPeminjaman ?? '';

      if (kdPeminjaman.isEmpty) {
        return kosong();
      }

      return const LoadingStateView();
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _TripVehicleCard(loan: loan),
          const SizedBox(height: 14),

          if (loan.status == UserLoanStatus.ditolak) ...[
            _TripRejectionCard(
              keterangan: loan.punyaCatatan
                  ? loan.catatanLabel
                  : 'Pengajuan peminjaman kendaraan ditolak oleh Admin.',
            ),
            const SizedBox(height: 14),
          ],

          // Tampilan informasi rute dan status perjalanan tanpa maps
          _TripRouteVisualCard(
            loan: loan,
            jarakTeks: _jarakTeks,
            onTap: () => _showRouteDetails(context),
          ),
          const SizedBox(height: 12),

          Row(
            children: [
              Expanded(
                child: _TripMetric(label: 'Perkiraan Jarak', value: _jarakTeks),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _TripMetric(
                  label: 'Waktu Kembali',
                  value: loan.jadwalKembali,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Tombol selesai hanya muncul untuk motor saat kendaraan sedang dipinjam.
          // Untuk mobil, bagian selesaikan perjalanan dihapus dan cukup lihat detail rute.
          if (loan.sedangBerjalan && !loan.isMobil) ...[
            SizedBox(
              height: 44,
              child: ElevatedButton(
                onPressed: () async {
                  final result = await Navigator.of(context).push<bool>(
                    MaterialPageRoute<bool>(
                      builder: (_) => TripCompletionPage(loan: loan),
                    ),
                  );
                  if (result == true && mounted) {
                    // Otomatis selesai dan kembali ke antrean
                    Navigator.of(context).pop(true);
                  } else if (mounted) {
                    await _load();
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0B75D1),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: const Text('Selesai Perjalanan'),
              ),
            ),
            const SizedBox(height: 8),
          ],
          SizedBox(
            height: 42,
            child: OutlinedButton(
              onPressed: () => _showRouteDetails(context),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: const Color(0xFF6E6E73),
                side: BorderSide.none,
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                textStyle: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: const Text('Lihat detail rute'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tampilan visual rute dan status perjalanan pengganti peta.
class _TripRouteVisualCard extends StatelessWidget {
  const _TripRouteVisualCard({
    required this.loan,
    required this.jarakTeks,
    required this.onTap,
  });

  final UserLoan loan;
  final String jarakTeks;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final String statusLabel = loan.sedangBerjalan
        ? 'Perjalanan Sedang Berlangsung'
        : switch (loan.status) {
            UserLoanStatus.selesai => 'Selesai',
            UserLoanStatus.ditolak => 'Ditolak',
            _ => 'Disetujui',
          };
    final Color statusWarna = loan.sedangBerjalan
        ? const Color(0xFF1D4ED8)
        : switch (loan.status) {
            UserLoanStatus.selesai => const Color(0xFF64748B),
            UserLoanStatus.ditolak => const Color(0xFFB02A37),
            _ => const Color(0xFF15803D),
          };
    final Color statusBg = loan.sedangBerjalan
        ? const Color(0xFFEFF6FF)
        : switch (loan.status) {
            UserLoanStatus.selesai => const Color(0xFFF1F5F9),
            UserLoanStatus.ditolak => const Color(0xFFFDECEC),
            _ => const Color(0xFFDCFCE7),
          };

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE1E5E8)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: statusBg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            loan.sedangBerjalan
                                ? Icons.near_me_rounded
                                : Icons.check_circle_rounded,
                            size: 12,
                            color: statusWarna,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              statusLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: statusWarna,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (jarakTeks.isNotEmpty && jarakTeks != '-') ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.straighten_rounded,
                            size: 11,
                            color: Color(0xFF1D4ED8),
                          ),
                          const SizedBox(width: 3),
                          Text(
                            jarakTeks,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF1D4ED8),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Column(
                    children: [
                      const Icon(
                        Icons.radio_button_checked_rounded,
                        size: 14,
                        color: Color(0xFF0B75D1),
                      ),
                      Container(
                        width: 2,
                        height: 24,
                        color: const Color(0xFFCBD5E1),
                      ),
                      const Icon(
                        Icons.location_on_rounded,
                        size: 14,
                        color: Color(0xFFEF4444),
                      ),
                    ],
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          (loan.lokasiJemput?.isNotEmpty ?? false)
                              ? loan.lokasiJemput!
                              : 'Kantor PLN UP3 Magelang',
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF334155),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          loan.tujuanLabel,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF0F172A),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Divider(height: 1, color: Color(0xFFF1F5F9)),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 13,
                    color: Color(0xFF64748B),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      loan.punyaDriver
                          ? 'Pengemudi: ${loan.driverLabel} • Ketuk untuk detail rute'
                          : 'Perjalanan mandiri (tanpa driver) • Ketuk untuk detail rute',
                      style: const TextStyle(
                        fontSize: 9,
                        color: Color(0xFF64748B),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: Color(0xFF94A3B8),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TripVehicleCard extends StatelessWidget {
  const _TripVehicleCard({required this.loan});

  final UserLoan loan;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: const Color(0xFFDCE1E6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(
                width: 76,
                height: 52,
                child: Image.asset(
                  loan.vehicle.imageAsset,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                  errorBuilder: (context, error, stackTrace) => Icon(
                    loan.vehicle.type.name == 'motor'
                        ? Icons.two_wheeler
                        : Icons.directions_car,
                    color: const Color(0xFF0B75D1),
                    size: 30,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      loan.vehicle.name,
                      style: const TextStyle(
                        color: Color(0xFF20252B),
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${loan.vehicle.code}   ${loan.vehicle.plateNumber}',
                      style: const TextStyle(
                        color: Color(0xFF65707A),
                        fontSize: 8,
                      ),
                    ),
                    if (loan.vehicle.capacity != null)
                      Text(
                        'Kapasitas ${loan.vehicle.capacity} Orang',
                        style: const TextStyle(
                          color: Color(0xFF65707A),
                          fontSize: 8,
                        ),
                      ),
                  ],
                ),
              ),
              _LoanStatusBadge(status: loan.status),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: Color(0xFFE7EAED)),
          const SizedBox(height: 8),
          _InfoLine(label: 'Peminjam', value: loan.borrowerName),
          const SizedBox(height: 5),
          _InfoLine(label: 'Tujuan', value: loan.tujuanLabel),
          const SizedBox(height: 5),
          _InfoLine(label: 'Jadwal', value: loan.jadwalMulai),
          const SizedBox(height: 5),
          _InfoLine(
            label: 'Driver',
            value: loan.punyaDriver
                ? (loan.punyaDriverPhone
                    ? '${loan.driverLabel} (${loan.driverPhoneLabel})'
                    : loan.driverLabel)
                : 'Tanpa driver',
          ),
        ],
      ),
    );
  }
}

class _LoanStatusBadge extends StatelessWidget {
  const _LoanStatusBadge({required this.status});

  final UserLoanStatus status;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (status) {
      UserLoanStatus.menunggu => (
        const Color(0xFFEAF3FF),
        const Color(0xFF0B75D1),
      ),
      UserLoanStatus.antrean => (
        const Color(0xFFFFE7A8),
        const Color(0xFF9A6A00),
      ),
      UserLoanStatus.berjalan => (
        const Color(0xFFC8F0CE),
        const Color(0xFF1E9B3B),
      ),
      UserLoanStatus.selesai => (
        const Color(0xFFC8F0CE),
        const Color(0xFF1E9B3B),
      ),
      UserLoanStatus.ditolak => (
        const Color(0xFFF8D7DA),
        const Color(0xFFB02A37),
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        status.shortLabel,
        style: TextStyle(
          color: foreground,
          fontSize: 8,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 60,
          child: Text(
            label,
            style: const TextStyle(color: Color(0xFF77818B), fontSize: 8.5),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              color: Color(0xFF20252B),
              fontSize: 8.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _TripMetric extends StatelessWidget {
  const _TripMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFDCE1E6)),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(color: Color(0xFF77818B), fontSize: 8),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF20252B),
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _TripRejectionCard extends StatelessWidget {
  const _TripRejectionCard({required this.keterangan});

  final String keterangan;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFDECEC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFF5C6CB)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.cancel_outlined,
            size: 18,
            color: Color(0xFFB02A37),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Keterangan Penolakan',
                  style: TextStyle(
                    color: Color(0xFFB02A37),
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  keterangan,
                  style: const TextStyle(
                    color: Color(0xFF842029),
                    fontSize: 9,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RouteInfoRow extends StatelessWidget {
  const _RouteInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 74,
          child: Text(
            label,
            style: const TextStyle(color: Color(0xFF77818B), fontSize: 9),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              color: Color(0xFF20252B),
              fontSize: 9,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
