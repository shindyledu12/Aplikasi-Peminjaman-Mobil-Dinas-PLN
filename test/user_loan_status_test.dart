import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_plnmobile/models/user_loan.dart';
import 'package:flutter_application_plnmobile/models/vehicle.dart';

/// Mengunci arti status peminjaman.
///
/// Aturan utama: kode `D` berarti **Disetujui**, bukan Selesai. Selesai baru
/// muncul setelah user mengisi BBM atau Daya Listrik, yang mengubah kode
/// database menjadi `S`.
void main() {
  group('UserLoanStatus.fromKode', () {
    test('kode D dibaca sebagai Disetujui, bukan Selesai', () {
      final status = UserLoanStatus.fromKode('D', label: 'disetujui');

      expect(status, UserLoanStatus.berjalan);
      expect(status.label, 'Disetujui');
      expect(status.shortLabel, 'Disetujui');
      expect(status.perjalananDitutup, isFalse);
    });

    test('kode S dibaca sebagai Selesai', () {
      final status = UserLoanStatus.fromKode('S', label: 'selesai');

      expect(status, UserLoanStatus.selesai);
      expect(status.shortLabel, 'Selesai');
      expect(status.perjalananDitutup, isTrue);
    });

    test('kode T dibaca sebagai Ditolak, bukan Menunggu', () {
      final status = UserLoanStatus.fromKode('T', label: 'ditolak');

      expect(status, UserLoanStatus.ditolak);
      expect(status.shortLabel, 'Ditolak');
    });

    test('kode P dan kode asing dibaca sebagai Menunggu', () {
      expect(
        UserLoanStatus.fromKode('P', label: 'menunggu'),
        UserLoanStatus.menunggu,
      );
      expect(UserLoanStatus.fromKode('ZZZ'), UserLoanStatus.menunggu);
      expect(UserLoanStatus.fromKode(null), UserLoanStatus.menunggu);
    });

    test('label dari server dipakai lebih dulu daripada kode', () {
      // Kalau kode tidak dikenali tapi label-nya jelas, label yang dipakai.
      expect(
        UserLoanStatus.fromKode('X', label: 'selesai'),
        UserLoanStatus.selesai,
      );
      expect(
        UserLoanStatus.fromKode('X', label: 'DITOLAK'),
        UserLoanStatus.ditolak,
      );
    });
  });

  group('status aktif', () {
    const UserLoan disetujui = UserLoan(
      kdPeminjaman: 'PJM1',
      vehicle: Vehicle(
        name: 'Toyota Avanza',
        code: 'M001',
        plateNumber: 'AA 0989 BB',
        type: VehicleType.mobil,
        status: VehicleStatus.digunakan,
        imageAsset: 'assets/img/mobil.png',
      ),
      borrowerName: 'Budi',
      borrowerPhone: '08',
      startDate: '21 Sep 2026',
      startTime: '09.00',
      returnDate: '21 Sep 2026',
      returnTime: '15.00',
      destination: 'Gkreeg',
      status: UserLoanStatus.berjalan,
    );

    test('peminjaman Disetujui masih aktif dan belum selesai', () {
      expect(disetujui.aktif, isTrue);
      expect(disetujui.sedangBerjalan, isTrue);
      expect(disetujui.status.perjalananDitutup, isFalse);
    });

    test('status Selesai tidak lagi dihitung sedang berjalan', () {
      const selesai = UserLoan(
        kdPeminjaman: 'PJM1',
        vehicle: Vehicle(
          name: 'Toyota Avanza',
          code: 'M001',
          plateNumber: 'AA 0989 BB',
          type: VehicleType.mobil,
          status: VehicleStatus.tersedia,
          imageAsset: 'assets/img/mobil.png',
        ),
        borrowerName: 'Budi',
        borrowerPhone: '08',
        startDate: '21 Sep 2026',
        startTime: '09.00',
        returnDate: '21 Sep 2026',
        returnTime: '15.00',
        destination: 'Gkreeg',
        status: UserLoanStatus.selesai,
      );

      expect(selesai.sedangBerjalan, isFalse);
      expect(selesai.aktif, isFalse);
      expect(selesai.status.perjalananDitutup, isTrue);
    });
  });
}
