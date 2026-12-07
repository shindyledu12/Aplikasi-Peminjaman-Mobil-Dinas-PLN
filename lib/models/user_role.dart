/// Peran pengguna, dibaca dari kolom `dt_user.role`.
///
/// Satu enum ini adalah sumber kebenaran tunggal untuk memutuskan halaman
/// mana yang boleh dibuka setelah login. Nilai kodenya diambil apa adanya dari
/// backend `login.php` — tidak pernah ditebak dari email, nama pengguna, atau
/// pilihan di layar.
enum UserRole {
  /// `role = '1'` — Super Admin / Admin.
  admin,

  /// `role = '3'` — Driver.
  driver,

  /// `role = '2'` — peminjam biasa.
  user,
}

extension UserRoleLabel on UserRole {
  /// Nama peran yang tampil di pesan error.
  String get label => switch (this) {
    UserRole.admin => 'Admin',
    UserRole.driver => 'Driver',
    UserRole.user => 'User',
  };
}

extension UserRoleCode on UserRole {
  /// Kode role seperti tersimpan di kolom `dt_user.role`.
  String get kode => switch (this) {
    UserRole.admin => '1',
    UserRole.driver => '3',
    UserRole.user => '2',
  };

  /// Mengubah kode dari database menjadi [UserRole].
  ///
  /// Mengembalikan null kalau kodenya kosong atau tidak dikenal. Nilai null
  /// itu penting: akun dengan role yang tidak terdaftar tidak boleh diberi
  /// akses ke halaman apa pun, dan tidak boleh dianggap sebagai User
  /// hanya karena bukan Admin maupun Driver.
  static UserRole? dariKode(String? kode) => switch (kode?.trim()) {
    '1' => UserRole.admin,
    '3' => UserRole.driver,
    '2' => UserRole.user,
    _ => null,
  };

  /// Pesan yang ditampilkan saat kode role tidak dikenali.
  static const String pesanRoleTidakDikenal =
      'Peran akun ini tidak dikenali. Hubungi Admin untuk memperbarui akun.';
}
