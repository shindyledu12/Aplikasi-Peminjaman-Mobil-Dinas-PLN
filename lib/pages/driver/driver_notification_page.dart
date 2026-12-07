import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/app_notification.dart';
import '../../services/api_notification_service.dart';
import '../../state/auth_state.dart';
import '../../state/notification_state.dart';
import '../../utils/constants.dart';
import '../../widgets/async_state_builder.dart';
import '../../widgets/driver_category_filter.dart';
import '../../widgets/driver_notification_card.dart';
import '../../widgets/state_views.dart';
import '../trip_completed_page.dart';

/// Halaman Notifikasi khusus Driver.
///
/// Sumber datanya `dt_notifikasi` lewat `notifikasi.php`, jadi notifikasi
/// tersimpan di server dan tetap muncul setelah aplikasi ditutup. Yang
/// tampil hanya notifikasi milik akun Driver yang sedang login, karena
/// service sudah difilter memakai `kd_user`-nya.
///
/// Halaman ini juga dipakai sebagai tab Notifikasi di shell Driver dan
/// dibuka dari ikon lonceng di Beranda — keduanya memakai kelas yang sama,
/// jadi tidak ada halaman notifikasi duplikat.
class DriverNotificationPage extends StatefulWidget {
  const DriverNotificationPage({super.key, this.service});

  /// Sumber data. Kalau null, diambil dari server milik akun yang login.
  final NotificationService? service;

  @override
  State<DriverNotificationPage> createState() => _DriverNotificationPageState();
}

class _DriverNotificationPageState extends State<DriverNotificationPage> {
  late Future<DataResult<List<AppNotification>>> _future;

  NotificationService? _cache;

  /// True saat halaman ini menjadi tab Notifikasi di shell Driver.
  ///
  /// Halaman hidup di dalam `IndexedStack`, jadi `initState` hanya jalan
  /// sekali. Tanpa pemeriksaan ini, notifikasi baru dari Admin tidak akan
  /// muncul sampai aplikasi ditutup.

  @override
  void initState() {
    super.initState();
    _future = Future.value(const DataResult<List<AppNotification>>.loading());
    // Context belum aman dibaca di initState, jadi pemanggilan pertama
    // ditunda ke frame berikutnya.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _reload();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Halaman ini bukan tab shell lagi, melainkan dibuka dari ikon lonceng di
    // Beranda. Karena itu tidak ada lagi pemuatan ulang berbasis tab: setiap
    // kali halaman dibuka, `initState` sudah memuat data terbaru.
    //
    // Widget test menyuntikkan service sendiri, jadi pemanggilan tidak perlu
    //kirim request HTTP.
    if (widget.service != null) {
      return;
    }
  }

  /// Service milik akun yang sedang login.
  NotificationService _service() {
    final NotificationService? diberikan = widget.service;
    if (diberikan != null) {
      return diberikan;
    }

    return _cache ??= ApiNotificationService.serviceFor(
      AuthStateScope.maybeOf(context)?.kdUser,
    );
  }

  void _reload() {
    final NotificationService service = _service();

    // State menyimpan service-nya supaya "Tandai Semua Dibaca" bisa menulis
    // ke server tanpa halaman harus mengirim request sendiri.
    NotificationStateScope.maybeOf(context)?.attachService(service);

    setState(() {
      _future = _loadDanSimpan(service);
    });
  }

  /// Memuat notifikasi dari server lalu menyalinnya ke [NotificationState].
  ///
  /// Daftar di state diganti selama pemanggilan **tidak gagal**, termasuk
  /// kalau hasilnya kosong. Kalau hanya diganti saat sukses, akun yang
  /// tidak punya notifikasi apa pun akan tetap melihat data bawaan
  /// [NotificationState], padahal di server memang tidak ada.
  Future<DataResult<List<AppNotification>>> _loadDanSimpan(
    NotificationService service,
  ) async {
    // State diambil sebelum await supaya context tidak dipakai setelah
    // jeda async.
    final NotificationState? state = NotificationStateScope.maybeOf(context);
    final DataResult<List<AppNotification>> result = await service
        .loadNotifications();

    if (!result.isError) {
      state?.replaceAll(result.data ?? const <AppNotification>[]);
    }

    return result;
  }

  /// Jumlah notifikasi per kategori, untuk angka pada chip filter.
  Map<NotificationCategory, int> _jumlahPerKategori(NotificationState state) {
    final Map<NotificationCategory, int> jumlah = <NotificationCategory, int>{
      NotificationCategory.semua: state.notifications.length,
    };

    for (final item in state.notifications) {
      jumlah[item.kategori] = (jumlah[item.kategori] ?? 0) + 1;
    }

    return jumlah;
  }

  /// Saat notifikasi ditekan: tandai sudah dibaca lalu buka detailnya.
  Future<void> _buka(AppNotification item) async {
    final NotificationState? state = NotificationStateScope.maybeOf(context);
    final NotificationService service = _service();

    // Ditandai di memori supaya badge langsung hilang, lalu dikirim ke server
    // supaya tidak muncul belum dibaca lagi setelah aplikasi dibuka ulang.
    state?.markAsRead(item.id);
    if (!item.isRead) {
      await service.markAsRead(item.id);
    }

    // Buka halaman keterangan ringkas, tanpa detail tugas/perjalanan.
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TripCompletedPage(notification: item),
      ),
    );
    return;
    /*
    if (!mounted) {
      return;
    }

    // Notifikasi penugasan harus membuka detail TUGAS yang benar, bukan
    // halaman generik. Kalau notifikasi membawa nomor peminjaman, cari
    // penugasan itu di daftar Driver; kalau tidak ketemu (mis. sudah
    // selesai), tetap buka halaman detail notifikasi.
    final DriverTask? task = await _cariTugas(item);

    if (!mounted) {
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext routeContext) => task != null
            ? DriverTaskDetailPage(task: task)
            : DriverNotificationDetailPage(notification: item),
      ),
    );

    if (mounted) {
      _reload();
    }
    */
  }

  /*
  /// Mencari penugasan yang cocok dengan nomor peminjaman pada notifikasi.
  ///
  /// Pencarian memakai penugasan milik driver yang sedang login, jadi
  /// notifikasi tidak pernah membuka tugas milik driver lain.
  Future<DriverTask?> _cariTugas(AppNotification item) async {
    final String? kdPeminjaman = item.kdPeminjaman;
    if (kdPeminjaman == null || kdPeminjaman.isEmpty) {
      return null;
    }

    final DriverTaskState? taskState = DriverTaskStateScope.maybeOf(context);
    if (taskState == null) {
      return null;
    }

    if (!taskState.isLoaded) {
      await taskState.load(
        kdDriver: driverIdentity(context).kdDriver,
        kdUser: driverIdentity(context).kdUser,
        nama: driverIdentity(context).nama,
        noTelp: driverIdentity(context).noTelp,
      );
    }

    for (final DriverTask task in taskState.tasks) {
      if (task.kdPeminjaman == kdPeminjaman) {
        return task;
      }
    }

    return null;
  }
  */

  /// Menandai seluruh notifikasi sudah dibaca.
  Future<void> _tandaiSemuaDibaca() async {
    final NotificationState? state = NotificationStateScope.maybeOf(context);
    if (state == null || state.unreadCount == 0) {
      return;
    }

    final String? error = await state.markAllAsRead();

    if (!mounted) {
      return;
    }

    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );

    if (error != null) {
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error)));
      return;
    }

    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Semua notifikasi ditandai dibaca.')),
      );
  }

  @override
  Widget build(BuildContext context) {
    final NotificationState state = NotificationStateScope.of(context);
    final List<AppNotification> items = state.visibleNotifications;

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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(
                unreadCount: state.unreadCount,
                onMarkAllRead: state.unreadCount == 0
                    ? null
                    : _tandaiSemuaDibaca,
              ),
              const SizedBox(height: AppSpacing.xl),
              DriverCategoryFilter(
                selected: state.kategori,
                jumlahPerKategori: _jumlahPerKategori(state),
                onChanged: state.setKategori,
              ),
              const SizedBox(height: AppSpacing.xl),
              Expanded(
                child: FutureBuilder<DataResult<List<AppNotification>>>(
                  future: _future,
                  builder: (context, snapshot) {
                    final DataResult<List<AppNotification>> result =
                        snapshot.connectionState == ConnectionState.done
                        ? snapshot.data!
                        : const DataResult<List<AppNotification>>.loading();

                    if (result.status == DataStatus.error) {
                      return ErrorStateView(
                        message:
                            result.errorMessage ?? 'Gagal memuat notifikasi.',
                        onRetry: _reload,
                      );
                    }

                    // Daftar kosong setelah difilter punya penjelasan sendiri
                    // supaya pengguna tahu itu hasil filter, bukan data hilang.
                    if (result.status == DataStatus.success && items.isEmpty) {
                      return _Kosong(
                        adaFilter: state.kategori != NotificationCategory.semua,
                      );
                    }

                    return AsyncStateBuilder<List<AppNotification>>(
                      result: result,
                      onRetry: _reload,
                      emptyTitle: 'Belum Ada Notifikasi',
                      emptyDescription:
                          'Notifikasi penugasan dan aktivitas Anda akan muncul '
                          'di sini.',
                      emptyIcon: Icons.notifications_none,
                      builder: (context, _) => RefreshIndicator(
                        // Tarik ke bawah untuk membaca notifikasi terbaru.
                        onRefresh: () async => _reload(),
                        color: AppColors.primary,
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.xxl,
                            0,
                            AppSpacing.xxl,
                            AppSpacing.pageBottom,
                          ),
                          //physics AlwaysScrollable supaya daftar pendek
                          // tetap bisa ditarik ke bawah.
                          physics: const AlwaysScrollableScrollPhysics(),
                          itemCount: items.length,
                          separatorBuilder: (context, index) =>
                              const SizedBox(height: AppSpacing.xl),
                          itemBuilder: (context, index) {
                            final AppNotification item = items[index];
                            return DriverNotificationCard(
                              notification: item,
                              onTap: () => _buka(item),
                            );
                          },
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// App bar halaman: judul Notifikasi, badge belum dibaca, dan tombol
/// "Tandai Semua Dibaca".
class _Header extends StatelessWidget {
  const _Header({required this.unreadCount, required this.onMarkAllRead});

  final int unreadCount;
  final VoidCallback? onMarkAllRead;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xxl,
        AppSpacing.xl,
        AppSpacing.xxl,
        AppSpacing.xl,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Icon(
            Icons.notifications_none,
            size: 20,
            color: AppColors.textStrong,
          ),
          const SizedBox(width: AppSpacing.md),
          // Judul memakai `Expanded` + ellipsis dan tombolnya `Flexible`,
          // jadi saat teksnya panjang atau ukuran huruf diperbesar, bagian
          // yang mengecil adalah tombolnya — baris tetap tidak meluber.
          const Expanded(
            child: Text(
              'Notifikasi',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.textStrong,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          // Badge jumlah notifikasi yang belum dibaca.
          if (unreadCount > 0) ...[
            const SizedBox(width: AppSpacing.md),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              constraints: const BoxConstraints(minWidth: 18),
              decoration: BoxDecoration(
                color: AppColors.danger,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: Text(
                unreadCount > 99 ? '99+' : '$unreadCount',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 8,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
          if (onMarkAllRead != null)
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: onMarkAllRead,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.xs,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.small),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: const Text('Tandai Semua Dibaca', maxLines: 1),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Empty state dengan ikon lonceng.
class _Kosong extends StatelessWidget {
  const _Kosong({required this.adaFilter});

  /// True kalau daftar kosong karena filter kategori, bukan karena tidak ada
  /// notifikasi sama sekali.
  final bool adaFilter;

  @override
  Widget build(BuildContext context) {
    if (adaFilter) {
      return const EmptyStateView(
        title: 'Belum Ada Notifikasi',
        description:
            'Tidak ada notifikasi pada kategori ini. Pilih kategori lain '
            'untuk melihat notifikasi lainnya.',
        icon: Icons.notifications_none,
      );
    }

    return const EmptyStateView(
      title: 'Belum Ada Notifikasi',
      description:
          'Notifikasi penugasan dan aktivitas Anda akan muncul di sini.',
      icon: Icons.notifications_none,
    );
  }
}
