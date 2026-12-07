import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/admin_notification.dart';
import '../../state/admin_notification_state.dart';
import '../../utils/constants.dart';
import '../../widgets/admin_bottom_navigation.dart';
import '../../widgets/admin_notification_card.dart';
import 'admin_navigation.dart';

/// Halaman "Notifikasi" milik Admin.
///
/// Tampilan bersih dan rapi dengan:
/// - AppBar modern dengan tombol "Tandai Semua Dibaca"
/// - Filter kategori (Semua, Belum Dibaca, Peminjaman, BBM)
/// - Pull-to-refresh untuk memuat notifikasi terbaru dari server
/// - Card notifikasi yang tertata jelas
class AdminNotificationPage extends StatefulWidget {
  const AdminNotificationPage({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<AdminNotificationPage> createState() => _AdminNotificationPageState();
}

class _AdminNotificationPageState extends State<AdminNotificationPage> {
  bool _shellAktif = false;
  String _activeFilter = 'Semua';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final AdminShellScope? shell = AdminShellScope.maybeOf(context);
    if (shell == null) {
      return;
    }

    final bool aktif = shell.currentIndex == AdminShellPage.indexNotifikasi;

    if (aktif && !_shellAktif) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          AdminNotificationStateScope.of(context).load();
        }
      });
    }

    _shellAktif = aktif;
  }

  List<AdminNotification> _filterList(List<AdminNotification> all) {
    return all.where((n) {
      if (_activeFilter == 'Belum Dibaca') {
        return !n.isRead;
      }
      if (_activeFilter == 'Peminjaman') {
        return n.type == AdminNotificationType.peminjamanBaru ||
            n.type == AdminNotificationType.peminjamanDitolak ||
            n.type == AdminNotificationType.permintaanSelesai;
      }
      if (_activeFilter == 'BBM') {
        return n.type == AdminNotificationType.pengisianBbm;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final state = AdminNotificationStateScope.of(context);
    final allNotifications = state.notifications;
    final filtered = _filterList(allNotifications);
    final embedded = widget.embedded;
    final unreadCount = state.unreadCount;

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
        appBar: _NotificationAppBar(
          unreadCount: unreadCount,
          onMarkAllRead: () async {
            await state.markAllAsReadAndSync();
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Semua notifikasi ditandai sudah dibaca.'),
                  duration: Duration(seconds: 2),
                ),
              );
            }
          },
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              // Filter chips bar
              Container(
                color: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildChip('Semua', allNotifications.length),
                      const SizedBox(width: 8),
                      _buildChip('Belum Dibaca', unreadCount),
                      const SizedBox(width: 8),
                      _buildChip('Peminjaman'),
                      const SizedBox(width: 8),
                      _buildChip('BBM'),
                    ],
                  ),
                ),
              ),

              const Divider(height: 1, color: AppColors.borderSoft),

              // Notifikasi list
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async {
                    await state.load();
                  },
                  child: filtered.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            SizedBox(
                              height: MediaQuery.of(context).size.height * 0.5,
                              child: _EmptyNotificationState(filter: _activeFilter),
                            ),
                          ],
                        )
                      : ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                          itemCount: filtered.length,
                          itemBuilder: (context, index) {
                            final notification = filtered[index];
                            return AdminNotificationCard(
                              notification: notification,
                              onTap: () => _openDetail(context, notification),
                            );
                          },
                        ),
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: embedded
            ? null
            : AdminBottomNavigation(
                selectedIndex: AdminShellPage.indexNotifikasi,
                onSelected: (index) => openAdminTab(context, index: index),
                unreadNotificationCount: true,
              ),
      ),
    );
  }

  Widget _buildChip(String label, [int? count]) {
    final isSelected = _activeFilter == label;
    final hasBadge = count != null && count > 0;

    return InkWell(
      onTap: () {
        setState(() {
          _activeFilter = label;
        });
      },
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : const Color(0xFFF1F4F7),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? AppColors.primary : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.white : const Color(0xFF55606A),
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            if (hasBadge) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                decoration: BoxDecoration(
                  color: isSelected ? Colors.white.withValues(alpha: 0.25) : const Color(0xFF0B75D1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    color: isSelected ? Colors.white : Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _openDetail(BuildContext context, AdminNotification notification) {
    // Tandai notifikasi sudah dibaca di memori dan server
    final state = AdminNotificationStateScope.of(context);
    state.markAsRead(notification.id);

    // Semua role hanya melihat keterangan notifikasi; tidak membuka detail.
    // Menandai sudah dibaca tetap dilakukan di atas.
    return;
    /* final String? loanId = notification.loanId;
    if (notification.type == AdminNotificationType.pengisianBbm) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const AdminFuelApprovalPage(),
        ),
      );
    } else if (loanId != null &&
        loanId.isNotEmpty &&
        !loanId.startsWith('CHG') &&
        !loanId.startsWith('TRX')) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AdminLoanDetailPage(loanId: loanId),
        ),
      );
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AdminNotificationDetailPage(notificationId: notification.id),
        ),
      );
    }
    */
  }
}

class _NotificationAppBar extends StatelessWidget implements PreferredSizeWidget {
  const _NotificationAppBar({
    required this.unreadCount,
    required this.onMarkAllRead,
  });

  final int unreadCount;
  final VoidCallback onMarkAllRead;

  @override
  Size get preferredSize => const Size.fromHeight(48);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      automaticallyImplyLeading: false,
      backgroundColor: Colors.white,
      foregroundColor: AppColors.textStrong,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      toolbarHeight: 48,
      leadingWidth: 44,
      leading: const Padding(
        padding: EdgeInsets.only(left: 16),
        child: Icon(Icons.notifications_outlined, size: 22, color: Color(0xFF0B75D1)),
      ),
      title: const Text(
        'Notifikasi',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: AppColors.textStrong,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
      actions: [
        if (unreadCount > 0)
          TextButton.icon(
            onPressed: onMarkAllRead,
            icon: const Icon(Icons.done_all, size: 16, color: Color(0xFF0B75D1)),
            label: const Text(
              'Tandai dibaca',
              style: TextStyle(
                color: Color(0xFF0B75D1),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        const SizedBox(width: 8),
      ],
    );
  }
}

class _EmptyNotificationState extends StatelessWidget {
  const _EmptyNotificationState({this.filter = 'Semua'});

  final String filter;

  @override
  Widget build(BuildContext context) {
    final pesan = filter == 'Semua'
        ? 'Pemberitahuan peminjaman dan BBM akan muncul di sini.'
        : 'Tidak ada notifikasi pada kategori "$filter".';

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: const Color(0xFFE9F2FB),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.notifications_none_rounded,
                size: 34,
                color: Color(0xFF0B75D1),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Belum ada notifikasi',
              style: TextStyle(
                color: Color(0xFF20252B),
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              pesan,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF77818B),
                fontSize: 11,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
