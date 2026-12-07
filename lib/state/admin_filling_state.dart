import 'package:flutter/material.dart';

import '../models/fueling_request.dart';
import '../services/api_fueling_request_service.dart';

/// Menyimpan pengajuan pengisian untuk area Admin.
///
/// Dipakai halaman Detail Peminjaman Admin supaya Admin bisa memeriksa
/// pengajuan dari Driver dan menyetujui atau menolaknya tanpa membuat
/// halaman Admin baru.
class AdminFillingState extends ChangeNotifier {
  AdminFillingState({FillingRequestService? service})
    : _service = service ?? ApiFuelingRequestService.create();

  final FillingRequestService _service;

  List<FillingRequest> _requests = const <FillingRequest>[];
  bool _loading = false;
  bool _loaded = false;
  String? _error;

  /// Kode pengajuan yang sedang diproses, supaya tombolnya tidak bisa
  /// ditekan dua kali.
  String? _memproses;

  List<FillingRequest> get requests => List.unmodifiable(_requests);

  /// True kalau backend belum mendukung aksi Driver.
  ///
  /// Dipakai untuk memberi tahu Admin kenapa pengajuan Driver tidak terlihat,
  /// supaya tidak disalahartikan sebagai "belum ada pengajuan".
  bool get serverBelumSiap => _serverBelumSiap;
  bool _serverBelumSiap = false;

  /// Kode pengajuan yang sedang diproses oleh Admin.
  String? get memproses => _memproses;

  bool get isLoading => _loading;
  bool get isLoaded => _loaded;
  String? get error => _error;

  /// Pengajuan yang menunggu keputusan Admin.
  List<FillingRequest> get menunggu =>
      _requests.where((FillingRequest r) => r.menunggu).toList(growable: false);

  /// Pengajuan milik satu peminjaman tertentu.
  FillingRequest? byPeminjaman(String kdPeminjaman) {
    for (final FillingRequest r in _requests) {
      if (r.kdPeminjaman == kdPeminjaman) {
        return r;
      }
    }
    return null;
  }

  /// Memuat semua pengajuan pengisian.
  Future<void> load({bool paksa = false}) async {
    if (_loading) {
      return;
    }
    if (_loaded && !paksa) {
      return;
    }

    _loading = true;
    _error = null;
    notifyListeners();

    final DataResult<List<FillingRequest>> hasil = await _service
        .loadAllRequests();

    _requests = hasil.data ?? const <FillingRequest>[];
    _loading = false;
    _loaded = true;
    _serverBelumSiap = hasil.isError;
    _error = hasil.isError
        ? (hasil.errorMessage ?? 'Gagal memuat pengajuan pengisian.')
        : null;
    notifyListeners();
  }

  /// Menyetujui pengajuan dan memuat ulang datanya.
  Future<String?> approve(String kdPengisian) async {
    _memproses = kdPengisian;
    notifyListeners();

    final DataResult<String?> hasil = await _service.approveRequest(
      kdPengisian: kdPengisian,
    );

    _memproses = null;
    await load(paksa: true);

    return hasil.isError
        ? (hasil.errorMessage ?? 'Gagal menyetujui pengajuan.')
        : null;
  }

  /// Menolak pengajuan dengan alasan dan memuat ulang datanya.
  Future<String?> reject(String kdPengisian, String catatan) async {
    _memproses = kdPengisian;
    notifyListeners();

    final DataResult<String?> hasil = await _service.rejectRequest(
      kdPengisian: kdPengisian,
      catatan: catatan,
    );

    _memproses = null;
    await load(paksa: true);

    return hasil.isError
        ? (hasil.errorMessage ?? 'Gagal menolak pengajuan.')
        : null;
  }
}

class AdminFillingStateScope extends InheritedNotifier<AdminFillingState> {
  const AdminFillingStateScope({
    super.key,
    required AdminFillingState state,
    required super.child,
  }) : super(notifier: state);

  static AdminFillingState of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<AdminFillingStateScope>();
    assert(
      scope != null,
      'AdminFillingStateScope tidak ditemukan pada context.',
    );
    return scope!.notifier!;
  }

  /// Versi nullable supaya halaman boleh dibuka tanpa scope.
  static AdminFillingState? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<AdminFillingStateScope>()
      ?.notifier;
}
