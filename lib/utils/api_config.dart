import 'package:flutter/foundation.dart' show kIsWeb;

/// Konfigurasi alamat API backend.
///
/// Backend PHP + MySQL berjalan di server kantor dengan alamat IP `10.4.70.31`.
/// Database yang dipakai backend adalah `modin` pada server kantor.
///
/// Untuk menjalankan di perangkat lain dengan host berbeda, ganti host lewat
/// `--dart-define=API_HOST=...` saat build/run. Nilai default adalah
/// `10.4.70.31`.
class ApiConfig {
  const ApiConfig._();

  /// Host server kantor default.
  static const String host = String.fromEnvironment(
    'API_HOST',
    defaultValue: '10.4.70.31',
  );

  /// Host aktif server kantor.
  ///
  /// Di Flutter Web, otomatis mendeteksi host browser jika di-deploy ke server
  /// (misalnya `10.4.70.31`). Namun jika dibuka dari localhost saat development,
  /// tetap menggunakan [host] server kantor agar API terhubung langsung.
  /// Nilai ini juga dapat ditentukan secara manual melalui `--dart-define=API_HOST=...`.
  static String get effectiveHost {
    const configured = String.fromEnvironment('API_HOST');
    if (configured.isNotEmpty) {
      return configured;
    }
    if (kIsWeb) {
      try {
        final currentHost = Uri.base.host;
        if (currentHost.isNotEmpty &&
            currentHost != 'localhost' &&
            currentHost != '127.0.0.1') {
          return currentHost;
        }
      } catch (_) {}
    }
    return host;
  }

  /// Nama folder API di dalam `htdocs`.
  static const String basePath = '/flutterpln_api/api';

  /// Base URL API tanpa garis miring di akhir.
  /// Contoh: `http://10.4.70.31/flutterpln_api/api`
  static String get baseUrl => 'http://$effectiveHost$basePath';

  /// Folder unggahan berkas (hasil `upload.php`).
  /// Contoh: `http://10.4.70.31/flutterpln_api/uploads`
  static String get uploadsUrl => 'http://$effectiveHost/flutterpln_api/uploads';

  /// Root web panel admin (`modin`), tempat foto kendaraan disimpan.
  ///
  /// Admin mengelola kendaraan lewat panel web `modin`. Panel itu menyimpan
  /// berkas fotonya di `modin/asset/images/kendaraan/` lalu menulis kolom
  /// `dt_kendaraan.foto` sebagai jalur relatif terhadap root aplikasinya,
  /// misalnya `asset/images/kendaraan/x.jpg` — bukan alamat yang bisa
  /// langsung dipakai aplikasi.
  static const String adminPanelPath = '/modin';

  /// URL web panel admin Modin (pengelolaan perizinan & kendaraan di web).
  static String get adminPanelUrl => 'http://$effectiveHost$adminPanelPath';

  /// Alamat lengkap foto kendaraan dari kolom `dt_kendaraan.foto`.
  ///
  /// Backend menyimpan isi kolom ini apa adanya, jadi nilainya bisa berupa
  /// URL penuh (`http://...`), jalur relatif milik panel admin (misalnya
  /// `asset/images/kendaraan/x.jpg`), atau sekadar nama berkas. Aplikasi
  /// memerlukan URL penuh untuk memuatnya lewat `Image.network` — dan itu
  /// juga satu-satunya cara gambar bisa tampil di web, di mana `Image.file`
  /// tidak tersedia.
  ///
  /// Berkas yang tidak ada di server tetap menghasilkan URL (yang nantinya
  /// gagal dimuat dan jatuh ke ikon cadangan), bukan galat.
  static String urlFotoKendaraan(String foto) {
    final String nilai = foto.trim();
    if (nilai.isEmpty) {
      return '';
    }

    if (nilai.startsWith('http://') || nilai.startsWith('https://')) {
      return nilai;
    }

    // Jalur mutlak dari root server, misalnya `/flutterpln_api/uploads/x.jpg`.
    if (nilai.startsWith('/')) {
      return 'http://$effectiveHost$nilai';
    }

    // Nama berkas tanpa folder: milik unggahan aplikasi sendiri.
    if (!nilai.contains('/')) {
      return '$uploadsUrl/$nilai';
    }

    // Jalur relatif milik panel admin, misalnya `asset/images/kendaraan/x.jpg`
    // harus dibuka lewat root panel admin (`/modin`), bukan root server.
    if (nilai.startsWith('asset/')) {
      return 'http://$effectiveHost$adminPanelPath/$nilai';
    }

    // Jalur relatif root server, misalnya `uploads/x.jpg`.
    return 'http://$effectiveHost/$nilai';
  }

  /// Alamat lengkap foto bukti unggahan (struk BBM, indikator, bukti profil).
  static String urlFotoUpload(String foto) {
    final String nilai = foto.trim();
    if (nilai.isEmpty || nilai == '-' || nilai == 'null') {
      return '';
    }

    if (nilai.startsWith('http://') || nilai.startsWith('https://')) {
      final uri = Uri.tryParse(nilai);
      if (uri != null) {
        final namaBerkas = uri.pathSegments.isNotEmpty ? uri.pathSegments.last : '';
        if (namaBerkas.isNotEmpty) {
          return '$uploadsUrl/$namaBerkas';
        }
      }
      return nilai;
    }

    final namaBerkas = nilai.split('/').last.split('\\').last;
    return '$uploadsUrl/$namaBerkas';
  }

  /// Alamat lengkap foto profil pengguna dari kolom `dt_user.foto`.
  static String urlFotoProfil(String foto) {
    final String nilai = foto.trim();
    if (nilai.isEmpty || nilai == '-' || nilai == 'null') {
      return '';
    }
    if (nilai.startsWith('http://') || nilai.startsWith('https://')) {
      final uri = Uri.tryParse(nilai);
      if (uri != null && uri.path.contains('/flutterpln-main/server/uploads/')) {
        final namaBerkas = uri.pathSegments.isNotEmpty ? uri.pathSegments.last : '';
        if (namaBerkas.isNotEmpty) {
          return '$uploadsUrl/$namaBerkas';
        }
      }
      return nilai;
    }
    if (nilai.startsWith('asset/')) {
      return 'http://$effectiveHost$adminPanelPath/$nilai';
    }
    final namaBerkas = nilai.split('/').last.split('\\').last;
    return '$uploadsUrl/$namaBerkas';
  }

  /// Batas waktu menunggu jawaban server.
  static const Duration timeout = Duration(seconds: 15);
}
