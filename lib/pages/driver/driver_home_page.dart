import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/driver_task.dart';
import '../../models/fueling_request.dart';
import '../../services/api_notification_service.dart';
import '../../state/auth_state.dart';
import '../../state/driver_task_state.dart';
import '../../state/notification_state.dart';
import '../../utils/constants.dart';
import '../../utils/driver_identity.dart';
import '../../widgets/driver_ui.dart';
import '../../widgets/notification_bell.dart';
import '../../widgets/state_views.dart';
import 'driver_notification_page.dart';
import 'driver_receipt_page.dart';
import 'driver_self_fueling_page.dart';
import 'driver_task_detail_page.dart';
import 'driver_task_list_page.dart';

/// Beranda Driver.
///
/// Susunannya mengikuti alur kerja Driver: sapaan dan lonceng notifikasi di
/// atas, status hari ini, dua kartu jumlah tugas, lalu penugasan terbaru dan
/// tugas aktif.
class DriverHomePage extends StatefulWidget {
  const DriverHomePage({super.key});

  @override
  State<DriverHomePage> createState() => _DriverHomePageState();
}

class _DriverHomePageState extends State<DriverHomePage> {
  bool _sudahMuat = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _muat(paksa: true));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_sudahMuat) {
      return;
    }
    _sudahMuat = true;
    _muat();
  }

  void _muat({bool paksa = false}) {
    final identity = driverIdentity(context);
    DriverTaskStateScope.maybeOf(context)?.load(
      kdDriver: identity.kdDriver,
      kdUser: identity.kdUser,
      nama: identity.nama,
      noTelp: identity.noTelp,
      paksa: paksa,
    );
    _muatNotifikasi(identity.kdUser);
  }

  Future<void> _muatNotifikasi(String? kdUser) async {
    if (kdUser == null || kdUser.isEmpty) {
      return;
    }
    final notifState = NotificationStateScope.maybeOf(context);
    final res = await ApiNotificationService.serviceFor(
      kdUser,
    ).loadNotifications();
    if (!res.isError && mounted) {
      notifState?.replaceAll(res.data ?? const []);
    }
  }

  Future<void> _refresh() async {
    final identity = driverIdentity(context);
    await Future.wait([
      DriverTaskStateScope.of(context).load(
        kdDriver: identity.kdDriver,
        kdUser: identity.kdUser,
        nama: identity.nama,
        noTelp: identity.noTelp,
        paksa: true,
      ),
      _muatNotifikasi(identity.kdUser),
    ]);
  }

  void _keNotifikasi() {
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => const DriverNotificationPage(),
          ),
        )
        .then((_) {
          if (mounted) {
            _muatNotifikasi(driverIdentity(context).kdUser);
          }
        });
  }

  void _bukaDetail(DriverTask task) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => DriverTaskDetailPage(task: task)),
    );
  }

  /// Membuka daftar seluruh penugasan yang masih aktif.
  void _bukaSemua() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const DriverTaskListPage()));
  }

  @override
  Widget build(BuildContext context) {
    final AuthState? auth = AuthStateScope.maybeOf(context);
    final NotificationState? notif = NotificationStateScope.maybeOf(context);
    final DriverTaskState state = DriverTaskStateScope.of(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Color(0xFF0B75D1),
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: _refresh,
            color: AppColors.primary,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageHorizontal,
                AppSpacing.lg,
                AppSpacing.pageHorizontal,
                AppSpacing.pageBottom,
              ),
              children: <Widget>[
                _Sapaan(
                  nama: auth?.user?.name ?? 'Driver',
                  avatarUrl: auth?.user?.avatarUrl ?? '',
                  avatarAsset:
                      auth?.user?.avatarAsset ?? 'assets/img/profil.jpg',
                  belumDibaca: notif?.unreadCount ?? 0,
                  onNotifikasi: _keNotifikasi,
                ),
                const SizedBox(height: AppSpacing.xl),
                _StatusHariIni(),
                const SizedBox(height: AppSpacing.xl),
                _KartuAksiBbmMandiri(
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const DriverSelfFuelingPage(),
                      ),
                    );
                  },
                ),
                const SizedBox(height: AppSpacing.xl),
                Row(
                  children: <Widget>[
                    DriverStatCard(
                      judul: 'Pengajuan Baru',
                      nilai: '${state.jumlahPengajuanBaru}',
                      ikon: Icons.inbox_rounded,
                    ),
                    const SizedBox(width: AppSpacing.md),
                    DriverStatCard(
                      judul: 'Tugas Aktif',
                      nilai: '${state.jumlahTugasAktif}',
                      ikon: Icons.assignment_rounded,
                      warna: const Color(0xFF14803C),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xxl),
                _SectionHeader(
                  judul: 'Pengajuan Terbaru',
                  jumlah: state.jumlahPengajuanBaru,
                  onLihatSemua: _bukaSemua,
                ),
                const SizedBox(height: AppSpacing.md),
                _DaftarPenugasan(
                  state: state,
                  daftar: state.penugasanBaru,
                  onTap: _bukaDetail,
                  kosongTitle: 'Belum Ada Penugasan Baru',
                  kosongDeskripsi:
                      'Pengajuan baru akan muncul di sini setelah Admin menugaskan Anda.',
                  isPengajuanBaru: true,
                ),
                const SizedBox(height: AppSpacing.xxl),
                _SectionHeader(
                  judul: 'Pengajuan Aktif',
                  badgeColor: const Color(0xFF14803C),
                  jumlah: state.jumlahTugasAktif,
                  onLihatSemua: _bukaSemua,
                ),
                const SizedBox(height: AppSpacing.md),
                _DaftarPenugasan(
                  state: state,
                  daftar: state.tugasAktif,
                  onTap: _bukaDetail,
                  kosongTitle: 'Belum Ada Pengajuan Aktif',
                  kosongDeskripsi:
                      'Perjalanan yang sedang berjalan atau siap dijalankan akan muncul di sini.',
                  isPengajuanBaru: false,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Header bagian dengan judul bergaris aksen dan tautan "Lihat Semua".
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.judul,
    required this.jumlah,
    this.onLihatSemua,
    this.badgeColor = AppColors.primary,
  });

  final String judul;
  final int jumlah;
  final VoidCallback? onLihatSemua;
  final Color badgeColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            color: badgeColor,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            judul,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textStrong,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (jumlah > 0) ...<Widget>[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Text(
              '$jumlah',
              style: TextStyle(
                color: badgeColor,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
        if (onLihatSemua != null) ...<Widget>[
          const Spacer(),
          TextButton(
            onPressed: onLihatSemua,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.primary,
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text('Lihat Semua'),
                SizedBox(width: 2),
                Icon(Icons.chevron_right_rounded, size: 16),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Sapaan, avatar, dan lonceng notifikasi.
class _Sapaan extends StatelessWidget {
  const _Sapaan({
    required this.nama,
    this.avatarUrl = '',
    this.avatarAsset = 'assets/img/profil.jpg',
    required this.belumDibaca,
    required this.onNotifikasi,
  });

  final String nama;
  final String avatarUrl;
  final String avatarAsset;
  final int belumDibaca;
  final VoidCallback onNotifikasi;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: const Color(0xFFE4F0FF),
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xFF0B75D1), width: 1.5),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Color(0x10000000),
                blurRadius: 4,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: ClipOval(
            child: avatarUrl.isNotEmpty
                ? Image.network(
                    avatarUrl,
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.high,
                    errorBuilder: (context, _, _) => _defaultAvatar(),
                  )
                : _defaultAvatar(),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Halo, $nama',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textStrong,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Row(
                children: <Widget>[
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: Color(0xFF16A34A),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  const Text(
                    'Driver Operasional',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        NotificationBell(unreadCount: belumDibaca, onTap: onNotifikasi),
      ],
    );
  }

  Widget _defaultAvatar() {
    return Image.asset(
      avatarAsset,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.high,
      errorBuilder: (context, _, _) => Container(
        color: const Color(0xFFE4F0FF),
        alignment: Alignment.center,
        child: Text(
          nama.isEmpty ? 'D' : nama.substring(0, 1).toUpperCase(),
          style: const TextStyle(
            color: AppColors.primary,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

/// Kartu "Status Hari Ini" berisi tanggal dan status aktif.
class _StatusHariIni extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    const List<String> hari = <String>[
      'Senin',
      'Selasa',
      'Rabu',
      'Kamis',
      'Jumat',
      'Sabtu',
      'Minggu',
    ];
    const List<String> bulan = <String>[
      'Januari',
      'Februari',
      'Maret',
      'April',
      'Mei',
      'Juni',
      'Juli',
      'Agustus',
      'September',
      'Oktober',
      'November',
      'Desember',
    ];

    final DateTime now = DateTime.now();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: AppShadows.card,
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.calendar_today_rounded,
              size: 18,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'Status Hari Ini',
                  style: TextStyle(
                    color: AppColors.textStrong,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${hari[now.weekday - 1]}, ${now.day} ${bulan[now.month - 1]} ${now.year}',
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFDCFCE7),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFBBF7D0)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  Icons.check_circle_rounded,
                  size: 12,
                  color: Color(0xFF16A34A),
                ),
                SizedBox(width: 4),
                Text(
                  'Siap Bertugas',
                  style: TextStyle(
                    color: Color(0xFF15803D),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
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

/// Kartu status kosong (clean compact empty view).
class _KartuKosong extends StatelessWidget {
  const _KartuKosong({
    required this.title,
    required this.description,
    required this.icon,
  });

  final String title;
  final String description;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        children: <Widget>[
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(
              color: Color(0xFFF1F5F9),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 22, color: const Color(0xFF94A3B8)),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: const TextStyle(
              color: AppColors.textStrong,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            description,
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 11.5,
              height: 1.3,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// Daftar penugasan di dalam kartu.
class _DaftarPenugasan extends StatelessWidget {
  const _DaftarPenugasan({
    required this.state,
    required this.daftar,
    required this.onTap,
    required this.kosongTitle,
    required this.kosongDeskripsi,
    required this.isPengajuanBaru,
  });

  final DriverTaskState state;
  final List<DriverTask> daftar;
  final void Function(DriverTask) onTap;
  final String kosongTitle;
  final String kosongDeskripsi;
  final bool isPengajuanBaru;

  @override
  Widget build(BuildContext context) {
    if (state.isLoading && !state.isLoaded) {
      return const LoadingStateView();
    }

    if (state.akunBelumTerhubung) {
      return const _KartuKosong(
        title: 'Akun Belum Terhubung',
        description:
            'Akun Driver ini belum terhubung ke data driver, jadi penugasan '
            'belum bisa ditampilkan. Hubungi Admin untuk memperbarui akun.',
        icon: Icons.link_off_rounded,
      );
    }

    if (state.error != null) {
      return ErrorStateView(
        message: state.error!,
        onRetry: () => _muatUlang(context),
      );
    }

    if (daftar.isEmpty) {
      return _KartuKosong(
        title: kosongTitle,
        description: kosongDeskripsi,
        icon: isPengajuanBaru
            ? Icons.inbox_outlined
            : Icons.assignment_outlined,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final DriverTask task in daftar)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: _KartuPenugasan(
              task: task,
              stage: state.stageOf(task),
              request: state.requestOf(task.kdPeminjaman),
              onTap: () => onTap(task),
              isPengajuanBaru: isPengajuanBaru,
            ),
          ),
      ],
    );
  }

  void _muatUlang(BuildContext context) {
    state.load(
      kdDriver: driverIdentity(context).kdDriver,
      kdUser: driverIdentity(context).kdUser,
      nama: driverIdentity(context).nama,
      noTelp: driverIdentity(context).noTelp,
      paksa: true,
    );
  }
}

/// Kartu satu penugasan di Beranda.
class _KartuPenugasan extends StatelessWidget {
  const _KartuPenugasan({
    required this.task,
    required this.stage,
    this.request,
    required this.onTap,
    required this.isPengajuanBaru,
  });

  final DriverTask task;
  final DriverTaskStage stage;
  final FillingRequest? request;
  final VoidCallback onTap;
  final bool isPengajuanBaru;

  String _formatJadwal(DriverTask t) {
    final tglMulai = t.tanggalMulai.isNotEmpty ? t.tanggalMulai : t.startDate;
    final jamMulai = t.jamMulai.isNotEmpty ? t.jamMulai : t.startTime;
    final tglSelesai = t.tanggalSelesai.isNotEmpty
        ? t.tanggalSelesai
        : t.returnDate;
    final jamSelesai = t.jamSelesai.isNotEmpty ? t.jamSelesai : t.returnTime;

    if (jamMulai.isNotEmpty) {
      if (jamSelesai.isNotEmpty && tglMulai == tglSelesai) {
        return '$tglMulai, $jamMulai - $jamSelesai';
      }
      return '$tglMulai, $jamMulai';
    }
    return tglMulai;
  }

  String _formatPeminjam(DriverTask t) {
    final nama = t.namaPeminjam.isNotEmpty ? t.namaPeminjam : t.borrowerName;
    final telp = t.telpPeminjam.isNotEmpty ? t.telpPeminjam : t.borrowerPhone;
    if (telp.isNotEmpty) {
      return '$nama ($telp)';
    }
    return nama;
  }

  String _formatKendaraan(DriverTask t) {
    final namaK = t.namaKendaraan.isNotEmpty ? t.namaKendaraan : t.vehicleName;
    final platK = t.plat.isNotEmpty ? t.plat : t.plateNumber;
    if (platK.isNotEmpty) {
      return '$namaK • $platK';
    }
    return namaK;
  }

  @override
  Widget build(BuildContext context) {
    final lokasiJemput = task.lokasiJemput.trim().isNotEmpty
        ? task.lokasiJemput.trim()
        : 'Kantor PLN UP3 Magelang';
    final tujuan = task.tujuan.trim().isNotEmpty
        ? task.tujuan.trim()
        : 'Tujuan belum ditentukan';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: AppShadows.card,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // Header: Kode peminjaman & Badge tahap
                Row(
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFDBEAFE)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Icon(
                            Icons.tag_rounded,
                            size: 13,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            task.kdPeminjaman,
                            style: const TextStyle(
                              color: AppColors.primary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    DriverStageBadge(stage: stage),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: Color(0xFFF1F5F9),
                ),
                const SizedBox(height: 12),

                // Rute visualizer: Jemput -> Tujuan
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFF1F5F9)),
                  ),
                  child: Column(
                    children: <Widget>[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          const Padding(
                            padding: EdgeInsets.only(top: 2),
                            child: Icon(
                              Icons.radio_button_checked_rounded,
                              size: 14,
                              color: Color(0xFF16A34A),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                const Text(
                                  'Titik Jemput',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: AppColors.textSubtle,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                Text(
                                  lokasiJemput,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textStrong,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            width: 2,
                            height: 10,
                            color: const Color(0xFFCBD5E1),
                          ),
                        ),
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          const Padding(
                            padding: EdgeInsets.only(top: 2),
                            child: Icon(
                              Icons.location_on_rounded,
                              size: 14,
                              color: Color(0xFFEA580C),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                const Text(
                                  'Tujuan',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: AppColors.textSubtle,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                Text(
                                  tujuan,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textStrong,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Detail baris: Waktu, Peminjam, Kendaraan, Keperluan
                _InfoBaris(
                  ikon: Icons.access_time_rounded,
                  label: 'Jadwal',
                  nilai: _formatJadwal(task),
                ),
                const SizedBox(height: 8),
                _InfoBaris(
                  ikon: Icons.person_outline_rounded,
                  label: 'Peminjam',
                  nilai: _formatPeminjam(task),
                ),
                const SizedBox(height: 8),
                _InfoBaris(
                  ikon: Icons.directions_car_outlined,
                  label: 'Kendaraan',
                  nilai: _formatKendaraan(task),
                ),
                if (task.keperluan.trim().isNotEmpty) ...<Widget>[
                  const SizedBox(height: 8),
                  _InfoBaris(
                    ikon: Icons.assignment_outlined,
                    label: 'Keperluan',
                    nilai: task.keperluan.trim(),
                  ),
                ],

                const SizedBox(height: 14),
                // Tombol aksi
                _buildTombolAksi(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTombolAksi(BuildContext context) {
    if (isPengajuanBaru) {
      return Row(
        children: <Widget>[
          OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(80, 38),
              side: const BorderSide(color: Color(0xFFCBD5E1)),
              foregroundColor: AppColors.textStrong,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: const Text('Detail'),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ElevatedButton.icon(
              onPressed: onTap,
              icon: const Icon(Icons.check_circle_outline_rounded, size: 16),
              label: const Text('Terima Pengajuan'),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(0, 38),
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                textStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      );
    }

    // Untuk Tugas Aktif / Pengajuan Aktif
    switch (stage) {
      case DriverTaskStage.sedangBerjalan:
        return Row(
          children: <Widget>[
            OutlinedButton(
              onPressed: onTap,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(90, 38),
                side: const BorderSide(color: Color(0xFFCBD5E1)),
                foregroundColor: AppColors.textStrong,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: const Text('Pantau Rute'),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: onTap,
                icon: const Icon(Icons.flag_rounded, size: 16),
                label: const Text('Selesaikan Perjalanan'),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(0, 38),
                  backgroundColor: const Color(0xFFEA580C),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        );
      case DriverTaskStage.siapBerangkat:
      case DriverTaskStage.perluPengisian:
        final bool perluStruk =
            request != null && request!.disetujui && !request!.punyaFotoStruk;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (perluStruk)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFE3F5EA),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFBBE6CB)),
                ),
                child: const Row(
                  children: <Widget>[
                    Icon(
                      Icons.check_circle_rounded,
                      size: 14,
                      color: Color(0xFF14803C),
                    ),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Pengajuan pengisian disetujui Admin. Silakan masukkan bukti struk pembelian.',
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xFF166534),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Row(
              children: <Widget>[
                OutlinedButton(
                  onPressed: onTap,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(80, 38),
                    side: const BorderSide(color: Color(0xFFCBD5E1)),
                    foregroundColor: AppColors.textStrong,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: const Text('Detail'),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: perluStruk
                        ? () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => DriverReceiptPage(
                                task: task,
                                request: request,
                              ),
                            ),
                          )
                        : onTap,
                    icon: Icon(
                      perluStruk
                          ? Icons.receipt_long_rounded
                          : Icons.play_arrow_rounded,
                      size: 18,
                    ),
                    label: Text(
                      perluStruk ? 'Masukkan Bukti Struk' : 'Mulai Perjalanan',
                    ),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(0, 38),
                      backgroundColor: perluStruk
                          ? AppColors.primary
                          : const Color(0xFF16A34A),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      case DriverTaskStage.menungguPersetujuanPengisian:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: const Row(
                children: <Widget>[
                  Icon(
                    Icons.hourglass_top_rounded,
                    size: 14,
                    color: Color(0xFFB45309),
                  ),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Pengajuan BBM sedang menunggu persetujuan Admin',
                      style: TextStyle(
                        fontSize: 11,
                        color: Color(0xFF92400E),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ElevatedButton.icon(
              onPressed: onTap,
              icon: const Icon(Icons.visibility_outlined, size: 16),
              label: const Text('Lihat Status Pengajuan'),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(0, 38),
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                textStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      default:
        return SizedBox(
          height: 38,
          child: ElevatedButton(
            onPressed: onTap,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              textStyle: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: const Text('Lihat Detail Penugasan'),
          ),
        );
    }
  }
}

/// Baris detail info (ikon, label, titik dua, dan teks nilai).
class _InfoBaris extends StatelessWidget {
  const _InfoBaris({
    required this.ikon,
    required this.label,
    required this.nilai,
  });

  final IconData ikon;
  final String label;
  final String nilai;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(ikon, size: 14, color: AppColors.textSubtle),
        const SizedBox(width: 6),
        SizedBox(
          width: 76,
          child: Text(
            label,
            style: const TextStyle(color: AppColors.textSubtle, fontSize: 11.5),
          ),
        ),
        const Text(
          ': ',
          style: TextStyle(color: AppColors.textSubtle, fontSize: 11.5),
        ),
        Expanded(
          child: Text(
            nilai,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textStrong,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

/// Kartu aksi cepat "Pengisian Energi Mandiri" di Beranda Driver.
class _KartuAksiBbmMandiri extends StatelessWidget {
  const _KartuAksiBbmMandiri({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(AppRadius.large),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.large),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xl,
            vertical: AppSpacing.lg,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.large),
            border: Border.all(color: const Color(0xFFBFDBFE)),
            gradient: const LinearGradient(
              colors: <Color>[Color(0xFFF0F7FF), Colors.white],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: AppShadows.card,
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.bolt_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Pengisian Energi Mandiri',
                      style: TextStyle(
                        color: AppColors.textStrong,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Isi BBM / daya listrik kendaraan dinas tanpa menunggu penugasan Admin',
                      style: TextStyle(
                        color: AppColors.textSubtle,
                        fontSize: 8.5,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.all(5),
                decoration: const BoxDecoration(
                  color: Color(0xFFE4F0FF),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 11,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
