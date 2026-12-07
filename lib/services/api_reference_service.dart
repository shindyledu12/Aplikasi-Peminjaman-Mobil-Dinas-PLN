import 'api_client.dart';
import 'data_result.dart';

/// Satu pilihan jenis BBM dari master `dt_bbm`.
class BbmOption {
  const BbmOption({
    required this.kode,
    required this.nama,
    required this.harga,
  });

  /// Kode master, mis. `BBM001`. Dikirim apa adanya ke server.
  final String kode;

  /// Nama jenis BBM, mis. "PERTAMAX".
  final String nama;

  /// Harga per liter dalam rupiah penuh.
  final int harga;
}

/// Satu pilihan tarif listrik dari master `dt_tarif_listrik`.
class TarifListrikOption {
  const TarifListrikOption({
    required this.kode,
    required this.golongan,
    required this.tarifPerKwh,
  });

  /// Kode master, mis. `TARIF01`.
  final String kode;

  /// Nama golongan, mis. "B1".
  final String golongan;

  /// Tarif per kWh dalam rupiah penuh.
  final int tarifPerKwh;
}

/// Kumpulan master yang dipakai form input energi.
class EnergyReference {
  const EnergyReference({
    this.bbm = const <BbmOption>[],
    this.tarif = const <TarifListrikOption>[],
  });

  final List<BbmOption> bbm;
  final List<TarifListrikOption> tarif;

  bool get adaBbm => bbm.isNotEmpty;

  bool get adaTarif => tarif.isNotEmpty;

  static const EnergyReference kosong = EnergyReference();
}

/// Kontrak sumber data master energi.
abstract class ReferenceService {
  Future<DataResult<EnergyReference>> load();
}

/// Service [ReferenceService] yang membaca `referensi.php`.
class ApiReferenceService implements ReferenceService {
  ApiReferenceService({ApiClient? client}) : _client = client ?? ApiClient();

  final ApiClient _client;

  /// Hanya untuk widget test: kalau diisi, [create] memakai hasil factory ini.
  static ReferenceService Function()? testFactory;

  /// Membuat service sesuai [testFactory], atau service HTTP biasa.
  static ReferenceService create() =>
      testFactory?.call() ?? ApiReferenceService();

  @override
  Future<DataResult<EnergyReference>> load() async {
    try {
      final Map<String, dynamic> body = await _client.get('referensi.php');
      final dynamic dataRaw = body['data'];
      final Map<String, dynamic> data = (dataRaw is Map<String, dynamic>)
          ? dataRaw
          : body;

      return DataResult.success(
        EnergyReference(
          bbm: _daftar(data['bbm'] ?? body['bbm'])
              .map(
                (row) => BbmOption(
                  kode: '${row['kode'] ?? ''}'.trim(),
                  nama: '${row['nama'] ?? ''}'.trim(),
                  harga: _angka(row['harga_int'] ?? row['harga']),
                ),
              )
              .where((item) => item.kode.isNotEmpty)
              .toList(),
          tarif: _daftar(data['tarif'] ?? body['tarif'])
              .map(
                (row) => TarifListrikOption(
                  kode: '${row['kode'] ?? ''}'.trim(),
                  golongan: '${row['golongan'] ?? ''}'.trim(),
                  tarifPerKwh: _angka(row['tarif_int'] ?? row['tarif']),
                ),
              )
              .where((item) => item.kode.isNotEmpty)
              .toList(),
        ),
      );
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  static List<Map<String, dynamic>> _daftar(Object? value) {
    if (value is! List) {
      return const <Map<String, dynamic>>[];
    }

    return value.whereType<Map<String, dynamic>>().toList();
  }

  static int _angka(Object? value) {
    if (value == null) {
      return 0;
    }
    if (value is num) {
      return value.round();
    }
    final String str = '$value'.trim();
    final int? bulat = int.tryParse(str);
    if (bulat != null) {
      return bulat;
    }
    final double? pecahan = double.tryParse(str);
    if (pecahan != null) {
      return pecahan.round();
    }
    return 0;
  }
}
