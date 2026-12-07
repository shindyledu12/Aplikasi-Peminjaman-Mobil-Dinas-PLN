import 'lingkungan.dart';

/// Pengaturan jadwal pelacakan kendaraan.
///
/// Semua interval ada di satu tempat supaya mudah disesuaikan tanpa
/// menyentuh halaman:
///
/// * [intervalKirim] — seberapa sering Driver mengirim posisi GPS ke
///   server selama perjalanan berjalan.
/// * [intervalPantau] — seberapa sering halaman User/Driver memuat ulang
///   posisi kendaraan dari server.
/// * [ambangBasiDetik] — kalau posisi terakhir lebih tua dari ini, peta
///   menandai "posisi mungkin sudah tidak aktual" (mis. sinyal Driver
///   hilang).
class PelacakanKonfig {
  const PelacakanKonfig._();

  /// Pengiriman posisi dari Driver ke server.
  static const Duration intervalKirim = Duration(seconds: 10);

  /// Pemantauan posisi dari halaman User (dan peta Driver).
  static const Duration intervalPantau = Duration(seconds: 10);

  /// Batas usia data posisi sebelum dianggap tidak lagi aktual.
  static const int ambangBasiDetik = 60;

  /// Uji bisa memaksa peta nyata (flutter_map) menyala atau mati; null
  /// berarti menyesuaikan lingkungan.
  ///
  /// Widget test mematikan peta secara otomatis: ubin jaringan tidak
  /// tersedia di test, dan pemantauan berkala akan meninggalkan timer yang
  /// belum selesai di akhir test.
  static bool? paksaPeta;

  /// Sama seperti [paksaPeta], tetapi khusus untuk loop pengiriman GPS
  /// di halaman Driver.
  static bool? paksaKirim;

  /// True kalau peta nyata (flutter_map + jaringan) boleh dipakai.
  static bool get petaDiizinkan => paksaPeta ?? !dalamWidgetTest;

  /// True kalau loop kirim posisi GPS boleh berjalan.
  static bool get kirimDiizinkan => paksaKirim ?? !dalamWidgetTest;
}
