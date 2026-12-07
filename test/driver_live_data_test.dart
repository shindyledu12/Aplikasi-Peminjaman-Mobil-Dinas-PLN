// Verifikasi alur Driver memakai respons JSON ASLI dari server.
//
// Respons di bawah disalin apa adanya dari `localhost/flutterpln_api`:
//   - GET  profil.php?kd_user=DRV001
//   - GET  driver.php
//   - GET  peminjaman.php
//   - POST login.php
//
// Test ini membuktikan bahwa aplikasi bisa menemukan kode driver milik akun
// yang sedang login, lalu menyaring penugasannya dengan benar, walaupun
// backend belum mengirim `kd_driver` di respons login.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter_application_plnmobile/models/driver_task.dart';
import 'package:flutter_application_plnmobile/services/api_client.dart';
import 'package:flutter_application_plnmobile/services/api_driver_service.dart';
import 'package:flutter_application_plnmobile/services/api_driver_task_service.dart';

/// Respons `profil.php` untuk akun Driver.
const String jsonProfilDriver = '''
{
  "success": true,
  "message": "Data diri berhasil dimuat.",
  "data": {
    "kd_user": "DRV001",
    "nama": "Joko",
    "email": null,
    "no_telp": "089888009889",
    "unit_kerja": "Driver UP3 Magelang",
    "nip": null,
    "role": "3",
    "jabatan": "Pegawai",
    "status_user": "A",
    "foto": ""
  }
}
''';

/// Respons `driver.php` dengan kedua driver yang ada di server.
const String jsonDriver = '''
{
  "success": true,
  "message": "Driver berhasil dimuat.",
  "data": [
    {
      "id": "A001",
      "nama": "Joko",
      "no_telp": "089888009889",
      "alamat": "magelang ",
      "status": "Tersedia",
      "kd_kendaraan": "111"
    },
    {
      "id": "UP3.00",
      "nama": "Yoyon",
      "no_telp": "081",
      "alamat": "aaa",
      "status": "Tersedia",
      "kd_kendaraan": "M008"
    }
  ],
  "total": 2
}
''';

/// Respons `peminjaman.php` berisi enam peminjaman, tiga di antaranya milik
/// driver A001.
const String jsonPeminjaman = '''
{
  "success": true,
  "message": "Peminjaman berhasil dimuat.",
  "data": [
    {
      "kd_peminjaman": "PJM202610200001",
      "kd_user": "USR002",
      "kd_kendaraan": "M009",
      "kd_driver": "A001",
      "borrowerName": "Budi Santoso",
      "borrowerPhone": "087999999999",
      "vehicleName": "mantap",
      "vehicleCode": "M009",
      "plateNumber": "AA 123 Bmw",
      "vehicleType": "mobil",
      "startDate": "20 Oct 2026",
      "startTime": "10:00",
      "returnDate": "22 Oct 2026",
      "returnTime": "15:00",
      "tujuan": "Jogja National Museum",
      "keperluan": "kunjungan",
      "jumlah_penumpang": 3,
      "status": "disetujui",
      "status_kode": "D",
      "catatan": null,
      "driverName": "Joko",
      "driverPhone": "089888009889",
      "kapasitas": 7,
      "jenisBbmKendaraan": "Pertal",
      "perjalanan": null
    },
    {
      "kd_peminjaman": "PJM202610190002",
      "kd_user": "USR002",
      "kd_kendaraan": "M010",
      "kd_driver": "UP3.00",
      "borrowerName": "Budi Santoso",
      "borrowerPhone": "087999999999",
      "vehicleName": "Kokap",
      "vehicleCode": "M010",
      "plateNumber": "AA 123 Bmx",
      "vehicleType": "mobil",
      "startDate": "19 Oct 2026",
      "startTime": "10:00",
      "returnDate": "21 Oct 2026",
      "returnTime": "15:00",
      "tujuan": "Tujuan Yoyon",
      "keperluan": "kunjungan",
      "jumlah_penumpang": 2,
      "status": "disetujui",
      "status_kode": "D",
      "catatan": null,
      "driverName": "Yoyon",
      "driverPhone": "081",
      "kapasitas": 7,
      "jenisBbmKendaraan": "Pertamax",
      "perjalanan": null
    },
    {
      "kd_peminjaman": "PJM202610190001",
      "kd_user": "USR002",
      "kd_kendaraan": "M011",
      "kd_driver": "A001",
      "borrowerName": "Budi Santoso",
      "borrowerPhone": "087999999999",
      "vehicleName": "Wow",
      "vehicleCode": "M011",
      "plateNumber": "1212hhh",
      "vehicleType": "mobil",
      "startDate": "19 Oct 2026",
      "startTime": "10:00",
      "returnDate": "21 Oct 2026",
      "returnTime": "15:00",
      "tujuan": "Jalan Raya Boyolali-Magelang",
      "keperluan": "kunjungan",
      "jumlah_penumpang": 2,
      "status": "disetujui",
      "status_kode": "D",
      "catatan": null,
      "driverName": "Joko",
      "driverPhone": "089888009889",
      "kapasitas": 7,
      "jenisBbmKendaraan": "Pertal",
      "perjalanan": null
    },
    {
      "kd_peminjaman": "PJM202610160001",
      "kd_user": "USR002",
      "kd_kendaraan": "M007",
      "kd_driver": "A001",
      "borrowerName": "Budi Santoso",
      "borrowerPhone": "087999999999",
      "vehicleName": "Avanza 2",
      "vehicleCode": "M007",
      "plateNumber": "AA 123 BW",
      "vehicleType": "mobil",
      "startDate": "16 Oct 2026",
      "startTime": "14:36",
      "returnDate": "20 Oct 2026",
      "returnTime": "-",
      "tujuan": "Alun-Alun Wonosobo",
      "keperluan": "survey lapangan",
      "jumlah_penumpang": 7,
      "status": "disetujui",
      "status_kode": "D",
      "catatan": null,
      "driverName": "Joko",
      "driverPhone": "089888009889",
      "kapasitas": 1,
      "jenisBbmKendaraan": "Pertal",
      "perjalanan": null
    },
    {
      "kd_peminjaman": "PJM202610120001",
      "kd_user": "USR002",
      "kd_kendaraan": "MT01",
      "kd_driver": "",
      "borrowerName": "Siti Aminah",
      "borrowerPhone": "08123456789",
      "vehicleName": "Avanza",
      "vehicleCode": "MT01",
      "plateNumber": "AA 123 BB",
      "vehicleType": "mobil",
      "startDate": "12 Oct 2026",
      "startTime": "09:49",
      "returnDate": "12 Oct 2026",
      "returnTime": "17:00",
      "tujuan": "Salaman",
      "keperluan": "monitoring lapangan",
      "jumlah_penumpang": 1,
      "status": "selesai",
      "status_kode": "S",
      "catatan": null,
      "driverName": "",
      "driverPhone": "",
      "kapasitas": 7,
      "jenisBbmKendaraan": "Pertamax",
      "perjalanan": {
        "id": "PRJ20261013023109",
        "kmAwal": 241,
        "kmAkhir": 0,
        "tanggalBerangkat": "12 Oct 2026",
        "jamBerangkat": "09:49",
        "tanggalKembali": "13 Oct 2026",
        "jamKembali": "02:31",
        "status": "SELESAI",
        "keterangan": "Pengisian Daya Listrik R1/900 di Salaman"
      }
    },
    {
      "kd_peminjaman": "PJM202610060002",
      "kd_user": "USR002",
      "kd_kendaraan": "MT01",
      "kd_driver": "",
      "borrowerName": "Budi Santoso",
      "borrowerPhone": "087999999999",
      "vehicleName": "Alva N3",
      "vehicleCode": "MT01",
      "plateNumber": "AA 123 BH",
      "vehicleType": "mobil",
      "startDate": "06 Oct 2026",
      "startTime": "14:02",
      "returnDate": "06 Oct 2026",
      "returnTime": "17:00",
      "tujuan": "Bala Desa Gkreeg",
      "keperluan": "liburan",
      "jumlah_penumpang": 2,
      "status": "selesai",
      "status_kode": "S",
      "catatan": null,
      "driverName": "",
      "driverPhone": "",
      "kapasitas": 7,
      "jenisBbmKendaraan": "Pertamax",
      "perjalanan": {
        "id": "PRJ20261007053245",
        "kmAwal": 241,
        "kmAkhir": 241,
        "tanggalBerangkat": "06 Oct 2026",
        "jamBerangkat": "14:02",
        "tanggalKembali": "06 Oct 2026",
        "jamKembali": "17:00",
        "status": "SELESAI",
        "keterangan": "Selesai tanpa pengisian"
      }
    }
  ],
  "total": 6
}
''';

/// Membungkus JSON sebagai respons UTF-8.
///
/// `http.Response` secara bawaan memakai Latin1, jadi isi non-Latin1 akan
/// gagal. Server sungguhan mengirim UTF-8, jadi dibungkus seperti ini.
http.Response _json(String body) => http.Response.bytes(
  utf8.encode(body),
  200,
  headers: <String, String>{'content-type': 'application/json; charset=utf-8'},
);

/// Klien HTTP yang meniru server sungguhan.
ApiClient _klien() => ApiClient(
  client: MockClient((http.Request request) async {
    final String url = request.url.toString();

    if (url.contains('profil.php')) {
      return _json(jsonProfilDriver);
    }
    if (url.contains('driver.php')) {
      // Backend sungguhan mengabaikan `kd_user`, jadi semua driver
      // dikembalikan. Persis seperti kondisi sekarang di server.
      return _json(jsonDriver);
    }
    if (url.contains('peminjaman.php')) {
      return _json(jsonPeminjaman);
    }

    return _json('{"success":false}');
  }),
);

void main() {
  group('Resolusi kode driver dengan respons server asli', () {
    test(
      'akun DRV001 ketemu sebagai A001 lewat nama dan nomor telepon',
      () async {
        final DriverService service = ApiDriverService(client: _klien());

        final DataResult<String> hasil = await service.resolveMyDriverCode(
          // `login.php` belum mengirim kd_driver, jadi nilainya kosong.
          kdDriver: '',
          kdUser: 'DRV001',
          nama: 'Joko',
          noTelp: '089888009889',
        );

        expect(hasil.isSuccess, isTrue);
        expect(hasil.data, 'A001');
      },
    );

    test('akun lain tidak ikut tertaut ke driver A001', () async {
      final DriverService service = ApiDriverService(client: _klien());

      // Akun dengan nama sama tapi nomor telepon berbeda.
      final DataResult<String> hasil = await service.resolveMyDriverCode(
        kdUser: 'DRV002',
        nama: 'Joko',
        noTelp: '089999999999',
      );

      expect(hasil.isEmpty, isTrue);
    });
  });

  group('Penyaringan penugasan dengan respons server asli', () {
    test('hanya penugasan milik A001 yang dimuat', () async {
      final DriverTaskService service = ApiDriverTaskService(client: _klien());

      final DataResult<List<DriverTask>> hasil = await service.loadMyTasks(
        kdDriver: 'A001',
      );

      expect(hasil.isSuccess, isTrue);
      expect(hasil.data, isNotNull);
      expect(hasil.data!.length, 3);

      for (final DriverTask task in hasil.data!) {
        expect(task.kdDriver, 'A001');
        expect(task.kdPeminjaman, isNot(contains('PJM202610190002')));
      }

      // Penugasan yang paling baru di atas.
      expect(hasil.data!.first.kdPeminjaman, 'PJM202610200001');
    });

    test('driver UP3.00 hanya melihat penugasannya sendiri', () async {
      final DriverTaskService service = ApiDriverTaskService(client: _klien());

      final DataResult<List<DriverTask>> hasil = await service.loadMyTasks(
        kdDriver: 'UP3.00',
      );

      expect(hasil.data!.length, 1);
      expect(hasil.data!.first.kdPeminjaman, 'PJM202610190002');
    });

    test('data di kartu penugasan terbaca lengkap', () async {
      final DriverTaskService service = ApiDriverTaskService(client: _klien());

      final DataResult<List<DriverTask>> hasil = await service.loadMyTasks(
        kdDriver: 'A001',
      );

      final DriverTask task = hasil.data!.firstWhere(
        (DriverTask t) => t.kdPeminjaman == 'PJM202610160001',
      );

      expect(task.vehicleName, 'Avanza 2');
      expect(task.plateNumber, 'AA 123 BW');
      expect(task.borrowerName, 'Budi Santoso');
      expect(task.tujuan, 'Alun-Alun Wonosobo');
      expect(task.jadwalMulai, '16 Oct 2026, 14:36');
      expect(task.statusKode, LoanStatusKode.disetujui);
      expect(task.driverName, 'Joko');
      expect(task.jenisBbmKendaraan, 'Pertal');
      expect(task.listrik, isFalse);
    });
  });
}
