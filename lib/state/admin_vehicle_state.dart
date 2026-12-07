import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../data/vehicle_data.dart';
import '../models/vehicle.dart';
import '../services/api_vehicle_service.dart';

/// Sumber data kendaraan untuk halaman Admin.
///
/// Kendaraan yang ditambahkan lewat form disimpan di sini, sehingga langsung
/// muncul di Daftar Kendaraan tanpa perlu reload. Foto hasil unggahan disalin
/// ke folder aplikasi supaya tidak hilang setelah aplikasi ditutup.
///
/// Nanti tinggal ganti daftar awal dengan data dari backend.
class AdminVehicleState extends ChangeNotifier {
  AdminVehicleState({List<Vehicle>? vehicles, VehicleService? service})
    : _vehicles = List<Vehicle>.of(vehicles ?? dummyVehicles),
      _service = service;

  final List<Vehicle> _vehicles;

  /// Null berarti memakai service HTTP ke backend.
  final VehicleService? _service;

  bool _isLoading = false;
  bool _isSaving = false;
  String? _errorMessage;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// Notifikasi yang aman dipanggil dari callback async.
  ///
  /// Permintaan ke server bisa selesai setelah state sudah dibuang (mis.
  /// halaman langsung ditutup); tanpa penjaga itu Flutter melempar
  /// "used after being disposed".
  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  bool get isLoading => _isLoading;

  /// True selama tambah/ubah/hapus sedang dikirim ke server.
  bool get isSaving => _isSaving;

  /// Pesan error terakhir dari server, kalau ada.
  String? get errorMessage => _errorMessage;

  List<Vehicle> get vehicles => List<Vehicle>.unmodifiable(_vehicles);

  /// Service yang aktif: instance yang diberikan, atau service HTTP biasa.
  ///
  /// Memakai [ApiVehicleService.createForAdmin] supaya widget test bisa
  /// menyuntikkan data dummy Admin yang berbeda dari data dummy user.
  VehicleService _serviceOrDefault() =>
      _service ?? ApiVehicleService.createForAdmin();

  /// Mengambil daftar kendaraan dari server.
  ///
  /// Kalau server mengembalikan daftar kosong, daftar lama tetap dipakai supaya
  /// halaman tidak ikut kosong karena filter di server.
  Future<String?> load() async {
    _isLoading = true;
    _notify();

    final result = await _serviceOrDefault().loadVehicles();

    _isLoading = false;
    _errorMessage = null;

    if (result.isError) {
      _errorMessage = result.errorMessage;
      _notify();
      return _errorMessage;
    }

    final data = result.data;
    if (data != null && data.isNotEmpty) {
      _vehicles
        ..clear()
        ..addAll(data);
    }

    _notify();
    return null;
  }

  /// Mencari kendaraan berdasarkan kode, mis. "KDN-001".
  ///
  /// Dipakai saat card ditekan supaya data yang dibuka selalu data terbaru
  /// dari state, bukan salinan yang tertahan sejak card dibangun.
  Vehicle? byCode(String code) {
    for (final vehicle in _vehicles) {
      if (vehicle.code == code) {
        return vehicle;
      }
    }
    return null;
  }

  /// Mendaftarkan kendaraan baru sekaligus mengirimnya ke server.
  ///
  /// Kendaraan langsung masuk daftar supaya halaman terasa cepat dan kode
  /// berikutnya sudah terlihat, lalu dikirim ke backend. Kalau server
  /// menolak, kendaraan dicabut lagi dari daftar. Kalau server memakai kode
  /// sendiri, kode di daftar ikut disesuaikan.
  ///
  /// Pesan error dikembalikan ke pemanggil, atau `null` kalau berhasil.
  Future<String?> add(Vehicle vehicle) async {
    _vehicles.insert(0, vehicle);
    _notify();

    _isSaving = true;
    _notify();

    final result = await _serviceOrDefault().createVehicle(vehicle);

    _isSaving = false;

    if (result.isError || result.data == null) {
      _vehicles.remove(vehicle);
      _errorMessage = result.errorMessage;
      _notify();
      return result.errorMessage ?? 'Gagal menambah kendaraan.';
    }

    _errorMessage = null;

    final tersimpan = result.data!;
    if (tersimpan.code != vehicle.code) {
      final index = _vehicles.indexOf(vehicle);
      if (index != -1) {
        _vehicles[index] = tersimpan;
      }
    }

    _notify();
    return null;
  }

  /// Memperbarui data kendaraan yang sudah ada (dari halaman Edit).
  Future<String?> updateVehicle(Vehicle vehicle) async {
    final index = _vehicles.indexWhere((item) => item.code == vehicle.code);
    if (index == -1) {
      return 'Kendaraan tidak ditemukan.';
    }

    final sebelumnya = _vehicles[index];

    _isSaving = true;
    _notify();

    final result = await _serviceOrDefault().updateVehicle(vehicle);

    _isSaving = false;

    if (result.isError || result.data == null) {
      // Data dikembalikan seperti semula kalau server menolak.
      _vehicles[index] = sebelumnya;
      _errorMessage = result.errorMessage;
      _notify();
      return result.errorMessage ?? 'Gagal menyimpan perubahan.';
    }

    _errorMessage = null;
    _vehicles[index] = result.data!;
    _notify();
    return null;
  }

  /// Menghapus kendaraan dari daftar dan dari server.
  ///
  /// Kendaraan yang sedang dipakai ditolak server supaya riwayat peminjaman
  /// tidak jadi yatim.
  Future<String?> deleteVehicle(String code) async {
    final index = _vehicles.indexWhere((item) => item.code == code);
    if (index == -1) {
      return 'Kendaraan tidak ditemukan.';
    }

    final sebelumnya = _vehicles[index];

    _isSaving = true;
    _vehicles.removeAt(index);
    _notify();

    final result = await _serviceOrDefault().deleteVehicle(code);

    _isSaving = false;

    if (result.isError) {
      // Kendaraan dikembalikan ke daftar kalau server menolak.
      _vehicles.insert(index, sebelumnya);
      _errorMessage = result.errorMessage;
      _notify();
      return result.errorMessage ?? 'Gagal menghapus kendaraan.';
    }

    _errorMessage = null;
    _notify();
    return null;
  }

  /// Memperbarui path foto kendaraan setelah salinan permanen selesai dibuat.
  void replacePhoto(String code, String photoPath) {
    final index = _vehicles.indexWhere((vehicle) => vehicle.code == code);
    if (index == -1) {
      return;
    }
    final current = _vehicles[index];
    _vehicles[index] = Vehicle(
      name: current.name,
      code: current.code,
      plateNumber: current.plateNumber,
      type: current.type,
      status: current.status,
      imageAsset: current.imageAsset,
      capacity: current.capacity,
      energyType: current.energyType,
      fuelType: current.fuelType,
      engineCapacity: current.engineCapacity,
      productionYear: current.productionYear,
      photoPath: photoPath,
    );
    _notify();
  }

  /// Kode kendaraan berikutnya, mis. "KDN-001" -> "KDN-002".
  String nextCode() {
    var max = 0;
    for (final vehicle in _vehicles) {
      final digits = RegExp(r'(\d+)$').firstMatch(vehicle.code)?.group(1);
      final value = int.tryParse(digits ?? '');
      if (value != null && value > max) {
        max = value;
      }
    }
    return 'KDN-${(max + 1).toString().padLeft(3, '0')}';
  }

  /// Menyalin foto hasil unggahan ke folder aplikasi dan mengembalikan path
  /// yang aman dipakai ulang.
  ///
  /// Foto dari gallery sering berada di cache sementara yang bisa dihapus
  /// sistem, jadi wajib disalin agar tetap tampil setelah aplikasi ditutup.
  /// Kalau salinan gagal atau platform tidak merespons, path asli tetap
  /// dikembalikan sebagai cadangan supaya penyimpanan tidak pernah terhenti.
  static Future<String> persistPhoto(String pickedPath) async {
    try {
      final source = File(pickedPath);
      if (!source.existsSync()) {
        return pickedPath;
      }
      // Batas waktu mencegah penyimpanan menggantung kalau platform tidak
      // merespons.
      final directory = await getApplicationDocumentsDirectory().timeout(
        const Duration(seconds: 5),
      );
      final photos = Directory('${directory.path}/vehicle_photos');
      if (!photos.existsSync()) {
        await photos.create(recursive: true);
      }
      final extension = pickedPath.contains('.')
          ? pickedPath.substring(pickedPath.lastIndexOf('.'))
          : '.jpg';
      final target = File(
        '${photos.path}/vehicle_${DateTime.now().millisecondsSinceEpoch}'
        '$extension',
      );
      await source.copy(target.path);
      return target.path;
    } on Object {
      // Kalau ada masalah (misalnya di platform tanpa storage), pakai path asli.
      return pickedPath;
    }
  }
}

class AdminVehicleStateScope extends InheritedNotifier<AdminVehicleState> {
  const AdminVehicleStateScope({
    super.key,
    required AdminVehicleState state,
    required super.child,
  }) : super(notifier: state);

  static AdminVehicleState of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<AdminVehicleStateScope>();
    assert(scope != null, 'AdminVehicleStateScope tidak ditemukan.');
    return scope!.notifier!;
  }

  static AdminVehicleState? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<AdminVehicleStateScope>()
      ?.notifier;
}
