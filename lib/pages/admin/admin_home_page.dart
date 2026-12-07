import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/admin_dashboard_data.dart';
import '../../models/admin_dashboard.dart';
import '../../models/admin_profile.dart';
import '../../models/fueling_request.dart';
import '../../models/vehicle.dart';
import '../../state/admin_auth_state.dart';
import '../../state/admin_dashboard_state.dart';
import '../../state/admin_filling_state.dart';
import '../../state/admin_loan_state.dart';
import '../../utils/api_config.dart';
import '../../utils/constants.dart';
import 'admin_fuel_approval_page.dart';
import 'admin_loan_list_page.dart';
import 'admin_navigation.dart';

/// Beranda Admin: sapaan, tombol web panel modin, dan dashboard statistik.
class AdminHomePage extends StatefulWidget {
  const AdminHomePage({
    super.key,
    this.profile = dummyAdminProfile,
    this.stats,
    this.loans,
  });

  final AdminProfile profile;

  /// Diberikan langsung untuk menguji tampilan tanpa server.
  final List<AdminStat>? stats;
  final List<AdminLoan>? loans;

  @override
  State<AdminHomePage> createState() => _AdminHomePageState();
}

class _AdminHomePageState extends State<AdminHomePage> {
  @override
  void initState() {
    super.initState();
    // Muat ulang data statistik, pengajuan peminjaman, dan pengisian dari server setiap kali beranda Admin dibuka.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        AdminDashboardStateScope.maybeOf(context)?.load();
        AdminFillingStateScope.maybeOf(context)?.load(paksa: true);
        AdminLoanStateScope.maybeOf(context)?.load();
        AdminLoanStateScope.maybeOf(context)?.loadDrivers();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final adminAuth = AdminAuthStateScope.maybeOf(context);
    final AdminProfile profile = adminAuth?.profile ?? widget.profile;
    final dashboard = AdminDashboardStateScope.maybeOf(context);
    final fillingState = AdminFillingStateScope.maybeOf(context);

    // Ambil daftar stat dari widget jika di-pass, atau dari dashboard
    final statsFromDashboard = dashboard?.stats;
    List<AdminStat> daftarStat = widget.stats ??
        ((statsFromDashboard != null && statsFromDashboard.isNotEmpty)
            ? statsFromDashboard
            : dummyAdminStats);

    // Jika ada fillingState, pastikan jumlah 'Pengajuan BBM' dan 'Pengajuan Daya' sesuai dengan jumlah pengajuan menunggu
    if (widget.stats == null && fillingState != null && fillingState.isLoaded && daftarStat.isNotEmpty) {
      final jumlahBbm = fillingState.menunggu.where((r) => r.isBbm).length;
      final jumlahDaya = fillingState.menunggu.where((r) => r.isListrik).length;
      daftarStat = daftarStat.map((s) {
        if (s.title == 'Pengajuan BBM') {
          return AdminStat(
            icon: Icons.local_gas_station_rounded,
            title: 'Pengajuan BBM',
            value: jumlahBbm,
            caption: 'Dari driver',
            tint: AdminStatTint.merah,
          );
        }
        if (s.title == 'Pengajuan Daya') {
          return AdminStat(
            icon: Icons.bolt_rounded,
            title: 'Pengajuan Daya',
            value: jumlahDaya,
            caption: 'Kendaraan listrik',
            tint: AdminStatTint.kuning,
          );
        }
        return s;
      }).toList();
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.white,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          bottom: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 360;
              final horizontalPadding = compact ? 12.0 : 16.0;

              return RefreshIndicator(
                onRefresh: () async {
                  final db = AdminDashboardStateScope.maybeOf(context);
                  final fs = AdminFillingStateScope.maybeOf(context);
                  final ls = AdminLoanStateScope.maybeOf(context);
                  await Future.wait([
                    if (db != null) db.load(),
                    if (fs != null) fs.load(paksa: true),
                    if (ls != null) ls.load(),
                  ]);
                },
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    4,
                    horizontalPadding,
                    AppSpacing.pageBottom,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _AdminHeader(profile: profile, compact: compact),
                      const SizedBox(height: 14),
                      Text(
                        'Halo, ${profile.name}',
                        style: const TextStyle(
                          color: Color(0xFF20252B),
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Kelola semua peminjaman kendaraan di sini',
                        style: TextStyle(color: Color(0xFF77818B), fontSize: 9),
                      ),
                      const SizedBox(height: 10),
                      InkWell(
                        onTap: () async {
                          final uri = Uri.parse(ApiConfig.adminPanelUrl);
                          try {
                            await launchUrl(
                              uri,
                              mode: LaunchMode.externalApplication,
                              webOnlyWindowName: '_blank',
                            );
                          } catch (_) {
                            await launchUrl(uri);
                          }
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0F7FF),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFCCE4FF)),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.language, size: 16, color: Color(0xFF0B75D1)),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Buka Web Panel Modin (Perizinan & Kelola Kendaraan)',
                                  style: TextStyle(
                                    color: Color(0xFF0B75D1),
                                    fontSize: 9,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Icon(Icons.open_in_new, size: 14, color: Color(0xFF0B75D1)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      _StatsGrid(stats: daftarStat, compact: compact),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _AdminHeader extends StatelessWidget {
  const _AdminHeader({required this.profile, required this.compact});

  final AdminProfile profile;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 38,
      child: Row(
        children: [
          _ProfileEntry(
            initial: profile.initial,
            avatarUrl: profile.avatarUrl,
            avatarAsset: profile.avatarAsset,
            name: profile.name,
            onTap: () =>
                openAdminTab(context, index: AdminShellPage.indexProfil),
          ),
          const Spacer(),
          _HeaderIcon(
            icon: Icons.notifications_none,
            tooltip: 'Notifikasi',
            onPressed: () =>
                openAdminTab(context, index: AdminShellPage.indexNotifikasi),
          ),
          SizedBox(width: compact ? 2 : 4),
          _HeaderIcon(
            icon: Icons.person_outline,
            tooltip: 'Profil',
            onPressed: () =>
                openAdminTab(context, index: AdminShellPage.indexProfil),
          ),
        ],
      ),
    );
  }
}

class _ProfileEntry extends StatelessWidget {
  const _ProfileEntry({
    required this.initial,
    this.avatarUrl = '',
    this.avatarAsset = 'assets/img/profil.jpg',
    required this.name,
    required this.onTap,
  });

  final String initial;
  final String avatarUrl;
  final String avatarAsset;
  final String name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: const ValueKey('admin_header_profile_entry'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _MiniAvatar(
                initial: initial,
                avatarUrl: avatarUrl,
                avatarAsset: avatarAsset,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF3E464E),
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const Icon(
                Icons.chevron_right,
                size: 16,
                color: Color(0xFF9AA3AB),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderIcon extends StatelessWidget {
  const _HeaderIcon({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 30,
      height: 30,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Tooltip(
            message: tooltip,
            child: Icon(icon, size: 20, color: const Color(0xFF3E464E)),
          ),
        ),
      ),
    );
  }
}

class _MiniAvatar extends StatelessWidget {
  const _MiniAvatar({
    required this.initial,
    this.avatarUrl = '',
    this.avatarAsset = 'assets/img/profil.jpg',
  });

  final String initial;
  final String avatarUrl;
  final String avatarAsset;

  @override
  Widget build(BuildContext context) {
    if (avatarUrl.isNotEmpty) {
      return SizedBox(
        width: 26,
        height: 26,
        child: ClipOval(
          child: Image.network(
            avatarUrl,
            fit: BoxFit.cover,
            filterQuality: FilterQuality.high,
            errorBuilder: (context, _, _) => _inisialWidget(),
          ),
        ),
      );
    }
    return _inisialWidget();
  }

  Widget _inisialWidget() {
    return SizedBox(
      width: 26,
      height: 26,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.primary,
          shape: BoxShape.circle,
        ),
        child: Center(
          child: Text(
            initial,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

/// Grid 2x2 kartu statistik.
class _StatsGrid extends StatelessWidget {
  const _StatsGrid({required this.stats, required this.compact});

  final List<AdminStat> stats;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var row = 0; row * 2 < stats.length; row++) ...[
          if (row > 0) const SizedBox(height: 8),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _StatCard(stats: stats[row * 2], compact: compact),
                ),
                SizedBox(width: compact ? 6 : 8),
                if (row * 2 + 1 < stats.length)
                  Expanded(
                    child: _StatCard(
                      stats: stats[row * 2 + 1],
                      compact: compact,
                    ),
                  )
                else
                  const SizedBox.shrink(),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.stats, required this.compact});

  final AdminStat stats;
  final bool compact;

  void _onTap(BuildContext context) {
    if (stats.title == 'Peminjaman Mobil') {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const AdminLoanListPage(
            vehicleType: VehicleType.mobil,
          ),
        ),
      );
    } else if (stats.title == 'Peminjaman Motor') {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const AdminLoanListPage(
            vehicleType: VehicleType.motor,
          ),
        ),
      );
    } else if (stats.title == 'Pengajuan BBM') {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const AdminFuelApprovalPage(
            initialEnergy: EnergyKind.bbm,
          ),
        ),
      );
    } else if (stats.title == 'Pengajuan Daya') {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const AdminFuelApprovalPage(
            initialEnergy: EnergyKind.listrik,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final card = Container(
      padding: EdgeInsets.all(compact ? 8 : 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.borderSoft),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: compact ? 30 : 34,
            height: compact ? 30 : 34,
            decoration: BoxDecoration(
              color: stats.tint.background,
              shape: BoxShape.circle,
            ),
            child: Icon(
              stats.icon,
              size: compact ? 16 : 18,
              color: stats.tint.foreground,
            ),
          ),
          SizedBox(width: compact ? 7 : 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  stats.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: const Color(0xFF20252B),
                    fontSize: compact ? 8.5 : 9,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${stats.value}',
                  style: TextStyle(
                    color: stats.tint.foreground,
                    fontSize: compact ? 15 : 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  stats.caption,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF77818B),
                    fontSize: 7.5,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: () => _onTap(context),
        borderRadius: BorderRadius.circular(10),
        child: card,
      ),
    );
  }
}
