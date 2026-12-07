// Pengujian alur bukti foto berbasis byte — jalur yang kini dipakai
// aplikasi di semua platform, termasuk web (Chrome) tempat `dart:io`
// tidak tersedia:
//
// 1. Pemeriksaan foto dari isi byte (`periksaFotoBuktiData`).
// 2. Unggahan multipart dari byte lewat `ApiFuelService.uploadProof`.
//
// Di HP jalurnya sama persis: halaman membaca hasil `XFile.readAsBytes`,
// lalu memakai byte itu untuk pratinjau (`Image.memory`) dan unggahan
// (`MultipartFile.fromBytes`). Karena itu tidak ada lagi `Image.file` atau
// `MultipartFile.fromPath` yang membuat aplikasi crash saat foto dipilih
// di web.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter_application_plnmobile/services/api_client.dart';
import 'package:flutter_application_plnmobile/services/api_fuel_service.dart';
import 'package:flutter_application_plnmobile/services/data_result.dart';
import 'package:flutter_application_plnmobile/utils/foto_bukti.dart';

/// PNG 1x1 transparan, isi berkas uji paling ringan.
final Uint8List pngSatuPixel = Uint8List.fromList(const <int>[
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
]);

void main() {
  group('pemeriksaan foto dari byte', () {
    test('isi PNG dengan nama .heic diterima dan namanya mengikuti isi', () {
      final FotoBukti cek = periksaFotoBuktiData(
        pngSatuPixel,
        namaAsli: 'IMG_9999.heic',
        path: 'blob:http://localhost:1234/abc',
      );

      expect(cek.siap, isTrue);
      expect(cek.namaFile, 'IMG_9999.png');
      expect(cek.ukuran, pngSatuPixel.length);
      expect(cek.bytes, pngSatuPixel);
      expect(
        cek.path,
        'blob:http://localhost:1234/abc',
        reason: 'path blob dari web ikut disimpan sebagai penanda',
      );
    });

    test('isi JPEG diberi ekstensi jpg', () {
      final Uint8List jpeg = Uint8List.fromList(<int>[
        0xFF,
        0xD8,
        0xFF,
        0xE0,
        ...List<int>.filled(32, 0x11),
      ]);

      final FotoBukti cek = periksaFotoBuktiData(jpeg, namaAsli: 'IMG_0001');

      expect(cek.siap, isTrue);
      expect(cek.namaFile, 'IMG_0001.jpg');
    });

    test('isi yang bukan gambar ditolak dengan pesan format', () {
      final FotoBukti cek = periksaFotoBuktiData(utf8.encode('bukan gambar'));

      expect(cek.siap, isFalse);
      expect(cek.pesan, contains('Format foto'));
      expect(cek.bytes, isNull);
    });

    test('berkas kosong ditolak', () {
      final FotoBukti cek = periksaFotoBuktiData(const <int>[]);

      expect(cek.siap, isFalse);
      expect(cek.pesan, contains('Foto kosong'));
    });

    test('foto di atas batas 5 MB ditolak', () {
      final FotoBukti cek = periksaFotoBuktiData(
        Uint8List(batasUkuranFoto + 1),
      );

      expect(cek.siap, isFalse);
      expect(cek.pesan, contains('5 MB'));
    });
  });

  group('unggahan multipart dari byte', () {
    late http.Request tangkapan;
    late MockClient klien;

    setUp(() {
      tangkapan = http.Request('POST', Uri.parse('http://kosong'));
      klien = MockClient((request) async {
        tangkapan = request;

        return http.Response(
          jsonEncode(<String, Object?>{
            'success': true,
            'message': 'Berkas berhasil diunggah.',
            'nama_file': 'bukti_20261012_abc.png',
            'nama_asli': 'IMG_9999.png',
            'ukuran': pngSatuPixel.length,
            'url':
                'http://localhost/flutterpln_api/uploads/'
                'bukti_20261012_abc.png',
          }),
          201,
          headers: {'content-type': 'application/json'},
        );
      });
    });

    test(
      'uploadProof mengirim byte, nama berkas, dan identitas user',
      () async {
        final DataResult<UploadResult> hasil =
            await ApiFuelService(client: ApiClient(client: klien)).uploadProof(
              bytes: pngSatuPixel,
              filename: 'IMG_9999.png',
              kdUser: 'USR002',
              kdPeminjaman: 'PJM001',
              jenis: 'bukti_listrik',
            );

        expect(tangkapan.method, 'POST');
        expect(tangkapan.url.path, endsWith('/upload.php'));
        expect(
          tangkapan.headers['content-type'],
          startsWith('multipart/form-data'),
        );

        final String isi = utf8.decode(
          tangkapan.bodyBytes,
          allowMalformed: true,
        );
        expect(isi, contains('name="file"'));
        expect(isi, contains('filename="IMG_9999.png"'));
        expect(isi, contains('name="kd_user"'));
        expect(isi, contains('USR002'));
        expect(isi, contains('name="kd_peminjaman"'));
        expect(isi, contains('PJM001'));
        expect(isi, contains('name="jenis"'));
        expect(isi, contains('bukti_listrik'));

        expect(hasil.isSuccess, isTrue);
        expect(hasil.data!.namaFile, 'bukti_20261012_abc.png');
        expect(hasil.data!.url, contains('/uploads/bukti_20261012_abc.png'));
      },
    );

    test('byte kosong ditolak sebelum server dihubungi', () async {
      final DataResult<UploadResult> hasil = await ApiFuelService(
        client: ApiClient(client: klien),
      ).uploadProof(bytes: const <int>[], filename: 'kosong.png');

      expect(hasil.isSuccess, isFalse);
      expect(hasil.errorMessage, contains('kosong'));
      expect(tangkapan.url.host, 'kosong', reason: 'tidak ada request keluar');
    });

    test('tanpa byte dan tanpa path berkas ditolak dengan jelas', () async {
      final DataResult<UploadResult> hasil = await ApiFuelService(
        client: ApiClient(client: klien),
      ).uploadProof();

      expect(hasil.isSuccess, isFalse);
      expect(hasil.errorMessage, contains('tidak ditemukan'));
      expect(tangkapan.url.host, 'kosong');
    });
  });
}
