import 'dart:io';
import 'dart:typed_data';

/// Batas ukuran unggahan yang diterima `upload.php` (5 MB).
const int batasUkuranFoto = 5 * 1024 * 1024;

/// Hasil pemeriksaan foto bukti sebelum dikirim ke server.
///
/// Dibuat dua konstruktor supaya halaman bisa membedakan foto yang siap
/// unggah ([siap]) dari yang harus ditolak ([gagal]) tanpa perlu
/// mengecek beberapa field satu per satu.
class FotoBukti {
  /// Foto lolos pemeriksaan dan siap dikirim.
  const FotoBukti.siap({
    required this.path,
    required this.namaFile,
    required this.ukuran,
    this.bytes,
  }) : pesan = null;

  /// Foto ditolak; [pesan] aman ditampilkan ke user.
  const FotoBukti.gagal(this.pesan)
    : path = null,
      namaFile = null,
      ukuran = 0,
      bytes = null;

  /// Lokasi berkas di perangkat; null kalau ditolak.
  ///
  /// Di web nilainya hanya berupa penanda (URL blob), jadi yang dipakai
  /// untuk pratinjau dan unggahan adalah [bytes].
  final String? path;

  /// Nama berkas yang dikirim ke server (dengan ekstensi yang benar).
  final String? namaFile;

  /// Ukuran berkas dalam byte.
  final int ukuran;

  /// Pesan penolakan; null kalau foto lolos pemeriksaan.
  final String? pesan;

  /// Isi berkas yang sudah lolos pemeriksaan.
  ///
  /// Disertakan supaya pratinjau (`Image.memory`) dan unggahan
  /// (`MultipartFile.fromBytes`) bisa berjalan di HP maupun web, yang
  /// sama-sama membaca dari byte ini tanpa menyentuh `dart:io`.
  final Uint8List? bytes;

  /// True kalau foto boleh dikirim ke server.
  bool get siap => pesan == null;
}

/// Memeriksa foto bukti sebelum unggah.
///
/// Tiga hal diperiksa di sini supaya error dari server tidak pernah
/// membingungkan user:
///
/// 1. Berkas masih ada di perangkat (file sementara galeri/kamera bisa
///    saja sudah dibersihkan sistem).
/// 2. Isinya benar-benar gambar JPG/PNG/WEBP, dicek dari tanda tangan
///    bytenya. Nama berkas tidak dipercaya: foto kamera yang dikodekan
///    HEIC, misalnya, tetap ditolak dengan pesan jelas, dan foto yang
///    sudah dikompresi tetap diterima walaupun namanya aneh.
/// 3. Ukurannya di bawah batas yang diterima `upload.php`.
///
/// Ekstensi hasil [FotoBukti.namaFile] selalu mengikuti isi berkas,
/// sehingga `upload.php` (yang memvalidasi ekstensi nama) menerimanya.
///
/// Pemeriksaan memakai I/O sinkron (bukan `await file.exists()`) karena
/// dipanggil dari alur menyimpan foto; I/O sinkron tidak pernah
/// menggantung dan langsung selesai sehingga tombol Simpan tidak menunggu
/// berkas yang tak kunjung terbaca.
FotoBukti periksaFotoBukti(String path) {
  final File file = File(path);

  if (!file.existsSync()) {
    return const FotoBukti.gagal(
      'Foto tidak ditemukan di perangkat. Pilih ulang foto.',
    );
  }

  final int ukuran;
  try {
    ukuran = file.lengthSync();
  } on FileSystemException {
    return const FotoBukti.gagal('Foto tidak bisa dibaca. Pilih ulang foto.');
  }

  if (ukuran <= 0) {
    return const FotoBukti.gagal('Foto kosong. Pilih ulang foto.');
  }

  if (ukuran > batasUkuranFoto) {
    return const FotoBukti.gagal(
      'Ukuran foto maksimal 5 MB. Pilih foto yang lebih kecil.',
    );
  }

  final String? ekstensi;
  final List<int> isi;
  try {
    isi = file.readAsBytesSync();
    ekstensi = _ekstensiDariIsi(isi);
  } on FileSystemException {
    return const FotoBukti.gagal('Foto tidak bisa dibaca. Pilih ulang foto.');
  }

  if (ekstensi == null) {
    return const FotoBukti.gagal(
      'Format foto harus JPG, PNG, atau WEBP. Pilih foto lain.',
    );
  }

  return FotoBukti.siap(
    path: path,
    namaFile: _namaBerkas(path, ekstensi),
    ukuran: ukuran,
    bytes: Uint8List.fromList(isi),
  );
}

/// Versi [periksaFotoBukti] yang bekerja dari isi berkas, bukan lokasinya.
///
/// Inilah yang dipakai halaman input: `XFile.readAsBytes()` bisa dipanggil
/// di HP maupun web, sedangkan `dart:io` tidak tersedia di web sehingga
/// pemeriksaan berbasis path tidak bisa dipakai di sana.
///
/// [namaAsli] dipakai untuk menamai berkas unggahan; ekstensinya tetap
/// mengikuti isi berkas sesuai yang diterima `upload.php`.
FotoBukti periksaFotoBuktiData(
  List<int> bytes, {
  String namaAsli = '',
  String path = '',
}) {
  if (bytes.isEmpty) {
    return const FotoBukti.gagal('Foto kosong. Pilih ulang foto.');
  }

  if (bytes.length > batasUkuranFoto) {
    return const FotoBukti.gagal(
      'Ukuran foto maksimal 5 MB. Pilih foto yang lebih kecil.',
    );
  }

  final String? ekstensi = _ekstensiDariIsi(bytes);
  if (ekstensi == null) {
    return const FotoBukti.gagal(
      'Format foto harus JPG, PNG, atau WEBP. Pilih foto lain.',
    );
  }

  final String nama = namaAsli.isEmpty ? path : namaAsli;

  return FotoBukti.siap(
    path: path,
    namaFile: _namaBerkas(nama, ekstensi),
    ukuran: bytes.length,
    bytes: Uint8List.fromList(bytes),
  );
}

/// Mengenali jenis gambar dari tanda tangan (magic number) di awal berkas.
///
/// Mengembalikan ekstensi yang diterima `upload.php`, atau null kalau
/// isinya bukan JPG/PNG/WEBP (mis. HEIC, BMP, GIF, atau berkas teks).
String? _ekstensiDariIsi(List<int> kepala) {
  // JPG: FF D8 FF
  if (kepala.length >= 3 &&
      kepala[0] == 0xFF &&
      kepala[1] == 0xD8 &&
      kepala[2] == 0xFF) {
    return 'jpg';
  }

  // PNG: 89 50 4E 47 0D 0A 1A 0A
  const List<int> png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  if (kepala.length >= png.length) {
    var cocok = true;
    for (var i = 0; i < png.length; i++) {
      if (kepala[i] != png[i]) {
        cocok = false;
        break;
      }
    }
    if (cocok) {
      return 'png';
    }
  }

  // WEBP: "RIFF" .... "WEBP"
  if (kepala.length >= 12 &&
      _teks(kepala, 0, 4) == 'RIFF' &&
      _teks(kepala, 8, 4) == 'WEBP') {
    return 'webp';
  }

  return null;
}

/// Membaca beberapa byte sebagai teks ASCII (hanya untuk banding aman).
String _teks(List<int> kepala, int mulai, int jumlah) {
  final StringBuffer buffer = StringBuffer();
  for (var i = mulai; i < mulai + jumlah && i < kepala.length; i++) {
    buffer.writeCharCode(kepala[i]);
  }
  return buffer.toString();
}

/// Nama berkas untuk server: nama asli dengan ekstensi hasil deteksi isi.
///
/// Ekstensi lamanya dibuang dulu, jadi foto bernama `IMG_1.heic` yang
/// isinya JPG tetap terkirim sebagai `IMG_1.jpg` dan diterima backend.
String _namaBerkas(String path, String ekstensi) {
  final String nama = path.replaceAll('\\', '/').split('/').last.trim();
  final int titik = nama.lastIndexOf('.');
  final String dasar = (titik > 0 ? nama.substring(0, titik) : nama).trim();

  if (dasar.isEmpty || dasar == '.') {
    return 'bukti.$ekstensi';
  }

  return '$dasar.$ekstensi';
}
