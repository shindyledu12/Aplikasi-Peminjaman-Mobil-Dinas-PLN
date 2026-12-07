import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/history_models.dart';
import '../models/vehicle.dart';
import '../services/api_history_service.dart';
import '../state/auth_state.dart';
import '../state/loan_state.dart';
import '../utils/app_navigation.dart';
import '../utils/constants.dart';
import '../widgets/app_bottom_navigation.dart';
import '../widgets/async_state_builder.dart';
import '../widgets/energy_history_card.dart';
import '../widgets/history_vehicle_card.dart';
import '../widgets/tab_selector.dart';
import '../widgets/trip_history_card.dart';

/// Pilihan tab awal halaman "Riwayat Kendaraan".
///
/// Dipakai baris pengisian BBM/listrik pada "Aktivitas Terakhir" supaya
/// tekanan baris langsung mendarat di daftar riwayat yang sesuai.
enum HistoryTabAwal {
  /// Kategori Perjalanan — tampilan bawaan halaman.
  perjalanan,

  /// Kategori Energi dengan sub-tab BBM.
  bbm,

  /// Kategori Energi dengan sub-tab Listrik.
  listrik,
}

/// Riwayat Kendaraan dengan dua kategori:
/// Perjalanan (daftar perjalanan) dan Energi (BBM / Listrik).
class HistoryPage extends StatefulWidget {
  const HistoryPage({
    super.key,
    this.service,
    this.tabAwal = HistoryTabAwal.perjalanan,
    this.kdKendaraan,
    this.labelKendaraan,
    this.kdUser,
  });

  /// Sumber data riwayat. Kalau null, dibuat tanpa filter kendaraan supaya
  /// isinya sama dengan angka kotak "Riwayat" di Beranda.
  final HistoryService? service;

  /// Tab yang dibuka pertama kali (lihat [HistoryTabAwal]).
  ///
  /// Bawaan `perjalanan` mempertahankan tampilan lama halaman ini.
  final HistoryTabAwal tabAwal;

  /// Filter kendaraan `?kd_kendaraan=` untuk `riwayat.php`.
  ///
  /// Diisi dari baris pengisian BBM/listrik pada "Aktivitas Terakhir",
  /// supaya ketukan baris hanya membuka riwayat kendaraan itu sendiri —
  /// bukan seluruh riwayat BBM/listrik semua kendaraan. Nilai kosong
  /// berarti tanpa filter (tampilan bawaan halaman).
  final String? kdKendaraan;

  /// Nama kendaraan untuk banner "Riwayat khusus kendaraan: ...".
  ///
  /// Hanya dipakai bersama [kdKendaraan]; tampilan tanpa filter tidak
  /// menampilkan banner apa pun.
  final String? labelKendaraan;

  /// Kode user untuk memfilter riwayat milik pengguna yang sedang login.
  final String? kdUser;

  /// Service riwayat yang aktif: [service] bawaan, atau `riwayat.php`
  /// dengan filter [kdKendaraan] dan [kdUser] (lihat [_kodeKendaraan] untuk keadaan
  /// tanpa filter).
  HistoryService resolveService(Vehicle vehicle, [String? userKode]) {
    if (service != null) {
      return service!;
    }

    final filter = kdKendaraan?.trim() ?? '';
    final userFilter = (kdUser?.trim().isNotEmpty ?? false)
        ? kdUser!.trim()
        : (userKode?.trim() ?? '');
    return ApiHistoryService.create(
      filter.isEmpty ? _kodeKendaraan(vehicle) : filter,
      userFilter.isNotEmpty ? userFilter : null,
    );
  }

  /// Kode kendaraan bawaan ketika tanpa [kdKendaraan].
  ///
  /// Selalu `null` (tanpa filter) karena kode placeholder kendaraan dummy
  /// (`KDN-001`) tidak ada di `dt_kendaraan`, sehingga riwayatnya selalu
  /// kosong kalau kode itulah yang difilter. Tanpa filter, daftar di halaman
  /// ini sepadan dengan angka kotak "Riwayat" di Beranda, yang juga membaca
  /// `riwayat.php` tanpa filter lewat `LoanState.loadHistoryCount()`.
  /// Dengan begitu pengajuan yang sudah selesai selalu terlihat di sini,
  /// berapa pun kendaraan yang sedang dipinjam.
  ///
  /// Filter per kendaraan hanya datang dari [kdKendaraan], yaitu kode yang
  /// dikirim baris "Aktivitas Terakhir" — di situ kodenya kode `dt_kendaraan`
  /// sungguhan (atau kode pada transaksinya), bukan placeholder dummy.
  static String? _kodeKendaraan(Vehicle vehicle) => null;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  static const int _travelTab = 0;

  /// Indeks kategori "Energi" pada TabSelector atas (Pasangan Perjalanan).
  static const int _energyCategoryTab = 1;

  /// Kendaraan placeholder dari data dummy tidak ditampilkan di kartu atas.
  ///
  /// Kodenya tidak ada di `dt_kendaraan`, jadi kartunya hanya membingungkan
  /// sedangkan daftar riwayat di bawahnya bisa berasal dari banyak kendaraan.
  static bool _kendaraanNyata(Vehicle vehicle) =>
      !RegExp(r'^KD[NM]-\d+$').hasMatch(vehicle.code.trim());

  /// True kalau daftar difilter ke satu kendaraan dari Aktivitas Terakhir.
  bool get _filterAktif => (widget.kdKendaraan ?? '').trim().isNotEmpty;

  /// Banner kecil yang menyatakan daftar di bawahnya hanya riwayat satu
  /// kendaraan, supaya tidak disangka riwayat seluruh kendaraan.
  Widget _bannerFilterKendaraan() {
    if (!_filterAktif) {
      return const SizedBox.shrink();
    }

    final kode = widget.kdKendaraan!.trim();
    final nama = (widget.labelKendaraan ?? '').trim();
    final teks = nama.isEmpty || nama == '-' ? kode : nama;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.primarySoft),
        boxShadow: AppShadows.card,
      ),
      child: Row(
        children: [
          const Icon(
            Icons.directions_car_outlined,
            size: 18,
            color: AppColors.primary,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              'Riwayat khusus kendaraan: $teks',
              style: const TextStyle(
                color: AppColors.textStrong,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  int _selectedTab = _travelTab;
  int _energyTab = 0;

  late Future<DataResult<List<TripHistory>>> _tripsFuture;
  late Future<DataResult<List<EnergyHistory>>> _energyFuture;

  /// Service yang aktif, dibuat sekali agar history dan energy memakai
  /// sumber data yang sama.
  late HistoryService _service;

  @override
  void initState() {
    super.initState();

    // Baris pengisian BBM/listrik di "Aktivitas Terakhir" membuka halaman
    // ini langsung pada kategori Energi dengan sub-tab yang dipilih;
    // tampilan bawaan tetap kategori Perjalanan.
    if (widget.tabAwal != HistoryTabAwal.perjalanan) {
      _selectedTab = _energyCategoryTab;
      _energyTab = widget.tabAwal == HistoryTabAwal.listrik ? 1 : 0;
    }

    // Placeholder supaya FutureBuilder punya Something sebelum frame pertama.
    _tripsFuture = Future.value(const DataResult<List<TripHistory>>.loading());
    _energyFuture = Future.value(
      const DataResult<List<EnergyHistory>>.loading(),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Pembuatan service butuh [LoanStateScope], jadi baru dilakukan di sini
    // (setelah initState) dan cukup sekali.
    if (!_serviceReady) {
      _serviceReady = true;
      final String? userKode =
          widget.kdUser ?? AuthStateScope.maybeOf(context)?.kdUser;
      _service = widget.resolveService(
        LoanStateScope.of(context).currentVehicle,
        userKode,
      );
      _tripsFuture = _service.loadTrips();
      // Muat energi sesuai sub-tab yang terbuka, supaya datanya sudah benar
      // begitu halaman tampil (mis. langsung tab Listrik).
      _energyFuture = _service.loadEnergy(
        type: _energyTab == 1
            ? HistoryEnergyType.listrik
            : HistoryEnergyType.bbm,
      );
    }

    // Kendaraan listrik otomatis membuka tab Energi/Listrik — kecuali
    // pengguna datang dari baris aktivitas yang sudah memilih sub-tabnya.
    final vehicle = LoanStateScope.of(context).currentVehicle;
    if (widget.tabAwal == HistoryTabAwal.perjalanan &&
        vehicle.energyType == VehicleEnergyType.listrik &&
        _energyTab == 0) {
      _energyTab = 1;
      _energyFuture = _service.loadEnergy(type: HistoryEnergyType.listrik);
    }
  }

  bool _serviceReady = false;

  void _reloadTrips() {
    setState(() {
      _tripsFuture = _service.loadTrips();
    });
  }

  void _loadEnergy(HistoryEnergyType type) {
    setState(() {
      _energyFuture = _service.loadEnergy(type: type);
    });
  }

  void _onEnergyChanged(int index) {
    setState(() {
      _energyTab = index;
    });
    _loadEnergy(index == 0 ? HistoryEnergyType.bbm : HistoryEnergyType.listrik);
  }

  @override
  Widget build(BuildContext context) {
    final vehicle = LoanStateScope.of(context).currentVehicle;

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
            'Riwayat Kendaraan',
            style: TextStyle(
              color: AppColors.textStrong,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pageHorizontal,
                  AppSpacing.xl,
                  AppSpacing.pageHorizontal,
                  0,
                ),
                child: TabSelector(
                  labels: const ['Perjalanan', 'Energi'],
                  selectedIndex: _selectedTab,
                  onChanged: (index) => setState(() => _selectedTab = index),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              Expanded(
                child: _selectedTab == _travelTab
                    ? _buildTravelHistory(context, vehicle)
                    : _buildEnergyHistory(context, vehicle),
              ),
            ],
          ),
        ),
        bottomNavigationBar: const AppBottomNavigation(
          selectedTab: AppTab.beranda,
        ),
      ),
    );
  }

  Widget _buildTravelHistory(BuildContext context, Vehicle vehicle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_filterAktif)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageHorizontal,
              0,
              AppSpacing.pageHorizontal,
              AppSpacing.lg,
            ),
            child: _bannerFilterKendaraan(),
          ),
        Expanded(
          child: FutureBuilder<DataResult<List<TripHistory>>>(
            future: _tripsFuture,
            builder: (context, snapshot) {
              final result = snapshot.connectionState == ConnectionState.done
                  ? snapshot.data!
                  : const DataResult<List<TripHistory>>.loading();
              return AsyncStateBuilder<List<TripHistory>>(
                result: result,
                onRetry: _reloadTrips,
                emptyTitle: 'Belum ada riwayat perjalanan',
                emptyDescription:
                    'Riwayat perjalanan kendaraan akan tampil di sini.',
                emptyIcon: Icons.route_outlined,
                builder: (context, trips) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.pageHorizontal,
                      0,
                      AppSpacing.pageHorizontal,
                      AppSpacing.pageBottom,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Kartu kendaraan atas disembunyikan saat daftar
                        // difilter: yang ditampilkan kartu `currentVehicle`,
                        // sedangkan isinya riwayat kendaraan lain.
                        if (!_filterAktif && _kendaraanNyata(vehicle)) ...[
                          HistoryVehicleCard(vehicle: vehicle),
                          const SizedBox(height: AppSpacing.lg),
                        ],
                        const Text(
                          'Riwayat Perjalanan',
                          style: TextStyle(
                            color: AppColors.textStrong,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        ...trips.map(
                          (history) => Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppSpacing.lg,
                            ),
                            child: TripHistoryCard(history: history),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildEnergyHistory(BuildContext context, Vehicle vehicle) {
    final type = _energyTab == 1
        ? HistoryEnergyType.listrik
        : HistoryEnergyType.bbm;

    return FutureBuilder<DataResult<List<EnergyHistory>>>(
      future: _energyFuture,
      builder: (context, snapshot) {
        // FutureBuilder masih menyimpan data lama selama future baru dimuat,
        // jadi loading diambil dari connectionState, bukan dari data.
        final result = snapshot.connectionState == ConnectionState.done
            ? snapshot.data!
            : const DataResult<List<EnergyHistory>>.loading();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.pageHorizontal,
              ),
              child: TabSelector(
                labels: const ['BBM', 'Listrik'],
                selectedIndex: _energyTab,
                onChanged: _onEnergyChanged,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            if (_filterAktif)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pageHorizontal,
                  0,
                  AppSpacing.pageHorizontal,
                  AppSpacing.lg,
                ),
                child: _bannerFilterKendaraan(),
              ),
            Expanded(
              child: AsyncStateBuilder<List<EnergyHistory>>(
                result: result,
                onRetry: () => _loadEnergy(type),
                emptyTitle: 'Belum ada riwayat energi',
                emptyDescription:
                    'Riwayat pengisian energi kendaraan akan tampil di sini.',
                emptyIcon: Icons.bolt_outlined,
                builder: (context, records) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.pageHorizontal,
                      0,
                      AppSpacing.pageHorizontal,
                      AppSpacing.pageBottom,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Kartu kendaraan atas disembunyikan saat daftar
                        // difilter: yang ditampilkan kartu `currentVehicle`,
                        // sedangkan isinya riwayat kendaraan lain.
                        if (!_filterAktif && _kendaraanNyata(vehicle)) ...[
                          HistoryVehicleCard(vehicle: vehicle),
                          const SizedBox(height: AppSpacing.lg),
                        ],
                        ...records.map(
                          (record) => Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppSpacing.xxl,
                            ),
                            child: EnergyHistoryCard(record: record),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
