import 'package:flutter/material.dart';

import '../models/admin_dashboard.dart';
import '../models/vehicle.dart';
import 'api_client.dart';
import 'data_result.dart';

/// Ringkasan Beranda Admin: angka kartu statistik dan peminjaman terbaru.
class AdminDashboardSummary {
  const AdminDashboardSummary({
    required this.peminjamanMobil,
    required this.peminjamanMotor,
    required this.menungguDriver,
    required this.disetujuiHariIni,
    this.menungguBbm = 0,
    this.menungguDaya = 0,
    required this.kendaraanTersedia,
    required this.kendaraanDigunakan,
    required this.kendaraanPerawatan,
    required this.kendaraanTotal,
    required this.driverTersedia,
    required this.notifikasiBelumDibaca,
    required this.peminjamanTerbaru,
  });

  const AdminDashboardSummary.empty()
    : peminjamanMobil = 0,
      peminjamanMotor = 0,
      menungguDriver = 0,
      disetujuiHariIni = 0,
      menungguBbm = 0,
      menungguDaya = 0,
      kendaraanTersedia = 0,
      kendaraanDigunakan = 0,
      kendaraanPerawatan = 0,
      kendaraanTotal = 0,
      driverTersedia = 0,
      notifikasiBelumDibaca = 0,
      peminjamanTerbaru = const <AdminLoan>[];

  final int peminjamanMobil;
  final int peminjamanMotor;
  final int menungguDriver;
  final int disetujuiHariIni;
  final int menungguBbm;
  final int menungguDaya;

  final int kendaraanTersedia;
  final int kendaraanDigunakan;
  final int kendaraanPerawatan;
  final int kendaraanTotal;

  final int driverTersedia;
  final int notifikasiBelumDibaca;

  /// Peminjaman terbaru untuk section di Beranda Admin.
  final List<AdminLoan> peminjamanTerbaru;

  /// Kartu statistik sesuai urutan desain di Beranda Admin.
  List<AdminStat> get stats => <AdminStat>[
    AdminStat(
      icon: Icons.directions_car,
      title: 'Peminjaman Mobil',
      value: peminjamanMobil,
      caption: 'Menunggu persetujuan',
      tint: AdminStatTint.biru,
    ),
    AdminStat(
      icon: Icons.two_wheeler,
      title: 'Peminjaman Motor',
      value: peminjamanMotor,
      caption: 'Menunggu persetujuan',
      tint: AdminStatTint.hijau,
    ),
    AdminStat(
      icon: Icons.local_gas_station_rounded,
      title: 'Pengajuan BBM',
      value: menungguBbm,
      caption: 'Dari driver',
      tint: AdminStatTint.merah,
    ),
    AdminStat(
      icon: Icons.bolt_rounded,
      title: 'Pengajuan Daya',
      value: menungguDaya,
      caption: 'Kendaraan listrik',
      tint: AdminStatTint.kuning,
    ),
  ];

  factory AdminDashboardSummary.fromJson(Map<String, dynamic> json) {
    // Backend membungkus data di dalam key 'data'. Coba ambil dari sana dulu.
    final root = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;

    final statistik = _grup(root['statistik']);
    final kendaraan = _grup(root['kendaraan']);
    final driver = _grup(root['driver']);
    final notifikasi = _grup(root['notifikasi']);

    final terbaru = <AdminLoan>[];
    final dataTerbaru = root['peminjaman_terbaru'];
    if (dataTerbaru is List) {
      for (final item in dataTerbaru) {
        if (item is Map<String, dynamic>) {
          terbaru.add(_parseLoan(item));
        }
      }
    }

    return AdminDashboardSummary(
      peminjamanMobil: _angka(statistik['peminjaman_mobil']),
      peminjamanMotor: _angka(statistik['peminjaman_motor']),
      menungguDriver: _angka(statistik['menunggu_driver']),
      disetujuiHariIni: _angka(statistik['disetujui_hari_ini']),
      menungguBbm: _angka(statistik['menunggu_bbm']),
      menungguDaya: _angka(statistik['menunggu_daya'] ?? statistik['menunggu_listrik']),
      kendaraanTersedia: _angka(kendaraan['tersedia']),
      kendaraanDigunakan: _angka(kendaraan['digunakan']),
      kendaraanPerawatan: _angka(kendaraan['perawatan']),
      kendaraanTotal: _angka(kendaraan['total']),
      driverTersedia: _angka(driver['tersedia']),
      notifikasiBelumDibaca: _angka(notifikasi['belum_dibaca']),
      peminjamanTerbaru: terbaru,
    );
  }

  static AdminLoan _parseLoan(Map<String, dynamic> json) => AdminLoan(
    vehicleName: _teks(json['vehicleName'] ?? json['nama_kendaraan'], '-'),
    vehicleType: '${json['vehicleType'] ?? json['tipe'] ?? 'mobil'}' == 'motor'
        ? VehicleType.motor
        : VehicleType.mobil,
    dateTime: _teks(json['dateTime'] ?? json['tanggal_mulai'], '-'),
    status: _parseStatus(
      json['status'],
      kode: json['status_kode'],
    ),
    id: _teks(json['kd_peminjaman'], ''),
    borrowerName: _teks(json['borrowerName'] ?? json['nama_peminjam'], ''),
    driverName: _teks(json['driverName'] ?? json['nama_driver'], ''),
    plateNumber: _teks(json['plateNumber'] ?? json['plat_nomor'], ''),
    destination: _teks(json['destination'] ?? json['tujuan'], ''),
  );

  static AdminLoanStatus _parseStatus(Object? raw, {Object? kode}) {
    final label = '${raw ?? ''}'.trim().toLowerCase();
    if (label == 'disetujui' || label == 'dipinjam') {
      return AdminLoanStatus.disetujui;
    }
    if (label == 'selesai') {
      return AdminLoanStatus.selesai;
    }
    if (label == 'ditolak') {
      return AdminLoanStatus.ditolak;
    }
    return switch ('${kode ?? ''}'.trim().toUpperCase()) {
      'D' => AdminLoanStatus.disetujui,
      'S' => AdminLoanStatus.selesai,
      'T' || 'R' => AdminLoanStatus.ditolak,
      _ => AdminLoanStatus.menunggu,
    };
  }
}

/// Service ringkasan Beranda Admin yang membaca `dashboard_admin.php`.
class ApiAdminDashboardService implements AdminDashboardService {
  ApiAdminDashboardService({ApiClient? client})
    : _client = client ?? ApiClient();

  final ApiClient _client;

  /// Hanya untuk widget test: kalau diisi, [create] memakai hasil factory ini.
  static AdminDashboardService Function()? testFactory;

  /// Membuat service sesuai [testFactory], atau service HTTP biasa.
  static AdminDashboardService create() =>
      testFactory?.call() ?? ApiAdminDashboardService();

  @override
  Future<DataResult<AdminDashboardSummary>> load() async {
    try {
      final Map<String, dynamic> body = await _client.get(
        'dashboard_admin.php',
        query: {'limit': 5},
      );

      return DataResult.success(AdminDashboardSummary.fromJson(body));
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }
}

/// Kontrak sumber data ringkasan Admin.
abstract class AdminDashboardService {
  Future<DataResult<AdminDashboardSummary>> load();
}

Map<String, dynamic> _grup(Object? nilai) =>
    nilai is Map<String, dynamic> ? nilai : const <String, dynamic>{};

int _angka(Object? nilai) => int.tryParse('$nilai') ?? 0;

String _teks(Object? nilai, String fallback) {
  final text = '$nilai'.trim();
  return text.isEmpty || text == 'null' ? fallback : text;
}
