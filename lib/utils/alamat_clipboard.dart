import '../models/titik_lokasi.dart';

/// Jenis kegagalan saat membuka tautan peta.
///
/// Dipakai supaya pesan yang ditampilkan bisa menjelaskan masalahnya:
/// jaringan mati berbeda dengan tautan yang memang tidak memuat lokasi.
enum GalatTautan {
  /// Koneksi ke tautan tidak terbentuk (jaringan mati dan semacamnya).
  jaringan,

  /// Tautan tidak merespons sampai batas waktu.
  waktuHabis,

  /// Server menjawab dengan status error (404, 500, dan sebagainya).
  layanan,

  /// Tautannya terbuka, tapi tidak memuat nama atau koordinat yang bisa
  /// dibaca — biasanya tautan pendek yang arahannya tidak berujung.
  tidakTerbaca,
}

/// Isi clipboard hasil salinan dari aplikasi peta.
class HasilClipboard {
  const HasilClipboard({this.alamat, this.tautan, this.titik, this.galat});

  /// Nama tempat atau alamat yang terbaca dari clipboard.
  final String? alamat;

  /// Tautan Google Maps yang menyertainya; isinya bisa dibuka untuk
  /// membaca nama tempat dan koordinat yang persis.
  final String? tautan;

  /// Koordinat yang terbaca langsung dari tautan, kalau ada.
  final TitikLokasi? titik;

  /// Terisi kalau tautannya gagal dibuka; menjelaskan jenis kegagalannya
  /// supaya pesan ke user bisa spesifik.
  final GalatTautan? galat;

  /// True kalau isinya sama sekali tidak bisa dipakai.
  bool get kosong => alamat == null && titik == null;
}

/// Membaca isi clipboard yang dihasilkan oleh "Bagikan → Salin" di
/// aplikasi peta.
///
/// Bentuk yang umum ditangani:
/// - alamat biasa, bisa lebih dari satu baris;
/// - nama tempat diikuti tautan (`RSUD Muntilan\nhttps://maps.app.goo.gl/x`);
/// - tautan Google Maps yang menyimpan nama tempat dan koordinatnya.
///
/// Tautan pendek (`maps.app.goo.gl`) tidak memuat apa-apa di dalamnya,
/// jadi isinya hanya bisa dibaca dengan membuka tautannya — lihat
/// `resolusiTautanPeta` di layanan peta.
HasilClipboard bacaClipboard(String teks) {
  final List<String> baris = teks
      .split('\n')
      .map((String baris) => baris.trim())
      .where((String baris) => baris.isNotEmpty)
      .toList();

  if (baris.isEmpty) {
    return const HasilClipboard();
  }

  // Semua baris yang bukan tautan dianggap alamat; baris yang terpotong
  // (hasil salinan panjang) disambung lagi jadi satu baris.
  final List<String> alamatBaris = baris
      .where((String isi) => !_adalahTautan(isi))
      .toList();

  String? alamat;
  if (alamatBaris.isNotEmpty) {
    final String digabung = alamatBaris.join(' ');
    alamat = digabung.length <= 300 ? digabung : null;
  }

  String? tautan;
  TitikLokasi? titik;
  String? nama;

  for (final String isi in baris) {
    final String? tautanMentah = seragamkanTautan(isi);
    if (tautanMentah == null || !adalahTautanPeta(tautanMentah)) {
      continue;
    }

    tautan ??= tautanMentah;
    titik ??= koordinatDariTautan(tautanMentah);
    nama ??=
        namaDariTautan(tautanMentah) ?? namaDariTautanPencarian(tautanMentah);
  }

  return HasilClipboard(alamat: alamat ?? nama, tautan: tautan, titik: titik);
}

/// Versi singkat dari [bacaClipboard]: hanya alamatnya saja.
String? alamatDariClipboard(String teks) => bacaClipboard(teks).alamat;

/// Menyeragamkan teks yang menyerupai tautan supaya bisa dibuka.
///
/// Hasil salinan dari aplikasi peta kadang kehilangan skemanya, misalnya
/// `//maps.app.goo.gl/abc` atau `maps.app.goo.gl/abc`. Keduanya
/// diseragamkan jadi `https://...` supaya tetap bisa dibaca isinya.
/// Mengembalikan `null` kalau teksnya bukan tautan.
String? seragamkanTautan(String teks) {
  final String bersih = teks.trim();
  if (bersih.isEmpty || bersih.contains(' ')) {
    return null;
  }

  if (bersih.startsWith('//')) {
    return 'https:$bersih';
  }
  if (bersih.startsWith('http://') || bersih.startsWith('https://')) {
    return bersih;
  }

  // Domain tanpa skema, misalnya `maps.app.goo.gl/abc`. TLD-nya dibatasi
  // enam huruf supaya alamat biasa seperti "jl.semarang" tidak ikut
  // dianggap tautan.
  final RegExp polaDomain = RegExp(
    r'^[\w-]+(?:\.[\w-]+)+\.[a-z]{2,6}(?:/.*)?$',
    caseSensitive: false,
  );

  return polaDomain.hasMatch(bersih) ? 'https://$bersih' : null;
}

bool _adalahTautan(String teks) => seragamkanTautan(teks) != null;

/// True kalau [teks] berupa tautan Google Maps (termasuk tautan pendek
/// hasil Bagikan di aplikasi peta).
bool adalahTautanPeta(String teks) {
  final String? tautan = seragamkanTautan(teks);
  if (tautan == null) {
    return false;
  }

  final Uri? uri = Uri.tryParse(tautan);
  if (uri == null || uri.host.isEmpty) {
    return false;
  }

  final String host = uri.host.toLowerCase();

  return host.contains('google.') || host.endsWith('goo.gl');
}

/// Mengurai [teks] jadi URI tautan peta, atau `null` kalau bukan tautan
/// peta. Skemanya diseragamkan dulu lewat [seragamkanTautan].
Uri? _uriPeta(String teks) {
  final String? tautan = seragamkanTautan(teks);
  if (tautan == null || !adalahTautanPeta(tautan)) {
    return null;
  }

  return Uri.tryParse(tautan);
}

/// Membaca nama tempat dari tautan Google Maps, misalnya
/// `https://www.google.com/maps/place/RSUD+Muntilan/@-7.58,110.28,17z`
/// menjadi `RSUD Muntilan`.
String? namaDariTautan(String teks) {
  final Uri? uri = _uriPeta(teks);
  if (uri == null) {
    return null;
  }

  final List<String> segmen = uri.pathSegments;
  final int indeks = segmen.indexOf('place');
  if (indeks < 0 || indeks + 1 >= segmen.length) {
    return null;
  }

  // Google memisahkan kata dengan tanda `+` di dalam jalur tautan.
  final String nama = segmen[indeks + 1].replaceAll('+', ' ').trim();
  if (nama.isEmpty || nama.startsWith('@')) {
    return null;
  }

  return nama.length <= 300 ? nama : null;
}

/// Membaca nama tempat dari bentuk tautan pencarian Google Maps,
/// misalnya `https://www.google.com/maps/search/?api=1&query=RSUD+Muntilan`.
///
/// Mengembalikan `null` kalau pertanyaannya berupa koordinat — kasus itu
/// lebih baik diselesaikan dengan [koordinatDariTautan].
String? namaDariTautanPencarian(String teks) {
  final Uri? uri = _uriPeta(teks);
  if (uri == null) {
    return null;
  }

  final String? kueri =
      uri.queryParameters['query'] ?? uri.queryParameters['q'];
  if (kueri == null || koordinatDariTautan(teks) != null) {
    return null;
  }

  final String nama = kueri.replaceAll('+', ' ').trim();

  return nama.length >= 3 && nama.length <= 300 ? nama : null;
}

/// Membaca koordinat dari tautan Google Maps.
///
/// Tiga bentuk yang umum dipakai Google:
/// - `.../maps/place/Nama/@-7.583,110.288,17z/...` — lintang/bujur setelah `@`;
/// - `.../data=!3m1!4b1!4m5!3m4!1s0x...!3d-7.583!4d110.288!8m2...`;
/// - `...?q=-7.583,110.288` — dipakai saat user menekan titik di peta.
TitikLokasi? koordinatDariTautan(String teks) {
  final Uri? uri = _uriPeta(teks);
  if (uri == null) {
    return null;
  }

  final String isi = uri.toString();

  final RegExp polaAt = RegExp(r'/@(-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?)');
  final Match? cocokAt = polaAt.firstMatch(isi);
  if (cocokAt != null) {
    return _titikDari(cocokAt.group(1), cocokAt.group(2));
  }

  final RegExp polaData = RegExp(r'!3d(-?\d+(?:\.\d+)?)!4d(-?\d+(?:\.\d+)?)');
  final Match? cocokData = polaData.firstMatch(isi);
  if (cocokData != null) {
    return _titikDari(cocokData.group(1), cocokData.group(2));
  }

  final RegExp polaKueri = RegExp(r'^(-?\d+(?:\.\d+)?),\s*(-?\d+(?:\.\d+)?)$');
  for (final String kunci in <String>['q', 'query', 'center']) {
    final String? nilai = uri.queryParameters[kunci]?.trim();
    if (nilai == null) {
      continue;
    }

    final Match? cocok = polaKueri.firstMatch(nilai);
    if (cocok != null) {
      return _titikDari(cocok.group(1), cocok.group(2));
    }
  }

  return null;
}

TitikLokasi? _titikDari(String? lat, String? lng) {
  final double? lintang = double.tryParse(lat ?? '');
  final double? bujur = double.tryParse(lng ?? '');

  if (lintang == null || bujur == null) {
    return null;
  }
  if (lintang.abs() > 90 || bujur.abs() > 180) {
    return null;
  }

  return TitikLokasi(lat: lintang, lng: bujur);
}
