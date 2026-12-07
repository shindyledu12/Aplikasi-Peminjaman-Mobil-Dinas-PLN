// Pengujian "Aktivitas Terakhir", yang sekarang menggabungkan tiga sumber
// dari database: peminjaman kendaraan (`dt_peminjaman`), pengisian BBM
// (`dt_transaksi_bbm`), dan pengisian daya listrik (`dt_transaksi_charging`).
//
// Server mengirim `kind` dan `detail` untuk tiap baris; aplikasi harus
// menerjemahkannya, menampilkan ikon yang benar, dan membuka DETAIL baris
// yang diketuk — bukan daftar riwayat — memakai kode aktivitas baris itu
// sebagai parameter halaman tujuan.
//
// Pengujian juga menutup tiga aturan utama fitur ini:
// 1. Beranda menampilkan sebanyak aktivitas yang muat di layar, bukan
//    selalu dua baris.
// 2. "Lihat Semua" membuka halaman seluruh riwayat, bukan daftar pendek.
// 3. Detail satu aktivitas hanya berisi data aktivitas itu, dicari lewat
//    kode transaksinya, termasuk ketika tanggalnya sama dengan aktivitas
//    lain.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter_application_plnmobile/models/history_models.dart';
import 'package:flutter_application_plnmobile/models/recent_activity.dart';
import 'package:flutter_application_plnmobile/pages/energy_transaction_detail_page.dart';
import 'package:flutter_application_plnmobile/pages/history_page.dart';
import 'package:flutter_application_plnmobile/pages/home_page.dart';
import 'package:flutter_application_plnmobile/pages/queue_page.dart';
import 'package:flutter_application_plnmobile/pages/recent_activity_page.dart';
import 'package:flutter_application_plnmobile/pages/trip_detail_page.dart';
import 'package:flutter_application_plnmobile/services/api_client.dart';
import 'package:flutter_application_plnmobile/services/api_energy_transaction_service.dart';
import 'package:flutter_application_plnmobile/services/api_recent_activity_service.dart';
import 'package:flutter_application_plnmobile/state/loan_state.dart';
import 'package:flutter_application_plnmobile/widgets/activity_status_badge.dart';

import 'helpers/fake_data_services.dart';

/// Balasan `aktivitas.php` dengan ketiga jenis aktivitas, ditiru dari
/// bentuk aslinya di server.
const String _balasanServer = '''
{
  "success": true,
  "message": "Aktivitas berhasil dimuat.",
  "data": [
    {
      "title": "Hari ini, 13 Oct 2026",
      "items": [
        {
          "id": "PJM202610130001",
          "vehicleName": "supra super",
          "plateNumber": "AA 0989 PP",
          "destination": "Gd. Fakultas Teknik UNIMMA",
          "type": "motor",
          "dateTime": "13 Oct 2026, 08:20",
          "status": "selesai",
          "status_kode": "S",
          "kind": "peminjaman",
          "detail": ""
        },
        {
          "id": "CHG20261013003",
          "kdKendaraan": "MT01",
          "vehicleName": "Alva N3",
          "plateNumber": "B 334 CC",
          "destination": "Pengisian Daya Listrik R1/900 di Salaman",
          "type": "motor",
          "dateTime": "13 Oct 2026, 02:31",
          "status": "selesai",
          "status_kode": "-",
          "kind": "listrik",
          "detail": "Pengisian listrik R1/900 33 kWh (Rp44.616)"
        }
      ]
    },
    {
      "title": "Okt 2026",
      "items": [
        {
          "id": "TRX003",
          "kdKendaraan": "M001",
          "vehicleName": "M001",
          "plateNumber": "-",
          "destination": "Pengisian PERTAMAX di Jl. Ahmad Yani",
          "type": "mobil",
          "dateTime": "07 Oct 2026, 11:20",
          "status": "selesai",
          "status_kode": "-",
          "kind": "bbm",
          "detail": "Pengisian PERTAMAX 10 L (Rp155.200)"
        }
      ]
    }
  ],
  "total": 3
}
''';

/// Balasan lama yang belum punya `kind` dan `detail`.
const String _balasanLama = '''
{
  "success": true,
  "message": "Aktivitas berhasil dimuat.",
  "data": [
    {
      "title": "Okt 2026",
      "items": [
        {
          "id": "PJM202610060001",
          "vehicleName": "supra super",
          "plateNumber": "AA 0989 PP",
          "destination": "artos mall magelang",
          "type": "motor",
          "dateTime": "06 Oct 2026, 09:24",
          "status": "selesai",
          "status_kode": "S"
        }
      ]
    }
  ],
  "total": 1
}
''';

const RecentActivity _peminjaman = RecentActivity(
  id: 'PJM202610130001',
  vehicleName: 'supra super',
  plateNumber: 'AA 0989 PP',
  destination: 'Gd. Fakultas Teknik UNIMMA',
  dateTime: '13 Oct 2026, 08:20',
  status: RecentActivityStatus.disetujui,
  jenis: RecentActivityJenis.motor,
);

const RecentActivity _bbm = RecentActivity(
  id: 'TRX001',
  vehicleName: 'Alva N3',
  plateNumber: 'B 334 CC',
  dateTime: '07 Oct 2026, 04:26',
  status: RecentActivityStatus.selesai,
  jenis: RecentActivityJenis.motor,
  jenisAktivitas: RecentActivityJenisAktivitas.bbm,
  detail: 'Pengisian PERTAMAX 10 L (Rp155.200)',
  kdKendaraan: 'MT01',
);

const RecentActivity _listrik = RecentActivity(
  id: 'CHG20261013003',
  vehicleName: 'Alva N3',
  plateNumber: 'B 334 CC',
  dateTime: '13 Oct 2026, 02:31',
  status: RecentActivityStatus.selesai,
  jenis: RecentActivityJenis.motor,
  jenisAktivitas: RecentActivityJenisAktivitas.listrik,
  detail: 'Pengisian listrik R1/900 33 kWh (Rp44.616)',
  kdKendaraan: 'MT01',
);

/// Peminjaman kedua pada tanggal yang sama dengan [_peminjaman], supaya
/// tes bisa memastikan keduanya dibedakan lewat nomor peminjamannya.
const RecentActivity _peminjamanSelesai = RecentActivity(
  id: 'PJM202610130002',
  vehicleName: 'Alva N3',
  plateNumber: 'B 334 CC',
  dateTime: '13 Oct 2026, 08:20',
  status: RecentActivityStatus.selesai,
  jenis: RecentActivityJenis.motor,
);

/// Baris tanpa nomor peminjaman: tidak ada kunci untuk membuka detail.
const RecentActivity _tanpaNomor = RecentActivity(
  vehicleName: 'Toyota Avanza',
  dateTime: '13 Oct 2026, 08:20',
  status: RecentActivityStatus.selesai,
);

/// Aktivitas cukup banyak untuk menguji section Beranda: sepuluh baris dari
/// enam tanggal berbeda, jadi pasti lebih dari dua dan lebih tinggi dari
/// satu layar.
const List<RecentActivity> _banyakAktivitas = <RecentActivity>[
  RecentActivity(
    id: 'TRX010',
    vehicleName: 'Alva N3',
    dateTime: '13 Oct 2026, 02:31',
    status: RecentActivityStatus.selesai,
    jenis: RecentActivityJenis.motor,
    jenisAktivitas: RecentActivityJenisAktivitas.listrik,
  ),
  RecentActivity(
    id: 'PJM202610120001',
    vehicleName: 'Alva N3',
    dateTime: '12 Oct 2026, 09:49',
    status: RecentActivityStatus.selesai,
    jenis: RecentActivityJenis.motor,
  ),
  RecentActivity(
    id: 'TRX009',
    vehicleName: 'Alva N3',
    dateTime: '07 Oct 2026, 11:20',
    status: RecentActivityStatus.selesai,
    jenis: RecentActivityJenis.motor,
    jenisAktivitas: RecentActivityJenisAktivitas.bbm,
  ),
  RecentActivity(
    id: 'TRX008',
    vehicleName: 'Alva N3',
    dateTime: '07 Oct 2026, 05:32',
    status: RecentActivityStatus.selesai,
    jenis: RecentActivityJenis.motor,
    jenisAktivitas: RecentActivityJenisAktivitas.bbm,
  ),
  RecentActivity(
    id: 'TRX007',
    vehicleName: 'Alva N3',
    dateTime: '07 Oct 2026, 04:26',
    status: RecentActivityStatus.selesai,
    jenis: RecentActivityJenis.motor,
    jenisAktivitas: RecentActivityJenisAktivitas.bbm,
  ),
  RecentActivity(
    id: 'PJM202610060002',
    vehicleName: 'Alva N3',
    dateTime: '06 Oct 2026, 14:02',
    status: RecentActivityStatus.selesai,
    jenis: RecentActivityJenis.motor,
  ),
  RecentActivity(
    id: 'TRX006',
    vehicleName: 'Alva N3',
    dateTime: '05 Oct 2026, 08:15',
    status: RecentActivityStatus.selesai,
    jenis: RecentActivityJenis.motor,
    jenisAktivitas: RecentActivityJenisAktivitas.bbm,
  ),
  RecentActivity(
    id: 'TRX005',
    vehicleName: 'Alva N3',
    dateTime: '28 Sep 2026, 10:05',
    status: RecentActivityStatus.selesai,
    jenis: RecentActivityJenis.motor,
    jenisAktivitas: RecentActivityJenisAktivitas.bbm,
  ),
  RecentActivity(
    id: 'PJM202609250003',
    vehicleName: 'Alva N3',
    dateTime: '25 Sep 2026, 13:40',
    status: RecentActivityStatus.selesai,
    jenis: RecentActivityJenis.motor,
  ),
  RecentActivity(
    id: 'TRX004',
    vehicleName: 'Alva N3',
    dateTime: '20 Sep 2026, 07:55',
    status: RecentActivityStatus.selesai,
    jenis: RecentActivityJenis.motor,
    jenisAktivitas: RecentActivityJenisAktivitas.bbm,
  ),
];

/// Tanggal aktivitas paling lama pada [_banyakAktivitas], dipakai untuk
/// memastikan baris terbawah ikut ter-scroll bersama halaman.
const String _tanggalTerlama = '20 Sep 2026, 07:55';

/// Mencatat halaman yang didorong oleh Navigator supaya bisa dipastikan
/// baris pengisian tidak membuka halaman peminjaman.
class _PengamatRute extends NavigatorObserver {
  final List<String> rute = <String>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    rute.add(route.settings.name ?? route.runtimeType.toString());
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    rute.removeLast();
  }
}

void main() {
  setUpAll(useFakeDataServices);
  tearDownAll(useRealDataServices);

  group('RecentActivityJenisAktivitas', () {
    test('kode server diterjemahkan, nilai lama tetap peminjaman', () {
      expect(
        RecentActivityJenisAktivitas.fromLabel('bbm'),
        RecentActivityJenisAktivitas.bbm,
      );
      expect(
        RecentActivityJenisAktivitas.fromLabel('LISTRIK'),
        RecentActivityJenisAktivitas.listrik,
      );
      expect(
        RecentActivityJenisAktivitas.fromLabel(''),
        RecentActivityJenisAktivitas.peminjaman,
        reason: 'balasan server lama tanpa kind tidak boleh rusak',
      );
      expect(
        RecentActivityJenisAktivitas.fromLabel('peminjaman'),
        RecentActivityJenisAktivitas.peminjaman,
      );
    });

    test('label dipakai untuk mengenali baris di daftar', () {
      expect(RecentActivityJenisAktivitas.bbm.label, 'Pengisian BBM');
      expect(RecentActivityJenisAktivitas.listrik.label, 'Pengisian Listrik');
      expect(RecentActivityJenisAktivitas.peminjaman.label, 'Peminjaman');
    });
  });

  group('RecentActivity.bisaDibuka', () {
    test('hanya peminjaman dengan nomor yang bisa dibuka', () {
      expect(_peminjaman.bisaDibuka, isTrue);
      expect(_peminjaman.peminjaman, isTrue);
      expect(_bbm.bisaDibuka, isFalse);
      expect(_bbm.peminjaman, isFalse);
      expect(_listrik.bisaDibuka, isFalse);
      expect(
        const RecentActivity(
          vehicleName: 'Tanpa Kode',
          dateTime: '13 Oct 2026, 08:20',
          status: RecentActivityStatus.menunggu,
        ).bisaDibuka,
        isFalse,
        reason: 'peminjaman tanpa nomor tidak bisa dibuka pakai nomor',
      );
    });
  });

  group('ikon baris aktivitas', () {
    test('peminjaman mobil/motor, BBM pompa, listrik petir', () {
      expect(activityIcon(_peminjaman), Icons.two_wheeler);
      expect(
        activityIcon(
          const RecentActivity(
            vehicleName: 'Toyota Avanza',
            dateTime: '13 Oct 2026, 08:20',
            status: RecentActivityStatus.selesai,
          ),
        ),
        Icons.directions_car,
      );
      expect(activityIcon(_bbm), Icons.local_gas_station);
      expect(activityIcon(_listrik), Icons.bolt);
    });
  });

  group('ApiRecentActivityService', () {
    test('menerjemahkan ketiga jenis aktivitas dari server', () async {
      final MockClient klien = MockClient((request) async {
        expect(request.url.path, endsWith('/aktivitas.php'));

        return http.Response(
          _balasanServer,
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      });

      final ApiRecentActivityService service = ApiRecentActivityService(
        client: ApiClient(client: klien),
      );

      final DataResult<List<RecentActivityGroup>> hasil = await service.load();

      expect(hasil.isError, isFalse);

      final List<RecentActivity> items = <RecentActivity>[
        for (final RecentActivityGroup grup in hasil.data!) ...grup.items,
      ];

      expect(items, hasLength(3));
      expect(items[0].jenisAktivitas, RecentActivityJenisAktivitas.peminjaman);
      expect(items[0].bisaDibuka, isTrue);
      expect(items[1].jenisAktivitas, RecentActivityJenisAktivitas.listrik);
      expect(items[1].detail, 'Pengisian listrik R1/900 33 kWh (Rp44.616)');
      expect(items[1].bisaDibuka, isFalse);
      expect(items[2].jenisAktivitas, RecentActivityJenisAktivitas.bbm);
      expect(items[2].detail, 'Pengisian PERTAMAX 10 L (Rp155.200)');

      // Kode kendaraan pada transaksinya ikut terbaca untuk filter riwayat
      // (TRX003 memakai kode M001 karena kendaraannya sudah dihapus).
      expect(items[1].kdKendaraan, 'MT01');
      expect(items[2].kdKendaraan, 'M001');

      // Pengisian tetap berstatus selesai karena transaksinya memang sudah
      // tersimpan penuh di database.
      expect(items[2].status, RecentActivityStatus.selesai);
    });

    test('balasan lama tanpa kind tetap terbaca sebagai peminjaman', () async {
      final MockClient klien = MockClient(
        (request) async => http.Response(
          _balasanLama,
          200,
          headers: <String, String>{'content-type': 'application/json'},
        ),
      );

      final ApiRecentActivityService service = ApiRecentActivityService(
        client: ApiClient(client: klien),
      );

      final DataResult<List<RecentActivityGroup>> hasil = await service.load();
      final RecentActivity pertama = hasil.data!.single.items.single;

      expect(pertama.jenisAktivitas, RecentActivityJenisAktivitas.peminjaman);
      expect(pertama.detail, '');
      expect(pertama.bisaDibuka, isTrue);
      expect(
        pertama.kdKendaraan,
        '',
        reason: 'balasan lama tanpa kdKendaraan berarti tanpa filter',
      );
    });
  });

  group('halaman Aktivitas Terakhir', () {
    late _PengamatRute pengamat;

    Future<void> buka(WidgetTester tester) async {
      pengamat = _PengamatRute();

      await tester.pumpWidget(
        LoanStateScope(
          state: LoanState(),
          child: MaterialApp(
            navigatorObservers: <NavigatorObserver>[pengamat],
            home: const RecentActivityPage(
              groups: <RecentActivityGroup>[
                RecentActivityGroup(
                  title: 'Hari ini, 13 Oct 2026',
                  items: <RecentActivity>[_peminjaman, _listrik, _bbm],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('baris pengisian menampilkan ikon dan ringkasannya', (
      tester,
    ) async {
      await buka(tester);

      expect(
        find.text('Pengisian listrik R1/900 33 kWh (Rp44.616)'),
        findsOneWidget,
      );
      expect(find.text('Pengisian PERTAMAX 10 L (Rp155.200)'), findsOneWidget);
      expect(find.byIcon(Icons.local_gas_station), findsOneWidget);
      expect(find.byIcon(Icons.bolt), findsOneWidget);
      expect(find.byIcon(Icons.two_wheeler), findsOneWidget);
    });

    testWidgets('baris BBM membuka detail satu transaksi, bukan riwayat', (
      tester,
    ) async {
      await buka(tester);

      // Route awal MaterialApp tidak dihitung; yang dicek hanya halaman
      // yang terbuka karena baris aktivitas diketuk.
      pengamat.rute.clear();

      await tester.tap(find.text('Pengisian PERTAMAX 10 L (Rp155.200)'));
      await tester.pumpAndSettle();

      expect(pengamat.rute, hasLength(1));
      expect(find.byType(EnergyTransactionDetailPage), findsOneWidget);

      // Halaman daftar riwayat tidak boleh jadi pengganti detail.
      expect(find.byType(HistoryPage), findsNothing);
      expect(find.byType(RecentActivityPage), findsNothing);
      expect(find.byType(QueuePage), findsNothing);
    });

    testWidgets('baris listrik membuka detail satu transaksi listrik', (
      tester,
    ) async {
      await buka(tester);
      pengamat.rute.clear();

      await tester.tap(find.text('Pengisian listrik R1/900 33 kWh (Rp44.616)'));
      await tester.pumpAndSettle();

      expect(find.byType(EnergyTransactionDetailPage), findsOneWidget);
      expect(find.byType(HistoryPage), findsNothing);

      // Judul halaman menyesuaikan jenis pengisian.
      expect(find.text('Detail Pengisian Listrik'), findsOneWidget);
      expect(find.text('Detail Pengisian BBM'), findsNothing);
    });

    testWidgets('kode aktivitas baris itu yang dikirim ke halaman detail', (
      tester,
    ) async {
      await buka(tester);
      pengamat.rute.clear();

      await tester.tap(find.text('Pengisian PERTAMAX 10 L (Rp155.200)'));
      await tester.pumpAndSettle();

      // Parameter halaman detail dibaca dari kode transaksi baris yang
      // diketuk, bukan dari indeks daftar dan bukan dari kode baris lain.
      final EnergyTransactionDetailPage halaman = tester
          .widget<EnergyTransactionDetailPage>(
            find.byType(EnergyTransactionDetailPage),
          );
      expect(halaman.idTransaksi, 'TRX001');
      expect(halaman.type, HistoryEnergyType.bbm);
      expect(halaman.kdKendaraan, 'MT01');

      // Kode transaksi ikut tampil di halaman detail.
      expect(find.text('TRX001'), findsOneWidget);
    });

    testWidgets('dua peminjaman pada tanggal sama tetap dibedakan', (
      tester,
    ) async {
      // Dua peminjaman pada tanggal yang sama tetap dua baris terpisah,
      // masing-masing dengan nomor peminjamannya sendiri.
      pengamat = _PengamatRute();

      await tester.pumpWidget(
        LoanStateScope(
          state: LoanState(),
          child: MaterialApp(
            navigatorObservers: <NavigatorObserver>[pengamat],
            home: const RecentActivityPage(
              groups: <RecentActivityGroup>[
                RecentActivityGroup(
                  title: 'Hari ini, 13 Oct 2026',
                  items: <RecentActivity>[_peminjaman, _peminjamanSelesai],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      pengamat.rute.clear();

      // Baris kedua: peminjaman selesai pada tanggal yang sama. Namanya
      // berbeda dari baris pertama, jadi barisnya bisa diketuk tepat.
      expect(find.text('Alva N3'), findsOneWidget);
      await tester.tap(find.text('Alva N3'));
      await tester.pumpAndSettle();

      expect(find.byType(TripDetailPage), findsOneWidget);
      expect(find.byType(QueuePage), findsNothing);
      expect(find.byType(RecentActivityPage), findsNothing);
      expect(
        tester.widget<TripDetailPage>(find.byType(TripDetailPage)).kdPeminjaman,
        'PJM202610130002',
        reason: 'detail memakai nomor peminjaman baris yang diketuk',
      );
    });

    testWidgets('baris peminjaman tanpa nomor tidak bisa dibuka', (
      tester,
    ) async {
      pengamat = _PengamatRute();

      await tester.pumpWidget(
        LoanStateScope(
          state: LoanState(),
          child: MaterialApp(
            navigatorObservers: <NavigatorObserver>[pengamat],
            home: const RecentActivityPage(
              groups: <RecentActivityGroup>[
                RecentActivityGroup(
                  title: 'Apr 2026',
                  items: <RecentActivity>[_tanpaNomor],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      pengamat.rute.clear();
      await tester.tap(find.text('Toyota Avanza'));
      await tester.pumpAndSettle();

      expect(pengamat.rute, isEmpty);
      expect(find.byType(RecentActivityPage), findsOneWidget);
    });

    testWidgets('peminjaman yang belum selesai tetap membuka Antrean Saya', (
      tester,
    ) async {
      await buka(tester);
      pengamat.rute.clear();

      await tester.tap(find.text('supra super'));
      await tester.pumpAndSettle();

      expect(pengamat.rute, hasLength(1));
      expect(find.byType(QueuePage), findsOneWidget);
      expect(find.byType(HistoryPage), findsNothing);
      expect(find.byType(EnergyTransactionDetailPage), findsNothing);
    });
  });

  group('Beranda', () {
    testWidgets('section aktivitas menampilkan lebih dari dua baris', (
      tester,
    ) async {
      final _AktivitasBanyak service = await _bukaBeranda(
        tester,
        service: _AktivitasBanyak(),
      );

      // Beranda meminta sebanyak yang muat di layar, bukan dua baris tetap.
      expect(service.maxDiminta, greaterThan(2));

      // Semua baris yang diminta ikut dirender ke bawah, masing-masing
      // dengan tanggalnya sendiri (tidak ada baris yang menggandakan
      // aktivitas lain).
      final int tampil = _banyakAktivitas
          .where(
            (RecentActivity a) => find.text(a.dateTime).evaluate().isNotEmpty,
          )
          .length;
      expect(tampil, greaterThan(2));
      expect(find.text('20 Sep 2026, 07:55'), findsOneWidget);
    });

    testWidgets('daftar aktivitas bisa di-scroll bersama halaman Beranda', (
      tester,
    ) async {
      await _bukaBeranda(tester, service: _AktivitasBanyak());

      final ScrollableState halaman = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byType(HomePage),
              matching: find.byType(Scrollable),
            )
            .first,
      );

      // Isi halaman lebih tinggi dari layarnya, jadi bisa digulir.
      expect(halaman.position.maxScrollExtent, greaterThan(0));

      // Baris paling lama awalnya di bawah layar.
      expect(
        tester.getTopLeft(find.text(_tanggalTerlama)).dy,
        greaterThan(852),
        reason: 'baris paling lama belum masuk layar sebelum digulir',
      );

      await tester.drag(
        find.byType(HomePage),
        const Offset(0, -400),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();

      // Setelah digulir, baris yang sama ikut naik: daftar aktivitas
      // berada di dalam halaman Beranda, bukan di daftar terpisah.
      expect(tester.getTopLeft(find.text(_tanggalTerlama)).dy, lessThan(852));
      expect(find.text('Aktivitas Terakhir'), findsOneWidget);
    });

    testWidgets('jumlah baris yang diminta mengikuti tinggi layar', (
      tester,
    ) async {
      final _AktivitasBanyak service = _AktivitasBanyak();
      final RecentActivityService Function(String? kdUser)? sebelumnya =
          ApiRecentActivityService.testFactory;
      ApiRecentActivityService.testFactory = (_) => service;
      addTearDown(() => ApiRecentActivityService.testFactory = sebelumnya);

      // Layar pendek → jumlah baris yang diminta ikut turun, tapi tidak
      // pernah kembali ke dua baris.
      await tester.binding.setSurfaceSize(const Size(320, 480));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        LoanStateScope(
          state: LoanState(),
          child: const MaterialApp(home: HomePage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(service.maxDiminta, isNotNull);
      expect(
        service.maxDiminta,
        greaterThanOrEqualTo(RecentActivityService.minimalAktivitas),
      );

      // Layar yang jauh lebih tinggi meminta lebih banyak baris.
      await tester.binding.setSurfaceSize(const Size(393, 1400));
      await tester.pumpAndSettle();

      expect(
        service.maxDiminta,
        greaterThan(RecentActivityService.minimalAktivitas),
      );
    });

    testWidgets('baris pengisian di Beranda membuka detail transaksinya', (
      tester,
    ) async {
      final RecentActivityService Function(String? kdUser)? sebelumnya =
          ApiRecentActivityService.testFactory;
      ApiRecentActivityService.testFactory = (_) => const _AktivitasBBM();

      try {
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          LoanStateScope(
            state: LoanState(),
            child: const MaterialApp(home: HomePage()),
          ),
        );
        await tester.pumpAndSettle();

        final Finder baris = find.text('Pengisian PERTAMAX 10 L (Rp155.200)');
        await tester.ensureVisible(baris);
        await tester.pumpAndSettle();
        await tester.tap(baris);
        await tester.pumpAndSettle();

        // Ketukan baris pengisian membuka detail SATU transaksi, bukan
        // halaman riwayat.
        expect(find.byType(EnergyTransactionDetailPage), findsOneWidget);
        expect(find.byType(HistoryPage), findsNothing);
        expect(find.byType(RecentActivityPage), findsNothing);
        expect(find.byType(QueuePage), findsNothing);

        final EnergyTransactionDetailPage detail = tester
            .widget<EnergyTransactionDetailPage>(
              find.byType(EnergyTransactionDetailPage),
            );
        expect(detail.idTransaksi, 'TRX001');
        expect(detail.type, HistoryEnergyType.bbm);
        expect(detail.kdKendaraan, 'MT01');
      } finally {
        ApiRecentActivityService.testFactory = sebelumnya;
      }
    });

    testWidgets('tombol kembali dari detail ke halaman sebelumnya', (
      tester,
    ) async {
      final RecentActivityService Function(String? kdUser)? sebelumnya =
          ApiRecentActivityService.testFactory;
      ApiRecentActivityService.testFactory = (_) => const _AktivitasBBM();

      try {
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          LoanStateScope(
            state: LoanState(),
            child: const MaterialApp(home: HomePage()),
          ),
        );
        await tester.pumpAndSettle();

        final Finder baris = find.text('Pengisian PERTAMAX 10 L (Rp155.200)');
        await tester.ensureVisible(baris);
        await tester.pumpAndSettle();
        await tester.tap(baris);
        await tester.pumpAndSettle();
        expect(find.byType(EnergyTransactionDetailPage), findsOneWidget);

        // Tombol kembali di AppBar mengembalikan pengguna ke Beranda.
        await tester.tap(find.byTooltip('Kembali'));
        await tester.pumpAndSettle();

        expect(find.byType(EnergyTransactionDetailPage), findsNothing);
        expect(find.byType(HomePage), findsOneWidget);
      } finally {
        ApiRecentActivityService.testFactory = sebelumnya;
      }
    });

    testWidgets('Lihat Semua membuka halaman seluruh riwayat', (tester) async {
      final RecentActivityService Function(String? kdUser)? sebelumnya =
          ApiRecentActivityService.testFactory;
      final _AktivitasBanyak service = _AktivitasBanyak();
      ApiRecentActivityService.testFactory = (_) => service;

      try {
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          LoanStateScope(
            state: LoanState(),
            child: const MaterialApp(home: HomePage()),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Lihat Semua'));
        await tester.pumpAndSettle();

        expect(find.byType(RecentActivityPage), findsOneWidget);
        expect(find.byType(HomePage), findsNothing);

        // Halaman riwayat meminta SELURUH riwayat, bukan daftar pendek.
        expect(service.limitDiminta, RecentActivityService.limitSeluruhRiwayat);
        // Semua aktivitas sampai yang paling lama ikut tampil.
        expect(find.text('05 Oct 2026, 08:15'), findsOneWidget);
        expect(find.text('06 Oct 2026, 14:02'), findsOneWidget);
        expect(find.text('07 Oct 2026, 04:26'), findsOneWidget);
        expect(find.text('12 Oct 2026, 09:49'), findsOneWidget);
      } finally {
        ApiRecentActivityService.testFactory = sebelumnya;
      }
    });
  });

  group('jumlah baris untuk Beranda', () {
    test('layar tinggi meminta lebih banyak baris daripada layar pendek', () {
      final pendek = RecentActivityService.jumlahUntukBeranda(
        tinggiLayar: 640,
        compact: false,
      );
      final panjang = RecentActivityService.jumlahUntukBeranda(
        tinggiLayar: 1200,
        compact: false,
      );

      expect(panjang, greaterThan(pendek));
    });

    test('tidak pernah turun ke dua baris, walau layar sangat pendek', () {
      final sangatPendek = RecentActivityService.jumlahUntukBeranda(
        tinggiLayar: 320,
        compact: true,
      );

      expect(
        sangatPendek,
        greaterThanOrEqualTo(RecentActivityService.minimalAktivitas),
      );
      expect(sangatPendek, greaterThan(2));
    });

    test('layar lebar dan sempit tetap punya batas bawah yang sama', () {
      expect(
        RecentActivityService.jumlahUntukBeranda(
          tinggiLayar: 400,
          compact: true,
        ),
        RecentActivityService.minimalAktivitas,
      );
      expect(
        RecentActivityService.jumlahUntukBeranda(
          tinggiLayar: 400,
          compact: false,
        ),
        RecentActivityService.minimalAktivitas,
      );
    });

    test('tidak melebihi batas atas walau layar sangat tinggi', () {
      expect(
        RecentActivityService.jumlahUntukBeranda(
          tinggiLayar: 100000,
          compact: false,
        ),
        RecentActivityService.batasAtasAktivitas,
      );
    });
  });

  group('ApiEnergyTransactionService', () {
    /// Balasan `riwayat.php` dengan dua transaksi pada tanggal yang sama,
    /// supaya diuji bahwa yang dicari lewat kode, bukan lewat posisi.
    const String duaTransaksi = '''
    {
      "success": true,
      "data": [
        {
          "id": "TRX002",
          "name": "PERTAMAX",
          "date": "07 Oct 2026 - 05.32 WIB",
          "amount": "1",
          "unit": "L",
          "pricePerUnit": "Rp 15.520",
          "totalCost": "Rp 15.520",
          "distanceKm": "0 km",
          "vehicleName": "Alva N3",
          "plateNumber": "B 334 CC",
          "location": "Bala Desa Gkreeg",
          "foto": ""
        },
        {
          "id": "TRX001",
          "name": "PERTAMAX",
          "date": "07 Oct 2026 - 04.26 WIB",
          "amount": "10",
          "unit": "L",
          "pricePerUnit": "Rp 15.520",
          "totalCost": "Rp 155.200",
          "distanceKm": "286 km",
          "vehicleName": "Alva N3",
          "plateNumber": "B 334 CC",
          "location": "Bala Desa Gkreeg",
          "foto": ""
        }
      ]
    }
    ''';

    ApiEnergyTransactionService layanan(String isi, {String? kdKendaraan}) {
      final MockClient klien = MockClient((request) async {
        if (kdKendaraan != null) {
          expect(request.url.queryParameters['kd_kendaraan'], kdKendaraan);
        }
        expect(request.url.path, endsWith('/riwayat.php'));
        expect(request.url.queryParameters['jenis'], 'bbm');

        return http.Response(
          isi,
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      });

      return ApiEnergyTransactionService(client: ApiClient(client: klien));
    }

    test('memilih baris sesuai kode transaksi yang diminta', () async {
      final DataResult<EnergyHistory> hasil = await layanan(
        duaTransaksi,
      ).loadDetail(idTransaksi: 'TRX001', type: HistoryEnergyType.bbm);

      expect(hasil.isSuccess, isTrue, reason: hasil.errorMessage ?? '');
      // Baris TRX002 ada di atas dalam daftar, jadi hasilnya benar-benar
      // menunjukkan pencarian lewat kode, bukan "ambil baris pertama".
      expect(hasil.data!.id, 'TRX001');
      expect(hasil.data!.totalCost, 'Rp 155.200');
      expect(hasil.data!.distanceKm, '286 km');
    });

    test('dua transaksi tanggal sama tidak saling tertukar', () async {
      final DataResult<EnergyHistory> hasil = await layanan(
        duaTransaksi,
      ).loadDetail(idTransaksi: 'TRX002', type: HistoryEnergyType.bbm);

      expect(hasil.data!.id, 'TRX002');
      expect(hasil.data!.totalCost, 'Rp 15.520');
      expect(hasil.data!.distanceKm, '0 km');
    });

    test('filter kendaraan diteruskan ke server', () async {
      await layanan(duaTransaksi, kdKendaraan: 'MT01').loadDetail(
        idTransaksi: 'TRX001',
        type: HistoryEnergyType.bbm,
        kdKendaraan: 'MT01',
      );
    });

    test('kode tidak ditemukan memberi pesan, bukan transaksi lain', () async {
      final DataResult<EnergyHistory> hasil = await layanan(
        duaTransaksi,
      ).loadDetail(idTransaksi: 'TRX999', type: HistoryEnergyType.bbm);

      expect(hasil.isError, isTrue);
      expect(hasil.data, isNull);
    });

    test('tanpa kode transaksi tidak ada yang ditampilkan', () async {
      final DataResult<EnergyHistory> hasil = await layanan(
        duaTransaksi,
      ).loadDetail(idTransaksi: '  ', type: HistoryEnergyType.bbm);

      expect(hasil.isError, isTrue);
      expect(hasil.data, isNull);
    });
  });

  group('halaman detail pengisian', () {
    testWidgets('hanya menampilkan data transaksi yang dipilih', (
      tester,
    ) async {
      // Dua transaksi pada tanggal yang sama; yang dibuka hanya TRX002.
      await tester.pumpWidget(
        MaterialApp(
          home: EnergyTransactionDetailPage(
            idTransaksi: 'TRX002',
            type: HistoryEnergyType.bbm,
            kdKendaraan: 'MT01',
            labelKendaraan: 'Alva N3 (B 334 CC)',
            service: _DetailPilihKode(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Milik transaksi yang dipilih.
      expect(find.text('TRX002'), findsOneWidget);
      expect(find.text('1 L'), findsOneWidget);
      expect(find.text('Rp 15.520'), findsWidgets);

      // Milik transaksi lain pada tanggal yang sama tidak boleh ikut tampil.
      expect(find.text('TRX001'), findsNothing);
      expect(find.text('10 L'), findsNothing);
      expect(find.text('Rp 155.200'), findsNothing);
    });

    testWidgets('menampilkan pesan saat transaksinya tidak ada', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: EnergyTransactionDetailPage(
            idTransaksi: 'TRX999',
            type: HistoryEnergyType.bbm,
            service: _DetailPilihKode(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Coba Lagi'), findsOneWidget);
    });

    testWidgets('kode transaksi kosong tidak membuat halaman crash', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: EnergyTransactionDetailPage(
            idTransaksi: '',
            type: HistoryEnergyType.listrik,
            service: _DetailPilihKode(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(EnergyTransactionDetailPage), findsOneWidget);
    });
  });
}

/// Membuka Beranda dengan service aktivitas tertentu dan ukuran layar yang
/// sudah ditentukan, lalu mengembalikan service-nya supaya test bisa
/// memeriksa berapa baris yang benar-benar diminta.
Future<T> _bukaBeranda<T extends RecentActivityService>(
  WidgetTester tester, {
  required T service,
}) async {
  final RecentActivityService Function(String? kdUser)? sebelumnya =
      ApiRecentActivityService.testFactory;
  ApiRecentActivityService.testFactory = (_) => service;
  addTearDown(() => ApiRecentActivityService.testFactory = sebelumnya);

  await tester.binding.setSurfaceSize(const Size(393, 852));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(
    LoanStateScope(
      state: LoanState(),
      child: const MaterialApp(home: HomePage()),
    ),
  );
  await tester.pumpAndSettle();

  return service;
}

/// Service aktivitas versi tes Beranda: hanya baris pengisian yang dikirim,
/// supaya section "Aktivitas Terakhir" di Beranda menampilkan baris BBM.
class _AktivitasBBM implements RecentActivityService {
  const _AktivitasBBM();

  @override
  Future<DataResult<List<RecentActivityGroup>>> load({
    int limit = RecentActivityService.limitSeluruhRiwayat,
  }) async => DataResult.success(const <RecentActivityGroup>[
    RecentActivityGroup(
      title: 'Hari ini, 13 Oct 2026',
      items: <RecentActivity>[_bbm, _listrik],
    ),
  ]);

  @override
  Future<DataResult<List<RecentActivity>>> loadLatest({
    int max =
        RecentActivityService.minimalAktivitas +
        RecentActivityService.cadanganAktivitas,
  }) async =>
      DataResult.success(<RecentActivity>[_bbm, _listrik].take(max).toList());
}

/// Versi Beranda yang mencatat Beranda meminta berapa baris, lalu
/// mengembalikan banyak aktivitas untuk menguji section tersebut.
class _AktivitasBanyak implements RecentActivityService {
  _AktivitasBanyak();

  /// `max` dari permintaan `loadLatest` terakhir.
  int? maxDiminta;

  /// `limit` dari permintaan `load` terakhir (halaman seluruh riwayat).
  int? limitDiminta;

  @override
  Future<DataResult<List<RecentActivityGroup>>> load({
    int limit = RecentActivityService.limitSeluruhRiwayat,
  }) async {
    limitDiminta = limit;

    return const DataResult.success(<RecentActivityGroup>[
      RecentActivityGroup(title: 'Okt 2026', items: _banyakAktivitas),
    ]);
  }

  @override
  Future<DataResult<List<RecentActivity>>> loadLatest({
    int max =
        RecentActivityService.minimalAktivitas +
        RecentActivityService.cadanganAktivitas,
  }) async {
    maxDiminta = max;

    return DataResult.success(_banyakAktivitas.take(max).toList());
  }
}

/// Service detail versi test: dua transaksi pada tanggal yang sama, dicari
/// lewat kode transaksi seperti versi server.
class _DetailPilihKode implements EnergyTransactionService {
  const _DetailPilihKode();

  @override
  Future<DataResult<EnergyHistory>> loadDetail({
    required String idTransaksi,
    required HistoryEnergyType type,
    String? kdKendaraan,
  }) async {
    const List<EnergyHistory> daftar = <EnergyHistory>[
      EnergyHistory(
        id: 'TRX001',
        type: HistoryEnergyType.bbm,
        name: 'PERTAMAX',
        date: '07 Oct 2026 - 04.26 WIB',
        amount: '10',
        unit: 'L',
        pricePerUnit: 'Rp 15.520',
        totalCost: 'Rp 155.200',
        distanceKm: '286 km',
        vehicle: 'Alva N3',
        plate: 'B 334 CC',
        location: 'Bala Desa Gkreeg',
      ),
      EnergyHistory(
        id: 'TRX002',
        type: HistoryEnergyType.bbm,
        name: 'PERTAMAX',
        date: '07 Oct 2026 - 05.32 WIB',
        amount: '1',
        unit: 'L',
        pricePerUnit: 'Rp 15.520',
        totalCost: 'Rp 15.520',
        distanceKm: '0 km',
        vehicle: 'Alva N3',
        plate: 'B 334 CC',
        location: 'Bala Desa Gkreeg',
      ),
    ];

    final kode = idTransaksi.trim();
    if (kode.isEmpty) {
      return const DataResult<EnergyHistory>.error(
        'Aktivitas ini tidak punya kode transaksi, jadi detailnya tidak bisa '
        'ditampilkan.',
      );
    }

    for (final record in daftar) {
      if (record.id == kode) {
        return DataResult.success(record);
      }
    }

    return const DataResult<EnergyHistory>.error(
      'Data pengisian ini sudah tidak tersedia di server.',
    );
  }
}
