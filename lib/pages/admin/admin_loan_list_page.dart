import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/admin_dashboard.dart';
import '../../models/driver.dart';
import '../../models/vehicle.dart';
import '../../models/vehicle_loan.dart';
import '../../state/admin_dashboard_state.dart';
import '../../state/admin_loan_state.dart';
import '../../utils/constants.dart';
import '../../widgets/admin_loan_card.dart';
import '../../widgets/vehicle_photo.dart';
import 'admin_driver_confirm_page.dart';
import 'admin_loan_detail_page.dart';

/// Halaman daftar peminjaman kendaraan (Mobil atau Motor) untuk Admin.
///
/// Admin dapat:
/// - Melihat daftar peminjaman yang menunggu persetujuan, disetujui, atau ditolak
/// - Memilih/menetapkan driver untuk peminjaman mobil
/// - Menyetujui peminjaman secara langsung dari daftar atau halaman detail
/// - Menolak peminjaman dengan alasan penolakan
class AdminLoanListPage extends StatefulWidget {
  const AdminLoanListPage({
    super.key,
    required this.vehicleType,
  });

  /// Jenis kendaraan yang difilter: [VehicleType.mobil] atau [VehicleType.motor].
  final VehicleType vehicleType;

  @override
  State<AdminLoanListPage> createState() => _AdminLoanListPageState();
}

class _AdminLoanListPageState extends State<AdminLoanListPage> {
  String _activeFilter = 'Menunggu';
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  bool get _isMobil => widget.vehicleType == VehicleType.mobil;

  String get _pageTitle => _isMobil ? 'Peminjaman Mobil' : 'Peminjaman Motor';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final state = AdminLoanStateScope.maybeOf(context);
        state?.load();
        if (_isMobil) {
          state?.loadDrivers();
        }
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<VehicleLoan> _filterLoans(List<VehicleLoan> allLoans) {
    return allLoans.where((loan) {
      // Filter tipe kendaraan
      if (_isMobil ? !loan.isMobil : loan.isMobil) {
        return false;
      }

      // Filter status
      if (_activeFilter == 'Menunggu' && !loan.isWaiting) {
        return false;
      }
      if (_activeFilter == 'Disetujui' && loan.status != AdminLoanStatus.disetujui) {
        return false;
      }
      if (_activeFilter == 'Selesai' && loan.status != AdminLoanStatus.selesai) {
        return false;
      }
      if (_activeFilter == 'Ditolak' && loan.status != AdminLoanStatus.ditolak) {
        return false;
      }

      // Filter pencarian
      if (_searchQuery.isNotEmpty && !loan.matches(_searchQuery)) {
        return false;
      }

      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final loanState = AdminLoanStateScope.maybeOf(context);
    final allLoans = loanState?.loans ?? const <VehicleLoan>[];

    // Daftar semua pinjaman untuk tipe kendaraan ini
    final typeLoans = allLoans.where((l) => _isMobil ? l.isMobil : !l.isMobil).toList();
    final countMenunggu = typeLoans.where((l) => l.isWaiting).length;
    final filtered = _filterLoans(allLoans);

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
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: AppColors.textStrong,
          elevation: 0,
          scrolledUnderElevation: 0,
          toolbarHeight: 48,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, size: 20),
            onPressed: () => Navigator.of(context).maybePop(),
            tooltip: 'Kembali',
          ),
          title: Text(
            _pageTitle,
            style: const TextStyle(
              color: AppColors.textStrong,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh, size: 20),
              tooltip: 'Muat ulang',
              onPressed: () {
                loanState?.load();
                if (_isMobil) loanState?.loadDrivers();
                AdminDashboardStateScope.maybeOf(context)?.load();
              },
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              // Search bar
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                child: TextField(
                  controller: _searchController,
                  onChanged: (val) {
                    setState(() {
                      _searchQuery = val.trim();
                    });
                  },
                  decoration: InputDecoration(
                    hintText: _isMobil
                        ? 'Cari peminjam, mobil, plat nomor...'
                        : 'Cari peminjam, motor, plat nomor...',
                    hintStyle: const TextStyle(
                      color: Color(0xFF9AA3AB),
                      fontSize: 12,
                    ),
                    prefixIcon: const Icon(
                      Icons.search,
                      size: 18,
                      color: Color(0xFF9AA3AB),
                    ),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 16),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {
                                _searchQuery = '';
                              });
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: const Color(0xFFF6F8FA),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: AppColors.borderSoft),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: AppColors.borderSoft),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: AppColors.primary),
                    ),
                  ),
                ),
              ),

              // Filter status chips
              Container(
                color: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildChip('Menunggu', countMenunggu),
                      const SizedBox(width: 8),
                      _buildChip('Semua', typeLoans.length),
                      const SizedBox(width: 8),
                      _buildChip('Disetujui'),
                      const SizedBox(width: 8),
                      _buildChip('Selesai'),
                      const SizedBox(width: 8),
                      _buildChip('Ditolak'),
                    ],
                  ),
                ),
              ),

              const Divider(height: 1, color: AppColors.borderSoft),

              // Loan list
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async {
                    await Future.wait([
                      if (loanState != null) loanState.load(),
                      if (loanState != null && _isMobil) loanState.loadDrivers(),
                      if (AdminDashboardStateScope.maybeOf(context) != null)
                        AdminDashboardStateScope.maybeOf(context)!.load(),
                    ]);
                  },
                  child: filtered.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            SizedBox(
                              height: MediaQuery.of(context).size.height * 0.45,
                              child: _EmptyLoanState(
                                filter: _activeFilter,
                                isMobil: _isMobil,
                              ),
                            ),
                          ],
                        )
                      : ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                          itemCount: filtered.length,
                          itemBuilder: (context, index) {
                            final loan = filtered[index];
                            final driver = loanState != null
                                ? defaultDriverOf(loanState, loan)
                                : null;

                            return _AdminLoanApprovalCard(
                              loan: loan,
                              driver: driver,
                              onTap: () => _openDetail(loan.id),
                              onChangeDriver: _isMobil
                                  ? () => _openDriverConfirm(loan.id)
                                  : null,
                              onApprove: () => _handleApprove(loan, driver),
                              onReject: () => _handleReject(loan),
                            );
                          },
                        ),
                ),
              ),
            ],
          ),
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
                  color: isSelected
                      ? Colors.white.withValues(alpha: 0.25)
                      : (_isMobil
                          ? const Color(0xFF0B75D1)
                          : const Color(0xFF35A744)),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: const TextStyle(
                    color: Colors.white,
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

  void _openDetail(String loanId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AdminLoanDetailPage(loanId: loanId),
      ),
    ).then((_) {
      if (mounted) {
        AdminLoanStateScope.maybeOf(context)?.load();
        AdminDashboardStateScope.maybeOf(context)?.load();
      }
    });
  }

  void _openDriverConfirm(String loanId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AdminDriverConfirmPage(loanId: loanId),
      ),
    ).then((_) {
      if (mounted) {
        AdminLoanStateScope.maybeOf(context)?.load();
      }
    });
  }

  Future<void> _handleApprove(VehicleLoan loan, Driver? driver) async {
    final loanState = AdminLoanStateScope.maybeOf(context);
    if (loanState == null) return;

    // Untuk mobil, cek apakah driver sudah ditentukan
    if (loan.isMobil && driver == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pilih driver terlebih dahulu sebelum menyetujui peminjaman mobil.'),
          backgroundColor: Color(0xFFC0392B),
        ),
      );
      _openDriverConfirm(loan.id);
      return;
    }

    final vehicleName = loan.vehicleName;
    final plate = loan.vehicle.plateNumber;
    final borrower = loan.borrowerName;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_isMobil ? 'Setujui Peminjaman Mobil?' : 'Setujui Peminjaman Motor?'),
        content: Text(
          _isMobil
              ? 'Setujui peminjaman $vehicleName ($plate) untuk $borrower dengan Driver ${driver?.name ?? "-"}?'
              : 'Setujui peminjaman motor $vehicleName ($plate) untuk $borrower?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2E7D32),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Setujui', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    final error = await loanState.approve(
      loan.id,
      driverId: _isMobil ? driver?.id : null,
    );

    if (!mounted) return;

    // Refresh statistik dashboard
    AdminDashboardStateScope.maybeOf(context)?.load();

    if (error == null) {
      await loanState.load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isMobil
              ? 'Peminjaman mobil disetujui. Driver: ${driver?.name}.'
              : 'Peminjaman motor telah disetujui.'),
          backgroundColor: const Color(0xFF2E7D32),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menyetujui: $error'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _handleReject(VehicleLoan loan) async {
    final loanState = AdminLoanStateScope.maybeOf(context);
    if (loanState == null) return;

    final controller = TextEditingController();
    final confirm = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_isMobil ? 'Tolak Peminjaman Mobil' : 'Tolak Peminjaman Motor'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Masukkan alasan penolakan peminjaman ${loan.vehicleName} (${loan.vehicle.plateNumber}):',
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: controller,
              maxLines: 3,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Contoh: Kendaraan sedang dalam jadwal dinas lain / tidak tersedia',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.all(10),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFC0392B),
            ),
            onPressed: () {
              Navigator.of(ctx).pop(controller.text.trim());
            },
            child: const Text('Tolak', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == null || !mounted) return;

    final error = await loanState.reject(
      loan.id,
      catatan: confirm.isEmpty ? null : confirm,
    );

    if (!mounted) return;

    // Refresh statistik dashboard
    AdminDashboardStateScope.maybeOf(context)?.load();

    if (error == null) {
      await loanState.load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isMobil
              ? 'Peminjaman mobil telah ditolak.'
              : 'Peminjaman motor telah ditolak.'),
          backgroundColor: const Color(0xFFC0392B),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menolak: $error'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }
}

class _AdminLoanApprovalCard extends StatelessWidget {
  const _AdminLoanApprovalCard({
    required this.loan,
    required this.driver,
    required this.onTap,
    this.onChangeDriver,
    required this.onApprove,
    required this.onReject,
  });

  final VehicleLoan loan;
  final Driver? driver;
  final VoidCallback onTap;
  final VoidCallback? onChangeDriver;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final isWaiting = loan.isWaiting;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderSoft),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header: Kendaraan & Status
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Gambar kendaraan
                    SizedBox(
                      width: 54,
                      height: 54,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: VehiclePhoto(
                          vehicle: loan.vehicle,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  loan.vehicleName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.textStrong,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              AdminLoanStatusBadge(status: loan.status),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${loan.vehicle.code} • ${loan.vehicle.plateNumber}',
                            style: const TextStyle(
                              color: Color(0xFF77818B),
                              fontSize: 9.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (loan.vehicle.capacity != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              'Kapasitas: ${loan.vehicle.capacity} orang',
                              style: const TextStyle(
                                color: Color(0xFF9AA3AB),
                                fontSize: 9,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 10),
                const Divider(height: 1, color: AppColors.borderSoft),
                const SizedBox(height: 8),

                // Detail Peminjam, Jadwal, Tujuan
                _InfoRow(
                  icon: Icons.person_outline,
                  label: 'Peminjam',
                  value: '${loan.borrowerName}${loan.borrowerPhone.isNotEmpty && loan.borrowerPhone != "-" ? " (${loan.borrowerPhone})" : ""}',
                ),
                const SizedBox(height: 5),
                _InfoRow(
                  icon: Icons.calendar_today_outlined,
                  label: 'Jadwal',
                  value: loan.scheduleLabel,
                ),
                const SizedBox(height: 5),
                _InfoRow(
                  icon: Icons.location_on_outlined,
                  label: 'Tujuan',
                  value: loan.destination,
                ),

                // Driver Section (hanya untuk mobil)
                if (loan.isMobil) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF6F9FD),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFDEEBFA)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.badge_outlined,
                          size: 14,
                          color: Color(0xFF0B75D1),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            driver != null
                                ? 'Driver: ${driver!.name}'
                                : (loan.driverName != null && loan.driverName!.isNotEmpty
                                    ? 'Driver: ${loan.driverName}'
                                    : 'Driver: Belum ditentukan'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF20252B),
                            ),
                          ),
                        ),
                        if (isWaiting && onChangeDriver != null) ...[
                          const SizedBox(width: 6),
                          InkWell(
                            onTap: onChangeDriver,
                            borderRadius: BorderRadius.circular(4),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              child: Text(
                                driver != null ? 'Ganti' : 'Pilih',
                                style: const TextStyle(
                                  color: Color(0xFF0B75D1),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],

                // Action Buttons (hanya jika menunggu persetujuan)
                if (isWaiting) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: onReject,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFC0392B),
                            side: const BorderSide(color: Color(0xFFE3887D)),
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: const Text(
                            'Tolak',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: onApprove,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF2E7D32),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: const Text(
                            'Setujui',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 13, color: const Color(0xFF9AA3AB)),
        const SizedBox(width: 6),
        Text(
          '$label: ',
          style: const TextStyle(
            color: Color(0xFF77818B),
            fontSize: 9.5,
            fontWeight: FontWeight.w500,
          ),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF20252B),
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _EmptyLoanState extends StatelessWidget {
  const _EmptyLoanState({
    required this.filter,
    required this.isMobil,
  });

  final String filter;
  final bool isMobil;

  @override
  Widget build(BuildContext context) {
    final typeName = isMobil ? 'mobil' : 'motor';

    String message;
    if (filter == 'Menunggu') {
      message = 'Tidak ada peminjaman $typeName yang menunggu persetujuan.';
    } else if (filter == 'Disetujui') {
      message = 'Belum ada peminjaman $typeName yang disetujui.';
    } else if (filter == 'Selesai') {
      message = 'Belum ada peminjaman $typeName yang selesai.';
    } else if (filter == 'Ditolak') {
      message = 'Tidak ada peminjaman $typeName yang ditolak.';
    } else {
      message = 'Belum ada data peminjaman $typeName.';
    }

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isMobil ? Icons.directions_car_outlined : Icons.two_wheeler_outlined,
            size: 48,
            color: const Color(0xFFB5BDC5),
          ),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF77818B),
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
