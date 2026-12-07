import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_plnmobile/services/api_client.dart';
import 'package:flutter_application_plnmobile/utils/api_config.dart';

/// Tes konektivitas nyata ke backend XAMPP di server kantor (10.4.70.31).
///
/// Tes ini memanggil server sungguhan, jadi hanya lulus kalau:
///
/// * komputer ini berada di jaringan yang sama dengan server (10.4.70.x)
/// * Apache di server kantor sedang jalan
/// * folder `flutterpln_api` ada di `htdocs` server kantor
///
/// Jalankan dengan:
///
/// ```
/// flutter test test/api_connection_test.dart
/// ```
void main() {
  // Tes ini memanggil server sungguhan, jadi tidak memakai data services fake.
  final ApiClient api = ApiClient();

  group('Koneksi ke backend server kantor (10.4.70.31)', () {
    test('base URL terbentuk ke host yang benar', () {
      expect(ApiConfig.baseUrl, 'http://10.4.70.31/flutterpln_api/api');
      expect(ApiConfig.baseUrl, contains('10.4.70.31'));
      expect(ApiConfig.baseUrl, isNot(contains('localhost')));
      expect(ApiConfig.baseUrl, isNot(contains('127.0.0.1')));
      expect(ApiConfig.baseUrl, isNot(contains('10.0.2.2')));
    });

    test('test.php menjawab success', () async {
      final Map<String, dynamic> body = await api.get('test.php');
      expect(body['success'], isTrue);
    });

    test('test.php bisa menjangkau database modin', () async {
      final Map<String, dynamic> body = await api.get(
        'test.php',
        query: {'test_db': 1},
      );
      expect(body['database_terhubung'], isTrue);
      expect(body['database'], 'modin');
    });

    test('login dengan kredensial benar berhasil', () async {
      final Map<String, dynamic> body = await api.post(
        'login.php',
        body: {'user': 'Super', 'password': 'Admin'},
      );
      expect(body['success'], isTrue);

      final Map<String, dynamic> data = body['data'] as Map<String, dynamic>;
      expect(data['kd_user'], 'USR001');
      expect(data['role'], '1');
      expect(data['is_admin'], isTrue);
      // Foto profil selalu ikut dikirim (string kosong kalau belum ada
      // foto), supaya halaman Profil bisa langsung menampilkannya.
      expect(data['foto'], isA<String>());
    });

    test('login dengan password salah ditolak', () async {
      await expectLater(
        api.post(
          'login.php',
          body: {'user': 'Super', 'password': 'password-salah-sekali'},
        ),
        throwsA(isA<ApiException>()),
      );
    });

    test(
      'foto profil: diunggah, disimpan ke dt_user.foto, lalu dibersihkan',
      () async {
        // PNG 1x1: isi paling kecil yang tetap terbaca sebagai gambar.
        const List<int> png = <int>[
          0x89,
          0x50,
          0x4E,
          0x47,
          0x0D,
          0x0A,
          0x1A,
          0x0A,
        ];

        final Map<String, dynamic> awal = await api.get(
          'profil.php',
          query: {'kd_user': 'USR002'},
        );
        final String fotoAwal = '${(awal['data'] as Map<String, dynamic>?)?['foto'] ?? ''}';
        final String namaFotoAwal = fotoAwal.contains('/') ? fotoAwal.split('/').last : fotoAwal;

        final Map<String, dynamic> unggah = await api.uploadFile(
          endpoint: 'upload.php',
          fileField: 'file',
          bytes: png,
          filename: 'uji_foto_profil.png',
          fields: {'kd_user': 'USR002', 'jenis': 'foto_profil'},
        );

        final String namaFile = '${unggah['nama_file'] ?? ''}';
        expect(namaFile, isNotEmpty, reason: 'unggahan diterima server');

        try {
          final Map<String, dynamic> simpan = await api.put(
            'profil.php',
            body: {'kd_user': 'USR002', 'foto': namaFile},
          );
          expect(simpan['success'], isTrue);

          final Object? fotoTersimpan =
              (simpan['data'] as Map<String, dynamic>)['foto'];
          expect(
            '$fotoTersimpan',
            endsWith('/uploads/$namaFile'),
            reason: 'server mengirim URL lengkap foto',
          );

          final Map<String, dynamic> muat = await api.get(
            'profil.php',
            query: {'kd_user': 'USR002'},
          );
          final Object? fotoMuat =
              (muat['data'] as Map<String, dynamic>)['foto'];
          expect(
            '$fotoMuat',
            endsWith('/uploads/$namaFile'),
            reason: 'GET membaca kolom yang baru saja ditulis PUT',
          );
        } finally {
          // Kolom dikembalikan ke foto semula supaya profil user sungguhan tidak
          // tertinggal foto uji.
          if (namaFotoAwal.isNotEmpty) {
            await api.put('profil.php', body: {'kd_user': 'USR002', 'foto': namaFotoAwal});
          }
        }
      },
    );
  });
}
