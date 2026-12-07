import '../data/notification_data.dart';
import '../models/app_notification.dart';
import 'data_result.dart';

export 'data_result.dart';

/// Kontrak sumber data notifikasi.
///
/// Implementasi sungguhan [ApiNotificationService] membaca `dt_notifikasi`
/// lewat `notifikasi.php`, sehingga notifikasi tersimpan di server dan tetap
/// ada setelah aplikasi ditutup. [DummyNotificationService] hanya dipakai
/// widget test.
abstract class NotificationService {
  Future<DataResult<List<AppNotification>>> loadNotifications();

  /// Menandai satu notifikasi sudah dibaca di server.
  Future<bool> markAsRead(String kdNotifikasi);

  /// Menandai seluruh notifikasi milik user ini sudah dibaca.
  Future<bool> markAllAsRead(List<String> ids);
}

class DummyNotificationService implements NotificationService {
  const DummyNotificationService();

  @override
  Future<DataResult<List<AppNotification>>> loadNotifications() async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (dummyNotifications.isEmpty) {
      return const DataResult.empty();
    }
    return DataResult.success(dummyNotifications);
  }

  @override
  Future<bool> markAsRead(String kdNotifikasi) async => true;

  @override
  Future<bool> markAllAsRead(List<String> ids) async => true;
}
