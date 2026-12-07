import '../models/user_profile.dart';
import '../utils/api_config.dart';
import 'api_client.dart';
import 'data_result.dart';

/// Data profil yang disimpan di `dt_user`.
class ProfileData {
  const ProfileData({
    required this.kdUser,
    required this.nama,
    required this.jabatan,
    this.email,
    this.noTelp,
    this.unitKerja,
    this.nip,
    this.role,
    this.foto,
  });

  final String kdUser;
  final String nama;
  final String jabatan;
  final String? email;
  final String? noTelp;
  final String? unitKerja;
  final String? nip;
  final String? role;

  /// URL foto profil dari server; null/kosong kalau belum ada foto.
  final String? foto;

  /// Diterjemahkan ke model yang dipakai halaman.
  UserProfile toUserProfile({String avatarAsset = 'assets/img/profil.jpg'}) =>
      UserProfile(
        name: nama,
        status: jabatan,
        nip: nip ?? '',
        unit: unitKerja ?? '',
        phone: noTelp ?? '',
        email: email ?? '',
        avatarAsset: avatarAsset,
        avatarUrl: ApiConfig.urlFotoProfil(foto ?? ''),
      );

  factory ProfileData.fromJson(Map<String, dynamic> json) => ProfileData(
    kdUser: _teks(json['kd_user']),
    nama: _teks(json['nama'], '-'),
    jabatan: _teks(json['jabatan'], 'Pegawai'),
    email: json['email'] as String?,
    noTelp: json['no_telp'] as String?,
    unitKerja: json['unit_kerja'] as String?,
    nip: json['nip'] as String?,
    role: json['role'] as String?,
    foto: json['foto'] as String?,
  );
}

/// Kontrak sumber data Data Diri.
abstract class ProfileService {
  Future<DataResult<ProfileData>> load();

  Future<DataResult<ProfileData>> update({
    String? nama,
    String? noTelp,
    String? email,
    String? unitKerja,
    String? nip,
  });

  /// Mengunggah foto profil lalu menyimpan namanya ke `dt_user.foto`.
  ///
  /// [bytes] dan [filename] dipakai langsung supaya alur yang sama berlaku
  /// di HP maupun web (tanpa `dart:io`). Mengembalikan data profil terbaru
  /// dari server, jadi pemanggil bisa langsung menampilkan foto baru.
  Future<DataResult<ProfileData>> uploadFoto({
    required List<int> bytes,
    required String filename,
  });
}

/// Service Data Diri yang membaca dan menulis `dt_user`.
class ApiProfileService implements ProfileService {
  ApiProfileService({ApiClient? client, this.kdUser})
    : _client = client ?? ApiClient();

  final ApiClient _client;

  /// Kode user dari database. Wajib diisi untuk GET dan PUT.
  final String? kdUser;

  /// Hanya untuk widget test: kalau diisi, [create] memakai hasil factory ini.
  static ProfileService Function(String? kdUser)? testFactory;

  /// Membuat service sesuai [testFactory], atau service HTTP biasa.
  static ProfileService create(String? kdUser) =>
      testFactory?.call(kdUser) ?? ApiProfileService(kdUser: kdUser);

  @override
  Future<DataResult<ProfileData>> load() async {
    final String? kode = _kodeUser;
    if (kode == null) {
      return const DataResult.error('Anda harus login sebelum memuat data.');
    }

    try {
      final Map<String, dynamic> body = await _client.get(
        'profil.php',
        query: {'kd_user': kode},
      );

      final data = body['data'];
      if (data is! Map<String, dynamic>) {
        return const DataResult.error('Data diri tidak terbaca.');
      }

      return DataResult.success(ProfileData.fromJson(data));
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  /// Menyimpan perubahan ke `dt_user`.
  ///
  /// Kolom yang tidak mentioned tidak ikut diubah, jadi sebagian update tetap
  /// aman. Mengembalikan data terbaru dari server supaya halaman bisa
  /// menampilkan hasil yang benar-benar tersimpan.
  @override
  Future<DataResult<ProfileData>> update({
    String? nama,
    String? noTelp,
    String? email,
    String? unitKerja,
    String? nip,
  }) async {
    final String? kode = _kodeUser;
    if (kode == null) {
      return const DataResult.error('Anda harus login sebelum menyimpan.');
    }

    try {
      final Map<String, dynamic> body = await _client.put(
        'profil.php',
        body: {
          'kd_user': kode,
          'nama': ?nama,
          'no_telp': ?noTelp,
          'email': ?email,
          'unit_kerja': ?unitKerja,
          'nip': ?nip,
        },
      );

      final data = body['data'];
      if (data is! Map<String, dynamic>) {
        return const DataResult.error('Data diri tidak terbaca.');
      }

      return DataResult.success(ProfileData.fromJson(data));
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  /// Mengunggah foto profil ke `upload.php`, lalu menyimpan nama berkasnya
  /// ke `dt_user.foto` lewat PUT `profil.php`.
  ///
  /// Unggahan dan penyimpanan dipisah supaya tidak ada nama berkas yang
  /// tertulis di database sebelum server benar-benar menerima berkasnya;
  /// kalau langkah mana pun gagal, foto lama tetap utuh.
  @override
  Future<DataResult<ProfileData>> uploadFoto({
    required List<int> bytes,
    required String filename,
  }) async {
    final String? kode = _kodeUser;
    if (kode == null) {
      return const DataResult.error(
        'Anda harus login sebelum mengunggah foto.',
      );
    }

    try {
      final Map<String, dynamic> unggah = await _client.uploadFile(
        endpoint: 'upload.php',
        fileField: 'file',
        bytes: bytes,
        filename: filename,
        fields: {'kd_user': kode, 'jenis': 'foto_profil'},
      );

      final String namaFile = '${unggah['nama_file'] ?? ''}';
      if (namaFile.isEmpty) {
        return const DataResult.error('Foto gagal diunggah. Coba lagi.');
      }

      final Map<String, dynamic> body = await _client.put(
        'profil.php',
        body: {'kd_user': kode, 'foto': namaFile},
      );

      final data = body['data'];
      if (data is! Map<String, dynamic>) {
        return const DataResult.error('Data diri tidak terbaca.');
      }

      return DataResult.success(ProfileData.fromJson(data));
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  String? get _kodeUser {
    final kode = kdUser;
    return (kode == null || kode.isEmpty) ? null : kode;
  }
}

String _teks(Object? value, [String fallback = '']) {
  final text = '$value'.trim();
  return text.isEmpty || text == 'null' ? fallback : text;
}
