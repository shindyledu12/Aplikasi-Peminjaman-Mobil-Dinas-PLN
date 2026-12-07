import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/titik_lokasi.dart';

/// Ukuran satu ubin peta dalam piksel; berlaku untuk semua zoom.
const double _ukuranUbin = 256;

/// Satu ubin peta OpenStreetMap.
///
/// Kelas ini dipindahkan dari `map_picker.dart` supaya lapisan peta rute
/// memakai alamat ubin, header, dan perlakuan saat gagal muat yang persis
/// sama dengan peta pemilih lokasi — satu sumber untuk semua tampilan peta.
///
/// Kalau unduhan gagal, ubin ditampilkan sebagai kotak polos dan
/// kegagalannya dilaporkan sekali lewat [onGagal] — bukan dilempar sebagai
/// error, supaya widget test tetap bersih dan halaman tidak rusak saat
/// jaringan mati.
class UbinPeta extends StatelessWidget {
  const UbinPeta({
    super.key,
    required this.zoom,
    required this.x,
    required this.y,
    this.onGagal,
  });

  final int zoom;
  final int x;
  final int y;
  final VoidCallback? onGagal;

  @override
  Widget build(BuildContext context) {
    return Image.network(
      'https://tile.openstreetmap.org/$zoom/$x/$y.png',
      width: 256,
      height: 256,
      fit: BoxFit.fill,
      gaplessPlayback: true,
      filterQuality: FilterQuality.none,
      headers: const <String, String>{'User-Agent': 'PLNMobile/1.0'},
      loadingBuilder: (context, child, progress) =>
          progress == null ? child : const ColoredBox(color: Color(0xFFEFF2F1)),
      errorBuilder: (context, error, stackTrace) {
        onGagal?.call();
        return const ColoredBox(color: Color(0xFFE7EBE9));
      },
    );
  }
}

/// Atribusi OpenStreetMap, wajib tampil di setiap tampilan peta yang
/// memakai ubinnya (syarat kebijakan pemakaian Nominatim/ OSM).
///
/// Sengaja kecil dan ditempel di sudut bawah supaya tidak menutupi peta;
/// [IgnorePointer] membuatnya tidak ikut menangkap ketukan yang ditujukan
/// ke isi peta di belakangnya.
class AtribusiPeta extends StatelessWidget {
  const AtribusiPeta({super.key});

  @override
  Widget build(BuildContext context) {
    return Positioned(
      right: 6,
      bottom: 2,
      child: IgnorePointer(
        child: Container(
          color: const Color(0xB3FFFFFF),
          child: const Text(
            '© OpenStreetMap contributors',
            style: TextStyle(
              fontSize: 8,
              height: 1.1,
              color: Color(0xFF455A64),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lapisan peta statis: ubin OpenStreetMap yang menutupi seluruh area,
/// tanpa geser maupun zoom — dipakai sebagai latar peta rute supaya
/// kartunya menyerupai tampilan navigasi: jalan dan bangunan asli di
/// bawah garis rute.
///
/// Pusatif [pusat] ditampilkan di tengah area; ubinnya dihitung dari
/// proyeksi Web Mercator yang sama dengan pemilih lokasi.
class PetaDasar extends StatelessWidget {
  const PetaDasar({
    super.key,
    required this.pusat,
    this.zoom = 15,
    this.onGagal,
  });

  /// Koordinat yang ditampilkan di tengah area peta.
  final TitikLokasi pusat;

  /// Skala peta; 15 kira-kira skala jalan lingkungan seperti navigasi.
  final int zoom;

  /// Dipanggil sekali kalau ubin gagal dimuat; opsional karena peta rute
  /// tetap berguna tanpa ubin (garis rute tetap terlihat).
  final VoidCallback? onGagal;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, batas) {
        final double lebar = batas.maxWidth.isFinite ? batas.maxWidth : 360;
        final double tinggi = batas.maxHeight.isFinite ? batas.maxHeight : 170;

        final Offset dunia = _pikselDunia(pusat, zoom);
        final Offset kiri = Offset(dunia.dx - lebar / 2, dunia.dy - tinggi / 2);

        final int kolom = 1 << zoom;
        final int tx0 = (kiri.dx / _ukuranUbin).floor();
        final int tx1 = ((kiri.dx + lebar) / _ukuranUbin).floor();
        final int ty0 = (kiri.dy / _ukuranUbin).floor();
        final int ty1 = ((kiri.dy + tinggi) / _ukuranUbin).floor();

        final List<Widget> ubin = <Widget>[];

        for (int ty = ty0; ty <= ty1; ty++) {
          // Di luar bidang dunia (kutub) tidak ada ubinnya.
          if (ty < 0 || ty >= kolom) {
            continue;
          }

          for (int tx = tx0; tx <= tx1; tx++) {
            // Bujur melingkar: kolom paling kanan menyambung ke paling kiri.
            final int txWrap = ((tx % kolom) + kolom) % kolom;

            ubin.add(
              Positioned(
                left: tx * _ukuranUbin - kiri.dx,
                top: ty * _ukuranUbin - kiri.dy,
                child: UbinPeta(zoom: zoom, x: txWrap, y: ty, onGagal: onGagal),
              ),
            );
          }
        }

        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            // Latar yang terlihat sementara ubin belum sampai atau gagal.
            const ColoredBox(color: Color(0xFFE5E9E8)),
            ...ubin,
            const AtribusiPeta(),
          ],
        );
      },
    );
  }
}

/// Mengubah koordinat jadi piksel dunia (Web Mercator).
///
/// Rumusnya sama dengan yang dipakai `map_picker.dart`; berdiri sendiri di
/// sini supaya lapisan peta rute tidak perlu bergantung pada state widget
/// pemilih lokasi.
Offset _pikselDunia(TitikLokasi titik, int zoom) {
  final double n = _ukuranUbin * math.pow(2, zoom).toDouble();
  final double x = (titik.lng + 180) / 360 * n;

  final double rad = titik.lat * math.pi / 180;
  final double y =
      (1 - math.log(math.tan(rad) + 1 / math.cos(rad)) / math.pi) / 2 * n;

  return Offset(x, y);
}
