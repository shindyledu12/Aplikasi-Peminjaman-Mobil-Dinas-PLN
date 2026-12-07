import 'package:url_launcher/url_launcher.dart';

/// Membuka aplikasi peta (Google Maps) untuk alamat [query].
///
/// Alamat kosong cukup membuka aplikasi peta, sedangkan alamat terisi langsung
/// membuka hasil pencariannya. Kalau aplikasi peta tidak tersedia di perangkat,
/// tautan akan jatuh ke browser dan fungsi ini mengembalikan `false`.
Future<bool> openMapSearch(String query) async {
  final String teks = query.trim();

  final Uri uri = teks.isEmpty
      ? Uri.parse('https://www.google.com/maps')
      : Uri.https('www.google.com', '/maps/search/', <String, dynamic>{
          'api': '1',
          'query': teks,
        });

  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

/// Membuka Google Maps untuk rute berkendara menuju [tujuan].
///
/// Titik awalnya sengaja tidak ditentukan supaya Google Maps memakai
/// lokasi perangkat yang sedang dipakai — persis seperti saat kita
/// mengetik tujuan langsung di aplikasi peta. [tujuan] boleh berupa nama
/// tempat atau alamat lengkap; Google Maps yang menerjemahkannya.
///
/// Mengembalikan `false` kalau aplikasi peta tidak tersedia di perangkat
/// (tautan jatuh ke browser pun tetap `false` bila launch gagal).
Future<bool> openMapDirections(String tujuan) async {
  final String teks = tujuan.trim();

  final Uri uri = Uri.https('www.google.com', '/maps/dir/', <String, dynamic>{
    'api': '1',
    if (teks.isNotEmpty) 'destination': teks,
    'travelmode': 'driving',
  });

  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
