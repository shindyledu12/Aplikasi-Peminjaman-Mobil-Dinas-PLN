import 'package:flutter/material.dart';

import '../data/notification_data.dart';
import '../models/app_notification.dart';

import '../services/notification_service.dart';

/// Filter tab pada halaman Notifikasi.
enum NotificationFilter { semua, belumDibaca, dibaca }

extension NotificationFilterLabel on NotificationFilter {
  String get label => switch (this) {
    NotificationFilter.semua => 'Semua',
    NotificationFilter.belumDibaca => 'Belum dibaca',
    NotificationFilter.dibaca => 'Dibaca',
  };
}

/// Menyimpan daftar notifikasi, filter aktif, dan status read/unread.
///
/// Berpola sama dengan [LoanStateScope] supaya konsisten di seluruh app.
class NotificationState extends ChangeNotifier {
  NotificationState({List<AppNotification>? initialNotifications})
      : _notifications = List<AppNotification>.of(
          initialNotifications ?? const <AppNotification>[],
        );

  final List<AppNotification> _notifications;
  NotificationFilter _filter = NotificationFilter.semua;
  NotificationCategory _kategori = NotificationCategory.semua;

  /// Service yang dipakai saat "Tandai Semua Dibaca" dipanggil.
  ///
  /// Diberi oleh halaman Notifikasi yang memuat datanya, supaya state ini
  /// tetap bebas dari pemanggilan HTTP.
  NotificationService? _service;

  List<AppNotification> get notifications => List.unmodifiable(_notifications);

  NotificationFilter get filter => _filter;

  /// Kategori yang sedang difilter; dipakai halaman Notifikasi Driver.
  NotificationCategory get kategori => _kategori;

  /// Jumlah notifikasi yang belum dibaca; dipakai untuk badge bottom nav.
  int get unreadCount => _notifications.where((n) => !n.isRead).length;

  /// Notifikasi sesuai filter aktif dan kategori aktif.
  ///
  /// Kedua filter dipakai bersama supaya tab kategori dan tab
  /// belum/sudah dibaca tidak pernah menampilkan baris yang sama dua kali.
  List<AppNotification> get visibleNotifications {
    final byKategori = switch (_kategori) {
      NotificationCategory.semua => notifications,
      NotificationCategory.penugasan =>
        notifications
            .where((n) => n.kategori == NotificationCategory.penugasan)
            .toList(growable: false),
      NotificationCategory.pengisian =>
        notifications
            .where((n) => n.kategori == NotificationCategory.pengisian)
            .toList(growable: false),
      NotificationCategory.perjalanan =>
        notifications
            .where((n) => n.kategori == NotificationCategory.perjalanan)
            .toList(growable: false),
    };

    return switch (_filter) {
      NotificationFilter.semua => byKategori,
      NotificationFilter.belumDibaca =>
        byKategori.where((n) => !n.isRead).toList(growable: false),
      NotificationFilter.dibaca =>
        byKategori.where((n) => n.isRead).toList(growable: false),
    };
  }

  /// Mengganti seluruh daftar dengan data dari server.
  ///
  /// Halaman Notifikasi merender dari state ini, jadi tanpa method ini
  /// notifikasi baru dari server (mis. peminjaman yang baru disetujui Admin)
  /// tidak akan pernah terlihat.
  void replaceAll(List<AppNotification> items) {
    _notifications
      ..clear()
      ..addAll(items);
    notifyListeners();
  }

  void setFilter(NotificationFilter filter) {
    if (_filter == filter) {
      return;
    }
    _filter = filter;
    notifyListeners();
  }

  /// Mengganti kategori aktif; dipakai filter di halaman Notifikasi Driver.
  void setKategori(NotificationCategory kategori) {
    if (_kategori == kategori) {
      return;
    }
    _kategori = kategori;
    notifyListeners();
  }

  /// Menyimpan service yang dipakai untuk menulis status baca ke server.
  void attachService(NotificationService service) => _service = service;

  /// Tandai notifikasi sebagai sudah dibaca.
  void markAsRead(String id) {
    final index = _notifications.indexWhere((n) => n.id == id);
    if (index == -1 || _notifications[index].isRead) {
      return;
    }
    _notifications[index] = _notifications[index].copyWith(isRead: true);
    notifyListeners();
  }

  /// Tandai seluruh notifikasi milik user ini sebagai sudah dibaca.
  ///
  /// Statusnya diubah di memori dulu supaya badge langsung hilang, lalu
  /// dikirim ke server supaya tetap terbaca setelah aplikasi ditutup.
  /// Mengembalikan null kalau berhasil, atau pesan error.
  Future<String?> markAllAsRead() async {
    final List<AppNotification> belum = _notifications
        .where((n) => !n.isRead)
        .toList(growable: false);

    if (belum.isEmpty) {
      return null;
    }

    for (var i = 0; i < belum.length; i++) {
      markAsRead(belum[i].id);
    }

    final NotificationService? service = _service;
    if (service == null) {
      return null;
    }

    final bool ok = await service.markAllAsRead(
      belum.map((n) => n.id).toList(growable: false),
    );

    return ok ? null : 'Sebagian notifikasi gagal ditandai sudah dibaca.';
  }

  /// Kembalikan seluruh notifikasi ke kondisi belum dibaca (untuk simulasi).
  void resetToDummy() {
    _notifications
      ..clear()
      ..addAll(buildDummyNotifications());
    _filter = NotificationFilter.semua;
    _kategori = NotificationCategory.semua;
    notifyListeners();
  }
}

class NotificationStateScope extends InheritedNotifier<NotificationState> {
  const NotificationStateScope({
    super.key,
    required NotificationState state,
    required super.child,
  }) : super(notifier: state);

  static NotificationState of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<NotificationStateScope>();
    assert(scope != null, 'NotificationStateScope tidak ditemukan.');
    return scope!.notifier!;
  }

  /// Versi nullable untuk halaman yang bisa dibuka tanpa scope.
  static NotificationState? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<NotificationStateScope>()
      ?.notifier;
}
