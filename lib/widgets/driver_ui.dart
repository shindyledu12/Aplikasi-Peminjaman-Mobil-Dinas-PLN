import 'package:flutter/material.dart';

import '../models/driver_task.dart';
import '../utils/constants.dart';

/// App bar halaman Driver.
///
/// Warnanya biru PLN sesuai desain, dengan tombol kembali di kiri dan judul
/// di tengah.
class DriverAppBar extends StatelessWidget implements PreferredSizeWidget {
  const DriverAppBar({
    super.key,
    required this.judul,
    this.onKembali,
    this.aksi,
  });

  final String judul;
  final VoidCallback? onKembali;
  final List<Widget>? aksi;

  @override
  Size get preferredSize => const Size.fromHeight(44);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: const Color(0xFF0B75D1),
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      toolbarHeight: 44,
      automaticallyImplyLeading: false,
      leading: IconButton(
        onPressed: onKembali ?? () => Navigator.of(context).maybePop(),
        icon: const Icon(Icons.arrow_back, size: 20),
        tooltip: 'Kembali',
      ),
      title: Text(
        judul,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
      actions: aksi,
    );
  }
}

/// Kartu putih dengan sudut membulat, dipakai di seluruh halaman Driver.
class DriverCard extends StatelessWidget {
  const DriverCard({
    super.key,
    required this.anak,
    this.padding = const EdgeInsets.all(AppSpacing.xl),
    this.warna = Colors.white,
    this.border,
  });

  final Widget anak;
  final EdgeInsets padding;
  final Color warna;
  final Color? border;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: warna,
        borderRadius: BorderRadius.circular(AppRadius.large),
        border: border == null ? null : Border.all(color: border!),
        boxShadow: AppShadows.card,
      ),
      child: anak,
    );
  }
}

/// Judul bagian di dalam kartu.
class DriverCardTitle extends StatelessWidget {
  const DriverCardTitle(this.judul, {super.key, this.aksi});

  final String judul;
  final Widget? aksi;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            judul,
            style: const TextStyle(
              color: AppColors.textStrong,
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        ?aksi,
      ],
    );
  }
}

/// Kartu statistik di Beranda, mis. "Pengajuan Baru".
class DriverStatCard extends StatelessWidget {
  const DriverStatCard({
    super.key,
    required this.judul,
    required this.nilai,
    required this.ikon,
    this.warna = AppColors.primary,
  });

  final String judul;
  final String nilai;
  final IconData ikon;
  final Color warna;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: DriverCard(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: 14,
        ),
        anak: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: warna.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(ikon, size: 16, color: warna),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    judul,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              nilai,
              style: const TextStyle(
                color: AppColors.textStrong,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Baris "label: nilai" di dalam kartu.
class DriverInfoRow extends StatelessWidget {
  const DriverInfoRow({
    super.key,
    required this.label,
    required this.nilai,
    this.ikon,
  });

  final String label;
  final String nilai;
  final IconData? ikon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (ikon != null) ...<Widget>[
            Icon(ikon, size: 14, color: AppColors.textSubtle),
            const SizedBox(width: AppSpacing.sm),
          ],
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: const TextStyle(color: AppColors.textSubtle, fontSize: 12),
            ),
          ),
          Expanded(
            child: Text(
              nilai,
              style: const TextStyle(
                color: AppColors.textStrong,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Lencana status berwarna, mis. "Disetujui" atau "Menunggu Persetujuan".
class DriverBadge extends StatelessWidget {
  const DriverBadge({
    super.key,
    required this.label,
    required this.warna,
    this.ikon,
  });

  final String label;
  final Color warna;
  final IconData? ikon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: warna.withValues(alpha: 0.25), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (ikon != null) ...<Widget>[
            Icon(ikon, size: 12, color: warna),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: warna,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Lencana tahap tugas Driver, mis. "Menunggu Persetujuan".
class DriverStageBadge extends StatelessWidget {
  const DriverStageBadge({super.key, required this.stage});

  final DriverTaskStage stage;

  @override
  Widget build(BuildContext context) {
    final (Color warna, IconData ikon, String label) = switch (stage) {
      DriverTaskStage.menungguPersetujuanDriver => (
        AppColors.primary,
        Icons.inbox_rounded,
        'Menunggu Persetujuan',
      ),
      DriverTaskStage.perluPengisian => (
        const Color(0xFFD97706),
        Icons.local_gas_station_rounded,
        'Perlu Pengisian',
      ),
      DriverTaskStage.menungguPersetujuanPengisian => (
        const Color(0xFFCA8A04),
        Icons.hourglass_top_rounded,
        'Menunggu ACC',
      ),
      DriverTaskStage.siapBerangkat => (
        const Color(0xFF16A34A),
        Icons.play_arrow_rounded,
        'Siap Berangkat',
      ),
      DriverTaskStage.sedangBerjalan => (
        const Color(0xFF7C3AED),
        Icons.alt_route_rounded,
        'Perjalanan Berlangsung',
      ),
      DriverTaskStage.selesai => (
        AppColors.textMuted,
        Icons.check_circle_outline,
        'Selesai',
      ),
    };

    return DriverBadge(label: label, warna: warna, ikon: ikon);
  }
}

/// Tombol aksi utama yang lebar, sesuai desain.
class DriverPrimaryButton extends StatelessWidget {
  const DriverPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.ikon,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? ikon;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ElevatedButton.icon(
        onPressed: busy ? null : onPressed,
        icon: busy
            ? const SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Icon(ikon ?? Icons.arrow_forward_rounded, size: 16),
        label: Text(label),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: const Color(0xFF9EC3E6),
          elevation: 0,
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.medium),
          ),
          textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
