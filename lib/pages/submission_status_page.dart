import 'package:flutter/material.dart';

import '../models/loan_request.dart';
import '../services/api_loan_request_service.dart';
import '../services/history_service.dart';
import '../state/auth_state.dart';
import '../state/loan_state.dart';
import '../utils/constants.dart';
import '../widgets/async_state_builder.dart';
import '../widgets/state_views.dart';
import '../widgets/loan_request_card.dart';
import '../utils/app_navigation.dart';
import '../widgets/app_bottom_navigation.dart';
import 'loan_application_page.dart';

/// Halaman "Pengajuan Aktif": daftar pengajuan yang masih berjalan.
///
/// Isinya diambil dari `dt_peminjaman` dengan filter status `P`
/// ([LoanRequestService.loadPendingApprovals]), jadi hanya pengajuan yang
/// benar-benar sedang menunggu keputusan atasan. Jumlah dan isi kartu
/// selalu sama dengan database, bukan data dummy.
///
/// Pembagian kategori di Beranda:
/// - **Pengajuan Aktif** (halaman ini): status `P`, menunggu keputusan atasan.
/// - **Perjalanan Aktif**: status `D`, sudah disetujui atasan dan belum
///   selesai; ditangani di Antrean Saya.
/// - **Riwayat**: status `S`, perjalanan sudah ditutup; ada di Riwayat Kendaraan.
///
/// Dengan begitu satu pengajuan tidak pernah dihitung pada dua kategori.
class SubmissionStatusPage extends StatefulWidget {
  const SubmissionStatusPage({super.key, this.service});

  /// Sumber data. Null berarti dibaca dari server milik user yang sedang
  /// login.
  final LoanRequestService? service;

  @override
  State<SubmissionStatusPage> createState() => _SubmissionStatusPageState();
}

class _SubmissionStatusPageState extends State<SubmissionStatusPage> {
  late Future<DataResult<List<LoanRequest>>> _future;

  LoanRequestService? _cache;

  /// True saat halaman ini terlihat di Navigator mana pun.
  ///
  /// Dipakai untuk memuat ulang daftar setiap kali pengguna kembali ke
  /// halaman, sehingga status yang baru diubah Admin di aplikasi admin
  /// langsung terlihat.
  bool _sedangTerlihat = false;

  LoanRequestService _service() =>
      widget.service ??
      (_cache ??= ApiLoanRequestService.create(
        AuthStateScope.maybeOf(context)?.kdUser,
      ));

  /// Mengambil pengajuan yang masih menunggu keputusan atasan.
  ///
  /// Server sudah menyaring lewat `?status=P`, penyaringan di aplikasi tetap
  /// dipakai sebagai pengaman supaya pengajuan yang sudah disetujui atau
  /// selesai tidak ikut tampil di halaman ini.
  Future<DataResult<List<LoanRequest>>> _load() async {
    final DataResult<List<LoanRequest>> hasil = await _service()
        .loadPendingApprovals();

    if (hasil.data == null) {
      return hasil;
    }

    final List<LoanRequest> daftar = hasil.data!
        .where(
          (LoanRequest pengajuan) =>
              pengajuan.status == LoanRequestStatus.menungguPersetujuan,
        )
        .toList();

    // Daftar habis tersaring berarti memang tidak ada pengajuan yang sedang
    // menunggu atasan; dilaporkan sebagai kosong supaya tampil empty state,
    // bukan layar putih.
    return daftar.isEmpty
        ? const DataResult.empty()
        : DataResult.success(daftar);
  }

  @override
  void initState() {
    super.initState();
    // Context belum aman dibaca di initState, jadi pemanggilan pertama
    // ditunda ke frame berikutnya.
    _future = Future.value(const DataResult<List<LoanRequest>>.loading());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _reload();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Daftar dimuat ulang setiap kali halaman terlihat kembali, jadi status
    // yang baru diubah Admin (menyetujui atau menolak lewat aplikasi admin)
    // langsung terbaca tanpa harus menutup aplikasi.
    final bool terlihat = ModalRoute.of(context)?.isCurrent ?? false;
    if (terlihat && !_sedangTerlihat) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _reload();
        }
      });
    }

    _sedangTerlihat = terlihat;
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  /// Membuka formulir pengajuan yang sudah ada di aplikasi.
  ///
  /// Sisa data dari pengajuan sebelumnya dibuang lebih dulu supaya
  /// formulir selalu dibuka kosong.
  void _keAjukanPeminjaman() {
    LoanStateScope.of(context).beginNewRequest();

    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const LoanApplicationPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back, size: 20),
          tooltip: 'Kembali',
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Text(
              'Pengajuan Aktif',
              style: TextStyle(
                color: AppColors.textStrong,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              'Menunggu persetujuan atasan',
              style: TextStyle(color: AppColors.textSubtle, fontSize: 8),
            ),
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          // Tarik ke bawah untuk membaca status terbaru dari server;
          // berguna setelah Admin menyetujui atau menolak pengajuan.
          onRefresh: () async => _reload(),
          color: AppColors.primary,
          child: FutureBuilder<DataResult<List<LoanRequest>>>(
            future: _future,
            builder: (context, snapshot) {
              final result = snapshot.connectionState == ConnectionState.done
                  ? snapshot.data!
                  : const DataResult<List<LoanRequest>>.loading();

              if (result.status == DataStatus.loading) {
                return const LoadingStateView();
              }

              if (result.status == DataStatus.error) {
                return ErrorStateView(
                  message: result.errorMessage ?? 'Gagal memuat pengajuan.',
                  onRetry: _reload,
                );
              }

              final List<LoanRequest> requests =
                  result.data ?? const <LoanRequest>[];

              if (requests.isEmpty) {
                return _emptyPengajuan();
              }

              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                // Daftar pendek tetap bisa ditarik ke bawah, jadi
                // "tarik untuk muat ulang" selalu tersedia.
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: requests.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(height: AppSpacing.md),
                itemBuilder: (context, index) {
                  return LoanRequestCard(request: requests[index]);
                },
              );
            },
          ),
        ),
      ),
      bottomNavigationBar: const AppBottomNavigation(
        selectedTab: AppTab.beranda,
      ),
    );
  }

  /// Empty state saat belum ada pengajuan yang menunggu keputusan atasan.
  ///
  /// Kartu kosong dipakai supaya tetap sama dengan halaman lain; tombol di
  /// bawahnya membuka formulir pengajuan yang sudah ada, bukan halaman
  /// lain.
  Widget _emptyPengajuan() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      children: [
        const EmptyStateCard(
          title: 'Belum Ada Pengajuan Aktif',
          description:
              'Anda belum memiliki pengajuan yang menunggu persetujuan '
              'atasan. Ajukan peminjaman bila Anda membutuhkannya.',
          icon: Icons.assignment_outlined,
        ),
        const SizedBox(height: AppSpacing.xxl),
        SizedBox(
          height: 44,
          child: FilledButton.icon(
            onPressed: _keAjukanPeminjaman,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Ajukan Peminjaman'),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding: EdgeInsets.zero,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.medium),
              ),
              textStyle: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
