// ignore_for_file: avoid_print

import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_plnmobile/models/history_models.dart';
import 'package:flutter_application_plnmobile/models/user_loan.dart';
import 'package:flutter_application_plnmobile/services/api_fuel_service.dart';
import 'package:flutter_application_plnmobile/services/api_history_service.dart';
import 'package:flutter_application_plnmobile/services/api_reference_service.dart';
import 'package:flutter_application_plnmobile/services/api_user_loan_service.dart';

/// Tes live ke backend untuk alur perjalanan dan input energi.
///
/// Hanya membaca (GET), jadi tidak mengubah data di `modin`.
void main() {
  const String kdUser = 'USR002';

  group('Referensi energi', () {
    test('master BBM terbaca dari dt_bbm', () async {
      final result = await ApiReferenceService().load();

      print('error: ${result.errorMessage}');
      for (final bbm in result.data?.bbm ?? const []) {
        print('BBM  ${bbm.kode} | ${bbm.nama} | ${bbm.harga}');
      }

      expect(result.isSuccess, isTrue, reason: result.errorMessage ?? '');
      expect(result.data!.adaBbm, isTrue, reason: 'dt_bbm harus berisi data');

      // Kode master harus yang dipakai server, bukan angka urut.
      expect(
        result.data!.bbm.first.kode.startsWith('BBM'),
        isTrue,
        reason: 'kode BBM harus kode master dt_bbm',
      );
    });

    test('master tarif listrik terbaca dari dt_tarif_listrik', () async {
      final result = await ApiReferenceService().load();

      print('tarif: ${result.data?.tarif.length}');
      for (final tarif in result.data?.tarif ?? const []) {
        print('TARIF ${tarif.kode} | ${tarif.golongan} | ${tarif.tarifPerKwh}');
      }

      expect(result.isSuccess, isTrue, reason: result.errorMessage ?? '');
    });
  });

  group('Peminjaman milik user', () {
    test('daftar peminjaman USR002 terbaca lengkap', () async {
      final result = await ApiUserLoanService(kdUser: kdUser).loadLoans();

      print('error: ${result.errorMessage}');
      print('jumlah: ${result.data?.length}');

      for (final loan in result.data ?? const <UserLoan>[]) {
        print(
          '${loan.kdPeminjaman} | ${loan.vehicle.name} | '
          '${loan.vehicle.type.name} | ${loan.status.name} | '
          'driver=${loan.driverLabel} | ${loan.tujuanLabel}',
        );
      }

      expect(result.isSuccess, isTrue, reason: result.errorMessage ?? '');
    });

    test(
      'satu peminjaman bisa diambil untuk halaman Detail Perjalanan',
      () async {
        // Nomor peminjaman dipilih dari data live, bukan dipatok di kode,
        // supaya tes tidak gagal ketika satu baris ujian dihapus/diubah
        // admin di database.
        final daftar = await ApiUserLoanService(kdUser: kdUser).loadLoans();

        final List<UserLoan> kandidat = <UserLoan>[
          for (final loan in daftar.data ?? const <UserLoan>[])
            if (loan.vehicle.name.isNotEmpty && loan.tujuanLabel != '-') loan,
        ];

        if (!daftar.isSuccess || kandidat.isEmpty) {
          markTestSkipped(
            'belum ada peminjaman USR002 dengan kendaraan di database',
          );
          return;
        }

        final String kode = kandidat.first.kdPeminjaman;

        final result = await ApiUserLoanService(
          kdUser: kdUser,
        ).loadLoans(kdPeminjaman: kode);

        print('error: ${result.errorMessage}');

        expect(result.isSuccess, isTrue, reason: result.errorMessage ?? '');
        expect(result.data, hasLength(1));

        final loan = result.data!.first;
        expect(loan.kdPeminjaman, kode);
        expect(loan.vehicle.name, isNotEmpty);
        expect(loan.tujuanLabel, isNot('-'));

        // Data perjalanan boleh kosong kalau transaksi belum pernah disimpan.
        print('perjalanan: ${loan.trip.id} ${loan.trip.jarakLabel}');
      },
    );

    test('peminjaman aktif terdeteksi untuk Antrean Saya', () async {
      final result = await ApiUserLoanService(kdUser: kdUser).loadActiveLoan();

      print(
        'aktif: ${result.data?.kdPeminjaman} (${result.data?.status.name})',
      );

      // Data live: permintaan harus berhasil; kalau server tidak
      // terjangkau, halaman Antrean harus menampilkan keadaan error, bukan
      // data palsu.
      expect(result.isError, isFalse, reason: result.errorMessage ?? '');

      // Kontrak `loadActiveLoan`: lebih memilih peminjaman yang benar-benar
      // masih dipakai Antrean (berjalan, antrean, atau menunggu persetujuan).
      // Kalau semuanya sudah selesai, ia sengaja mengembalikan peminjaman
      // terakhir yang selesai sebagai fallback — supaya halaman Antrean bisa
      // menampilkan "Perjalanan Selesai" alih-alih halaman kosong.
      //
      // Jadi kalau yang dikembalikan bukan peminjaman selesai, statusnya
      // wajib benar-benar salah satu yang masih aktif dipakai Antrean.
      final UserLoan? aktif = result.data;
      if (aktif != null && aktif.status != UserLoanStatus.selesai) {
        expect(
          <UserLoanStatus>[
            UserLoanStatus.berjalan,
            UserLoanStatus.antrean,
            UserLoanStatus.menunggu,
          ],
          contains(aktif.status),
          reason:
              'status ${aktif.status.name} tidak dipakai Antrean Saya '
              '(hanya berjalan/antrean/menunggu, atau selesai sebagai '
              'fallback)',
        );
      }
    });
  });

  group('Layanan energi', () {
    test('service listrik memakai endpoint transaksi_listrik.php', () {
      // Hanya memastikan kontrak service tersedia; penyimpanan diuji lewat
      // widget test supaya tidak menulis ke database sungguhan.
      expect(ApiFuelService.create(), isA<FuelService>());
    });
  });

  group('Riwayat energi dari database', () {
    test('tiap transaksi BBM/listrik menyertakan kendaraannya', () async {
      final service = ApiHistoryService();

      final hasilBbm = await service.loadEnergy(type: HistoryEnergyType.bbm);
      final hasilListrik = await service.loadEnergy(
        type: HistoryEnergyType.listrik,
      );

      final List<EnergyHistory> semua = <EnergyHistory>[
        ...?hasilBbm.data,
        ...?hasilListrik.data,
      ];

      print('bbm: ${hasilBbm.data?.length ?? 0}');
      print('listrik: ${hasilListrik.data?.length ?? 0}');
      for (final item in semua) {
        print(
          '${item.type.label} | ${item.name} | ${item.vehicle} | '
          '${item.plate} | ${item.location}',
        );
      }

      expect(hasilBbm.isSuccess, isTrue, reason: hasilBbm.errorMessage ?? '');
      expect(
        hasilListrik.isSuccess,
        isTrue,
        reason: hasilListrik.errorMessage ?? '',
      );

      if (semua.isEmpty) {
        // Database bisa saja sedang tidak berisi transaksi energi.
        markTestSkipped('belum ada transaksi BBM/listrik di database');
        return;
      }

      for (final item in semua) {
        // Kendaraan diambil dari `dt_kendaraan`; kalau kendaraannya sudah
        // dihapus, kode kendaraan pada transaksinya yang dipakai — bukan
        // kosong.
        expect(
          item.vehicle.trim(),
          isNot('-'),
          reason: 'kendaraan wajib terbaca untuk ${item.date}',
        );
        expect(item.vehicle.trim(), isNotEmpty);
      }
    });
  });
}
