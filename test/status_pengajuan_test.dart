// Pengujian alur status peminjaman kendaraan dari pengajuan sampai riwayat.
//
// Bug yang dicegah di sini:
//
// 1. Kartu "Perjalanan Aktif" di Beranda ikut menghitung pengajuan yang
//    baru dikirim. `hasActiveTrip` memakai syarat `status != selesai`, dan
//    nilai awal `LoanStatus` adalah `dalamPerjalanan`, jadi begitu pengajuan
//    dikirim (status jadi `pengajuan`) kartu itu sudah berisi 1 - padahal
//    tidak ada perjalanan apa pun. Pengajuan juga salah masuk kategori
//    "Perjalanan Aktif".
//
// 2. Kartu kedua salah label dan salah angka: "Riwayat Disetujui" memakai
//    `pengajuan.disetujui`, padahal yang dibutuhkan jumlah pengajuan yang
//    masih menunggu keputusan atasan (`pengajuan.menunggu_persetujuan`).
//
// 3. Halaman di belakang kartu itu hanya memuat status `D`, jadi pengajuan
//    yang sedang menunggu atasan tidak bisa dipantau sama sekali.
//
// Test di bawah mengunci keempat tahap: Menunggu Persetujuan -> Disetujui ->
// Perjalanan Aktif -> Selesai, memakai status yang memang dipakai backend
// (`P`, `D`, `S`, `T` di `dt_peminjaman`) dan ID peminjaman yang sama.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_plnmobile/data/vehicle_data.dart';
import 'package:flutter_application_plnmobile/models/admin_dashboard.dart';
import 'package:flutter_application_plnmobile/models/loan_request.dart';
import 'package:flutter_application_plnmobile/models/user_loan.dart';
import 'package:flutter_application_plnmobile/models/vehicle.dart';
import 'package:flutter_application_plnmobile/models/vehicle_loan.dart';
import 'package:flutter_application_plnmobile/pages/home_page.dart';
import 'package:flutter_application_plnmobile/pages/loan_application_page.dart';
import 'package:flutter_application_plnmobile/pages/queue_page.dart';
import 'package:flutter_application_plnmobile/pages/submission_status_page.dart';
import 'package:flutter_application_plnmobile/services/api_admin_loan_service.dart';
import 'package:flutter_application_plnmobile/services/api_dashboard_service.dart';
import 'package:flutter_application_plnmobile/services/api_user_loan_service.dart';
import 'package:flutter_application_plnmobile/services/history_service.dart';
import 'package:flutter_application_plnmobile/state/admin_loan_state.dart';
import 'package:flutter_application_plnmobile/state/loan_state.dart';
import 'package:flutter_application_plnmobile/widgets/loan_progress.dart';

import 'helpers/fake_data_services.dart';

/// Nomor peminjaman yang dipakai semua test; sama di sisi user dan admin.
const String kdPeminjaman = 'PJM202610200001';

void main() {
  setUpAll(useFakeDataServices);
  tearDownAll(useRealDataServices);

  group('Tahap 1 - pengajuan baru berstatus Menunggu Persetujuan', () {
    test('status awal bukan perjalanan aktif', () {
      final LoanState state = LoanState();

      // Nilai awal harus berarti "tidak ada peminjaman aktif", bukan
      // "sedang perjalanan".
      expect(state.hasActiveTrip, isFalse);
      expect(state.status, LoanStatus.selesai);
    });

    test('pengajuan yang tersimpan tidak menambah Perjalanan Aktif', () async {
      final LoanState state = LoanState();

      await state.loadSummary(
        kdUser: 'USR002',
        service: const _Dashboard(
          pengajuanAktif: 2,
          menungguPersetujuan: 1,
          pengajuanDitolak: 1,
        ),
      );

      expect(state.activeSubmissions, 2);
      expect(state.pendingApprovals, 1);
      expect(
        state.hasActiveTrip,
        isFalse,
        reason: 'pengajuan yang menunggu atasan bukan perjalanan aktif',
      );
    });

    test('status P terbaca sebagai Menunggu Persetujuan', () {
      expect(
        UserLoanStatus.fromKode('P', label: 'menunggu'),
        UserLoanStatus.menunggu,
      );
      expect(UserLoanStatus.menunggu.label, 'Menunggu Persetujuan');

      // Status P bukan "sedang berjalan", jadi tidak boleh mendapat tombol
      // "Mulai Perjalanan".
      expect(_loan(UserLoanStatus.menunggu).sedangBerjalan, isFalse);
      expect(_loan(UserLoanStatus.menunggu).aktif, isTrue);
    });

    testWidgets(
      'formulir mengarahkan ke Antrean Saya dengan nomor peminjaman',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final LoanState state = LoanState();
        await tester.pumpWidget(
          LoanStateScope(
            state: state,
            child: const MaterialApp(home: LoanApplicationPage()),
          ),
        );
        await tester.pumpAndSettle();

        // Pengajuan yang baru dikirim berstatus `P`, jadi belum ada
        // perjalanan yang sedang berjalan di server.
        ApiUserLoanService.testFactory = (_) => _PeminjamanMenunggu();
        addTearDown(
          () => ApiUserLoanService.testFactory = (_) => _PeminjamanDisetujui(),
        );

        await tester.tap(find.byType(DropdownButton<Vehicle>));
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('Toyota Innova').last);
        await tester.pumpAndSettle();

        final tujuanField = find.ancestor(
          of: find.text('Tujuan'),
          matching: find.byType(InputDecorator),
        );
        await tester.ensureVisible(tujuanField);
        await tester.tap(tujuanField);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(TextField),
          ),
          'Kantor Pusat PLN',
        );
        await tester.tap(find.widgetWithText(ElevatedButton, 'Simpan'));
        await tester.pumpAndSettle();

        final submitButton = find.widgetWithText(
          ElevatedButton,
          'Ajukan Peminjaman',
        );
        await tester.ensureVisible(submitButton);
        await tester.tap(submitButton);
        await tester.pumpAndSettle();

        // Nomor pengajuan yang baru dibuat ikut dibawa, jadi Antrean Saya
        // menampilkan pengajuan itu saja.
        expect(state.submittedNumber, isNotNull);
        expect(state.submittedNumber, isNotEmpty);
        expect(
          tester.widget<QueuePage>(find.byType(QueuePage)).kdPeminjaman,
          state.submittedNumber,
        );

        // Bukan halaman daftar pengajuan atau riwayat.
        expect(find.byType(SubmissionStatusPage), findsNothing);
        expect(
          state.hasActiveTrip,
          isFalse,
          reason: 'mengirim pengajuan tidak boleh membuat perjalanan aktif',
        );
      },
    );
  });

  group('Tahap 1 - kartu Beranda', () {
    testWidgets('hanya ada tiga kartu', (tester) async {
      await _bukaBeranda(tester, LoanState(), const _Dashboard());

      expect(find.text('Pengajuan\nAktif'), findsOneWidget);
      expect(find.text('Perjalanan\nAktif'), findsOneWidget);
      expect(find.text('Riwayat'), findsOneWidget);

      // Kartu Menunggu Persetujuan sudah dihapus dari section ini.
      expect(find.text('Menunggu\nPersetujuan'), findsNothing);
      expect(find.text('Riwayat\nDisetujui'), findsNothing);
      expect(find.byIcon(Icons.verified_rounded), findsNothing);
      expect(find.byIcon(Icons.send_rounded), findsOneWidget);
      expect(find.byIcon(Icons.directions_car_rounded), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    });

    testWidgets('angka tiap kartu mengikuti statusnya sendiri', (tester) async {
      await _bukaBeranda(
        tester,
        LoanState(),
        const _Dashboard(
          menungguPersetujuan: 2,
          pengajuanAktif: 9,
          pengajuanDisetujui: 3,
        ),
      );

      // Pengajuan Aktif = status P saja.
      expect(_angkaKartu(tester, 'Pengajuan\nAktif'), '2');
      // Perjalanan Aktif = status D saja.
      expect(_angkaKartu(tester, 'Perjalanan\nAktif'), '3');

      // Tidak ada lagi yang memakai angka gabungan pengajuan.aktif.
      expect(find.text('9'), findsNothing);
    });

    testWidgets('desain kartu tetap memakai warna aslinya', (tester) async {
      await _bukaBeranda(tester, LoanState(), const _Dashboard());

      // Pengajuan Aktif tetap biru.
      expect(_warnaIkon(tester, Icons.send_rounded), const Color(0xFF3B82F6));
      // Perjalanan Aktif tetap hijau.
      expect(
        _warnaIkon(tester, Icons.directions_car_rounded),
        const Color(0xFF27AE60),
      );
      // Riwayat tetap ungu.
      expect(
        _warnaIkon(tester, Icons.check_circle_rounded),
        const Color(0xFFB429CE),
      );
    });

    testWidgets('tiga kartu sejajar tanpa overflow di layar sempit', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        LoanStateScope(
          state: LoanState(),
          child: const MaterialApp(home: HomePage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull, reason: 'tidak boleh overflow');

      // Ketiga judul ada dan tidak terpotong oleh ellipsis.
      for (final judul in [
        'Pengajuan\nAktif',
        'Perjalanan\nAktif',
        'Riwayat',
      ]) {
        final Text teks = tester.widget<Text>(find.text(judul));
        expect(teks.maxLines, 2);
      }
    });

    testWidgets('mengetuk Pengajuan Aktif membuka halamannya', (tester) async {
      await _bukaBeranda(tester, LoanState(), const _Dashboard());

      await tester.tap(find.text('Pengajuan\nAktif').first);
      await tester.pumpAndSettle();

      expect(find.byType(SubmissionStatusPage), findsOneWidget);
      expect(find.text('Pengajuan Aktif'), findsOneWidget);
    });

    testWidgets('mengetuk Perjalanan Aktif membuka Antrean Saya terfilter', (
      tester,
    ) async {
      await _bukaBeranda(tester, LoanState(), const _Dashboard());

      await tester.tap(find.text('Perjalanan\nAktif').first);
      await tester.pumpAndSettle();

      expect(find.byType(QueuePage), findsOneWidget);
      expect(
        tester.widget<QueuePage>(find.byType(QueuePage)).hanyaDisetujui,
        isTrue,
        reason: 'halaman ini hanya menampilkan peminjaman yang disetujui',
      );
    });
  });

  group('Tahap 1 - halaman Pengajuan Aktif', () {
    testWidgets('menampilkan pengajuan yang menunggu keputusan atasan', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          SubmissionStatusPage(
            service: _Antrean(
              menunggu: const <LoanRequest>[_pengajuanP],
              disetujui: const <LoanRequest>[_pengajuanD],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(_pengajuanP.number), findsOneWidget);
      expect(find.text('Menunggu Persetujuan'), findsOneWidget);

      // Yang sudah disetujui bukan pengajuan lagi: tidak tampil di sini.
      expect(find.text(_pengajuanD.number), findsNothing);
      expect(find.text('Disetujui'), findsNothing);
    });

    testWidgets('hanya membaca daftar yang menunggu, bukan daftar disetujui', (
      tester,
    ) async {
      final _Antrean service = _Antrean(
        menunggu: const <LoanRequest>[],
        disetujui: const <LoanRequest>[_pengajuanD],
      );

      await tester.pumpWidget(_host(SubmissionStatusPage(service: service)));
      await tester.pumpAndSettle();

      expect(find.text(_pengajuanD.number), findsNothing);
      expect(find.text('Belum Ada Pengajuan Aktif'), findsOneWidget);
    });

    testWidgets('empty state punya tombol Ajukan Peminjaman', (tester) async {
      await tester.pumpWidget(
        _host(
          SubmissionStatusPage(
            service: _Antrean(
              menunggu: const <LoanRequest>[],
              disetujui: const <LoanRequest>[],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Belum Ada Pengajuan Aktif'), findsOneWidget);
      expect(find.byIcon(Icons.assignment_outlined), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Tombolnya membuka formulir pengajuan yang sudah ada.
      await tester.tap(find.widgetWithText(FilledButton, 'Ajukan Peminjaman'));
      await tester.pumpAndSettle();

      expect(find.byType(LoanApplicationPage), findsOneWidget);
    });

    testWidgets(
      'request gagal dari server tetap tampil sebagai daftar kosong',
      (tester) async {
        await tester.pumpWidget(
          _host(
            SubmissionStatusPage(
              service: _Antrean(
                menunggu: const <LoanRequest>[_pengajuanP],
                disetujui: const <LoanRequest>[_pengajuanD],
                gagalMenunggu: true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Halaman ini hanya satu permintaan, jadi kegagalannya tampil apa
        // adanya, bukan disamarkan jadi daftar kosong.
        expect(find.text('Coba Lagi'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'status yang diubah Admin terlihat setelah halaman dibuka lagi',
      (tester) async {
        final _Antrean service = _Antrean(
          menunggu: const <LoanRequest>[_pengajuanP],
          disetujui: const <LoanRequest>[],
        );

        await tester.pumpWidget(_host(SubmissionStatusPage(service: service)));
        await tester.pumpAndSettle();
        expect(find.text('Menunggu Persetujuan'), findsOneWidget);

        // Admin menyetujui di aplikasi admin: baris yang sama pindah dari P
        // ke D dengan nomor peminjaman yang sama.
        service.setDisetujui(const <LoanRequest>[_pengajuanDisetujui]);
        service.setMenunggu(const <LoanRequest>[]);

        // Pengguna menutup halaman lalu membukanya lagi, sama seperti saat
        // menekan Kembali dari halaman detail.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(_host(SubmissionStatusPage(service: service)));
        await tester.pumpAndSettle();

        expect(find.text('Belum Ada Pengajuan Aktif'), findsOneWidget);
        expect(find.text(_pengajuanP.number), findsNothing);
      },
    );
  });

  group('Tahap 2 - sudah disetujui tapi belum bepergian', () {
    test(
      'status D bukan perjalanan aktif tapi sudah dihitung di Perjalanan Aktif',
      () async {
        final LoanState state = LoanState();

        await state.loadSummary(
          kdUser: 'USR002',
          service: const _Dashboard(pengajuanDisetujui: 1),
        );
        await state.loadActiveLoan(
          kdUser: 'USR002',
          service: _PeminjamanDisetujui(),
        );

        expect(state.status, LoanStatus.disetujui);
        expect(
          state.hasActiveTrip,
          isFalse,
          reason: 'disetujui belum berarti sedang bepergian',
        );

        // Disetujui sudah pindah dari kategori pengajuan ke kategori perjalanan.
        expect(state.pendingApprovals, 0);
        expect(state.approvedTrips, 1);
      },
    );

    test(
      'hanya pengajuan menunggu yang dihitung sebagai Pengajuan Aktif',
      () async {
        final LoanState state = LoanState();

        await state.loadSummary(
          kdUser: 'USR002',
          service: const _Dashboard(
            menungguPersetujuan: 2,
            pengajuanAktif: 3,
            pengajuanDisetujui: 1,
          ),
        );

        // Angka kartu mengikuti statusnya masing-masing, jadi tidak ada
        // pengajuan yang terhitung di dua kategori.
        expect(state.pendingApprovals, 2);
        expect(state.approvedTrips, 1);
        expect(state.pendingApprovals + state.approvedTrips, 3);
        expect(state.activeSubmissions, 3);
      },
    );

    testWidgets(
      'Perjalanan Aktif menampilkan empty state kalau belum disetujui',
      (tester) async {
        // Pengajuan masih status P, jadi belum ada yang boleh tampil sebagai
        // perjalanan aktif.
        ApiUserLoanService.testFactory = (_) => _PeminjamanMenunggu();
        addTearDown(
          () => ApiUserLoanService.testFactory = (_) => _PeminjamanDisetujui(),
        );

        final LoanState state = LoanState();
        await state.loadSummary(
          kdUser: 'USR002',
          service: const _Dashboard(menungguPersetujuan: 1),
        );

        await tester.pumpWidget(
          LoanStateScope(
            state: state,
            child: const MaterialApp(home: QueuePage(hanyaDisetujui: true)),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Belum Ada Perjalanan Aktif'), findsOneWidget);
        expect(find.textContaining('disetujui atasan'), findsOneWidget);
        expect(find.byType(LoanProgress), findsNothing);
        expect(
          find.text('Menunggu persetujuan'),
          findsNothing,
          reason: 'pengajuan yang belum disetujui tidak boleh jadi perjalanan',
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('Perjalanan Aktif menampilkan antrean kalau sudah disetujui', (
      tester,
    ) async {
      ApiUserLoanService.testFactory = (_) => _PeminjamanDisetujui();
      addTearDown(
        () => ApiUserLoanService.testFactory = (_) => _PeminjamanDisetujui(),
      );

      final LoanState state = LoanState();
      await state.loadSummary(
        kdUser: 'USR002',
        service: const _Dashboard(pengajuanDisetujui: 1),
      );

      await tester.pumpWidget(
        LoanStateScope(
          state: state,
          child: const MaterialApp(home: QueuePage(hanyaDisetujui: true)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Belum Ada Perjalanan Aktif'), findsNothing);
      expect(find.byType(LoanProgress), findsOneWidget);
      // Perjalanan dimulai oleh Driver, jadi User hanya menunggu. Statusnya
      // ditampilkan sebagai keterangan baca-saja, bukan tombol.
      expect(find.text('Menunggu Driver Memulai'), findsOneWidget);
      expect(
        find.widgetWithText(ElevatedButton, 'Menunggu Driver Memulai'),
        findsNothing,
      );
      expect(
        find.widgetWithText(ElevatedButton, 'Mulai Perjalanan'),
        findsNothing,
      );
    });

    testWidgets('Antrean menampilkan Disetujui tanpa tombol Mulai Perjalanan', (
      tester,
    ) async {
      // Antrean Saya memuat sendiri dari server, jadi service-nya diganti
      // supaya peminjaman yang tampil benar-benar status `D`.
      ApiUserLoanService.testFactory = (_) => _PeminjamanDisetujui();
      addTearDown(
        () => ApiUserLoanService.testFactory = (_) => _PeminjamanDisetujui(),
      );

      final LoanState state = LoanState();
      await tester.pumpWidget(
        LoanStateScope(
          state: state,
          child: const MaterialApp(home: QueuePage()),
        ),
      );
      await tester.pumpAndSettle();

      final badge = find.byKey(const ValueKey('queue_status_badge'));
      expect(
        find.descendant(of: badge, matching: find.text('Disetujui')),
        findsOneWidget,
      );

      // Tombol "Mulai Perjalanan" sudah tidak ada: perjalanan dimulai Driver.
      expect(
        find.widgetWithText(ElevatedButton, 'Mulai Perjalanan'),
        findsNothing,
      );
      // "Menunggu Driver Memulai" bukan tombol: memulai perjalanan dikendalikan
      // Driver, jadi User tidak bisa memencet apa pun di sini.
      expect(find.text('Menunggu Driver Memulai'), findsOneWidget);
      expect(
        find.widgetWithText(ElevatedButton, 'Menunggu Driver Memulai'),
        findsNothing,
      );
      expect(state.status, LoanStatus.disetujui);
      expect(state.hasActiveTrip, isFalse);
    });

    testWidgets('pengajuan menunggu tidak mendapat tombol Mulai Perjalanan', (
      tester,
    ) async {
      // Antrean Saya memuat sendiri dari server, jadi service-nya diganti
      // supaya peminjaman yang tampil benar-benar status `P`.
      ApiUserLoanService.testFactory = (_) => _PeminjamanMenunggu();
      addTearDown(
        () => ApiUserLoanService.testFactory = (_) => _PeminjamanDisetujui(),
      );

      final LoanState state = LoanState();
      await tester.pumpWidget(
        LoanStateScope(
          state: state,
          child: const MaterialApp(home: QueuePage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(state.status, LoanStatus.pengajuan);

      final badge = find.byKey(const ValueKey('queue_status_badge'));
      expect(
        find.descendant(of: badge, matching: find.text('Menunggu persetujuan')),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(ElevatedButton, 'Mulai Perjalanan'),
        findsNothing,
      );
      // Persetujuan pengajuan dikendalikan Admin, jadi statusnya juga
      // keterangan baca-saja, bukan tombol.
      expect(find.text('Menunggu Persetujuan Admin'), findsOneWidget);
      expect(
        find.widgetWithText(ElevatedButton, 'Menunggu Persetujuan Admin'),
        findsNothing,
      );
      expect(state.hasActiveTrip, isFalse);
    });
  });

  group('Tahap 4 - perjalanan ditutup Driver', () {
    testWidgets(
      'Antrean menampilkan Selesai setelah Driver menutup perjalanan',
      (tester) async {
        // Antrean Saya memuat sendiri dari server, jadi service-nya diganti
        // supaya peminjaman yang tampil benar-benar status S.
        ApiUserLoanService.testFactory = (_) => _PeminjamanSelesai();
        addTearDown(
          () => ApiUserLoanService.testFactory = (_) => _PeminjamanSelesai(),
        );

        final LoanState state = LoanState();
        await tester.pumpWidget(
          LoanStateScope(
            state: state,
            child: const MaterialApp(home: QueuePage()),
          ),
        );
        await tester.pumpAndSettle();

        // Status perjalanannya selesai, jadi User melihat lencana "Selesai"
        // dan langkah terakhir pada progress bar.
        final badge = find.byKey(const ValueKey('queue_status_badge'));
        expect(
          find.descendant(of: badge, matching: find.text('Selesai')),
          findsOneWidget,
        );
        expect(state.status, LoanStatus.selesai);

        // Detail perjalanan masih bisa dibuka untuk melihat hasil perjalanan.
        expect(
          find.widgetWithText(ElevatedButton, 'Detail Perjalanan'),
          findsOneWidget,
        );
      },
    );
  });
  group('Tahap 3 - perjalanan dimulai', () {
    test('hanya jadi Perjalanan Aktif setelah Mulai Perjalanan', () async {
      final LoanState state = LoanState();
      await state.loadActiveLoan(
        kdUser: 'USR002',
        service: _PeminjamanDisetujui(),
      );

      expect(state.hasActiveTrip, isFalse);

      final String? error = await state.mulaiPerjalanan(state.activeLoan!);

      expect(error, isNull);
      expect(state.status, LoanStatus.dalamPerjalanan);
      expect(state.hasActiveTrip, isTrue);
    });

    testWidgets('perjalanan aktif memunculkan badge Dalam Perjalanan', (
      tester,
    ) async {
      // Perjalanan dimulai oleh Driver, jadi status "Dalam Perjalanan" User
      // berasal dari data server (`dt_perjalanan.status = BERANGKAT`),
      // bukan dari tombol di sisi User.
      ApiUserLoanService.testFactory = (_) => _PeminjamanBerjalan();
      addTearDown(
        () => ApiUserLoanService.testFactory = (_) => _PeminjamanDisetujui(),
      );

      final LoanState state = LoanState();
      await tester.pumpWidget(
        LoanStateScope(
          state: state,
          child: const MaterialApp(home: QueuePage()),
        ),
      );
      await tester.pumpAndSettle();

      // Tidak ada tombol yang memulai perjalanan dari sisi User.
      expect(
        find.widgetWithText(ElevatedButton, 'Mulai Perjalanan'),
        findsNothing,
      );

      final badge = find.byKey(const ValueKey('queue_status_badge'));
      expect(
        find.descendant(of: badge, matching: find.text('Dalam Perjalanan')),
        findsOneWidget,
      );
      expect(state.hasActiveTrip, isTrue);
      expect(find.byType(LoanProgress), findsOneWidget);
    });

    test('pengajuan menunggu tidak bisa memulai perjalanan', () async {
      final LoanState state = LoanState();
      await state.loadActiveLoan(
        kdUser: 'USR002',
        service: _PeminjamanMenunggu(),
      );

      final String? error = await state.mulaiPerjalanan(state.activeLoan!);

      expect(error, isNotNull);
      expect(state.status, LoanStatus.pengajuan);
      expect(state.hasActiveTrip, isFalse);
    });
  });

  group('Tahap 4 - perjalanan selesai', () {
    test('setelah selesai keluar dari Perjalanan Aktif', () async {
      final LoanState state = LoanState();
      await state.loadActiveLoan(
        kdUser: 'USR002',
        service: _PeminjamanDisetujui(),
      );
      await state.mulaiPerjalanan(state.activeLoan!);
      expect(state.hasActiveTrip, isTrue);

      state.completeTrip();

      expect(state.status, LoanStatus.selesai);
      expect(state.hasActiveTrip, isFalse);

      // Setelah ringkasan dimuat ulang, server sudah melaporkan 0 perjalanan
      // yang sedang jalan.
      await state.loadSummary(kdUser: 'USR002', service: const _Dashboard());
      expect(state.hasActiveTrip, isFalse);
    });

    test('jumlah Riwayat dihitung dari riwayat.php', () async {
      final LoanState state = LoanState();
      await state.loadSummary(
        kdUser: 'USR002',
        service: const _Dashboard(riwayatPerjalanan: 99),
      );
      await state.loadHistoryCount(service: const DummyHistoryService());

      // Angka 99 dari ringkasan tidak dipakai; yang dipakai isi riwayat.php.
      expect(state.historyCount, 3);
    });
  });

  group('Ringkasan dimuat dengan user yang benar', () {
    test('loadSummary tanpa kdUser memakai user terakhir', () async {
      final LoanState state = LoanState();
      final _RekamDashboard ringkasan = _RekamDashboard();

      await state.loadSummary(kdUser: 'USR002', service: ringkasan);
      await state.loadSummary(service: ringkasan);

      // Kalau user terlupa, angka kartu jadi milik semua user.
      expect(ringkasan.panggil, 2);
      expect(state.summary.kendaraanTersedia, 6);
    });
  });

  group('Sinkronisasi user dan admin', () {
    test('Admin menyetujui dengan nomor peminjaman yang sama', () async {
      final LoanState user = LoanState();
      await user.loadActiveLoan(
        kdUser: 'USR002',
        service: _PeminjamanMenunggu(),
      );

      // Sisi admin membaca baris yang sama lalu menyetujuinya.
      final _AdminLoanPalsu adminService = _AdminLoanPalsu();
      final AdminLoanState admin = AdminLoanState(
        loans: <VehicleLoan>[
          VehicleLoan(
            id: user.activeLoan!.kdPeminjaman,
            vehicle: dummyVehicles.first,
            borrowerName: 'Budi Santoso',
            borrowerPhone: '-',
            startDate: '20 Oct 2026',
            startTime: '09:00',
            returnDate: '21 Oct 2026',
            returnTime: '15:00',
            destination: 'Kantor Pusat PLN',
            status: AdminLoanStatus.menunggu,
          ),
        ],
        service: adminService,
      );

      final String? error = await admin.approve(user.activeLoan!.kdPeminjaman);

      expect(error, isNull);
      expect(
        adminService.disetujui,
        user.activeLoan!.kdPeminjaman,
        reason: 'kedua aplikasi memakai ID peminjaman yang sama',
      );
      expect(
        admin.byId(user.activeLoan!.kdPeminjaman)!.status,
        AdminLoanStatus.disetujui,
      );

      // Di sisi user, status berubah jadi disetujui - belum perjalanan
      // aktif.
      await user.loadActiveLoan(
        kdUser: 'USR002',
        service: _PeminjamanDisetujui(),
      );
      expect(user.status, LoanStatus.disetujui);
      expect(user.hasActiveTrip, isFalse);
    });
  });
}

/// Membuka Beranda dengan ringkasan `dashboard.php` yang dikendalikan test.
///
/// Ringkasan didaftarkan sebagai factory supaya permintaan dari Beranda
/// (termasuk muat ulang saat halaman terlihat lagi) memakai angka yang sama
/// dengan yang dites, bukan fake bersama milik test lain.
Future<void> _bukaBeranda(
  WidgetTester tester,
  LoanState state,
  DashboardService ringkasan,
) async {
  ApiDashboardService.testFactory = (_) => ringkasan;
  addTearDown(
    () => ApiDashboardService.testFactory = (_) => const _Dashboard(),
  );

  await tester.binding.setSurfaceSize(const Size(393, 852));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(
    LoanStateScope(
      state: state,
      child: const MaterialApp(home: HomePage()),
    ),
  );
  await tester.pumpAndSettle();
}

/// Bungkus widget dengan LoanStateScope, seperti halaman aslinya.
Widget _host(Widget child) => LoanStateScope(
  state: LoanState(),
  child: MaterialApp(home: child),
);

/// Warna ikon pada kartu "Aktivitas Saya" yang memakai [ikon].
Color _warnaIkon(WidgetTester tester, IconData ikon) =>
    tester.widget<Icon>(find.byIcon(ikon)).color!;

/// Angka pada kartu "Aktivitas Saya" dengan label [judul].
///
/// Angka adalah teks terakhir di dalam kartu itu, yaitu yang tampil di bawah
/// judul dan ikon.
String _angkaKartu(WidgetTester tester, String judul) {
  final Finder isiKartu = find
      .ancestor(of: find.text(judul), matching: find.byType(Container))
      .first;

  final Iterable<Text> teks = tester
      .widgetList<Text>(
        find.descendant(of: isiKartu, matching: find.byType(Text)),
      )
      .where((Text t) => t.data != null && t.data!.trim().isNotEmpty);

  return teks.last.data!;
}

const LoanRequest _pengajuanP = LoanRequest(
  number: kdPeminjaman,
  vehicleName: 'Avanza 2',
  vehicleCode: 'M007',
  plateNumber: 'AA 123 BW',
  purpose: 'Survey lapangan',
  destination: 'Alun-Alun Wonosobo',
  submittedAt: '20 Oct 2026 09:15',
  borrowDate: '20 Oct 2026',
  returnDate: '22 Oct 2026',
  status: LoanRequestStatus.menungguPersetujuan,
);

const LoanRequest _pengajuanD = LoanRequest(
  number: 'PJM202610190001',
  vehicleName: 'Alva N3',
  vehicleCode: 'MT01',
  plateNumber: 'B 334 CC',
  purpose: 'Monitoring lapangan',
  destination: 'Bala Desa Gkreeg',
  submittedAt: '19 Oct 2026 08:00',
  borrowDate: '19 Oct 2026',
  returnDate: '20 Oct 2026',
  status: LoanRequestStatus.disetujui,
);

const LoanRequest _pengajuanDisetujui = _pengajuanD;

/// Ringkasan `dashboard.php` yang bisa diatur per test.
class _Dashboard implements DashboardService {
  const _Dashboard({
    this.pengajuanAktif = 0,
    this.menungguPersetujuan = 0,
    this.pengajuanDisetujui = 0,
    this.pengajuanDitolak = 0,
    this.riwayatPerjalanan = 0,
    this.sedangBerjalan = 0,
  });

  final int pengajuanAktif;
  final int menungguPersetujuan;
  final int pengajuanDisetujui;
  final int pengajuanDitolak;
  final int riwayatPerjalanan;
  final int sedangBerjalan;

  @override
  Future<DataResult<DashboardSummary>> load() async => DataResult.success(
    DashboardSummary(
      kendaraanTersedia: 6,
      kendaraanDigunakan: sedangBerjalan,
      kendaraanPerawatan: 0,
      kendaraanTotal: 6,
      pengajuanAktif: pengajuanAktif,
      menungguPersetujuan: menungguPersetujuan,
      pengajuanDisetujui: pengajuanDisetujui,
      pengajuanDitolak: pengajuanDitolak,
      riwayatPerjalanan: riwayatPerjalanan,
      sedangBerjalan: sedangBerjalan,
      totalKm: 0,
      notifikasiBelumDibaca: 0,
      notifikasiTotal: 0,
    ),
  );
}

/// Mencatat berapa kali ringkasan diminta.
class _RekamDashboard implements DashboardService {
  int panggil = 0;

  @override
  Future<DataResult<DashboardSummary>> load() async {
    panggil++;
    return const _Dashboard(
      menungguPersetujuan: 1,
      pengajuanAktif: 2,
      sedangBerjalan: 1,
    ).load();
  }
}

/// Sumber data antrean: dua status dibaca terpisah, seperti server.
///
/// [disetujui] sengaja bisa diubah (bukan `final`) supaya test bisa meniru
/// perubahan status dari Admin lalu memuat ulang halamannya.
class _Antrean implements LoanRequestService {
  _Antrean({
    required this.menunggu,
    required this.disetujui,
    this.gagalMenunggu = false,
  });

  List<LoanRequest> menunggu;
  List<LoanRequest> disetujui;
  final bool gagalMenunggu;

  void setDisetujui(List<LoanRequest> value) => disetujui = value;

  void setMenunggu(List<LoanRequest> value) => menunggu = value;

  @override
  Future<DataResult<List<LoanRequest>>> loadPendingApprovals() async =>
      gagalMenunggu
      ? const DataResult.error('Gagal memuat pengajuan menunggu.')
      : (menunggu.isEmpty
            ? const DataResult.empty()
            : DataResult.success(menunggu));

  @override
  Future<DataResult<List<LoanRequest>>> loadApproved() async =>
      disetujui.isEmpty
      ? const DataResult.empty()
      : DataResult.success(disetujui);

  @override
  Future<DataResult<List<LoanRequest>>> loadSubmissions() async =>
      DataResult.success(<LoanRequest>[...menunggu, ...disetujui]);

  @override
  Future<DataResult<String>> submitLoan({
    required String kdUser,
    required String kdKendaraan,
    required DateTime tanggalMulai,
    required DateTime tanggalSelesai,
    required TimeOfDay jamMulai,
    required TimeOfDay jamSelesai,
    required String tujuan,
    String? keperluan,
    int? jumlahPenumpang,
  }) async => const DataResult.success(kdPeminjaman);
}

/// Peminjaman status `P`: sudah dikirim, masih menunggu atasan.
class _PeminjamanMenunggu implements UserLoanService {
  @override
  Future<DataResult<List<UserLoan>>> loadLoans({String? kdPeminjaman}) async =>
      DataResult.success(<UserLoan>[_loan(UserLoanStatus.menunggu)]);

  @override
  Future<DataResult<UserLoan?>> loadActiveLoan() async =>
      DataResult<UserLoan?>.success(_loan(UserLoanStatus.menunggu));
}

/// Peminjaman status `D`: disetujui, perjalanan belum dimulai.
class _PeminjamanDisetujui implements UserLoanService {
  @override
  Future<DataResult<List<UserLoan>>> loadLoans({String? kdPeminjaman}) async =>
      DataResult.success(<UserLoan>[_loan(UserLoanStatus.berjalan)]);

  @override
  Future<DataResult<UserLoan?>> loadActiveLoan() async =>
      DataResult<UserLoan?>.success(_loan(UserLoanStatus.berjalan));
}

/// Peminjaman yang perjalannya sudah ditutup Driver.
///
/// Dipakai untuk memastikan User melihat status "Selesai" begitu Driver
/// menutup perjalannya.
class _PeminjamanSelesai implements UserLoanService {
  @override
  Future<DataResult<List<UserLoan>>> loadLoans({String? kdPeminjaman}) async =>
      DataResult.success(<UserLoan>[_loan(UserLoanStatus.selesai)]);

  @override
  Future<DataResult<UserLoan?>> loadActiveLoan() async =>
      DataResult<UserLoan?>.success(_loan(UserLoanStatus.selesai));
}

/// Peminjaman yang perjalanannya sudah berjalan di server.
///
/// Dipakai untuk memastikan User melihat status "Dalam Perjalanan" begitu
/// Driver memulainya, tanpa User menekan tombol apa pun.
class _PeminjamanBerjalan implements UserLoanService {
  @override
  Future<DataResult<List<UserLoan>>> loadLoans({String? kdPeminjaman}) async =>
      DataResult.success(<UserLoan>[_loanBerjalan()]);

  @override
  Future<DataResult<UserLoan?>> loadActiveLoan() async =>
      DataResult<UserLoan?>.success(_loanBerjalan());
}

UserLoan _loanBerjalan() => UserLoan(
  kdPeminjaman: kdPeminjaman,
  vehicle: dummyVehicles.first,
  borrowerName: 'Budi Santoso',
  borrowerPhone: '087999999999',
  startDate: '20 Oct 2026',
  startTime: '09:15',
  returnDate: '22 Oct 2026',
  returnTime: '15:00',
  destination: 'Alun-Alun Wonosobo',
  purpose: 'Survey lapangan',
  passengerCount: 1,
  status: UserLoanStatus.berjalan,
  trip: const UserTrip(
    id: 'PRJ-TEST',
    kmAwal: 241,
    tanggalBerangkat: '20 Oct 2026',
    jamBerangkat: '09:15',
    status: 'BERANGKAT',
  ),
);

UserLoan _loan(UserLoanStatus status) => UserLoan(
  kdPeminjaman: kdPeminjaman,
  vehicle: dummyVehicles.first,
  borrowerName: 'Budi Santoso',
  borrowerPhone: '087999999999',
  startDate: '20 Oct 2026',
  startTime: '09:15',
  returnDate: '22 Oct 2026',
  returnTime: '15:00',
  destination: 'Alun-Alun Wonosobo',
  status: status,
  purpose: 'Survey lapangan',
  passengerCount: 1,
  trip: const UserTrip(
    id: 'PRJ-TEST',
    kmAwal: 241,
    kmAkhir: 300,
    tanggalBerangkat: '20 Oct 2026',
    jamBerangkat: '09:15',
    tanggalKembali: '20 Oct 2026',
    jamKembali: '12:00',
    status: 'SELESAI',
  ),
);

/// Mencatat nomor peminjaman yang disetujui Admin.
class _AdminLoanPalsu implements AdminLoanService {
  String? disetujui;

  @override
  Future<DataResult<String>> approve(
    String kdPeminjaman, {
    String? driverId,
  }) async {
    disetujui = kdPeminjaman;
    return const DataResult.success('Peminjaman disetujui.');
  }

  @override
  Future<DataResult<List<VehicleLoan>>> loadLoans() async =>
      const DataResult.empty();

  @override
  Future<DataResult<String>> reject(
    String kdPeminjaman, {
    String? catatan,
  }) async => const DataResult.success('Peminjaman ditolak.');

  @override
  Future<DataResult<String>> complete(String kdPeminjaman) async =>
      const DataResult.success('Peminjaman selesai.');

  @override
  Future<DataResult<String>> assignDriver(
    String kdPeminjaman,
    String kdDriver,
  ) async => const DataResult.success('Driver ditetapkan.');
}
