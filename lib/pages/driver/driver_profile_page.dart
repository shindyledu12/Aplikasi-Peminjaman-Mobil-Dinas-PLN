import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/user_profile.dart';
import '../../services/api_profile_service.dart';
import '../../services/data_result.dart';
import '../../state/auth_state.dart';
import '../../state/driver_task_state.dart';
import '../../utils/constants.dart';
import '../../utils/foto_bukti.dart';
import '../../utils/lingkungan.dart';
import '../login_page.dart';
import 'driver_history_page.dart';
import 'driver_info_page.dart';
import 'driver_shell_page.dart';
import 'driver_vehicle_page.dart';

/// Halaman Profil Driver.
///
/// Menampilkan identitas akun yang sedang login dengan header gradient PLN,
/// data diri driver, menu riwayat & kendaraan dinas, pengaturan, bantuan,
/// serta tombol konfirmasi keluar dari akun.
class DriverProfilePage extends StatelessWidget {
  const DriverProfilePage({super.key});

  /// Kode driver milik akun yang sedang login.
  static String? _kodeDriver(BuildContext context) {
    final String? kode = DriverTaskStateScope.maybeOf(context)?.kdDriver;
    if (kode != null && kode.isNotEmpty) {
      return kode;
    }
    final AuthState? auth = AuthStateScope.maybeOf(context);
    final String? dariSession = auth?.kdDriver;
    if (dariSession != null && dariSession.isNotEmpty) {
      return dariSession;
    }
    return null;
  }

  void _keKendaraan(BuildContext context) {
    final DriverShellScope? shell = DriverShellScope.maybeOf(context);
    if (shell != null) {
      shell.selectTab(DriverShellPage.indexKendaraan);
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const DriverVehiclePage(),
        ),
      );
    }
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
            Icon(Icons.logout_rounded, color: Color(0xFFDC2626), size: 22),
            SizedBox(width: 8),
            Text(
              'Keluar Akun?',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        content: const Text(
          'Apakah Anda yakin ingin keluar dari akun Driver? Anda dapat masuk kembali kapan saja.',
          style: TextStyle(fontSize: 12.5, height: 1.4),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text(
              'Batal',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: AppColors.textMuted,
              ),
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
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
      _keluar(context);
    }
  }

  void _keluar(BuildContext context) {
    final AuthState? auth = AuthStateScope.maybeOf(context);
    auth?.signOut();

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Anda telah keluar dari akun Driver.')),
    );

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const LoginPage()),
      (Route<dynamic> route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final AuthState? auth = AuthStateScope.maybeOf(context);
    final String nama = auth?.user?.name ?? 'Driver';
    final String phone = auth?.user?.phone ?? '';
    final String unitKerja = (auth?.user?.unit.isNotEmpty == true)
        ? auth!.user!.unit
        : 'PLN UP3 Magelang';
    final String? kodeDriver = _kodeDriver(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Color(0xFF0B75D1),
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        body: SafeArea(
          bottom: false,
          child: Column(
            children: <Widget>[
              _DriverProfileHeader(
                nama: nama,
                kodeDriver: kodeDriver,
                user: auth?.user ?? dummyUserProfile,
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.pageHorizontal,
                    AppSpacing.xl,
                    AppSpacing.pageHorizontal,
                    AppSpacing.pageBottom,
                  ),
                  children: <Widget>[
                    // Section 1: Data Driver & Akun
                    const _SectionHeader(
                      title: 'Data Pribadi & Akun',
                      icon: Icons.person_pin_rounded,
                    ),
                    _ProfileGroupCard(
                      children: <Widget>[
                        _ProfileItemRow(
                          icon: Icons.person_outline_rounded,
                          label: 'Nama Lengkap',
                          value: nama,
                        ),
                        _ProfileItemRow(
                          icon: Icons.badge_outlined,
                          label: 'Kode Driver',
                          value: kodeDriver ?? '-',
                        ),
                        _ProfileItemRow(
                          icon: Icons.account_circle_outlined,
                          label: 'ID Akun',
                          value: auth?.kdUser ?? '-',
                        ),
                        _ProfileItemRow(
                          icon: Icons.phone_outlined,
                          label: 'Nomor HP',
                          value: phone.isNotEmpty ? phone : '-',
                        ),
                        _ProfileItemRow(
                          icon: Icons.apartment_outlined,
                          label: 'Unit Kerja',
                          value: unitKerja,
                        ),
                        _ProfileItemRow(
                          icon: Icons.verified_user_outlined,
                          label: 'Status Akun',
                          valueWidget: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFDCFCE7),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Icon(
                                  Icons.check_circle_rounded,
                                  size: 11,
                                  color: Color(0xFF15803D),
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'Aktif',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF15803D),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xxl),

                    // Section 2: Aktivitas & Penugasan
                    const _SectionHeader(
                      title: 'Aktivitas & Penugasan',
                      icon: Icons.commute_rounded,
                    ),
                    _ProfileGroupCard(
                      children: <Widget>[
                        _ProfileItemRow(
                          icon: Icons.history_rounded,
                          label: 'Riwayat Tugas Selesai',
                          value: 'Lihat Riwayat',
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const DriverHistoryPage(),
                            ),
                          ),
                        ),
                        _ProfileItemRow(
                          icon: Icons.directions_car_outlined,
                          label: 'Kendaraan Saya',
                          value: 'Daftar Mobil',
                          onTap: () => _keKendaraan(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xxl),

                    // Section 3: Bantuan & Aplikasi
                    const _SectionHeader(
                      title: 'Bantuan & Pengaturan',
                      icon: Icons.tune_rounded,
                    ),
                    _ProfileGroupCard(
                      children: <Widget>[
                        _ProfileItemRow(
                          icon: Icons.settings_outlined,
                          label: 'Pengaturan',
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const DriverSettingsPage(),
                            ),
                          ),
                        ),
                        _ProfileItemRow(
                          icon: Icons.help_outline_rounded,
                          label: 'Panduan Alur Tugas Driver',
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const DriverBantuanPage(),
                            ),
                          ),
                        ),
                        _ProfileItemRow(
                          icon: Icons.info_outline_rounded,
                          label: 'Tentang Aplikasi MobiPLN',
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const DriverTentangPage(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xxl + 4),

                    // Tombol Keluar
                    _TombolKeluar(onPressed: () => _konfirmasiKeluar(context)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Header profil Driver dengan gradient biru khas PLN dan avatar foto/inisial.
class _DriverProfileHeader extends StatelessWidget {
  const _DriverProfileHeader({
    required this.nama,
    required this.kodeDriver,
    required this.user,
  });

  final String nama;
  final String? kodeDriver;
  final UserProfile user;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageHorizontal,
        AppSpacing.xxl,
        AppSpacing.pageHorizontal,
        AppSpacing.xxl + 4,
      ),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0xFF0B75D1), Color(0xFF5BA4E6)],
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(22),
          bottomRight: Radius.circular(22),
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Color(0x260B75D1),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: <Widget>[
          const Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Profil Driver',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          _DriverAvatar(user: user, nama: nama),
          const SizedBox(height: AppSpacing.lg),
          Text(
            nama,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0x33FFFFFF),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0x59FFFFFF)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Icon(
                  Icons.drive_eta_rounded,
                  size: 13,
                  color: Colors.white,
                ),
                const SizedBox(width: 5),
                Text(
                  kodeDriver != null ? 'Driver • $kodeDriver' : 'Driver PLN UP3',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DriverAvatar extends StatefulWidget {
  const _DriverAvatar({required this.user, required this.nama});

  final UserProfile user;
  final String nama;

  @override
  State<_DriverAvatar> createState() => _DriverAvatarState();
}

class _DriverAvatarState extends State<_DriverAvatar> {
  final ImagePicker _picker = ImagePicker();
  bool _mengunggah = false;

  String get _inisial {
    final List<String> kata = widget.nama.trim().split(RegExp(r'\s+'));
    if (kata.isEmpty || kata.first.isEmpty) {
      return 'D';
    }
    if (kata.length == 1) {
      return kata.first.substring(0, 1).toUpperCase();
    }
    return (kata[0].substring(0, 1) + kata[1].substring(0, 1)).toUpperCase();
  }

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
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x1F000000),
                      blurRadius: 10,
                      offset: Offset(0, 4),
                    ),
                  ],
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
    final String foto = widget.user.avatarUrl;
    if (foto.isNotEmpty) {
      return Image.network(
        foto,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.high,
        errorBuilder: (context, _, _) => _inisialWidget(),
      );
    }
    return _inisialWidget();
  }

  Widget _inisialWidget() {
    return Container(
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: <Color>[Color(0xFFE4F0FF), Color(0xFFCCE4FF)],
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        _inisial,
        style: const TextStyle(
          color: Color(0xFF0B75D1),
          fontSize: 26,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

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

    final String? kdUser = AuthStateScope.maybeOf(context)?.kdUser;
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

/// Judul bagian menu profil.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 14, color: AppColors.primary),
          const SizedBox(width: 6),
          Text(
            title,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppColors.textStrong,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}

/// Kartu kelompok menu dengan garis pemisah tipis dan border radius halus.
class _ProfileGroupCard extends StatelessWidget {
  const _ProfileGroupCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.large),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.card,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (int i = 0; i < children.length; i++) ...<Widget>[
            if (i > 0)
              const Divider(
                height: 1,
                thickness: 1,
                indent: 52,
                color: Color(0xFFF1F5F9),
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Satu baris data atau menu dalam [_ProfileGroupCard].
class _ProfileItemRow extends StatelessWidget {
  const _ProfileItemRow({
    required this.icon,
    required this.label,
    this.value,
    this.valueWidget,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String? value;
  final Widget? valueWidget;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            children: <Widget>[
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 16, color: const Color(0xFF0B75D1)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textStrong,
                  ),
                ),
              ),
              if (valueWidget != null)
                valueWidget!
              else if (value != null && value!.isNotEmpty)
                Text(
                  value!,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textMuted,
                  ),
                ),
              if (onTap != null) ...<Widget>[
                const SizedBox(width: 8),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: Color(0xFF94A3B8),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Tombol keluar akun Driver berbentuk pill merah.
class _TombolKeluar extends StatelessWidget {
  const _TombolKeluar({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 46,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: const Icon(Icons.logout_rounded, size: 16, color: Colors.white),
        label: const Text(
          'Keluar dari Akun',
          style: TextStyle(
            color: Colors.white,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFFDC2626),
          foregroundColor: Colors.white,
          elevation: 0,
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
        ),
      ),
    );
  }
}
