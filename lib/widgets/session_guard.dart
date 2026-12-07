import 'package:flutter/material.dart';

import '../models/user_role.dart';
import '../pages/login_page.dart';

/// Penjaga halaman: menampilkan [child] hanya kalau sesi yang sedang aktif
/// memang berhak membukanya.
///
/// Halaman internal seperti Beranda, Kendaraan Saya, dan Dashboard Admin
/// memakai penjaga ini supaya halamannya tidak bisa dibuka hanya dengan
/// mengubah navigasi di aplikasi. Yang paling penting, akun biasa tidak
/// pernah bisa sampai ke halaman Admin.
///
/// Pemeriksaan dilakukan satu kali saat halaman dibuat. Kalau tidak berhak,
/// pengguna langsung dikembalikan ke Login dan seluruh halaman sebelumnya
/// dibuang. Sesi yang sudah tersedia lalu berubah karena tombol "Keluar"
/// tidak mengganggu penjaga ini: pada saat itu halaman aslinya sudah
/// dibuang oleh tombol tersebut, bukan oleh penjaga.
class SessionGuard extends StatefulWidget {
  const SessionGuard({
    super.key,
    required this.role,
    required this.boleh,
    required this.child,
  });

  /// Peran yang dibutuhkan halaman ini. Dipakai di pesan error.
  final UserRole role;

  /// Pemeriksaan sesi. Diberi sebagai fungsi supaya penjaga ini tidak
  /// bergantung pada state tertentu: shell User dan Driver membaca
  /// [AuthState], sedangkan shell Admin membaca [AdminAuthState].
  final bool Function() boleh;

  final Widget child;

  @override
  State<SessionGuard> createState() => _SessionGuardState();
}

class _SessionGuardState extends State<SessionGuard> {
  bool? _boleh;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // `didChangeDependencies` berjalan sebelum `build` pertama, jadi nilainya
    // sudah tersedia saat halaman digambar untuk pertama kali.
    _boleh = widget.boleh();
  }

  @override
  void initState() {
    super.initState();

    // Pengecekan dilakukan setelah frame pertama supaya pengalihan halaman
    // tidak dilakukan saat sedang membangun widget.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _boleh != true) {
        _kembaliKeLogin();
      }
    });
  }

  /// Mengembalikan pengguna ke Login dan membuang halaman yang tidak berhak
  /// dibuka.
  void _kembaliKeLogin() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const LoginPage()),
      (Route<void> route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Selagi belum dipastikan berhak, isi halaman tidak digambar sama sekali
    // supaya tidak ada sesaat konten terlindungi yang sempat terlihat.
    if (_boleh != true) {
      return const SizedBox.shrink();
    }

    return widget.child;
  }
}
