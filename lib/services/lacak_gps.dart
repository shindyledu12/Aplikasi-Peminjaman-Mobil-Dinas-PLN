import 'package:geolocator/geolocator.dart';

import '../models/titik_lokasi.dart';

/// Kategori galat GPS supaya halaman bisa menampilkan pesan yang jelas
/// dan tombol yang sesuai, bukan exception mentah.
enum GalatGps {
  /// Izin lokasi ditolak user (bisa diminta lagi).
  izinDitolak,

  /// Izin ditolak permanen; user harus mengaktifkan lewat pengaturan.
  izinDitolakPermanen,

  /// Layanan lokasi perangkat sedang mati.
  layananMati,

  /// GPS tidak bisa memberi posisi dalam batas waktu.
  waktuHabis,

  /// Galat jaringan/perangkat lain yang tidak terduga.
  tidakDikenal,
}

/// Hasil satu kali pembacaan posisi GPS.
class HasilGps {
  const HasilGps.sukses(this.titik) : galat = null, pesan = null;

  const HasilGps.gagal(this.galat, this.pesan) : titik = null;

  final TitikLokasi? titik;
  final GalatGps? galat;
  final String? pesan;

  bool get sukses => titik != null;
}

/// Pembungkus geolocator: cek izin, minta izin, baca posisi sekali jalan.
///
/// Sengaja dibungkus supaya halaman tidak menyentuh package geolocator
/// langsung, dan supaya semua penanganan galat (izin ditolak, layanan
/// mati, waktu habis) berpusat di satu tempat dengan pesan Bahasa
/// Indonesia yang bisa langsung ditampilkan.
class LacakGps {
  LacakGps({
    Future<Position> Function(LocationSettings)? ambilPosisi,
    Future<LocationPermission> Function()? cekIzin,
    Future<LocationPermission> Function()? mintaIzin,
    Future<bool> Function()? layananAktif,
  }) : _ambilPosisi = ambilPosisi,
       _cekIzin = cekIzin,
       _mintaIzin = mintaIzin,
       _layananAktif = layananAktif;

  final Future<Position> Function(LocationSettings)? _ambilPosisi;
  final Future<LocationPermission> Function()? _cekIzin;
  final Future<LocationPermission> Function()? _mintaIzin;
  final Future<bool> Function()? _layananAktif;

  /// Sementara untuk pengujian: kalau diisi, [posisi] memakai hasil ini.
  static LacakGps Function()? testFactory;

  static LacakGps create() => testFactory?.call() ?? LacakGps();

  static const LocationSettings _pengaturan = LocationSettings(
    accuracy: LocationAccuracy.high,
    timeLimit: Duration(seconds: 20),
  );

  /// Memastikan izin sudah diberikan; minta kalau belum.
  ///
  /// Mengembalikan null kalau izin sudah siap, atau pesan galat kalau
  /// tidak bisa diperoleh (ditolak / permanen / layanan mati).
  Future<HasilGps?> pastikanIzin() async {
    final bool layanan = await (_layananAktif?.call() ??
        Geolocator.isLocationServiceEnabled());
    if (!layanan) {
      return const HasilGps.gagal(
        GalatGps.layananMati,
        'Layanan lokasi perangkat sedang mati. Aktifkan GPS terlebih dahulu.',
      );
    }

    LocationPermission izin = await (_cekIzin?.call() ??
        Geolocator.checkPermission());
    if (izin == LocationPermission.denied) {
      izin = await (_mintaIzin?.call() ?? Geolocator.requestPermission());
    }

    switch (izin) {
      case LocationPermission.always:
      case LocationPermission.whileInUse:
        return null;
      case LocationPermission.denied:
        return const HasilGps.gagal(
          GalatGps.izinDitolak,
          'Izin lokasi ditolak. Perjalanan tetap bisa dijalankan, tetapi '
              'posisi kendaraan tidak dapat dilacak User.',
        );
      case LocationPermission.deniedForever:
        return const HasilGps.gagal(
          GalatGps.izinDitolakPermanen,
          'Izin lokasi ditolak permanen. Aktifkan lewat Pengaturan aplikasi '
              'untuk mengaktifkan pelacakan.',
        );
      case LocationPermission.unableToDetermine:
        return const HasilGps.gagal(
          GalatGps.tidakDikenal,
          'Izin lokasi tidak bisa dipastikan. Coba lagi.',
        );
    }
  }

  /// Membaca posisi sekali jalan. Tidak melempar exception; semua galat
  /// dikembalikan sebagai [HasilGps.gagal] dengan pesan siap tampil.
  Future<HasilGps> posisi() async {
    final HasilGps? izin = await pastikanIzin();
    if (izin != null) {
      return izin;
    }

    try {
      final Position p = await (_ambilPosisi?.call(_pengaturan) ??
          Geolocator.getCurrentPosition(
            locationSettings: _pengaturan,
          ));

      // Koordinat 0,0 hampir pasti bacaan palsu (laut/validasi), bukan
      // posisi nyata kendaraan di Jawa — jangan dikirim ke server.
      if (p.latitude == 0 && p.longitude == 0) {
        return const HasilGps.gagal(
          GalatGps.tidakDikenal,
          'Posisi GPS belum tersedia. Coba lagi di tempat terbuka.',
        );
      }

      return HasilGps.sukses(
        TitikLokasi(lat: p.latitude, lng: p.longitude),
      );
    } on LocationServiceDisabledException {
      return const HasilGps.gagal(
        GalatGps.layananMati,
        'Layanan lokasi perangkat sedang mati. Aktifkan GPS terlebih dahulu.',
      );
    } on PermissionDeniedException {
      return const HasilGps.gagal(
        GalatGps.izinDitolak,
        'Izin lokasi ditolak. Perjalanan tetap bisa dijalankan, tetapi '
            'posisi kendaraan tidak dapat dilacak User.',
      );
    } catch (e) {
      return const HasilGps.gagal(
        GalatGps.waktuHabis,
        'GPS belum memberi posisi. Pastikan berada di tempat terbuka lalu '
            'coba lagi.',
      );
    }
  }
}
