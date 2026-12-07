import 'package:flutter_test/flutter_test.dart';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter_application_plnmobile/services/peta_tautan.dart';
import 'package:flutter_application_plnmobile/utils/alamat_clipboard.dart';

/// Saat user menekan titik lokasi di peta asli lalu memilih
/// "Bagikan → Salin", yang masuk clipboard biasanya hanya tautan pendek.
/// Tautannya harus dibuka dulu sampai berhenti di alamat penuh yang
/// menyimpan nama tempat dan koordinatnya.
void main() {
  const String tujuanLengkap =
      'https://www.google.com/maps/place/RSUD+Muntilan/'
      '/@-7.581110,110.292780,17z/data=!3m1!4b1';

  group('resolusiTautanPeta', () {
    test('mengikuti arahan tautan pendek lalu membaca isi alamatnya', () async {
      final List<String> dikunjungi = <String>[];
      final MockClient klien = MockClient((request) async {
        dikunjungi.add(request.url.toString());

        return http.Response(
          '',
          302,
          headers: <String, String>{'location': tujuanLengkap},
        );
      });

      final hasil = await resolusiTautanPeta(
        'https://maps.app.goo.gl/AbC123',
        klien: klien,
      );

      expect(hasil.alamat, 'RSUD Muntilan');
      expect(hasil.titik, isNotNull);
      expect(hasil.titik!.lat, closeTo(-7.58111, 0.0001));
      expect(hasil.titik!.lng, closeTo(110.29278, 0.0001));

      // Hanya tautan pendeknya yang dibuka; halaman peta tidak diunduh.
      expect(dikunjungi, <String>['https://maps.app.goo.gl/AbC123']);
    });

    test('mengikuti arahan lebih dari satu langkah', () async {
      // Pola asli Google: `maps.google.com/?q=` diarahkan dulu ke
      // `maps.google.com/maps?q=` yang menyimpan koordinatnya.
      final MockClient klien = MockClient((request) async {
        if (request.url.path == '/') {
          return http.Response(
            '',
            302,
            headers: <String, String>{
              'location': 'https://maps.google.com/maps?q=-7.581110,110.292780',
            },
          );
        }
        return http.Response('', 200);
      });

      final hasil = await resolusiTautanPeta(
        'https://maps.google.com/?q=-7.581110,110.292780',
        klien: klien,
      );

      expect(hasil.titik, isNotNull);
      expect(hasil.titik!.lat, closeTo(-7.58111, 0.0001));
      expect(hasil.titik!.lng, closeTo(110.29278, 0.0001));
    });

    test('tautan yang sudah memuat koordinat tidak butuh jaringan', () async {
      final MockClient klien = MockClient(
        (_) async => fail('seharusnya tidak ada request'),
      );

      final hasil = await resolusiTautanPeta(tujuanLengkap, klien: klien);

      expect(hasil.alamat, 'RSUD Muntilan');
      expect(hasil.titik!.lat, closeTo(-7.58111, 0.0001));
    });

    test('tautan yang bukan tautan peta tidak dibuka', () async {
      final MockClient klien = MockClient(
        (_) async => fail('seharusnya tidak ada request'),
      );

      final hasil = await resolusiTautanPeta(
        'https://contoh.com/halaman',
        klien: klien,
      );

      expect(hasil.kosong, isTrue);
    });

    test('berhenti mengikuti arahan yang tidak berujung', () async {
      int hitung = 0;
      final MockClient klien = MockClient((_) async {
        hitung += 1;
        return http.Response(
          '',
          302,
          headers: <String, String>{
            'location': 'https://maps.app.goo.gl/bagi$hitung',
          },
        );
      });

      final hasil = await resolusiTautanPeta(
        'https://maps.app.goo.gl/awal',
        klien: klien,
      );

      expect(hasil.kosong, isTrue);
      expect(hitung, 4);
    });

    test('gagal jaringan tidak membuat halaman rusak', () async {
      final MockClient klien = MockClient(
        (_) async => throw http.ClientException('jaringan mati'),
      );

      final hasil = await resolusiTautanPeta(
        'https://maps.app.goo.gl/AbC123',
        klien: klien,
      );

      expect(hasil.kosong, isTrue);

      // Penyebab kegagalannya tetap dicatat supaya pesan ke user bisa
      // menjelaskan "jaringan mati", bukan "tautannya rusak".
      expect(hasil.galat, GalatTautan.jaringan);
    });

    test(
      'status error server dibedakan dari tautan yang tak memuat lokasi',
      () async {
        final MockClient klien = MockClient(
          (_) async => http.Response('tidak ditemukan', 404),
        );

        final hasil = await resolusiTautanPeta(
          'https://maps.app.goo.gl/AbC123',
          klien: klien,
        );

        expect(hasil.kosong, isTrue);
        expect(hasil.galat, GalatTautan.layanan);
      },
    );

    test('halaman terbuka tanpa arahan dilaporkan tidak bisa dibaca', () async {
      final MockClient klien = MockClient(
        (_) async => http.Response('halaman peta tanpa koordinat', 200),
      );

      final hasil = await resolusiTautanPeta(
        'https://maps.app.goo.gl/AbC123',
        klien: klien,
      );

      expect(hasil.kosong, isTrue);
      expect(hasil.galat, GalatTautan.tidakTerbaca);
    });
  });
}
