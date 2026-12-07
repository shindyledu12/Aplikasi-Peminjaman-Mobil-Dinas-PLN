import '../models/recent_activity.dart';
import '../utils/constants.dart';
import 'api_client.dart';
import 'data_result.dart';

/// Kontrak sumber data aktivitas terakhir.
abstract class RecentActivityService {
  /// Daftar aktivitas dikelompokkan per tanggal, untuk halaman seluruh
  /// riwayat.
  Future<DataResult<List<RecentActivityGroup>>> load({
    int limit = limitSeluruhRiwayat,
  });

  /// Aktivitas terbaru tanpa pengelompokan tanggal, untuk section ringkas
  /// di Beranda.
  ///
  /// Tidak ada angka tetap di pemanggil: [jumlahUntukBeranda] yang menentukan
  /// `max`, supaya daftarnya mengikuti tinggi layar perangkat.
  Future<DataResult<List<RecentActivity>>> loadLatest({int max});

  /// Batas baris untuk halaman seluruh riwayat.
  ///
  /// `aktivitas.php` mengirim baris dari yang terbaru dan dipotong per
  /// tanggal. Nilainya sengaja jauh di atas jumlah aktivitas yang bisa
  /// dimiliki satu pengguna, sehingga halaman itu menampilkan seluruh
  /// riwayat — dari aktivitas terbaru sampai aktivitas pertama yang
  /// tercatat — bukan hanya beberapa aktivitas terakhir.
  static const int limitSeluruhRiwayat = 500;

  /// Batas bawah jumlah baris untuk section ringkas di Beranda.
  ///
  /// Dipakai supaya section ini tidak pernah kembali menjadi daftar 2 baris,
  /// walaupun layar perangkatnya pendek.
  static const int minimalAktivitas = 3;

  /// Baris tambahan yang diambil di luar yang muat di layar.
  ///
  /// Gunanya supaya halaman Beranda masih punya isi untuk di-scroll ketika
  /// aktivitasnya lebih banyak dari yang bisa tampil sekaligus.
  static const int cadanganAktivitas = 3;

  /// Batas atas jumlah baris untuk section ringkas di Beranda.
  ///
  /// Mencegah satu permintaan menarik ribuan baris di perangkat yang
  /// sangat tinggi atau saat skala teks sangat besar.
  static const int batasAtasAktivitas = 100;

  /// Menghitung berapa baris aktivitas yang perlu diambil untuk Beranda.
  ///
  /// [tinggiLayar] adalah tinggi ruang yang tersedia di halaman, dan
  /// [compact] mengikuti lebar layar (dipakai Beranda untuk mengatur
  /// ukuran kartu). Semua bagian Beranda di atas daftar aktivitas punya
  /// tinggi tetap, jadi ruang untuk daftarnya bisa dihitung tanpa mengukur
  /// layar. Kalau perkiraannya meleset sedikit, akibatnya hanya daftar
  /// yang lebih panjang atau pendek satu baris — halamannya tetap utuh dan
  /// tetap bisa di-scroll.
  static int jumlahUntukBeranda({
    required double tinggiLayar,
    required bool compact,
  }) {
    const double paddingAtas = 8;
    const double paddingBawah = AppSpacing.pageBottom;
    const double jarakAntarSeksi = 16;
    const double jarakJudul = 8;
    const double judulSeksi = 16;
    const double barisAktivitas = 56;

    // Tinggi tetap semua bagian Beranda di atas "Aktivitas Terakhir":
    // sapaan, banner peminjaman, ringkasan kendaraan, kartu aktivitas, dan
    // tiga judul seksi beserta jaraknya.
    final double tinggiDiAtas =
        paddingAtas +
        (compact ? 34 : 38) +
        14 +
        (compact ? 92 : 102) +
        jarakAntarSeksi +
        judulSeksi +
        jarakJudul +
        (compact ? 78 : 84) +
        jarakAntarSeksi +
        judulSeksi +
        jarakJudul +
        (compact ? 70 : 76) +
        jarakAntarSeksi +
        judulSeksi +
        jarakJudul;

    final double ruang = tinggiLayar - tinggiDiAtas - paddingBawah;
    final int muat = ruang <= 0 ? 0 : (ruang / barisAktivitas).floor();

    return (muat + cadanganAktivitas).clamp(
      minimalAktivitas,
      batasAtasAktivitas,
    );
  }
}

/// Service halaman "Aktivitas Terakhir" yang membaca tiga tabel di database:
/// `dt_peminjaman`, `dt_transaksi_bbm`, dan `dt_transaksi_charging`.
///
/// Server (`aktivitas.php`) sudah menggabungkan dan mengurutkan ketiganya,
/// jadi service ini cukup menerjemahkan `kind` tiap baris menjadi
/// [RecentActivityJenisAktivitas].
class ApiRecentActivityService implements RecentActivityService {
  ApiRecentActivityService({ApiClient? client, this.kdUser})
    : _client = client ?? ApiClient();

  final ApiClient _client;

  /// Kode user dari database. Null = semua aktivitas.
  final String? kdUser;

  /// Hanya untuk widget test: kalau diisi, [create] memakai hasil factory ini.
  static RecentActivityService Function(String? kdUser)? testFactory;

  /// Membuat service sesuai [testFactory], atau service HTTP biasa.
  static RecentActivityService create(String? kdUser) =>
      testFactory?.call(kdUser) ?? ApiRecentActivityService(kdUser: kdUser);

  @override
  Future<DataResult<List<RecentActivityGroup>>> load({
    int limit = RecentActivityService.limitSeluruhRiwayat,
  }) async {
    try {
      final Map<String, dynamic> body = await _client.get(
        'aktivitas.php',
        query: {
          if (kdUser != null && kdUser!.isNotEmpty) 'kd_user': kdUser!,
          'limit': limit,
        },
      );

      final data = body['data'];
      if (data is! List) {
        return const DataResult.error('Data aktivitas tidak terbaca.');
      }

      final groups = <RecentActivityGroup>[];
      for (final grup in data) {
        if (grup is! Map<String, dynamic>) {
          continue;
        }

        final items = grup['items'];
        if (items is! List) {
          continue;
        }

        final RecentActivityGroup? dibangun = _parseGroup(grup, items);
        if (dibangun != null) {
          groups.add(dibangun);
        }
      }

      return groups.isEmpty
          ? const DataResult.empty()
          : DataResult.success(groups);
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  /// Mengambil aktivitas terbaru dalam satu daftar datar, tanpa judul
  /// tanggal. Dipakai section ringkas di Beranda.
  ///
  /// [max] datang dari [RecentActivityService.jumlahUntukBeranda], jadi
  /// jumlahnya mengikuti tinggi layar dan bukan angka tetap. Baris aktivitas
  /// dari tiga tabel digabung di sini; hasilnya dibersihkan dari duplikat
  /// dan diurutkan dari yang terbaru sebelum dipotong.
  @override
  Future<DataResult<List<RecentActivity>>> loadLatest({
    int max =
        RecentActivityService.minimalAktivitas +
        RecentActivityService.cadanganAktivitas,
  }) async {
    final DataResult<List<RecentActivityGroup>> hasil = await load(limit: max);

    if (hasil.isError) {
      return DataResult<List<RecentActivity>>.error(
        hasil.errorMessage ?? 'Gagal memuat aktivitas.',
      );
    }

    final List<RecentActivity> items = _tanpaDuplikat(<RecentActivity>[
      for (final grup in hasil.data ?? const <RecentActivityGroup>[])
        ...grup.items,
    ]);

    if (items.isEmpty) {
      return const DataResult<List<RecentActivity>>.empty();
    }

    return DataResult<List<RecentActivity>>.success(
      _urutanTerbaru(items).take(max).toList(),
    );
  }

  /// Menghapus baris yang muncul dua kali.
  ///
  /// Backend menggabungkan tiga tabel (`dt_peminjaman`,
  /// `dt_transaksi_bbm`, `dt_transaksi_charging`), jadi satu aktivitas bisa
  /// ikut terambil lebih dari sekali bila kode transaksinya sama. Kuncinya
  /// adalah jenis aktivitas + kode transaksi, sehingga dua pengisian
  /// berbeda tetap dua baris dan baris tanpa kode tidak pernah dianggap
  /// duplikat.
  static List<RecentActivity> _tanpaDuplikat(List<RecentActivity> items) {
    final Set<String> sudahAda = <String>{};

    return <RecentActivity>[
      for (final item in items)
        if (item.id.isEmpty ||
            sudahAda.add('${item.jenisAktivitas.name}|${item.id}'))
          item,
    ];
  }

  /// Memeriksa apakah status aktivitas masih aktif (belum selesai).
  static bool _isAktif(RecentActivity item) {
    return item.status != RecentActivityStatus.selesai &&
        item.status != RecentActivityStatus.ditolak;
  }

  /// Mengurutkan baris: aktivitas yang masih aktif dikeataskan dan yang
  /// sudah selesai dikebawahkan, lalu diurutkan dari yang terbaru ke terlama.
  static List<RecentActivity> _urutanTerbaru(List<RecentActivity> items) {
    final List<DateTime?> waktu = <DateTime?>[
      for (final item in items) _waktuDariTeks(item.dateTime),
    ];

    final List<int> urutan = List<int>.generate(items.length, (int i) => i);
    urutan.sort((int a, int b) {
      final bool aAktif = _isAktif(items[a]);
      final bool bAktif = _isAktif(items[b]);

      // Yang masih aktif dikeataskan, yang sudah selesai dikebawahkan.
      if (aAktif != bAktif) {
        return aAktif ? -1 : 1;
      }

      final DateTime? waktuA = waktu[a];
      final DateTime? waktuB = waktu[b];
      if (waktuA != null && waktuB != null) {
        final int banding = waktuB.compareTo(waktuA);
        if (banding != 0) {
          return banding;
        }
      }

      return a.compareTo(b);
    });

    return <RecentActivity>[for (final i in urutan) items[i]];
  }

  /// Bentuk "13 Oct 2026, 02:31" yang dikirim `aktivitas.php`.
  static final RegExp _polaWaktu = RegExp(
    r'^(\d{1,2})\s+([A-Za-z]+)\s+(\d{4}),?\s+(\d{1,2}):(\d{2})$',
  );

  /// Indeks bulan dari singkatan yang dipakai PHP, mis. "Oct" = Oktober.
  static const Map<String, int> _bulan = <String, int>{
    'jan': 1,
    'feb': 2,
    'mar': 3,
    'apr': 4,
    'may': 5,
    'jun': 6,
    'jul': 7,
    'aug': 8,
    'sep': 9,
    'oct': 10,
    'nov': 11,
    'dec': 12,
  };

  /// Mengubah teks waktu server menjadi [DateTime], atau null kalau
  /// formatnya tidak dikenali.
  ///
  /// Sengaja hanya menerima format milik `aktivitas.php`. Tanggal dalam
  /// bentuk lain (mis. sudah berbahasa Indonesia) dikembalikan null supaya
  /// [_urutanTerbaru] tidak menebak-nebak dan tidak salah mengurutkan.
  static DateTime? _waktuDariTeks(String teks) {
    final RegExpMatch? cocok = _polaWaktu.firstMatch(teks.trim());
    if (cocok == null) {
      return null;
    }

    final int? bulan = _bulan[cocok.group(2)!.toLowerCase()];
    final int? hari = int.tryParse(cocok.group(1)!);
    final int? tahun = int.tryParse(cocok.group(3)!);
    final int? jam = int.tryParse(cocok.group(4)!);
    final int? menit = int.tryParse(cocok.group(5)!);

    if (bulan == null ||
        hari == null ||
        tahun == null ||
        jam == null ||
        menit == null) {
      return null;
    }

    return DateTime(tahun, bulan, hari, jam, menit);
  }

  static RecentActivityGroup? _parseGroup(
    Map<String, dynamic> grup,
    List<dynamic> items,
  ) {
    final title = _teks(grup['title'], 'Aktivitas');
    if (title.isEmpty) {
      return null;
    }

    return RecentActivityGroup(
      title: title,
      items: items
          .whereType<Map<String, dynamic>>()
          .map(_parseActivity)
          .toList(),
    );
  }

  static RecentActivity _parseActivity(Map<String, dynamic> json) {
    final status = RecentActivityStatus.fromLabel('${json['status'] ?? ''}');
    final jenisAktivitas = RecentActivityJenisAktivitas.fromLabel(
      '${json['kind'] ?? ''}',
    );
    final rawDetail = _teks(json['detail'], '');
    final catatan = _teks(json['catatan'] ?? json['alasan_penolakan'], '');
    final detail =
        (status == RecentActivityStatus.ditolak &&
            catatan.isNotEmpty &&
            !rawDetail.toLowerCase().contains(catatan.toLowerCase()))
        ? (rawDetail.isEmpty ? 'Alasan: $catatan' : '$rawDetail • $catatan')
        : rawDetail;

    return RecentActivity(
      id: '${json['id'] ?? ''}'.trim(),
      vehicleName: _teks(json['vehicleName'], '-'),
      plateNumber: _teks(json['plateNumber'], '-'),
      destination: _teks(json['destination'], '-'),
      dateTime: _teks(json['dateTime'], '-'),
      jenis: '${json['type'] ?? 'mobil'}' == 'motor'
          ? RecentActivityJenis.motor
          : RecentActivityJenis.mobil,
      // Status dibaca dari label server supaya "Disetujui" tidak salah
      // jadi "Selesai".
      status: status,
      // Peminjaman, pengisian BBM, dan pengisian daya listrik datang dari
      // tiga tabel berbeda; server mengirim `kind` untuk membedakannya.
      jenisAktivitas: jenisAktivitas,
      detail: detail,
      // Kode kendaraan pada transaksinya (baris pengisian); balasan lama
      // tanpa field ini aman karena nilainya "" = tanpa filter.
      kdKendaraan: _teks(json['kdKendaraan'], ''),
    );
  }

  static String _teks(Object? value, String fallback) {
    final text = '$value'.trim();
    return text.isEmpty || text == 'null' ? fallback : text;
  }
}
