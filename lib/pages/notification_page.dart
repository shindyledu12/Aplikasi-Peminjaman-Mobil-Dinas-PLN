import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/app_notification.dart';
import '../services/api_notification_service.dart';
import '../state/auth_state.dart';
import '../state/notification_state.dart';
import '../utils/app_navigation.dart';
import '../utils/constants.dart';
import '../widgets/async_state_builder.dart';
import '../widgets/empty_notification_state.dart';
import '../widgets/notification_card.dart';
import '../widgets/notification_filter.dart';
import 'app_shell_page.dart';
import 'trip_completed_page.dart';

/// Halaman Notifikasi: header, filter read/unread, dan daftar notifikasi.
class NotificationPage extends StatefulWidget {
  const NotificationPage({super.key, this.service});

  /// Sumber data notifikasi. Kalau null, notifikasi diambil dari server
  /// milik user yang sedang login.
  final NotificationService? service;

  @override
  State<NotificationPage> createState() => _NotificationPageState();
}

class _NotificationPageState extends State<NotificationPage> {
  late Future<DataResult<List<AppNotification>>> _future;

  /// Service yang dipakai, dibuat sekali lalu dipakai ulang.
  NotificationService? _cache;

  /// Service yang dipakai halaman: instance yang diberikan, atau service
  /// baru yang difilter ke user yang sedang login.
  NotificationService _service() =>
      widget.service ??
      (_cache ??= ApiNotificationService.serviceFor(
        AuthStateScope.maybeOf(context)?.kdUser,
      ));

  @override
  void initState() {
    super.initState();
    _future = Future.value(const DataResult<List<AppNotification>>.loading());
    // Context belum aman dibaca di initState, jadi pemanggilan pertama
    // ditunda ke frame berikutnya lewat addPostFrameCallback.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _reload();
    });
  }

  /// True saat tab Notifikasi aktif di dalam [AppShellPage].
  ///
  /// Halaman ini hidup di dalam `IndexedStack`, jadi `initState` hanya jalan
  /// sekali. Tanpa pemeriksaan ini, notifikasi baru — misalnya peminjaman
  /// yang baru disetujui Admin — tidak akan muncul sampai aplikasi ditutup.
  bool _shellAktif = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Widget test menyuntikkan service sendiri; jangan meminta ulang.
    if (widget.service != null) {
      return;
    }

    final AppShellScope? shell = AppShellScope.maybeOf(context);
    if (shell == null) {
      return;
    }

    final bool aktif = shell.currentTab == AppTab.notifikasi;

    if (aktif && !_shellAktif) {
      // `setState` dilarang saat build, jadi ditunda satu frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _reload();
        }
      });
    }

    _shellAktif = aktif;
  }

  void _reload() {
    setState(() {
      _future = _loadDanSimpan();
    });
  }

  /// Memuat notifikasi dari server lalu menyalinnya ke [NotificationState].
  ///
  /// Halaman ini merender dari state, bukan dari [_future], jadi daftar di
  /// state harus ikut diperbarui; kalau tidak, yang tampil tetap data dummy.
  Future<DataResult<List<AppNotification>>> _loadDanSimpan() async {
    // State diambil sebelum await supaya context tidak dipakai setelah
    // jeda async.
    final state = NotificationStateScope.maybeOf(context);
    final result = await _service().loadNotifications();

    if (!result.isError) {
      state?.replaceAll(result.data ?? const []);
    }

    return result;
  }

  void _openNotification(BuildContext context, AppNotification item) {
    // Membuka notifikasi otomatis menandainya sebagai sudah dibaca.
    final state = NotificationStateScope.maybeOf(context);
    state?.markAsRead(item.id);

    // Ditandai di server juga, supaya saat aplikasi dibuka ulang notifikasi
    // ini tidak muncul sebagai belum dibaca lagi.
    _service().markAsRead(item.id);

    // Keterangan dibuka dalam halaman ringkas seperti contoh desain.
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TripCompletedPage(notification: item),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = NotificationStateScope.of(context);
    final items = state.visibleNotifications;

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
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _NotificationHeader(
                unreadCount: state.unreadCount,
                onMarkAllRead: state.unreadCount == 0
                    ? null
                    : () async {
                        final error = await state.markAllAsRead();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              error ?? 'Semua notifikasi ditandai sudah dibaca.',
                            ),
                          ),
                        );
                      },
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xxl,
                  AppSpacing.xl,
                  AppSpacing.xxl,
                  0,
                ),
                child: NotificationFilterBar(
                  selectedIndex: state.filter.index,
                  onChanged: (index) {
                    state.setFilter(NotificationFilter.values[index]);
                  },
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              Expanded(
                child: FutureBuilder<DataResult<List<AppNotification>>>(
                  future: _future,
                  builder: (context, snapshot) {
                    final result =
                        snapshot.connectionState == ConnectionState.done
                        ? snapshot.data!
                        : const DataResult<List<AppNotification>>.loading();

                    return AsyncStateBuilder<List<AppNotification>>(
                      result: result,
                      onRetry: _reload,
                      emptyTitle: 'Tidak ada notifikasi',
                      emptyDescription:
                          'Belum ada informasi atau aktivitas terbaru.',
                      emptyIcon: Icons.notifications_none,
                      builder: (context, _) {
                        if (items.isEmpty) {
                          return const EmptyNotificationState();
                        }
                        return RefreshIndicator(
                          onRefresh: () async => _reload(),
                          color: AppColors.primary,
                          child: ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(
                              AppSpacing.xxl,
                              0,
                              AppSpacing.xxl,
                              AppSpacing.xxl,
                            ),
                            itemCount: items.length,
                            separatorBuilder: (context, index) =>
                                const SizedBox(height: AppSpacing.xl),
                            itemBuilder: (context, index) {
                              final item = items[index];
                              return NotificationCard(
                                notification: item,
                                onTap: () => _openNotification(context, item),
                              );
                            },
                          ),
                        );
                      },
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

class _NotificationHeader extends StatelessWidget {
  const _NotificationHeader({
    required this.unreadCount,
    required this.onMarkAllRead,
  });

  final int unreadCount;
  final VoidCallback? onMarkAllRead;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xxl,
        AppSpacing.xl,
        AppSpacing.xxl,
        0,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(
              Icons.notifications_none,
              size: 18,
              color: AppColors.textStrong,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Notifikasi',
                  style: TextStyle(
                    color: AppColors.textStrong,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: AppSpacing.sm),
                Text(
                  'Informasi terbaru tentang peminjaman kendaraan dan aktivitas lainnya.',
                  style: TextStyle(
                    color: AppColors.textSubtle,
                    fontSize: 9,
                    height: 1.35,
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




