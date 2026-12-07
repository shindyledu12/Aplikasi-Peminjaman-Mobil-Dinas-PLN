import 'package:flutter_application_plnmobile/models/driver_task.dart';
import 'package:flutter_application_plnmobile/models/vehicle.dart';
import 'package:flutter_application_plnmobile/models/fueling_request.dart';
import 'package:flutter_application_plnmobile/models/titik_lokasi.dart';
import 'package:flutter_application_plnmobile/services/api_driver_task_service.dart';
import 'package:flutter_application_plnmobile/services/api_fueling_request_service.dart';

/// Data penugasan Driver untuk widget test.
///
/// Data ini BUKAN dummy yang diselipkan ke halaman. Halaman Driver selalu
/// membacanya lewat [FakeDriverTaskService], jadi daftar kosong di sini
/// berarti halaman benar-benar menampilkan empty state.
class FakeDriverData {
  const FakeDriverData._();

  /// Kode driver yang dipakai sebagai "driver yang sedang login".
  static const String kdDriver = 'A001';

  /// Penugasan milik driver di atas.
  ///
  /// [accDriver] sengaja false pada satu baris supaya alur "Admin sudah
  /// menyetujui, Driver belum menerima" ikut teruji.
  static final List<DriverTask> tasks = <DriverTask>[
    DriverTask(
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
      statusKode: LoanStatusKode.disetujui,
      jenisBbmKendaraan: 'Pertal',
      kapasitas: 7,
      accDriver: false,
    ),
    DriverTask(
      kdPeminjaman: 'PJM202610120001',
      borrowerName: 'Siti Aminah',
      borrowerPhone: '08123456789',
      vehicleCode: 'M004',
      vehicleName: 'Avanza',
      plateNumber: 'AA 123 BB',
      vehicleType: VehicleType.mobil,
      kdDriver: kdDriver,
      driverName: 'Joko',
      startDate: '12 Oct 2026',
      startTime: '09:49',
      returnDate: '12 Oct 2026',
      returnTime: '17:00',
      tujuan: 'Salaman',
      keperluan: 'monitoring lapangan',
      jumlahPenumpang: 1,
      status: 'disetujui',
      statusKode: LoanStatusKode.disetujui,
      jenisBbmKendaraan: 'Listrik',
      kapasitas: 7,
      accDriver: true,
    ),
    DriverTask(
      kdPeminjaman: 'PJM202610060002',
      borrowerName: 'Budi Santoso',
      borrowerPhone: '087999999999',
      vehicleCode: 'M001',
      vehicleName: 'Alva N3',
      plateNumber: 'AA 123 BH',
      vehicleType: VehicleType.mobil,
      kdDriver: kdDriver,
      driverName: 'Joko',
      startDate: '06 Oct 2026',
      startTime: '14:02',
      returnDate: '06 Oct 2026',
      returnTime: '17:00',
      tujuan: 'Bala Desa Gkreeg',
      keperluan: 'liburan',
      jumlahPenumpang: 2,
      status: 'selesai',
      statusKode: LoanStatusKode.selesai,
      jenisBbmKendaraan: 'Pertamax',
      accDriver: true,
      perjalanan: DriverTrip(
        kdPerjalanan: 'PRJ20261019082712',
        status: TripStatus.selesai,
        kmAwal: 241,
        kmAkhir: 268,
        tanggalBerangkat: '06 Oct 2026',
        jamBerangkat: '14:02',
        tanggalKembali: '06 Oct 2026',
        jamKembali: '17:00',
      ),
    ),
  ];

  /// Pengajuan pengisian milik driver di atas.
  static final List<FillingRequest> requests = <FillingRequest>[
    FillingRequest(
      kdPengisian: 'PGB202610190001',
      kdPeminjaman: 'PJM202610120001',
      kdKendaraan: 'M004',
      kdDriver: kdDriver,
      energi: EnergyKind.listrik,
      status: FillingRequestStatus.disetujui,
      indikator: 35,
      kwh: 20,
      catatan: 'Daya cukup untuk satu hari',
      fotoIndikator: 'indikator_202610190001.jpg',
      tanggal: '2026-10-19',
    ),
  ];
}

/// Service penugasan Driver versi offline.
///
/// Menyaring data seperti service sungguhan: hanya penugasan milik driver
/// yang diminta yang dikembalikan.
class FakeDriverTaskService implements DriverTaskService {
  const FakeDriverTaskService();

  @override
  Future<DataResult<List<DriverTask>>> loadMyTasks({String? kdDriver}) async {
    final List<DriverTask> milik = FakeDriverData.tasks
        .where((DriverTask t) => t.milik(kdDriver ?? FakeDriverData.kdDriver))
        .toList(growable: false);

    return milik.isEmpty ? const DataResult.empty() : DataResult.success(milik);
  }

  @override
  Future<DataResult<DriverTask?>> loadMyTask({
    required String kdPeminjaman,
    String? kdDriver,
  }) async {
    final DataResult<List<DriverTask>> semua = await loadMyTasks(
      kdDriver: kdDriver,
    );

    for (final DriverTask t in semua.data ?? const <DriverTask>[]) {
      if (t.kdPeminjaman == kdPeminjaman) {
        return DataResult<DriverTask?>.success(t);
      }
    }

    return const DataResult<DriverTask?>.empty();
  }
}

/// Service pengajuan pengisian dan lifecycle perjalanan versi offline.
class FakeFuelingRequestService implements FillingRequestService {
  const FakeFuelingRequestService();

  @override
  Future<DataResult<List<FillingRequest>>> loadMyRequests({
    String? kdDriver,
  }) async {
    final List<FillingRequest> milik = FakeDriverData.requests
        .where(
          (FillingRequest r) =>
              r.kdDriver == (kdDriver ?? FakeDriverData.kdDriver),
        )
        .toList(growable: false);

    return milik.isEmpty ? const DataResult.empty() : DataResult.success(milik);
  }

  @override
  Future<DataResult<FillingRequest>> submitRequest({
    required FillingRequest request,
    required String kdUser,
  }) async => DataResult.success(request);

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
  }) async =>
      DataResult.success(
        FillingRequest(
          kdPengisian: 'TRX_MANDIRI_TEST',
          kdPeminjaman: '',
          kdKendaraan: kdKendaraan,
          kdDriver: kdDriver,
          energi: energi,
          status: FillingRequestStatus.menunggu,
          kdBbm: kdBbm,
          liter: energi == EnergyKind.listrik ? null : liter,
          kwh: energi == EnergyKind.listrik ? (kwh ?? liter) : null,
          kdTarif: kdTarif ?? '',
          km: km,
          indikator: indikator,
          catatan: catatan ?? '',
          fotoIndikator: foto,
          fotoStruk: foto,
          rupiah: ((hargaPerLiter ?? 10000) * (kwh ?? liter)).round(),
        ),
      );

  @override
  Future<DataResult<String?>> acceptTask({
    required String kdPeminjaman,
    required String kdDriver,
    required String kdUser,
  }) async => const DataResult.success(null);

  @override
  Future<DataResult<String?>> startTrip({
    required String kdPeminjaman,
    required String kdDriver,
    String? kdUser,
  }) async => const DataResult.success(null);

  @override
  Future<DataResult<String?>> saveReceipt({
    String kdPeminjaman = '',
    String? kdPengisian,
    required String kdDriver,
    required String fotoStruk,
  }) async => const DataResult.success(null);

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
  }) async => const DataResult.success(null);

  @override
  Future<DataResult<List<FillingRequest>>> loadAllRequests() async {
    return FakeDriverData.requests.isEmpty
        ? const DataResult.empty()
        : DataResult.success(FakeDriverData.requests);
  }

  @override
  Future<DataResult<String>> unggahFoto({
    required List<int> bytes,
    required String filename,
    required String kdUser,
    required String kdPeminjaman,
    required String jenis,
  }) async => DataResult<String>.success(filename);

  @override
  Future<DataResult<String>> uploadFoto({
    required List<int> bytes,
    required String filename,
    required String kdUser,
    required String kdPeminjaman,
    required String jenis,
  }) async => DataResult<String>.success(filename);

  @override
  Future<DataResult<String?>> simpanKeberangkatan({
    required String kdPeminjaman,
    required double jarakKm,
    String? jamMulai,
    String? jamSelesai,
    String? lokasiJemput,
    TitikLokasi? jemput,
    TitikLokasi? tujuanTitik,
  }) async => const DataResult.success(null);

  @override
  Future<DataResult<double?>> ambilJarak({
    required String kdPeminjaman,
  }) async => const DataResult<double?>.success(null);

  @override
  Future<DataResult<String?>> approveRequest({
    required String kdPengisian,
  }) async => const DataResult.success(null);

  @override
  Future<DataResult<String?>> rejectRequest({
    required String kdPengisian,
    required String catatan,
  }) async => const DataResult.success(null);
}
