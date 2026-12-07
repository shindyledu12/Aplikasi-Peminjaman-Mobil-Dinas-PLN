// Pengujian alur Driver: persetujuan Driver, tahap tugas, pengajuan
// pengisian, dan penyelesaian perjalanan.
//
// Yang diuji di sini:
//  1. Admin menyetujui != Driver siap menjalankan. Perjalanan baru boleh
//     dimulai setelah Driver menerima penugasannya.
//  2. Tahap tugas dihitung dari data, bukan dari urutan klik.
//  3. Driver hanya melihat dan menyentuh penugasannya sendiri.
//  4. Form pengajuan mengikuti jenis energi kendaraan sebenarnya.
//  5. Penyelesaian perjalanan tidak menanyakan odometer; angkanya terisi
//     otomatis dari catatan dan jarak tempuh perjalanan.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_plnmobile/models/driver.dart';
import 'package:flutter_application_plnmobile/models/driver_task.dart';
import 'package:flutter_application_plnmobile/models/user_loan.dart';
import 'package:flutter_application_plnmobile/models/fueling_request.dart';
import 'package:flutter_application_plnmobile/models/titik_lokasi.dart';
import 'package:flutter_application_plnmobile/models/vehicle.dart';
import 'package:flutter_application_plnmobile/pages/driver/driver_energy_page.dart';
import 'package:flutter_application_plnmobile/pages/driver/driver_shell_page.dart';
import 'package:flutter_application_plnmobile/pages/driver/driver_task_detail_page.dart';
import 'package:flutter_application_plnmobile/pages/driver/driver_trip_confirm_page.dart';
import 'package:flutter_application_plnmobile/pages/driver/driver_trip_page.dart';
import 'package:flutter_application_plnmobile/pages/driver/driver_receipt_page.dart';
import 'package:flutter_application_plnmobile/pages/driver/driver_waiting_page.dart';
import 'package:flutter_application_plnmobile/pages/driver/fueling_request_page.dart';
import 'package:flutter_application_plnmobile/widgets/photo_picker_field.dart';
import 'package:flutter_application_plnmobile/services/api_driver_service.dart';
import 'package:flutter_application_plnmobile/services/api_driver_task_service.dart';
import 'package:flutter_application_plnmobile/services/api_fueling_request_service.dart';
import 'package:flutter_application_plnmobile/services/driver_task_local_store.dart';
import 'package:flutter_application_plnmobile/state/auth_state.dart';
import 'package:flutter_application_plnmobile/state/driver_task_state.dart';

import 'helpers/fake_driver_data.dart';

/// DriverTask dengan nilai yang bisa diubah per test.
DriverTask _task({
  bool accDriver = true,
  LoanStatusKode status = LoanStatusKode.disetujui,
  TripStatus? tripStatus,
  String jenisBbm = 'Pertal',
  String kdDriver = FakeDriverData.kdDriver,
  String? tanggalBerangkat,
  String? jamBerangkat,
  double? jarakKm,
  double kmAwal = 241,
  double? kmAkhir = 268,
}) => DriverTask(
  kdPeminjaman: 'PJM202610160001',
  borrowerName: 'Budi Santoso',
  borrowerPhone: '087999999999',
  vehicleCode: 'M007',
  vehicleName: 'Avanza 2',
  plateNumber: 'AA 123 BW',
  vehicleType: VehicleType.mobil,
  kdDriver: kdDriver,
  driverName: 'Joko',
  startDate: '16 Oct 2026',
  startTime: '14:36',
  returnDate: '20 Oct 2026',
  returnTime: '18:00',
  tujuan: 'Alun-Alun Wonosobo',
  keperluan: 'survey lapangan',
  jumlahPenumpang: 2,
  status: 'disetujui',
  statusKode: status,
  jenisBbmKendaraan: jenisBbm,
  accDriver: accDriver,
  jarakKm: jarakKm,
  perjalanan: tripStatus == null
      ? null
      : DriverTrip(
          kdPerjalanan: 'PRJ1',
          status: tripStatus,
          kmAwal: kmAwal,
          kmAkhir: kmAkhir,
          tanggalBerangkat: tanggalBerangkat,
          jamBerangkat: jamBerangkat,
        ),
);

/// State yang sudah diisi tanpa memanggil HTTP.
DriverTaskState _state({
  List<DriverTask> tasks = const <DriverTask>[],
  List<FillingRequest> requests = const <FillingRequest>[],
}) => DriverTaskState()..setForTest(tasks: tasks, requests: requests);

/// Service driver versi offline untuk menguji pemetaan akun ke kode driver.
///
/// [dariLogin] adalah kode driver yang sudah ikut di respons login, dan
/// [dariAkun] adalah kode yang backend kembalikan ketika aplikasi mencari
/// lewat `kd_user` dan sudah memfilter dengan benar.
class _FakeDriverService implements DriverService {
  const _FakeDriverService({required this.dariLogin, required this.dariAkun});

  final String dariLogin;
  final String dariAkun;

  @override
  Future<DataResult<String>> resolveMyDriverCode({
    String? kdDriver,
    String? kdUser,
    String? nama,
    String? noTelp,
  }) async {
    final String kode = (kdDriver ?? '').trim();
    if (kode.isNotEmpty) {
      return DataResult.success(kode);
    }
    return dariAkun.isEmpty
        ? const DataResult<String>.empty()
        : DataResult<String>.success(dariAkun);
  }

  @override
  Future<DataResult<List<Driver>>> loadDrivers({
    bool hanyaTersedia = false,
  }) async => const DataResult.empty();

  @override
  Future<DataResult<Driver?>> loadMyProfile({String? kdDriver}) async =>
      const DataResult<Driver?>.empty();

  @override
  Future<DataResult<List<UserLoan>>> loadMyTasks({String? kdDriver}) async =>
      const DataResult.empty();
}

/// Service driver yang meniru `driver.php` sungguhan: daftar semua driver
/// beserta nama dan nomor teleponnya, tanpa memfilter `kd_user`.
///
/// Dipakai untuk menguji pencarian identitas cadangan.
class _FakeDriverListService implements DriverService {
  const _FakeDriverListService(this.daftar);

  final List<Map<String, String>> daftar;

  @override
  Future<DataResult<String>> resolveMyDriverCode({
    String? kdDriver,
    String? kdUser,
    String? nama,
    String? noTelp,
  }) async {
    final String kode = (kdDriver ?? '').trim();
    if (kode.isNotEmpty) {
      return DataResult.success(kode);
    }

    // Meniru `driver.php?kd_user=`: kalau backend sudah memfilter, hasilnya
    // tepat satu baris. Kalau belum, backend mengembalikan semua baris dan
    // aplikasi lanjut ke pencocokan identitas.
    if (kdUser != null && kdUser.isNotEmpty && daftar.length == 1) {
      return DataResult<String>.success(daftar.first['id']!);
    }

    final String cariNama = (nama ?? '').trim().toLowerCase();
    final String cariTelp = (noTelp ?? '').trim();
    if (cariNama.isEmpty || cariTelp.isEmpty) {
      return const DataResult<String>.empty();
    }

    final List<String> kandidat = <String>[];
    for (final Map<String, String> baris in daftar) {
      if (baris['nama']!.trim().toLowerCase() == cariNama &&
          baris['no_telp']!.trim() == cariTelp) {
        kandidat.add(baris['id']!);
      }
    }

    return kandidat.length == 1
        ? DataResult<String>.success(kandidat.first)
        : const DataResult<String>.empty();
  }

  @override
  Future<DataResult<List<Driver>>> loadDrivers({
    bool hanyaTersedia = false,
  }) async => DataResult.success(
    daftar
        .map(
          (Map<String, String> b) => Driver(
            id: b['id']!,
            name: b['nama']!,
            status: DriverStatus.available,
            phone: b['no_telp']!,
          ),
        )
        .toList(),
  );

  @override
  Future<DataResult<Driver?>> loadMyProfile({String? kdDriver}) async =>
      const DataResult<Driver?>.empty();

  @override
  Future<DataResult<List<UserLoan>>> loadMyTasks({String? kdDriver}) async =>
      const DataResult.empty();
}

/// Service yang selalu gagal, meniru backend yang belum mendukung aksi
/// Driver.
class _GagalService implements FillingRequestService {
  const _GagalService();

  @override
  Future<DataResult<List<FillingRequest>>> loadMyRequests({
    String? kdDriver,
  }) async => const DataResult.error('Endpoint belum ada.');

  @override
  Future<DataResult<List<FillingRequest>>> loadAllRequests() async =>
      const DataResult.error('Endpoint belum ada.');

  @override
  Future<DataResult<FillingRequest>> submitRequest({
    required FillingRequest request,
    required String kdUser,
  }) async => const DataResult.error('Endpoint belum ada.');

  @override
  Future<DataResult<FillingRequest>> submitSelfServiceFueling({
    required String kdDriver,
    required String kdKendaraan,
    required String kdBbm,
    required double liter,
    required String kdUser,
    double? km,
    double? indikator,
    String? catatan,
    String? foto,
    int? hargaPerLiter,
    EnergyKind energi = EnergyKind.bbm,
    String? kdTarif,
    double? kwh,
  }) async => const DataResult.error('Endpoint belum ada.');

  @override
  Future<DataResult<String?>> acceptTask({
    required String kdPeminjaman,
    required String kdDriver,
    required String kdUser,
  }) async => const DataResult.error('Endpoint belum ada.');

  @override
  Future<DataResult<String?>> simpanKeberangkatan({
    required String kdPeminjaman,
    required double jarakKm,
    String? jamMulai,
    String? jamSelesai,
    String? lokasiJemput,
    TitikLokasi? jemput,
    TitikLokasi? tujuanTitik,
  }) async => const DataResult.error('Endpoint belum ada.');

  @override
  Future<DataResult<double?>> ambilJarak({
    required String kdPeminjaman,
  }) async => const DataResult<double?>.error('Endpoint belum ada.');

  @override
  Future<DataResult<String?>> approveRequest({
    required String kdPengisian,
  }) async => const DataResult.error('Endpoint belum ada.');

  @override
  Future<DataResult<String?>> rejectRequest({
    required String kdPengisian,
    required String catatan,
  }) async => const DataResult.error('Endpoint belum ada.');

  @override
  Future<DataResult<String?>> startTrip({
    required String kdPeminjaman,
    required String kdDriver,
    String? kdUser,
  }) async => const DataResult.error('Endpoint belum ada.');

  @override
  Future<DataResult<String?>> saveReceipt({
    String kdPeminjaman = '',
    String? kdPengisian,
    required String kdDriver,
    required String fotoStruk,
  }) async => const DataResult.error('Endpoint belum ada.');

  @override
  Future<DataResult<String?>> completeTrip({
    required String kdPeminjaman,
    required String kdDriver,
    required double kmAwal,
    required double kmAkhir,
    required String tanggal,
    required String jam,
    String keterangan = '',
    String? fotoStruk,
    String? kdUser,
  }) async => const DataResult.error('Endpoint belum ada.');

  @override
  Future<DataResult<String>> unggahFoto({
    required List<int> bytes,
    required String filename,
    required String kdUser,
    required String kdPeminjaman,
    required String jenis,
  }) async => const DataResult.error('Endpoint belum ada.');

  @override
  Future<DataResult<String>> uploadFoto({
    required List<int> bytes,
    required String filename,
    required String kdUser,
    required String kdPeminjaman,
    required String jenis,
  }) async => const DataResult.error('Endpoint belum ada.');
}

void main() {
  group('Identitas driver dari akun yang login', () {
    test('kode driver dari respons login dipakai langsung', () async {
      final DriverService service = _FakeDriverService(
        dariLogin: 'A001',
        dariAkun: 'A001',
      );

      final DataResult<String> hasil = await service.resolveMyDriverCode(
        kdDriver: 'A001',
        kdUser: 'DRV001',
      );

      expect(hasil.isSuccess, isTrue);
      expect(hasil.data, 'A001');
    });

    test('kalau login tidak mengirim kd_driver, dicari lewat akun', () async {
      final DriverService service = _FakeDriverService(
        dariLogin: 'A001',
        dariAkun: 'A001',
      );

      final DataResult<String> hasil = await service.resolveMyDriverCode(
        kdUser: 'DRV001',
      );

      expect(hasil.isSuccess, isTrue);
      expect(hasil.data, 'A001');
    });

    test('akun yang belum tertaut menghasilkan hasil kosong', () async {
      final DriverService service = _FakeDriverService(
        dariLogin: '',
        dariAkun: '',
      );

      final DataResult<String> hasil = await service.resolveMyDriverCode(
        kdUser: 'DRV999',
      );

      expect(hasil.isEmpty, isTrue);
    });

    test('nama dan nomor telepon dipakai sebagai identitas cadangan', () async {
      // Backend belum mengirim kd_driver dan driver.php belum memfilter.
      final DriverService service = const _FakeDriverListService(
        <Map<String, String>>[
          <String, String>{
            'id': 'A001',
            'nama': 'Joko',
            'no_telp': '089888009889',
          },
          <String, String>{'id': 'UP3.00', 'nama': 'Yoyon', 'no_telp': '081'},
        ],
      );

      final DataResult<String> hasil = await service.resolveMyDriverCode(
        kdUser: 'DRV001',
        nama: 'Joko',
        noTelp: '089888009889',
      );

      expect(hasil.isSuccess, isTrue);
      expect(hasil.data, 'A001');
    });

    test(
      'nama yang sama tapi nomor telepon berbeda tidak dicocokkan',
      () async {
        final DriverService service = const _FakeDriverListService(
          <Map<String, String>>[
            <String, String>{
              'id': 'A001',
              'nama': 'Joko',
              'no_telp': '089888009889',
            },
          ],
        );

        final DataResult<String> hasil = await service.resolveMyDriverCode(
          nama: 'Joko',
          noTelp: '089999999999',
        );

        expect(hasil.isEmpty, isTrue);
      },
    );

    test('kandidat yang lebih dari satu tidak ditebak', () async {
      // Dua driver dengan nama dan nomor telepon sama persis.
      final DriverService service = const _FakeDriverListService(
        <Map<String, String>>[
          <String, String>{
            'id': 'A001',
            'nama': 'Joko',
            'no_telp': '089888009889',
          },
          <String, String>{
            'id': 'A002',
            'nama': 'Joko',
            'no_telp': '089888009889',
          },
        ],
      );

      final DataResult<String> hasil = await service.resolveMyDriverCode(
        nama: 'Joko',
        noTelp: '089888009889',
      );

      // Tidak aman memilih salah satu, jadi hasilnya kosong.
      expect(hasil.isEmpty, isTrue);
    });
  });

  group('State Driver saat akun belum terhubung', () {
    test('ditandai terpisah dari "belum ada penugasan"', () async {
      final DriverTaskState state = DriverTaskState(
        taskService: const FakeDriverTaskService(),
        fuelingService: const FakeFuelingRequestService(),
      );

      // Akun tanpa kd_driver dan tanpa baris driver di backend.
      await state.load(kdDriver: '', kdUser: 'DRV999', paksa: true);

      expect(state.akunBelumTerhubung, isTrue);
      expect(state.tasks, isEmpty);
      // Bukan error jaringan: pesannya tetapnull supaya halaman menampilkan
      // keterangan yang tepat, bukan "Gagal memuat".
      expect(state.error, isNull);
    });

    test('akun yang terhubung memuat penugasannya', () async {
      final DriverTaskState state = DriverTaskState(
        taskService: const FakeDriverTaskService(),
        fuelingService: const FakeFuelingRequestService(),
      );

      await state.load(kdDriver: 'A001', kdUser: 'DRV001', paksa: true);

      expect(state.akunBelumTerhubung, isFalse);
      expect(state.tasks, isNotEmpty);
      for (final DriverTask task in state.tasks) {
        expect(task.kdDriver, 'A001');
      }
    });
  });

  group('Cadangan lokal saat backend belum mendukung aksi Driver', () {
    setUp(() => DriverTaskLocalStore.untukTest = DriverTaskLocalPalsu());
    tearDown(() => DriverTaskLocalStore.untukTest = null);

    test('server yang belum siap ditandai', () async {
      final DriverTaskState state = DriverTaskState(
        taskService: const FakeDriverTaskService(),
        fuelingService: const _GagalService(),
      );

      await state.load(kdDriver: 'A001', kdUser: 'DRV001', paksa: true);

      expect(state.serverBelumSiap, isTrue);
      // Penugasan tetap terbaca; yang gagal hanya daftar pengajuan.
      expect(state.tasks, isNotEmpty);
    });

    test('terima penugasan tetapadvance walau server belum siap', () async {
      final DriverTaskState state = DriverTaskState(
        taskService: const FakeDriverTaskService(),
        fuelingService: const _GagalService(),
      );

      await state.load(kdDriver: 'A001', kdUser: 'DRV001', paksa: true);
      expect(
        state.stageOf(state.tasks.first),
        DriverTaskStage.menungguPersetujuanDriver,
      );

      final DriverTask task = state.tasks.first;
      final String? error = await state.acceptTask(task);

      expect(error, isNull);
      // Tahap berikutnya: perlu mengajukan pengisian.
      expect(state.stageOf(state.tasks.first), DriverTaskStage.perluPengisian);
      expect(state.adaProgresLokal, isTrue);
    });

    test('progres lokal bertahan setelah aplikasi dibuka lagi', () async {
      final DriverTaskState pertama = DriverTaskState(
        taskService: const FakeDriverTaskService(),
        fuelingService: const _GagalService(),
      );
      await pertama.load(kdDriver: 'A001', kdUser: 'DRV001', paksa: true);
      await pertama.acceptTask(pertama.tasks.first);

      // State baru membaca penyimpanan yang sama.
      final DriverTaskState kedua = DriverTaskState(
        taskService: const FakeDriverTaskService(),
        fuelingService: const _GagalService(),
      );
      await kedua.load(kdDriver: 'A001', kdUser: 'DRV001', paksa: true);

      expect(kedua.stageOf(kedua.tasks.first), DriverTaskStage.perluPengisian);
    });

    test('muat ulang tanpa nama dan telepon tetap menjaga identitas', () async {
      // Ini yang terjadi setelah Driver mengirim pengajuan: state dimuat ulang
      // tanpa nama dan nomor telepon. Kalau identitasnya hilang, akunnya
      // dianggap belum terhubung dan penugasannya lenyap.
      final DriverTaskState state = DriverTaskState(
        taskService: const FakeDriverTaskService(),
        fuelingService: const _GagalService(),
      );

      await state.load(
        kdDriver: 'A001',
        kdUser: 'DRV001',
        nama: 'Joko',
        noTelp: '089888009889',
        paksa: true,
      );
      expect(state.akunBelumTerhubung, isFalse);

      // Muat ulang tanpa nama dan nomor telepon.
      await state.load(kdDriver: 'A001', kdUser: 'DRV001', paksa: true);

      expect(state.akunBelumTerhubung, isFalse);
      expect(state.tasks, isNotEmpty);
    });
  });

  group('Status mengikuti master ref_status', () {
    test('kode status sama dengan yang dipakai database', () {
      // Master `ref_status`, group `transaksi`:
      // P = Pengajuan, D = Disetujui, S = Selesai, T = Ditolak.
      expect(FillingRequestStatus.menunggu.kode, 'P');
      expect(FillingRequestStatus.disetujui.kode, 'D');
      expect(FillingRequestStatus.selesai.kode, 'S');
      expect(FillingRequestStatus.ditolak.kode, 'T');
    });

    test('status dari database dibaca dengan benar', () {
      expect(
        FillingRequestStatusX.dariKode('P'),
        FillingRequestStatus.menunggu,
      );
      expect(
        FillingRequestStatusX.dariKode('D'),
        FillingRequestStatus.disetujui,
      );
      expect(FillingRequestStatusX.dariKode('S'), FillingRequestStatus.selesai);
      expect(FillingRequestStatusX.dariKode('T'), FillingRequestStatus.ditolak);
    });

    test('hanya status disetujui yang mengizinkan memulai perjalanan', () {
      expect(FillingRequestStatus.disetujui.bolehMulaiPerjalanan, isTrue);
      expect(FillingRequestStatus.menunggu.bolehMulaiPerjalanan, isFalse);
      expect(FillingRequestStatus.ditolak.bolehMulaiPerjalanan, isFalse);
      expect(FillingRequestStatus.selesai.bolehMulaiPerjalanan, isFalse);
    });
  });

  group('Jenis BBM dari master dt_bbm', () {
    test('jenis BBM kendaraan dipetakan ke kode master', () {
      // Nilai di kendaraan memang lebih pendek dari nama master.
      expect(JenisBbm.dariKendaraan('Pertam').kode, 'BBM001');
      expect(JenisBbm.dariKendaraan('Pertam').nama, 'PERTAMAX');
      expect(JenisBbm.dariKendaraan('Pertamax').kode, 'BBM001');

      expect(JenisBbm.dariKendaraan('Pertal').kode, 'BBM002');
      expect(JenisBbm.dariKendaraan('Pertal').nama, 'PERTALITE');
      expect(JenisBbm.dariKendaraan('Pertalite').kode, 'BBM002');
    });

    test('jenis yang tidak dikenal memakai default yang valid', () {
      final JenisBbm hasil = JenisBbm.dariKendaraan('');

      expect(hasil.kode, 'BBM001');
      expect(hasil.harga, greaterThan(0));
    });
  });

  group('Pembacaan pengajuan dari backend', () {
    test('baris tabel pengisian dibaca lengkap', () {
      // Bentuk respons `alur_driver.php?aksi=daftar` untuk tabel pengisian
      // yang sudah ada di database.
      final FillingRequest request =
          ApiFuelingRequestService.parseRequest(<String, dynamic>{
            'kd_pengisian': 'TRX004',
            'kd_peminjaman': 'PJM202610200001',
            'kd_kendaraan': 'M009',
            'kd_driver': 'A001',
            'nama_driver': 'Joko',
            'nama_peminjam': 'Budi Santoso',
            'plat': 'AA 123 Bmw',
            'energi': 'bbm',
            'jenis_bbm': 'BBM001',
            'indikator': 25,
            'liter': 10,
            'kwh': null,
            'catatan': 'Sisa BBM seperempat',
            'catatan_admin': null,
            'foto_indikator': 'foto_indikator_20261020120000.jpg',
            'foto_struk': null,
            'foto': 'foto_indikator_20261020120000.jpg',
            'status': 'P',
            'tanggal': '2026-10-20',
          });

      expect(request.kdPengisian, 'TRX004');
      expect(request.kdPeminjaman, 'PJM202610200001');
      expect(request.energi, EnergyKind.bbm);
      expect(request.status, FillingRequestStatus.menunggu);
      expect(request.indikator, 25);
      expect(request.liter, 10);
      expect(request.namaDriver, 'Joko');
      expect(request.namaPeminjam, 'Budi Santoso');
      expect(request.plat, 'AA 123 Bmw');
      // Foto bukti ikut terbaca supaya bisa ditampilkan di sisi Admin.
      expect(request.punyaFotoIndikator, isTrue);
      expect(request.foto, 'foto_indikator_20261020120000.jpg');
    });

    test('status disetujui terbaca sebagai boleh mulai perjalanan', () {
      final FillingRequest request =
          ApiFuelingRequestService.parseRequest(<String, dynamic>{
            'kd_pengisian': 'CHG20261020001',
            'energi': 'listrik',
            'status': 'D',
            'kwh': 20,
            'foto': 'bukti.jpg',
          });

      expect(request.energi, EnergyKind.listrik);
      expect(request.status, FillingRequestStatus.disetujui);
      expect(request.disetujui, isTrue);
      expect(request.kwh, 20);
    });
  });

  group('Jenis energi kendaraan', () {
    test('jenis_bbm kosong berarti kendaraan listrik', () {
      // Sesuai `dt_kendaraan`: jenis_bbm terisi (Pertal/Pertam) untuk
      // kendaraan bensin, dan kosong untuk kendaraan listrik.
      expect(_task(jenisBbm: 'Pertal').listrik, isFalse);
      expect(_task(jenisBbm: 'Pertam').listrik, isFalse);
      expect(_task(jenisBbm: '').listrik, isTrue);
      expect(_task(jenisBbm: '   ').listrik, isTrue);
    });

    test('jenis energi sesuai jenis_bbm', () {
      expect(_task(jenisBbm: 'Pertal').energi, EnergyKind.bbm);
      expect(_task(jenisBbm: '').energi, EnergyKind.listrik);
    });
  });

  group('Tahap tugas Driver', () {
    test('Admin sudah menyetujui tapi Driver belum menerima', () {
      final DriverTaskState state = _state();
      final DriverTask task = _task(accDriver: false);

      expect(state.stageOf(task), DriverTaskStage.menungguPersetujuanDriver);
      // Perjalanan belum boleh dimulai.
      expect(state.bolehMulaiPerjalanan(task), isFalse);
      // Driver boleh menerima penugasannya.
      expect(state.bolehMenerima(task), isTrue);
    });

    test('Driver sudah menerima tapi belum mengajukan pengisian', () {
      final DriverTaskState state = _state();
      final DriverTask task = _task(accDriver: true);

      expect(state.stageOf(task), DriverTaskStage.perluPengisian);
      // Driver kini diizinkan memulai perjalanan langsung tanpa mengisi BBM.
      expect(state.bolehMulaiPerjalanan(task), isTrue);
      expect(state.bolehMenerima(task), isFalse);
    });

    test('pengajuan menunggu persetujuan Admin', () {
      final DriverTaskState state = _state(
        tasks: <DriverTask>[_task(accDriver: true)],
        requests: <FillingRequest>[
          FillingRequest(
            kdPengisian: 'PGB1',
            kdPeminjaman: 'PJM202610160001',
            kdKendaraan: 'M007',
            kdDriver: FakeDriverData.kdDriver,
            energi: EnergyKind.bbm,
            status: FillingRequestStatus.menunggu,
            indikator: 25,
            liter: 10,
            fotoIndikator: 'indikator.jpg',
          ),
        ],
      );

      expect(
        state.stageOf(_task(accDriver: true)),
        DriverTaskStage.menungguPersetujuanPengisian,
      );
      // Pengajuan yang belum disetujui tidak cukup untuk memulai perjalanan.
      expect(state.bolehMulaiPerjalanan(_task(accDriver: true)), isFalse);
    });

    test('pengajuan disetujui membuat Driver boleh berangkat', () {
      final DriverTaskState state = _state(
        tasks: <DriverTask>[_task(accDriver: true)],
        requests: <FillingRequest>[
          FillingRequest(
            kdPengisian: 'PGB1',
            kdPeminjaman: 'PJM202610160001',
            kdKendaraan: 'M007',
            kdDriver: FakeDriverData.kdDriver,
            energi: EnergyKind.bbm,
            status: FillingRequestStatus.disetujui,
            indikator: 25,
            liter: 10,
            fotoIndikator: 'indikator.jpg',
          ),
        ],
      );

      expect(
        state.stageOf(_task(accDriver: true)),
        DriverTaskStage.siapBerangkat,
      );
      expect(state.bolehMulaiPerjalanan(_task(accDriver: true)), isTrue);
    });

    test('pengajuan ditolak mengembalikan Driver ke tahap pengajuan', () {
      final DriverTaskState state = _state(
        tasks: <DriverTask>[_task(accDriver: true)],
        requests: <FillingRequest>[
          FillingRequest(
            kdPengisian: 'PGB1',
            kdPeminjaman: 'PJM202610160001',
            kdKendaraan: 'M007',
            kdDriver: FakeDriverData.kdDriver,
            energi: EnergyKind.bbm,
            status: FillingRequestStatus.ditolak,
            indikator: 25,
            liter: 10,
            fotoIndikator: 'indikator.jpg',
          ),
        ],
      );

      expect(
        state.stageOf(_task(accDriver: true)),
        DriverTaskStage.perluPengisian,
      );
      // Driver tetap boleh memulai perjalanan langsung walau pengajuan ditolak/belum diisi.
      expect(state.bolehMulaiPerjalanan(_task(accDriver: true)), isTrue);
    });

    test('perjalanan sedang berjalan', () {
      final DriverTaskState state = _state();
      final DriverTask task = _task(
        accDriver: true,
        tripStatus: TripStatus.berjalan,
      );

      expect(state.stageOf(task), DriverTaskStage.sedangBerjalan);
      expect(state.bolehMulaiPerjalanan(task), isFalse);
    });

    test('perjalanan selesai', () {
      final DriverTaskState state = _state();
      final DriverTask task = _task(
        accDriver: true,
        tripStatus: TripStatus.selesai,
      );

      expect(state.stageOf(task), DriverTaskStage.selesai);
    });

    test('peminjaman yang ditolak bukan pekerjaan Driver', () {
      final DriverTaskState state = _state();
      final DriverTask task = _task(
        accDriver: false,
        status: LoanStatusKode.ditolak,
      );

      expect(state.bolehMenerima(task), isFalse);
      expect(state.bolehMulaiPerjalanan(task), isFalse);
    });
  });

  group('Pembacaan penugasan', () {
    test('hanya penugasan milik driver yang diminta yang dimuat', () async {
      final DataResult<List<DriverTask>> hasil =
          await const FakeDriverTaskService().loadMyTasks(kdDriver: 'A001');

      expect(hasil.isSuccess, isTrue);
      expect(hasil.data, isNotNull);
      for (final DriverTask task in hasil.data!) {
        expect(task.kdDriver, 'A001');
      }
    });

    test('driver lain tidak mendapat penugasan milik orang', () async {
      final DataResult<List<DriverTask>> hasil =
          await const FakeDriverTaskService().loadMyTasks(kdDriver: 'DRV-999');

      // Tidak ada penugasan untuk driver itu, jadi hasilnya kosong.
      expect(hasil.isEmpty, isTrue);
    });

    test('baris tanpa kd_driver tidak menjadi tugas siapa pun', () {
      final Map<String, dynamic> json = <String, dynamic>{
        'kd_peminjaman': 'PJM1',
        'kd_driver': '',
        'status_kode': 'D',
      };

      expect(ApiDriverTaskService.parseTask(json), isNull);
    });
  });

  group('Halaman detail penugasan', () {
    Widget host(Widget child, {required DriverTaskState state}) => MaterialApp(
      home: DriverTaskStateScope(
        state: state,
        child: AuthStateScope(
          state: AuthState()
            ..pulihkanSesi(<String, dynamic>{
              'tipe': 'driver',
              'kd_user': 'DRV001',
              'role': '3',
              'kd_driver': FakeDriverData.kdDriver,
              'profil': <String, dynamic>{'name': 'Joko'},
            }),
          child: child,
        ),
      ),
    );

    testWidgets('menampilkan tombol Terima Pengajuan saat belum diterima', (
      tester,
    ) async {
      final DriverTaskState state = _state();
      await tester.pumpWidget(
        host(DriverTaskDetailPage(task: _task(accDriver: false)), state: state),
      );
      await tester.pumpAndSettle();

      expect(find.text('Terima Pengajuan'), findsOneWidget);
      expect(find.text('Mulai Perjalanan'), findsNothing);
    });

    testWidgets('driver bisa mulai perjalanan atau ajukan pengisian setelah menerima tugas', (
      tester,
    ) async {
      final DriverTaskState state = _state();
      await tester.pumpWidget(
        host(DriverTaskDetailPage(task: _task(accDriver: true)), state: state),
      );
      await tester.pumpAndSettle();

      expect(find.text('Mulai Perjalanan'), findsOneWidget);
      expect(find.text('Ajukan Pengisian BBM / Daya'), findsOneWidget);
    });

    testWidgets('menampilkan-vehicle, peminjam, dan tujuan penugasan', (
      tester,
    ) async {
      final DriverTaskState state = _state();
      await tester.pumpWidget(
        host(DriverTaskDetailPage(task: _task(accDriver: true)), state: state),
      );
      await tester.pumpAndSettle();

      expect(find.text('Avanza 2'), findsWidgets);
      expect(find.text('AA 123 BW'), findsWidgets);
      expect(find.text('Budi Santoso'), findsWidgets);
      expect(find.text('Alun-Alun Wonosobo'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });

  group('Form pengajuan pengisian', () {
    Widget host(Widget child, {required DriverTask task}) => MaterialApp(
      home: DriverTaskStateScope(
        state: _state(),
        child: AuthStateScope(
          state: AuthState()
            ..pulihkanSesi(<String, dynamic>{
              'tipe': 'driver',
              'kd_user': 'DRV001',
              'role': '3',
              'kd_driver': FakeDriverData.kdDriver,
              'profil': <String, dynamic>{'name': 'Joko'},
            }),
          child: child,
        ),
      ),
    );

    testWidgets('kendaraan bensin memakai form BBM', (tester) async {
      await tester.pumpWidget(
        host(
          FuelingRequestPage(task: _task(jenisBbm: 'Pertal')),
          task: _task(jenisBbm: 'Pertal'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pengajuan Pengisian BBM'), findsOneWidget);
      expect(find.text('Kirim ke Admin'), findsOneWidget);
      expect(find.text('Jumlah Liter (L)'), findsOneWidget);
      // Untuk BBM, sisa BBM sudah tergambar di foto indikator, jadi
      // persentase sisa tidak lagi ditanyakan.
      expect(find.text('Sisa BBM sebelum perjalanan (%)'), findsNothing);
      // Form listrik tidak boleh muncul di kendaraan bensin.
      expect(find.text('Persentase daya (%)'), findsNothing);
      expect(find.text('Kebutuhan pengisian (kWh)'), findsNothing);
    });

    testWidgets('kendaraan listrik memakai form daya', (tester) async {
      await tester.pumpWidget(
        host(
          FuelingRequestPage(task: _task(jenisBbm: '')),
          task: _task(jenisBbm: ''),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pengajuan Pengisian Daya Listrik'), findsOneWidget);
      expect(find.text('Kirim ke Admin'), findsOneWidget);
      expect(find.text('Persentase daya (%)'), findsOneWidget);
      expect(find.text('Jumlah kWh'), findsOneWidget);
      // Form BBM tidak boleh muncul di kendaraan listrik.
      expect(find.text('Sisa BBM sebelum perjalanan (%)'), findsNothing);
      expect(find.text('Jumlah yang diajukan (liter)'), findsNothing);
    });

    testWidgets('foto indikator wajib diisi', (tester) async {
      await tester.pumpWidget(
        host(FuelingRequestPage(task: _task()), task: _task()),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Foto speedometer / indikator BBM wajib diisi'),
        findsOneWidget,
      );
    });

    testWidgets('nilai indikator di luar rentang ditolak', (tester) async {
      // Persentase hanya ditanyakan untuk kendaraan listrik. Untuk BBM, sisa
      // BBM sudah tergambar di foto indikator.
      await tester.pumpWidget(
        host(
          FuelingRequestPage(task: _task(jenisBbm: '')),
          task: _task(jenisBbm: ''),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, '150');
      await tester.pumpAndSettle();

      final submit = find.text('Kirim ke Admin');
      await tester.ensureVisible(submit);
      await tester.pumpAndSettle();
      await tester.tap(submit);
      await tester.pumpAndSettle();

      expect(find.text('Nilai harus antara 0 dan 100'), findsOneWidget);
    });
  });

  group('Layar perjalanan Driver', () {
    /// Membangun layar perjalanan dengan satu penugasan.
    Widget host(DriverTask task) => MaterialApp(
      home: DriverTaskStateScope(
        state: _state(tasks: <DriverTask>[task]),
        child: DriverTripPage(task: task),
      ),
    );

    testWidgets(
      'perjalanan belum dimulai menampilkan tombol Mulai Perjalanan',
      (tester) async {
        await tester.pumpWidget(host(_task()));
        await tester.pumpAndSettle();

        expect(find.text('Mulai Perjalanan'), findsWidgets);
        expect(find.text('Selesaikan Perjalanan'), findsNothing);

        // Timer detak harus dihentikan sebelum test selesai.
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'perjalanan berjalan menampilkan tombol Selesaikan Perjalanan',
      (tester) async {
        final DriverTask task = _task(
          tripStatus: TripStatus.berjalan,
          tanggalBerangkat: '16 Oct 2026',
          jamBerangkat: '14:36',
        );

        await tester.pumpWidget(host(task));
        await tester.pumpAndSettle();

        expect(find.text('Selesaikan Perjalanan'), findsOneWidget);
        expect(find.text('Mulai Perjalanan'), findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets('perjalanan berjalan menampilkan perkiraan jarak dan estimasi tiba', (
      tester,
    ) async {
      final DriverTask task = _task(
        tripStatus: TripStatus.berjalan,
        tanggalBerangkat: '16 Oct 2026',
        jamBerangkat: '14:36',
        jarakKm: 63.9,
      );

      await tester.pumpWidget(host(task));
      await tester.pumpAndSettle();

      expect(find.text('Perkiraan Jarak'), findsOneWidget);
      expect(find.text('Estimasi Tiba'), findsOneWidget);
      expect(find.text('63.9 km'), findsWidgets);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('bukti struk tidak ditampilkan di tengah perjalanan', (
      tester,
    ) async {
      final DriverTask task = _task(
        tripStatus: TripStatus.berjalan,
        tanggalBerangkat: '16 Oct 2026',
        jamBerangkat: '14:36',
      );

      await tester.pumpWidget(host(task));
      await tester.pumpAndSettle();

      // Pengisian struk tidak lagi ada di layar perjalanan; Driver cukup
      // melampirkannya di layar "Selesaikan Perjalanan", jadi tidak perlu
      // memfoto sambil mengemudi.
      expect(find.text('Bukti Struk Pembelian'), findsNothing);
      expect(find.text('Upload bukti struk'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('Form penyelesaian perjalanan', () {
    testWidgets('odometer terisi otomatis dari catatan perjalanan', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: DriverTaskStateScope(
            state: _state(),
            child: DriverTripConfirmPage(
              task: _task(tripStatus: TripStatus.berjalan),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tidak ada kolom input odometer; hanya keterangan yang diketik Driver.
      expect(find.byType(TextFormField), findsNothing);

      // Odometer awal dan akhir dihapus, cukup Total Kilometer.
      expect(find.text('Odometer Awal'), findsNothing);
      expect(find.text('Odometer Akhir'), findsNothing);
      expect(find.text('Total Kilometer'), findsOneWidget);
      expect(find.text('27.0 km'), findsOneWidget);
    });

    testWidgets('jarak tempuh dihitung otomatis dari waktu berjalan', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: DriverTaskStateScope(
            state: _state(),
            child: DriverTripConfirmPage(
              task: _task(
                tripStatus: TripStatus.berjalan,
                // Odometer akhir belum tercatat; jarak diperkirakan dari
                // waktu berjalan dan panjang rute.
                kmAkhir: null,
                jarakKm: 12.5,
                tanggalBerangkat: '2020-01-01',
                jamBerangkat: '08:00:00',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Perkiraan jarak berhenti di panjang rute yang direncanakan.
      expect(find.text('Total Kilometer'), findsOneWidget);
      expect(find.text('12.5 km'), findsOneWidget);
    });

    testWidgets('bukti struk tidak ditampilkan saat memulai perjalanan tanpa pengajuan bbm', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: DriverTaskStateScope(
            state: _state(),
            child: DriverTripConfirmPage(
              task: _task(tripStatus: TripStatus.berjalan),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Selesaikan Perjalanan'), findsWidgets);
      expect(find.text('Bukti Struk'), findsNothing);
      expect(find.byType(PhotoPickerField), findsNothing);
    });

    testWidgets('menampilkan status sudah diunggah jika struk sudah diisi setelah persetujuan admin', (
      tester,
    ) async {
      final DriverTask task = _task(tripStatus: TripStatus.berjalan);
      final DriverTaskState state = _state(
        tasks: <DriverTask>[task],
        requests: <FillingRequest>[
          const FillingRequest(
            kdPengisian: 'TRX010',
            kdPeminjaman: 'PJM202610160001',
            kdKendaraan: 'M007',
            kdDriver: FakeDriverData.kdDriver,
            energi: EnergyKind.bbm,
            status: FillingRequestStatus.disetujui,
            liter: 10,
            fotoIndikator: 'indikator.jpg',
            fotoStruk: 'struk.jpg',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: DriverTaskStateScope(
            state: state,
            child: DriverTripConfirmPage(task: task),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Bukti struk pembelian BBM/daya sudah diunggah.'),
        findsOneWidget,
      );
      expect(find.byType(PhotoPickerField), findsNothing);
    });

    testWidgets('menampilkan input bukti struk jika pengajuan disetujui tetapi struk belum diunggah', (
      tester,
    ) async {
      final DriverTask task = _task(tripStatus: TripStatus.berjalan);
      final DriverTaskState state = _state(
        tasks: <DriverTask>[task],
        requests: <FillingRequest>[
          const FillingRequest(
            kdPengisian: 'TRX011',
            kdPeminjaman: 'PJM202610160001',
            kdKendaraan: 'M007',
            kdDriver: FakeDriverData.kdDriver,
            energi: EnergyKind.bbm,
            status: FillingRequestStatus.disetujui,
            liter: 10,
            fotoIndikator: 'indikator.jpg',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: DriverTaskStateScope(
            state: state,
            child: DriverTripConfirmPage(task: task),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Bukti Struk'), findsOneWidget);
      expect(find.byType(PhotoPickerField), findsOneWidget);
    });
  });

  group('Alur bukti struk setelah persetujuan admin', () {
    DriverTaskState stateDenganData({
      List<DriverTask> tasks = const <DriverTask>[],
      List<FillingRequest> requests = const <FillingRequest>[],
    }) {
      final _MemTaskService taskSvc = _MemTaskService(tasks);
      final _MemFuelingService fuelSvc = _MemFuelingService(requests);
      return DriverTaskState(taskService: taskSvc, fuelingService: fuelSvc)
        ..setForTest(
          tasks: tasks,
          requests: requests,
          kdDriver: FakeDriverData.kdDriver,
        );
    }

    Widget host(Widget child, {required DriverTaskState state}) => MaterialApp(
      home: DriverTaskStateScope(
        state: state,
        child: AuthStateScope(
          state: AuthState()
            ..pulihkanSesi(<String, dynamic>{
              'tipe': 'driver',
              'kd_user': 'DRV001',
              'role': '3',
              'kd_driver': FakeDriverData.kdDriver,
              'profil': <String, dynamic>{'name': 'Joko'},
            }),
          child: child,
        ),
      ),
    );

    testWidgets('DriverTaskDetailPage meminta bukti struk setelah disetujui admin', (
      tester,
    ) async {
      final DriverTask task = _task(accDriver: true);
      final DriverTaskState state = stateDenganData(
        tasks: <DriverTask>[task],
        requests: <FillingRequest>[
          const FillingRequest(
            kdPengisian: 'TRX100',
            kdPeminjaman: 'PJM202610160001',
            kdKendaraan: 'M007',
            kdDriver: FakeDriverData.kdDriver,
            energi: EnergyKind.bbm,
            status: FillingRequestStatus.disetujui,
            liter: 15,
            fotoIndikator: 'indikator.jpg',
          ),
        ],
      );

      await tester.pumpWidget(
        host(DriverTaskDetailPage(task: task), state: state),
      );
      await tester.pumpAndSettle();

      expect(find.text('Masukkan Bukti Struk'), findsOneWidget);
      expect(find.text('Mulai Perjalanan'), findsNothing);
    });

    testWidgets('DriverTaskDetailPage menampilkan Mulai Perjalanan setelah bukti struk diunggah', (
      tester,
    ) async {
      final DriverTask task = _task(accDriver: true);
      final DriverTaskState state = stateDenganData(
        tasks: <DriverTask>[task],
        requests: <FillingRequest>[
          const FillingRequest(
            kdPengisian: 'TRX101',
            kdPeminjaman: 'PJM202610160001',
            kdKendaraan: 'M007',
            kdDriver: FakeDriverData.kdDriver,
            energi: EnergyKind.listrik,
            status: FillingRequestStatus.disetujui,
            kwh: 20,
            fotoIndikator: 'indikator.jpg',
            fotoStruk: 'struk.jpg',
          ),
        ],
      );

      await tester.pumpWidget(
        host(DriverTaskDetailPage(task: task), state: state),
      );
      await tester.pumpAndSettle();

      expect(find.text('Mulai Perjalanan'), findsOneWidget);
      expect(find.text('Masukkan Bukti Struk'), findsNothing);
    });

    testWidgets('DriverWaitingPage beralih ke tombol Masukkan Bukti Struk setelah disetujui admin', (
      tester,
    ) async {
      final DriverTask task = _task(accDriver: true);
      final DriverTaskState state = stateDenganData(
        tasks: <DriverTask>[task],
        requests: <FillingRequest>[
          const FillingRequest(
            kdPengisian: 'TRX102',
            kdPeminjaman: 'PJM202610160001',
            kdKendaraan: 'M007',
            kdDriver: FakeDriverData.kdDriver,
            energi: EnergyKind.bbm,
            status: FillingRequestStatus.disetujui,
            liter: 10,
            fotoIndikator: 'indikator.jpg',
          ),
        ],
      );

      await tester.pumpWidget(
        host(DriverWaitingPage(task: task), state: state),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pengajuan Disetujui Admin'), findsOneWidget);
      expect(find.text('Masukkan Bukti Struk'), findsOneWidget);

      await tester.tap(find.text('Masukkan Bukti Struk'));
      await tester.pumpAndSettle();

      expect(find.byType(DriverReceiptPage), findsOneWidget);
      expect(find.text('Upload foto bukti struk'), findsOneWidget);
    });

    testWidgets('DriverReceiptPage mendukung pengisian mandiri tanpa task', (
      tester,
    ) async {
      const FillingRequest mandiri = FillingRequest(
        kdPengisian: 'CHG900',
        kdPeminjaman: '',
        kdKendaraan: 'M001',
        kdDriver: FakeDriverData.kdDriver,
        energi: EnergyKind.listrik,
        status: FillingRequestStatus.disetujui,
        kwh: 15,
        namaKendaraan: 'Hyundai Ioniq',
        plat: 'AA 1000 PLN',
        fotoIndikator: 'indikator.jpg',
      );
      final DriverTaskState state = stateDenganData(
        requests: const <FillingRequest>[mandiri],
      );

      await tester.pumpWidget(
        host(const DriverReceiptPage(request: mandiri), state: state),
      );
      await tester.pumpAndSettle();

      expect(find.text('Bukti Struk Pembelian'), findsOneWidget);
      expect(find.text('Hyundai Ioniq (AA 1000 PLN)'), findsOneWidget);
      expect(find.text('Simpan Bukti Struk'), findsOneWidget);
    });

    testWidgets(
      'DriverEnergyPage menampilkan daftar pengisian mandiri dan tombol struk',
      (tester) async {
        const FillingRequest perluStruk = FillingRequest(
          kdPengisian: 'TRX024',
          kdPeminjaman: '',
          kdKendaraan: 'M001',
          kdDriver: FakeDriverData.kdDriver,
          energi: EnergyKind.bbm,
          status: FillingRequestStatus.disetujui,
          liter: 3,
          rupiah: 46560,
          namaKendaraan: 'Wow',
          plat: '1212hhh',
          fotoIndikator: 'indikator.jpg',
        );
        const FillingRequest sudahStruk = FillingRequest(
          kdPengisian: 'TRX023',
          kdPeminjaman: '',
          kdKendaraan: 'M002',
          kdDriver: FakeDriverData.kdDriver,
          energi: EnergyKind.bbm,
          status: FillingRequestStatus.disetujui,
          liter: 2,
          rupiah: 31040,
          namaKendaraan: 'revo x',
          plat: 'AA 12345 N',
          fotoIndikator: 'indikator.jpg',
          fotoStruk: 'struk.jpg',
        );
        final DriverTaskState state = stateDenganData(
          requests: const <FillingRequest>[perluStruk, sudahStruk],
        );

        await tester.pumpWidget(host(const DriverEnergyPage(), state: state));
        await tester.pumpAndSettle();

        expect(find.text('Pengisian Energi'), findsOneWidget);
        expect(find.text('Pengisian Energi Mandiri'), findsOneWidget);
        expect(find.text('Wow • 1212hhh'), findsOneWidget);
        expect(find.text('Disetujui • Perlu Struk'), findsOneWidget);
        expect(find.text('revo x • AA 12345 N'), findsOneWidget);
        expect(find.text('Struk Tersimpan'), findsOneWidget);

        await tester.tap(find.text('Masukkan Bukti Struk'));
        await tester.pumpAndSettle();
        expect(find.byType(DriverReceiptPage), findsOneWidget);
      },
    );

    test('indeks tab Pengisian Energi berada tepat di samping Kendaraan Saya', () {
      expect(DriverShellPage.indexBeranda, 0);
      expect(DriverShellPage.indexKendaraan, 1);
      expect(DriverShellPage.indexPengisian, 2);
      expect(DriverShellPage.indexProfil, 3);
    });

    testWidgets(
      'DriverWaitingPage otomatis berubah menjadi Disetujui tanpa reload manual saat Admin ACC',
      (tester) async {
        final DriverTask task = _task(accDriver: true);
        final _MutableFuelingService fuelingService = _MutableFuelingService(
          const <FillingRequest>[
            FillingRequest(
              kdPengisian: 'TRX701',
              kdPeminjaman: 'PJM202610160001',
              kdKendaraan: 'M001',
              kdDriver: FakeDriverData.kdDriver,
              energi: EnergyKind.bbm,
              status: FillingRequestStatus.menunggu,
              liter: 5,
              fotoIndikator: 'indikator.jpg',
            ),
          ],
        );
        final DriverTaskState state = DriverTaskState(
          taskService: _MemTaskService(<DriverTask>[task]),
          fuelingService: fuelingService,
        );
        await state.load(kdDriver: FakeDriverData.kdDriver, paksa: true);

        await tester.pumpWidget(host(DriverWaitingPage(task: task), state: state));
        await tester.pumpAndSettle();

        expect(find.text('Menunggu Persetujuan Admin'), findsOneWidget);
        expect(find.text('Masukkan Bukti Struk'), findsNothing);

        // Simulasikan Admin menyetujui di server tanpa menyentuh UI Driver.
        fuelingService.requests = const <FillingRequest>[
          FillingRequest(
            kdPengisian: 'TRX701',
            kdPeminjaman: 'PJM202610160001',
            kdKendaraan: 'M001',
            kdDriver: FakeDriverData.kdDriver,
            energi: EnergyKind.bbm,
            status: FillingRequestStatus.disetujui,
            liter: 5,
            fotoIndikator: 'indikator.jpg',
          ),
        ];

        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();

        expect(find.text('Pengajuan Disetujui Admin'), findsOneWidget);
        expect(find.text('Masukkan Bukti Struk'), findsOneWidget);
      },
    );

    testWidgets(
      'DriverEnergyPage otomatis berubah menjadi Disetujui tanpa reload manual saat Admin ACC',
      (tester) async {
        final _MutableFuelingService fuelingService = _MutableFuelingService(
          const <FillingRequest>[
            FillingRequest(
              kdPengisian: 'TRX702',
              kdPeminjaman: '',
              kdKendaraan: 'M001',
              kdDriver: FakeDriverData.kdDriver,
              energi: EnergyKind.bbm,
              status: FillingRequestStatus.menunggu,
              liter: 4,
              rupiah: 62080,
              namaKendaraan: 'Wow',
              plat: '1212hhh',
              fotoIndikator: 'indikator.jpg',
            ),
          ],
        );
        final DriverTaskState state = DriverTaskState(
          taskService: const _MemTaskService(<DriverTask>[]),
          fuelingService: fuelingService,
        );
        await state.load(kdDriver: FakeDriverData.kdDriver, paksa: true);

        await tester.pumpWidget(host(const DriverEnergyPage(), state: state));
        await tester.pumpAndSettle();

        expect(find.text('Menunggu ACC'), findsOneWidget);
        expect(find.text('Masukkan Bukti Struk'), findsNothing);

        // Simulasikan Admin menyetujui di server tanpa pull-to-refresh.
        fuelingService.requests = const <FillingRequest>[
          FillingRequest(
            kdPengisian: 'TRX702',
            kdPeminjaman: '',
            kdKendaraan: 'M001',
            kdDriver: FakeDriverData.kdDriver,
            energi: EnergyKind.bbm,
            status: FillingRequestStatus.disetujui,
            liter: 4,
            rupiah: 62080,
            namaKendaraan: 'Wow',
            plat: '1212hhh',
            fotoIndikator: 'indikator.jpg',
          ),
        ];

        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();

        expect(find.text('Disetujui • Perlu Struk'), findsOneWidget);
        expect(find.text('Masukkan Bukti Struk'), findsOneWidget);
      },
    );
  });
}

class _MemTaskService implements DriverTaskService {
  const _MemTaskService(this.tasks);

  final List<DriverTask> tasks;

  @override
  Future<DataResult<List<DriverTask>>> loadMyTasks({String? kdDriver}) async =>
      tasks.isEmpty ? const DataResult.empty() : DataResult.success(tasks);

  @override
  Future<DataResult<DriverTask?>> loadMyTask({
    required String kdPeminjaman,
    String? kdDriver,
  }) async {
    for (final DriverTask t in tasks) {
      if (t.kdPeminjaman == kdPeminjaman) {
        return DataResult<DriverTask?>.success(t);
      }
    }
    return const DataResult<DriverTask?>.empty();
  }
}

class _MemFuelingService extends FakeFuelingRequestService {
  const _MemFuelingService(this.requests);

  final List<FillingRequest> requests;

  @override
  Future<DataResult<List<FillingRequest>>> loadMyRequests({
    String? kdDriver,
  }) async =>
      requests.isEmpty ? const DataResult.empty() : DataResult.success(requests);
}

class _MutableFuelingService extends FakeFuelingRequestService {
  _MutableFuelingService(this.requests);

  List<FillingRequest> requests;

  @override
  Future<DataResult<List<FillingRequest>>> loadMyRequests({
    String? kdDriver,
  }) async =>
      requests.isEmpty ? const DataResult.empty() : DataResult.success(requests);
}