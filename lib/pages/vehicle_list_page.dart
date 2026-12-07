import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/vehicle.dart';
import '../services/api_vehicle_service.dart';
import '../services/data_result.dart';
import '../state/loan_state.dart';
import '../utils/app_navigation.dart';
import '../utils/lingkungan.dart';
import '../widgets/async_state_builder.dart';
import '../widgets/vehicle_card.dart';
import '../widgets/vehicle_filter_bar.dart';
import 'app_shell_page.dart';
import 'loan_application_page.dart';

class VehicleListPage extends StatefulWidget {
  const VehicleListPage({super.key, this.service});

  /// Sumber data kendaraan. Kalau null, diambil dari backend.
  final VehicleService? service;

  @override
  State<VehicleListPage> createState() => _VehicleListPageState();
}

class _VehicleListPageState extends State<VehicleListPage> {
  final _searchController = TextEditingController();

  VehicleType? _selectedType;
  VehicleStatus? _selectedStatus;
  String _searchQuery = '';

  Future<DataResult<List<Vehicle>>>? _future;
  Timer? _refreshTimer;
  bool _refreshing = false;

  /// Menerapkan filter tipe/status dan kata kunci pencarian ke [_vehicles].
  List<Vehicle> _filterVehicles(List<Vehicle> source) {
    final query = _searchQuery.trim().toLowerCase();

    return source.where((vehicle) {
      final matchesType =
          _selectedType == null || vehicle.type == _selectedType;
      final matchesStatus =
          _selectedStatus == null || vehicle.status == _selectedStatus;
      final matchesSearch =
          query.isEmpty || vehicle.searchableText.contains(query);

      return matchesType && matchesStatus && matchesSearch;
    }).toList();
  }

  /// True saat tab Kendaraan aktif di dalam [AppShellPage].
  ///
  /// Halaman ini hidup di dalam `IndexedStack`, jadi `initState` hanya
  /// jalan sekali. Tanpa pemeriksaan ini, status kendaraan yang baru
  /// berubah di server (mis. selesai perjalanan lalu kembali Tersedia)
  /// tidak pernah muncul sampai aplikasi ditutup.
  bool _shellAktif = false;

  /// True saat halaman yang dibuka sebagai route sendiri sedang terlihat.
  bool _routeTerlihat = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _reload();
        _mulaiPemantauanStatus();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Widget test menyuntikkan service sendiri; jangan meminta ulang.
    if (widget.service != null) {
      return;
    }

    final AppShellScope? shell = AppShellScope.maybeOf(context);

    if (shell != null) {
      final bool aktif = shell.currentTab == AppTab.kendaraan;

      if (aktif && !_shellAktif) {
        _reloadNanti();
      }

      _shellAktif = aktif;
      return;
    }

    // Tanpa shell: halaman adalah route sendiri, jadi muat ulang saat
    // user kembali ke halaman ini.
    final bool terlihat = ModalRoute.of(context)?.isCurrent ?? false;

    if (terlihat && !_routeTerlihat) {
      _reloadNanti();
    }

    _routeTerlihat = terlihat;
  }

  /// Memuat ulang setelah frame selesai.
  ///
  /// Pemicu di atas datang dari `didChangeDependencies`, yang berjalan di
  /// tengah build. [setState] tidak boleh dipanggil saat itu, jadi request
  /// ditunda satu frame.
  void _reloadNanti() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _reload();
      }
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _future = (widget.service ?? ApiVehicleService.create()).loadVehicles();
    });
  }

  Future<void> _refreshStatusOtomatis() async {
    if (!mounted || _refreshing || widget.service != null || dalamWidgetTest) {
      return;
    }
    _refreshing = true;
    try {
      final result = await ApiVehicleService.create().loadVehicles();
      if (!mounted || result.isError || result.data == null) return;
      setState(() {
        _future = Future<DataResult<List<Vehicle>>>.value(result);
      });
    } finally {
      _refreshing = false;
    }
  }

  void _mulaiPemantauanStatus() {
    if (widget.service != null || dalamWidgetTest) return;
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _refreshStatusOtomatis(),
    );
  }

  void _selectType(VehicleType? type) {
    setState(() {
      _selectedType = type;
      if (type == null) {
        _selectedStatus = null;
      }
    });
  }

  void _selectStatus(VehicleStatus status) {
    setState(() {
      _selectedStatus = status;
    });
  }

  void _openVehicle(Vehicle vehicle) {
    if (vehicle.status != VehicleStatus.tersedia) {
      return;
    }

    LoanStateScope.of(context).selectVehicle(vehicle);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LoanApplicationPage(vehicle: vehicle),
      ),
    );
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
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: true,
          title: const Text(
            'Daftar Kendaraan Dinas',
            style: TextStyle(
              color: Color(0xFF20252B),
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
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: SizedBox(
                  height: 46,
                  child: TextField(
                    controller: _searchController,
                    onChanged: (value) {
                      setState(() {
                        _searchQuery = value;
                      });
                    },
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Cari Kendaraan...',
                      hintStyle: const TextStyle(
                        color: Color(0xFF8A949E),
                        fontSize: 11,
                      ),
                      prefixIcon: const Icon(
                        Icons.search,
                        size: 19,
                        color: Color(0xFF7D8791),
                      ),
                      prefixIconConstraints: const BoxConstraints(
                        minWidth: 42,
                        minHeight: 42,
                      ),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(9),
                        borderSide: const BorderSide(color: Color(0xFFDCE1E6)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(9),
                        borderSide: const BorderSide(color: Color(0xFFDCE1E6)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(9),
                        borderSide: const BorderSide(color: Color(0xFF0B75D1)),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              VehicleFilterBar(
                selectedType: _selectedType,
                selectedStatus: _selectedStatus,
                onTypeChanged: _selectType,
                onStatusChanged: _selectStatus,
              ),
              const SizedBox(height: 8),
              Expanded(
                child: FutureBuilder<DataResult<List<Vehicle>>>(
                  future: _future,
                  builder: (context, snapshot) {
                    final result =
                        snapshot.connectionState == ConnectionState.done
                        ? snapshot.data!
                        : const DataResult<List<Vehicle>>.loading();

                    return AsyncStateBuilder<List<Vehicle>>(
                      result: result,
                      onRetry: _reload,
                      emptyTitle: 'Kendaraan tidak ditemukan',
                      emptyDescription:
                          'Belum ada kendaraan dinas yang tersedia.',
                      emptyIcon: Icons.directions_car_outlined,
                      builder: (context, vehicles) {
                        final filtered = _filterVehicles(vehicles);
                        if (filtered.isEmpty) {
                          return const Center(
                            child: Text(
                              'Kendaraan tidak ditemukan',
                              style: TextStyle(
                                color: Color(0xFF77818B),
                                fontSize: 11,
                              ),
                            ),
                          );
                        }

                        // Tarik ke bawah untuk memuat ulang status kendaraan dari server.
                        return RefreshIndicator(
                          color: const Color(0xFF0B75D1),
                          onRefresh: () async => _reload(),
                          child: ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                            itemCount: filtered.length,
                            separatorBuilder: (context, index) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final vehicle = filtered[index];
                              return VehicleCard(
                                vehicle: vehicle,
                                onTap: vehicle.status == VehicleStatus.tersedia
                                    ? () => _openVehicle(vehicle)
                                    : null,
                              );
                            },
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
