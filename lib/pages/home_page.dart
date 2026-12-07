import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/recent_activity.dart';
import '../models/user_profile.dart';
import '../models/vehicle.dart';
import '../services/api_recent_activity_service.dart';
import '../state/auth_state.dart';
import '../services/api_notification_service.dart';
import '../state/loan_state.dart';
import '../state/notification_state.dart';
import '../utils/activity_navigation.dart';
import '../widgets/activity_status_badge.dart';
import 'loan_application_page.dart';
import 'queue_page.dart';
import 'history_page.dart';
import 'recent_activity_page.dart';
import 'submission_status_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  /// Service aktivitas; dipakai bersama oleh section ringkas.
  RecentActivityService? _aktivitasService;

  Future<DataResult<List<RecentActivity>>>? _aktivitasFuture;

  /// Berapa baris aktivitas yang terakhir diminta ke server.
  ///
  /// Disimpan supaya permintaan tidak berulang: jumlah ini dihitung ulang
  /// setiap frame dari tinggi layar, dan hanya berbeda bila angkanya benar
  /// berubah (mis. perangkat diputar atau ukuran jendela berubah).
  int _jumlahDiminta = 0;

  /// True setelah permintaan pertama benar-benar dikirim.
  bool _sudahMuat = false;

  /// True saat halaman ini terlihat di Navigator mana pun.
  ///
  /// Dipakai untuk memuat ulang aktivitas ketika pengguna kembali ke
  /// Beranda, supaya status terbaru dari server langsung terlihat.
  bool _sedangTerlihat = false;

  @override
  void initState() {
    super.initState();
    // Ringkasan statistik diambil setelah frame pertama supaya `context`
    // sudah aman dipakai untuk membaca user yang sedang login.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final loanState = LoanStateScope.of(context);
      final notifState = NotificationStateScope.maybeOf(context);
      final String kdUser = AuthStateScope.maybeOf(context)?.kdUser ?? '';

      // Reset state jika berganti user atau belum cocok dengan user login saat ini
      if (loanState.kdUserTersimpan != null && loanState.kdUserTersimpan != kdUser) {
        loanState.reset();
      }

      loanState.loadSummary(kdUser: kdUser);
      loanState.loadHistoryCount(kdUser: kdUser);
      loanState.loadActiveLoan(kdUser: kdUser);

      if (kdUser.isNotEmpty) {
        ApiNotificationService.serviceFor(kdUser).loadNotifications().then((res) {
          if (!res.isError && mounted) {
            notifState?.replaceAll(res.data ?? const []);
          }
        });
      } else {
        notifState?.replaceAll(const []);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final bool terlihat = ModalRoute.of(context)?.isCurrent ?? false;
    if (terlihat && !_sedangTerlihat) {
      final bool muatUlang =
          _sudahMuat ||
          LoanStateScope.of(context).historyCount > 0 ||
          LoanStateScope.of(context).activeSubmissions > 0;
      if (muatUlang) {
        // Beranda di dalam IndexedStack jadi `initState`-nya hanya jalan
        // sekali. Tanpa muat ulang di sini, angka "Menunggu Persetujuan"
        // masih yang lama setelah pengajuan dikirim atau setelah Admin
        // menyetujuinya lewat aplikasi admin.
        final LoanState loanState = LoanStateScope.of(context);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            final String kdUser = AuthStateScope.maybeOf(context)?.kdUser ?? '';
            unawaited(
              loanState.refreshRingkasan(
                kdUser: kdUser,
              ),
            );
            unawaited(
              loanState.loadActiveLoan(
                kdUser: kdUser,
              ),
            );
          }
        });
      }
    }

    // Aktivitas dimuat ulang setiap kali Beranda terlihat kembali, misalnya
    // setelah pengguna menyelesaikan perjalanan di halaman lain.
    if (terlihat && !_sedangTerlihat && _sudahMuat) {
      final int jumlah = _jumlahDiminta;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _mintaAktivitas(jumlah);
        }
      });
    }

    _sedangTerlihat = terlihat;
  }

  /// Mengambil aktivitas terbaru untuk section ringkas di Beranda.
  ///
  /// [jumlah] dihitung dari ruang layar yang tersedia (lihat
  /// [RecentActivityService.jumlahUntukBeranda]), jadi tidak ada lagi batas
  /// tetap dua baris. Data diambil dari server yang sedang dipakai aplikasi,
  /// sehingga isinya sama dengan isi database.
  Future<void> _mintaAktivitas(int jumlah) {
    if (!mounted) {
      return Future<void>.value();
    }

    final String? userKd = AuthStateScope.maybeOf(context)?.kdUser;
    _aktivitasService = ApiRecentActivityService.create(userKd);

    setState(() {
      _sudahMuat = true;
      _jumlahDiminta = jumlah;
      _aktivitasFuture = _aktivitasService!.loadLatest(max: jumlah);
    });

    return Future<void>.value();
  }

  @override
  Widget build(BuildContext context) {
    final loanState = LoanStateScope.of(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.white,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        body: SafeArea(
          bottom: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 360;
              final horizontalPadding = compact ? 12.0 : 16.0;

              // Jumlah baris mengikuti ruang layar yang benar-benar tersedia.
              // Perubahan jumlah hanya terjadi saat perangkat diputar atau
              // ukuran jendela berubah, jadi permintaan ulang pun jarang.
              final int jumlah = RecentActivityService.jumlahUntukBeranda(
                tinggiLayar: constraints.maxHeight,
                compact: compact,
              );
              if (_aktivitasFuture == null || jumlah != _jumlahDiminta) {
                _jumlahDiminta = jumlah;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) {
                    _mintaAktivitas(jumlah);
                  }
                });
              }

              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  8,
                  horizontalPadding,
                  18,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _HomeHeader(compact: compact),
                    const SizedBox(height: 14),
                    _VehicleBanner(compact: compact),
                    const SizedBox(height: 16),
                    const _SectionTitle('Ringkasan Kendaraan'),
                    const SizedBox(height: 8),
                    _VehicleSummary(compact: compact),
                    const SizedBox(height: 16),
                    const _SectionTitle('Aktivitas Saya'),
                    const SizedBox(height: 8),
                    _MyActivity(
                      compact: compact,
                      stats: _HomeStats(
                        // Angka diambil dari `dashboard.php`
                        // (`pengajuan.menunggu_persetujuan`), jadi sama
                        // dengan jumlah baris status `P` di `dt_peminjaman`
                        // yang ditampilkan di halaman Pengajuan Aktif.
                        activeSubmissions: loanState.pendingApprovals,
                        // Peminjaman yang sudah disetujui atasan, yaitu isi
                        // halaman Perjalanan Aktif.
                        activeTrips: loanState.approvedTrips,
                        historyCount: loanState.historyCount,
                      ),
                      onSubmissionTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const SubmissionStatusPage(),
                          ),
                        );
                      },
                      onActiveTripTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            // Ke Antrean Saya, supaya alur perjalanan terlihat
                            // lengkap dari Disetujui sampai Selesai.
                            //
                            // `hanyaDisetujui` membuat halaman ini tidak
                            // menampilkan pengajuan yang belum disetujui:
                            // kalau belum ada, yang tampil empty state
                            // "Belum Ada Perjalanan Aktif".
                            builder: (_) =>
                                const QueuePage(hanyaDisetujui: true),
                          ),
                        );
                      },
                      onHistoryTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => HistoryPage(
                              kdUser: AuthStateScope.maybeOf(context)?.kdUser,
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    _LatestActivityHeader(
                      onViewAll: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const RecentActivityPage(),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    // Aktivitas terbaru diambil dari server, bukan data dummy,
                    // sebanyak yang muat di layar. Semuanya dirender dalam
                    // kolom yang sama dengan bagian atas halaman, jadi daftar
                    // ikut ter-scroll bersama Beranda.
                    _LatestActivityList(
                      future: _aktivitasFuture,
                      onRetry: () => _mintaAktivitas(_jumlahDiminta),
                      // Ketukan membuka detail aktivitas yang dipilih,
                      // memakai kode aktivitas baris itu sebagai parameter
                      // halaman tujuan — bukan daftar riwayat.
                      onTapItem: (item) => openActivityDetail(context, item),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final auth = AuthStateScope.maybeOf(context);
    final UserProfile user = auth?.user ?? dummyUserProfile;
    final String nama = user.name.trim().isNotEmpty ? user.name.trim() : 'User';
    final String status =
        user.status.trim().isNotEmpty ? user.status.trim() : 'Pegawai';
    final String unit = user.unit.trim();
    final String sub = unit.isNotEmpty ? '$status - $unit' : status;
    final String foto = user.avatarUrl;

    return Row(
      children: [
        Container(
          width: compact ? 34 : 38,
          height: compact ? 34 : 38,
          decoration: BoxDecoration(
            color: const Color(0xFFE4F0FF),
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xFF0B75D1)),
          ),
          child: ClipOval(
            child: foto.isNotEmpty
                ? Image.network(
                    foto,
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.high,
                    errorBuilder: (context, _, _) => Image.asset(
                      user.avatarAsset,
                      fit: BoxFit.cover,
                      filterQuality: FilterQuality.high,
                      errorBuilder: (context, _, _) => _inisialText(nama),
                    ),
                  )
                : Image.asset(
                    user.avatarAsset,
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.high,
                    errorBuilder: (context, _, _) => _inisialText(nama),
                  ),
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Halo, $nama',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF20252B),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Color(0xFF77818B), fontSize: 8),
              ),
            ],
          ),
        ),
        // Ikon lonceng notifikasi sengaja tidak dipasang; notifikasi tetap
        // bisa dibuka lewat tab Notifikasi di navbar bawah.
      ],
    );
  }

  Widget _inisialText(String nama) {
    return Container(
      color: const Color(0xFFE4F0FF),
      alignment: Alignment.center,
      child: Text(
        nama.isEmpty ? 'U' : nama.substring(0, 1).toUpperCase(),
        style: const TextStyle(
          color: Color(0xFF0B75D1),
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _VehicleBanner extends StatelessWidget {
  const _VehicleBanner({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(minHeight: compact ? 92 : 102),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0B75D1), Color(0xFF075EAD)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Butuh kendaraan dinas?',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Ajukan peminjaman sekarang\ndengan mudah',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.92),
                    fontSize: 8,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 7),
                SizedBox(
                  height: 26,
                  child: FilledButton(
                    onPressed: () {
                      LoanStateScope.of(context).beginNewRequest();
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const LoanApplicationPage(),
                        ),
                      );
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF0B75D1),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 8,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: const Text('Ajukan Peminjaman'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: compact ? 100 : 130,
            height: compact ? 60 : 76,
            child: Image.asset(
              'assets/img/mobil.png',
              fit: BoxFit.contain,
              filterQuality: FilterQuality.high,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(
        color: Color(0xFF20252B),
        fontSize: 11,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _VehicleSummary extends StatelessWidget {
  const _VehicleSummary({required this.compact});

  final bool compact;

  int _countFor(BuildContext context, VehicleStatus status) =>
      LoanStateScope.of(context).vehicleCountFor(status);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _SummaryCard(
            icon: Icons.directions_car,
            iconColor: const Color(0xFF35A744),
            number: '${_countFor(context, VehicleStatus.tersedia)}',
            label: 'Tersedia',
            compact: compact,
          ),
        ),
        SizedBox(width: compact ? 5 : 8),
        Expanded(
          child: _SummaryCard(
            icon: Icons.directions_car,
            iconColor: const Color(0xFFF28B36),
            number: '${_countFor(context, VehicleStatus.digunakan)}',
            label: 'Digunakan',
            compact: compact,
          ),
        ),
        SizedBox(width: compact ? 5 : 8),
        Expanded(
          child: _SummaryCard(
            icon: Icons.directions_car,
            iconColor: const Color(0xFFE53935),
            number: '${_countFor(context, VehicleStatus.perawatan)}',
            label: 'Perawatan',
            compact: compact,
          ),
        ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.icon,
    required this.iconColor,
    required this.number,
    required this.label,
    required this.compact,
  });

  final IconData icon;
  final Color iconColor;
  final String number;
  final String label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: compact ? 78 : 84,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFD8DDE2)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: iconColor, size: compact ? 20 : 23),
          const SizedBox(height: 3),
          Text(
            number,
            style: TextStyle(
              color: iconColor,
              fontSize: compact ? 17 : 19,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF30363D), fontSize: 8),
          ),
        ],
      ),
    );
  }
}

/// Angka pada card "Aktivitas Saya", dihitung dari data yang tersedia.
class _HomeStats {
  const _HomeStats({
    required this.activeSubmissions,
    required this.activeTrips,
    required this.historyCount,
  });

  /// Pengajuan yang masih menunggu keputusan atasan (status `P`).
  final int activeSubmissions;

  /// Peminjaman yang sudah disetujui atasan (status `D`).
  final int activeTrips;

  /// Jumlah perjalanan yang sudah tercatat di riwayat.
  final int historyCount;
}

class _MyActivity extends StatelessWidget {
  const _MyActivity({
    required this.compact,
    required this.stats,
    required this.onSubmissionTap,
    required this.onActiveTripTap,
    required this.onHistoryTap,
  });

  final bool compact;
  final _HomeStats stats;
  final VoidCallback onSubmissionTap;
  final VoidCallback onActiveTripTap;
  final VoidCallback onHistoryTap;

  /// Jarak antar kartu.
  ///
  /// Section ini hanya berisi tiga kartu, jadi jaraknya dibuat lebih lega
  /// dibanding saat masih ada empat kartu. Lebar tiap kartu jadi lebih
  /// besar sehingga judul dan angkanya tidak terpotong, termasuk di layar
  /// sempit (mode [compact]).
  double get _jarak => compact ? 8 : 11;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _ActivityCard(
            icon: Icons.send_rounded,
            iconColor: const Color(0xFF3B82F6),
            backgroundColor: const Color(0xFFEFF6FF),
            borderColor: const Color(0xFFCFE2FF),
            title: 'Pengajuan\nAktif',
            // Pengajuan yang masih menunggu keputusan atasan, sama
            // dengan isi halaman Pengajuan Aktif.
            number: '${stats.activeSubmissions}',
            compact: compact,
            onTap: onSubmissionTap,
          ),
        ),
        SizedBox(width: _jarak),
        Expanded(
          child: _ActivityCard(
            icon: Icons.directions_car_rounded,
            iconColor: const Color(0xFF27AE60),
            backgroundColor: const Color(0xFFEFFAF3),
            borderColor: const Color(0xFFCDEEDB),
            title: 'Perjalanan\nAktif',
            // Peminjaman yang sudah disetujui atasan. 0 berarti belum
            // ada, dan ketukannya menampilkan empty state, bukan
            // Antrean Saya.
            number: '${stats.activeTrips}',
            compact: compact,
            onTap: onActiveTripTap,
          ),
        ),
        SizedBox(width: _jarak),
        Expanded(
          child: _ActivityCard(
            icon: Icons.check_circle_rounded,
            iconColor: const Color(0xFFB429CE),
            backgroundColor: const Color(0xFFFBF0FD),
            borderColor: const Color(0xFFF0D0F8),
            title: 'Riwayat',
            number: '${stats.historyCount}',
            compact: compact,
            onTap: onHistoryTap,
          ),
        ),
      ],
    );
  }
}

class _ActivityCard extends StatelessWidget {
  const _ActivityCard({
    required this.icon,
    required this.iconColor,
    required this.backgroundColor,
    required this.borderColor,
    required this.title,
    required this.number,
    required this.compact,
    this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final Color backgroundColor;
  final Color borderColor;
  final String title;
  final String number;
  final bool compact;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: compact ? 70 : 76,
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: iconColor, size: compact ? 16 : 18),
            const SizedBox(height: 3),
            Flexible(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFF5C6670),
                  fontSize: 7,
                  height: 1.1,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              number,
              style: TextStyle(
                color: iconColor,
                fontSize: compact ? 13 : 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Section "Aktivitas Terakhir" di Beranda: dua aktivitas terbaru dari server.
class _LatestActivityList extends StatelessWidget {
  const _LatestActivityList({
    required this.future,
    required this.onRetry,
    required this.onTapItem,
  });

  final Future<DataResult<List<RecentActivity>>>? future;
  final VoidCallback onRetry;

  /// Aksi saat satu baris aktivitas diketuk, menerima baris yang diketuk.
  ///
  /// Menerima barisnya supaya halaman tujuan bisa memakai nomor peminjaman
  /// yang benar, bukan selalu peminjaman aktif.
  final ValueChanged<RecentActivity> onTapItem;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DataResult<List<RecentActivity>>>(
      future: future,
      builder: (context, snapshot) {
        final result = snapshot.connectionState == ConnectionState.done
            ? snapshot.data!
            : const DataResult<List<RecentActivity>>.loading();

        final items = result.data ?? const <RecentActivity>[];

        if (result.isEmpty) {
          return InkWell(
            onTap: onRetry,
            borderRadius: BorderRadius.circular(10),
            child: Ink(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE1E5E8)),
              ),
              child: const Text(
                'Belum ada aktivitas.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF77818B), fontSize: 9.5),
              ),
            ),
          );
        }

        if (result.isError) {
          return InkWell(
            onTap: onRetry,
            borderRadius: BorderRadius.circular(10),
            child: Ink(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFFDF3F2),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE1E5E8)),
              ),
              child: Text(
                result.errorMessage ?? 'Gagal memuat aktivitas.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFFD9534F), fontSize: 9.5),
              ),
            ),
          );
        }

        return Column(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              Builder(
                builder: (context) {
                  final colors = activityStatusColors(items[i].status);

                  return _ActivityRow(
                    title: items[i].vehicleName,
                    date: items[i].dateTime,
                    status: items[i].status.label,
                    statusColor: colors.background,
                    statusTextColor: colors.foreground,
                    icon: activityIcon(items[i]),
                    // Pengisian BBM/daya listrik menampilkan ringkasannya;
                    // peminjaman tetap seperti semula tanpa baris tambahan.
                    subtitle: items[i].detail,
                    // Semua baris bisa diketuk: peminjaman membuka Antrean
                    // Saya atau Detail Perjalanan, pengisian BBM/daya
                    // listrik membuka Riwayat Kendaraan sub-tabnya.
                    onTap: () => onTapItem(items[i]),
                  );
                },
              ),
              if (i != items.length - 1) const SizedBox(height: 8),
            ],
          ],
        );
      },
    );
  }
}

class _LatestActivityHeader extends StatelessWidget {
  const _LatestActivityHeader({required this.onViewAll});

  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        // Judul mendapat porsi lebih besar, link "Lihat Semua" memakai
        // `Expanded` + `Align` supaya kontennya benar-benar rata kanan
        // dan tidak ikut melebar melewati tepi layar.
        const Expanded(
          flex: 2,
          child: Align(
            alignment: Alignment.centerLeft,
            child: _SectionTitle('Aktivitas Terakhir'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: GestureDetector(
              onTap: onViewAll,
              behavior: HitTestBehavior.opaque,
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'Lihat Semua',
                        maxLines: 1,
                        style: TextStyle(color: Color(0xFF0B75D1), fontSize: 9),
                      ),
                    ),
                  ),
                  Icon(Icons.chevron_right, color: Color(0xFF0B75D1), size: 16),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({
    required this.title,
    required this.date,
    required this.status,
    required this.statusColor,
    required this.statusTextColor,
    this.icon = Icons.directions_car,
    this.subtitle = '',
    this.onTap,
  });

  final String title;
  final String date;
  final String status;
  final Color statusColor;
  final Color statusTextColor;

  /// Ikon baris; mengikuti jenis aktivitas (mobil, motor, pompa, petir).
  final IconData icon;

  /// Baris tambahan di bawah judul, mis. ringkasan pengisian BBM.
  /// Kosong berarti tidak ada baris tambahan, seperti tampilan lama.
  final String subtitle;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFD8DDE2)),
          ),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: const BoxDecoration(
                  color: Color(0xFF0B75D1),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: Colors.white, size: 17),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF20252B),
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF8A949E),
                          fontSize: 8,
                        ),
                      ),
                    ],
                    const SizedBox(height: 3),
                    Text(
                      date,
                      style: const TextStyle(
                        color: Color(0xFF77818B),
                        fontSize: 8,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: statusColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    color: statusTextColor,
                    fontSize: 7,
                    fontWeight: FontWeight.w600,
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
