// Pengujian status pengajuan di halaman "Pengajuan" / "Pengajuan Aktif".
//
// Bug yang dicegah di sini: backend mengirim status 'selesai' untuk
// peminjaman yang perjalanannya sudah kembali, tapi pemetaan di aplikasi
// hanya mengenali 'disetujui' dan 'ditolak'. Akibatnya pengajuan yang sudah
// selesai ikut jatuh ke default dan tampil badge "Menunggu Persetujuan"
// di bagian Aktivitas Saya.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_plnmobile/models/loan_request.dart';
import 'package:flutter_application_plnmobile/services/api_client.dart';
import 'package:flutter_application_plnmobile/services/api_loan_request_service.dart';
import 'package:flutter_application_plnmobile/widgets/loan_request_card.dart';

void main() {
  group('Pemetaan status dari server', () {
    test("status 'selesai' dikenali, bukan dianggap menunggu", () async {
      final service = ApiLoanRequestService(
        client: _ApiClientPalsu(_respons(status: 'selesai')),
        kdUser: 'USR002',
      );

      final hasil = await service.loadSubmissions();

      expect(hasil.isSuccess, isTrue, reason: hasil.errorMessage ?? '');
      expect(hasil.data, hasLength(1));
      expect(
        hasil.data!.single.status,
        LoanRequestStatus.selesai,
        reason: 'pengajuan yang sudah kembali tidak boleh "menunggu"',
      );
      expect(hasil.data!.single.status.label, 'Selesai');
    });

    test("status 'disetujui' dan 'ditolak' tetap terbaca", () async {
      for (final (masuk, harapan) in [
        ('disetujui', LoanRequestStatus.disetujui),
        ('ditolak', LoanRequestStatus.ditolak),
      ]) {
        final service = ApiLoanRequestService(
          client: _ApiClientPalsu(_respons(status: masuk)),
          kdUser: 'USR002',
        );

        final hasil = await service.loadSubmissions();

        expect(hasil.data!.single.status, harapan, reason: 'status $masuk');
      }
    });

    test("status 'menunggu' tetap dianggap menunggu persetujuan", () async {
      final service = ApiLoanRequestService(
        client: _ApiClientPalsu(_respons(status: 'menunggu')),
        kdUser: 'USR002',
      );

      final hasil = await service.loadSubmissions();

      expect(hasil.data!.single.status, LoanRequestStatus.menungguPersetujuan);
    });

    test('tanpa field status dianggap menunggu, bukan error', () async {
      final service = ApiLoanRequestService(
        client: _ApiClientPalsu(_respons(status: null)),
        kdUser: 'USR002',
      );

      final hasil = await service.loadSubmissions();

      expect(hasil.isSuccess, isTrue);
      expect(hasil.data!.single.status, LoanRequestStatus.menungguPersetujuan);
    });
  });

  group('Badge kartu pengajuan', () {
    testWidgets('status selesai menampilkan "Selesai", bukan "Menunggu '
        'Persetujuan"', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LoanRequestCard(
              request: _pengajuan(status: LoanRequestStatus.selesai),
            ),
          ),
        ),
      );

      expect(find.text('Selesai'), findsOneWidget);
      expect(find.text('Menunggu Persetujuan'), findsNothing);
      expect(
        find.text('Pengajuan ini sudah selesai diproses.'),
        findsOneWidget,
      );
    });

    testWidgets('status menunggu tetap menampilkan "Menunggu Persetujuan"', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LoanRequestCard(
              request: _pengajuan(
                status: LoanRequestStatus.menungguPersetujuan,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Menunggu Persetujuan'), findsOneWidget);
      expect(find.text('Selesai'), findsNothing);
    });
  });
}

/// Isi `dt_peminjaman` sesuai bentuk yang dikirim `peminjaman.php` (GET).
///
/// [status] null berarti field `status` tidak dikirim sama sekali.
Map<String, dynamic> _respons({String? status = 'selesai'}) => {
  'success': true,
  'message': 'Peminjaman berhasil dimuat.',
  'data': [
    {
      'kd_peminjaman': 'PJM202610090002',
      'vehicleName': 'Toyota Avanza',
      'kd_kendaraan': 'M001',
      'plateNumber': 'AA 0989 BB',
      'keperluan': 'Kegiatan monitoring lapangan',
      'tujuan': 'artos mall magelang',
      'submittedAt': '09 Oct 2026 14:45',
      'startDate': '09 Oct 2026',
      'returnDate': '09 Oct 2026',
      'status': ?status,
    },
  ],
  'total': 1,
};

LoanRequest _pengajuan({required LoanRequestStatus status}) => LoanRequest(
  number: 'PJM202610090002',
  vehicleName: 'Toyota Avanza',
  vehicleCode: 'M001',
  plateNumber: 'AA 0989 BB',
  purpose: 'Kegiatan monitoring lapangan',
  destination: 'artos mall magelang',
  submittedAt: '09 Oct 2026 14:45',
  borrowDate: '09 Oct 2026',
  returnDate: '09 Oct 2026',
  status: status,
);

/// ApiClient yang tidak pernah menyentuh jaringan: cukup mengembalikan
/// isi respons untuk semua permintaan GET.
class _ApiClientPalsu extends ApiClient {
  _ApiClientPalsu(this._respons);

  final Map<String, dynamic> _respons;

  @override
  Future<Map<String, dynamic>> get(
    String endpoint, {
    Map<String, dynamic>? query,
  }) async => _respons;
}
