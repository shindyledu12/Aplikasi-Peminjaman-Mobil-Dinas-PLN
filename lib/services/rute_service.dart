import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/titik_lokasi.dart';

/// Hasil permintaan rute jalan dari OSRM.
enum StatusRute { sukses, tidakAdaRute, gagalJaringan }

class HasilRute {
  const HasilRute.sukses(this.jalur)
    : status = StatusRute.sukses,
      pesan = null;

  const HasilRute.tidakAdaRute(this.pesan)
    : status = StatusRute.tidakAdaRute,
      jalur = const [];

  const HasilRute.gagalJaringan(this.pesan)
    : status = StatusRute.gagalJaringan,
      jalur = const [];

  final StatusRute status;
  final List<TitikLokasi> jalur;
  final String? pesan;

  bool get sukses => status == StatusRute.sukses;
}

/// Klien rute jalan OSRM (Open Source Routing Machine).
///
/// Layanan demo OSRM gratis dan tanpa API key, tapi juga tanpa jaminan
/// uptime atau kuota — karena itu:
///   1. Hasilnya di-cache per pasangan titik (rute tidak berubah selama
///      satu perjalanan), jadi permintaan tidak diulang tiap update GPS.
///   2. Kegagalan tidak pernah digambar sebagai garis lurus palsu; caller
///      menerima status khusus lalu menampilkan pesan + marker biasa.
///
/// Atribusi: routing data © OpenStreetMap contributors (ODbL).
class RuteService {
  RuteService({http.Client? client, this.host = 'router.project-osrm.org'})
    : _client = client ?? http.Client();

  final http.Client _client;

  /// Host OSRM. Bisa diganti ke server sendiri tanpa ubah kode lain.
  final String host;

  /// Cache statis: "lat1,lng1|lat2,lng2" -> hasil.
  ///
  /// Dipakai lintas-instance karena rute satu peminjaman tidak berubah.
  static final Map<String, HasilRute> _cache = {};

  /// Hanya untuk pengujian.
  static void bersihkanCache() => _cache.clear();

  /// Hanya untuk widget test: kalau diisi, [ambil] memakai hasil factory ini.
  static Future<HasilRute> Function(TitikLokasi, TitikLokasi)? testFactory;

  String _kunci(TitikLokasi a, TitikLokasi b) =>
      '${a.lat},${a.lng}|${b.lat},${b.lng}';

  /// Meminta rute jalan mengikuti jalan yang tersedia antara [asal] dan
  /// [tujuan]. Urutan koordinat OSRM: `lng,lat`.
  Future<HasilRute> ambil(TitikLokasi asal, TitikLokasi tujuan) async {
    final String kunci = _kunci(asal, tujuan);
    final HasilRute? tersimpan = _cache[kunci];
    if (tersimpan != null) {
      return tersimpan;
    }
    if (testFactory != null) {
      return testFactory!(asal, tujuan);
    }

    final Uri uri = Uri.https(host, '/route/v1/driving/${asal.lng},${asal.lat};${tujuan.lng},${tujuan.lat}', {
      'overview': 'full',
      'geometries': 'geojson',
      'alternatives': 'false',
    });

    try {
      final http.Response res = await _client.get(
        uri,
        headers: {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 15));

      if (res.statusCode != 200) {
        return const HasilRute.gagalJaringan(
          'Layanan rute sedang tidak tersedia.',
        );
      }

      final dynamic json = jsonDecode(utf8.decode(res.bodyBytes));
      final String kode = json is Map ? '${json['code']}' : '';
      final dynamic routes = json is Map ? json['routes'] : null;

      if (kode != 'Ok' || routes is! List || routes.isEmpty) {
        return const HasilRute.tidakAdaRute(
          'Tidak ada rute jalan antara titik jemput dan tujuan.',
        );
      }

      final dynamic geometry = routes[0] is Map
          ? routes[0]['geometry']
          : null;
      final dynamic coords = geometry is Map ? geometry['coordinates'] : null;

      if (coords is! List || coords.isEmpty) {
        return const HasilRute.tidakAdaRute(
          'Rute jalan tidak dapat digambar dari layanan rute.',
        );
      }

      final List<TitikLokasi> jalur = [];
      for (final dynamic titik in coords) {
        if (titik is List && titik.length >= 2 && titik[0] is num && titik[1] is num) {
          // OSRM mengirim [lng, lat]; model kita lat dulu.
          jalur.add(
            TitikLokasi(lat: (titik[1] as num).toDouble(), lng: (titik[0] as num).toDouble()),
          );
        }
      }

      if (jalur.isEmpty) {
        return const HasilRute.tidakAdaRute(
          'Rute jalan tidak dapat digambar dari layanan rute.',
        );
      }

      final HasilRute hasil = HasilRute.sukses(jalur);
      _cache[kunci] = hasil;
      return hasil;
    } catch (e) {
      // Termasuk waktu habis: jangan pernah menggambar garis lurus palsu.
      return const HasilRute.gagalJaringan(
        'Gagal mengambil rute jalan. Periksa koneksi internet.',
      );
    }
  }
}
