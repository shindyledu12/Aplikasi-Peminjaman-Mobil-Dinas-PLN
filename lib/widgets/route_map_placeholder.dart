import 'package:flutter/material.dart';

/// Peta rute statis tanpa animasi kendaraan.
///
/// Latar peta digambar terpisah (lihat `peta_dasar.dart`); widget ini
/// hanya memasang garis rute, penanda, dan kendaraan di atasnya.
class RouteMapPlaceholder extends StatelessWidget {
  const RouteMapPlaceholder({super.key, this.height = 170});

  final double height;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: const ColoredBox(
          color: Color(0xFFE5E9E8),
          child: CustomPaint(painter: RouteMapPainter()),
        ),
      ),
    );
  }
}

/// Pelukis rute: garis biru dengan lapisan putih di bawahnya, penanda
/// asal/ tujuan, dan kendaraan yang bergerak — dipasang di atas peta
/// sungguhan supaya tampilannya menyerupai navigasi Google Maps.
///
/// [posisi] mengatur letak kendaraan di sepanjang rute (0 = asal, 1 =
/// tujuan). Null berarti kendaraan tidak digambar, dipakai peta statis.
class RouteMapPainter extends CustomPainter {
  const RouteMapPainter({this.posisi});

  final double? posisi;

  /// Titik-titik rute dalam pecahan lebar/tinggi, dipakai menghitung
  /// letak kendaraan pada [posisi].
  static const List<Offset> _titikRute = [
    Offset(0.15, 0.78),
    Offset(0.42, 0.55),
    Offset(0.64, 0.35),
    Offset(0.86, 0.2),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    // Latar (ubin peta) sudah digambar oleh lapisan di bawahnya; yang
    // dipasang di sini hanya rute, penanda, dan kendaraan — jangan sampai
    // menutupi peta yang asli.
    final Path rute = Path()
      ..moveTo(size.width * 0.15, size.height * 0.78)
      ..lineTo(size.width * 0.42, size.height * 0.55)
      ..lineTo(size.width * 0.64, size.height * 0.35)
      ..lineTo(size.width * 0.86, size.height * 0.2);

    // Lapisan putih di bawah garis biru ("casing") supaya rute tetap
    // terbaca di atas peta yang ramai, persis seperti rute di aplikasi peta.
    canvas.drawPath(
      rute,
      Paint()
        ..color = const Color(0xE6FFFFFF)
        ..strokeWidth = 7
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    canvas.drawPath(
      rute,
      Paint()
        ..color = const Color(0xFF0B75D1)
        ..strokeWidth = 4
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // Penanda asal (biru) dan tujuan (hijau).
    final markerPaint = Paint()..color = const Color(0xFF0B75D1);
    final start = Offset(size.width * 0.15, size.height * 0.78);
    final end = Offset(size.width * 0.86, size.height * 0.2);
    canvas.drawCircle(start, 7, markerPaint);
    canvas.drawCircle(end, 7, Paint()..color = const Color(0xFF35A744));
    canvas.drawCircle(start, 3, Paint()..color = Colors.white);
    canvas.drawCircle(end, 3, Paint()..color = Colors.white);

    final double? titik = posisi;
    if (titik != null) {
      _gambarKendaraan(canvas, size, titik.clamp(0.0, 1.0).toDouble());
    }
  }

  /// Menggambar kendaraan pada pecahan [jarak] sepanjang rute.
  void _gambarKendaraan(Canvas canvas, Size size, double jarak) {
    final Offset letak = _titikPadaRute(size, jarak);

    final Rect kotak = Rect.fromCenter(center: letak, width: 24, height: 24);
    canvas.drawRRect(
      RRect.fromRectAndRadius(kotak, const Radius.circular(7)),
      Paint()..color = const Color(0xFF0B75D1),
    );

    final TextPainter ikon = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(Icons.directions_car.codePoint),
        style: TextStyle(
          fontSize: 15,
          height: 1,
          fontFamily: Icons.directions_car.fontFamily,
          package: Icons.directions_car.fontPackage,
          color: Colors.white,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    ikon.paint(canvas, letak - Offset(ikon.width / 2, ikon.height / 2));
  }

  /// Posisi kendaraan pada pecahan [jarak] (0..1) sepanjang rute.
  ///
  /// Tiap segmen rute ditempuh sesuai panjangnya, jadi kendaraan bergerak
  /// dengan langkah yang merata dari asal sampai tujuan.
  static Offset _titikPadaRute(Size size, double jarak) {
    final List<Offset> titik = [
      for (final Offset t in _titikRute)
        Offset(t.dx * size.width, t.dy * size.height),
    ];

    double total = 0;
    for (var i = 0; i < titik.length - 1; i++) {
      total += (titik[i + 1] - titik[i]).distance;
    }

    if (total == 0) {
      return titik.first;
    }

    double sisa = jarak * total;
    for (var i = 0; i < titik.length - 1; i++) {
      final Offset a = titik[i];
      final Offset b = titik[i + 1];
      final double panjang = (b - a).distance;

      if (sisa <= panjang) {
        return Offset.lerp(a, b, panjang == 0 ? 0 : sisa / panjang) ?? b;
      }
      sisa -= panjang;
    }

    return titik.last;
  }

  @override
  bool shouldRepaint(covariant RouteMapPainter oldDelegate) =>
      oldDelegate.posisi != posisi;
}
