import 'api_client.dart';
import 'data_result.dart';

/// Ringkasan angka untuk kartu statistik di Beranda.
class DashboardSummary {
  const DashboardSummary({
    required this.kendaraanTersedia,
    required this.kendaraanDigunakan,
    required this.kendaraanPerawatan,
    required this.kendaraanTotal,
    this.mobil = const VehicleBreakdown.empty(),
    this.motor = const VehicleBreakdown.empty(),
    required this.pengajuanAktif,
    required this.menungguPersetujuan,
    required this.pengajuanDisetujui,
    required this.pengajuanDitolak,
    required this.riwayatPerjalanan,
    required this.sedangBerjalan,
    required this.totalKm,
    required this.notifikasiBelumDibaca,
    required this.notifikasiTotal,
    this.perjalananTerakhir,
  });

  const DashboardSummary.empty()
    : kendaraanTersedia = 0,
      kendaraanDigunakan = 0,
      kendaraanPerawatan = 0,
      kendaraanTotal = 0,
      mobil = const VehicleBreakdown.empty(),
      motor = const VehicleBreakdown.empty(),
      pengajuanAktif = 0,
      menungguPersetujuan = 0,
      pengajuanDisetujui = 0,
      pengajuanDitolak = 0,
      riwayatPerjalanan = 0,
      sedangBerjalan = 0,
      totalKm = 0,
      notifikasiBelumDibaca = 0,
      notifikasiTotal = 0,
      perjalananTerakhir = null;

  final int kendaraanTersedia;
  final int kendaraanDigunakan;
  final int kendaraanPerawatan;
  final int kendaraanTotal;

  /// Rincian per jenis kendaraan, supaya kartu ringkasan bisa membedakan
  /// mobil dan motor.
  final VehicleBreakdown mobil;
  final VehicleBreakdown motor;

  /// Pengajuan yang masih berjalan: status Pengajuan atau Disetujui.
  final int pengajuanAktif;
  final int menungguPersetujuan;
  final int pengajuanDisetujui;
  final int pengajuanDitolak;

  final int riwayatPerjalanan;
  final int sedangBerjalan;
  final double totalKm;

  final int notifikasiBelumDibaca;
  final int notifikasiTotal;

  /// Perjalanan terakhir, dipakai untuk tau detail di Beranda.
  final LastTrip? perjalananTerakhir;

  bool get hasActiveTrip => sedangBerjalan > 0 || pengajuanDisetujui > 0;

  factory DashboardSummary.fromJson(Map<String, dynamic> json) {
    final kendaraan = _grup(json['kendaraan']);
    final pengajuan = _grup(json['pengajuan']);
    final perjalanan = _grup(json['perjalanan']);
    final notifikasi = _grup(json['notifikasi']);
    final terakhir = json['perjalanan_terakhir'];

    return DashboardSummary(
      kendaraanTersedia: _angka(kendaraan['tersedia']),
      kendaraanDigunakan: _angka(kendaraan['digunakan']),
      kendaraanPerawatan: _angka(kendaraan['perawatan']),
      kendaraanTotal: _angka(kendaraan['total']),
      mobil: VehicleBreakdown.fromJson(_grup(kendaraan['mobil'])),
      motor: VehicleBreakdown.fromJson(_grup(kendaraan['motor'])),
      pengajuanAktif: _angka(pengajuan['aktif']),
      menungguPersetujuan: _angka(pengajuan['menunggu_persetujuan']),
      pengajuanDisetujui: _angka(pengajuan['disetujui']),
      pengajuanDitolak: _angka(pengajuan['ditolak']),
      riwayatPerjalanan: _angka(perjalanan['riwayat']),
      sedangBerjalan: _angka(perjalanan['sedang_berjalan']),
      totalKm: _desimal(perjalanan['total_km']),
      notifikasiBelumDibaca: _angka(notifikasi['belum_dibaca']),
      notifikasiTotal: _angka(notifikasi['total']),
      perjalananTerakhir: terakhir is Map<String, dynamic>
          ? LastTrip.fromJson(terakhir)
          : null,
    );
  }
}

/// Rincian jumlah kendaraan untuk satu jenis (mobil atau motor).
class VehicleBreakdown {
  const VehicleBreakdown({
    required this.tersedia,
    required this.digunakan,
    required this.perawatan,
    required this.total,
  });

  const VehicleBreakdown.empty()
    : tersedia = 0,
      digunakan = 0,
      perawatan = 0,
      total = 0;

  final int tersedia;
  final int digunakan;
  final int perawatan;
  final int total;

  factory VehicleBreakdown.fromJson(Map<String, dynamic> json) =>
      VehicleBreakdown(
        tersedia: _angka(json['tersedia']),
        digunakan: _angka(json['digunakan']),
        perawatan: _angka(json['perawatan']),
        total: _angka(json['total']),
      );
}

/// Perjalanan terakhir milik user.
class LastTrip {
  const LastTrip({
    required this.kdPerjalanan,
    required this.kdKendaraan,
    required this.kendaraan,
    required this.platNo,
    required this.tujuan,
    required this.status,
    required this.tanggal,
    required this.jam,
    this.kmAwal,
    this.kmAkhir,
  });

  final String kdPerjalanan;
  final String kdKendaraan;
  final String kendaraan;
  final String platNo;
  final String tujuan;
  final String status;
  final String tanggal;
  final String jam;
  final double? kmAwal;
  final double? kmAkhir;

  double get jarak {
    final awal = kmAwal ?? 0;
    final akhir = kmAkhir ?? 0;
    final selisih = akhir - awal;
    return selisih > 0 ? selisih : 0;
  }

  factory LastTrip.fromJson(Map<String, dynamic> json) => LastTrip(
    kdPerjalanan: '${json['kd_perjalanan'] ?? ''}',
    kdKendaraan: '${json['kd_kendaraan'] ?? ''}',
    kendaraan: _teks(json['kendaraan']),
    platNo: _teks(json['plat_no']),
    tujuan: _teks(json['tujuan']),
    status: '${json['status'] ?? ''}',
    tanggal: _teks(json['tanggal']),
    jam: _teks(json['jam']),
    kmAwal: _desimal(json['km_awal']),
    kmAkhir: _desimal(json['km_akhir']),
  );
}

/// Kontrak ringkasan Beranda.
abstract class DashboardService {
  Future<DataResult<DashboardSummary>> load();
}

/// Service ringkasan Beranda yang membaca endpoint `dashboard.php`.
class ApiDashboardService implements DashboardService {
  ApiDashboardService({ApiClient? client, this.kdUser})
    : _client = client ?? ApiClient();

  final ApiClient _client;

  /// Kode user dari database. Null = ringkasan seluruh pengajuan.
  final String? kdUser;

  /// Hanya untuk widget test: kalau diisi, [create] memakai hasil factory ini.
  static DashboardService Function(String? kdUser)? testFactory;

  /// Membuat service sesuai [testFactory], atau service HTTP biasa.
  static DashboardService create(String? kdUser) =>
      testFactory?.call(kdUser) ?? ApiDashboardService(kdUser: kdUser);

  @override
  Future<DataResult<DashboardSummary>> load() async {
    try {
      final Map<String, dynamic> body = await _client.get(
        'dashboard.php',
        query: {if (kdUser != null && kdUser!.isNotEmpty) 'kd_user': kdUser!},
      );

      return DataResult.success(DashboardSummary.fromJson(body));
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }
}

Map<String, dynamic> _grup(Object? nilai) =>
    nilai is Map<String, dynamic> ? nilai : const <String, dynamic>{};

int _angka(Object? nilai) => int.tryParse('$nilai') ?? 0;

double _desimal(Object? nilai) =>
    nilai == null ? 0 : double.tryParse('$nilai') ?? 0;

String _teks(Object? nilai) {
  final text = '$nilai'.trim();
  return text.isEmpty || text == 'null' ? '-' : text;
}
