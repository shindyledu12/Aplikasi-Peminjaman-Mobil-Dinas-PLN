import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/titik_lokasi.dart';
import 'peta_dasar.dart';

/// Peta OpenStreetMap yang bisa diketuk untuk memilih titik lokasi.
///
/// Ubin (tile) peta digambar sendiri supaya tidak butuh API key seperti
/// Google Maps. User bisa menyeret untuk menggeser peta, memperbesar atau
/// memperkecil, lalu mengetuk titik yang diinginkan — titik terpilih
/// dikirim lewat [onPicked], sehingga alamatnya bisa langsung terisi dan
/// tersimpan tanpa perlu salin-menyalin dari aplikasi peta lain.
class PetaPemilihLokasi extends StatefulWidget {
  const PetaPemilihLokasi({
    super.key,
    required this.titikAwal,
    this.onPicked,
    this.onMemuatGagal,
    this.height = 200,
  });

  /// Titik yang sedang dipilih; null berarti belum ada.
  final TitikLokasi? titikAwal;

  /// Dipanggil tiap kali user mengetuk peta.
  final ValueChanged<TitikLokasi>? onPicked;

  /// Dipanggil sekali kalau gambar peta gagal dimuat, supaya halaman
  /// induk bisa menawarkan "Buka di Peta" sebagai jalan keluar.
  final VoidCallback? onMemuatGagal;

  final double height;

  @override
  State<PetaPemilihLokasi> createState() => _PetaPemilihLokasiState();
}

class _PetaPemilihLokasiState extends State<PetaPemilihLokasi> {
  /// Ukuran satu ubin peta dalam piksel, berlaku untuk semua zoom.
  static const double _ukuranUbin = 256;

  /// Ruang cadangan di sekeliling layar peta supaya peta bisa digeser
  /// sedikit tanpa perlu mengunduh ubin baru di tengah seretan.
  static const double _cadangan = 220;

  /// Pusat peta; berpindah setiap kali seretan selesai.
  TitikLokasi _pusat = TitikLokasi.lokasiAwal;

  /// Zoom ubin; 15 kira-kira skala jalan lingkungan.
  int _zoom = 15;

  /// Titik yang sedang dipilih user.
  TitikLokasi? _penanda;

  /// Geseran jari yang sedang berjalan; dikembalikan ke nol setelah
  /// seretan selesai dan pusat peta dipindahkan ke posisi baru.
  Offset _geser = Offset.zero;

  /// True setelah gambar peta gagal dimuat, ditampilkan sebagai pesan
  /// supaya user tahu harus memakai "Buka di Peta".
  bool _petaGagal = false;

  @override
  void initState() {
    super.initState();

    _penanda = widget.titikAwal;
    final TitikLokasi? awal = widget.titikAwal;
    if (awal != null) {
      _pusat = awal;
    }
  }

  @override
  void didUpdateWidget(covariant PetaPemilihLokasi lama) {
    super.didUpdateWidget(lama);

    final TitikLokasi? baru = widget.titikAwal;

    if (baru == null) {
      // Kolom alamat dikosongkan, titik ikut dihapus.
      if (_penanda != null) {
        setState(() => _penanda = null);
      }
      return;
    }

    // Titik datang dari luar (hasil pencarian alamat yang diketik atau
    // ditempel dari clipboard); pusat peta ikut berpindah supaya titiknya
    // terlihat. Titik dari ketukan di peta sendiri sudah sama dengan
    // [_penanda], jadi peta tidak berpindah sendiri.
    if (baru != _penanda) {
      setState(() {
        _penanda = baru;
        _pusat = baru;
        _geser = Offset.zero;
      });
    }
  }

  /// Skala dunia dalam piksel pada [zoom]; 256 piksel per ubin.
  double _skala(int zoom) => _ukuranUbin * math.pow(2, zoom).toDouble();

  /// Mengubah koordinat jadi piksel dunia (Web Mercator).
  Offset _pikselDunia(TitikLokasi titik, int zoom) {
    final double n = _skala(zoom);
    final double x = (titik.lng + 180) / 360 * n;

    final double rad = titik.lat * math.pi / 180;
    final double y =
        (1 - math.log(math.tan(rad) + 1 / math.cos(rad)) / math.pi) / 2 * n;

    return Offset(x, y);
  }

  /// Kebalikan dari [_pikselDunia]: piksel dunia jadi koordinat.
  TitikLokasi _koordinat(Offset piksel, int zoom) {
    final double n = _skala(zoom);

    final double lng = piksel.dx / n * 360 - 180;
    final double sisa = math.pi - 2 * math.pi * piksel.dy / n;
    final double lat =
        180 / math.pi * math.atan(0.5 * (math.exp(sisa) - math.exp(-sisa)));

    return TitikLokasi(lat: lat, lng: lng);
  }

  /// Menandai bahwa ubin gagal dimuat.
  ///
  /// Dipanggil dari dalam builder gambar, jadi pembangunan ulang tidak
  /// boleh langsung dilakukan — ditunda ke frame berikutnya.
  void _catatGagal() {
    if (_petaGagal) {
      return;
    }
    _petaGagal = true;
    widget.onMemuatGagal?.call();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  /// Menjaga geseran tetap di dalam ruang cadangan ubin.
  Offset _batasi(Offset nilai) {
    final double maks = _cadangan - 60;
    return Offset(
      nilai.dx.clamp(-maks, maks).toDouble(),
      nilai.dy.clamp(-maks, maks).toDouble(),
    );
  }

  /// Menyelesaikan seretan: pusat peta dipindahkan ke yang sedang terlihat.
  void _selesaikanGeser() {
    if (_geser == Offset.zero) {
      return;
    }

    final Offset dunia = _pikselDunia(_pusat, _zoom);
    setState(() {
      _pusat = _koordinat(dunia - _geser, _zoom);
      _geser = Offset.zero;
    });
  }

  /// Mengubah zoom sambil tetap menjaga pusat tampilan.
  void _ubahZoom(int selisih) {
    final int baru = (_zoom + selisih).clamp(3, 19).toInt();
    if (baru == _zoom) {
      return;
    }

    setState(() {
      _zoom = baru;
      _geser = Offset.zero;
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, batas) {
        final double lebar = batas.maxWidth.isFinite ? batas.maxWidth : 360;
        final double tinggi = widget.height;
        final Size ukuran = Size(lebar, tinggi);

        return ClipRect(
          child: SizedBox(
            width: lebar,
            height: tinggi,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _peta(ukuran),
                _tombolZoom(),
                if (_petaGagal) _pesanGagal(),
                const AtribusiPeta(),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Susunan ubin peta, penanda titik terpilih, dan gestur ketuk/seret.
  Widget _peta(Size ukuran) {
    final Offset duniaPusat = _pikselDunia(_pusat, _zoom);
    final double lebarKonten = ukuran.width + _cadangan * 2;
    final double tinggiKonten = ukuran.height + _cadangan * 2;
    final Offset awal = Offset(
      duniaPusat.dx - lebarKonten / 2,
      duniaPusat.dy - tinggiKonten / 2,
    );

    final int kolom = 1 << _zoom;
    final int tx0 = (awal.dx / _ukuranUbin).floor();
    final int tx1 = ((awal.dx + lebarKonten) / _ukuranUbin).floor();
    final int ty0 = (awal.dy / _ukuranUbin).floor();
    final int ty1 = ((awal.dy + tinggiKonten) / _ukuranUbin).floor();

    final List<Widget> anak = <Widget>[];

    for (int ty = ty0; ty <= ty1; ty++) {
      if (ty < 0 || ty >= kolom) {
        continue;
      }

      for (int tx = tx0; tx <= tx1; tx++) {
        // Bujur melingkar: kolom paling kanan menyambung ke paling kiri.
        final int txWrap = ((tx % kolom) + kolom) % kolom;

        anak.add(
          Positioned(
            left: tx * _ukuranUbin - awal.dx,
            top: ty * _ukuranUbin - awal.dy,
            child: UbinPeta(
              zoom: _zoom,
              x: txWrap,
              y: ty,
              onGagal: _catatGagal,
            ),
          ),
        );
      }
    }

    final TitikLokasi? pilih = _penanda;
    if (pilih != null) {
      final Offset letak = _pikselDunia(pilih, _zoom) - awal;
      anak.add(
        Positioned(
          left: letak.dx - 14,
          top: letak.dy - 30,
          child: const Icon(
            Icons.location_on,
            size: 30,
            color: Color(0xFFE53935),
          ),
        ),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (detail) {
        // Posisi dunia di titik ketukan = pusat + jarak dari tengah layar,
        // dikurangi geseran yang sedang berjalan.
        final Offset lokal = detail.localPosition;
        final Offset dunia =
            Offset(
              duniaPusat.dx + (lokal.dx - ukuran.width / 2),
              duniaPusat.dy + (lokal.dy - ukuran.height / 2),
            ) -
            _geser;

        final TitikLokasi titik = _koordinat(dunia, _zoom);
        setState(() => _penanda = titik);
        widget.onPicked?.call(titik);
      },
      onPanStart: (_) {},
      onPanUpdate: (detail) {
        setState(() => _geser = _batasi(_geser + detail.delta));
      },
      onPanEnd: (_) => _selesaikanGeser(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            left: -_cadangan,
            top: -_cadangan,
            child: Transform.translate(
              offset: _geser,
              child: SizedBox(
                width: lebarKonten,
                height: tinggiKonten,
                child: Stack(children: anak),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tombolZoom() => Positioned(
    right: 8,
    top: 8,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _tombolPeta(
          icon: Icons.add,
          label: 'Perbesar peta',
          onTap: () => _ubahZoom(1),
        ),
        const SizedBox(height: 6),
        _tombolPeta(
          icon: Icons.remove,
          label: 'Perkecil peta',
          onTap: () => _ubahZoom(-1),
        ),
      ],
    ),
  );

  Widget _tombolPeta({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) => SizedBox(
    width: 28,
    height: 28,
    child: Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: const BorderSide(color: Color(0xFFDCE1E6)),
      ),
      child: Tooltip(
        message: label,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Icon(icon, size: 17, color: const Color(0xFF455A64)),
        ),
      ),
    ),
  );

  Widget _pesanGagal() => Positioned(
    left: 12,
    right: 12,
    bottom: 12,
    // Hanya info; ketukan tetap diteruskan ke peta di belakangnya.
    child: IgnorePointer(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF6E5),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFF3D9A4)),
        ),
        child: const Text(
          'Peta tidak termuat. Cek koneksi internet, atau pakai tombol '
          '"Buka di Peta" untuk memilih alamat.',
          style: TextStyle(color: Color(0xFF8A6D3B), fontSize: 9),
        ),
      ),
    ),
  );
}
