import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/admin_profile.dart';
import '../../services/api_profile_service.dart';
import '../../services/data_result.dart';
import '../../state/admin_auth_state.dart';
import '../../state/auth_state.dart';
import '../../utils/api_config.dart';
import '../../utils/constants.dart';
import '../../utils/foto_bukti.dart';
import '../../utils/lingkungan.dart';
import '../../widgets/profile_group_row.dart';
import '../about_page.dart';
import '../help_page.dart';
import '../login_page.dart';
import '../settings_page.dart';
import 'admin_personal_data_page.dart';

/// Profil Admin: header biru, avatar, data diri, menu, dan tombol Keluar.
///
/// Data masih dummy dan tombol Keluar baru menampilkan konfirmasi singkat,
/// belum melakukan logout sungguhan karena belum ada autentikasi Admin.
class AdminProfilePage extends StatelessWidget {
  const AdminProfilePage({super.key, this.profile = dummyAdminProfile});

  final AdminProfile profile;

  @override
  Widget build(BuildContext context) {
    // Kalau ada session login, pakai data dari session; kalau tidak
    // (misalnya saat pratinjau) pakai dummy.
    final admin = AdminAuthStateScope.maybeOf(context)?.profile ?? profile;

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
              _AdminProfileHeader(profile: admin),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xxl,
                    AppSpacing.xxl,
                    AppSpacing.xxl,
                    AppSpacing.pageBottom,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ProfileGroupCard(
                        children: [
                          // Hanya "Data Diri" yang bisa diketuk. Akses,
                          // Nomor HP, dan Email hanya keterangan, sehingga
                          // tidak diberi onTap (dan chevron otomatis hilang)
                          // supaya tidak memberi kesan ada yang bisa diklik.
                          ProfileGroupRow(
                            icon: Icons.person_outline,
                            label: 'Data Diri',
                            value: admin.name,
                            onTap: () => _openPersonalData(context, admin),
                          ),
                          ProfileGroupRow(
                            icon: Icons.badge_outlined,
                            label: 'Akses',
                            value: admin.role,
                          ),
                          ProfileGroupRow(
                            icon: Icons.phone_outlined,
                            label: 'Nomor HP',
                            value: admin.phone,
                          ),
                          ProfileGroupRow(
                            icon: Icons.mail_outline,
                            label: 'Email',
                            value: admin.email,
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xxl),
                      ProfileGroupCard(
                        children: [
                          ProfileGroupRow(
                            icon: Icons.language,
                            label: 'Panel Web Modin (Admin)',
                            value: 'Buka Web',
                            onTap: () => _openModinWeb(context),
                          ),
                          ProfileGroupRow(
                            icon: Icons.settings_outlined,
                            label: 'Pengaturan',
                            onTap: () => _open(
                              context,
                              SettingsPage(
                                // Halaman yang sama dengan user, tanpa navbar
                                // user dan memakai Data Diri milik Admin.
                                showBottomNav: false,
                                profileTarget: AdminPersonalDataPage(
                                  profile: admin,
                                ),
                              ),
                            ),
                          ),
                          ProfileGroupRow(
                            icon: Icons.help_outline,
                            label: 'Bantuan',
                            onTap: () => _open(
                              context,
                              const HelpPage(showBottomNav: false),
                            ),
                          ),
                          ProfileGroupRow(
                            icon: Icons.info_outline,
                            label: 'Tentang Aplikasi',
                            onTap: () => _open(
                              context,
                              const AboutPage(showBottomNav: false),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xxl),
                      const _SignOutButton(),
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

  /// Membuka panel web admin Modin di browser.
  Future<void> _openModinWeb(BuildContext context) async {
    final uri = Uri.parse(ApiConfig.adminPanelUrl);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tidak dapat membuka panel web Modin.')),
        );
      }
    }
  }

  /// Membuka halaman Data Diri Admin yang sudah ada.
  void _openPersonalData(BuildContext context, AdminProfile admin) {
    _open(context, AdminPersonalDataPage(profile: admin));
  }

  /// Membuka halaman turunan Profil. Halaman turunan Admin mengikuti pola
  /// halaman detail Admin lain, yaitu tanpa navbar.
  void _open(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }
}

/// Header biru gradien dengan judul "Profil", avatar, dan role Admin.
class _AdminProfileHeader extends StatelessWidget {
  const _AdminProfileHeader({required this.profile});

  final AdminProfile profile;

  @override
  Widget build(BuildContext context) {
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
          Center(child: _AdminAvatar(profile: profile)),
          const SizedBox(height: AppSpacing.xl),
          Center(
            child: Column(
              children: [
                Text(
                  profile.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  profile.role,
                  style: const TextStyle(color: Colors.white, fontSize: 10),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminAvatar extends StatefulWidget {
  const _AdminAvatar({required this.profile});

  final AdminProfile profile;

  @override
  State<_AdminAvatar> createState() => _AdminAvatarState();
}

class _AdminAvatarState extends State<_AdminAvatar> {
  final ImagePicker _picker = ImagePicker();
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

  Widget _gambar() {
    final String foto = widget.profile.avatarUrl;
    if (foto.isNotEmpty) {
      return Image.network(
        foto,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.high,
        errorBuilder: (context, _, _) => _aset(),
      );
    }
    return _aset();
  }

  Widget _aset() => Image.asset(
    widget.profile.avatarAsset,
    fit: BoxFit.cover,
    filterQuality: FilterQuality.high,
    errorBuilder: (context, _, _) => const Icon(
      Icons.person,
      size: 40,
      color: Color(0xFF8A949E),
    ),
  );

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

    final String kdUser = AdminAuthStateScope.maybeOf(context)?.kdUser ??
        AuthStateScope.maybeOf(context)?.kdUser ??
        'USR001';

    final ProfileService service = ApiProfileService.create(kdUser);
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

    final String fotoUrl = hasil.data!.foto ?? '';
    final AdminProfile updated = widget.profile.copyWith(avatarUrl: fotoUrl);
    AdminAuthStateScope.maybeOf(context)?.updateProfile(updated);

    final auth = AuthStateScope.maybeOf(context);
    if (auth?.user != null) {
      auth!.updateUser(auth.user!.copyWith(avatarUrl: fotoUrl));
    }

    _notify('Foto profil berhasil diperbarui.');
  }

  void _notify(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _SignOutButton extends StatelessWidget {
  const _SignOutButton();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 46,
      child: ElevatedButton(
        onPressed: () => _confirmSignOut(context),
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

  void _confirmSignOut(BuildContext context) {
    // Hapus sesi lalu kembali ke halaman Login dengan stack bersih.
    //
    // Yang dibuka adalah satu-satunya halaman Login yang ada. Admin/User/Driver
    // memakai form yang sama, jadi tidak ada lagi halaman login khusus Admin
    // yang bisa muncul setelah keluar.
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    AdminAuthStateScope.maybeOf(context)?.signOut();
    AuthStateScope.maybeOf(context)?.signOut();
    messenger.showSnackBar(
      const SnackBar(content: Text('Anda telah keluar dari akun Admin.')),
    );
    navigator.pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const LoginPage()),
      (route) => false,
    );
  }
}
