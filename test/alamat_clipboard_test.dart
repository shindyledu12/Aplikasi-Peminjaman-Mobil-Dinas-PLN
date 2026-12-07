import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_plnmobile/utils/alamat_clipboard.dart';

/// Clipboard yang isinya hasil "Bagikan → Salin" dari Google Maps harus
/// tetap bisa dipakai otomatis, tanpa user perlu menyalin ulang.
void main() {
  group('alamatDariClipboard', () {
    test('alamat biasa dipakai apa adanya', () {
      const String alamat =
          'Jl. Kartini No.13, Balemulyo, Muntilan, Jawa Tengah 56411';

      expect(alamatDariClipboard(alamat), alamat);
    });

    test('alamat yang lebih dari satu baris disambung jadi satu', () {
      const String salinan =
          'Jalan Solo, RW 07, Randusari,\nSemarang Selatan, Kota Semarang';

      expect(
        alamatDariClipboard(salinan),
        'Jalan Solo, RW 07, Randusari, Semarang Selatan, Kota Semarang',
      );
    });

    test('nama tempat di atas tautan hasil Bagikan yang dipakai', () {
      const String salinan =
          'RSUD Muntilan Kabupaten Magelang\n'
          'https://maps.app.goo.gl/AbC123';

      expect(alamatDariClipboard(salinan), 'RSUD Muntilan Kabupaten Magelang');
    });

    test('tautan Google Maps dengan nama tempat dibaca sendiri', () {
      const String salinan =
          'https://www.google.com/maps/place/'
          'RSUD+Muntilan+Kabupaten+Magelang/'
          '@-7.583014,110.288509,17z/data=!3m1!4b1';

      expect(alamatDariClipboard(salinan), 'RSUD Muntilan Kabupaten Magelang');
    });

    test('tautan pendek tanpa nama tempat dianggap tidak terbaca', () {
      expect(alamatDariClipboard('https://maps.app.goo.gl/AbC123'), isNull);
    });

    test('clipboard kosong menghasilkan null', () {
      expect(alamatDariClipboard('   \n \n'), isNull);
    });
  });

  group('koordinatDariTautan', () {
    test('membaca koordinat setelah tanda @', () {
      final hasil = koordinatDariTautan(
        'https://www.google.com/maps/place/RSUD+Muntilan/'
        '@-7.581110,110.292780,17z/data=!3m1!4b1',
      );

      expect(hasil, isNotNull);
      expect(hasil!.lat, closeTo(-7.58111, 0.0001));
      expect(hasil.lng, closeTo(110.29278, 0.0001));
    });

    test('membaca koordinat dari bagian data tautan', () {
      final hasil = koordinatDariTautan(
        'https://www.google.com/maps/place/Nama+Tempat/'
        'data=!4m5!3m4!1s0x2e708b1f!3d-7.4041!4d110.3655!8m2!3d1!4d2',
      );

      expect(hasil, isNotNull);
      expect(hasil!.lat, closeTo(-7.4041, 0.0001));
      expect(hasil.lng, closeTo(110.3655, 0.0001));
    });

    test('membaca koordinat dari pertanyaan tautan', () {
      final hasil = koordinatDariTautan(
        'https://maps.google.com/?q=-6.99,110.41',
      );

      expect(hasil, isNotNull);
      expect(hasil!.lat, closeTo(-6.99, 0.0001));
      expect(hasil.lng, closeTo(110.41, 0.0001));
    });

    test('mengembalikan null untuk tautan tanpa koordinat', () {
      expect(koordinatDariTautan('https://maps.app.goo.gl/AbC123'), isNull);
      expect(koordinatDariTautan('https://contoh.com/@-7.5,110.4'), isNull);
    });

    test('menolak koordinat di luar rentang bumi', () {
      // Angka yang tidak mungkin (misal hasil potongan URL yang salah
      // baca) jangan sampai jadi titik pilihan.
      expect(
        koordinatDariTautan(
          'https://www.google.com/maps/place/X/@-95.5,110.3,17z',
        ),
        isNull,
      );
      expect(
        koordinatDariTautan(
          'https://www.google.com/maps/place/Y/@-7.5,1910.4,17z',
        ),
        isNull,
      );
      expect(
        koordinatDariTautan('https://maps.google.com/?q=-100.0,200.0'),
        isNull,
      );
    });
  });

  group('namaDariTautanPencarian', () {
    test('membaca nama tempat dari tautan pencarian', () {
      expect(
        namaDariTautanPencarian(
          'https://www.google.com/maps/search/?api=1&query=RSUD+Muntilan',
        ),
        'RSUD Muntilan',
      );
    });

    test('pertanyaan berupa koordinat tidak dianggap nama', () {
      expect(
        namaDariTautanPencarian('https://maps.google.com/?q=-7.58,110.29'),
        isNull,
      );
    });
  });

  group('bacaClipboard', () {
    test('alamat dan tautannya dibaca bersamaan', () {
      final hasil = bacaClipboard(
        'RSUD Muntilan Kabupaten Magelang\nhttps://maps.app.goo.gl/AbC123',
      );

      expect(hasil.alamat, 'RSUD Muntilan Kabupaten Magelang');
      expect(hasil.tautan, 'https://maps.app.goo.gl/AbC123');
    });

    test('koordinat dari tautan ikut terbaca', () {
      final hasil = bacaClipboard(
        'https://www.google.com/maps/place/RSUD+Muntilan/'
        '@-7.581110,110.292780,17z/data=!3m1!4b1',
      );

      expect(hasil.alamat, 'RSUD Muntilan');
      expect(hasil.titik, isNotNull);
      expect(hasil.titik!.lat, closeTo(-7.58111, 0.0001));
    });

    test('tautan pendek tetap dicatat walau isinya belum terbaca', () {
      final hasil = bacaClipboard('https://maps.app.goo.gl/AbC123');

      expect(hasil.alamat, isNull);
      expect(hasil.titik, isNull);
      expect(hasil.tautan, 'https://maps.app.goo.gl/AbC123');
      expect(hasil.kosong, isTrue);
    });

    test('tautan pencarian memunculkan nama tempatnya', () {
      final hasil = bacaClipboard(
        'https://www.google.com/maps/search/?api=1&query=RSUD+Muntilan',
      );

      expect(hasil.alamat, 'RSUD Muntilan');
    });

    test('tautan tanpa skema tetap dikenali sebagai tautan, bukan alamat', () {
      final hasil = bacaClipboard('//maps.app.goo.gl/SoUsdPEqaFKQqDiK7');

      expect(hasil.alamat, isNull);
      expect(hasil.tautan, 'https://maps.app.goo.gl/SoUsdPEqaFKQqDiK7');
    });
  });

  group('seragamkanTautan', () {
    test('melengkapi skema yang hilang', () {
      expect(
        seragamkanTautan('//maps.app.goo.gl/abc'),
        'https://maps.app.goo.gl/abc',
      );
      expect(
        seragamkanTautan('maps.app.goo.gl/abc'),
        'https://maps.app.goo.gl/abc',
      );
      expect(
        seragamkanTautan('https://maps.app.goo.gl/abc'),
        'https://maps.app.goo.gl/abc',
      );
    });

    test('alamat biasa bukan tautan', () {
      expect(seragamkanTautan('Jl. Kartini No.13, Magelang'), isNull);
      expect(seragamkanTautan('jl.semarang'), isNull);
      expect(seragamkanTautan(''), isNull);
    });

    test('tautan peta dikenali walau tanpa skema', () {
      expect(adalahTautanPeta('//maps.app.goo.gl/abc'), isTrue);
      expect(adalahTautanPeta('maps.app.goo.gl/abc'), isTrue);
      expect(adalahTautanPeta('https://www.google.com/maps/place/X'), isTrue);
      expect(adalahTautanPeta('https://contoh.com/halaman'), isFalse);
    });
  });
}
