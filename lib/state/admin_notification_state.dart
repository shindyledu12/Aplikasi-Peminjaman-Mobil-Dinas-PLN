import 'package:flutter/material.dart';

import '../data/admin_notification_data.dart';
import '../models/admin_notification.dart';
import '../services/api_admin_notification_service.dart';

/// Sumber data notifikasi Admin.
///
/// Menyimpan daftar notifikasi beserta status read/unread. Badge bottom nav
/// dan halaman Notifikasi membaca dari state yang sama, sehingga jumlah
/// unread selalu sinkron di mana pun.
///
/// Berpola sama dengan [AdminLoanState] supaya konsisten di area Admin.
/// Nanti cukup ganti daftar awal dengan data dari backend.
class AdminNotificationState extends ChangeNotifier {
  AdminNotificationState({
    List<AdminNotification>? notifications,
    AdminNotificationService? service,
  }) : _notifications = List<AdminNotification>.of(
         notifications ?? const <AdminNotification>[],
       ),
       _service = service;

  final List<AdminNotification> _notifications;

  /// Null berarti memakai service HTTP ke backend.
  final AdminNotificationService? _service;

  bool _isLoading = false;
  String? _errorMessage;
  bool _disposed = false;

  bool get isLoading => _isLoading;

  /// Pesan error terakhir dari server, kalau ada.
  String? get errorMessage => _errorMessage;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// Notifikasi yang aman dipanggil dari callback async.
  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// Akun Admin di database. Default-nya Super Admin (`USR001`).
  static const String defaultKdUser = 'USR001';

  AdminNotificationService _serviceOrDefault() =>
      _service ??
      ApiAdminNotificationService.create(
        _service == null ? defaultKdUser : null,
      );

  /// Mengambil notifikasi dari server.
  ///
  /// Kalau server mengembalikan daftar kosong, daftar lama tetap dipakai
  /// supaya halaman tidak ikut kosong.
  Future<String?> load() async {
    _isLoading = true;
    _errorMessage = null;
    _notify();

    final result = await _serviceOrDefault().load();

    _isLoading = false;

    if (result.isError) {
      _errorMessage = result.errorMessage;
      _notify();
      return _errorMessage;
    }

    final data = result.data;
    if (data != null && data.isNotEmpty) {
      _notifications
        ..clear()
        ..addAll(data);
    }

    _notify();
    return null;
  }

  /// Menandai notifikasi sudah dibaca, sekaligus mengirimnya ke server.
  Future<void> markAsReadAndSync(String id) async {
    markAsRead(id);

    final service = _serviceOrDefault();
    if (service is ApiAdminNotificationService) {
      await service.markAsRead(id);
      _notify();
    }
  }

  List<AdminNotification> get notifications =>
      List<AdminNotification>.unmodifiable(_notifications);

  /// Jumlah notifikasi belum dibaca; sumber untuk badge bottom nav.
  int get unreadCount => _notifications.where((n) => !n.isRead).length;

  AdminNotification? byId(String id) {
    for (final notification in _notifications) {
      if (notification.id == id) {
        return notification;
      }
    }
    return null;
  }

  /// Tandai notifikasi sudah dibaca. Idempoten: memanggil dua kali tidak
  /// memicu rebuild kedua.
  void markAsRead(String id) {
    final index = _notifications.indexWhere((n) => n.id == id);
    if (index == -1 || _notifications[index].isRead) {
      return;
    }
    _notifications[index] = _notifications[index].copyWith(isRead: true);
    notifyListeners();
  }

  /// Tandai semua notifikasi sudah dibaca.
  void markAllAsRead() {
    var changed = false;
    for (var i = 0; i < _notifications.length; i++) {
      if (!_notifications[i].isRead) {
        _notifications[i] = _notifications[i].copyWith(isRead: true);
        changed = true;
      }
    }
    if (changed) {
      notifyListeners();
    }
  }

  /// Tandai semua notifikasi sudah dibaca dan sinkronkan ke server.
  Future<void> markAllAsReadAndSync() async {
    markAllAsRead();
    final service = _serviceOrDefault();
    await service.markAllAsRead();
    _notify();
  }

  /// Kembalikan ke kondisi awal (untuk simulasi/test).
  void reset() {
    _notifications
      ..clear()
      ..addAll(buildDummyAdminNotifications());
    notifyListeners();
  }
}

class AdminNotificationStateScope
    extends InheritedNotifier<AdminNotificationState> {
  const AdminNotificationStateScope({
    super.key,
    required AdminNotificationState state,
    required super.child,
  }) : super(notifier: state);

  static AdminNotificationState of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<AdminNotificationStateScope>();
    assert(scope != null, 'AdminNotificationStateScope tidak ditemukan.');
    return scope!.notifier!;
  }

  static AdminNotificationState? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<AdminNotificationStateScope>()
      ?.notifier;
}
