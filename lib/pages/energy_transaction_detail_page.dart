import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/history_models.dart';
import '../services/api_energy_transaction_service.dart';
import '../utils/constants.dart';
import '../widgets/energy_history_card.dart';
import '../widgets/state_views.dart';
import 'history_page.dart';

/// Halaman detail satu aktivitas pengisian BBM atau daya listrik.
///
/// Berbeda dengan [HistoryPage] yang menampilkan daftar seluruh riwayat,
/// halaman ini hanya menampilkan satu transaksi — transaksi milik baris
/// aktivitas yang diketuk. Barisnya dicari lewat [idTransaksi] (kode unik
/// dari `dt_transaksi_bbm` atau `dt_transaksi_charging`), bukan lewat
/// posisi di daftar dan bukan lewat tanggal, jadi:
///
/// - Detail aktivitas A tidak pernah menampilkan data aktivitas B.
/// - Dua pengisian pada tanggal yang sama tetap dua halaman terpisah,
///   karena kodenya berbeda.
/// - Data tanggal lain tidak ikut terbawa.
class EnergyTransactionDetailPage extends StatefulWidget {
  const EnergyTransactionDetailPage({
    super.key,
    required this.idTransaksi,
    required this.type,
    this.kdKendaraan,
    this.labelKendaraan,
    this.service,
  });

  /// Kode transaksi yang dibuka, mis. `TRX001` atau `CHG20261013003`.
  final String idTransaksi;

  /// Jenis pengisian, menentukan endpoint dan isi label.
  final HistoryEnergyType type;

  /// Kode kendaraan pemilik transaksi (`dt_kendaraan`).
  ///
  /// Dipakai untuk mempersempit permintaan ke server dan untuk membuka
  /// riwayat kendaraan ini dari halaman detail. Nilai kosong berarti
  /// kendaraannya tidak diketahui, dan tombol riwayat tidak ditampilkan.
  final String? kdKendaraan;

  /// Nama kendaraan untuk banner dan tombol riwayat kendaraan ini.
  final String? labelKendaraan;

  /// Sumber data; kalau null diambil dari server.
  final EnergyTransactionService? service;

  @override
  State<EnergyTransactionDetailPage> createState() =>
      _EnergyTransactionDetailPageState();
}

class _EnergyTransactionDetailPageState
    extends State<EnergyTransactionDetailPage> {
  EnergyTransactionService? _cache;

  late Future<DataResult<EnergyHistory>> _future;

  EnergyTransactionService _service() =>
      widget.service ?? (_cache ??= ApiEnergyTransactionService.create());

  @override
  void initState() {
    super.initState();

    // Placeholder supaya FutureBuilder punya Something sebelum frame pertama.
    _future = Future.value(const DataResult<EnergyHistory>.loading());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _reload();
      }
    });
  }

  void _reload() {
    setState(() {
      _future = _service().loadDetail(
        idTransaksi: widget.idTransaksi,
        type: widget.type,
        kdKendaraan: widget.kdKendaraan,
      );
    });
  }

  bool get _listrik => widget.type == HistoryEnergyType.listrik;

  String get _kodeKendaraan => (widget.kdKendaraan ?? '').trim();

  String get _labelKendaraan {
    final label = (widget.labelKendaraan ?? '').trim();
    return label.isEmpty || label == '-' ? _kodeKendaraan : label;
  }

  @override
  Widget build(BuildContext context) {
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
          title: Text(
            _listrik ? 'Detail Pengisian Listrik' : 'Detail Pengisian BBM',
            style: const TextStyle(
              color: AppColors.textStrong,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        body: SafeArea(top: false, child: _isi()),
      ),
    );
  }

  Widget _isi() {
    return FutureBuilder<DataResult<EnergyHistory>>(
      future: _future,
      builder: (context, snapshot) {
        final result = snapshot.connectionState == ConnectionState.done
            ? snapshot.data!
            : const DataResult<EnergyHistory>.loading();

        switch (result.status) {
          case DataStatus.loading:
            return const LoadingStateView();
          case DataStatus.error:
            return ErrorStateView(
              message: result.errorMessage ?? 'Gagal memuat data pengisian.',
              onRetry: _reload,
            );
          case DataStatus.empty:
          case DataStatus.success:
            final record = result.data;
            if (record == null) {
              return SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: const EmptyStateView(
                  title: 'Aktivitas tidak ditemukan',
                  description: 'Data pengisian ini sudah tidak tersedia.',
                  icon: Icons.receipt_long_outlined,
                ),
              );
            }
            return _isiRecord(record);
        }
      },
    );
  }

  Widget _isiRecord(EnergyHistory record) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageHorizontal,
        AppSpacing.md,
        AppSpacing.pageHorizontal,
        AppSpacing.pageBottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _RingkasanTransaksi(
            record: record,
            kodeTransaksi: widget.idTransaksi,
            listrik: _listrik,
          ),
          const SizedBox(height: AppSpacing.xxl),
          // Kartu yang sama dengan yang dipakai Riwayat Kendaraan, sehingga
          // isinya pasti sama dengan baris transaksi ini di daftar riwayat.
          EnergyHistoryCard(record: record),
          if (_kodeKendaraan.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xxl),
            _TombolRiwayatKendaraan(
              type: widget.type,
              kdKendaraan: _kodeKendaraan,
              labelKendaraan: _labelKendaraan,
            ),
          ],
        ],
      ),
    );
  }
}

/// Kepala halaman: jenis pengisian, waktu pengisian, dan kode transaksinya.
///
/// Kode transaksi ditampilkan supaya jelas baris mana yang sedang dibuka —
/// kode itulah yang jadi kunci pencarian data di server.
class _RingkasanTransaksi extends StatelessWidget {
  const _RingkasanTransaksi({
    required this.record,
    required this.kodeTransaksi,
    required this.listrik,
  });

  final EnergyHistory record;
  final String kodeTransaksi;
  final bool listrik;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.card),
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
                decoration: const BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  listrik ? Icons.bolt : Icons.local_gas_station,
                  color: Colors.white,
                  size: 21,
                ),
              ),
              const SizedBox(width: AppSpacing.xl),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      listrik ? 'Pengisian Daya Listrik' : 'Pengisian BBM',
                      style: const TextStyle(
                        color: AppColors.textStrong,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      record.date,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textSubtle,
                        fontSize: 9,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          const Divider(height: 1, color: Color(0xFFE7EAED)),
          const SizedBox(height: AppSpacing.md),
          _InfoLine(label: 'Kode Transaksi', value: kodeTransaksi),
        ],
      ),
    );
  }
}

/// Baris "label: nilai" di kepala halaman detail.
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
          width: 96,
          child: Text(
            label,
            style: const TextStyle(color: AppColors.textSubtle, fontSize: 9),
          ),
        ),
        Expanded(
          child: Text(
            value.isEmpty ? '-' : value,
            style: const TextStyle(
              color: AppColors.textStrong,
              fontSize: 9,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

/// Tombol menuju riwayat lengkap kendaraan pemilik transaksi ini.
///
/// Halaman detail tetap hanya menampilkan satu transaksi; daftar riwayat
/// yang lebih panjang hanya dibuka lewat tombol yang disengaja ini.
class _TombolRiwayatKendaraan extends StatelessWidget {
  const _TombolRiwayatKendaraan({
    required this.type,
    required this.kdKendaraan,
    required this.labelKendaraan,
  });

  final HistoryEnergyType type;
  final String kdKendaraan;
  final String labelKendaraan;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 42,
      child: OutlinedButton.icon(
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => HistoryPage(
                tabAwal: type == HistoryEnergyType.bbm
                    ? HistoryTabAwal.bbm
                    : HistoryTabAwal.listrik,
                kdKendaraan: kdKendaraan,
                labelKendaraan: labelKendaraan,
              ),
            ),
          );
        },
        icon: const Icon(Icons.history, size: 16),
        label: const Text('Riwayat kendaraan ini'),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          side: const BorderSide(color: AppColors.primary),
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.small),
          ),
          textStyle: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
