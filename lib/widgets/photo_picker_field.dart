import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../utils/constants.dart';

/// Area unggah foto dengan preview.
///
/// Preview memakai byte berkas, bukan `Image.file`. Alasannya: `Image.file`
/// tidak didukung di Flutter Web, dan aplikasi ini dijalankan di web juga.
/// Dengan `Image.memory`, satu komponen yang sama bisa dipakai di HP maupun
/// web tanpa perlu bercabang per platform.
///
/// [garisPutus] menggambar tepi putus-putus seperti area "Upload foto" pada
/// desain Driver. Flutter tidak punya garis putus bawaan, jadi tepinya
/// digambar sendiri.
class PhotoPickerField extends StatelessWidget {
  const PhotoPickerField({
    super.key,
    required this.onTap,
    this.file,
    this.placeholderIcon = Icons.add_a_photo_outlined,
    this.placeholderTitle = 'Ketuk untuk mengambil atau memilih foto',
    this.placeholderSubtitle = '',
    this.tinggi = 150,
    this.garisPutus = false,
  });

  /// Foto yang dipilih. Null berarti belum ada foto.
  final XFile? file;

  final VoidCallback onTap;
  final IconData placeholderIcon;

  /// Judul di bawah ikon saat belum ada foto.
  final String placeholderTitle;

  /// Keterangan kecil di bawah judul saat belum ada foto.
  final String placeholderSubtitle;

  final double tinggi;

  /// True kalau tepi area digambar putus-putus.
  final bool garisPutus;

  bool get _punyaFoto => file != null;

  @override
  Widget build(BuildContext context) {
    if (garisPutus) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.medium),
        child: CustomPaint(
          painter: _GarisPutusPainter(
            warna: _punyaFoto ? AppColors.primary : const Color(0xFFBFC7CE),
          ),
          child: Container(
            height: tinggi,
            width: double.infinity,
            decoration: BoxDecoration(
              color: _punyaFoto ? Colors.transparent : Colors.white,
              borderRadius: BorderRadius.circular(AppRadius.medium),
            ),
            clipBehavior: Clip.antiAlias,
            child: _isi(),
          ),
        ),
      );
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.medium),
      child: Container(
        height: tinggi,
        width: double.infinity,
        decoration: BoxDecoration(
          color: AppColors.primarySoft,
          borderRadius: BorderRadius.circular(AppRadius.medium),
          border: Border.all(
            color: _punyaFoto ? AppColors.primary : AppColors.border,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: _isi(),
      ),
    );
  }

  Widget _isi() {
    if (!_punyaFoto) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(placeholderIcon, size: 26, color: AppColors.primary),
          const SizedBox(height: AppSpacing.md),
          Text(
            placeholderTitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.primary,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (placeholderSubtitle.isNotEmpty) ...<Widget>[
            const SizedBox(height: 3),
            Text(
              placeholderSubtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 8.5,
                height: 1.3,
              ),
            ),
          ],
        ],
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        _PreviewFoto(file: file!),
        Positioned(
          right: AppSpacing.sm,
          bottom: AppSpacing.sm,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(Icons.edit_rounded, size: 10, color: Colors.white),
                SizedBox(width: 4),
                Text(
                  'Ganti',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 7.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Menggambar tepi putus-putus untuk area unggah foto.
class _GarisPutusPainter extends CustomPainter {
  const _GarisPutusPainter({required this.warna});

  final Color warna;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = warna
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final Path path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(AppRadius.medium),
        ),
      );

    // Panjang tiap ruas garis dan celahnya.
    const double ruas = 6;
    const double celah = 4;

    // Menggambar satu-satu ruas memakai metrik path.
    for (final ui.PathMetric metric in path.computeMetrics()) {
      double awal = 0;
      while (awal < metric.length) {
        final double akhir = (awal + ruas).clamp(0, metric.length);
        canvas.drawPath(metric.extractPath(awal, akhir), paint);
        awal = akhir + celah;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GarisPutusPainter lama) => lama.warna != warna;
}

/// Preview foto dari byte berkas.
///
/// Byte-nya dibaca satu kali lalu dipakai ulang, supaya tidak membaca ulang
/// berkas setiap kali widget dibangun ulang.
class _PreviewFoto extends StatefulWidget {
  const _PreviewFoto({required this.file});

  final XFile file;

  @override
  State<_PreviewFoto> createState() => _PreviewFotoState();
}

class _PreviewFotoState extends State<_PreviewFoto> {
  late Future<List<int>> _byte;

  @override
  void initState() {
    super.initState();
    _byte = widget.file.readAsBytes();
  }

  @override
  void didUpdateWidget(covariant _PreviewFoto lama) {
    super.didUpdateWidget(lama);
    if (lama.file.path != widget.file.path) {
      _byte = widget.file.readAsBytes();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<int>>(
      future: _byte,
      builder: (BuildContext context, AsyncSnapshot<List<int>> snapshot) {
        final List<int>? data = snapshot.data;
        if (data == null) {
          return const Center(
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }

        return Image.memory(
          Uint8List.fromList(data),
          fit: BoxFit.cover,
          gaplessPlayback: true,
        );
      },
    );
  }
}
