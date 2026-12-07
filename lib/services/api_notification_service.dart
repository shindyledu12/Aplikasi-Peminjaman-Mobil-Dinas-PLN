import '../models/app_notification.dart';
import 'api_client.dart';
import 'notification_service.dart';

export 'notification_service.dart';

/// Implementasi [NotificationService] yang membaca `dt_notifikasi`.
///
/// Data diambil dari backend, jadi notifikasi tetap ada setelah aplikasi
/// ditutup dan dibuka lagi. Notifikasi milik Driver memakai `kd_user` yang
/// sama dengan akun login-nya, jadi tidak perlu tabel terpisah.
class ApiNotificationService implements NotificationService {
  ApiNotificationService({ApiClient? client, this.kdUser})
    : _client = client ?? ApiClient();

  /// Hanya untuk widget test: kalau diisi, [serviceFor] memakai hasil
  /// factory ini supaya halaman tidak memanggil HTTP sungguhan.
  static NotificationService Function(String? kdUser)? testFactory;

  /// Membuat service sesuai [testFactory], atau service HTTP biasa.
  static NotificationService serviceFor(String? kdUser) =>
      testFactory?.call(kdUser) ?? ApiNotificationService(kdUser: kdUser);

  final ApiClient _client;

  /// Kode user dari database (`dt_user.kd_user`).
  final String? kdUser;

  @override
  Future<DataResult<List<AppNotification>>> loadNotifications() async {
    try {
      final Map<String, dynamic> body = await _client.get(
        'notifikasi.php',
        query: {if (kdUser != null && kdUser!.isNotEmpty) 'kd_user': kdUser!},
      );

      final data = body['data'];
      if (data is! List) {
        return const DataResult.error('Data notifikasi tidak terbaca.');
      }

      final items = <AppNotification>[];
      for (final item in data) {
        if (item is Map<String, dynamic>) {
          items.add(_parse(item));
        }
      }

      // Server bisa saja mengirim baris urut lama; diurutkan ulang di sini
      // supaya yang terbaru selalu tampil paling atas.
      items.sort(_urutkanTerbaru);

      return items.isEmpty
          ? const DataResult.empty()
          : DataResult.success(items);
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  /// Menandai satu notifikasi sudah dibaca di server.
  ///
  /// Dipanggil setelah notifikasi dibuka, supaya badge tidak kembali muncul
  /// saat aplikasi dibuka ulang.
  @override
  Future<bool> markAsRead(String kdNotifikasi) async {
    if (kdNotifikasi.isEmpty) {
      return false;
    }

    try {
      final Map<String, dynamic> body = await _client.post(
        'notifikasi.php',
        body: {
          'kd_notifikasi': kdNotifikasi,
          if (kdUser != null) 'kd_user': kdUser,
        },
      );
      return body['success'] == true;
    } on ApiException {
      return false;
    }
  }

  /// Menandai seluruh notifikasi milik user ini sebagai sudah dibaca.
  ///
  /// Backend hanya punya endpoint per-notifikasi, jadi setiap id dikirim
  /// satu per satu. Kegagalan satu id tidak menghentikan sisa yang lain,
  /// dan fungsi ini selalu mengembalikan true kalau tidak ada yang gagal.
  @override
  Future<bool> markAllAsRead(List<String> ids) async {
    if (ids.isEmpty) {
      return true;
    }

    if (kdUser != null && kdUser!.isNotEmpty) {
      try {
        final Map<String, dynamic> body = await _client.post(
          'notifikasi.php',
          body: {
            'kd_user': kdUser,
            'tandai_semua': true,
          },
        );
        if (body['success'] == true) {
          return true;
        }
      } on ApiException {
        // Fallback per id bila batch gagal
      }
    }

    bool semuaBerhasil = true;
    for (final id in ids) {
      if (!await markAsRead(id)) {
        semuaBerhasil = false;
      }
    }

    return semuaBerhasil;
  }

  /// Mengurutkan dari `created_at` terbaru; tanpa `created_at` memakai
  /// urutan yang diberikan server supaya tidak ada baris yang tertukar.
  static int _urutkanTerbaru(AppNotification a, AppNotification b) {
    final dibuatA = a.createdAt;
    final dibuatB = b.createdAt;
    if (dibuatA == null || dibuatB == null) {
      return 0;
    }
    return dibuatB.compareTo(dibuatA);
  }

  static AppNotification _parse(Map<String, dynamic> json) {
    final vehicle = json['vehicle'] is Map<String, dynamic>
        ? NotificationVehicle(
            type: _teks(json['vehicle']['type'], '-'),
            plateNumber: _teks(json['vehicle']['plateNumber'], '-'),
            brand: _teks(json['vehicle']['brand'], '-'),
          )
        : null;

    final driver = json['driver'] is Map<String, dynamic>
        ? NotificationDriver(
            name: _teks(json['driver']['name'], '-'),
            phone: _teks(json['driver']['phone'], '-'),
          )
        : null;

    final kdPeminjaman = _teks(json['kd_peminjaman'], '');
    final tujuan = _teks(json['destination'], '');

    return AppNotification(
      id: _teks(json['id'], ''),
      type: _parseType('${json['type'] ?? ''}'),
      title: _teks(json['title'], '-'),
      description: _teks(json['description'], ''),
      time: _teks(json['time'], '-'),
      isRead: json['isRead'] == true,
      vehicle: vehicle,
      driver: driver,
      destination: tujuan.isEmpty ? null : tujuan,
      dateRange: _teks(json['dateRange'], ''),
      createdAt: _waktu(json['created_at']),
      kdPeminjaman: kdPeminjaman.isEmpty ? null : kdPeminjaman,
    );
  }

  static NotificationType _parseType(String raw) =>
      switch (raw.trim().toLowerCase()) {
        'perjalanan_selesai' => NotificationType.perjalananSelesai,
        'perjalanan_siap' => NotificationType.perjalananSiap,
        'driver_ditugaskan' => NotificationType.driverDitugaskan,
        'penugasan_diubah' => NotificationType.penugasanDiubah,
        'penugasan_dibatalkan' => NotificationType.penugasanDibatalkan,
        'pengisian_disetujui' => NotificationType.pengisianDisetujui,
        'pengisian_ditolak' => NotificationType.pengisianDitolak,
        'pengajuan_ditolak' => NotificationType.pengajuanDitolak,
        _ => NotificationType.pengajuanDisetujui,
      };

  /// Membaca `created_at` (format MySQL) menjadi [DateTime].
  ///
  /// Nilai yang tidak bisa dibaca menghasilkan null, bukan error, supaya
  /// notifikasi lama yang field-nya tidak ada tetap bisa ditampilkan.
  static DateTime? _waktu(Object? value) {
    final teks = '$value'.trim();
    if (teks.isEmpty || teks == 'null') {
      return null;
    }

    return DateTime.tryParse(teks) ??
        DateTime.tryParse(teks.replaceFirst(' ', 'T'));
  }

  /// Nilai kosong diubah menjadi teks kosong supaya model yang tidak
  /// menerima `null` tetap aman dipakai.
  static String _teks(Object? value, String fallback) {
    final text = '$value'.trim();
    if (text.isEmpty || text == 'null') {
      return fallback;
    }
    return text;
  }
}
