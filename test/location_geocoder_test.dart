import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter_application_plnmobile/models/titik_lokasi.dart';
import 'package:flutter_application_plnmobile/services/location_geocoder.dart';

/// Satu baris jawaban Photon untuk test: titiknya beserta nama dan kotanya.
class _Jawaban {
  const _Jawaban(
    this.bujur,
    this.lintang, {
    required this.nama,
    required this.kota,
  });

  final double bujur;
  final double lintang;
  final String nama;
  final String kota;
}

/// Peta itu terbatas: tempat yang belum ada di satu layanan harus tetap
/// bisa ketemu lewat layanan cadangan, dan kegagalan semua layanan tidak
/// boleh membuat halaman rusak.
void main() {
  http.Response sukses(Object isi) => http.Response(
    jsonEncode(isi),
    200,
    headers: <String, String>{'content-type': 'application/json'},
  );

  http.Response jawabanNominatim(String lat, String lon) => sukses(<Object>[
    <String, Object>{'lat': lat, 'lon': lon},
  ]);

  http.Response jawabanPhoton(double lon, double lat) =>
      sukses(<String, Object>{
        'type': 'FeatureCollection',
        'features': <Object>[
          <String, Object>{
            'type': 'Feature',
            'geometry': <String, Object>{
              'type': 'Point',
              'coordinates': <Object>[lon, lat],
            },
            'properties': <String, Object>{'name': 'Muntilan'},
          },
        ],
      });

  /// Jawaban Photon yang menyebut nama tempat dan kotanya, supaya ada bahan
  /// untuk pemeriksaan kueri (jawaban sungguhan selalu memuat wilayahnya).
  http.Response photonDenganLokasi(List<_Jawaban> daftar) =>
      sukses(<String, Object>{
        'type': 'FeatureCollection',
        'features': <Object>[
          for (final _Jawaban isi in daftar)
            <String, Object>{
              'type': 'Feature',
              'geometry': <String, Object>{
                'type': 'Point',
                'coordinates': <Object>[isi.bujur, isi.lintang],
              },
              'properties': <String, Object>{
                'name': isi.nama,
                'city': isi.kota,
                'state': 'Jawa Tengah',
                'country': 'Indonesia',
              },
            },
        ],
      });

  /// Satu mock untuk ketiga layanan; jawaban tiap layanan diatur terpisah.
  ///
  /// [kueriPhoton] dan [dipanggil] dipakai untuk mencatat; kalau tidak
  /// dikirim, pencatatannya dilewati.
  MockClient klienPalsu({
    required http.Response Function() nominatim,
    required http.Response Function() photon,
    required http.Response Function() openMeteo,
    List<String>? kueriPhoton,
    List<String>? dipanggil,
  }) => MockClient((request) async {
    final String host = request.url.host;
    dipanggil?.add(host);

    if (host == 'nominatim.openstreetmap.org') {
      return nominatim();
    }
    if (host == 'photon.komoot.io') {
      kueriPhoton?.add('${request.url.queryParameters['q']}');
      return photon();
    }
    if (host == 'geocoding-api.open-meteo.com') {
      return openMeteo();
    }
    return http.Response('', 404);
  });

  group('titikDariAlamat', () {
    test(
      'memakai hasil paling presisi dan berhenti di layanan pertama',
      () async {
        final List<String> dipanggil = <String>[];

        final HasilCari hasil = await titikDariAlamat(
          'RSUD Muntilan Magelang',
          klien: klienPalsu(
            nominatim: () => jawabanNominatim('-7.5755', '110.4360'),
            photon: () => fail('Photon tidak seharusnya dipanggil'),
            openMeteo: () => fail('Open-Meteo tidak seharusnya dipanggil'),
            dipanggil: dipanggil,
          ),
        );

        expect(hasil.titik, isNotNull);
        expect(hasil.titik!.lat, closeTo(-7.5755, 0.0001));
        expect(hasil.titik!.lng, closeTo(110.4360, 0.0001));
        expect(hasil.kurangTepat, isFalse);
        expect(dipanggil, <String>['nominatim.openstreetmap.org']);
      },
    );

    test(
      'mencoba layanan cadangan kalau Nominatim tidak punya tempatnya',
      () async {
        final HasilCari hasil = await titikDariAlamat(
          'Desa Kembangmangu Ngablak',
          klien: klienPalsu(
            nominatim: () => sukses(<Object>[]),
            photon: () => jawabanPhoton(110.3655, -7.4041),
            openMeteo: () => fail('Open-Meteo tidak seharusnya dipanggil'),
          ),
        );

        expect(hasil.titik, isNotNull);
        expect(hasil.titik!.lat, closeTo(-7.4041, 0.0001));
        expect(hasil.kurangTepat, isFalse);
      },
    );

    test('mencari ulang dengan teks yang sudah dibersihkan', () async {
      final List<String> kueriPhoton = <String>[];

      final HasilCari hasil = await titikDariAlamat(
        'Jl. Kartini No.13, RT 02/RW 05, Muntilan, Kabupaten Magelang, '
        'Jawa Tengah 56411',
        klien: klienPalsu(
          nominatim: () => sukses(<Object>[]),
          photon: () => kueriPhoton.last.contains('No.13')
              ? sukses(<Object>[])
              : jawabanPhoton(110.4280, -7.5610),
          openMeteo: () => fail('Open-Meteo tidak seharusnya dipanggil'),
          kueriPhoton: kueriPhoton,
        ),
      );

      // Teks ulangannya sudah dibersihkan dari nomor, RT/RW, dan kode pos
      // supaya tidak kalah oleh bagian yang belum dipetakan.
      expect(kueriPhoton.first, contains('No.13'));
      expect(kueriPhoton.last, isNot(contains('No.13')));
      expect(kueriPhoton.last, isNot(contains('56411')));
      expect(kueriPhoton.last, contains('Muntilan'));

      expect(hasil.titik, isNotNull);
      expect(hasil.titik!.lat, closeTo(-7.5610, 0.0001));
      expect(hasil.kurangTepat, isFalse);
    });

    test('memasang titik perkiraan dari nama wilayahnya saja', () async {
      final List<String> kueriPhoton = <String>[];

      final HasilCari hasil = await titikDariAlamat(
        'Jl. Kartini No.13, Muntilan, Magelang, 56411',
        klien: klienPalsu(
          nominatim: () => sukses(<Object>[]),
          photon: () => kueriPhoton.last == 'Magelang'
              ? jawabanPhoton(110.2178, -7.4706)
              : sukses(<Object>[]),
          openMeteo: () => jawabanPhoton(110.2178, -7.4706),
          kueriPhoton: kueriPhoton,
        ),
      );

      // Setelah teks penuh dan teks bersih tidak ketemu, pencarian terakhir
      // tinggal namanya saja, dari yang paling spesifik.
      expect(kueriPhoton.sublist(2), <String>['Muntilan', 'Magelang']);
      expect(hasil.titik, isNotNull);
      expect(hasil.titik!.lat, closeTo(-7.4706, 0.0001));
      expect(hasil.kurangTepat, isTrue);
    });

    test(
      'mengembalikan hasil kosong kalau semua layanan tidak ketemu',
      () async {
        final HasilCari hasil = await titikDariAlamat(
          'alamat yang tidak ada',
          klien: klienPalsu(
            nominatim: () => sukses(<Object>[]),
            photon: () => sukses(<String, Object>{'features': <Object>[]}),
            openMeteo: () => sukses(<String, Object>{'results': <Object>[]}),
          ),
        );

        expect(hasil.titik, isNull);
        expect(hasil.kurangTepat, isFalse);
      },
    );

    test('mengembalikan hasil kosong kalau layanan bermasalah', () async {
      final HasilCari hasil = await titikDariAlamat(
        'Jl. Kartini Muntilan',
        klien: klienPalsu(
          nominatim: () => http.Response('gagal', 500),
          photon: () => http.Response('gagal', 500),
          openMeteo: () => http.Response('gagal', 500),
        ),
      );

      expect(hasil.titik, isNull);
    });

    test('tidak meminta pencarian untuk teks yang terlalu pendek', () async {
      final MockClient klien = MockClient(
        (_) async => fail('seharusnya tidak ada request'),
      );

      expect((await titikDariAlamat('Jl', klien: klien)).titik, isNull);
    });

    test('menolak jawaban dari kota lain walau namanya mirip', () async {
      // Layanan gratis memang begini: mencari kantor PLN di Magelang malah
      // mengembalikan kantor PLN bernama sama persis di Padang.
      final HasilCari hasil = await titikDariAlamat(
        'PT. PLN (Persero) UP3 Magelang',
        klien: klienPalsu(
          nominatim: () => sukses(<Object>[]),
          photon: () => photonDenganLokasi(<_Jawaban>[
            _Jawaban(
              100.3507715,
              -0.9071523,
              nama: 'PT PLN (Persero) UP3 Padang',
              kota: 'Padang',
            ),
          ]),
          openMeteo: () => sukses(<String, Object>{'results': <Object>[]}),
        ),
      );

      // Tempatnya ada di peta, tapi bukan yang dicari — jangan dipasang
      // diam-diam di kota yang salah.
      expect(hasil.titik, isNull);
    });

    test('memakai jawaban yang wilayahnya cocok dari sekian hasil', () async {
      final HasilCari hasil = await titikDariAlamat(
        'PT. PLN (Persero) UP3 Magelang',
        klien: klienPalsu(
          nominatim: () => sukses(<Object>[]),
          photon: () => photonDenganLokasi(<_Jawaban>[
            _Jawaban(
              100.3507715,
              -0.9071523,
              nama: 'PT PLN (Persero) UP3 Padang',
              kota: 'Padang',
            ),
            _Jawaban(
              110.2164585,
              -7.4760265,
              nama: 'PT PLN (Persero) UP3 Magelang',
              kota: 'Magelang',
            ),
          ]),
          openMeteo: () => fail('Open-Meteo tidak seharusnya dipanggil'),
        ),
      );

      // Hasil pertama salah kota, jadi yang dipakai hasil keduanya.
      expect(hasil.titik, isNotNull);
      expect(hasil.titik!.lat, closeTo(-7.4760265, 0.0001));
      expect(hasil.titik!.lng, closeTo(110.2164585, 0.0001));
      expect(hasil.kurangTepat, isFalse);
    });

    test('menawarkan semua jawaban yang cocok sebagai pilihan user', () async {
      final HasilCari hasil = await titikDariAlamat(
        'RSUD Muntilan Kabupaten Magelang',
        klien: klienPalsu(
          nominatim: () => sukses(<Object>[
            <String, Object>{
              'lat': '-7.58111',
              'lon': '110.29278',
              'display_name': 'RSUD Muntilan, Muntilan, Magelang',
            },
            <String, Object>{
              'lat': '-7.58333',
              'lon': '110.29000',
              'display_name': 'RSUD Muntilan Barat, Muntilan, Magelang',
            },
          ]),
          photon: () => fail('Nominatim sudah menjawab; Photon tidak perlu'),
          openMeteo: () => fail('Open-Meteo tidak seharusnya dipanggil'),
        ),
      );

      // Nama tempat yang mirip membuat hasilnya ambigu, jadi seluruh
      // kandidatnya dibawa supaya user memilih sendiri mana yang benar.
      expect(hasil.titik, isNotNull);
      expect(hasil.titik!.lat, closeTo(-7.58111, 0.0001));
      expect(hasil.opsi, hasLength(2));
      expect(hasil.opsi.first.nama, 'RSUD Muntilan');
      expect(hasil.opsi.first.wilayah, 'Muntilan, Magelang');
      expect(hasil.opsi.last.nama, 'RSUD Muntilan Barat');
      expect(hasil.opsi.last.titik.lat, closeTo(-7.58333, 0.0001));
    });

    test('menolak koordinat di luar rentang bumi', () async {
      final HasilCari hasil = await titikDariAlamat(
        'RSUD Muntilan Kabupaten Magelang',
        klien: klienPalsu(
          nominatim: () => sukses(<Object>[
            // Jawaban cacat: lintang/ bujur di luar dunia nyata.
            <String, Object>{
              'lat': '95.5',
              'lon': '200.0',
              'display_name': 'RSUD Muntilan, Muntilan, Magelang',
            },
            <String, Object>{
              'lat': '-7.58111',
              'lon': '110.29278',
              'display_name': 'RSUD Muntilan, Muntilan, Magelang',
            },
          ]),
          photon: () => fail('Nominatim sudah menjawab; Photon tidak perlu'),
          openMeteo: () => fail('Open-Meteo tidak seharusnya dipanggil'),
        ),
      );

      // Yang cacat dibuang, yang wajar tetap dipakai.
      expect(hasil.titik, isNotNull);
      expect(hasil.titik!.lat, closeTo(-7.58111, 0.0001));
      expect(hasil.opsi, hasLength(1));
    });

    test('layanan yang membatasi pemakaian dilaporkan sebagai galat', () async {
      final HasilCari hasil = await titikDariAlamat(
        'Jl. Kartini Muntilan',
        klien: klienPalsu(
          nominatim: () => http.Response('Too Many Requests', 429),
          photon: () => http.Response('Too Many Requests', 429),
          openMeteo: () => http.Response('Too Many Requests', 429),
        ),
      );

      // Bukan berarti tempatnya tidak ada — memang layanannya yang menolak.
      expect(hasil.titik, isNull);
      expect(hasil.galat, GalatCari.dibatasi);
    });

    test('gagal koneksi dilaporkan sebagai galat jaringan', () async {
      final HasilCari hasil = await titikDariAlamat(
        'Jl. Kartini Muntilan',
        klien: MockClient(
          (_) async => throw http.ClientException('jaringan mati'),
        ),
      );

      expect(hasil.titik, isNull);
      expect(hasil.galat, GalatCari.jaringan);
    });

    test('jawaban yang bukan JSON dilaporkan sebagai respons rusak', () async {
      final HasilCari hasil = await titikDariAlamat(
        'Jl. Kartini Muntilan',
        klien: klienPalsu(
          nominatim: () => http.Response('<html>sedang gangguan</html>', 200),
          photon: () => http.Response('<html>sedang gangguan</html>', 200),
          openMeteo: () => http.Response('<html>sedang gangguan</html>', 200),
        ),
      );

      expect(hasil.titik, isNull);
      expect(hasil.galat, GalatCari.respons);
    });

    test('hasil kosong yang sah bukan galat', () async {
      final HasilCari hasil = await titikDariAlamat(
        'alamat yang tidak ada',
        klien: klienPalsu(
          nominatim: () => sukses(<Object>[]),
          photon: () => sukses(<String, Object>{'features': <Object>[]}),
          openMeteo: () => sukses(<String, Object>{'results': <Object>[]}),
        ),
      );

      // Semua layanan menjawab dengan normal dan memang tidak ketemu,
      // jadi pesannya tetap "belum ada di peta".
      expect(hasil.titik, isNull);
      expect(hasil.galat, isNull);
    });
  });

  group('cariTitik', () {
    test('memakai hasil uji kalau disetel', () async {
      pencariTitikUntukUji = (String alamat) async =>
          const HasilCari(TitikLokasi(lat: -7.1, lng: 110.4));
      addTearDown(() => pencariTitikUntukUji = null);

      final HasilCari hasil = await cariTitik('Jl. Diponegoro Semarang');
      expect(hasil.titik, isNotNull);
      expect(hasil.titik!.lat, closeTo(-7.1, 0.0001));
      expect(hasil.kurangTepat, isFalse);
    });
  });
}
