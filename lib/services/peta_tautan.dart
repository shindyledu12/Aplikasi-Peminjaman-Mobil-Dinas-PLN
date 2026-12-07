import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../utils/alamat_clipboard.dart';

/// Pembukaan tautan Google Maps versi uji.
typedef ResolusiTautan = Future<HasilClipboard> Function(String tautan);

/// Pembukaan tautan Google Maps versi uji.
///
/// Widget test mengganti ini supaya alur "Bagikan → Salin → kembali ke
/// aplikasi" bisa diuji tanpa jaringan. `null` berarti memakai
/// [resolusiTautanPeta] yang sungguhan.
@visibleForTesting
ResolusiTautan? resolusiTautanUntukUji;

/// Nama aplikasi yang dilaporkan ke layanan peta.
const String _userAgent = 'PLNMobile/1.0 (flutter)';

/// Jumlah maksimal arahan tautan pendek yang diikuti.
const int _maksimalArahan = 4;

/// Membuka tautan Google Maps untuk membaca nama tempat dan koordinatnya.
///
/// Saat user menekan sebuah titik di peta lalu memilih "Bagikan → Salin",
/// yang masuk ke clipboard biasanya hanya tautan pendek
/// (`https://maps.app.goo.gl/...`) yang tidak memuat apa-apa di dalamnya.
/// Tautannya harus dibuka dulu sampai berhenti di alamat penuh yang
/// menyimpan nama tempat dan koordinatnya.
///
/// Isi halaman tidak dibutuhkan, jadi yang diikuti hanya arahannya —
/// sehingga tidak ada halaman peta yang diunduh. Kalau tautannya sudah
/// lengkap (langsung memuat koordinat), tidak ada jaringan yang dipakai.
Future<HasilClipboard> resolusiTautanPeta(
  String tautan, {
  http.Client? klien,
}) async {
  final ResolusiTautan? uji = resolusiTautanUntukUji;
  if (uji != null) {
    return uji(tautan);
  }

  final Uri? awal = Uri.tryParse(tautan.trim());
  if (awal == null || awal.host.isEmpty || !adalahTautanPeta(tautan)) {
    return const HasilClipboard(galat: GalatTautan.tidakTerbaca);
  }

  final http.Client dipakai = klien ?? http.Client();

  try {
    Uri sekarang = awal;

    for (int langkah = 0; langkah < _maksimalArahan; langkah++) {
      final HasilClipboard hasil = bacaClipboard(sekarang.toString());
      if (!hasil.kosong) {
        return hasil;
      }

      final http.Request permintaan = http.Request('GET', sekarang)
        ..followRedirects = false
        ..headers['User-Agent'] = _userAgent;

      final http.StreamedResponse aliran = await dipakai
          .send(permintaan)
          .timeout(const Duration(seconds: 8));

      // Isi halaman tidak dipakai; yang dibutuhkan cuma arahannya.
      unawaited(aliran.stream.listen(null).cancel());

      if (aliran.statusCode >= 400) {
        return const HasilClipboard(galat: GalatTautan.layanan);
      }

      if (aliran.statusCode < 300) {
        // Halaman terbuka tapi tidak ada arahan lagi. Isinya butuh
        // JavaScript untuk menampilkan koordinat, jadi tidak terbaca di sini.
        return const HasilClipboard(galat: GalatTautan.tidakTerbaca);
      }

      final String? lokasi = aliran.headers['location'];
      final Uri? tujuan = lokasi == null ? null : sekarang.resolve(lokasi);
      if (tujuan == null) {
        return const HasilClipboard(galat: GalatTautan.tidakTerbaca);
      }

      sekarang = tujuan;
    }

    return const HasilClipboard(galat: GalatTautan.tidakTerbaca);
  } on TimeoutException {
    return const HasilClipboard(galat: GalatTautan.waktuHabis);
  } catch (_) {
    // SocketException, ClientException, dan semacamnya: umumnya jaringan.
    return const HasilClipboard(galat: GalatTautan.jaringan);
  } finally {
    if (klien == null) {
      dipakai.close();
    }
  }
}
