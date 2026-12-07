import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../models/user_profile.dart';
import '../services/api_profile_service.dart';
import '../services/data_result.dart';
import '../state/auth_state.dart';
import '../state/loan_state.dart';
import '../state/notification_state.dart';
import '../utils/constants.dart';
import '../utils/foto_bukti.dart';
import '../utils/lingkungan.dart';
import '../widgets/profile_group_row.dart';
import 'about_page.dart';
import 'help_page.dart';
import 'login_page.dart';
import 'personal_data_page.dart';
import 'settings_page.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  void _open(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  Future<void> _konfirmasiKeluar(BuildContext context) async {
    final bool? keluar = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: const Row(
          children: <Widget>[
            Icon(Icons.logout_rounded, color: Color(0xFFE60000), size: 22),
            SizedBox(width: 8),
            Text(
              'Konfirmasi Keluar',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        content: const Text(
          'Apakah Anda yakin ingin keluar dari akun? Anda perlu masuk kembali untuk mengakses layanan.',
          style: TextStyle(fontSize: 13, height: 1.4),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text(
              'Batal',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: Color(0xFF65707A),
              ),
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFE60000),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Ya, Keluar',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );

    if (keluar == true && context.mounted) {
      _signOut(context);
    }
  }

  void _signOut(BuildContext context) {
    final auth = AuthStateScope.maybeOf(context);
    final loan = LoanStateScope.maybeOf(context);
    final notif = NotificationStateScope.maybeOf(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    // Hapus session lokal lalu kembali ke Login dengan stack bersih.
    loan?.reset();
    notif?.replaceAll(const []);
    auth?.signOut();
    messenger.showSnackBar(const SnackBar(content: Text('Anda telah keluar.')));
    navigator.pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const LoginPage()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = AuthStateScope.maybeOf(context);
    final UserProfile user = auth?.user ?? dummyUserProfile;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Color(0xFF2E86DE),
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              const _ProfileHeader(),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xxl,
                    AppSpacing.xl,
                    AppSpacing.xxl,
                    AppSpacing.pageBottom,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ProfileGroupCard(
                        children: [
                          // Hanya "Data Diri" yang bisa diketuk. Unit Kerja,
                          // Nomor HP, dan Email hanya keterangan sehingga tidak
                          // diberi onTap (dan chevron otomatis hilang) supaya
                          // tidak memberi kesan ada yang bisa diklik.
                          ProfileGroupRow(
                            icon: Icons.person_outline,
                            label: 'Data Diri',
                            onTap: () =>
                                _open(context, PersonalDataPage(user: user)),
                          ),
                          ProfileGroupRow(
                            icon: Icons.apartment_outlined,
                            label: 'Unit Kerja',
                            value: user.unit,
                          ),
                          ProfileGroupRow(
                            icon: Icons.phone_outlined,
                            label: 'Nomor HP',
                            value: user.phone,
                          ),
                          ProfileGroupRow(
                            icon: Icons.mail_outline,
                            label: 'Email',
                            value: user.email,
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xxl),
                      ProfileGroupCard(
                        children: [
                          ProfileGroupRow(
                            icon: Icons.settings_outlined,
                            label: 'Pengaturan',
                            onTap: () => _open(context, const SettingsPage()),
                          ),
                          ProfileGroupRow(
                            icon: Icons.help_outline,
                            label: 'Bantuan',
                            onTap: () => _open(context, const HelpPage()),
                          ),
                          ProfileGroupRow(
                            icon: Icons.info_outline,
                            label: 'Tentang Aplikasi',
                            onTap: () => _open(context, const AboutPage()),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xxl),
                      _SignOutButton(onPressed: () => _konfirmasiKeluar(context)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Header biru dengan avatar, tombol kamera, dan data singkat pengguna.
class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader();

  @override
  Widget build(BuildContext context) {
    final auth = AuthStateScope.maybeOf(context);
    final UserProfile user = auth?.user ?? dummyUserProfile;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xxl,
        AppSpacing.xxl,
        AppSpacing.xxl,
        AppSpacing.xxl,
      ),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2E86DE), Color(0xFFA8D4F7)],
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(18),
          bottomRight: Radius.circular(18),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Profil',
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          Center(child: _Avatar(user: user)),
          const SizedBox(height: AppSpacing.xl),
          Center(
            child: Column(
              children: [
                Text(
                  user.name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  user.status,
                  style: const TextStyle(color: Colors.white, fontSize: 10),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'NIP. ${user.nip}',
                  style: const TextStyle(color: Colors.white, fontSize: 9),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  user.unit,
                  style: const TextStyle(color: Colors.white, fontSize: 9),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Avatar profil sekaligas tombol ubah foto.
///
/// Menekan avatar (atau badge kamera) membuka pilihan galeri/kamera, lalu
/// foto dikirim sebagai byte — cara yang sama berlaku di HP maupun web,
/// jadi tidak ada `dart:io`/`Image.file` yang membuat crash di Chrome.
/// Foto lama tetap tampil sampai unggahan baru benar-benar diterima server.
class _Avatar extends StatefulWidget {
  const _Avatar({required this.user});

  final UserProfile user;

  @override
  State<_Avatar> createState() => _AvatarState();
}

class _AvatarState extends State<_Avatar> {
  /// Dipakai memilih foto dari galeri atau kamera.
  final ImagePicker _picker = ImagePicker();

  /// True selama foto sedang dipilih sampai unggahan selesai.
  bool _mengunggah = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Ubah foto profil',
      button: true,
      child: GestureDetector(
        onTap: _mengunggah ? null : _ubahFoto,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 92,
          height: 92,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 3),
                  color: AppColors.primarySoft,
                ),
                child: ClipOval(child: _gambar()),
              ),
              Positioned(
                right: 0,
                bottom: 2,
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: _mengunggah
                      ? const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(
                          Icons.photo_camera_outlined,
                          size: 13,
                          color: Colors.white,
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Foto dari server bila sudah ada, dan gambar bawaan bila belum atau
  /// gagal dimuat (misalnya jaringan sedang putus).
  Widget _gambar() {
    final String foto = widget.user.avatarUrl;

    if (foto.isEmpty) {
      return _aset();
    }

    return Image.network(
      foto,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.high,
      errorBuilder: (context, _, _) => _aset(),
    );
  }

  Widget _aset() => Image.asset(
    widget.user.avatarAsset,
    fit: BoxFit.cover,
    filterQuality: FilterQuality.high,
    errorBuilder: (context, _, _) =>
        const Icon(Icons.person, size: 40, color: AppColors.textSubtle),
  );

  /// Membuka pilihan sumber foto: kamera atau galeri.
  ///
  /// Di browser desktop kamera tidak bisa dibuka, jadi yang tampil adalah
  /// keterangan bahwa kamera tidak tersedia dan galeri tetap bisa dipakai
  /// ([kameraTersedia]).
  Future<ImageSource?> _chooseSource() {
    return showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (kameraTersedia())
              ListTile(
                leading: const Icon(
                  Icons.photo_camera_outlined,
                  size: 20,
                  color: Color(0xFF0B75D1),
                ),
                title: const Text('Ambil Foto', style: TextStyle(fontSize: 11)),
                onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
              )
            else
              const ListTile(
                key: ValueKey('kamera_tidak_tersedia'),
                enabled: false,
                leading: Icon(
                  Icons.photo_camera_outlined,
                  size: 20,
                  color: Colors.grey,
                ),
                title: Text(
                  'Kamera tidak tersedia di browser desktop',
                  style: TextStyle(fontSize: 11, color: Colors.grey),
                ),
                subtitle: Text(
                  'Pilih foto dari galeri.',
                  style: TextStyle(fontSize: 10, color: Colors.grey),
                ),
              ),
            ListTile(
              leading: const Icon(
                Icons.photo_library_outlined,
                size: 20,
                color: Color(0xFF0B75D1),
              ),
              title: const Text(
                'Pilih dari Galeri',
                style: TextStyle(fontSize: 11),
              ),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
  }

  /// Memilih foto, memeriksanya, lalu mengunggah dan menyimpannya ke profil.
  ///
  /// Isi berkas dibaca lewat `XFile.readAsBytes` supaya alur ini sama di HP
  /// dan web. Foto ditolak di sini sebelum dikirim kalau bukan JPG/PNG/WEBP
  /// atau lebih besar dari 5 MB, dan profil hanya diperbarui setelah server
  /// mengembalikan data tersimpan.
  Future<void> _ubahFoto() async {
    if (_mengunggah) {
      return;
    }

    final ImageSource? source = await _chooseSource();
    if (source == null || !mounted) {
      return;
    }

    XFile? picked;
    try {
      picked = await _picker.pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
    } on Object {
      if (mounted) {
        _notify('Tidak bisa membuka galeri atau kamera pada perangkat ini.');
      }
      return;
    }

    if (picked == null || !mounted) {
      return;
    }

    final Uint8List isi;
    try {
      isi = await picked.readAsBytes();
    } on Object {
      if (mounted) {
        _notify('Foto tidak bisa dibaca. Pilih ulang foto.');
      }
      return;
    }

    if (!mounted) {
      return;
    }

    final FotoBukti cek = periksaFotoBuktiData(
      isi,
      namaAsli: picked.name,
      path: picked.path,
    );

    if (!cek.siap || cek.bytes == null || cek.namaFile == null) {
      _notify(cek.pesan ?? 'Foto tidak bisa dipakai. Pilih foto lain.');
      return;
    }

    setState(() {
      _mengunggah = true;
    });

    final ProfileService service = ApiProfileService.create(
      AuthStateScope.maybeOf(context)?.kdUser,
    );

    final DataResult<ProfileData> hasil = await service.uploadFoto(
      bytes: cek.bytes!,
      filename: cek.namaFile!,
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _mengunggah = false;
    });

    if (hasil.isError || hasil.data == null) {
      _notify(hasil.errorMessage ?? 'Foto gagal diunggah.');
      return;
    }

    // Data dari server dipakai supaya tampilan sama dengan yang benar-
    // benar tersimpan di database, lalu disimpan ke session supaya halaman
    // Profil dan Data Diri ikut menampilkan foto terbaru.
    final UserProfile tersimpan = hasil.data!.toUserProfile(
      avatarAsset: widget.user.avatarAsset,
    );

    AuthStateScope.maybeOf(context)?.updateUser(tersimpan);
    _notify('Foto profil berhasil diperbarui.');
  }

  void _notify(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _SignOutButton extends StatelessWidget {
  const _SignOutButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 46,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFFE60000),
          foregroundColor: Colors.white,
          elevation: 0,
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
        ),
        child: const Text(
          'Keluar',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
