import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter_application_plnmobile/models/admin_dashboard.dart';
import 'package:flutter_application_plnmobile/models/app_notification.dart';
import 'package:flutter_application_plnmobile/models/fueling_request.dart';
import 'package:flutter_application_plnmobile/models/loan_request.dart';
import 'package:flutter_application_plnmobile/models/user_loan.dart';
import 'package:flutter_application_plnmobile/models/vehicle.dart';
import 'package:flutter_application_plnmobile/pages/queue_page.dart';
import 'package:flutter_application_plnmobile/pages/trip_completed_page.dart';
import 'package:flutter_application_plnmobile/pages/trip_detail_page.dart';
import 'package:flutter_application_plnmobile/services/api_admin_dashboard_service.dart';
import 'package:flutter_application_plnmobile/services/api_admin_loan_service.dart';
import 'package:flutter_application_plnmobile/services/api_admin_notification_service.dart';
import 'package:flutter_application_plnmobile/services/api_client.dart';
import 'package:flutter_application_plnmobile/services/api_driver_service.dart';
import 'package:flutter_application_plnmobile/services/api_loan_request_service.dart';
import 'package:flutter_application_plnmobile/services/api_user_loan_service.dart';
import 'package:flutter_application_plnmobile/services/api_vehicle_service.dart';
import 'package:flutter_application_plnmobile/state/auth_state.dart';
import 'package:flutter_application_plnmobile/state/loan_state.dart';
import 'package:flutter_application_plnmobile/utils/api_config.dart';
import 'package:flutter_application_plnmobile/widgets/loan_request_card.dart';

void main() {
  group('Penyelarasan dengan database modin (10.4.70.31)', () {
    test('filter kendaraan digunakan mengirim status_kendaraan=W', () async {
      Uri? capturedUri;
      final client = ApiClient(
        client: MockClient((request) async {
          capturedUri = request.url;
          return http.Response(
            jsonEncode({
              'success': true,
              'message': 'Kendaraan berhasil dimuat.',
              'data': [
                {
                  'code': 'M004',
                  'name': 'Avanza',
                  'plateNumber': 'AA 123 BB',
                  'type': 'mobil',
                  'status': 'digunakan',
                  'status_kendaraan': 'W',
                  'energyType': 'bbm',
                  'fuelType': 'pertamax',
                },
              ],
            }),
            200,
          );
        }),
      );

      final result = await ApiVehicleService(client: client).loadVehicles(
        status: VehicleStatus.digunakan,
      );

      expect(capturedUri?.queryParameters['status_kendaraan'], 'W');
      expect(result.isSuccess, isTrue);
      expect(result.data!.single.status, VehicleStatus.digunakan);
    });

    test('loadMyVehicles menyaring kendaraan driver tanpa driver.id memakai driver.php', () async {
      final client = ApiClient(
        client: MockClient((request) async {
          if (request.url.path.endsWith('/kendaraan.php')) {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': [
                  {
                    'code': '1',
                    'name': 'revo x',
                    'plateNumber': 'AA 12345 N',
                    'type': 'motor',
                    'status': 'tersedia',
                    'driver': null,
                  },
                  {
                    'code': '111',
                    'name': 'Wow',
                    'plateNumber': '1212hhh',
                    'type': 'mobil',
                    'status': 'digunakan',
                    'driver': {'nama': 'Joko', 'no_telp': '085727472559'},
                  },
                  {
                    'code': '222',
                    'name': 'mantap',
                    'plateNumber': 'AA 123 Bmw',
                    'type': 'mobil',
                    'status': 'digunakan',
                    'driver': {'nama': 'Joko', 'no_telp': '085727472559'},
                  },
                  {
                    'code': 'M008',
                    'name': 'supraaa',
                    'plateNumber': 'AA 123 Bmw',
                    'type': 'mobil',
                    'status': 'digunakan',
                    'driver': {'nama': 'Yoyon', 'no_telp': '081'},
                  },
                ],
              }),
              200,
            );
          }
          if (request.url.path.endsWith('/driver.php')) {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': [
                  {
                    'id': 'A001',
                    'nama': 'Joko',
                    'no_telp': '085727472559',
                    'status': 'Tersedia',
                    'kd_kendaraan': '111',
                  },
                  {
                    'id': 'UP3.00',
                    'nama': 'Yoyon',
                    'no_telp': '081',
                    'status': 'Tersedia',
                    'kd_kendaraan': 'M008',
                  },
                ],
              }),
              200,
            );
          }
          return http.Response('{}', 404);
        }),
      );

      final result = await ApiDriverVehicleService(client: client)
          .loadMyVehicles(kdDriver: 'A001');

      expect(result.isSuccess, isTrue);
      expect(result.data!.map((v) => v.code).toList(), ['111', '222']);
    });

    test('status selesai pada dashboard_admin dan peminjaman diparsing sebagai AdminLoanStatus.selesai', () async {
      final client = ApiClient(
        client: MockClient((request) async {
          if (request.url.path.endsWith('/dashboard_admin.php')) {
            return http.Response(
              jsonEncode({
                'success': true,
                'statistik': {'peminjaman_mobil': 0, 'peminjaman_motor': 0},
                'kendaraan': {'tersedia': 3, 'digunakan': 7, 'perawatan': 0, 'total': 10},
                'driver': {'tersedia': 3},
                'notifikasi': {'belum_dibaca': 10},
                'peminjaman_terbaru': [
                  {
                    'kd_peminjaman': 'PJM202612020002',
                    'vehicleName': 'Mobil - mantap',
                    'vehicleType': 'mobil',
                    'dateTime': '02 Dec 2026, 08:38',
                    'status': 'selesai',
                  },
                ],
              }),
              200,
            );
          }
          return http.Response(
            jsonEncode({
              'success': true,
              'data': [
                {
                  'kd_peminjaman': 'PJM202612020002',
                  'kd_kendaraan': '222',
                  'vehicleName': 'mantap',
                  'plateNumber': 'AA 123 Bmw',
                  'vehicleType': 'mobil',
                  'borrowerName': 'Budi Santoso',
                  'borrowerPhone': '087999999999',
                  'startDate': '02 Dec 2026',
                  'startTime': '08:38',
                  'returnDate': '02 Dec 2026',
                  'returnTime': '-',
                  'tujuan': 'Artos',
                  'status': 'selesai',
                  'status_kode': 'S',
                },
              ],
            }),
            200,
          );
        }),
      );

      final dash = await ApiAdminDashboardService(client: client).load();
      expect(dash.isSuccess, isTrue);
      expect(dash.data!.peminjamanTerbaru.single.status, AdminLoanStatus.selesai);

      final loans = await ApiAdminLoanService(client: client).loadLoans();
      expect(loans.isSuccess, isTrue);
      expect(loans.data!.single.status, AdminLoanStatus.selesai);
    });

    test('URL uploads lama flutterpln-main/server/uploads dinormalisasi ke flutterpln_api/uploads', () {
      const legacy =
          'http://10.4.70.31/flutterpln-main/server/uploads/bukti_20261123023810_e0284a9c.jpg';
      const expected =
          'http://10.4.70.31/flutterpln_api/uploads/bukti_20261123023810_e0284a9c.jpg';

      expect(ApiConfig.urlFotoUpload(legacy), expected);
      expect(ApiConfig.urlFotoProfil(legacy), expected);
    });

    test('notifikasi admin memisahkan tanggal dan jam format server', () async {
      final client = ApiClient(
        client: MockClient((request) async {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': [
                {
                  'id': 'NOT1',
                  'title': 'Perjalanan Selesai',
                  'description': 'Selesai',
                  'time': '02 Dec 2026 - 09.46 WIB',
                  'isRead': false,
                },
              ],
            }),
            200,
          );
        }),
      );

      final res = await ApiAdminNotificationService(client: client).load();
      expect(res.isSuccess, isTrue);
      expect(res.data!.single.date, '02 Dec 2026');
      expect(res.data!.single.time, '09.46 WIB');
    });

    test('JenisBbm.dariKendaraan mendukung Pertamax Turbo BBM003', () {
      final bbm = JenisBbm.dariKendaraan('Pertamax Turbo');
      expect(bbm.kode, 'BBM003');
      expect(bbm.harga, 19600);
    });
  });

  group('Keterangan penolakan di halaman User', () {
    tearDown(() {
      ApiUserLoanService.testFactory = null;
    });

    test('ApiUserLoanService dan ApiLoanRequestService membaca catatan penolakan', () async {
      final client = ApiClient(
        client: MockClient((request) async {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': [
                {
                  'kd_peminjaman': 'PJM202612020099',
                  'kd_user': 'USR002',
                  'kd_kendaraan': '111',
                  'vehicleName': 'Wow',
                  'vehicleCode': '111',
                  'plateNumber': '1212hhh',
                  'vehicleType': 'mobil',
                  'borrowerName': 'Budi Santoso',
                  'borrowerPhone': '087999999999',
                  'startDate': '02 Dec 2026',
                  'startTime': '09:00',
                  'returnDate': '02 Dec 2026',
                  'returnTime': '15:00',
                  'tujuan': 'Semarang',
                  'keperluan': 'Rapat',
                  'submittedAt': '02 Dec 2026 08:00',
                  'status': 'ditolak',
                  'status_kode': 'T',
                  'catatan': 'Kendaraan sedang dipakai dinas luar kota.',
                },
              ],
            }),
            200,
          );
        }),
      );

      final loanRes = await ApiUserLoanService(
        client: client,
        kdUser: 'USR002',
      ).loadActiveLoan();
      expect(loanRes.isSuccess, isTrue);
      expect(loanRes.data!.status, UserLoanStatus.ditolak);
      expect(
        loanRes.data!.catatan,
        'Kendaraan sedang dipakai dinas luar kota.',
      );

      final reqRes = await ApiLoanRequestService(
        client: client,
        kdUser: 'USR002',
      ).loadSubmissions();
      expect(reqRes.isSuccess, isTrue);
      expect(reqRes.data!.single.status, LoanRequestStatus.ditolak);
      expect(
        reqRes.data!.single.catatan,
        'Kendaraan sedang dipakai dinas luar kota.',
      );
    });

    testWidgets('QueuePage dan TripDetailPage menampilkan keterangan penolakan Admin', (tester) async {
      const rejectedLoan = UserLoan(
        kdPeminjaman: 'PJM-TOLAK-1',
        vehicle: Vehicle(
          name: 'Wow',
          code: '111',
          plateNumber: '1212hhh',
          type: VehicleType.mobil,
          status: VehicleStatus.tersedia,
          imageAsset: 'assets/img/mobil.png',
        ),
        borrowerName: 'Budi Santoso',
        borrowerPhone: '087999999999',
        startDate: '02 Dec 2026',
        startTime: '09:00',
        returnDate: '02 Dec 2026',
        returnTime: '15:00',
        destination: 'Semarang',
        status: UserLoanStatus.ditolak,
        catatan: 'Driver tidak tersedia di jam tersebut.',
      );

      final client = ApiClient(
        client: MockClient((request) async {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': [
                {
                  'kd_peminjaman': 'PJM-TOLAK-1',
                  'kd_user': 'USR002',
                  'kd_kendaraan': '111',
                  'vehicleName': 'Wow',
                  'vehicleCode': '111',
                  'plateNumber': '1212hhh',
                  'vehicleType': 'mobil',
                  'borrowerName': 'Budi Santoso',
                  'borrowerPhone': '087999999999',
                  'startDate': '02 Dec 2026',
                  'startTime': '09:00',
                  'returnDate': '02 Dec 2026',
                  'returnTime': '15:00',
                  'tujuan': 'Semarang',
                  'status': 'ditolak',
                  'status_kode': 'T',
                  'catatan': 'Driver tidak tersedia di jam tersebut.',
                },
              ],
            }),
            200,
          );
        }),
      );
      ApiUserLoanService.testFactory = (kdUser) =>
          ApiUserLoanService(client: client, kdUser: kdUser);

      final loanState = LoanState()..activeLoan = rejectedLoan;

      await tester.pumpWidget(
        MaterialApp(
          home: AuthStateScope(
            state: AuthState(),
            child: LoanStateScope(
              state: loanState,
              child: const QueuePage(kdPeminjaman: 'PJM-TOLAK-1'),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Keterangan Penolakan'), findsOneWidget);
      expect(find.text('Driver tidak tersedia di jam tersebut.'), findsOneWidget);
      expect(find.text('Pengajuan Ditolak'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: AuthStateScope(
            state: AuthState(),
            child: LoanStateScope(
              state: loanState,
              child: const TripDetailPage(loan: rejectedLoan),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Keterangan Penolakan'), findsOneWidget);
      expect(find.text('Driver tidak tersedia di jam tersebut.'), findsOneWidget);
    });

    testWidgets('LoanRequestCard dan TripCompletedPage menampilkan keterangan penolakan', (tester) async {
      const req = LoanRequest(
        number: 'PJM-TOLAK-2',
        vehicleName: 'Mobil - Wow',
        vehicleCode: '111',
        plateNumber: '1212hhh',
        purpose: 'Dinas',
        destination: 'Semarang',
        submittedAt: '02 Dec 2026, 08:00',
        borrowDate: '02 Dec 2026',
        returnDate: '02 Dec 2026',
        status: LoanRequestStatus.ditolak,
        catatan: 'Jadwal bentrok dengan agenda pimpinan.',
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: LoanRequestCard(request: req),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(
        find.textContaining('Jadwal bentrok dengan agenda pimpinan.'),
        findsOneWidget,
      );

      final client = ApiClient(
        client: MockClient((request) async {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': [
                {
                  'kd_peminjaman': 'PJM-TOLAK-2',
                  'kd_user': 'USR002',
                  'kd_kendaraan': '111',
                  'vehicleName': 'Wow',
                  'vehicleCode': '111',
                  'plateNumber': '1212hhh',
                  'vehicleType': 'mobil',
                  'borrowerName': 'Budi Santoso',
                  'borrowerPhone': '087999999999',
                  'startDate': '02 Dec 2026',
                  'startTime': '09:00',
                  'returnDate': '02 Dec 2026',
                  'returnTime': '15:00',
                  'tujuan': 'Semarang',
                  'status': 'ditolak',
                  'status_kode': 'T',
                  'catatan': 'Jadwal bentrok dengan agenda pimpinan.',
                },
              ],
            }),
            200,
          );
        }),
      );
      ApiUserLoanService.testFactory = (kdUser) =>
          ApiUserLoanService(client: client, kdUser: kdUser);

      final notif = AppNotification(
        id: 'NTF-1',
        type: NotificationType.pengajuanDitolak,
        title: 'Peminjaman Ditolak',
        description: 'Pengajuan peminjaman Wow Anda ditolak.',
        time: '02 Dec 2026 - 09.00 WIB',
        isRead: false,
        kdPeminjaman: 'PJM-TOLAK-2',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: AuthStateScope(
            state: AuthState(),
            child: TripCompletedPage(notification: notif),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Keterangan Penolakan'), findsOneWidget);
      expect(
        find.text('Jadwal bentrok dengan agenda pimpinan.'),
        findsOneWidget,
      );
      expect(find.text('Lihat Detail Peminjaman'), findsOneWidget);

      // Pastikan suffix "Catatan: ..." pada deskripsi notifikasi tidak diduplikasi
      // dan tata letak kartu kendaraan tidak overflow di layar sempit (320x480).
      final notifDenganCatatan = AppNotification(
        id: 'NTF-2',
        type: NotificationType.pengajuanDitolak,
        title: 'Peminjaman Ditolak',
        description:
            'Pengajuan peminjaman BMW Anda ditolak. Catatan: sedang kendala',
        time: '02 Dec 2026 - 10.57 WIB',
        isRead: false,
        kdPeminjaman: 'PJM-TOLAK-3',
        vehicle: const NotificationVehicle(
          type: 'BMW',
          plateNumber: 'AA 123 HAH',
          brand: 'Goodrich BMW',
        ),
      );
      ApiUserLoanService.testFactory = (kdUser) => ApiUserLoanService(
        client: ApiClient(
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({'success': true, 'data': []}),
              200,
            ),
          ),
        ),
        kdUser: kdUser,
      );

      await tester.binding.setSurfaceSize(const Size(320, 480));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: AuthStateScope(
            state: AuthState(),
            child: TripCompletedPage(notification: notifDenganCatatan),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Pengajuan peminjaman BMW Anda ditolak.'),
        findsOneWidget,
      );
      expect(find.text('Keterangan Penolakan'), findsOneWidget);
      expect(find.text('sedang kendala'), findsOneWidget);
      expect(
        find.textContaining('Catatan: sedang kendala'),
        findsNothing,
      );
      expect(find.text('Informasi Kendaraan'), findsOneWidget);
      expect(find.text('AA 123 HAH'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
