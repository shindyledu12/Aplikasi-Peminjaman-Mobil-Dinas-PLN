enum HistoryEnergyType { bbm, listrik }

extension HistoryEnergyTypeLabel on HistoryEnergyType {
  String get label => switch (this) {
    HistoryEnergyType.bbm => 'BBM',
    HistoryEnergyType.listrik => 'Listrik',
  };
}

class TripHistory {
  const TripHistory({
    required this.date,
    required this.origin,
    required this.destination,
    required this.distanceKm,
    required this.duration,
  });

  final String date;
  final String origin;
  final String destination;
  final String distanceKm;
  final String duration;
}

/// Satu catatan pengisian energi. Field `name` berisi jenis BBM (mis.
/// Pertamax) atau golongan tarif listrik (mis. R1/900), `unit` berisi L
/// atau kWh, `vehicle`/`plate` adalah kendaraan pemilik pengisian dari
/// `dt_kendaraan`, dan `location` dibaca dari keterangan transaksi.
class EnergyHistory {
  const EnergyHistory({
    required this.type,
    required this.name,
    required this.date,
    required this.amount,
    required this.unit,
    required this.pricePerUnit,
    required this.totalCost,
    required this.distanceKm,
    this.id = '',
    this.vehicle = '-',
    this.plate = '-',
    this.location = '-',
    this.foto = '',
  });

  /// Kode transaksi pengisian dari database: `TRX001` untuk
  /// `dt_transaksi_bbm`, `CHG20261013003` untuk `dt_transaksi_charging`.
  ///
  /// Ini penanda unik satu pengisian, jadi saat baris aktivitas diketuk,
  /// detail yang dibuka dicari dengan kode ini — bukan dengan posisi baris di
  /// daftar. Dua pengisian pada tanggal yang sama tetap dua transaksi yang
  /// berbeda karena kodenya berbeda.
  ///
  /// Balisan lama tanpa `id` aman: nilainya kosong dan halaman riwayat
  /// tidak memakainya untuk mencari baris.
  final String id;

  final HistoryEnergyType type;
  final String name;
  final String date;
  final String amount;
  final String unit;
  final String pricePerUnit;
  final String totalCost;
  final String distanceKm;

  /// Nama kendaraan dari `dt_kendaraan`; kalau kendaraannya sudah dihapus
  /// dari database, kode kendaraan pada transaksinya yang dipakai
  /// (mis. `M001`) supaya riwayatnya tetap terbaca.
  final String vehicle;

  /// Nomor plat kendaraan; `-` kalau kendaraan tidak ada di `dt_kendaraan`.
  final String plate;

  /// Lokasi pengisian, dibaca dari keterangan transaksi.
  final String location;

  /// URL foto bukti pengisian dari server; kosong kalau transaksinya
  /// disimpan tanpa foto.
  final String foto;

  bool get isElectric => type == HistoryEnergyType.listrik;
}
