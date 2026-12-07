// ignore_for_file: avoid_print

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_plnmobile/services/api_client.dart';
import 'package:flutter_application_plnmobile/services/api_fuel_service.dart';
import 'package:flutter_application_plnmobile/services/api_trip_completion_service.dart';

/// Tes nyata untuk endpoint terakhir: unggah bukti (multipart) dan
/// penyelesaian perjalanan.
///
/// Multipart tidak bisa diuji dari browser, jadi diuji dari sini.
void main() {
  final ApiFuelService fuel = ApiFuelService();
  final ApiTripCompletionService trip = ApiTripCompletionService();

  group('Unggah bukti (multipart)', () {
    late Directory temp;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('bukti');
    });

    tearDown(() async {
      if (temp.existsSync()) {
        await temp.delete(recursive: true);
      }
    });

    test('gambar kecil berhasil diunggah dan tercatat di dt_upload', () async {
      final File gambar = File('${temp.path}/bukti.png');
      await gambar.writeAsBytes(_pngSatuPixel);

      final result = await fuel.uploadProof(
        filePath: gambar.path,
        kdUser: 'USR002',
      );

      print(
        'upload -> success=${result.isSuccess} '
        'file=${result.data?.namaFile} url=${result.data?.url} '
        'pesan=${result.errorMessage}',
      );

      expect(result.isSuccess, isTrue, reason: result.errorMessage ?? '');
      expect(result.data!.namaFile, isNotEmpty);
      expect(result.data!.url, contains('/flutterpln_api/uploads/'));
    });

    test('berkas yang bukan gambar ditolak', () async {
      final File teks = File('${temp.path}/bukti.txt');
      await teks.writeAsString('ini bukan gambar');

      final result = await fuel.uploadProof(filePath: teks.path);

      print('upload txt -> ${result.errorMessage}');

      expect(result.isError, isTrue);
      expect(result.errorMessage, contains('jpg'));
    });

    test(
      'berkas .heic berisi png diunggah dengan nama sesuai isinya',
      () async {
        // Penyebab error unggahan lama: nama klien berakhir .heic, padahal
        // isinya PNG, sehingga upload.php menolaknya. Dengan [filename] yang
        // dihitung dari isi berkas, unggahannya diterima.
        final File gambar = File('${temp.path}/IMG_0001.heic');
        await gambar.writeAsBytes(_pngSatuPixel);

        final result = await fuel.uploadProof(
          filePath: gambar.path,
          kdUser: 'USR002',
          filename: 'IMG_0001.png',
        );

        print(
          'upload heic -> success=${result.isSuccess} '
          'file=${result.data?.namaFile} err=${result.errorMessage}',
        );

        expect(result.isSuccess, isTrue, reason: result.errorMessage ?? '');
        expect(result.data!.namaFile, endsWith('.png'));
      },
    );
  });

  group('Penyelesaian perjalanan', () {
    test('kendaraan tidak ada ditolak dengan pesan yang jelas', () async {
      final result = await trip.selesaikanPerjalanan(
        kdKendaraan: 'KDN-999',
        kmAkhir: 100,
      );

      print('trip -> success=${result.isSuccess} pesan=${result.errorMessage}');

      expect(result.isError, isTrue);
      expect(result.errorMessage, isNotNull);
    });

    test('endpoint transaksi_bbm menolak kendaraan yang tidak ada', () async {
      final ApiClient client = ApiClient();

      try {
        await client.post(
          'transaksi_bbm.php',
          body: {
            'kd_kendaraan': 'KDN-999',
            'liter': 10,
            'km': 100,
            'tanggal': '2026-10-06',
          },
        );

        fail('seharusnya server menolak kendaraan yang tidak ada');
      } on ApiException catch (e) {
        print('error server -> ${e.message}');
        expect(e.message, contains('Kendaraan tidak ditemukan'));
      }
    });
  });

  group('Tutup perjalanan tanpa data BBM (form opsional)', () {
    test('tanpa liter: perjalanan ditutup, tidak ada transaksi', () async {
      final result = await trip.selesaikanPerjalanan(
        kdKendaraan: 'M004',
        kmAkhir: 100,
        keterangan: 'tes tutup perjalanan tanpa BBM',
      );

      print(
        'tanpa liter -> success=${result.isSuccess} '
        'pesan=${result.data} err=${result.errorMessage}',
      );

      expect(result.isSuccess, isTrue, reason: result.errorMessage ?? '');
      // M004 tidak sedang dipinjam, jadi server menjawab apa adanya —
      // bukan mengaku ada transaksi yang sebenarnya tidak dibuat.
      expect(
        result.data,
        anyOf(
          contains('Perjalanan berhasil diselesaikan'),
          contains('Tidak ada perjalanan aktif'),
        ),
      );
    });

    test('tanpa liter dan tanpa flag selesai tetap ditolak', () async {
      final ApiClient client = ApiClient();

      try {
        await client.post(
          'transaksi_bbm.php',
          body: {'kd_kendaraan': 'M004', 'km': 100, 'tanggal': '2026-10-09'},
        );

        fail(
          'seharusnya server tetap mewajibkan liter bila tidak menutup '
          'perjalanan',
        );
      } on ApiException catch (e) {
        print('error server -> ${e.message}');
        expect(e.message, contains('Jumlah liter'));
      }
    });

    test('liter 0 tetap ditolak', () async {
      final ApiClient client = ApiClient();

      try {
        await client.post(
          'transaksi_bbm.php',
          body: {
            'kd_kendaraan': 'M004',
            'liter': 0,
            'km': 100,
            'tanggal': '2026-10-09',
          },
        );

        fail('seharusnya server menolak liter 0');
      } on ApiException catch (e) {
        print('error server -> ${e.message}');
        expect(e.message, contains('Jumlah liter'));
      }
    });
  });
}

/// PNG 1x1 transparan, berkas uji paling ringan.
const List<int> _pngSatuPixel = <int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0A,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
];
