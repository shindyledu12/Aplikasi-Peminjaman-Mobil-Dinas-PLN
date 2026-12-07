/// Perhitungan jarak tempuh dan waktu berjalan selama perjalanan masih jalan.
///
/// Dipakai halaman perjalanan Driver. Sumbernya data di server:
/// `dt_perjalanan.tanggal_berangkat` dan `jam_berangkat` untuk waktu mulai,
/// lalu `dt_peminjaman.jarak_km` untuk panjang rute.
///
/// Aplikasi belum terhubung GPS atau sensor odometer, jadi jarak diperkirakan
/// dari waktu berjalan dengan kecepatan rata-rata kendaraan. Perkiraannya
/// berhenti di panjang rute, jadi tidak pernah melebihi rute yang
/// direncanakan.
class PerjalananLive {
  const PerjalananLive._();

  /// Kecepatan rata-rata kendaraan dinas dalam km/jam.
  static const double kecepatanRataRata = 40;

  /// Jarak tempuh sejauh ini dalam kilometer.
  ///
  /// [berangkat] adalah waktu kendaraan meninggalkan kantor. [jarakRute] adalah
  /// panjang rute yang direncanakan; kalau tidak ada, jarak dibiarkan
  /// terbuka supaya Driver tetap melihat angka yang bertambah.
  static double jarakTempuh({
    required DateTime? berangkat,
    required double? jarakRute,
    DateTime? sekarang,
  }) {
    if (berangkat == null) {
      return 0;
    }

    final DateTime waktu = sekarang ?? DateTime.now();
    final int detik = waktu.difference(berangkat).inSeconds;
    if (detik <= 0) {
      return 0;
    }

    final double kilometer = detik * kecepatanRataRata / 3600;
    if (jarakRute == null || jarakRute <= 0) {
      return kilometer;
    }

    return kilometer > jarakRute ? jarakRute : kilometer;
  }

  /// Waktu berjalan dalam format "HH:MM:SS".
  ///
  /// Kosong kalau waktu berangkat belum diketahui.
  static String durasi({required DateTime? berangkat, DateTime? sekarang}) {
    if (berangkat == null) {
      return '';
    }

    final DateTime waktu = sekarang ?? DateTime.now();
    int detik = waktu.difference(berangkat).inSeconds;
    if (detik < 0) {
      detik = 0;
    }

    final int jam = detik ~/ 3600;
    final int menit = (detik % 3600) ~/ 60;
    final int sisa = detik % 60;

    return '${jam.toString().padLeft(2, '0')}:'
        '${menit.toString().padLeft(2, '0')}:'
        '${sisa.toString().padLeft(2, '0')}';
  }

  /// Mengubah tanggal dan jam dari server menjadi waktu lokal.
  ///
  /// Server mengirim tanggal "2026-10-21" dan jam "14:26:57". Kalau salah
  /// satu kosong, hasilnya null.
  static DateTime? waktuServer(String? tanggal, String? jam) {
    final String tgl = (tanggal ?? '').trim();
    final String jamTeks = (jam ?? '').trim();

    if (tgl.isEmpty) {
      return null;
    }

    final List<String> bagianTgl = tgl.split('-');
    if (bagianTgl.length != 3) {
      return null;
    }

    final int tahun = int.tryParse(bagianTgl[0]) ?? 0;
    final int bulan = int.tryParse(bagianTgl[1]) ?? 0;
    final int hari = int.tryParse(bagianTgl[2]) ?? 0;
    if (tahun == 0 || bulan == 0 || hari == 0) {
      return null;
    }

    int jamAngka = 0;
    int menitAngka = 0;
    int detikAngka = 0;
    if (jamTeks.isNotEmpty) {
      final List<String> bagianJam = jamTeks.split(':');
      jamAngka = int.tryParse(bagianJam[0]) ?? 0;
      if (bagianJam.length > 1) {
        menitAngka = int.tryParse(bagianJam[1]) ?? 0;
      }
      if (bagianJam.length > 2) {
        detikAngka = int.tryParse(bagianJam[2]) ?? 0;
      }
    }

    return DateTime(tahun, bulan, hari, jamAngka, menitAngka, detikAngka);
  }
}
