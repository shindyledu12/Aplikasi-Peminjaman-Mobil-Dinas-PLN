import '../models/admin_notification.dart';
import 'api_client.dart';
import 'data_result.dart';

/// Kontrak sumber data notifikasi Admin.
abstract class AdminNotificationService {
  Future<DataResult<List<AdminNotification>>> load();

  Future<bool> markAsRead(String kdNotifikasi);

  Future<bool> markAllAsRead();
}

/// Service notifikasi Admin yang membaca `dt_notifikasi`.
class ApiAdminNotificationService implements AdminNotificationService {
  ApiAdminNotificationService({ApiClient? client, this.kdUser})
    : _client = client ?? ApiClient();

  final ApiClient _client;

  /// Kode user Admin. Default-nya `USR001`, akun Super Admin di database.
  final String? kdUser;

  /// Hanya untuk widget test: kalau diisi, [create] memakai hasil factory ini.
  static AdminNotificationService Function(String? kdUser)? testFactory;

  /// Membuat service sesuai [testFactory], atau service HTTP biasa.
  static AdminNotificationService create(String? kdUser) =>
      testFactory?.call(kdUser) ?? ApiAdminNotificationService(kdUser: kdUser);

  @override
  Future<DataResult<List<AdminNotification>>> load() async {
    try {
      final Map<String, dynamic> body = await _client.get(
        'notifikasi.php',
        query: {if (kdUser != null && kdUser!.isNotEmpty) 'kd_user': kdUser!},
      );

      final data = body['data'];
      if (data is! List) {
        return const DataResult.error('Data notifikasi tidak terbaca.');
      }

      final items = <AdminNotification>[];
      for (final item in data) {
        if (item is Map<String, dynamic>) {
          items.add(_parse(item));
        }
      }

      return items.isEmpty
          ? const DataResult.empty()
          : DataResult.success(items);
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  /// Menandai notifikasi sudah dibaca di server.
  @override
  Future<bool> markAsRead(String kdNotifikasi) async {
    try {
      final Map<String, dynamic> body = await _client.put(
        'notifikasi.php',
        body: {'kd_notifikasi': kdNotifikasi},
      );
      return body['success'] == true;
    } on ApiException {
      return false;
    }
  }

  /// Menandai semua notifikasi sudah dibaca di server.
  @override
  Future<bool> markAllAsRead() async {
    try {
      final Map<String, dynamic> body = await _client.put(
        'notifikasi.php',
        body: {'kd_user': kdUser ?? 'USR001', 'tandai_semua': true},
      );
      return body['success'] == true;
    } on ApiException {
      return false;
    }
  }

  static AdminNotification _parse(Map<String, dynamic> json) {
    final String judul = _teks(json['title'] ?? json['judul'], 'Notifikasi');
    final String pesan = _teks(json['description'] ?? json['pesan'], '');
    final String waktu = _teks(json['time'] ?? json['created_at'], '-');
    final String id = _teks(json['id'] ?? json['kd_notifikasi'] ?? json['id_notifikasi'], '');
    final String? loanId = json['loanId'] != null && '${json['loanId']}'.trim().isNotEmpty
        ? '${json['loanId']}'.trim()
        : (json['kd_peminjaman'] != null && '${json['kd_peminjaman']}'.trim().isNotEmpty
            ? '${json['kd_peminjaman']}'.trim()
            : null);

    // Format tanggal dan jam
    String tgl = waktu;
    String jam = '-';
    if (waktu.contains(' - ')) {
      final bagian = waktu.split(' - ');
      tgl = bagian[0];
      jam = bagian.length > 1 ? bagian[1] : '-';
    } else if (waktu.contains(' ')) {
      final bagian = waktu.split(' ');
      tgl = bagian[0];
      jam = bagian.sublist(1).join(' ');
    }

    final bool isRead = json['isRead'] == true ||
        json['dibaca'] == 1 ||
        json['dibaca'] == '1';

    return AdminNotification(
      id: id,
      type: _parseType('${json['type'] ?? json['tipe'] ?? ''}', judul),
      title: judul,
      description: pesan,
      date: tgl,
      time: jam,
      isRead: isRead,
      detailTitle: 'Detail Peminjaman',
      detailFields: _buildFields(json),
      showLoanButton: loanId != null && loanId.isNotEmpty,
      loanId: loanId,
    );
  }

  /// Menyusun baris informasi sesuai isi notifikasi.
  static List<AdminNotificationField> _buildFields(Map<String, dynamic> json) {
    final fields = <AdminNotificationField>[];

    final vehicle = json['vehicle'];
    if (vehicle is Map<String, dynamic>) {
      fields.add(
        AdminNotificationField('Kendaraan', _teks(vehicle['plateNumber'], '-')),
      );
    }

    final driver = json['driver'];
    if (driver is Map<String, dynamic>) {
      fields.add(AdminNotificationField('Driver', _teks(driver['name'], '-')));
    }

    fields.add(
      AdminNotificationField('Tujuan', _teks(json['destination'], '-')),
    );
    fields.add(
      AdminNotificationField(
        'Periode',
        _teks(json['dateRange'], '-'),
        isStatus: true,
      ),
    );

    return fields;
  }

  static AdminNotificationType _parseType(String raw, String judul) {
    final gabungan = '$raw $judul'.toLowerCase();

    if (gabungan.contains('tolak')) {
      return AdminNotificationType.peminjamanDitolak;
    }
    if (gabungan.contains('bbm') || gabungan.contains('isi')) {
      return AdminNotificationType.pengisianBbm;
    }
    if (gabungan.contains('selesai') || gabungan.contains('kembali')) {
      return AdminNotificationType.permintaanSelesai;
    }
    if (gabungan.contains('rawat')) {
      return AdminNotificationType.perawatanKendaraan;
    }

    return AdminNotificationType.peminjamanBaru;
  }

  /// Mengubah teks kosong menjadi teks kosong supaya model yang tidak
  /// menerima `null` tetap aman dipakai.
  static String _teks(Object? value, String fallback) {
    final text = '$value'.trim();
    if (text.isEmpty || text == 'null') {
      return fallback;
    }
    return text;
  }
}
