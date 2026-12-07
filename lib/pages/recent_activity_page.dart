import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/recent_activity.dart';
import '../services/api_recent_activity_service.dart';
import '../services/data_result.dart';
import '../state/auth_state.dart';
import '../utils/activity_navigation.dart';
import '../utils/app_navigation.dart';
import '../widgets/app_bottom_navigation.dart';
import '../widgets/activity_status_badge.dart';
import '../widgets/async_state_builder.dart';

/// Halaman "Aktivitas Terakhir": seluruh riwayat aktivitas dari database,
/// yaitu peminjaman kendaraan, pengisian BBM, dan pengisian daya listrik,
/// dikelompokkan per tanggal. Dibuka dari link "Lihat Semua" pada section
/// "Aktivitas Terakhir" di Beranda.
///
/// Halaman ini berbeda fungsi dari halaman detail satu aktivitas:
/// - Di sini pengguna melihat semua aktivitas dari yang terbaru sampai yang
///   paling lama, untuk semua kendaraan.
/// - Saat satu baris diketuk, yang terbuka adalah detail aktivitas itu saja
///   (lihat `openActivityDetail`), bukan daftar ini.
class RecentActivityPage extends StatefulWidget {
  const RecentActivityPage({super.key, this.service, this.groups});

  /// Sumber data aktivitas. Kalau null, diambil dari server.
  final RecentActivityService? service;

  /// Diberikan langsung, dipakai test untuk menguji tampilannya saja.
  final List<RecentActivityGroup>? groups;

  @override
  State<RecentActivityPage> createState() => _RecentActivityPageState();
}

class _RecentActivityPageState extends State<RecentActivityPage> {
  late Future<DataResult<List<RecentActivityGroup>>> _future;

  RecentActivityService? _cache;

  /// True saat halaman ini sedang terlihat di Navigatormana pun.
  ///
  /// Dipakai untuk memuat ulang data ketika user kembali ke halaman ini,
  /// misalnya setelah menyetujui pengajuan di halaman lain.
  bool _sedangTerlihat = false;

  /// Service yang dipakai: instance yang diberikan, atau service dari server
  /// milik user yang sedang login.
  RecentActivityService _service() =>
      widget.service ??
      (_cache ??= ApiRecentActivityService.create(
        AuthStateScope.maybeOf(context)?.kdUser,
      ));

  @override
  void initState() {
    super.initState();

    // Data dari test boleh langsung dipakai tanpa request.
    final groups = widget.groups;
    if (groups != null) {
      _future = Future.value(DataResult.success(groups));
      return;
    }

    _future = Future.value(
      const DataResult<List<RecentActivityGroup>>.loading(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _reload();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Halaman ini dimuat ulang setiap kali kembali kelihatan, supaya status
    // yang baru diubah di server (mis. pengajuan disetujui) langsung terlihat.
    final bool terlihat = ModalRoute.of(context)?.isCurrent ?? false;

    if (terlihat && !_sedangTerlihat && widget.groups == null) {
      _reload();
    }

    _sedangTerlihat = terlihat;
  }

  void _reload() {
    setState(() {
      // Seluruh riwayat: batasnya jauh di atas jumlah aktivitas satu
      // pengguna, jadi yang tampil dari aktivitas terbaru sampai aktivitas
      // pertama yang tercatat.
      _future = _service().load(
        limit: RecentActivityService.limitSeluruhRiwayat,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.white,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF20252B),
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
          leading: IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.chevron_left, size: 24),
            tooltip: 'Kembali',
          ),
          title: const Text(
            'Aktivitas Terakhir',
            style: TextStyle(
              color: Color(0xFF20252B),
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        body: SafeArea(
          top: false,
          child: RefreshIndicator(
            // Tarik ke bawah untuk memuat ulang aktivitas.
            onRefresh: () async => _reload(),
            color: const Color(0xFF0B75D1),
            child: FutureBuilder<DataResult<List<RecentActivityGroup>>>(
              future: _future,
              builder: (context, snapshot) {
                final result = snapshot.connectionState == ConnectionState.done
                    ? snapshot.data!
                    : const DataResult<List<RecentActivityGroup>>.loading();

                return ListView(
                  padding: const EdgeInsets.only(bottom: 18),
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(20, 4, 20, 14),
                      child: Text(
                        'Berikut adalah seluruh riwayat aktivitas terkait '
                        'peminjaman dan pengisian kendaraan Anda.',
                        style: TextStyle(
                          color: Color(0xFF8A949E),
                          fontSize: 9.5,
                          height: 1.45,
                        ),
                      ),
                    ),
                    AsyncStateBuilder<List<RecentActivityGroup>>(
                      result: result,
                      onRetry: _reload,
                      emptyTitle: 'Belum ada aktivitas',
                      emptyDescription:
                          'Riwayat peminjaman dan pengisian kendaraan Anda '
                          'akan tampil di sini.',
                      emptyIcon: Icons.history,
                      builder: (context, rawItems) {
                        final items = List<RecentActivityGroup>.of(rawItems);
                        items.sort((a, b) {
                          final aHasActive = a.items.any((item) =>
                              item.status != RecentActivityStatus.selesai &&
                              item.status != RecentActivityStatus.ditolak);
                          final bHasActive = b.items.any((item) =>
                              item.status != RecentActivityStatus.selesai &&
                              item.status != RecentActivityStatus.ditolak);
                          if (aHasActive != bHasActive) {
                            return aHasActive ? -1 : 1;
                          }
                          return 0;
                        });

                        return Column(
                          children: [
                            for (var i = 0; i < items.length; i++) ...[
                              _ActivityGroup(group: items[i]),
                              if (i != items.length - 1)
                                const Divider(
                                  height: 1,
                                  thickness: 1,
                                  color: Color(0xFFEDEFF1),
                                ),
                            ],
                          ],
                        );
                      },
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        bottomNavigationBar: const AppBottomNavigation(
          selectedTab: AppTab.beranda,
        ),
      ),
    );
  }
}

/// Satu blok tanggal beserta aktivitas di bawahnya.
class _ActivityGroup extends StatelessWidget {
  const _ActivityGroup({required this.group});

  final RecentActivityGroup group;

  @override
  Widget build(BuildContext context) {
    final sortedItems = List<RecentActivity>.of(group.items);
    sortedItems.sort((a, b) {
      final aAktif = a.status != RecentActivityStatus.selesai &&
          a.status != RecentActivityStatus.ditolak;
      final bAktif = b.status != RecentActivityStatus.selesai &&
          b.status != RecentActivityStatus.ditolak;
      if (aAktif != bAktif) {
        return aAktif ? -1 : 1;
      }
      return 0;
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 20, 8),
          child: Text(
            group.title,
            style: const TextStyle(
              color: Color(0xFF20252B),
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        for (final item in sortedItems)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: _ActivityRow(
              item: item,
              // Setiap baris punya kode aktivitasnya sendiri, jadi yang
              // dibuka adalah detail baris itu saja:
              // - Peminjaman yang sudah selesai membuka Detail Perjalanan,
              //   yang datanya diambil dari nomor peminjaman itu.
              // - Peminjaman yang masih berjalan membuka Antrean Saya untuk
              //   peminjaman itu saja, sehingga alur Pengajuan -> Antrean ->
              //   Disetujui -> Dalam Perjalanan -> Selesai terlihat.
              // - Pengisian BBM dan daya listrik membuka detail satu
              //   transaksi, dicari lewat kode transaksinya.
              // Baris peminjaman tanpa nomor tidak bisa dibuka karena tidak
              // ada yang bisa dijadikan kunci data.
              onTap: item.peminjaman && item.id.isEmpty
                  ? null
                  : () => openActivityDetail(context, item),
            ),
          ),
      ],
    );
  }
}

/// Baris aktivitas: ikon sesuai jenisnya, nama kendaraan, waktu, dan status.
///
/// Seluruh baris bisa diketuk: peminjaman membuka Detail Perjalanan atau
/// Antrean Saya, pengisian BBM/listrik membuka Riwayat Kendaraan pada
/// sub-tab yang sesuai.
class _ActivityRow extends StatelessWidget {
  const _ActivityRow({required this.item, this.onTap});

  final RecentActivity item;

  /// Aksi saat baris diketuk; null berarti baris tidak bisa dibuka.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final badge = activityStatusColors(item.status);

    // Baris pengisian BBM/daya listrik menampilkan ringkasannya, mis.
    // "Pengisian PERTAMAX 10 L (Rp155.200)". Peminjaman tetap menampilkan
    // nomor plat seperti sebelumnya.
    final String info = item.detail.isNotEmpty
        ? item.detail
        : (item.plateNumber != '-' ? item.plateNumber : '');

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE1E5E8)),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: Color(0xFF0B75D1),
                  shape: BoxShape.circle,
                ),
                // Ikon mengikuti jenis aktivitasnya: mobil/motor untuk
                // peminjaman, pompa untuk BBM, dan petir untuk daya listrik.
                child: Icon(
                  activityIcon(item),
                  color: const Color(0xFFFFFFFF),
                  size: 21,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.vehicleName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF20252B),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (info.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        info,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF8A949E),
                          fontSize: 8.5,
                        ),
                      ),
                    ],
                    const SizedBox(height: 3),
                    Text(
                      item.dateTime,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF77818B),
                        fontSize: 9,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: badge.background,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  item.status.label,
                  style: TextStyle(
                    color: badge.foreground,
                    fontSize: 9,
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
