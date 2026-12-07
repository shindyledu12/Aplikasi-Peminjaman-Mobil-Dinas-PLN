import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/titik_lokasi.dart';

/// Pencarian titik dari sebuah alamat/ nama tempat.
typedef PencariTitik = Future<HasilCari> Function(String alamat);

/// Jenis kegagalan sebuah pencarian titik.
///
/// Dipakai supaya user bisa membedakan "tempatnya memang tidak ada di
/// peta" dengan "pencariannya gagal karena jaringan/ layanan" — dua hal
/// yang tadinya menampilkan pesan yang sama.
enum GalatCari {
  /// Koneksi ke layanan tidak terbentuk (jaringan mati, DNS, dan sebagainya).
  jaringan,

  /// Layanan tidak merespons sampai batas waktu.
  waktuHabis,

  /// Layanan menolak permintaan karena membatasi pemakaian (HTTP 429/403).
  dibatasi,

  /// Layanan menjawab dengan status error lain, misalnya 500.
  layanan,

  /// Jawaban yang datang tidak berbentuk JSON yang diharapkan.
  respons,
}

/// Hasil pencarian titik dari sebuah alamat.
class HasilCari {
  const HasilCari(
    this.titik, {
    this.kurangTepat = false,
    this.opsi = const <OpsiCari>[],
    this.galat,
  });

  /// Titik hasil pencarian; `null` kalau sama sekali tidak ketemu.
  final TitikLokasi? titik;

  /// True kalau titiknya cuma perkiraan, misalnya hanya nama desa,
  /// kecamatan, atau kotanya yang ketemu karena tempatnya sendiri belum
  /// ada di peta mana pun.
  final bool kurangTepat;

  /// Kandidat lain yang juga relevan untuk kata kunci yang sama.
  ///
  /// Kalau isinya lebih dari satu, tempatnya memang ambigu — user yang
  /// memilih mana yang benar lewat daftar pilihan di kolom alamat.
  final List<OpsiCari> opsi;

  /// Terisi kalau pencarian gagal total karena gangguan (jaringan,
  /// layanan membatasi pemakaian, jawaban tidak terbaca) — bukan karena
  /// tempatnya tidak ada di peta.
  final GalatCari? galat;
}

/// Satu kandidat hasil pencarian yang bisa dipilih user.
class OpsiCari {
  const OpsiCari({
    required this.titik,
    this.nama = '',
    this.wilayah = '',
    this.kurangTepat = false,
  });

  /// Titik kandidat.
  final TitikLokasi titik;

  /// Nama tempat atau jalannya; kosong kalau layanan hanya mengirim koordinat.
  final String nama;

  /// Desa, kota, kabupaten, atau provinsinya — dipakai sebagai baris
  /// keterangan supaya user bisa membedakan kandidat yang mirip.
  final String wilayah;

  /// True kalau titiknya cuma perkiraan.
  final bool kurangTepat;

  /// Teks yang ditampilkan untuk kandidat ini.
  String get teks => nama.isNotEmpty ? nama : titik.toString();
}

/// Pencarian titik versi uji.
///
/// Widget test mengganti ini supaya alur "alamat diketik → titik muncul di
/// peta" bisa diuji tanpa jaringan. `null` berarti memakai
/// [titikDariAlamat] yang sungguhan.
@visibleForTesting
PencariTitik? pencariTitikUntukUji;

/// Nama aplikasi yang dilaporkan ke layanan geocoding.
///
/// OpenStreetMap mewajibkan User-Agent yang bisa dihubungi supaya
/// permintaan tidak dianggap sebagai bot.
const String _userAgent = 'PLNMobile/1.0 (flutter)';

/// Menerjemahkan [titik] jadi alamat yang bisa dibaca manusia, misalnya
/// "Jl. Diponegoro, Randusari, Semarang, Jawa Tengah".
///
/// Memakai layanan geocoding OpenStreetMap (Nominatim) yang tidak butuh
/// API key. Kalau jaringan gagal atau jawabannya kosong, fungsi ini
/// mengembalikan `null` dan pemanggil biasanya memakai koordinat mentah
/// sebagai alamat supaya pilihan user tetap tersimpan.
Future<String?> alamatDariKoordinat(
  TitikLokasi titik, {
  http.Client? klien,
}) async {
  final http.Client dipakai = klien ?? http.Client();

  try {
    final Uri uri =
        Uri.https('nominatim.openstreetmap.org', '/reverse', <String, String>{
          'format': 'jsonv2',
          'lat': '${titik.lat}',
          'lon': '${titik.lng}',
          'zoom': '17',
          'addressdetails': '0',
          'accept-language': 'id',
        });

    final http.Response response = await dipakai
        .get(uri, headers: <String, String>{'User-Agent': _userAgent})
        .timeout(const Duration(seconds: 8));

    if (response.statusCode != 200 || response.body.trim().isEmpty) {
      return null;
    }

    final Object? data = jsonDecode(response.body);
    if (data is! Map<String, dynamic>) {
      return null;
    }

    final Object? display = data['display_name'];
    final String teks = display is String ? display.trim() : '';

    return teks.isEmpty ? null : teks;
  } catch (_) {
    // Jaringan sedang mati atau jawaban tidak terbaca; biarkan pemanggil
    // memakai koordinat.
    return null;
  } finally {
    if (klien == null) {
      dipakai.close();
    }
  }
}

/// Pencarian titik untuk sebuah alamat, memakai hasil uji kalau ada.
///
/// Satu-satunya pintu masuk yang dipakai halaman, supaya widget test bisa
/// mengganti hasil pencarian tanpa jaringan.
Future<HasilCari> cariTitik(String alamat) =>
    pencariTitikUntukUji?.call(alamat) ?? titikDariAlamat(alamat);

/// Menerjemahkan alamat atau nama tempat jadi koordinat (forward geocoding).
///
/// Dipakai supaya kolom alamat yang diketik manual tetap memasang titik di
/// peta — titiknya mengikuti alamat yang diketik, bukan titik yang lama.
///
/// Peta itu sendiri terbatas: belum semua desa, gang, atau tempat usaha
/// masuk ke dalamnya. Karena itu pencariannya bertingkat dan tiap tingkat
/// memakai layanan yang berbeda:
/// 1. Nominatim dengan teks penuh — paling presisi untuk alamat jalan;
/// 2. Photon — peta OpenStreetMap juga, tapi pencariannya lebih toleran
///    terhadap ejaan sebagian dan nama tempat yang tidak lengkap;
/// 3. Photon dengan teks yang sudah dibersihkan (nomor, RT/RW, dan kode
///    pos dibuang) supaya tidak kalah oleh bagian yang belum dipetakan;
/// 4. Photon/ Open-Meteo dengan nama wilayahnya saja (desa, kecamatan,
///    kabupaten) — titiknya jadi perkiraan dulu, biar pilihan user tetap
///    bisa dikoreksi dengan mengetuk peta.
///
/// Kalau benar-benar tidak ketemu atau jaringan sedang mati, pemanggil
/// menerima [HasilCari] dengan `titik` `null`.
Future<HasilCari> titikDariAlamat(String alamat, {http.Client? klien}) async {
  final String kueri = alamat.trim();
  if (kueri.length < 3) {
    return const HasilCari(null);
  }

  final http.Client dipakai = klien ?? http.Client();
  final _Pelacak pelacak = _Pelacak();

  try {
    // Layanan pertama yang punya jawaban dipakai beserta seluruh
    // kandidatnya, supaya user bisa memilih kalau tempatnya ambigu.
    final List<_HasilLayanan> presisi = await _cariNominatim(
      dipakai,
      kueri,
      pelacak,
    );
    final List<_HasilLayanan> presisiPengganti = presisi.isNotEmpty
        ? presisi
        : await _cariPhoton(dipakai, kueri, pelacak);

    if (presisiPengganti.isNotEmpty) {
      return HasilCari(
        presisiPengganti.first.titik,
        opsi: _opsiDari(presisiPengganti),
      );
    }

    final String sederhana = _sederhanakan(kueri);
    if (sederhana != kueri) {
      final List<_HasilLayanan> longgar = await _cariPhoton(
        dipakai,
        sederhana,
        pelacak,
      );
      if (longgar.isNotEmpty) {
        return HasilCari(longgar.first.titik, opsi: _opsiDari(longgar));
      }
    }

    for (final String nama in _kandidatNamaWilayah(kueri)) {
      final List<_HasilLayanan> kasar = await _cariPhoton(
        dipakai,
        nama,
        pelacak,
      );
      final _HasilLayanan? dariPhoton = kasar.isNotEmpty ? kasar.first : null;
      final _HasilLayanan? pilihan =
          dariPhoton ??
          (await _cariOpenMeteo(dipakai, nama, pelacak)).firstOrNull;
      if (pilihan != null) {
        return HasilCari(pilihan.titik, kurangTepat: true);
      }
    }

    // Bedakan "tempatnya tidak ada" dengan "pencariannya gagal": kalau
    // tidak ada satu pun layanan yang berhasil dihubungi, masalahnya ada
    // di jaringan/ layanan, bukan di datanya.
    if (pelacak.layananMenjawab) {
      return const HasilCari(null);
    }

    return HasilCari(null, galat: pelacak.galatPertama ?? GalatCari.layanan);
  } finally {
    if (klien == null) {
      dipakai.close();
    }
  }
}

/// Mencari titik lewat Nominatim (layanan geocoding OpenStreetMap).
///
/// Paling presisi untuk alamat jalan lengkap, tapi pencariannya persis
/// seperti yang diketik dan hanya dibatasi ke satu negara lewat
/// `countrycodes=id`.
///
/// Lima jawaban pertama dibaca, bukan cuma yang paling atas: jawaban
/// paling atas bisa jadi tempat yang salah (lihat [_cocok]), dan
/// sisanya dipakai sebagai pilihan kalau user perlu memilih yang benar.
Future<List<_HasilLayanan>> _cariNominatim(
  http.Client klien,
  String kueri,
  _Pelacak pelacak,
) async {
  final Uri uri =
      Uri.https('nominatim.openstreetmap.org', '/search', <String, String>{
        'q': kueri,
        'format': 'jsonv2',
        'limit': '$_maksOpsi',
        'countrycodes': 'id',
        'accept-language': 'id',
      });

  // Nominatim publik membatasi pemakaian ke satu permintaan per detik.
  await _antreNominatim();
  _nominatimTerakhir = DateTime.now();

  final Object? data = await _ambilJson(klien, uri, pelacak);
  if (data is! List) {
    return const <_HasilLayanan>[];
  }

  final List<_HasilLayanan> hasil = <_HasilLayanan>[];

  for (final Object? item in data) {
    if (item is! Map<String, dynamic>) {
      continue;
    }

    final TitikLokasi? titik = _dariPeta(item, 'lat', 'lon');
    if (titik == null) {
      continue;
    }

    // `display_name` berurutan dari yang paling spesifik: nama tempat
    // atau jalannya dulu, baru wilayahnya.
    final List<String> bagian = _pecahTeks(item['display_name']);
    final _HasilLayanan calon = _HasilLayanan(
      titik,
      nama: bagian.isEmpty ? '' : bagian.first,
      wilayah: bagian.length > 1 ? bagian.sublist(1).join(', ') : '',
    );

    if (_cocok(kueri, calon)) {
      hasil.add(calon);
      if (hasil.length >= _maksOpsi) {
        break;
      }
    }
  }

  return hasil;
}

/// Mencari titik lewat Photon (peta OpenStreetMap milik Komoot).
///
/// Photon lebih toleran terhadap alamat yang setengah jadi, misalnya
/// "Desa Kenteng Ngablak" tanpa kabupaten, dan tidak membatasi ke satu
/// negara seperti pencarian pertama.
///
/// Karena pencariannya longgar, jawaban pertama sering tempat yang mirip
/// tapi di kota lain — misalnya kantor PLN di Padang ketika yang dicari di
/// Magelang. Karena itu lima jawaban pertama dibaca satu per satu dan yang
/// dipakai yang lolos pemeriksaan [_cocok].
Future<List<_HasilLayanan>> _cariPhoton(
  http.Client klien,
  String kueri,
  _Pelacak pelacak,
) async {
  final Uri uri = Uri.https('photon.komoot.io', '/api/', <String, String>{
    'q': kueri,
    'limit': '$_maksOpsi',
  });

  final Object? data = await _ambilJson(klien, uri, pelacak);
  if (data is! Map<String, dynamic>) {
    return const <_HasilLayanan>[];
  }

  final Object? fitur = data['features'];
  if (fitur is! List) {
    return const <_HasilLayanan>[];
  }

  final List<_HasilLayanan> hasil = <_HasilLayanan>[];

  for (final Object? item in fitur) {
    if (item is! Map<String, dynamic>) {
      continue;
    }

    final TitikLokasi? titik = _titikPhoton(item);
    if (titik == null) {
      continue;
    }

    final _HasilLayanan calon = _dariPhoton(item, titik);

    if (_cocok(kueri, calon)) {
      hasil.add(calon);
      if (hasil.length >= _maksOpsi) {
        break;
      }
    }
  }

  return hasil;
}

/// Membaca koordinat dari satu fitur GeoJSON milik Photon.
TitikLokasi? _titikPhoton(Map<String, dynamic> fitur) {
  final Object? geometri = fitur['geometry'];
  final Object? koordinat = geometri is Map<String, dynamic>
      ? geometri['coordinates']
      : null;
  if (koordinat is! List || koordinat.length < 2) {
    return null;
  }

  // Jawaban Photon berupa GeoJSON: `[bujur, lintang]`.
  final double? lon = _angka(koordinat[0]);
  final double? lat = _angka(koordinat[1]);

  if (lat == null || lon == null || lat.abs() > 90 || lon.abs() > 180) {
    return null;
  }

  return TitikLokasi(lat: lat, lng: lon);
}

/// Memisahkan nama tempat dan wilayahnya dari properti fitur Photon.
///
/// `street` ikut dihitung wilayah supaya alamat jalan yang tidak punya
/// nama tempat tetap bisa diperiksa.
_HasilLayanan _dariPhoton(Map<String, dynamic> fitur, TitikLokasi titik) {
  final Object? properti = fitur['properties'];
  if (properti is! Map<String, dynamic>) {
    return _HasilLayanan(titik);
  }

  final List<String> wilayah = <String>[];
  for (final String kunci in <String>[
    'street',
    'district',
    'city',
    'county',
    'state',
    'country',
  ]) {
    final String nilai = _pecahTeks(properti[kunci]).join(', ');
    if (nilai.isNotEmpty) {
      wilayah.add(nilai);
    }
  }

  return _HasilLayanan(
    titik,
    nama: _pecahTeks(properti['name']).join(', '),
    wilayah: wilayah.join(', '),
  );
}

/// Mencari titik lewat layanan geocoding Open-Meteo.
///
/// Layanan ini tidak butuh API key dan isinya nama wilayah dari seluruh
/// dunia (desa, kecamatan, kota), jadi dipakai sebagai cadangan terakhir
/// untuk tempat yang belum masuk peta mana pun.
Future<List<_HasilLayanan>> _cariOpenMeteo(
  http.Client klien,
  String kueri,
  _Pelacak pelacak,
) async {
  final Uri uri = Uri.https(
    'geocoding-api.open-meteo.com',
    '/v1/search',
    <String, String>{
      'name': kueri,
      'count': '$_maksOpsi',
      'language': 'id',
      'format': 'json',
    },
  );

  final Object? data = await _ambilJson(klien, uri, pelacak);
  if (data is! Map<String, dynamic>) {
    return const <_HasilLayanan>[];
  }

  // Jawaban yang sah tapi tanpa `results` berarti memang tidak ketemu.
  final Object? hasil = data['results'];
  if (hasil is! List) {
    return const <_HasilLayanan>[];
  }

  final List<_HasilLayanan> daftar = <_HasilLayanan>[];

  for (final Object? item in hasil) {
    if (item is! Map<String, dynamic>) {
      continue;
    }

    final TitikLokasi? titik = _dariPeta(item, 'latitude', 'longitude');
    if (titik == null) {
      continue;
    }

    final List<String> wilayah = <String>[];
    for (final String kunci in <String>[
      'admin1',
      'admin2',
      'admin3',
      'admin4',
      'country',
    ]) {
      final String nilai = _pecahTeks(item[kunci]).join(', ');
      if (nilai.isNotEmpty) {
        wilayah.add(nilai);
      }
    }

    final _HasilLayanan calon = _HasilLayanan(
      titik,
      nama: _pecahTeks(item['name']).join(', '),
      wilayah: wilayah.join(', '),
    );

    if (_cocok(kueri, calon)) {
      daftar.add(calon);
      if (daftar.length >= _maksOpsi) {
        break;
      }
    }
  }

  return daftar;
}

/// Jumlah maksimal kandidat yang dibaca dari satu layanan; sekaligus
/// batas pilihan yang ditawarkan ke user.
const int _maksOpsi = 5;

/// Waktu permintaan pencarian terakhir ke Nominatim publik.
///
/// Nominatim membatasi pemakaian ke satu permintaan per detik; pencarian
/// sudah dijeda satu detik sebelumnya, tapi dua pencarian yang berdekatan
/// tetap bisa meleset — antrean ini menutup celah itu.
DateTime? _nominatimTerakhir;

Future<void> _antreNominatim() async {
  final DateTime? sebelum = _nominatimTerakhir;
  if (sebelum == null) {
    return;
  }

  final int sisa = 1000 - DateTime.now().difference(sebelum).inMilliseconds;
  if (sisa > 0) {
    await Future<void>.delayed(Duration(milliseconds: sisa));
  }
}

/// Pencatatan keadaan satu pencarian: apakah ada layanan yang berhasil
/// dihubungi, dan kegagalan pertama yang terjadi.
///
/// Hasil kosong ("tempatnya tidak ada") hanya boleh dilaporkan kalau
/// setidaknya satu layanan menjawab dengan normal; kalau tidak ada satu
/// pun, yang dilaporkan adalah [galatPertama].
class _Pelacak {
  bool layananMenjawab = false;
  GalatCari? galatPertama;

  void catat(GalatCari galat) => galatPertama ??= galat;
}

/// Mengambil [uri] lalu membaca isinya sebagai JSON, sambil mencatat
/// jenis kegagalannya ke [pelacak].
///
/// Kegagalan dibedakan: jaringan, batas waktu, layanan yang membatasi
/// pemakaian (429/403), status error lain, dan jawaban yang bukan JSON.
Future<Object?> _ambilJson(http.Client klien, Uri uri, _Pelacak pelacak) async {
  try {
    final http.Response response = await klien
        .get(uri, headers: <String, String>{'User-Agent': _userAgent})
        .timeout(const Duration(seconds: 8));

    if (response.statusCode != 200) {
      pelacak.catat(
        response.statusCode == 429 || response.statusCode == 403
            ? GalatCari.dibatasi
            : GalatCari.layanan,
      );
      return null;
    }

    if (response.body.trim().isEmpty) {
      pelacak.catat(GalatCari.respons);
      return null;
    }

    final Object? data = jsonDecode(response.body);
    pelacak.layananMenjawab = true;
    return data;
  } on TimeoutException {
    pelacak.catat(GalatCari.waktuHabis);
    return null;
  } on FormatException {
    // Halaman error berbentuk teks/ HTML sering muncul di belakang proxy
    // atau saat layanan sedang gangguan.
    pelacak.catat(GalatCari.respons);
    return null;
  } catch (_) {
    // SocketException, ClientException, dan semacamnya: umumnya jaringan.
    pelacak.catat(GalatCari.jaringan);
    return null;
  }
}

/// Mengubah daftar jawaban layanan jadi daftar pilihan untuk user.
List<OpsiCari> _opsiDari(List<_HasilLayanan> daftar) => daftar
    .map(
      (_HasilLayanan isi) =>
          OpsiCari(titik: isi.titik, nama: isi.nama, wilayah: isi.wilayah),
    )
    .toList();

/// Jawaban satu layanan geocoding: titiknya beserta teks yang bisa dicek
/// ulang terhadap kata kunci pencarian.
class _HasilLayanan {
  const _HasilLayanan(this.titik, {this.nama = '', this.wilayah = ''});

  /// Titik hasil pencarian.
  final TitikLokasi titik;

  /// Nama tempat atau jalannya, misalnya "PT PLN (Persero) UP3 Padang".
  final String nama;

  /// Desa, kecamatan, kota, kabupaten, provinsi, dan negaranya.
  final String wilayah;
}

/// Kata umum alamat yang tidak membedakan satu tempat dengan tempat
/// lain, jadi tidak dipakai sebagai penanda.
const Set<String> _kataHenti = <String>{
  'jalan',
  'gang',
  'komplek',
  'perumahan',
  'kapling',
  'blok',
  'desa',
  'kelurahan',
  'kecamatan',
  'kabupaten',
  'kota',
  'provinsi',
  'dusun',
  'nomor',
  'indonesia',
};

/// Penanda dari kueri: kata-katanya yang cukup panjang untuk diandalkan.
///
/// "PT" atau "UP3" terlalu pendek dan terlalu umum, jadi dibuang — yang
/// dipakai misalnya "persero" dan "magelang".
Set<String> _penanda(String kueri) {
  final Set<String> hasil = <String>{};

  for (final Match kata in RegExp(
    r'[a-zA-Z0-9]+',
  ).allMatches(kueri.toLowerCase())) {
    final String isi = kata.group(0)!;
    if (isi.length >= 4 && !_kataHenti.contains(isi)) {
      hasil.add(isi);
    }
  }

  return hasil;
}

/// Memeriksa apakah jawaban layanan masih masuk akal untuk [kueri].
///
/// Layanan geocoding gratis sering mengembalikan tempat yang mirip tapi
/// di kota lain: mencari "PT. PLN (Persero) UP3 Magelang" bisa berujung
/// di kantor PLN yang sama persis namanya di Padang. Tanpa pemeriksaan
/// ini titiknya dipasang diam-diam di kota yang salah.
///
/// Jawaban diterima kalau:
/// - tidak ada penanda yang bisa dicek (kuerinya terlalu pendek), atau
/// - jawabannya tidak menyebut wilayah sama sekali (tidak ada yang bisa
///   dibantah), atau
/// - semua penandanya ada di namanya — tempatnya memang yang dimaksud, atau
/// - minimal satu penandanya ada di wilayahnya.
bool _cocok(String kueri, _HasilLayanan hasil) {
  final Set<String> penanda = _penanda(kueri);
  if (penanda.isEmpty) {
    return true;
  }

  final String nama = hasil.nama.toLowerCase();
  final String wilayah = hasil.wilayah.toLowerCase();

  if (nama.isEmpty && wilayah.isEmpty) {
    return true;
  }

  if (nama.isNotEmpty && penanda.every(nama.contains)) {
    return true;
  }

  if (wilayah.isEmpty) {
    return true;
  }

  return penanda.any(wilayah.contains);
}

/// Memecah sebuah nilai teks jadi potongan-potongan yang rapi; nilai yang
/// bukan teks menjadi daftar kosong.
List<String> _pecahTeks(Object? nilai) {
  if (nilai is! String) {
    return const <String>[];
  }

  return nilai
      .split(',')
      .map((String bagian) => bagian.trim())
      .where((String bagian) => bagian.isNotEmpty)
      .toList();
}

/// Membaca koordinat dari jawaban layanan yang memakai nama kunci
/// [kunciLat] dan [kunciLon], misalnya `latitude`/`longitude`.
TitikLokasi? _dariPeta(
  Map<String, dynamic> isi,
  String kunciLat,
  String kunciLon,
) {
  final double? lat = _angka(isi[kunciLat]);
  final double? lon = _angka(isi[kunciLon]);

  // Koordinat di luar rentang bumi tidak dipakai; jawaban yang cacat
  // jangan sampai memasang titik di tempat yang mustahil.
  if (lat == null || lon == null || lat.abs() > 90 || lon.abs() > 180) {
    return null;
  }

  return TitikLokasi(lat: lat, lng: lon);
}

double? _angka(Object? nilai) {
  if (nilai is num) {
    return nilai.toDouble();
  }
  return double.tryParse('${nilai ?? ''}');
}

/// Pola bagian alamat yang berupa jalan; bagian ini tidak pernah jadi
/// nama wilayah, jadi dibuang dari daftar cadangan.
final RegExp _polaJalan = RegExp(
  r'^(?:jalan|jl|gang|gg|komplek|perumahan|kapling|blok)\b',
  caseSensitive: false,
);

/// Menyederhanakan alamat supaya pencarian tidak kalah oleh bagian yang
/// tidak ada di peta, misalnya kode pos, nomor rumah, dan RT/RW.
///
/// Contoh: "Jl. Kartini No.13, RT 02/RW 05, Muntilan, Magelang, 56411"
/// menjadi "Jl. Kartini, Muntilan, Magelang".
String _sederhanakan(String kueri) {
  String teks = kueri;

  for (final RegExp pola in <RegExp>[
    RegExp(r'\bno\.?\s*\d+[a-z]?\b', caseSensitive: false),
    RegExp(r'\brt\s*[\d/]+\b', caseSensitive: false),
    RegExp(r'\brw\s*[\d/]+\b', caseSensitive: false),
    RegExp(r'\b\d{4,5}\b'),
  ]) {
    teks = teks.replaceAll(pola, ' ');
  }

  teks = teks.replaceAll(RegExp(r'[,\s]+'), ' ').trim();

  return teks.isEmpty ? kueri.trim() : teks;
}

/// Daftar nama wilayah yang dipakai sebagai cadangan terakhir, diurutkan
/// dari yang paling spesifik (desa/ kelurahan) ke yang lebih umum.
///
/// Bagian jalan, nomor, kode pos, dan RT/RW dibuang karena itu bagian yang
/// paling sering tidak ada di peta — namanya saja biasanya cukup untuk
/// memasang titik perkiraan.
List<String> _kandidatNamaWilayah(String kueri) {
  final List<String> daftar = <String>[];

  for (final String bagian in kueri.split(',')) {
    final String nama = bagian.replaceAll(RegExp(r'\b\d{4,5}\b'), '').trim();

    if (nama.length < 3 || daftar.contains(nama) || _polaJalan.hasMatch(nama)) {
      continue;
    }

    daftar.add(nama);
  }

  return daftar.take(3).toList();
}
